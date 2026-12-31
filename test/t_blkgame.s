; blkgame.s on the real modules of the game, without a window: clicks go through survive.s's own _sv_use with
; _bg_use_block and _bg_use_item in its hooks, as in the running game. Links every module of the game but main:
;   build/t_blkgame/build.sh
; Needs build/pack, prints SKIP without it. The world is 3x3 lit chunks with a stone floor at y 60..63.
; What must happen is written at each check; it comes from the Horizon functions named in blkgame.s's headers.
.include "test.inc"
.include "parity.inc"
.include "blk.inc"
.include "command.inc"
.include "ge.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.set HANG_DEFS_ONLY, 1
.include "../hanging.s"

.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,ht,HT_SIZE,3
.zerofill __DATA,__bss,cnt,4,2
.zerofill __DATA,__bss,cntype,4,2
.zerofill __DATA,__bss,lastent,8,3
.text

.macro IS v, name, idx=x26
    mov w26, w0
    MOV32 w9, \v
    cmp w0, w9
    cset x0, eq
    CHECK "\name", \idx
.endm
.macro COND cc, name, idx=#0
    cset x0, \cc
    CHECK "\name", \idx
.endm
.macro POS x, y, z
    MOV32 w1, \x
    MOV32 w2, \y
    MOV32 w3, \z
.endm
.macro SET x, y, z, name                    ; the default state of a block, placed with all updates
    CSTR x0, "minecraft:\name"
    bl _st_find
    mov w4, w0
    ADR x0, _lvl_main
    POS \x, \y, \z
    mov w5, #UPD_ALL
    CKCALL _lvl_set
.endm
.macro STATE x, y, z                        ; -> w0
    ADR x0, _lvl_main
    POS \x, \y, \z
    bl _lvl_get
.endm
.macro THERE x, y, z, name, what            ; any state of that block is there; the index shows the state
    CSTR x0, "minecraft:\name"
    bl _blk_find
    mov w27, w0
    STATE \x, \y, \z
    mov w26, w0
    BLKOF w9, w0
    cmp w9, w27
    COND eq, "\what", x26
.endm
.macro PROP x, y, z, prop, v, what          ; a property of the state there
    STATE \x, \y, \z
    GP w0, \prop
    IS \v, "\what"
.endm
.macro HOLD name, n=1, hand=0               ; that many in the hand, nothing else in the inventory
    ADR x0, _sv_inv
    bl _inv_clear
    CSTR x0, "minecraft:\name"
    bl _item_find
    mov w1, w0
    ADR x0, _sv_inv
.if \hand
    add x0, x0, #40*SK_SIZE
.endif
    mov w2, #\n
    bl _item_set
.endm
.macro EMPTY
    ADR x0, _sv_inv
    bl _inv_clear
.endm
.macro SLOT slot, name, n, what             ; that many of an item in a slot
    CSTR x0, "minecraft:\name"
    bl _item_find
    ADR x9, _sv_inv
    add x9, x9, #\slot*SK_SIZE
    ldp w10, w11, [x9, #SK_ITEM]
    cmp w10, w0
    mov w12, #\n
    ccmp w11, w12, #0, eq
    COND eq, "\what", x11
.endm
.macro HAND n, what                         ; the count of the main hand's stack
    ADR x9, _sv_inv
    ldr w0, [x9, #SK_COUNT]
    IS \n, "\what"
.endm
.macro WEAR n, what                         ; the damage of the main hand's stack
    ADR x0, _sv_inv
    ldr w0, [x0, #SK_DAMAGE]
    IS \n, "\what"
.endm
.macro MODE m
    ADR x9, pl
    mov w10, #\m
    str w10, [x9, #PL_MODE]
.endm
.macro CLICK x, y, z, face, want, what      ; _sv_use on that face -> what it says
    POS \x, \y, \z
    mov w4, #\face
    bl aim
    ADR x0, ht
    CKCALL _sv_use
    IS \want, "\what"
.endm
.macro STAND x, y, z                        ; the player's feet at the middle of a block, looking south, level
    MOV32 w0, \x
    MOV32 w1, \y
    MOV32 w2, \z
    bl stand
.endm
.macro COUNT name, n, what                  ; living entities of a type; lastent = the last one
    CSTR x0, "minecraft:\name"
    bl howmany
    IS \n, "\what"
.endm
.macro TICKS n
    mov w0, #\n
    bl ticks
.endm

aim:                                        ; (w1-w3 block, w4 face): the middle of that face
    ADR x9, ht
    stp w1, w2, [x9, #HT_X]
    stp w3, w4, [x9, #HT_Z]
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    ADR x10, faces
    ldrsb w11, [x10, w4, uxtw]
    add x10, x10, #6
    ldrsb w12, [x10, w4, uxtw]
    add x10, x10, #6
    ldrsb w13, [x10, w4, uxtw]
    scvtf d4, w11
    scvtf d5, w12
    scvtf d6, w13
    fmadd d0, d4, d3, d0
    fmadd d1, d5, d3, d1
    fmadd d2, d6, d3, d2
    stp d0, d1, [x9, #HT_POINT]
    str d2, [x9, #HT_POINT+16]
    ret
.section __TEXT,__const
faces:                                      ; x, then y, then z of D U N S W E
    .byte 0,0,0,0,-1,1
    .byte -1,1,0,0,0,0
    .byte 0,0,-1,1,0,0
.text
.p2align 2
stand:
    ADR x9, pl
    scvtf d0, w0
    scvtf d1, w1
    scvtf d2, w2
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    stp d0, d1, [x9, #PL_POS]
    str d2, [x9, #PL_POS+16]
    stp d0, d1, [x9, #PL_PREV]
    str d2, [x9, #PL_PREV+16]
    stp wzr, wzr, [x9, #PL_YAW]
    str xzr, [x9, #PL_VEL]
    str xzr, [x9, #PL_VEL+8]
    str xzr, [x9, #PL_VEL+16]
    ret
ticks:                                      ; as main.s: level, then ours
    ENTER
    mov w19, w0
1:  CKCALL _sv_tick
    ADR x0, _lvl_main
    ldr x9, [x0, #LVL_TIME]
    add x9, x9, #1
    str x9, [x0, #LVL_TIME]
    bl _lvl_tick
    ADR x0, _lvl_main
    CKCALL _bg_tick
    subs w19, w19, #1
    b.ne 1b
    LEAVE
howmany:
    ENTER
    bl _ent_find
    ADR x9, cntype
    str w0, [x9]
    ADR x9, cnt
    str wzr, [x9]
    ADR x0, _lvl_main
    ADR x1, count1
    mov x2, #0
    bl _ent_each
    ADR x9, cnt
    ldr w0, [x9]
    LEAVE
count1:
    ADR x9, cntype
    ldr w9, [x9]
    ldr w10, [x0, #EN_TYPE]
    cmp w9, w10
    b.ne 1f
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 1f
    ADR x9, cnt
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ADR x9, lastent
    str x0, [x9]
1:  ret

hear:                                       ; (cstr, w1 rgb): only what went wrong
    MOV32 w9, 0xff5555
    cmp w1, w9
    b.ne 1f
    stp x29, x30, [sp, #-32]!
    str x0, [sp]
    str x0, [sp, #16]
    CSTR x0, "    chat: %s\n"
    bl _printf
    ldp x29, x30, [sp], #32
1:  ret

; world(): chunks -1..1 with stone at y 60..63, sky light everywhere
world:
    ENTER
    CSTR x0, "minecraft:stone"
    bl _st_find
    mov w23, w0
    mov w19, #-1
1:  mov w20, #-1
2:  mov w0, w19
    mov w1, w20
    bl _chunk_new
    mov x21, x0
    bl _world_insert
    mov w9, #CS_LIT
    str w9, [x21, #CH_STATE]
    MOV32 x0, CH_LIGHT
    add x0, x0, x21
    mov w1, #0xf0
    MOV32 x2, WORLD_H*256
    bl _memset
    mov w22, #0                             ; x | z<<4 | layer<<8
3:  ADR x0, _lvl_main
    and w9, w22, #15
    add w1, w9, w19, lsl #4
    lsr w2, w22, #8
    add w2, w2, #60
    ubfx w9, w22, #4, #4
    add w3, w9, w20, lsl #4
    mov w4, w23
    bl _lvl_raw_set
    add w22, w22, #1
    cmp w22, #1024
    b.ne 3b
    mov x0, x21
    bl _chunk_rescan
    add w20, w20, #1
    cmp w20, #1
    b.le 2b
    add w19, w19, #1
    cmp w19, #1
    b.le 1b
    LEAVE

; the two unit tests of machines/crafter.rs that the running game does not reach slot by slot:
; signal_counts_filled_and_disabled_slots and hoppers_fill_the_smaller_stacks_first
.macro PUT slot, n                          ; n sticks into a slot of the crafter x19
    CSTR x0, "minecraft:stick"
    bl _item_find
    mov w1, w0
    add x0, sp, #16
    mov w2, #\n
    bl _item_set
    mov x0, x19
    mov w1, #\slot
    add x2, sp, #16
    CKCALL _be_set_item
.endm
.macro TAKES slot, want, what
    PUTONE
    mov x0, x19
    mov w1, #\slot
    add x2, sp, #16
    CKCALL _be_accepts
    IS \want, "\what"
.endm
.macro PUTONE
    CSTR x0, "minecraft:stick"
    bl _item_find
    mov w1, w0
    add x0, sp, #16
    mov w2, #1
    bl _item_set
.endm
.macro OFF mask
    mov w9, #\mask
    str w9, [x19, #BEC_OFF]
.endm
.macro SIG n, what
    mov x0, x19
    CKCALL _be_signal
    IS \n, "\what"
.endm
crafter:
    ENTER 16+SK_SIZE
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #32]
    SET 5, 64, -10, crafter
    ADR x0, _lvl_main
    POS 5, 64, -10
    bl _lvl_be
    mov x19, x0
    cmp x0, #0
    COND ne, "a crafter has a block entity"
    cbz x19, 9f
    SIG 0, "an empty crafter gives no signal"
    PUT 0, 3
    OFF 16
    SIG 2, "a filled slot and one that is off"
    OFF 0
    SIG 1, "the slot is on again"
    PUT 0, 2
    PUT 1, 1
    TAKES 0, 0, "slot 0 waits for the smaller stacks after it"
    TAKES 1, 0, "slot 1 waits for the empty one"
    TAKES 2, 1, "an empty slot takes a stick"
    OFF 32
    TAKES 5, 0, "a slot that is off takes nothing"
    mov w20, #2
1:  PUTONE
    mov w9, #2
    str w9, [sp, #16+SK_COUNT]
    mov x0, x19
    mov w1, w20
    add x2, sp, #16
    CKCALL _be_set_item
    add w20, w20, #1
    cmp w20, #9
    b.ne 1b
    ldr w0, [x19, #BEC_OFF]
    IS 0, "an item in a slot switches it on"
    TAKES 1, 1, "the smallest stack takes the next one"
    PUT 2, 64
    TAKES 2, 0, "a full stack takes nothing"
9:  SET 5, 64, -10, air
    LEAVE

FN _main
    ENTER 32
    mov w0, #60
    bl _alarm
    bl crashes
    adrp x0, ___stdoutp@GOTPAGE             ; a crash keeps what was printed before it
    ldr x0, [x0, ___stdoutp@GOTPAGEOFF]
    ldr x0, [x0]
    mov x1, #0
    mov w2, #2                              ; _IONBF
    mov x3, #0
    bl _setvbuf
    CSTR x0, "build/pack/26.4.1.pack"
    mov w1, #4
    bl _access
    cbz w0, 1f
    CSTR x0, "blkgame: SKIP, no build/pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    IS 0, "pack"
    bl _jm_init
    bl _sv_init
    IS 0, "survive"
    mov x0, #0
    CKCALL _bg_init                         ; where survive.s calls it
    IS 0, "blkgame starts"
    bl _bd_reset                            ; the world's border as main.s sets it up
    bl _al_init
    bl _land_init                           ; bees
    bl _stand_init                          ; the tags of armor stands
    bl _hang_init                           ; and of frames and paintings
    mov x0, #0
    CKCALL _bg_init
    IS 0, "and again"
    ADR x9, _sv_use_block_fn
    ADR x10, _bg_use_block
    str x10, [x9]
    ADR x9, _sv_use_item_fn
    ADR x10, _bg_use_item
    str x10, [x9]
    ADR x9, _al_spawning
    str wzr, [x9]
    bl _ui_open
    bl _book_init                           ; _sv_enter resets the recipe book
    ADR x0, pl
    ADR x1, _lvl_main
    bl _sv_enter
    fmov d0, #0.5
    mov w9, #64
    scvtf d1, w9
    fmov d2, #0.5
    ADR x0, pl
    bl _player_init
    ADR x9, _lvl_main
    mov w10, #1
    str w10, [x9, #LVL_AUTH]
    bl world
    CKCALL _gc_init                         ; /give makes the stacks with components
    ADR x9, _save_ws
    mov w10, #1
    str w10, [x9, #WS_COMMANDS]
    ADR x9, _gc_say_fn
    ADR x10, hear
    str x10, [x9]
    ADR x0, pl
    ADR x1, _lvl_main
    CKCALL _gc_enter
    ADR x0, pl
    CKCALL _gm_enter                        ; adventure mode asks its rules
    MODE GM_SURVIVAL
    STAND 0, 64, 0

    bl doors
    bl beds
    bl buckets
    bl tools
    bl tnt
    bl glue
    bl carry
    bl crafter
    bl dispensers
    bl adventure
    bl hives
    bl campfires
    bl sculk
    bl spawners
    bl vaults
    bl trials
    bl remotes
    bl commands
    bl cartcmds
    bl structures
    bl potscene
    bl signs
    CSTR x0, "blkgame"
    bl _t_done
    LEAVE

; ---------------------------------------------------------------- doors, levers, buttons
doors:
    ENTER
    ADR x28, _bx                                ; what BLKOF and GP read
    EMPTY
    HOLD oak_door, 2
    CLICK 2, 63, 2, DU, 1, "a door is placed"
    THERE 2, 64, 2, oak_door, "its lower half"
    THERE 2, 65, 2, oak_door, "its upper half"
    HAND 1, "one door used"
    PROP 2, 64, 2, open, 0, "it is closed"
    CLICK 2, 64, 2, DN, 2, "a click on a door uses it"
    PROP 2, 64, 2, open, 1, "it opens"
    PROP 2, 65, 2, open, 1, "both halves"
    CLICK 2, 65, 2, DN, 2, "a click on the upper half"
    PROP 2, 64, 2, open, 0, "closes it"
    HAND 1, "nothing was placed"

    ; sneaking with something in the hand: placed against it, not opened
    ADR x9, pl
    ldr w10, [x9, #PL_FLAGS]
    orr w10, w10, #PF_SNEAK
    str w10, [x9, #PL_FLAGS]
    HOLD stone, 5
    CLICK 2, 64, 2, DN, 1, "sneaking places"
    THERE 2, 64, 1, stone, "against the door"
    PROP 2, 64, 2, open, 0, "which stays shut"
    ADR x9, pl
    ldr w10, [x9, #PL_FLAGS]
    and w10, w10, #~PF_SNEAK
    str w10, [x9, #PL_FLAGS]
    SET 2, 64, 1, air

    EMPTY
    SET 5, 64, 2, iron_door
    CLICK 5, 64, 2, DN, 0, "an iron door does not answer"

    ; a lever on the floor lights a lamp beside it
    SET 8, 64, 3, redstone_lamp
    HOLD lever
    CLICK 8, 63, 2, DU, 1, "a lever is placed"
    PROP 8, 64, 2, powered, 0, "it is off"
    PROP 8, 64, 3, lit, 0, "the lamp too"
    CLICK 8, 64, 2, DU, 2, "a click on it"
    PROP 8, 64, 2, powered, 1, "turns it on"
    PROP 8, 64, 3, lit, 1, "the lamp lights"

    ; a stone button comes out after 20 ticks
    HOLD stone_button
    CLICK 11, 63, 2, DU, 1, "a button is placed"
    CLICK 11, 64, 2, DU, 2, "it is pressed"
    PROP 11, 64, 2, powered, 1, "it is in"
    TICKS 19
    PROP 11, 64, 2, powered, 1, "still in after 19 ticks"
    TICKS 1
    PROP 11, 64, 2, powered, 0, "out after 20"

    ; adventure mode: doors and levers work, nothing is placed
    MODE 2
    CLICK 2, 64, 2, DN, 2, "an adventure player opens doors"
    PROP 2, 64, 2, open, 1, "it is open"
    HOLD bone_meal, 3
    SET 13, 63, 2, grass_block
    CLICK 13, 63, 2, DU, 0, "but does not use items on blocks"
    HAND 3, "none used"
    MODE GM_SURVIVAL
    LEAVE

; ---------------------------------------------------------------- beds
.macro SPAWNED x, y, z, what
    ADR x9, _sv_vit
    add x9, x9, #VT_SPAWN
    ldp w10, w11, [x9]
    ldp w12, w13, [x9, #8]
    MOV32 w14, \x
    MOV32 w15, \y
    cmp w10, w14
    ccmp w11, w15, #0, eq
    MOV32 w14, \z
    ccmp w12, w14, #0, eq
    ccmp w13, #3, #0, eq                      ; a block's, not /spawnpoint's
    COND eq, "\what", x13
.endm
.macro DAYTIME v
    ADR x9, _lvl_main
    MOV32 x10, \v
    str x10, [x9, #LVL_DAYTIME]
.endm
.macro ISTIME v, what
    ADR x9, _lvl_main
    ldr x0, [x9, #LVL_DAYTIME]
    IS \v, "\what"
.endm
.macro SLEEP n                              ; ticks in bed
    mov w0, #\n
    bl sleepticks
.endm
.macro ASLEEP v, what
    ADR x9, _bg_sleeping
    ldr w0, [x9]
    IS \v, "\what"
.endm
.macro DARK v, what                         ; ticks of the dark over the screen
    ADR x9, _bg_sleep_timer
    ldr w0, [x9]
    IS \v, "\what"
.endm
.macro AT x2, y4, z2, yaw, what             ; x and z in halves, y in ten-thousandths, whole degrees
    MOV32 w0, \x2
    MOV32 w1, \y4
    MOV32 w2, \z2
    MOV32 w3, \yaw
    bl standsat
    CHECK "\what", x1
.endm
.macro BEDTIME what                         ; night, a click on the bed, asleep
    DAYTIME 38000
    CLICK 2, 64, 9, DU, 2, "a click at night"
    ASLEEP 1, "\what"
.endm
.macro COMEBACK want, what
    ADR x0, pl
    ADR x1, home
    CKCALL _bg_respawn
    IS \want, "\what"
.endm
sleepticks:
    ENTER
    mov w19, w0
1:  bl _bg_sleep_tick
    subs w19, w19, #1
    b.ne 1b
    LEAVE
; (w0 2x, w1 10000y, w2 2z, w3 yaw) -> x0 1 when the player is there within a thousandth, x1 which one is off
standsat:
    ADR x9, pl
    scvtf d0, w0
    scvtf d1, w1
    scvtf d2, w2
    scvtf d3, w3
    fmov d4, #0.5
    fmul d0, d0, d4
    fmul d2, d2, d4
    ldr d4, tenthou
    fdiv d1, d1, d4
    ldp d4, d5, [x9, #PL_POS]
    ldr d6, [x9, #PL_POS+16]
    ldr s7, [x9, #PL_YAW]
    fcvt d7, s7
    ldr d16, near
    mov x0, #1
    mov x1, #0
    fabd d0, d0, d4
    fcmp d0, d16
    b.gt 1f
    mov x1, #1
    fabd d1, d1, d5
    fcmp d1, d16
    b.gt 1f
    mov x1, #2
    fabd d2, d2, d6
    fcmp d2, d16
    b.gt 1f
    mov x1, #3
    fabd d3, d3, d7
    fcmp d3, d16
    b.gt 1f
    ret
1:  mov x0, #0
    ret
.p2align 3
near: .double 0.001
tenthou: .double 10000
home: .double 100.5, 70, 100.5
beds:
    ENTER
    ADR x28, _bx                                ; what BLKOF and GP read
    STAND 0, 64, 8
    HOLD red_bed
    CLICK 2, 63, 8, DU, 1, "a bed is placed"      ; looking south: the head is one further south
    THERE 2, 64, 8, red_bed, "its foot"
    THERE 2, 64, 9, red_bed, "its head"
    EMPTY
    ; day: the respawn point is set, the night is not skipped
    DAYTIME 1000
    CLICK 2, 64, 8, DU, 2, "a click on the bed"
    SPAWNED 2, 64, 9, "the respawn point is its head"
    ISTIME 1000, "nobody sleeps by day"
    ; night, 13000 + 24000: the next morning is 48000
    DAYTIME 38000
    ADR x0, _lvl_main
    bl _lvl_tick                              ; the sky darkens with the clock
    DAYTIME 38000
    CLICK 2, 64, 9, DU, 2, "at night"
    ASLEEP 1, "the player lies down"
    AT 5, 646875, 19, -180, "in the bed, 0.125 above it, looking to its foot"   ; 64 + 9/16 + 1/8 = 64.6875
    PROP 2, 64, 9, occupied, 1, "the pillow is taken"
    PROP 2, 64, 8, occupied, 1, "and the foot"
    SLEEP 99
    ASLEEP 1, "still asleep after 99 ticks"
    DARK 99, "it has grown dark"
    ISTIME 38000, "and is night"
    SLEEP 1
    ISTIME 48000, "it is morning after 100"
    ASLEEP 0, "the player is up"
    DARK 100, "the dark begins to clear"
    ; the pillow is at 2, 64, 9, facing south. Looking south from it, west of it is the side one gets up on
    AT 3, 640000, 19, -90, "beside the pillow, looking at it"
    PROP 2, 64, 9, occupied, 0, "the bed is free"
    PROP 2, 64, 8, occupied, 0, "both halves"
    SLEEP 9
    DARK 109, "nearly clear"
    SLEEP 1
    DARK 0, "clear"
    ; what is in the way: the next place is beside the foot
    SET 1, 64, 9, stone
    STAND 0, 64, 8
    BEDTIME "asleep again"
    SLEEP 5
    ADR x9, pl
    mov w10, #IN_SNEAK
    str w10, [x9, #PL_INPUT]
    SLEEP 1
    ADR x9, pl
    str wzr, [x9, #PL_INPUT]
    ASLEEP 0, "sneaking gets the player up"
    ISTIME 38000, "at night"
    DARK 100, "slowly clear"
    AT 3, 640000, 17, -45, "beside the foot, looking at the pillow"
    ; danger there: the other side comes before a place in the fire
    SET 1, 63, 8, magma_block
    SET 1, 63, 7, magma_block
    STAND 3, 64, 7
    BEDTIME "asleep a third time"
    mov w0, #0
    CKCALL _bg_wake
    AT 5, 640000, 15, 0, "not on magma: behind the foot"
    SET 1, 63, 8, stone
    SET 1, 63, 7, stone
    SET 1, 64, 9, air
    ; a hit
    STAND 0, 64, 8
    BEDTIME "asleep before a hit"
    SLEEP 3
    ADR x9, _sv_vit
    mov w10, #10
    str w10, [x9, #VT_HURTTIME]
    SLEEP 1
    ASLEEP 0, "a hit wakes"
    DARK 0, "at once"
    AT 3, 640000, 19, -90, "and puts the player beside the bed"
    ADR x9, _sv_vit
    str wzr, [x9, #VT_HURTTIME]
    ; day comes by itself
    BEDTIME "asleep before dawn"
    DAYTIME 24000
    ADR x0, _lvl_main
    bl _lvl_tick
    SLEEP 1
    ASLEEP 0, "daylight wakes"
    ; coming back to life
    STAND 30, 64, 30
    COMEBACK 1, "the bed stands"
    AT 3, 640000, 19, -90, "life goes on beside it"
    ADR x9, _sv_vit
    mov w10, #1
    str w10, [x9, #VT_SPAWN+12]
    COMEBACK 1, "a forced place that is a bed"
    AT 3, 640000, 19, -90, "counts as one"
    ; a monster within 8 blocks keeps the player awake, not in creative mode
    DAYTIME 38000
    CSTR x0, "minecraft:zombie"
    bl _ent_find
    mov w1, w0
    ADR x0, _lvl_main
    fmov d0, #6.5
    mov w9, #64
    scvtf d1, w9
    fmov d2, #9.5
    bl _ent_spawn
    mov x19, x0
    CLICK 2, 64, 9, DU, 2, "with a zombie near"
    ISTIME 38000, "there is no sleep"
    MODE GM_CREATIVE
    CLICK 2, 64, 9, DU, 2, "in creative mode"
    ASLEEP 1, "it does not matter"
    mov w0, #1
    bl _bg_wake
    MODE GM_SURVIVAL
    mov x0, x19
    mov w1, #0
    bl _ent_remove
    ; too far away
    STAND 9, 64, 9
    DAYTIME 38000
    CLICK 2, 64, 9, DU, 2, "from 7 blocks"
    ASLEEP 0, "it is too far"
    ; the bed breaks under the sleeper
    STAND 0, 64, 8
    BEDTIME "asleep in a bed that breaks"
    SET 2, 64, 9, air
    SLEEP 1
    ASLEEP 0, "without a bed one wakes"
    DARK 0, "at once"
    AT 5, 646875, 19, 0, "and stays there"
    ; dead and the bed gone
    ADR x9, _sv_vit
    mov w10, #3
    str w10, [x9, #VT_SPAWN+12]
    COMEBACK 2, "the bed is gone"
    AT 201, 700000, 201, 0, "so it is the world's spawn"
    COMEBACK 0, "and the place is forgotten"
    ; /spawnpoint: where nothing is in the way
    ADR x9, _sv_vit
    add x9, x9, #VT_SPAWN
    mov w10, #2
    mov w11, #64
    stp w10, w11, [x9]
    mov w10, #9
    mov w11, #1
    stp w10, w11, [x9, #8]
    COMEBACK 1, "a forced place in the air"
    AT 5, 641000, 19, 0, "a tenth above its floor"
    SET 2, 65, 9, stone
    COMEBACK 2, "not in a block"
    SET 2, 65, 9, air
    ; a respawn anchor, in the Nether only
    CSTR x0, "minecraft:respawn_anchor"
    bl _st_find
    SP w0, charges, #2
    mov w4, w0
    ADR x0, _lvl_main
    POS 2, 64, 9
    mov w5, #UPD_ALL
    CKCALL _lvl_set
    ADR x9, _sv_vit
    add x9, x9, #VT_SPAWN
    mov w10, #2
    mov w11, #64
    stp w10, w11, [x9]
    mov w10, #9
    mov w11, #3
    stp w10, w11, [x9, #8]
    ADR x9, _sv_vit
    mov w10, #1
    str w10, [x9, #380]
    COMEBACK 0, "a place in another level"
    ADR x9, _lvl_main
    str w10, [x9, #LVL_DIM]
    mov w10, #1
    str w10, [x9, #LVL_DIM]
    COMEBACK 1, "an anchor with two charges"
    AT 5, 640000, 17, 0, "north of it, looking at it"
    PROP 2, 64, 9, charges, 1, "it has one left"
    SET 2, 64, 8, stone
    COMEBACK 1, "the last charge"
    AT 3, 640000, 19, -90, "west of it now"
    PROP 2, 64, 9, charges, 0, "it is empty"
    COMEBACK 2, "without a charge the place is lost"
    ADR x9, _lvl_main
    str wzr, [x9, #LVL_DIM]
    ADR x9, _sv_vit
    str wzr, [x9, #380]
    SET 2, 64, 8, air
    SET 2, 64, 9, air
    ; the eyes sank into the bed and are the player's own tick's again
    ADR x9, pl
    ldr s0, [x9, #PL_EYE]
    fmov s1, #0.5
    fcmp s0, s1
    COND lt, "the eyes lay low"
    MOV32 w10, 0x3fcf5c29                     ; 1.62
    stp w10, w10, [x9, #PL_EYE]
    LEAVE

; ---------------------------------------------------------------- buckets
buckets:
    ENTER
    ADR x28, _bx                                ; what BLKOF and GP read
    STAND -8, 64, 0
    HOLD water_bucket
    CLICK -8, 63, 2, DU, 3, "water is poured"
    THERE -8, 64, 2, water, "it is there"
    SLOT 0, bucket, 1, "the bucket is empty"
    ; the block behind the source is aimed at, the ray from the eyes finds the source: look down at it
    ADR x9, pl
    MOV32 w10, 0x42200000                       ; pitch 40: 1.62 down at 1.93, in cell z 2 above the floor
    str w10, [x9, #PL_PITCH]
    HOLD bucket, 16
    CLICK -8, 63, 2, DU, 3, "an empty bucket fills"
    THERE -8, 64, 2, air, "the source is gone"
    SLOT 0, bucket, 15, "one of 16"
    SLOT 1, water_bucket, 1, "a full one beside it"
    ; flowing water cannot be taken
    TICKS 10
    ; a full inventory: thrown
    ADR x9, pl
    str wzr, [x9, #PL_PITCH]
    COUNT item, 0, "no items lie about"
    HOLD bucket, 16
    CSTR x0, "minecraft:stone"
    bl _item_find
    mov w20, w0
    mov w19, #1
1:  ADR x0, _sv_inv
    add x0, x0, x19, lsl #5
    mov w1, w20
    mov w2, #64
    bl _item_set
    add w19, w19, #1
    cmp w19, #36
    b.ne 1b
    SET -8, 64, 2, lava
    ADR x9, pl
    MOV32 w10, 0x42200000
    str w10, [x9, #PL_PITCH]
    CLICK -8, 63, 2, DU, 3, "with a full inventory"
    THERE -8, 64, 2, air, "the lava is taken"
    SLOT 0, bucket, 15, "one bucket used"
    COUNT item, 1, "the full one is thrown"
    ADR x9, lastent
    ldr x0, [x9]
    mov w1, #0
    bl _ent_remove
    ; creative: the bucket stays full
    MODE GM_CREATIVE
    HOLD lava_bucket
    CLICK -8, 63, 3, DU, 3, "creative lava"
    THERE -8, 64, 3, lava, "is there"
    SLOT 0, lava_bucket, 1, "the bucket is still full"
    HOLD bucket
    SET -8, 64, 3, air
    SET -8, 64, 2, water
    CLICK -8, 63, 2, DU, 3, "creative fill"
    SLOT 0, bucket, 1, "the empty one stays"
    SLOT 1, water_bucket, 1, "a full one comes"
    SET -8, 64, 2, water
    CLICK -8, 63, 2, DU, 3, "once more"
    SLOT 2, air, 0, "but only one"
    MODE GM_SURVIVAL
    ; lily pads and frogspawn go on the water their own ray meets, not on the block behind it (use_hand.rs)
    SET -8, 64, 2, water
    HOLD lily_pad, 2
    CLICK -8, 63, 2, DU, 3, "a lily pad is laid on water"
    THERE -8, 65, 2, lily_pad, "above the source"
    THERE -8, 64, 2, water, "which stays"
    SLOT 0, lily_pad, 1, "one is used"
    SET -8, 65, 2, air
    HOLD frogspawn
    CLICK -8, 63, 2, DU, 3, "frogspawn too"
    THERE -8, 65, 2, frogspawn, "above the source"
    SLOT 0, air, 0, "it is used up"
    SET -8, 65, 2, air
    SET -8, 64, 2, air
    HOLD lily_pad
    CLICK -8, 63, 2, DU, 3, "on land it is refused"
    THERE -8, 64, 2, air, "nothing is there"
    SLOT 0, lily_pad, 1, "it is not used"
    SET -8, 64, 2, water
    ; off hand
    HOLD water_bucket, 1, 1
    SET -8, 64, 2, air
    CLICK -8, 63, 2, DU, 3, "the off hand pours too"
    THERE -8, 64, 2, water, "it is there"
    SLOT 40, bucket, 1, "its bucket is empty"
    ; adventure
    MODE 2
    HOLD bucket
    CLICK -8, 63, 2, DU, 0, "not in adventure mode"
    THERE -8, 64, 2, water, "it is still there"
    MODE GM_SURVIVAL
    ; powder snow is placed and leaves the bucket
    ADR x9, pl
    str wzr, [x9, #PL_PITCH]
    HOLD powder_snow_bucket
    CLICK -11, 63, 2, DU, 3, "powder snow"
    THERE -11, 64, 2, powder_snow, "is there"
    SLOT 0, bucket, 1, "its bucket is empty"
    ; a fish comes out with its water
    HOLD cod_bucket
    CLICK -13, 63, 2, DU, 3, "a cod bucket"
    THERE -13, 64, 2, water, "pours water"
    COUNT cod, 1, "and a cod"
    ADR x9, lastent
    ldr x0, [x9]
    mov w1, #0
    bl _ent_remove
    SET -13, 64, 2, air
    SET -8, 64, 2, air
    ; in the air: _bg_use_air reaches over nothing to water 4 blocks away
    SET -8, 65, 4, water
    HOLD bucket
    ADR x9, eye
    MOV64 x10, 0xc01e000000000000               ; -7.5
    str x10, [x9]
    MOV64 x10, 0x4050600000000000               ; 65.5
    str x10, [x9, #8]
    MOV64 x10, 0x3fe0000000000000               ; 0.5
    str x10, [x9, #16]
    fmov d0, #1.0
    stp xzr, xzr, [x9, #24]
    str d0, [x9, #40]
    ADR x0, _lvl_main
    mov x1, x9
    add x2, x9, #24
    mov w3, #0
    CKCALL _bg_use_air
    IS 1, "a bucket in the air"
    THERE -8, 65, 4, air, "takes the water it looks at"
    SLOT 0, water_bucket, 1, "it is full"
    TICKS 60                                    ; what flowed is gone
    LEAVE
.zerofill __DATA,__bss,eye,48,3

; ---------------------------------------------------------------- hoe, bone meal, flint and steel
tools:
    ENTER
    ADR x28, _bx                                ; what BLKOF and GP read
    STAND -8, 64, -8
    SET -8, 63, -6, dirt
    HOLD iron_hoe
    CLICK -8, 63, -6, DU, 3, "a hoe tills"
    THERE -8, 63, -6, farmland, "dirt to farmland"
    WEAR 1, "the hoe wears by one"
    CLICK -8, 63, -6, DU, 0, "farmland not again"
    WEAR 1, "no wear for nothing"
    ; seeds, then bone meal grows them by 2 to 5
    HOLD wheat_seeds, 2
    CLICK -8, 63, -6, DU, 1, "seeds"
    THERE -8, 64, -6, wheat, "are planted"
    HOLD bone_meal, 2
    CLICK -8, 64, -6, DU, 3, "bone meal"
    HAND 1, "one used"
    STATE -8, 64, -6
    GP w0, age
    cmp w0, #2
    ccmp w0, #5, #2, hs
    COND ls, "2 to 5 stages", x0
    HOLD bone_meal, 2
    CLICK -10, 63, -6, DU, 0, "bone meal does nothing on stone"
    HAND 2, "none used"
    ; flint and steel
    HOLD flint_and_steel
    CLICK -12, 63, -6, DU, 3, "flint and steel"
    THERE -12, 64, -6, fire, "makes fire"
    WEAR 1, "it wears by one"
    SET -12, 64, -6, air
    HOLD diamond_axe
    SET -12, 64, -6, oak_log
    CLICK -12, 64, -6, DU, 3, "an axe"
    THERE -12, 64, -6, stripped_oak_log, "strips a log"
    ; a shield in the off hand comes first
    SET -12, 64, -6, oak_log
    HOLD diamond_axe
    CSTR x0, "minecraft:shield"
    bl _item_find
    mov w1, w0
    ADR x0, _sv_inv
    add x0, x0, #40*SK_SIZE
    mov w2, #1
    bl _item_set
    POS -12, 64, -6
    mov w4, #DU
    bl aim
    ADR x0, _lvl_main
    ADR x1, ht
    mov w2, #0
    CKCALL _bg_use_item
    IS 0, "with a shield the axe does nothing"
    THERE -12, 64, -6, oak_log, "the log keeps its bark"
    HOLD iron_shovel
    SET -14, 63, -6, grass_block
    CLICK -14, 63, -6, DU, 3, "a shovel"
    THERE -14, 63, -6, dirt_path, "makes a path"
    LEAVE

; ---------------------------------------------------------------- TNT
tnt:
    ENTER
    ADR x28, _bx                                ; what BLKOF and GP read
    STAND 8, 64, -8
    HOLD tnt, 2
    CLICK 8, 63, -6, DU, 1, "TNT is placed"
    HOLD flint_and_steel
    MODE 2
    CLICK 8, 64, -6, DU, 2, "an adventure player only swings"
    THERE 8, 64, -6, tnt, "the TNT stays"
    WEAR 0, "no wear"
    MODE GM_SURVIVAL
    ADR x9, _xpl_rules
    ldr w10, [x9]
    bic w10, w10, #16
    str w10, [x9]
    CLICK 8, 64, -6, DU, 3, "tnt_explodes off: a fire on top"
    THERE 8, 65, -6, fire, "is lit"
    THERE 8, 64, -6, tnt, "the TNT stays"
    ADR x9, _xpl_rules
    ldr w10, [x9]
    orr w10, w10, #16
    str w10, [x9]
    SET 8, 65, -6, air
    HOLD fire_charge, 2
    CLICK 8, 64, -6, DU, 2, "a fire charge lights it"
    HAND 1, "and is used up"
    COUNT tnt, 1, "it burns"
    SET 8, 64, -6, tnt
    HOLD flint_and_steel
    CLICK 8, 64, -6, DU, 2, "flint and steel too"
    THERE 8, 64, -6, air, "the block is gone"
    COUNT tnt, 2, "two burn"
    WEAR 1, "the lighter wears"
    ; redstone lights it too
    SET 11, 64, -6, tnt
    SET 11, 64, -5, redstone_block
    THERE 11, 64, -6, air, "power lights TNT"
    COUNT tnt, 3, "three burn"
    STAND -14, 64, 14
    TICKS 81
    COUNT tnt, 0, "after 80 ticks they are gone"
    THERE 8, 63, -6, air, "and have blown up the floor"
    LEAVE

; ---------------------------------------------------------------- mining, viewers, plates, detectors, leaving
.macro CALL3 f, x, y, z, w3=0               ; the exports that take the place in w0-w2
    MOV32 w0, \x
    MOV32 w1, \y
    MOV32 w2, \z
    mov w3, #\w3
    CKCALL \f
.endm
glue:
    ENTER
    ADR x28, _bx
    STAND 0, 64, 0
    ; hitting redstone ore lights it
    SET 3, 64, -3, redstone_ore
    CALL3 _bg_mine_start, 3, 64, -3
    PROP 3, 64, -3, lit, 1, "a hit redstone ore glows"
    ; breaking half a door takes the other; the ice of a survival player leaves water
    HOLD oak_door
    CLICK 6, 63, 5, DU, 1, "a door"
    CALL3 _bg_break, 6, 65, 5
    BLKOF w0, w0
    mov w19, w0
    CSTR x0, "minecraft:oak_door"
    bl _blk_find
    cmp w0, w19
    COND eq, "the broken state is a door"
    THERE 6, 64, 5, air, "its other half goes too"
    THERE 6, 65, 5, air, "and itself"
    SET 6, 64, 5, dandelion
    CALL3 _bg_break, 6, 63, 5, 2
    THERE 6, 64, 5, air, "a flower without ground pops"
    SET 6, 63, 5, stone
    ; a trapped chest gives as much power as there are viewers, a barrel opens
    SET 9, 64, 5, trapped_chest
    SET 9, 65, 5, redstone_wire
    SET 10, 64, 5, redstone_lamp
    CALL3 _bg_viewers, 9, 64, 5, 1
    PROP 10, 64, 5, lit, 1, "an opened trapped chest gives power"
    CALL3 _bg_viewers, 9, 64, 5, 0
    TICKS 5
    PROP 10, 64, 5, lit, 0, "a closed one none"
    SET 12, 64, 5, barrel
    CALL3 _bg_viewers, 12, 64, 5, 1
    PROP 12, 64, 5, open, 1, "a barrel shows that it is open"
    CALL3 _bg_viewers, 12, 64, 5, 0
    PROP 12, 64, 5, open, 0, "and closed"
    ; the player on a plate
    SET 0, 64, 0, stone_pressure_plate
    TICKS 1
    PROP 0, 64, 0, powered, 1, "a plate feels the player"
    STAND -5, 64, 0
    TICKS 21
    PROP 0, 64, 0, powered, 0, "and lets go"
    ; a detector under the open sky at noon: 15 (hw blocks daylight_detector), asked every 20 ticks
    SET -5, 64, 5, daylight_detector
    DAYTIME 6000
    TICKS 40
    PROP -5, 64, 5, power, 15, "a detector at noon"
    DAYTIME 18000
    TICKS 40
    PROP -5, 64, 5, power, 0, "at midnight"
    ; a shulker box keeps what is in the stack
    HOLD purple_shulker_box
    CLICK -5, 63, 8, DU, 1, "a shulker box is placed"
    ADR x0, _lvl_main
    POS -5, 64, 8
    ADR x4, _sv_inv
    CKCALL _bg_placed
    ; piston: a moving one shoves the player on
    SET -10, 64, 8, stone
    bl _t_pistonshape
    bl _t_pushes
    bl _t_sulfur
    bl _t_use
    bl _t_guests
    bl _t_heights
    bl _t_hatch
    bl _t_levels
    bl _t_hitdir
    ADR x0, _lvl_main
    CKCALL _bg_leave
    TICKS 1
    LEAVE

; ---------------------------------------------------------------- two levels loaded
; What my modules keep of a level is listed in their _xxx_level tables and changes places with another level's
.section __DATA,__const
.p2align 3
lvtabs: .quad _bg_level, _blk_level, _sculk_level, _grow_level, 0
lvseats: .quad _bg_seat, _sculk_seat, 0
.set LVROOM, 16384
.zerofill __DATA,__bss,lvother,LVROOM,4     ; the other level: nothing at first
.text
.p2align 2
; lvswap() -> w0 bytes of all tables, each part from a multiple of 16
lvswap:
    ADR x10, lvtabs
    ADR x0, lvother
1:  ldr x11, [x10], #8
    cbz x11, 9f
2:  ldr x12, [x11], #8
    cbz x12, 1b
    ldr x13, [x11], #8
3:  ldrb w14, [x12]
    ldrb w15, [x0]
    strb w14, [x0], #1
    strb w15, [x12], #1
    subs x13, x13, #1
    b.ne 3b
    add x0, x0, #15
    and x0, x0, #~15
    b 2b
9:  ADR x9, lvother
    sub x0, x0, x9
    ret
; lvshared() -> w0 how many parts of the tables overlap with one of a seat
lvshared:
    mov w0, #0
    ADR x10, lvtabs
1:  ldr x11, [x10], #8
    cbz x11, 9f
2:  ldp x12, x13, [x11], #16
    cbz x12, 1b
    add x13, x13, x12
    ADR x14, lvseats
3:  ldr x15, [x14], #8
    cbz x15, 2b
4:  ldp x16, x17, [x15], #16
    cbz x16, 3b
    add x17, x17, x16
    cmp x12, x17
    ccmp x16, x13, #2, lo
    cinc w0, w0, lo
    b 4b
9:  ret
.macro CMPOUT put, want, what                ; what the comparator at 5,64,5 gives off, after putting it there (-1: only look)
.if \put >= 0
    ADR x0, _lvl_main
    POS 5, 64, 5
    mov w4, #\put
    CKCALL _blk_comparator
.endif
    ADR x0, _lvl_main
    POS 5, 64, 5
    mov w4, #-1
    CKCALL _blk_comparator
    IS \want, "\what"
.endm
_t_levels:
    ENTER
    bl skclean
    bl lvshared
    IS 0, "nothing in the tables of a level is one player's"
    SET 5, 64, 5, comparator
    CMPOUT 7, 7, "a comparator gives off 7"
    bl lvswap
    cmp w0, #LVROOM
    COND ls, "the tables fit into the test's room"
    CMPOUT -1, 0, "in the other level nothing is known of it"
    CMPOUT 3, 3, "and one at the same place has its own"
    bl lvswap
    CMPOUT -1, 7, "back in the first level: still 7"
    bl lvswap
    CMPOUT -1, 3, "and in the other still 3"
    ; the other one is closed while the player sleeps in the first
    ADR x9, _bg_sleeping
    mov w10, #1
    str w10, [x9]
    ADR x9, _bg_sleep_timer
    mov w10, #5
    str w10, [x9]
    CKCALL _bg_level_end
    CMPOUT -1, 0, "a closed level keeps nothing"
    ASLEEP 1, "and the player sleeps on"
    ADR x9, _bg_sleep_timer
    ldr w0, [x9]
    IS 5, "as long as before"
    ADR x9, _bg_sleeping
    str wzr, [x9]
    ADR x9, _bg_sleep_timer
    str wzr, [x9]
    bl lvswap
    CMPOUT -1, 7, "and the first level is as it was"
    ; the warden's warnings are the player's: once a tick, in the level they are in
    ADR x9, _sculk_warn
    mov w10, #50
    str w10, [x9, #8]
    ADR x0, _lvl_main
    CKCALL _sculk_tick
    ADR x9, _sculk_warn
    ldr w0, [x9, #8]
    IS 49, "a tick of the player's level counts for the warning"
    ADR x9, _ent_g
    ldr x19, [x9, #G_PLEVEL]
    str xzr, [x9, #G_PLEVEL]
    ADR x0, _lvl_main
    CKCALL _sculk_tick
    ADR x9, _ent_g
    str x19, [x9, #G_PLEVEL]
    ADR x9, _sculk_warn
    ldr w0, [x9, #8]
    IS 49, "a tick of another level does not"
    ADR x9, _sculk_warn
    str wzr, [x9, #8]
    SET 5, 64, 5, air
    LEAVE

; ---------------------------------------------------------------- what a moving piston stops
; piston_shape.rs collision_shape by hand: a block at progress p is p-1 along the way when it goes out and 1-p back. The
; extended base is 12/16 high, the head 4/16 thick at its front, its arm the 4/16 in the middle.
.zerofill __DATA,__bss,pbox,48,3
.macro PMOVES state, dir, bits, p10         ; the only one: at 40,100,40, progress in tenths
    ADR x28, _bx
    ADR x0, _lvl_main
    str x0, [x28, #BX_LVL]
    POS 40, 100, 40
    PK x0, w1, w2, w3
    bl _bx_piston_gone
    CSTR x0, "\state"
    bl _st_find
    mov w4, w0
    ADR x0, _lvl_main
    POS 40, 100, 40
    mov w5, #\dir
    mov w6, #\bits
    mov w9, #\p10
    ucvtf s0, w9
    fmov s1, #10.0
    fdiv s0, s0, s1
    bl _blk_piston_load
.endm
.macro PHITS x, y, z, want, what            ; boxes at that point, in 32nds from the cell's corner
    ADR x1, pbox
    mov x9, #\x
    PCOORD 40, 0
    mov x9, #\y
    PCOORD 100, 8
    mov x9, #\z
    PCOORD 40, 16
    ADR x0, _lvl_main
    mov x2, #0
    mov w3, #1
    mov x4, #0
    CKCALL _blk_pistonboxes
    IS \want, "\what"
.endm
.macro PCOORD at, off
    scvtf d0, x9
    fmov d1, #31.0
    fmov d2, #1.0
    fadd d1, d1, d2
    fdiv d0, d0, d1
    mov w9, #\at
    scvtf d2, w9
    fadd d0, d0, d2
    LITERAL_EPS d1
    fsub d2, d0, d1
    fadd d3, d0, d1
    str d2, [x1, #\off]
    str d3, [x1, #\off+24]
.endm
.macro LITERAL_EPS d
    fmov \d, #0.125
    fmul \d, \d, \d
.endm
FN _t_pistonshape
    ENTER
    PMOVES "minecraft:stone", DU, 1, 5
    PHITS 16, 14, 16, 1, "a block half way up: its upper half"
    PHITS 16, 18, 16, 0, "not above it"
    PHITS 16, -14, 16, 1, "its lower half, in the cell below"
    PHITS 16, -18, 16, 0, "not below that"
    ADR x9, _blk_pushdir
    mov w10, #DU+1
    str w10, [x9]
    PHITS 16, 14, 16, 0, "it does not stop what it pushes up"
    ADR x9, _blk_pushdir
    mov w10, #DN+1
    str w10, [x9]
    PHITS 16, 14, 16, 1, "but what another pushes north"
    PMOVES "minecraft:piston[facing=up,extended=false]", DU, 2, 0
    ADR x9, _blk_pushdir
    str wzr, [x9]
    PHITS 3, 20, 3, 1, "a piston going back: the base"
    PHITS 3, 28, 3, 0, "beside the arm is air"
    PHITS 16, 40, 16, 1, "the arm"
    PHITS 3, 60, 3, 1, "the head, a block up"
    PHITS 3, 68, 3, 0, "nothing on it"
    ADR x9, _blk_pushdir
    mov w10, #DD+1
    str w10, [x9]
    PHITS 3, 60, 3, 0, "pushed down: no head"
    PHITS 3, 20, 3, 1, "the base stays"
    ADR x9, _blk_pushdir
    str wzr, [x9]
    PMOVES "minecraft:stone", DE, 0, 5
    PHITS 40, 16, 16, 1, "one pulled back west: half in the next cell"
    PHITS 12, 16, 16, 0, "not in the near half of its own"
    ADR x28, _bx
    POS 40, 100, 40
    PK x0, w1, w2, w3
    bl _bx_piston_gone
    ADR x9, _blk_npistons
    ldr w0, [x9]
    IS 0, "none moves any more"
    LEAVE

; ---------------------------------------------------------------- what a moving piston does to who is in its way
; Numbers: the tests of hc/game/blocks/piston_push.rs (named below); what is not named there is worked out by hand from it
.macro MOVING x, y, z, state, dir           ; a block on its first half step there, one that extends
    CMD "/setblock \x \y \z moving_piston[facing=\dir]"
    CSTR x0, "\state"
    bl _st_find
    mov w4, w0
    ADR x0, _lvl_main
    POS \x, \y, \z
.ifc \dir, down
    mov w5, #DD
.else
    mov w5, #DE
.endif
    mov w6, #1
    movi d0, #0
    bl _blk_piston_load
.endm
.macro HALFSTEP                             ; the moving blocks go on, entities do not tick
    ADR x0, _lvl_main
    ldr x9, [x0, #LVL_TIME]
    add x9, x9, #1
    str x9, [x0, #LVL_TIME]
    CKCALL _bg_tick
.endm
.macro CMD text
    CSTR x0, "\text"
    CKCALL _gc_line
.endm
.macro CLEAN                                ; the place of these tests, x 4..14 y 98..110 z 2..14
    CMD "/kill @e[type=!player]"
    CMD "/fill 4 98 2 14 110 14 air"
    TICKS 21                                ; a mob is gone 20 ticks after it died
.endm
; ---------------------------------------------------------------- the side a block is brushed from
.globl _lvl_data_fn
.zerofill __DATA,__bss,hdtold,4,2           ; how often the block at 5,65,5 was told of
hd_told:                                    ; (BE*), for _lvl_data_fn
    ldp w9, w10, [x0, #BE_POS]
    cmp w9, #5
    b.ne 1f
    cmp w10, #65
    b.ne 1f
    ADR x9, hdtold
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
1:  ret
.macro HITDIR want, what
    ADR x0, _lvl_main
    POS 5, 65, 5
    bl _lvl_be
    CKCALL _bg_hitdir
    IS \want, "\what"
.endm
.macro HDTOLD what                             ; since the last look
    ADR x9, hdtold
    ldr w0, [x9]
    str wzr, [x9]
    cmp w0, #0
    COND ne, "\what"
.endm
_t_hitdir:
    ENTER
    bl skclean
    CMD "/kill @e[type=!player]"         ; one in front of the block would be in the way,
    TICKS 25                                ; for 20 ticks more while it dies
    CMD "/setblock 5 64 5 stone"         ; or it falls
    CMD "/setblock 5 65 5 suspicious_sand{item:{id:'minecraft:diamond',count:1}}"
    STAND 5, 64, 3
    HOLD brush
    HITDIR -1, "nobody has brushed the sand"
    ADR x9, _lvl_data_fn
    ldr x19, [x9]
    ADR x10, hd_told
    str x10, [x9]
    ADR x9, hdtold
    str wzr, [x9]
    ADR x9, pl                              ; standing: an earlier part leaves the eyes in bed
    LF s0, 1.62
    stp s0, s0, [x9, #PL_EYE]
    CLICK 5, 65, 5, DN, 3, "the brush is taken up, without a swing"
    mov w20, #6                             ; only the brush: _sv_tick would find no held button
11: ADR x0, _lvl_main
    CKCALL _bg_tick
    subs w20, w20, #1
    b.ne 11b
    HITDIR DN, "brushed from the north"
    HDTOLD "whoever draws it hears of it"
    ; the button is let go: after 40 ticks it fills up again
    ADR x9, _sv_vit
    str wzr, [x9, #VT_USETICKS]
    TICKS 80
    HITDIR -1, "left alone: no side any more"
    HDTOLD "and that is told too"
    ADR x9, _lvl_data_fn
    str x19, [x9]
    ; a server's word in its saved form
    CMD "/setblock 5 65 5 air"
    CMD "/setblock 5 65 5 suspicious_gravel{hit_direction:4b}"
    HITDIR DW, "what the server says"
    CMD "/setblock 5 65 5 air"
    CMD "/setblock 5 64 5 air"
    EMPTY
    LEAVE

.macro WHO name                             ; x20 = the only one of that type
    COUNT \name, 1, "\name is there"
    ADR x20, lastent
    ldr x20, [x20]
.endm
.macro DBL at, v, what                      ; a double of x20, to the bit
    .section __TEXT,__const
    .p2align 3
Ldbl\@: .double \v
    .text
    ADR x9, Ldbl\@
    ldr x9, [x9]
    ldr x10, [x20, #\at]
    cmp x9, x10
    COND eq, "\what", x10
.endm
.macro LDD d, v
    .section __TEXT,__const
    .p2align 3
Lldd\@: .double \v
    .text
    ADR x9, Lldd\@
    ldr \d, [x9]
.endm
.macro ONGROUND v, what
    ldr w0, [x20, #EN_FLAGS]
    ubfx w0, w0, #1, #1
    IS \v, "\what"
.endm
; TNT at 5.5, y, 5.5 with that speed, on that floor, pushed down half a block (a_pushed_tnt_bounces_on_slime)
.macro DOWNTNT floor, y, vy, y2, vy2
    CLEAN
    CMD "/setblock 5 99 5 \floor"
    MOVING 5, 100, 5, "minecraft:stone", down
    CMD "/summon tnt 5.5 \y 5.5 {fuse:80,Motion:[0.0d,\vy\()d,0.0d]}"
    HALFSTEP
    WHO tnt
    DBL EN_POS+8, \y2, "\floor \y \vy: height"
    DBL EN_VEL+8, \vy2, "\floor \y \vy: speed"
    ONGROUND 1, "\floor \y \vy: on the ground"
.endm
FN _t_pushes
    ENTER
    ; h255_real_honey_piston_lifecycle_clears_mob_ground_before_second_drag
    CLEAN
    CMD "/setblock 5 100 4 piston[facing=east]"
    CMD "/setblock 6 100 4 honey_block"
    CMD "/summon husk 6.5 101 4.5 {NoAI:1b,NoGravity:1b,OnGround:1b}"
    CMD "/setblock 5 100 5 redstone_block"
    TICKS 1
    WHO husk
    DBL EN_POS, 7.0, "honey takes a husk along"
    DBL EN_POS+8, 101.0, "at its height"
    ONGROUND 0, "that ends its stand on the ground"
    TICKS 1
    DBL EN_POS, 7.0, "so the second half step leaves it"
    ; the middle is beside the block, but the block holds it up: it comes along
    CLEAN
    MOVING 7, 100, 4, "minecraft:honey_block", east
    CMD "/summon husk 6.5 101 5.2 {NoAI:1b,NoGravity:1b,OnGround:1b}"
    WHO husk
    ldr w9, [x20, #E_PF]
    bic w9, w9, #PF_SUP
    str w9, [x20, #E_PF]
    HALFSTEP
    DBL EN_POS, 6.5, "beside the honey nothing takes it along"
    CLEAN
    MOVING 7, 100, 4, "minecraft:honey_block", east
    CMD "/summon husk 6.5 101 5.2 {NoAI:1b,NoGravity:1b,OnGround:1b}"
    WHO husk
    ldr w9, [x20, #E_PF]
    orr w9, w9, #PF_SUP
    str w9, [x20, #E_PF]
    add x10, x20, #E_SUP
    mov w9, #7
    mov w11, #100
    stp w9, w11, [x10]
    mov w9, #4
    str w9, [x10, #8]
    HALFSTEP
    DBL EN_POS, 7.0, "held up by the honey it comes"
    ; upwards: 0.51, then what is left of a block and a hundredth
    CLEAN
    CMD "/setblock 7 99 7 piston[facing=up]"
    CMD "/setblock 7 100 7 stone"
    CMD "/summon husk 7.5 101 7.5 {NoAI:1b,NoGravity:1b}"
    CMD "/setblock 8 99 7 redstone_block"
    TICKS 1
    WHO husk
    DBL EN_POS+8, 101.51, "lifted half a block"
    ONGROUND 0, "in the air"
    TICKS 1
    DBL EN_POS+8, 102.01, "and the other half"
    ; a shulker's lid: no limit in a tick, but walls hold (_bg_shove)
.macro SHOVE who, axis, by
    ADR x0, _lvl_main
    mov x1, \who
    mov w2, #\axis
    fmov d0, #\by
    bl _bg_shove
.endm
    CLEAN
    CMD "/fill 4 99 4 12 99 8 stone"
    CMD "/summon husk 6.5 100 5.5 {NoAI:1b,NoGravity:1b}"
    WHO husk
    SHOVE x20, 0, 0.75
    SHOVE x20, 0, 0.75
    DBL EN_POS, 8.0, "shoved twice in a tick, all of it"
    SHOVE x20, 1, 1.0
    DBL EN_POS+8, 101.0, "and up"
    SHOVE x20, 0, -1.0
    DBL EN_POS, 7.0, "and back"
    CMD "/fill 8 100 4 8 102 8 stone"
    SHOVE x20, 0, 2.0
    ldr d0, [x20, #EN_POS]
    LDD d1, 7.7
    fsub d0, d0, d1                     ; half its width of 0.6 before the wall
    fabs d0, d0
    LDD d1, 0.0001
    fcmp d0, d1
    COND mi, "a wall holds it"
    STAND 6, 100, 7
    ADR x9, pl
    ldr d8, [x9, #PL_POS]
    SHOVE xzr, 0, -1.5
    ADR x9, pl
    ldr d0, [x9, #PL_POS]
    fsub d0, d8, d0
    fmov d1, #1.5
    fcmp d0, d1
    COND eq, "the player is shoved too"
    CMD "/fill 4 99 4 12 102 8 air"
    ; a_pushed_tnt_loses_velocity_into_a_wall
    CLEAN
    CMD "/fill 4 99 4 8 99 6 stone"
    CMD "/setblock 6 100 5 stone"
    MOVING 5, 100, 5, "minecraft:stone", east
    CMD "/summon tnt 5.5 100 5.5 {fuse:80,Motion:[0.4d,0.0d,0.0d]}"
    HALFSTEP
    WHO tnt
    DBL EN_VEL, 0.0, "the wall takes its speed"
    ; a_pushed_tnt_bounces_on_slime, y 100 lower than there: 200.00001 has other bits, so that row is not here
    DOWNTNT slime_block, 100.5, -0.4, 100.0, 0.3510000138133766
    DOWNTNT stone, 100.5, -0.4, 100.0, 0.0
    DOWNTNT slime_block, 100.0, -0.4, 100.0, 0.3200000047683716
    DOWNTNT slime_block, 100.5, 0.3, 100.0, 0.0
    ; a_piston_push_of_a_stuck_stand_is_whole_and_clears_the_multiplier
    CLEAN
    MOVING 8, 100, 4, "minecraft:stone", east
    CMD "/summon armor_stand 8.5 100 4.5 {NoGravity:1b}"
    WHO armor_stand
    add x9, x20, #E_STUCK
    fmov d0, #0.25
    stp d0, d0, [x9]
    str d0, [x9, #16]
    str d0, [x20, #EN_VEL]
    HALFSTEP
    DBL EN_POS, 8.76, "the whole push for a stand in a web"
    DBL E_STUCK, 0.0, "the web lets go"
    DBL EN_VEL, 0.0, "and it stands"
    ; slime gives a mob its speed and keeps it on the ground; a stand leaves the ground
    CLEAN
    MOVING 8, 100, 4, "minecraft:slime_block", east
    CMD "/summon armor_stand 8.5 100 4.5 {NoGravity:1b,OnGround:1b}"
    HALFSTEP
    WHO armor_stand
    DBL EN_VEL, 1.0, "slime throws it"
    ; nothing moves a marker stand (displays, interactions and clouds are not in this test program)
    CLEAN
    MOVING 8, 100, 4, "minecraft:stone", east
    CMD "/summon armor_stand 8.5 100 4.5 {NoGravity:1b,Marker:1b}"
    HALFSTEP
    WHO armor_stand
    DBL EN_POS, 8.5, "a marker stays"
    ; a plate the push brings a stand onto
    CLEAN
    CMD "/setblock 9 99 4 stone"
    CMD "/setblock 9 100 4 stone_pressure_plate"
    MOVING 8, 100, 4, "minecraft:stone", east
    CMD "/summon armor_stand 8.6 100 4.5 {NoGravity:1b}"
    HALFSTEP
    HALFSTEP
    PROP 9, 100, 4, powered, 1, "a plate feels who is pushed onto it"
.ifdef GHAST                                ; build.sh sets it once animal_water_ghast.s is in the Makefile
    ; a dried ghast in water, at its fourth tick: a ghastling, the way the block looked (ghasts.rs spawn_ghastling)
    CLEAN
    CMD "/setblock 8 100 4 dried_ghast[hydration=3,waterlogged=true,facing=east]"
    CSTR x0, "minecraft:dried_ghast"
    bl _blk_find
    mov w4, w0
    ADR x0, _lvl_main
    POS 8, 100, 4
    CKCALL _blk_tick
    WHO happy_ghast
    DBL EN_POS, 8.5, "it hatches in the middle"
    ldr s0, [x20, #EN_YAW]
    fcvtzs w0, s0
    IS 270, "and looks east"
    ldr w0, [x20, #EN_FLAGS]
    tst w0, #EF2_BABY
    COND ne, "a young one", x0
    THERE 8, 100, 4, water, "its water stays"
.else
    CSTR x0, "SKIP the ghastling: animal_water_ghast.s is not in the game yet\n"
    bl _printf
.endif
    ; a cactus beside the way of a cart: one point of damage, ten times that in its record (VehicleEntity.hurtServer)
    CLEAN
    CMD "/setblock 8 99 4 sand"
    CMD "/setblock 8 100 4 cactus"
    MOVING 7, 100, 4, "minecraft:stone", east
    CMD "/summon minecart 7.5 100 4.5 {NoGravity:1b}"
    HALFSTEP
    WHO minecart
    ldr s0, [x20, #EN_DATA0+16]               ; V_DMG of vehicle.s
    fcvtns w0, s0
    IS 10, "a cactus pricks a cart that is pushed into it"
    CLEAN
    LEAVE

; ---------------------------------------------------------------- potent sulfur
; What it waits is worked out in Python from horizon-core/src/random.rs and G geyser_positional: at 8 100 8 with seed 0 a dormant
; one 28 s with one block of water, an erupting one 2; with seed 1 and three blocks of water 46 s. The rest is by hand from potent_sulfur.rs
.set TSU_COUNT, 64
.macro TRSAVED key, v, what                   ; a number of BE_RAW
    mov x0, sp
    mov x1, x19
    CSTR x2, "\key"
    bl _bg_rawget
    mov x0, sp
    bl _nbtr_int
    IS \v, "\what"
.endm
.macro AUTH v
    ADR x9, _lvl_main
    mov w10, #\v
    str w10, [x9, #LVL_AUTH]
.endm
.macro CTICKS n                             ; ticks of a server's client; the time stands still
    mov w0, #\n
    bl cticks
.endm
.macro SUTICK time                          ; one tick of its entity at that time: x19 BE*
    ADR x9, _lvl_main
    MOV32 w10, \time
    str x10, [x9, #LVL_TIME]
    mov x0, x19
    CKCALL _sulfur_be_tick
.endm
.macro SUBE                                 ; x19 = its BE*, w0 1 when there is one
    ADR x0, _lvl_main
    POS 8, 100, 8
    bl _lvl_be
    mov x19, x0
    cmp x0, #0
    cset w0, ne
.endm
.macro SUWAITS v, what
    ldr w0, [x19, #TSU_COUNT]
    IS \v, "\what"
.endm
.macro POOL below, water                    ; stone all round, water over the sulfur up to 100+\water
    CLEAN
    CMD "/fill 7 98 7 9 104 9 stone"
    CMD "/fill 8 101 8 8 104 8 air"
    CMD "/fill 8 101 8 8 10\water 8 water"
    CMD "/setblock 8 100 8 potent_sulfur"
    CMD "/setblock 8 99 8 air"
    CMD "/setblock 8 99 8 \below"
.endm
.macro SEED v
    ADR x9, _lvl_main
    mov x10, #\v
    str x10, [x9, #LVL_SEED]
.endm
.macro SICK v, what                          ; x20 has nausea for four seconds
    CSTR x0, "minecraft:nausea"
    bl _eff_find
    mov w1, w0
    mov x0, x20
    bl _ent_effect
    IS \v, "\what"
.endm
.macro SEEN n, what                          ; particles since the last look
    ADR x0, _lvl_main
    CKCALL _pt_tick
    bl _pt_count
    IS \n, "\what"
    bl _pt_clear
.endm
FN _t_sulfur
    ENTER 64
    ADR x9, _lvl_main
    ldr x21, [x9, #LVL_SEED]
    ldr x22, [x9, #LVL_TIME]
    STAND 4, 105, 12
    ; dormant: it waits, erupts, waits and is dormant again
    SEED 0
    POOL magma_block, 1
    PROP 8, 100, 8, potent_sulfur_state, SULFUR_DORMANT, "water above and magma below: dormant"
    SUBE
    IS 1, "it has an entity"
    cbz x19, 99f
    SUTICK 1001
    SUWAITS -1, "nothing is drawn between the seconds"
    SUTICK 1000
    SUWAITS 27, "28 seconds, one of them over"
    SUTICK 1010
    SUWAITS 27, "half a second later the same"
    SUTICK 1020
    SUWAITS 26, "another second"
    mov x0, x19
    CKCALL _trial_be_save
    TRSAVED countdown, 26, "it is saved"
    mov w9, #1
    str w9, [x19, #TSU_COUNT]
    SUTICK 1040
    PROP 8, 100, 8, potent_sulfur_state, SULFUR_ERUPTING, "it erupts"
    SUBE
    SUTICK 1060
    SUWAITS 1, "for 2 seconds"
    SUTICK 1080
    PROP 8, 100, 8, potent_sulfur_state, SULFUR_DORMANT, "and is dormant again"
    SEED 1
    POOL magma_block, 3
    SUBE
    SUTICK 1000
    SUWAITS 45, "deeper water: 46 seconds"
    ; lava: it never stops. What is in the column goes up by 0.2 a tick until it has 0.3 and a tenth for each block of water
    POOL lava, 1
    PROP 8, 100, 8, potent_sulfur_state, SULFUR_CONTINUOUS, "over lava without end"
    SUBE
    CMD "/summon pig 8.5 103 8.5 {NoAI:1b,NoGravity:1b}"
    WHO pig
    fmov d0, #3.0
    str d0, [x20, #EN_FALL]
    SUTICK 1001
    DBL EN_VEL+8, 0.20000000298023224, "a pig is thrown"
    DBL EN_FALL, 1.0, "and has not fallen far"
    SUTICK 1002
    SUTICK 1003
    DBL EN_VEL+8, 0.6000000089406967, "three times: 0.4 was still too slow"
    SUTICK 1004
    DBL EN_VEL+8, 0.6000000089406967, "that is enough"
    CMD "/kill @e[type=pig]"
    CMD "/summon tnt 8.5 106.9 8.5 {fuse:80,NoGravity:1b,Motion:[0.0d,0.0d,0.0d]}"
    SUTICK 1005
    WHO tnt
    DBL EN_VEL+8, 0.20000000298023224, "six blocks up it still blows"
    CMD "/kill @e[type=tnt]"
    CMD "/summon tnt 8.5 107.1 8.5 {fuse:80,NoGravity:1b,Motion:[0.0d,0.0d,0.0d]}"
    SUTICK 1006
    WHO tnt
    DBL EN_VEL+8, 0.0, "but not seven"
    CMD "/kill @e[type=tnt]"
    CMD "/setblock 8 104 8 stone"
    CMD "/summon tnt 8.5 105.1 8.5 {fuse:80,NoGravity:1b,Motion:[0.0d,0.0d,0.0d]}"
    SUTICK 1007
    WHO tnt
    DBL EN_VEL+8, 0.0, "nor over a stone"
    ; the player goes up too, but not a flying one
    CMD "/setblock 8 104 8 air"
    STAND 8, 102, 8
    ADR x20, pl
    str xzr, [x20, #PL_VEL+8]
    ldr w9, [x20, #PL_FLAGS]
    str w9, [sp, #32]
    bic w9, w9, #PF_FLY
    str w9, [x20, #PL_FLAGS]
    SUTICK 1008
    DBL PL_VEL+8, 0.20000000298023224, "the player is thrown"
    str xzr, [x20, #PL_VEL+8]
    ldr w9, [x20, #PL_FLAGS]
    orr w9, w9, #PF_FLY
    str w9, [x20, #PL_FLAGS]
    SUTICK 1009
    DBL PL_VEL+8, 0.0, "not one who flies"
    ldr w9, [sp, #32]
    str w9, [x20, #PL_FLAGS]
    STAND 4, 105, 12
    ; without anything hot only the gas: who stands in the water gets sick
    POOL stone, 1
    PROP 8, 100, 8, potent_sulfur_state, SULFUR_WET, "stone below: only gas"
    SUBE
    CMD "/fill 7 102 7 10 104 9 air"
    CMD "/summon husk 8.5 101 8.5 {NoAI:1b,NoGravity:1b}"
    WHO husk
    SUTICK 1001
    SICK -1, "not between the tens"
    SUTICK 1010
    SICK 0, "a husk whose eyes are in the gas gets sick"
    CMD "/effect clear @s"
    STAND 8, 101, 8
    ADR x20, _sv_vit
    SUTICK 1020
    ldr w0, [x20, #VT_NEFF]
    IS 1, "the player too"
    ldr w0, [x20, #VT_EFF+EI_DUR]
    IS 80, "for four seconds"
    ldr w0, [x20, #VT_EFF+EI_FLAGS]
    IS 7, "from around, with bubbles and an icon"
    CMD "/effect clear @s"
    STAND 4, 105, 12
    CMD "/kill @e[type=husk]"
    TICKS 21
    CMD "/setblock 10 100 8 stone"
    CMD "/setblock 10 101 8 water"
    CMD "/summon husk 10.5 101 8.5 {NoAI:1b,NoGravity:1b}"
    WHO husk
    SUTICK 1010
    SICK -1, "not behind a wall in the water"
    CMD "/setblock 9 101 8 water"
    SUTICK 1010
    SICK 0, "but when the water reaches it"
    CMD "/kill @e[type=husk]"
    TICKS 21
    ; what is seen: the gas once a second, a plume from the eruption on; also on a server, where nothing else happens
    ADR x0, 8f                              ; the camera: what is further away than 32 blocks is not made
    mov x1, #0
    mov x2, #0
    fmov d0, xzr
    bl _pt_view
    bl _pt_clear
    SUBE
    SUTICK 1011
    SEEN 0, "no cloud between the seconds"
    SUTICK 1020
    SEEN 1, "a cloud"
    AUTH 0
    SUTICK 1040
    SEEN 0, "the server's tick does nothing in a server's world"
    mov x0, x19
    bl _trial_client_be
    CTICKS 1
    SEEN 1, "there it is the other one that makes it"
    ADR x9, _lvl_main
    MOV32 w10, 1077
    str x10, [x9, #LVL_TIME]
    ADR x0, _lvl_main
    POS 8, 100, 8
    mov w4, #0
    mov w5, #0
    CKCALL _trial_client_event
    ldr w0, [x19, #TSU_COUNT+8]
    IS 1077, "an eruption the server tells of starts the plume"
    AUTH 1
    b 99f
.p2align 3
8:  .double 4.5, 106.0, 12.5
99: CLEAN
    ADR x9, _lvl_main
    str x21, [x9, #LVL_SEED]
    str x22, [x9, #LVL_TIME]
    LEAVE

; ---------------------------------------------------------------- blkuse.s: shelves, conduits, locks, the lodestone, the debug stick
.macro AIMX x, y, z, face, off, want, what  ; as CLICK, off eighths of a block to the east of the face's middle
    POS \x, \y, \z
    mov w4, #\face
    bl aim
    ADR x0, ht
    ldr d0, [x0, #HT_POINT]
    mov w9, #\off
    scvtf d1, w9, #3
    fadd d0, d0, d1
    str d0, [x0, #HT_POINT]
    CKCALL _sv_use
    IS \want, "\what"
.endm
.macro ONSHELF x, slot, name, n, what       ; what place slot of the shelf at x,100,8 holds
    ADR x0, _lvl_main
    POS \x, 100, 8
    bl _lvl_be
    mov x19, x0
    CSTR x0, "minecraft:\name"
    bl _item_find
    ldp w10, w11, [x19, #BE_ITEMS+\slot*SK_SIZE]
    cmp w10, w0
    mov w12, #\n
    ccmp w11, w12, #0, eq
    COND eq, "\what", x11
.endm
.macro COTICK time                          ; one tick of the conduit x19 at that time
    ADR x9, _lvl_main
    MOV32 w10, \time
    str x10, [x9, #LVL_TIME]
    mov x0, x19
    CKCALL _bu_conduit
.endm
.macro POWERED want, what                   ; ticks of conduit power the player has, 0 none
    ADR x9, _sv_vit
    ldr w10, [x9, #VT_NEFF]
    mov w0, #0
    cbz w10, 88f
    ldr w0, [x9, #VT_EFF+EI_DUR]
88: IS \want, "\what"
.endm
.macro WET                                  ; every entity but the player is in water
    ADR x0, _lvl_main
    ADR x1, wetone
    mov x2, #0
    bl _ent_each
.endm
.macro TRACKS slot, want, what              ; 0 no tracker, 1 one without a target, 2 with one
    ADR x0, _sv_inv
    add x0, x0, #\slot*SK_SIZE
    bl tracks
    IS \want, "\what"
.endm
.macro NOMENU                               ; so that one can be seen to open
    ADR x9, _sv_menu
    mov w10, #-1
    str w10, [x9, #MN_POS+4]
.endm
.macro MENU want, what
    ADR x9, _sv_menu
    ldr w0, [x9, #MN_POS+4]
    cmp w0, #100
    cset w0, eq
    IS \want, "\what"
.endm
.macro ISPROP x, y, z, prop, v, what        ; a property by its text
    STATE \x, \y, \z
    CSTR x1, \prop
    bl _st_get_str
    CSTR x1, \v
    bl _strcmp
    IS 0, "\what"
.endm
.macro HIT x, y, z, want, what              ; a left click
    ADR x0, _lvl_main
    POS \x, \y, \z
    CKCALL _bu_stick_hit
    IS \want, "\what"
.endm
wetone:
    ldr w9, [x0, #EN_FLAGS]
    orr w9, w9, #EF2_INWATER
    str w9, [x0, #EN_FLAGS]
    ret
tracks:
    ENTER 96
    CSTR x1, "minecraft:lodestone_tracker"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 9f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "target"
    bl _nbtr_get
    cmp w0, #0
    cset w0, ne
    add w0, w0, #1
9:  LEAVE
FN _t_use
    ENTER 80
    ADR x9, _lvl_main
    ldr x21, [x9, #LVL_SEED]
    ldr x22, [x9, #LVL_TIME]
    ADR x9, _save_ws
    ldr w9, [x9, #WS_COMMANDS]
    str w9, [sp, #64]
    ADR x9, pl
    ldr w9, [x9, #PL_MODE]
    str w9, [sp, #68]
    CLEAN
    STAND 4, 105, 12
    MODE GM_SURVIVAL
    ; a shelf: the click says which of its three places
    CMD "/setblock 8 100 8 oak_shelf[facing=south]"
    HOLD stick, 5
    CLICK 8, 100, 8, DS, 2, "a stack onto a shelf"
    ONSHELF 8, 1, stick, 5, "it lies in the middle"
    HAND 0, "the hand gave it"
    AIMX 8, 100, 8, DS, -3, 0, "an empty hand on an empty place does nothing"
    HOLD stone, 3
    AIMX 8, 100, 8, DS, 3, 2, "another on the right"
    ONSHELF 8, 2, stone, 3, "there it is"
    HOLD dirt, 7
    CLICK 8, 100, 8, DS, 2, "a full hand on a full place"
    ONSHELF 8, 1, dirt, 7, "they change places"
    SLOT 0, stick, 5, "the hand has the other"
    MODE GM_CREATIVE
    AIMX 8, 100, 8, DS, -3, 2, "in creative mode"
    ONSHELF 8, 0, stick, 5, "it is a copy"
    HAND 5, "the hand keeps its own"
    MODE GM_SURVIVAL
    EMPTY
    AIMX 8, 100, 8, DS, -3, 2, "taking"
    SLOT 0, stick, 5, "it is in the hand"
    ONSHELF 8, 0, air, 0, "the place is empty"
    ; only the front has places
    HOLD stick, 5
    CLICK 8, 100, 8, DU, 0, "the top is no front"
    HOLD stone, 1, 1
    AIMX 8, 100, 8, DS, -3, 1, "the off hand's stone goes before it"
    THERE 8, 100, 9, stone, "as a block"
    ONSHELF 8, 0, air, 0, "not onto the shelf"
    ; a comparator behind it reads a bit for each: 2 and 3 are in use
    EMPTY
    CMD "/fill 8 99 5 8 99 7 stone"
    CMD "/setblock 8 100 6 redstone_wire"
    CMD "/setblock 8 100 7 comparator[facing=south]"
    HOLD stick
    AIMX 8, 100, 8, DS, -3, 2, "the shelf is full"
    TICKS 4
    PROP 8, 100, 6, power, 7, "a comparator reads 1 and 2 and 4"
    AIMX 8, 100, 8, DS, -3, 2, "the left one is taken"
    EMPTY
    AIMX 8, 100, 8, DS, 3, 2, "and the right one"
    TICKS 4
    PROP 8, 100, 6, power, 2, "the comparator sees it"
    ; with power three side by side change places with the whole hotbar
    CLEAN
    CMD "/fill 7 100 8 9 100 8 oak_shelf[facing=south]"
    CMD "/setblock 7 99 8 redstone_block"
    CMD "/setblock 8 99 8 redstone_block"
    CMD "/setblock 9 99 8 redstone_block"
    EMPTY
    CMD "/item replace entity @s hotbar.0 with stick 1"
    CMD "/item replace entity @s hotbar.4 with stick 5"
    CMD "/item replace entity @s hotbar.8 with stick 9"
    CLICK 8, 100, 8, DS, 2, "a click on one of three with power"
    ONSHELF 7, 0, stick, 1, "the first slot is on the left"
    ONSHELF 8, 1, stick, 5, "the fifth in the middle"
    ONSHELF 9, 2, stick, 9, "the ninth on the right"
    SLOT 0, air, 0, "the hotbar is empty"
    CMD "/setblock 7 100 8 air"
    CMD "/setblock 9 100 8 air"
    CLICK 8, 100, 8, DS, 2, "one alone"
    SLOT 7, stick, 5, "takes the right end"
    CLICK 8, 100, 8, DS, 2, "and back"
    SLOT 7, air, 0, "gone again"
    EMPTY
    CMD "/item replace block 8 100 8 container.1 with air"
    CLICK 8, 100, 8, DS, 3, "nothing for nothing: the click ends here"
    ; a conduit
    CLEAN
    CMD "/fill 6 98 6 10 102 10 prismarine"
    CMD "/fill 7 99 7 9 101 9 water"
    CMD "/setblock 8 100 8 conduit"
    CMD "/effect clear @s"
    SUBE
    IS 1, "a conduit has an entity"
    cbz x19, 99f
    STAND 4, 105, 12
    ADR x9, pl
    ldr w10, [x9, #PL_FLAGS]
    str w10, [sp, #72]
    orr w10, w10, #PF_INWATER
    str w10, [x9, #PL_FLAGS]
    COTICK 1001
    POWERED 0, "it looks every 40 ticks"
    COTICK 1040
    POWERED 260, "a full frame: 13 seconds of power"
    ldr w0, [x19, #64]
    IS 1, "it is awake"
    CMD "/effect clear @s"
    ADR x9, pl
    ldr w10, [x9, #PL_FLAGS]
    bic w10, w10, #PF_INWATER
    str w10, [x9, #PL_FLAGS]
    COTICK 1080
    POWERED 0, "not for who is dry"
    ldr w10, [sp, #72]
    orr w10, w10, #PF_INWATER
    ADR x9, pl
    str w10, [x9, #PL_FLAGS]
    ; one ring of 16: it reaches 32 blocks
    CMD "/fill 6 98 6 10 99 10 air replace prismarine"
    CMD "/fill 6 101 6 10 102 10 air replace prismarine"
    CMD "/fill 7 99 7 9 101 9 water"
    CMD "/setblock 8 100 8 conduit"
    SUBE
    STAND 39, 100, 8
    COTICK 1120
    POWERED 260, "16 blocks of frame reach 31 blocks far"
    CMD "/effect clear @s"
    STAND 40, 100, 8
    COTICK 1160
    POWERED 0, "but not 32"
    STAND 4, 105, 12
    CMD "/setblock 6 100 6 stone"
    COTICK 1200
    POWERED 0, "with 15 it does nothing"
    ldr w0, [x19, #64]
    IS 0, "it sleeps"
    ; it hunts with a frame of 42
    CMD "/fill 6 98 6 10 102 10 prismarine"
    CMD "/fill 7 99 7 9 101 9 water"
    CMD "/setblock 8 100 8 conduit"
    CMD "/summon zombie_horse 4.5 100 8.5 {NoAI:1b,NoGravity:1b}"
    CMD "/summon camel_husk 4.5 100 5.5 {NoAI:1b,NoGravity:1b}"
    CMD "/summon zombie 12.5 100 8.5 {NoAI:1b,NoGravity:1b}"
    SUBE
    COTICK 1240
    WHO zombie
    ldr s0, [x20, #EN_HEALTH]
    fcvtzs w0, s0
    IS 20, "a dry zombie is let be"
    WET
    COTICK 1280
    WHO zombie
    ldr s0, [x20, #EN_HEALTH]
    fcvtzs w0, s0
    IS 16, "a wet one loses 4"
    COUNT zombie_horse, 1, "the horse is there"
    ADR x20, lastent
    ldr x20, [x20]
    ldr s0, [x20, #EN_HEALTH]
    ldr s1, [x20, #EN_MAXHP]
    fcmp s0, s1
    COND eq, "a zombie horse is no enemy"
    mov x0, sp
    mov x1, x19
    CSTR x2, "Target"
    bl _bg_rawget
    IS 11, "whom it hunts is in its data"
    CMD "/kill @e[type=zombie]"
    COTICK 1320
    mov x0, sp
    mov x1, x19
    CSTR x2, "Target"
    bl _bg_rawget
    IS 0, "and gone when it is dead"
    ldr w10, [sp, #72]
    ADR x9, pl
    str w10, [x9, #PL_FLAGS]
    CMD "/effect clear @s"
    ; a chest with a lock
    CLEAN
    CMD "/setblock 8 100 8 chest[facing=south]{lock:{items:\"minecraft:stick\"}}"
    HOLD stone
    NOMENU
    CLICK 8, 100, 8, DS, 2, "a stone at a lock for sticks"
    MENU 0, "it stays shut"
    HOLD stick
    CLICK 8, 100, 8, DS, 2, "a stick"
    MENU 1, "it opens"
    CKCALL _sv_close
    ; the other half's lock counts too
    CMD "/setblock 8 100 8 chest[facing=south,type=left]"
    CMD "/setblock 7 100 8 chest[facing=south,type=right]{lock:{items:\"minecraft:stick\"}}"
    HOLD stone
    NOMENU
    CLICK 8, 100, 8, DS, 2, "a double chest, one half with a lock"
    MENU 0, "it stays shut as well"
    CMD "/setblock 8 100 8 hopper{lock:{}}"
    NOMENU
    CLICK 8, 100, 8, DU, 2, "a lock that asks for nothing"
    MENU 1, "is none"
    CKCALL _sv_close
    ; a lodestone
    CLEAN
    CMD "/setblock 8 100 8 lodestone"
    HOLD compass
    CLICK 8, 100, 8, DU, 3, "a compass on a lodestone"
    TRACKS 0, 2, "the one in the hand points there"
    HOLD compass, 3
    CLICK 8, 100, 8, DU, 3, "one of three"
    HAND 2, "two are left"
    TRACKS 0, 0, "as they were"
    SLOT 1, compass, 1, "a new one beside them"
    TRACKS 1, 2, "it points there"
    TICKS 1
    TRACKS 1, 2, "as long as the stone is there"
    CMD "/setblock 8 100 8 stone"
    TICKS 1
    TRACKS 1, 1, "without it nowhere"
    ; the debug stick: which property, then its values; a list of properties is sorted by name
    bl propsort
    IS 0, "properties that are not in order"
    CLEAN
    MODE GM_CREATIVE
    ADR x9, _save_ws
    mov w10, #1
    str w10, [x9, #WS_COMMANDS]
    CMD "/setblock 8 100 8 oak_stairs[facing=north,half=bottom,shape=straight]"
    CMD "/setblock 6 100 8 oak_log[axis=y]"
    HOLD debug_stick
    CLICK 8, 100, 8, DU, 3, "a debug stick"
    ISPROP 8, 100, 8, "facing", "south", "changes the first property: from north to south"
    HIT 8, 100, 8, 1, "a hit chooses"
    HIT 8, 100, 8, 1, "and the next"
    CLICK 8, 100, 8, DU, 3, "now the half"
    ISPROP 8, 100, 8, "half", "top", "its values are top and bottom"
    HIT 6, 100, 8, 1, "a choice for logs"
    CLICK 6, 100, 8, DU, 3, "a log"
    ISPROP 6, 100, 8, "axis", "z", "from y to z"
    HIT 8, 100, 8, 1, "the one for stairs is still known"
    CLICK 8, 100, 8, DU, 3, "the shape"
    ISPROP 8, 100, 8, "shape", "inner_left", "the one after straight"
    ISPROP 8, 100, 8, "facing", "south", "nothing else changed"
    ADR x9, pl
    ldr w10, [x9, #PL_FLAGS]
    orr w10, w10, #PF_SNEAK
    str w10, [x9, #PL_FLAGS]
    CLICK 8, 100, 8, DU, 3, "sneaking"
    ISPROP 8, 100, 8, "shape", "straight", "it goes back"
    CLICK 8, 100, 8, DU, 3, "again"
    ISPROP 8, 100, 8, "shape", "outer_right", "round to the last"
    ADR x9, pl
    ldr w10, [x9, #PL_FLAGS]
    bic w10, w10, #PF_SNEAK
    str w10, [x9, #PL_FLAGS]
    MODE GM_SURVIVAL
    CLICK 8, 100, 8, DU, 3, "in survival mode the click ends too"
    ISPROP 8, 100, 8, "shape", "outer_right", "but changes nothing"
    CKCALL _bu_keeps
    IS 1, "it breaks nothing"
    HOLD stick
    CKCALL _bu_keeps
    IS 0, "a stick does"
    HIT 8, 100, 8, 0, "nor is it a debug stick"
99: EMPTY
    CLEAN
    ADR x9, _save_ws
    ldr w10, [sp, #64]
    str w10, [x9, #WS_COMMANDS]
    ldr w10, [sp, #68]
    ADR x9, pl
    str w10, [x9, #PL_MODE]
    ADR x9, _lvl_main
    str x21, [x9, #LVL_SEED]
    str x22, [x9, #LVL_TIME]
    LEAVE
propsort:                                   ; () -> w0 how many properties of all blocks do not follow the one before by name
    ENTER
    ADR x28, _bx
    ldr x19, [x28, #BX_BK]
    ldr w20, [x28, #BX_NB]
    mov w0, #SEC_PROPS
    mov x1, #0
    bl _pack_sec
    mov x21, x0
    mov w22, #0
1:  ldrh w23, [x19, #BK_NPROPS]
    ldr w9, [x19, #BK_PROP0]
    add x24, x21, w9, uxtw #4
2:  subs w23, w23, #1
    b.le 3f
    ldr w0, [x24, #PR_NAME]
    bl _pack_str
    mov x25, x0
    ldr w0, [x24, #PR_SIZE+PR_NAME]
    bl _pack_str
    mov x1, x0
    mov x0, x25
    bl _strcmp
    cmp w0, #0
    cinc w22, w22, ge
    add x24, x24, #PR_SIZE
    b 2b
3:  add x19, x19, #BK_SIZE
    subs w20, w20, #1
    b.ne 1b
    mov w0, w22
    LEAVE

; ---------------------------------------------------------------- a world with guests (docs/PARITY-serve.md)
.zerofill __DATA,__bss,told,16,3                ; u32 messages above the hotbar, u32 lines in the chat
.macro NEEDED players, percent, want           ; sleep.rs sleepers_needed: (players * percent + 99) / 100, at least 1
    mov w0, #\percent
    bl setpercent
    mov w0, #\players
    CKCALL _bg_needed
    IS \want, "\players players at \percent percent"
.endm
.macro MORNING players, bed, deep, want, what
    DAYTIME 38000
    ADR x0, _lvl_main
    mov w1, #\players
    mov w2, #\bed
    mov w3, #\deep
    CKCALL _bg_morning
    IS \want, "\what"
.endm
.macro NEAR cx, cz, want, what                  ; does that chunk tick
    ADR x19, _lvl_main
    MOV32 w1, \cx
    MOV32 w2, \cz
    bl _sculk_ticking                       ; takes x19, so not through CKCALL
    IS \want, "\what"
.endm
tellsrec:                                   ; (text): counts it when the song's name is in it
    ENTER
    mov x19, x0
    CSTR x0, "jukebox_song.minecraft.cat"
    bl _lang_get
    cbz x0, 1f
    mov x1, x0
    mov x0, x19
    bl _strstr
    cbz x0, 1f
    ADR x9, told
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
1:  LEAVE
tellsact:
    ADR x9, told
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
tellschat:
    ADR x9, told
    ldr w10, [x9, #4]
    add w10, w10, #1
    str w10, [x9, #4]
    ret
setpercent:                                 ; (w0)
    ENTER
    mov w19, w0
    CSTR x0, "players_sleeping_percentage"
    bl _rule_find
    ADR x9, _sv_rules
    str w19, [x9, w0, uxtw #2]
    LEAVE
FN _t_guests
    ENTER 32
    ADR x9, _lvl_main
    ldr x21, [x9, #LVL_DAYTIME]
    NEEDED 1, 100, 1
    NEEDED 3, 100, 3
    NEEDED 3, 50, 2
    NEEDED 4, 50, 2
    NEEDED 5, 1, 1
    NEEDED 5, 0, 1
    NEEDED 1, 101, 2
    mov w0, #50
    bl setpercent
    MORNING 3, 1, 1, 0, "one of three in bed"
    ISTIME 38000, "it stays night"
    MORNING 3, 2, 1, 0, "two, one only just"
    MORNING 3, 2, 2, 1, "two for 100 ticks"
    ISTIME 48000, "it is morning"
    mov w0, #100
    bl setpercent
    ; with guests nobody ends the night alone
    CLEAN
    CMD "/fill 6 99 6 10 99 10 stone"
    CMD "/setblock 8 100 9 red_bed[facing=south,part=head]"
    CMD "/setblock 8 100 8 red_bed[facing=south,part=foot]"
    STAND 7, 100, 8
    ADR x9, _bg_shared
    mov w10, #1
    str w10, [x9]
    DAYTIME 38000
    CLICK 8, 100, 9, DU, 2, "a bed in a shared world"
    ASLEEP 1, "asleep"
    SLEEP 120
    ISTIME 38000, "still night after 120 ticks"
    ASLEEP 1, "still asleep"
    ADR x9, _bg_sleep_timer
    ldr w0, [x9]
    IS 100, "and counted as one who sleeps deeply"
    ; what belongs to the player: out and in again, as serve.s does it
    ADR x20, _bg_seat
    mov w22, #0
1:  ldr x9, [x20], #8
    cbz x9, 2f
    ldr x10, [x20], #8
    add w22, w22, w10
    b 1b
2:  mov w0, w22
    IS 36, "bytes of a seat"
    ADR x9, _bg_shared
    str wzr, [x9]
    SLEEP 1
    ISTIME 48000, "alone again the night ends"
    ASLEEP 0, "and the player gets up"
    ; what is said goes to who has the turn
    ADR x9, _bg_action_fn
    ADR x10, tellsact
    str x10, [x9]
    ADR x9, _bg_chat_fn
    ADR x10, tellschat
    str x10, [x9]
    ADR x9, told
    str xzr, [x9]
    DAYTIME 1000
    CLICK 8, 100, 9, DU, 2, "a bed by day"
    ADR x9, told
    ldr w0, [x9]
    IS 1, "its answer comes through the pointer"
    ADR x9, _bg_action_fn
    str xzr, [x9]
    ADR x9, _bg_chat_fn
    str xzr, [x9]
    ; block entities tick around the guests too
    ADR x9, _lvl_sim
    ldp x10, x11, [x9]
    stp x10, x11, [sp]
    mov w10, #40
    mov w11, #2
    stp w10, w10, [x9]
    stp w11, wzr, [x9, #8]
    NEAR 0, 0, 0, "40 chunks from the host"
    ADR x9, _lvl_sim
    mov w10, #2
    str w10, [x9, #12]
    ADR x9, _lvl_sim_more
    mov w10, #-30
    mov w11, #2
    stp w10, w10, [x9]
    str w11, [x9, #8]
    stp wzr, w11, [x9, #12]
    str w11, [x9, #20]
    NEAR 0, 0, 1, "two from the second guest"
    ADR x9, _lvl_sim_more
    mov w11, #3
    str w11, [x9, #16]
    NEAR 0, 0, 0, "three are too many"
    ldp x10, x11, [sp]
    ADR x9, _lvl_sim
    stp x10, x11, [x9]
    CLEAN
    ADR x9, _lvl_main
    str x21, [x9, #LVL_DAYTIME]
    LEAVE

; ---------------------------------------------------------------- items that carry a block entity
; Placed, looked at in its saved form, broken again: the item must be what it was (hc/block_entity_item.rs place, pick)
.zerofill __DATA,__bss,was,8,3
.macro GIVE text
    ADR x0, _sv_inv
    bl _inv_clear
    CSTR x0, "/give @s \text"
    CKCALL _gc_line
    ADR x9, _sv_inv
    ldr x9, [x9, #SK_COMP]
    mov x10, #0
    cbz x9, 88f
    ldr x10, [x9, #CM_HASH]
88: ADR x9, was
    str x10, [x9]
.endm
.macro SAVED key, want, what                ; type of a key in the saved form of the block at 5,64,-10
    CSTR x0, "\key"
    bl savedkey
    IS \want, "\what"
.endm
savedkey:                                   ; (x0 key) -> w0 its NBT type or 0
    ENTER 32+2*48
    mov x19, x0
    mov x0, sp
    bl _nbtw_init
    ADR x0, _lvl_main
    POS 5, 64, -10
    bl _lvl_be
    cbz x0, 9f
    mov x1, sp
    CSTR x2, ""
    bl _be_write
    add x0, sp, #32
    ldp x1, x2, [sp]
    bl _nbtr_root
    add x0, sp, #80
    add x1, sp, #32
    mov x2, x19
    bl _nbtr_get
    mov w20, w0
    mov x0, sp
    bl _nbtw_free
    mov w0, w20
9:  LEAVE
.macro SAMEITEM what                        ; the block goes and its item has the components from before
    CALL3 _bg_break, 5, 64, -10, 2
    ADR x0, _lvl_main
    POS 5, 64, -10
    CKCALL _bg_kept
    mov x10, #0
    cbz x0, 88f
    ldr x10, [x0, #CM_HASH]
88: ADR x9, was
    ldr x9, [x9]
    cmp x9, x10
    COND eq, "\what", x10
    THERE 5, 64, -10, air, "\what: the block is gone"
.endm
.macro MINE what                            ; one item drops and has the components from before
    MOV32 w0, 5
    MOV32 w1, 64
    MOV32 w2, -10
    CKCALL _sv_break
    COUNT item, 1, "\what drops"
    ADR x9, lastent
    ldr x0, [x9]
    cbz x0, 88f
    add x9, x0, #EN_STACK
    ldr x9, [x9, #SK_COMP]
    mov x10, #0
    cbz x9, 87f
    ldr x10, [x9, #CM_HASH]
87: ADR x9, was
    ldr x9, [x9]
    cmp x9, x10
    COND eq, "\what keeps what it had", x10
    CMD "/kill @e[type=item]"
    TICKS 1
88:
.endm
.macro PLACE what
    CLICK 5, 63, -10, DU, 1, "\what is placed"
.endm
carry:
    ENTER
    ADR x28, _bx
    ADR x9, _bg_boxes
    mov w10, #1
    str w10, [x9]
    STAND 5, 64, -13
    GIVE "white_banner[banner_patterns=[{pattern:\"minecraft:creeper\",color:\"red\"},{pattern:\"minecraft:border\",color:\"black\"}],custom_name=\"Flag\"]"
    PLACE "a banner"
    SAVED "patterns", 9, "its patterns are in the block"
    SAVED "CustomName", 8, "its name too"
    SAMEITEM "a banner"
    GIVE "white_banner"
    PLACE "a plain banner"
    SAMEITEM "a plain banner"
    GIVE "decorated_pot[pot_decorations={back:{id:\"minecraft:arms_up_pottery_sherd\"},front:{id:\"minecraft:brick\"},left:{id:\"minecraft:brick\"},right:{id:\"minecraft:skull_pottery_sherd\"}},container=[{slot:0,item:{id:\"minecraft:diamond\",count:3}}]]"
    PLACE "a pot"
    SAVED "sherds", 10, "its sherds are in the block"
    SAVED "item", 10, "and what it holds"
    SAMEITEM "a pot"
    GIVE "decorated_pot"
    PLACE "a plain pot"
    SAVED "sherds", 10, "it says that it is made of bricks"
    SAMEITEM "a plain pot"
    GIVE "player_head[profile={name:\"Alex\"},note_block_sound=\"minecraft:entity.cow.ambient\",custom_name=\"Me\"]"
    PLACE "a head"
    SAVED "profile", 10, "its profile is in the block"
    SAVED "note_block_sound", 8, "its sound"
    SAVED "custom_name", 8, "its name, in small letters"
    SAMEITEM "a head"
    CMD "/kill @e[type=item]"
    TICKS 1
    GIVE "red_shulker_box[container=[{slot:3,item:{id:\"minecraft:stone\",count:5}},{slot:26,item:{id:\"minecraft:stick\"}}],custom_name=\"Box\",lore=[\"old\"]]"
    PLACE "a shulker box"
    ADR x0, _lvl_main
    POS 5, 64, -10
    bl _lvl_be
    add x9, x0, #BE_ITEMS
    ldr w0, [x9, #3*SK_SIZE+SK_COUNT]
    IS 5, "its stones are in slot 3"
    SAMEITEM "a shulker box"
    COUNT item, 0, "nothing is spilled"
    GIVE "chest[custom_name=\"Mine\",container=[{slot:0,item:{id:\"minecraft:stone\"}}]]"
    PLACE "a chest"
    SAMEITEM "a chest"
    GIVE "chest[custom_name={text:\"Lo\",color:\"red\",extra:[{translate:\"block.minecraft.stone\"}]}]"
    PLACE "a chest with a coloured name"
    SAVED "CustomName", 10, "the whole component is saved"
    SAMEITEM "a chest with a coloured name"
    GIVE "beehive[bees=[{entity_data:{id:\"minecraft:bee\"},ticks_in_hive:100,min_ticks_in_hive:600}],block_state={honey_level:\"5\"}]"
    PLACE "a hive"
    SAVED "bees", 9, "its bees are in the block"
    PROP 5, 64, -10, honey_level, 5, "its honey too"
    SET 5, 64, -10, air
    MODE GM_CREATIVE
    GIVE "jukebox[block_entity_data={id:\"minecraft:jukebox\",RecordItem:{id:\"minecraft:music_disc_cat\",count:1}}]"
    PLACE "a jukebox with a record"
    SAVED "RecordItem", 10, "it holds the record"
    PROP 5, 64, -10, has_record, 1, "and shows it"
    SET 5, 64, -10, air
    ; a record put in by hand: the line above the hotbar names it (JukeboxSongPlayer.play)
    SET 5, 64, -10, jukebox
    GIVE "music_disc_cat"
    ADR x9, _bg_action_fn
    ADR x10, tellsrec
    str x10, [x9]
    ADR x9, told
    str xzr, [x9]
    CLICK 5, 64, -10, DU, 2, "a record goes in"
    ADR x9, told
    ldr w0, [x9]
    IS 1, "the line names what plays"
    ADR x9, _bg_action_fn
    str xzr, [x9]
    SET 5, 64, -10, air
    ; broken by hand, through the loot table: the item on the ground is the one that was placed
    MODE GM_SURVIVAL
    CMD "/kill @e[type=item]"
    TICKS 1
    GIVE "red_banner[banner_patterns=[{pattern:\"minecraft:creeper\",color:\"white\"}],custom_name=\"Flag\"]"
    PLACE "a banner to break"
    MINE "a banner"
    GIVE "blue_shulker_box[container=[{slot:3,item:{id:\"minecraft:stone\",count:5}}]]"
    PLACE "a box to break"
    MINE "a shulker box"
    GIVE "player_head[profile={name:\"Alex\"}]"
    PLACE "a head to break"
    MINE "a head"
    GIVE "chest[custom_name={text:\"Lo\",color:\"red\"}]"
    PLACE "a chest with a coloured name to break"
    MINE "a chest with a coloured name"
    MODE GM_CREATIVE
    ; a filled box of a creative player falls as one item
    GIVE "red_shulker_box[container=[{slot:3,item:{id:\"minecraft:stone\",count:5}}]]"
    PLACE "a filled box"
    CMD "/kill @e[type=item]"
    TICKS 1
    CALL3 _bg_break, 5, 64, -10, 1
    COUNT item, 1, "it drops as one item"
    MODE GM_SURVIVAL
    LEAVE

; what dispensers do with vehicles, stands, heads and tools (g/blocks/dispenser.rs). The dispenser stands at 3,64,5 and
; looks east at 4,64,5. Positions are worked out by hand from the functions named in blkgame.s
.macro SHOOT name, left, what               ; two of the item in slot 0, one shot -> what is left of them
    CSTR x0, "minecraft:\name"
    bl shoot
    IS \left, "\what"
.endm
.zerofill __DATA,__bss,fromhand,4,2
.macro SHOOTGIVEN text, left, what          ; the same with two of a stack as /give takes it
    GIVE "\text 2"
    ADR x9, fromhand
    mov w10, #1
    str w10, [x9]
    SHOOT stick, \left, "\what"
.endm
.macro MATCH sel, want, what                ; w-many entities fit that selector
    CMD "/fill 20 70 5 20 70 5 air"
    CMD "/execute as @e[\sel] run setblock 20 70 5 gold_block"
.if \want
    THERE 20, 70, 5, gold_block, "\what"
.else
    THERE 20, 70, 5, air, "\what"
.endif
.endm
.macro EAT x, y, z, yaw, what                ; where lastent stands and looks, all as f64
    NUMD d3, \x
    NUMD d4, \y
    NUMD d5, \z
    NUMD d6, \yaw
    bl isat
    CHECK "\what", #0
.endm
.macro NUMD d, v
    ldr \d, 77f
    b 78f
    .p2align 3
77: .double \v
78:
.endm
.macro GONE name                            ; those entities and what fell are away
    CMD "/kill @e[type=\name]"
    CMD "/kill @e[type=item]"
    TICKS 1
.endm
held:                                       ; (EN* of a cart) -> w0 how many are in its first slot
    ENTER 48
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    fmov d6, #0.5
    fsub d0, d0, d6
    fsub d2, d2, d6
    fmov d6, #1.0
    fadd d3, d0, d6
    fadd d4, d1, d6
    fadd d5, d2, d6
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    ADR x9, _be_hold_fn
    ldr x9, [x9]
    ADR x0, _lvl_main
    mov x1, sp
    blr x9
    cbz x0, 1f
    ldr w0, [x0, #BE_ITEMS+SK_COUNT]
1:  LEAVE
isat:
    ADR x9, lastent
    ldr x9, [x9]
    mov x0, #0
    cbz x9, 1f
    ldp d0, d1, [x9, #EN_POS]
    ldr d2, [x9, #EN_POS+16]
    ldr s7, [x9, #EN_YAW]
    fcvt d7, s7
    fcmp d0, d3
    fccmp d1, d4, #0, eq
    fccmp d2, d5, #0, eq
    fccmp d7, d6, #0, eq
    cset x0, eq
1:  ret
.zerofill __DATA,__bss,leftwear,4,2
.zerofill __DATA,__bss,dropper,4,2
.macro DROP name, left, what                ; the same out of a dropper
    ADR x9, dropper
    mov w10, #1
    str w10, [x9]
    SHOOT \name, \left, "\what"
.endm
shoot:                                      ; (x0 item) -> w0 how many are left in slot 0, leftwear their damage
    ENTER 32
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    bl _item_find
    mov w1, w0
    mov x0, sp
    mov w2, #2
    bl _item_set
    ADR x9, fromhand                        ; 1 = what /give made instead, with its components
    ldr w10, [x9]
    str wzr, [x9]
    cbz w10, 2f
    ADR x9, _sv_inv
    ldp q0, q1, [x9]
    stp q0, q1, [sp]
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
2:  SET 3, 64, 5, air
    CSTR x0, "minecraft:dispenser"
    ADR x9, dropper                         ; 1 = a dropper instead
    ldr w10, [x9]
    str wzr, [x9]
    cbz w10, 1f
    CSTR x0, "minecraft:dropper"
1:  bl _st_find
    mov w20, w0
    ADR x28, _bx
    SP w20, facing, #DE
    ADR x0, _lvl_main
    POS 3, 64, 5
    mov w4, w20
    mov w5, #UPD_ALL
    CKCALL _lvl_set
    ADR x0, _lvl_main
    POS 3, 64, 5
    bl _lvl_be
    mov x19, x0
    cbz x0, 9f
    mov w1, #0
    mov x2, sp
    bl _be_set_item
    ADR x9, _blk_fx
    ldr x9, [x9, #8*FX_DISPENSE]
    ADR x0, _lvl_main
    POS 3, 64, 5
    mov w4, w20
    blr x9
    ldr w21, [x19, #BE_ITEMS+SK_COUNT]
    ldr w9, [x19, #BE_ITEMS+SK_DAMAGE]
    ADR x10, leftwear
    str w9, [x10]
    add x0, x19, #BE_ITEMS                  ; or they fall out with the next dispenser
    bl _item_clear
    mov w0, w21
9:  LEAVE
dispensers:
    ENTER
    ADR x28, _bx
    STAND -12, 64, -12
    CMD "/difficulty normal"
    ; eggs with data (dispenser.rs dispense_spawn_egg, block_entity_item.rs spawn_egg_entity_data)
    SHOOTGIVEN "pig_spawn_egg[custom_name={text:\"Bo\",color:\"red\"},custom_data={a:5},entity_data={id:\"minecraft:pig\",NoAI:1b,Health:3.0f,Tags:[\"egg\"]}]", 1, "an egg with data is used up"
    COUNT pig, 1, "one pig"
    MATCH "type=pig,nbt={NoAI:1b,Health:3.0f}", 1, "its data is the pig's"
    MATCH "type=pig,nbt={CustomName:{text:\"Bo\",color:\"red\"}}", 1, "its coloured name too"
    MATCH "type=pig,nbt={data:{a:5}}", 1, "and its custom data"
    MATCH "type=pig,tag=egg", 1, "and the tags"
    GONE pig
    TICKS 21
    ADR x0, _sv_inv
    adrp x16, _iu_egg_type@GOTPAGE
    ldr x16, [x16, _iu_egg_type@GOTPAGEOFF]
    blr x16
    cmn w0, #2                              ; what stands in for it in blkgame.s
    b.ne 1f
    CSTR x0, "SKIP eggs that name another kind: itemuse.s has no _iu_egg_type yet (egg-itemuse.patch)\n"
    bl _printf
    b 3f
1:  SHOOTGIVEN "cow_spawn_egg[entity_data={id:\"minecraft:pig\"}]", 1, "an egg for another kind"
    COUNT pig, 1, "that kind comes"
    COUNT cow, 0, "and not its own"
    GONE pig
    TICKS 21
    SHOOTGIVEN "cow_spawn_egg[entity_data={id:\"cow\",NoAI:1b,CustomName:\"Data\"},custom_name=\"Item\"]", 1, "both name it"
    MATCH "type=cow,name=Data,nbt={NoAI:1b}", 1, "the entity data wins"
    GONE cow
    TICKS 21
    SHOOTGIVEN "cow_spawn_egg[!entity_data]", 2, "without its entity data it is for nothing"
    COUNT cow, 0, "nothing comes"
3:  SHOOTGIVEN "cow_spawn_egg[custom_name=\"Moo\"]", 1, "an egg with a name alone"
    MATCH "type=cow,name=Moo", 1, "the cow has it"
    GONE cow
    TICKS 21
    ; boats
    SET 4, 64, 5, water
    SHOOT oak_boat, 1, "a boat goes onto water"
    COUNT oak_boat, 1, "it is there"
    EAT 4.75, 65.5, 5.5, 270.0, "half in the next block, on the water, looking away"
    GONE oak_boat
    SET 4, 64, 5, air
    SET 4, 63, 5, water
    SHOOT bamboo_chest_raft, 1, "a raft goes onto water below"
    COUNT bamboo_chest_raft, 1, "it is there"
    EAT 4.75, 64.5, 5.5, 270.0, "one lower"
    GONE bamboo_chest_raft
    SET 4, 63, 5, stone
    SHOOT oak_boat, 1, "without water it is thrown out"
    COUNT oak_boat, 0, "no boat"
    COUNT item, 1, "but an item"
    GONE oak_boat
    ; a cart without a rail
    SHOOT minecart, 1, "a cart without a rail is thrown out"
    COUNT item, 1, "as an item"
    GONE minecart
    ; droppers put it into a container, a cart's too (HopperBlockEntity.getContainerAt)
    DROP stick, 1, "a dropper in front of nothing"
    COUNT item, 1, "throws it out"
    GONE item
    SET 4, 64, 5, barrel
    DROP stick, 1, "in front of a barrel"
    COUNT item, 0, "puts it in"
    SET 4, 64, 5, air
    CMD "/kill @e[type=item]"
    TICKS 1
    CMD "/summon chest_minecart 4.5 64 5.5"
    DROP stick, 1, "in front of a cart with a chest"
    COUNT item, 0, "too"
    SHOOT stick, 1, "a dispenser there"
    COUNT item, 1, "throws it out all the same"
    COUNT chest_minecart, 1, "the cart"
    ADR x9, lastent
    ldr x0, [x9]
    CKCALL held
    IS 1, "holds one stick"
    CMD "/data remove entity @e[type=chest_minecart,limit=1] Items"
    GONE chest_minecart
    CMD "/kill @e[type=item]"
    TICKS 1
    ; TNT, and sulfur cubes that swallow what comes (dispenser.rs dispense_tnt, sulfur_cube_swallow)
    CMD "/gamerule tnt_explodes false"
    SHOOT tnt, 2, "without the rule TNT stays in"
    COUNT tnt, 0, "none is lit"
    CMD "/gamerule tnt_explodes true"
    SHOOT tnt, 1, "with it one goes"
    COUNT tnt, 1, "and burns"
    GONE tnt
    CMD "/summon sulfur_cube 4.5 64 5.5 {NoAI:1b,Tags:[\"cube\"]}"
    TICKS 1
    COUNT sulfur_cube, 1, "a sulfur cube"
    CSTR x0, "minecraft:stone"
    bl _item_find
    mov w1, w0
    ADR x9, lastent
    ldr x0, [x9]
    adrp x16, _cube_takes@GOTPAGE
    ldr x16, [x16, _cube_takes@GOTPAGEOFF]
    blr x16
    cbnz w0, 1f
    CSTR x0, "SKIP sulfur cubes in front of a dispenser: animal_land_cube.s is not in the game yet\n"
    bl _printf
    b 3f
1:  SHOOT stone, 1, "it swallows a stone"
    COUNT item, 0, "nothing falls"
    MATCH "tag=cube,nbt={equipment:{body:{id:\"minecraft:stone\"}}}", 1, "it has it inside"
    SHOOT stone, 1, "the same again"
    COUNT item, 1, "flies out"
    CMD "/kill @e[type=item]"
    TICKS 1
    SHOOT dirt, 1, "dirt"
    MATCH "tag=cube,nbt={equipment:{body:{id:\"minecraft:dirt\"}}}", 1, "takes its place"
    COUNT item, 1, "and the stone comes out"
    CMD "/kill @e[type=item]"
    TICKS 1
    SHOOT stick, 1, "a stick"
    COUNT item, 1, "is not for it"
    CMD "/gamerule tnt_explodes false"
    SHOOT tnt, 1, "TNT, also without the rule"
    MATCH "tag=cube,nbt={equipment:{body:{id:\"minecraft:tnt\"}}}", 1, "is swallowed"
    COUNT tnt, 0, "not lit"
    SHOOT tnt, 2, "a second one stays in"
    CMD "/gamerule tnt_explodes true"
    SHOOT flint_and_steel, 2, "flint and steel"
    THERE 4, 64, 5, air, "makes no fire: it lights the cube"
    COUNT sulfur_cube, 1, "still there"
    CSTR x0, "minecraft:stone"
    bl _item_find
    mov w1, w0
    ADR x9, lastent
    ldr x0, [x9]
    CKCALL _cube_takes
    IS 0, "a lit one takes nothing"
3:  GONE sulfur_cube
    TICKS 21
    GONE item
    ; armor stands and what they wear
    SHOOT armor_stand, 1, "a stand"
    COUNT armor_stand, 1, "it is there"
    EAT 4.5, 64.0, 5.5, 270.0, "in the middle, looking away"
    SHOOT iron_helmet, 1, "it gets a helmet"
    COUNT item, 0, "nothing falls"
    SHOOT iron_helmet, 1, "a second one"
    COUNT item, 1, "falls"
    SHOOT iron_boots, 1, "boots"
    COUNT item, 1, "it wears them"
    SHOOT shield, 1, "a shield"
    COUNT item, 2, "falls: no arms"
    COUNT armor_stand, 1, "still one stand"
    ADR x9, lastent
    ldr x20, [x9]
    CSTR x0, "minecraft:iron_helmet"
    bl _item_find
    add x9, x20, #EN_EQUIP+5*SK_SIZE
    ldp w9, w10, [x9]
    cmp w9, w0
    ccmp w10, #1, #0, eq
    COND eq, "one helmet is on its head", x10
    CSTR x0, "minecraft:iron_boots"
    bl _item_find
    add x9, x20, #EN_EQUIP+2*SK_SIZE
    ldp w9, w10, [x9]
    cmp w9, w0
    ccmp w10, #1, #0, eq
    COND eq, "one pair of boots on its feet", x10
    GONE armor_stand
    ; dispenser/tests.rs a_dispenser_skips_an_armor_stand_whose_slot_is_locked: bit 4 is the head
    CMD "/summon armor_stand 4.5 64 5.5 {DisabledSlots:16,ShowArms:1b}"
    SHOOT iron_helmet, 1, "a helmet for a stand with a locked head"
    COUNT item, 1, "falls"
    SHOOT iron_chestplate, 1, "a chestplate"
    COUNT item, 1, "it wears: only the head is locked"
    SHOOT shield, 1, "a shield"
    COUNT item, 1, "goes into its hand"
    CMD "/summon armor_stand 4.5 64 5.5"
    SHOOT iron_helmet, 1, "a helmet"
    COUNT item, 1, "goes to the second stand"
    GONE armor_stand
    ; mobs that pick things up
    CMD "/summon zombie 4.5 64 5.5 {NoAI:1b,CanPickUpLoot:0b}"
    SHOOT iron_helmet, 1, "a helmet for a zombie that takes nothing"
    COUNT item, 1, "falls"
    GONE zombie
    TICKS 25
    CMD "/kill @e[type=item]"
    TICKS 1
    CMD "/summon zombie 4.5 64 5.5 {NoAI:1b,CanPickUpLoot:1b}"
    SHOOT iron_helmet, 1, "one for a zombie that picks things up"
    COUNT item, 0, "it wears it"
    COUNT zombie, 1, "the zombie"
    ADR x9, lastent
    ldr x0, [x9]
    mov w1, #5                      ; EN_EQUIP's head
    bl _gear_chance
    fcvtzs w0, s0
    IS 2, "which drops for certain (Mob.setGuaranteedDrop)"
    SHOOT iron_helmet, 1, "a second one"
    COUNT item, 1, "falls"
    GONE zombie
    TICKS 25
    CMD "/kill @e[type=item]"
    TICKS 1
    CMD "/summon pig 4.5 64 5.5 {NoAI:1b}"
    SHOOT iron_helmet, 1, "a helmet for a pig"
    COUNT item, 1, "falls"
    GONE pig
    TICKS 25
    CMD "/kill @e[type=item]"
    TICKS 1
    ; saddles and armour for animals: AbstractHorse.canUseSlot, canDispenserEquipIntoSlot
    CMD "/summon horse 4.5 64 5.5 {NoAI:1b}"
    SHOOT saddle, 1, "a saddle for a wild horse"
    COUNT item, 1, "falls"
    SHOOT iron_horse_armor, 1, "armour for it"
    COUNT item, 2, "too"
    GONE horse
    TICKS 25
    CMD "/summon horse 4.5 64 5.5 {NoAI:1b,Tame:1b,Age:-9000}"
    SHOOT saddle, 1, "a saddle for a foal"
    COUNT item, 1, "falls"
    SHOOT iron_horse_armor, 1, "armour for it"
    COUNT item, 1, "goes on"
    GONE horse
    TICKS 25
    CMD "/summon horse 4.5 64 5.5 {NoAI:1b,Tame:1b}"
    CMD "/kill @e[type=item]"
    TICKS 1
    SHOOT iron_helmet, 1, "a helmet for a horse"
    COUNT item, 1, "falls"
    SHOOT golden_nautilus_armor, 1, "what is made for another animal"
    COUNT item, 2, "too"
    SHOOT saddle, 1, "a saddle for a tame one"
    COUNT item, 2, "goes on"
    COUNT horse, 1, "the horse"
    ADR x9, lastent
    ldr x0, [x9]
    bl _mount_saddled
    IS 1, "it is saddled"
    SHOOT saddle, 1, "a second saddle"
    COUNT item, 3, "falls"
    SHOOT iron_horse_armor, 1, "armour for the tame one"
    COUNT item, 3, "goes on"
    COUNT horse, 1, "the horse"
    ADR x9, lastent
    ldr x9, [x9]
    ldr w0, [x9, #EN_FLAGS]
    and w0, w0, #EF2_PERSIST
    cmp w0, #0
    cset w0, ne
    IS 1, "it stays for good"
    CSTR x0, "minecraft:iron_horse_armor"
    bl _item_find
    ADR x9, lastent
    ldr x9, [x9]
    ldr w10, [x9, #EN_EQUIP+4*SK_SIZE]
    cmp w0, w10
    cset w0, eq
    IS 1, "and wears the armour"
.ifdef LEADS
    CMD "/kill @e[type=item]"
    TICKS 1
    COUNT horse, 1, "the horse"
    ADR x9, lastent
    ldr x0, [x9]
    mov w1, #-1
    bl _lead_set
    IS 1, "the player leads it"
    SHOOT shears, 2, "shears with a led horse in front"
    ADR x9, leftwear
    ldr w0, [x9]
    IS 1, "cut and wear"
    COUNT item, 1, "the lead falls"
    COUNT horse, 1, "the horse"
    ADR x9, lastent
    ldr x0, [x9]
    bl _lead_on
    IS 0, "nobody leads it"
.endif
    GONE horse
    TICKS 25
    CMD "/kill @e[type=item]"
    TICKS 1
    ; tools nobody can use stay in, unworn
    SHOOT brush, 2, "a brush without an armadillo stays"
    ADR x9, leftwear
    ldr w0, [x9]
    IS 0, "and is not worn"
    SHOOT shears, 2, "shears without a sheep stay"
    CMD "/summon snow_golem 4.5 64 5.5 {NoAI:1b}"
    SHOOT shears, 2, "shears with a snow golem in front"
    ADR x9, leftwear
    ldr w0, [x9]
    IS 1, "take its pumpkin and wear"
    COUNT item, 1, "which falls down"
    SHOOT shears, 2, "a bare one has none to give"
    ADR x9, leftwear
    ldr w0, [x9]
    IS 0, "so they do not wear"
    GONE snow_golem
    TICKS 21
    ; a sheep, once, and no lamb (dispenser.rs shear_mob)
    CMD "/summon sheep 4.5 64 5.5 {NoAI:1b,Color:14b}"
    SHOOT shears, 2, "shears with a sheep in front"
    ADR x9, leftwear
    ldr w0, [x9]
    IS 1, "shear it and wear"
    MATCH "type=sheep,nbt={Sheared:1b}", 1, "it is shorn"
    MATCH "type=item,nbt={Item:{id:\"minecraft:red_wool\"}}", 1, "its wool has its colour"
    CMD "/kill @e[type=item]"
    TICKS 1
    SHOOT shears, 2, "the same sheep again"
    ADR x9, leftwear
    ldr w0, [x9]
    IS 0, "has no wool left"
    COUNT item, 0, "nothing falls"
    GONE sheep
    TICKS 21
    CMD "/summon sheep 4.5 64 5.5 {NoAI:1b,Age:-20000}"
    SHOOT shears, 2, "a lamb"
    ADR x9, leftwear
    ldr w0, [x9]
    IS 0, "is not shorn"
    GONE sheep
    SHOOT chest, 1, "a chest without a donkey is thrown out"
    COUNT item, 1, "as an item"
    GONE chest_minecart
    ; heads
    SHOOT carved_pumpkin, 2, "a pumpkin nobody wants stays"
    SHOOT wither_skeleton_skull, 2, "a skull too"
    THERE 4, 64, 5, air, "nothing was placed"
    SET 4, 63, 5, iron_block
    SET 4, 62, 5, iron_block
    SET 4, 63, 4, iron_block
    SET 4, 63, 6, iron_block
    SET 4, 62, 4, air
    SET 4, 62, 6, air
    SET 4, 64, 4, air
    SET 4, 64, 6, air
    SHOOT carved_pumpkin, 1, "a pumpkin on an iron body"
    COUNT iron_golem, 1, "makes a golem"
    THERE 4, 63, 5, air, "out of the blocks"
    GONE iron_golem
    SET 4, 63, 4, soul_sand
    SET 4, 63, 5, soul_sand
    SET 4, 63, 6, soul_sand
    SHOOT wither_skeleton_skull, 2, "a skull over three soul sands stays"
    SET 4, 62, 5, soul_sand
    SHOOT wither_skeleton_skull, 1, "over the whole T it is placed"
    THERE 4, 64, 5, wither_skeleton_skull, "it stands there"
    PROP 4, 64, 5, rotation, 12, "and looks away from the dispenser"
    SET 4, 64, 5, air
    SET 4, 64, 4, wither_skeleton_skull
    SET 4, 64, 6, wither_skeleton_skull
    CMD "/difficulty peaceful"
    SHOOT wither_skeleton_skull, 2, "not in a peaceful world"
    CMD "/difficulty normal"
    SHOOT wither_skeleton_skull, 1, "the third skull"
    COUNT wither, 1, "makes a wither"
    THERE 4, 64, 5, air, "the skull is gone"
    GONE wither
    SET 3, 64, 5, air
    LEAVE

; adventure mode: can_place_on opens the item's use on a block, can_break the lighting of TNT (may_use_on,
; bucket_use_refused and TntBlock.prime in the files blkgame.s names)
adventure:
    ENTER
    ADR x28, _bx
    STAND 8, 64, 6
    SET 8, 63, 8, stone
    SET 8, 64, 8, oak_log
    MODE 2
    GIVE "iron_axe"
    CLICK 8, 64, 8, DN, 0, "an axe does nothing in adventure mode"
    THERE 8, 64, 8, oak_log, "the bark stays"
    GIVE "iron_axe[can_place_on={blocks:\"minecraft:stone\"}]"
    CLICK 8, 64, 8, DN, 0, "nor one that may only be used on stone"
    THERE 8, 64, 8, oak_log, "it still stays"
    GIVE "iron_axe[can_place_on={blocks:\"minecraft:oak_log\"}]"
    CLICK 8, 64, 8, DN, 3, "one for logs works"
    THERE 8, 64, 8, stripped_oak_log, "it is stripped"
    SET 8, 64, 8, tnt
    GIVE "flint_and_steel"
    CLICK 8, 64, 8, DN, 2, "flint and steel swings at TNT"
    THERE 8, 64, 8, tnt, "which stays"
    WEAR 0, "no wear"
    GIVE "flint_and_steel[can_break={blocks:\"minecraft:tnt\"}]"
    CLICK 8, 64, 8, DN, 2, "one that may break TNT"
    THERE 8, 64, 8, air, "lights it"
    CMD "/kill @e[type=tnt]"
    TICKS 1
    SET 8, 64, 8, air
    MODE GM_SURVIVAL
    LEAVE

; ---------------------------------------------------------------- hives (hc/beehive.rs, g/mobs/beehives.rs)
; The hive stands at 5,64,-10 and looks north, at the player at 5,64,-13. A bee is 0.55 wide and 0.5 high (Horizon's
; entity-types.json), so it comes out at z = -9.5 - (0.55 + 0.275) and y = 64.5 - 0.25
.macro HIVE honey, n=0, ticks=0, min=600, nectar=0   ; a hive with n such bees, placed by the player
    bl hvclean
.if \n == 2
    GIVE "beehive[bees=[{entity_data:{id:\"minecraft:bee\",HasNectar:\nectar\()b},ticks_in_hive:\ticks,min_ticks_in_hive:\min},{entity_data:{id:\"minecraft:bee\",HasNectar:\nectar\()b},ticks_in_hive:\ticks,min_ticks_in_hive:\min}],block_state={honey_level:\"\honey\"}]"
.elseif \n == 1
    GIVE "beehive[bees=[{entity_data:{id:\"minecraft:bee\",HasNectar:\nectar\()b},ticks_in_hive:\ticks,min_ticks_in_hive:\min}],block_state={honey_level:\"\honey\"}]"
.else
    GIVE "beehive"
.endif
    CLICK 5, 63, -10, DU, 1, "a hive is placed"
    EMPTY
.endm
.macro BEES n, what
    COUNT bee, \n, "\what"
.endm
.macro INSIDE n, what
    ADR x0, _lvl_main
    POS 5, 64, -10
    bl hvcount
    IS \n, "\what"
.endm
.macro BEEAT z1000, y1000, what             ; where lastent is, in thousandths
    ADR x9, lastent
    ldr x9, [x9]
    ldp d0, d1, [x9, #EN_POS]
    ldr d2, [x9, #EN_POS+16]
    MOV32 w10, 1000
    scvtf d3, w10
    fmul d1, d1, d3
    fmul d2, d2, d3
    fcvtas w0, d1
    fcvtas w1, d2
    fcvtas w2, d0
    MOV32 w10, \y1000
    MOV32 w11, \z1000
    cmp w0, w10
    ccmp w1, w11, #0, eq
    COND eq, "\what", x1
.endm
.macro ANGRY want, what                     ; lastent has a target
    ADR x9, lastent
    ldr x0, [x9]
    bl _ai_target
    cmp x0, #0
    cset w0, ne
    IS \want, "\what"
.endm
.macro ENTTYPE n
    CSTR x0, "minecraft:\n"
    bl _ent_find
.endm
.macro HVTIME v
    ADR x9, _lvl_main
    mov x10, #\v
    str x10, [x9, #LVL_DAYTIME]
.endm
.macro GPROP x, y, z, p
    STATE \x, \y, \z
    mov w1, #K_\p
    bl _bx_pget
.endm
.macro NOMORE n                             ; those entities are away at once, without dying
    ENTTYPE \n
    ADR x9, cntype
    str w0, [x9]
    ADR x0, _lvl_main
    ADR x1, hvaway
    mov x2, #0
    bl _ent_each
.endm
hvaway:
    ADR x9, cntype
    ldr w9, [x9]
    ldr w10, [x0, #EN_TYPE]
    cmp w9, w10
    b.ne 1f
    b _ent_remove
1:  ret
hvclean:                                    ; no bees, no hive, a day, nothing in front
    ENTER
    NOMORE bee
    NOMORE item
    SET 5, 64, -10, air
    SET 5, 64, -11, air
    SET 6, 64, -10, air
    SET 5, 63, -10, stone
    ADR x9, _lvl_main
    mov x10, #1000
    str x10, [x9, #LVL_DAYTIME]
    str wzr, [x9, #LVL_RAIN]
    STAND 5, 64, -13
    TICKS 1
    LEAVE
hvcount:                                    ; (level, x, y, z) -> w0 entries of "bees", -1 without a hive
    ENTER 32+48*3
    bl _lvl_be
    mov x19, x0
    mov w20, #-1
    cbz x19, 9f
    mov x0, sp
    bl _nbtw_init
    mov x0, x19
    mov x1, sp
    CSTR x2, ""
    bl _be_write
    add x0, sp, #32
    ldp x1, x2, [sp]
    bl _nbtr_root
    add x0, sp, #80
    add x1, sp, #32
    CSTR x2, "bees"
    bl _nbtr_get
    ldr w20, [sp, #80+20]                   ; NV_COUNT
    cmp w0, #9
    csel w20, w20, wzr, eq
    mov x0, sp
    bl _nbtw_free
9:  mov w0, w20
    LEAVE
hvkey:                                      ; (x0 key, w1 1 = of the bee, 0 = of its entry) -> w0 type, w1 value: the first bee
    ENTER 32+48*4+32
    mov x21, x0
    mov w22, w1
    mov x0, sp
    bl _nbtw_init
    ADR x0, _lvl_main
    POS 5, 64, -10
    bl _lvl_be
    mov x1, sp
    CSTR x2, ""
    bl _be_write
    add x0, sp, #32
    ldp x1, x2, [sp]
    bl _nbtr_root
    add x0, sp, #80
    add x1, sp, #32
    CSTR x2, "bees"
    bl _nbtr_get
    add x0, sp, #224
    add x1, sp, #80
    bl _nbtr_iter
    add x0, sp, #224
    add x1, sp, #32
    bl _nbtr_next
    add x23, sp, #32
    cbz w22, 1f
    add x0, sp, #80
    add x1, sp, #32
    CSTR x2, "entity_data"
    bl _nbtr_get
    add x23, sp, #80
1:  add x0, sp, #128
    mov x1, x23
    mov x2, x21
    bl _nbtr_get
    mov w20, w0
    mov w24, #0
    cbz w20, 2f
    add x0, sp, #128
    bl _nbtr_num
    fcvtzs w24, d0
2:  mov x0, sp
    bl _nbtw_free
    mov w0, w20
    mov w1, w24
    LEAVE
.macro BEEKEY key, in, want, what           ; the type
    CSTR x0, "\key"
    mov w1, #\in
    bl hvkey
    IS \want, "\what"
.endm
.macro BEENUM key, in, want, what
    CSTR x0, "\key"
    mov w1, #\in
    bl hvkey
    mov w0, w1
    IS \want, "\what"
.endm
.macro GOIN want, what                      ; lastent goes in, as Lbee_step does it
    ADR x0, _lvl_main
    POS 5, 64, -10
    ADR x9, lastent
    ldr x4, [x9]
    CKCALL _bg_hive_enter
    mov w20, w0
    cbz w0, 88f
    ADR x9, lastent
    ldr x0, [x9]
    bl _ent_remove
88: mov w0, w20
    IS \want, "\what"
.endm
hives:
    ENTER
    ADR x28, _bx
    MODE GM_SURVIVAL
    ; time inside: more than min_ticks, looked at before it is counted up
    HIVE 0, 1, 598, 600, 0
    TICKS 3
    BEES 0, "598, 599 and 600 are not more than 600"
    BEENUM ticks_in_hive, 0, 601, "its time is counted up in the saved data"
    TICKS 1
    BEES 1, "with 601 it comes out"
    BEEAT -10325, 64250, "in front of the hive"
    INSIDE 0, "and is not in there any more"
    PROP 5, 64, -10, honey_level, 0, "without nectar no honey"
    ANGRY 0, "it is not angry"
    ; nectar
    HIVE 0, 2, 2401, 2400, 1
    TICKS 1
    BEES 2, "two with nectar come out in one tick"
    GPROP 5, 64, -10, honey_level
    cmp w0, #1
    ccmp w0, #2, #4, ne
    COND eq, "each adds 1 or 2 to the honey there was at the start of the tick", x0
    ADR x9, lastent
    ldr x0, [x9]
    sub sp, sp, #16
    mov x1, sp
    bl _animal_bee_ask
    add sp, sp, #16
    and w0, w0, #1
    IS 0, "it has no nectar any more"
    HIVE 5, 1, 2401, 2400, 1
    TICKS 1
    BEES 1, "it leaves a full hive"
    PROP 5, 64, -10, honey_level, 5, "which stays at 5"
    ; night, rain, a wall
    HIVE 0, 1, 700, 600, 0
    HVTIME 12542
    TICKS 2
    BEES 0, "at night it stays in"
    HVTIME 23460
    ADR x9, _lvl_main
    fmov s0, #0.5
    str s0, [x9, #LVL_RAIN]
    bl hvraintick
    BEES 0, "in the rain too"
    ADR x9, _lvl_main
    str wzr, [x9, #LVL_RAIN]
    SET 5, 64, -11, stone
    TICKS 2
    BEES 0, "and behind a wall"
    INSIDE 1, "it is still in there"
    SET 5, 64, -11, air
    TICKS 1
    BEES 1, "in the morning it comes out"
    ; fire: whatever the hour
    HIVE 3, 2, 0, 2400, 1
    HVTIME 18000
    SET 5, 64, -11, stone
    SET 6, 64, -10, fire
    TICKS 1
    BEES 2, "fire beside it drives all of them out"
    BEEAT -9500, 64250, "into the middle when the front is blocked"
    PROP 5, 64, -10, honey_level, 3, "they leave no honey"
    ; going in
    HIVE 0
    CMD "/summon bee 5 66 -12 {HasNectar:1b,flower_pos:[I;1,64,1],CannotEnterHiveTicks:7,Health:5.0f}"
    BEES 1, "one flies about"
    GOIN 1, "it goes in"
    BEES 0, "and is gone outside"
    INSIDE 1, "it is in there"
    BEENUM min_ticks_in_hive, 0, 2400, "with nectar it stays for 2400 ticks"
    BEENUM ticks_in_hive, 0, 0, "from now on"
    BEEKEY UUID, 1, 0, "without its UUID"
    BEEKEY Pos, 1, 0, "its place"
    BEEKEY CannotEnterHiveTicks, 1, 0, "and the time it had to stay out"
    BEENUM Health, 1, 5, "with its health"
    BEEKEY id, 1, 8, "and what it is"
    SAVED "flower_pos", 11, "the hive knows its flower"
    CMD "/summon bee 5 66 -12"
    BEES 1, "a second one"
    GOIN 1, "it goes in too"
    CMD "/summon bee 5 66 -12"
    BEES 1, "a third one"
    ADR x0, _lvl_main
    POS 5, 64, -10
    bl _bg_hive_free
    IS 1, "there is room for it"
    GOIN 1, "it goes in as well"
    ADR x0, _lvl_main
    POS 5, 64, -10
    bl _bg_hive_free
    IS 0, "now the hive is full"
    CMD "/summon bee 5 66 -12"
    BEES 1, "a fourth one"
    GOIN 0, "stays out"
    INSIDE 3, "three are in there"
    NOMORE bee
    ; broken by hand
    CALL3 _sv_break, 5, 64, -10
    BEES 3, "broken by hand it lets all of them out"
    ANGRY 1, "they are angry"
    HIVE 0, 1, 0, 600, 0
    bl hvsmoke
    CALL3 _sv_break, 5, 64, -10
    BEES 1, "over a campfire it comes out too"
    bl hvstayout
    IS 400, "but only stays out of hives for 400 ticks"
    HIVE 2, 1, 0, 600, 0
    CMD "/give @s diamond_axe[enchantments={\"minecraft:silk_touch\":1}]"
    CALL3 _sv_break, 5, 64, -10
    BEES 0, "silk touch keeps it in the item"
    COUNT item, 1, "which falls"
    bl hvitembees
    IS 1, "with the bee"
    ; the player takes the honey
    HIVE 5, 1, 0, 600, 0
    HVTIME 18000
    HOLD shears
    CLICK 5, 64, -10, DN, 2, "shears take the honeycombs"
    PROP 5, 64, -10, honey_level, 0, "the honey is gone"
    BEES 1, "the bee comes out, at night too"
    ANGRY 1, "angry"
    HIVE 5, 1, 0, 600, 0
    bl hvsmoke
    HOLD glass_bottle
    CLICK 5, 64, -10, DN, 2, "a bottle over a campfire"
    PROP 5, 64, -10, honey_level, 0, "takes the honey"
    BEES 0, "and no bee notices"
    ; a creative player
    HIVE 2, 1, 0, 600, 0
    CALL3 _bg_break, 5, 64, -10, 1
    COUNT item, 1, "a creative player's hive falls as an item"
    bl hvitembees
    IS 1, "with its bee"
    BEES 0, "which stays in it"
    HIVE 0
    CALL3 _bg_break, 5, 64, -10, 1
    COUNT item, 0, "an empty one does not"
    ; blasts: a bed's leaves nothing of the bees, TNT lets them out (power 1: stone holds)
    HIVE 0, 1, 0, 600, 0
    mov w1, #3
    bl hvblast
    BEES 0, "a bed's blast: no bee comes out"
    INSIDE -1, "and the hive is gone"
    HIVE 0, 1, 0, 600, 0
    mov w1, #0
    bl hvblast
    BEES 1, "TNT: the bee comes out"
    INSIDE -1, "and the hive is gone"
    ANGRY 1, "it is angry"
    ; nobody runs bees: they stay in the data, none is made twice
    ENTTYPE bee
    mov w19, w0
    bl _animal_ops_of
    mov x20, x0
    HIVE 0, 1, 700, 600, 0
    mov w0, w19
    mov x1, #0
    bl _animal_ops_set
    TICKS 3
    BEES 0, "without the bees' module none comes out"
    INSIDE 1, "it stays in the data"
    mov w0, w19
    mov x1, x20
    bl _animal_ops_set
    bl hvclean
    LEAVE
hvraintick:                                 ; the hive alone: the weather of a whole tick would set the rain back
    ENTER
    ADR x0, _lvl_main
    POS 5, 64, -10
    bl _lvl_be
    CKCALL _be_tick
    LEAVE
hvsmoke:                                    ; a lit campfire (its default state) under the hive
    ENTER
    SET 5, 63, -10, campfire
    LEAVE
hvstayout:                                  ; -> w0 CannotEnterHiveTicks of lastent
    ENTER 32+48*3
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "e"
    ADR x9, lastent
    ldr x2, [x9]
    bl _entsave_put
    mov x0, sp
    bl _nbtw_end
    add x0, sp, #32
    ldp x1, x2, [sp]
    bl _nbtr_root
    add x0, sp, #80
    add x1, sp, #32
    CSTR x2, "e"
    bl _nbtr_get
    add x0, sp, #128
    add x1, sp, #80
    CSTR x2, "CannotEnterHiveTicks"
    bl _nbtr_get
    mov w20, #-1
    cbz w0, 1f
    add x0, sp, #128
    bl _nbtr_int
    mov w20, w0
1:  mov x0, sp
    bl _nbtw_free
    mov w0, w20
    LEAVE
hvitembees:                                 ; -> w0 bees in the item lastent
    ENTER 48
    ADR x9, lastent
    ldr x0, [x9]
    add x0, x0, #EN_STACK
    CSTR x1, "minecraft:bees"
    mov x2, sp
    bl _item_comp_get
    ldr w9, [sp, #20]
    cmp w0, #9
    csel w0, w9, wzr, eq
    LEAVE
hvblast:                                    ; (w1 cause) in the middle of the hive
    ENTER
    fmov d0, #5.5
    MOV32 w9, 64
    scvtf d1, w9
    fmov d2, #0.5
    fadd d1, d1, d2
    fmov d2, #-9.5
    fmov s3, #1.0
    ADR x0, _lvl_main
    mov x2, #0
    mov x3, #0
    CKCALL _explode_as
    LEAVE
; ---------------------------------------------------------------- sculk
; Times and strengths: the tests of horizon-client-render/src/sculk.rs (vibrations_travel_one_block_per_tick,
; redstone_strength_falls_with_distance, wool_on_the_line_occludes, warning_levels_rise_with_a_cooldown_and_decay) and
; horizon-world/src/level/tests.rs (shrieker_responds_when_the_shriek_ends, catalyst_bloom_lasts_eight_ticks)
.macro EVENT ev, x, y, z, src=0             ; a game event in the middle of a block. src 0 nobody, 1 the player
    ADR x0, _lvl_main
    mov w1, #GE_\ev
    mov x2, #\src
    mov x3, #0
    mov w4, #-1
    MOV32 w9, \x
    MOV32 w10, \y
    MOV32 w11, \z
    fmov d3, #0.5
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    CKCALL _ge_post
.endm
.macro PHASE want, what
    PROP 5, 64, 5, sculk_sensor_phase, \want, "\what"
.endm
.set GE_FREQ_open, 10
.set GE_FREQ_close, 9
.macro HEARD want, what                     ; the frequency the sensor at 5 64 5 keeps
    ADR x0, _lvl_main
    mov w1, #5
    mov w2, #64
    mov w3, #5
    bl _lvl_be
    ldr w0, [x0, #BE_VIBFREQ]
    IS \want, "\what"
.endm
.macro WARN at, want, what                  ; 0 level, 4 ticks since, 8 cooldown
    ADR x9, _sculk_warn
    ldr w0, [x9, #\at]
    IS \want, "\what"
.endm
; ---------------------------------------------------------------- spawners and vaults (src/trial.s)
; fields of its records
.set TR_PTR, 64
.set TSM_DELAY, 0
.set TSM_TYPE, 40
.set TSM_CDELAY, 44
.set TVR_RESUMES, 0
.set TVR_TOTAL, 16
.set TVR_N, 20
.set TVR_NREW, 32
.set TVR_NCON, 36
.set TVR_SHOWN, 128
.macro REC what                             ; x19 the block entity at 5 64 5, x20 its record
    ADR x0, _lvl_main
    POS 5, 64, 5
    bl _lvl_be
    mov x19, x0
    mov x20, #0
    cbz x0, 66f
    ldr x20, [x0, #TR_PTR]
66: cmp x20, #0
    COND ne, "\what"
    cbz x20, trout
.endm
.macro FIELD at, v, what
    ldr w0, [x20, #\at]
    IS \v, "\what"
.endm
.macro LEFT what                            ; as many rewards as w22 says
    ldr w0, [x20, #TVR_N]
    cmp w0, w22
    COND eq, "\what", x22
.endm
.macro RULE name, v
    CSTR x0, "\name"
    bl _rule_find
    ADR x9, _sv_rules
    mov w10, #\v
    str w10, [x9, w0, uxtw #2]
.endm
.macro TYPEIS at, name, what
    CSTR x0, "minecraft:\name"
    bl _ent_find
    ldr w9, [x20, #\at]
    cmp w0, w9
    COND eq, "\what", x9
.endm
.macro EGGITEM kind, what                    ; the egg in slot 0 on the spawner at 5 64 5
    CSTR x0, "minecraft:\kind"
    bl _ent_find
    mov w4, w0
    ADR x0, _lvl_main
    POS 5, 64, 5
    ADR x5, _sv_inv
    CKCALL _trial_egg_item
    IS 1, "\what"
.endm
.macro SPAWNHAS key, name, want, what        ; NBT type of that entry of the next mob, as it is saved in x19
    mov x0, x19
    bl _trial_be_save
    CSTR x0, "\key"
    CSTR x1, "\name"
    bl spawnhas
    IS \want, "\what"
.endm
spawnhas:
    ENTER 2*48
    mov x20, x1
    mov x2, x0
    mov x0, sp
    mov x1, x19
    bl _bg_rawget
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "entity"
    bl _nbtr_get
    cbz w0, 9f
    mov x0, sp
    add x1, sp, #48
    mov x2, x20
    bl _nbtr_get
9:  LEAVE
; configurations of trial spawners from data packs (mobs/trial_spawner.rs Configs). The packs a and b come from
; test/structure_file.py; the world that holds them is open
.macro PACKED id, kind, ticks, what
    CMD "/setblock 5 64 5 air"
    CMD "/setblock 5 64 5 trial_spawner{normal_config:'\id'}"
    TICKS 1
    REC "\what: it runs"
    TYPEIS 40, \kind, "\what"
    ldr w0, [x20, #112+12]                  ; TL_CF0+CF_TICKS
    IS \ticks, "\what: its ticks"
.endm
packtrials:
    ENTER 64
    CKCALL _fn_load
    CSTR x0, "own:two"
    bl fntrial
    cbnz x0, 1f
    CSTR x0, "SKIP trial spawners of data packs: func.s has no _fn_trial yet (trial-func.patch)\n"
    bl _printf
    b 9f
1:  PACKED "own:deep/one", cow, 7, "from a pack"
    PACKED "own:two", chicken, 8, "of two packs the last"
    PACKED "minecraft:trial_chamber/breeze/normal", pig, 9, "in place of the game's own"
    PACKED "minecraft:trial_chamber/breeze/ominous", breeze, 20, "the others are still the game's"
    CMD "/setblock 5 64 5 air"
    CMD "/setblock 5 64 5 trial_spawner{normal_config:'own:bad'}"
    TICKS 1
    REC "a file that is none"
    ldr w0, [x20, #112+12]
    IS 40, "it takes the defaults"
    ; frozen while the world is open
    CMD "/reload"
    PACKED "own:two", chicken, 8, "still there after a reload"
    CMD "/setblock 5 64 5 air"
    CKCALL _fn_clear
    CSTR x0, "own:two"
    bl fntrial
    cmp x0, #0
    COND eq, "gone with the world"
9:  LEAVE
fntrial:                                    ; through the GOT: trial.s has a weak one
    adrp x16, _fn_trial@GOTPAGE
    ldr x16, [x16, _fn_trial@GOTPAGEOFF]
    br x16
trclean:
    ENTER
    bl skclean
    NOMORE cow
    NOMORE chicken
    NOMORE oak_boat
    NOMORE item
    STAND 5, 64, 1
    LEAVE
trout:                                      ; without its record the rest would only crash
    LEAVE
.macro ANYLIGHT p, d                        ; a spawner of named pigs that asks for no light and no grass
    CMD "/setblock 5 64 5 spawner{Delay:\d,MinSpawnDelay:5,MaxSpawnDelay:5,SpawnCount:20,MaxNearbyEntities:100,SpawnRange:2,Mine:7,SpawnData:{entity:{id:'minecraft:pig'\p},custom_spawn_rules:{block_light_limit:[0,15],sky_light_limit:{min_inclusive:0,max_inclusive:15}}}}"
.endm
spawners:
    ENTER 64
    ADR x28, _bx
    MODE GM_SURVIVAL
    bl trclean
    ANYLIGHT ",Health:3f", 3
    TICKS 3
    REC "a spawner has a record once it ticks"
    FIELD TSM_DELAY, 0, "its delay counts down"
    FIELD TSM_CDELAY, 0, "and the client's"
    TYPEIS TSM_TYPE, pig, "the kind inside"
    COUNT pig, 0, "nothing before the end of it"
    TICKS 1
    CSTR x0, "minecraft:pig"
    bl howmany
    mov w21, w0
    cmp w0, #1
    COND ge, "then it spawns", x21
    cbz w21, trout
    ADR x9, lastent
    ldr x9, [x9]
    ldr s0, [x9, #EN_HEALTH]
    fmov s1, #3.0
    fcmp s0, s1
    COND eq, "with what the data says"
    FIELD TSM_DELAY, 5, "and waits again"
    mov x0, x19
    bl _trial_be_save
    TRSAVED Delay, 5, "saved with the delay"
    TRSAVED Mine, 7, "and with what this game does not know"
    ; nobody near, then switched off
    STAND 5, 64, -13
    TICKS 3
    FIELD TSM_DELAY, 5, "without a player near it stands still"
    STAND 5, 64, 1
    RULE spawner_blocks_work, 0
    TICKS 3
    FIELD TSM_DELAY, 5, "and with the rule off"
    ADR x0, _lvl_main
    POS 5, 64, 5
    mov w4, #0
    bl _trial_egg
    IS 2, "then an egg does nothing either"
    RULE spawner_blocks_work, 1
    ; an egg
    CSTR x0, "minecraft:cow"
    bl _ent_find
    mov w4, w0
    ADR x0, _lvl_main
    POS 5, 64, 5
    bl _trial_egg
    IS 1, "an egg changes it"
    TYPEIS TSM_TYPE, cow, "to its kind"
    ; with data of its own, for a player with commands (spawner.rs set_entity_data)
    GIVE "cow_spawn_egg[entity_data={id:\"minecraft:cow\",Tags:[\"egg\"],NoAI:1b}]"
    ADR x9, _save_ws
    str wzr, [x9, #WS_COMMANDS]
    EGGITEM cow, "the same egg without commands"
    SPAWNHAS SpawnData, NoAI, 0, "brings only its kind"
    ADR x9, _save_ws
    mov w10, #1
    str w10, [x9, #WS_COMMANDS]
    EGGITEM cow, "and with them"
    SPAWNHAS SpawnData, NoAI, 1, "its data as well"
    SPAWNHAS SpawnData, id, 8, "beside the kind"
    COUNT cow, 0, "no cow yet"
    TICKS 5
    mov w21, #10                            ; all its tries may hit a pig, the floor or itself: then it tries again at once
1:  TICKS 1
    CSTR x0, "minecraft:cow"
    bl howmany
    cbnz w0, 2f
    subs w21, w21, #1
    b.ne 1b
2:  cmp w0, #1
    COND ge, "the cows come with the rules of before", x0
    TYPEIS TSM_TYPE, cow, "and more of them"
    ; loaded again
    mov x0, x19
    bl _trial_be_save
    mov x0, x19
    bl _trial_be_free
    TICKS 1
    REC "read again"
    TYPEIS TSM_TYPE, cow, "it is still cows"
    ; too many around
    bl trclean
    CMD "/setblock 5 64 5 spawner{Delay:0,MinSpawnDelay:5,MaxSpawnDelay:5,SpawnCount:20,MaxNearbyEntities:3,SpawnRange:2,SpawnData:{entity:{id:pig,NoAI:1b},custom_spawn_rules:{}}}"
    TICKS 20
    COUNT pig, 3, "no more than MaxNearbyEntities"
    ; the ordinary rule: pigs want grass
    bl trclean
    CMD "/setblock 5 64 5 spawner{Delay:0,MinSpawnDelay:5,MaxSpawnDelay:5,SpawnCount:20,SpawnRange:2,SpawnData:{entity:{id:pig}}}"
    TICKS 12
    COUNT pig, 0, "no pigs on stone"
    CMD "/fill 1 63 1 14 63 12 grass_block"
    TICKS 6
    CSTR x0, "minecraft:pig"
    bl howmany
    cmp w0, #1
    COND ge, "but on grass", x0
    ; light rules that do not fit
    bl trclean
    CMD "/setblock 5 64 5 spawner{Delay:0,MinSpawnDelay:5,MaxSpawnDelay:5,SpawnCount:20,SpawnRange:2,SpawnData:{entity:{id:pig},custom_spawn_rules:{block_light_limit:7}}}"
    TICKS 12
    COUNT pig, 0, "block light must be 7"
    ; potentials
    bl trclean
    CMD "/setblock 5 64 5 spawner{Delay:0,MinSpawnDelay:300,MaxSpawnDelay:300,SpawnCount:20,MaxNearbyEntities:100,SpawnRange:2,SpawnPotentials:[{weight:0,data:{entity:{id:pig}}},{weight:3,data:{entity:{id:chicken},custom_spawn_rules:{}}}]}"
    TICKS 1
    REC "one with potentials"
    TYPEIS TSM_TYPE, chicken, "the one with weight"
    COUNT pig, 0, "no pig"
    CSTR x0, "minecraft:chicken"
    bl howmany
    cmp w0, #1
    COND ge, "chickens", x0
    FIELD TSM_DELAY, 300, "Delay as Min and Max"
    ; what is no mob: read from the data
    bl trclean
    CMD "/setblock 5 64 5 spawner{Delay:0,MinSpawnDelay:300,MaxSpawnDelay:300,SpawnCount:20,MaxNearbyEntities:4,SpawnRange:3,SpawnData:{entity:{id:oak_boat}}}"
    TICKS 1
    CSTR x0, "minecraft:oak_boat"
    bl howmany
    cmp w0, #1
    COND ge, "boats", x0
    SET 5, 64, 5, air
    bl trclean
    LEAVE

.macro VSTATE v, what
    PROP 5, 64, 5, vault_state, \v, "\what"
.endm
vaults:
    ENTER 64
    ADR x28, _bx
    MODE GM_SURVIVAL
    bl trclean
    STAND 5, 64, -3
    CMD "/setblock 5 64 5 vault{config:{key_item:{id:'minecraft:stick',count:2}}}"
    TICKS 21
    REC "a vault has a record once it ticks"
    VSTATE 0, "nobody near: inactive"
    FIELD TVR_SHOWN+SK_COUNT, 0, "and shows nothing"
    STAND 5, 64, 1                          ; four blocks away: 4 is not closer than 4
    TICKS 21
    VSTATE 0, "at the edge of its range it sleeps"
    STAND 5, 64, 2
    TICKS 21
    VSTATE 1, "nearer it wakes"
    FIELD TVR_NCON, 1, "it sees one player"
    ldr w0, [x20, #TVR_SHOWN+SK_COUNT]
    cmp w0, #1
    COND ge, "and shows something", x0
    STAND 5, 64, 1
    TICKS 21
    VSTATE 1, "it stays awake up to 4.5"
    HOLD stone, 5
    CLICK 5, 64, 5, DN, 2, "a wrong key"
    HAND 5, "is not taken"
    HOLD stick, 1
    CLICK 5, 64, 5, DN, 2, "too few of the right one"
    HAND 1, "are not taken"
    VSTATE 1, "nothing opens"
    HOLD stick, 5
    CLICK 5, 64, 5, DN, 2, "the right key"
    HAND 3, "costs two"
    VSTATE 2, "unlocks it"
    FIELD TVR_NREW, 1, "the player had it"
    ldr w21, [x20, #TVR_TOTAL]
    ldr w22, [x20, #TVR_N]
    cmp w21, w22
    ccmp w21, #1, #8, eq
    COND ge, "with rewards", x21
    TICKS 14                                ; block entities tick before the time goes on: the first one still sees the click's
    VSTATE 2, "for 14 ticks"
    TICKS 1
    VSTATE 3, "then it opens"
    COUNT item, 0, "nothing yet"
    TICKS 19
    LEFT "nothing in the first second"
    TICKS 1
    sub w22, w22, #1
    LEFT "then the first one"
    CSTR x0, "minecraft:item"
    bl howmany
    IS 1, "lies there"
    ; saved and read again in the middle
    mov x0, x19
    bl _trial_be_save
    mov x0, x19
    bl _trial_be_free
    TICKS 1
    REC "read again"
    LEFT "the rest is still in it"
    FIELD TVR_NREW, 1, "and who had it"
1:  cbz w22, 2f
    TICKS 20
    sub w22, w22, #1
    b 1b
2:  FIELD TVR_N, 0, "all out"
    VSTATE 3, "still open"
    TICKS 20
    VSTATE 0, "closed: it does not see this player any more"
    TICKS 25
    VSTATE 0, "nor later"
    ; somebody else keeps it awake: still not twice
    STATE 5, 64, 5
    mov w1, #K_vault_state
    mov w2, #1
    bl _bx_pset
    mov w4, w0
    ADR x0, _lvl_main
    POS 5, 64, 5
    mov w5, #UPD_ALL
    CKCALL _lvl_set
    HOLD stick, 5
    CLICK 5, 64, 5, DN, 2, "a second time"
    HAND 5, "it takes no key"
    SET 5, 64, 5, air
    bl trclean
    LEAVE

; ---- trial spawners. Times: Horizon's mobs/trial_spawner.rs (40 ticks after a player is found, 40 after the last mob, a reward
; every 30, bad omen of level 2 is 36000 ticks of trial omen)
.set TTL_COOL, 0
.set TTL_NEXT, 8
.set TTL_TOTAL, 16
.set TTL_NDET, 20
.set TTL_NMOB, 24
.set TTL_TYPE, 40
.macro TSTATE v, what
    PROP 5, 64, 5, trial_spawner_state, \v, "\what"
.endm
.macro TRIAL more=""                        ; two zombies, one after the other, ten ticks between them
    CMD "/setblock 5 64 5 trial_spawner{target_cooldown_length:200\more,normal_config:{total_mobs:2f,total_mobs_added_per_player:0f,simultaneous_mobs:1f,simultaneous_mobs_added_per_player:0f,ticks_between_spawn:10,spawn_potentials:[{weight:1,data:{entity:{id:zombie,NoAI:1b,Pos:[7.5d,64d,5.5d]}}}],loot_tables_to_eject:[{weight:1,data:'spawners/trial_chamber/key'}]},ominous_config:{total_mobs:1f,simultaneous_mobs:1f,ticks_between_spawn:10,spawn_potentials:[{weight:1,data:{entity:{id:husk,NoAI:1b,Pos:[7.5d,64d,5.5d]}}}],items_to_drop_when_ominous:'spawners/trial_chamber/consumables'}}"
.endm
.macro UNTIL at, off                        ; ticks up to the one before the time in the record plus off
    ldr x0, [x20, #\at]
    ADR x9, _lvl_main
    ldr x9, [x9, #LVL_TIME]
    sub x0, x0, x9
    add x0, x0, #\off
    cmp x0, #0
    b.le 77f
    cmp x0, #400
    b.gt 77f
    bl ticks
77:
.endm
.macro KILL n                               ; the last one counted is gone
    COUNT \n, 1, "one \n"
    ADR x9, lastent
    ldr x0, [x9]
    cbz x0, trout
    bl _ent_remove
.endm
.macro EFFECT name                          ; w0 its amplifier or -1
    CSTR x0, "minecraft:\name"
    bl _eff_find
    mov w1, w0
    ADR x9, _ent_g
    ldr x0, [x9, #248]                      ; G_VIT
    bl _vit_effect
.endm
trials:
    ENTER 64
    ADR x28, _bx
    MODE GM_SURVIVAL
    bl trclean
    STAND 5, 64, -13
    TRIAL
    TICKS 2
    REC "a trial spawner has a record once it ticks"
    TSTATE 1, "it waits for players"
    TYPEIS TTL_TYPE, zombie, "and knows its first mob"
    TICKS 21
    TSTATE 1, "nobody within 14 blocks"
    MODE GM_CREATIVE
    STAND 5, 64, 1
    TICKS 21
    TSTATE 1, "players in creative mode do not count"
    MODE GM_SURVIVAL
    CMD "/fill 1 64 3 9 67 3 stone"
    TICKS 21
    TSTATE 1, "nor those behind a wall"
    CMD "/fill 1 64 3 9 67 3 glass"
    TICKS 21
    TSTATE 2, "but behind glass"
    CMD "/fill 1 64 3 9 67 3 air"
    FIELD TTL_NDET, 1, "one player"
    COUNT zombie, 0, "nothing yet"
    UNTIL TTL_NEXT, 0
    COUNT zombie, 0, "nothing for 40 ticks"
    TICKS 1
    COUNT zombie, 1, "then the first"
    FIELD TTL_TOTAL, 1, "counted"
    FIELD TTL_NMOB, 1, "and known"
    TICKS 25
    COUNT zombie, 1, "one at a time"
    ; saved in the middle
    mov x0, x19
    bl _trial_be_save
    TRSAVED total_mobs_spawned, 1, "saved: one so far"
    mov x0, x19
    bl _trial_be_free
    TICKS 1
    REC "read again"
    TICKS 3
    FIELD TTL_NMOB, 1, "it finds its mob again"
    FIELD TTL_TOTAL, 1, "and goes on where it was"
    KILL zombie
    TICKS 1
    FIELD TTL_NMOB, 0, "it notices"
    TICKS 9
    COUNT zombie, 0, "ten ticks between them"
    TICKS 1
    COUNT zombie, 1, "the second"
    TICKS 1
    TSTATE 2, "active while it lives"
    KILL zombie
    TICKS 1
    TSTATE 3, "both dead: the reward is next"
    FIELD TTL_TOTAL, 0, "the count starts over"
    TICKS 39
    TSTATE 3, "after 39 ticks still closed"
    TICKS 1
    TSTATE 4, "open after 40"
    COUNT item, 0, "nothing out"
    TICKS 19
    COUNT item, 0, "nor one tick before the 60th"
    TICKS 1
    COUNT item, 1, "one reward for one player"
    FIELD TTL_NDET, 0, "who is through"
    TSTATE 4, "still open"
    TICKS 30
    TSTATE 5, "then it closes"
    COUNT item, 1, "with no more rewards"
    UNTIL TTL_COOL, 0
    TSTATE 5, "for as long as the data says"
    TICKS 1
    TSTATE 1, "and waits again"
    ; no mobs in this world
    TICKS 21
    TSTATE 2, "and sees the player"
    RULE spawner_blocks_work, 0
    TICKS 1
    TSTATE 1, "with the rule off it stops"
    FIELD TTL_NDET, 0, "and forgets who was there"
    TICKS 21
    TSTATE 1, "nothing happens"
    CSTR x0, "minecraft:cow"
    bl _ent_find
    mov w4, w0
    ADR x0, _lvl_main
    POS 5, 64, 5
    bl _trial_egg
    IS 2, "no egg either"
    RULE spawner_blocks_work, 1
    ; an egg
    CSTR x0, "minecraft:creeper"
    bl _ent_find
    mov w4, w0
    ADR x0, _lvl_main
    POS 5, 64, 5
    bl _trial_egg
    IS 1, "an egg changes it"
    TSTATE 0, "it starts over"
    TICKS 1
    TYPEIS TTL_TYPE, creeper, "with its kind"
    TSTATE 1, "and waits"
    mov x0, x19
    bl _trial_be_save
    mov x0, x19
    bl _trial_be_free
    TICKS 1
    REC "read again"
    STATE 5, 64, 5
    mov w1, #K_trial_spawner_state
    mov w2, #0
    bl _bx_pset
    mov w4, w0
    ADR x0, _lvl_main
    POS 5, 64, 5
    mov w5, #UPD_ALL
    CKCALL _lvl_set
    TICKS 1
    TYPEIS TTL_TYPE, creeper, "saved with it"
    GIVE "husk_spawn_egg[entity_data={id:\"minecraft:husk\",NoAI:1b}]"
    EGGITEM husk, "an egg with data"
    TICKS 2                                 ; it picks while it waits: what it shows was made once
    TYPEIS TTL_TYPE, husk, "is taken"
    mov x0, x19
    bl _trial_be_save
    SPAWNHAS spawn_data, NoAI, 1, "with its data"
    GIVE "creeper_spawn_egg"
    EGGITEM creeper, "back to the creeper"
    TICKS 2                                 ; it picks while it waits: what it shows was made once
    TYPEIS TTL_TYPE, creeper, "without data"
    mov x0, x19
    bl _trial_be_save
    SPAWNHAS spawn_data, NoAI, 0, "nothing is left of it"
    ; bad omen
    bl trclean
    NOMORE zombie
    NOMORE creeper
    STAND 5, 64, 1
    TRIAL
    TICKS 1
    TICKS 21
    REC "a new one"
    TSTATE 2, "it runs"
    UNTIL TTL_NEXT, 1
    COUNT zombie, 1, "with a zombie"
    CMD "/effect give @s bad_omen 100 1"
    EFFECT bad_omen
    IS 1, "bad omen of level 2"
    TICKS 21
    EFFECT bad_omen
    IS -1, "it is gone"
    EFFECT trial_omen
    IS 0, "for trial omen"
    PROP 5, 64, 5, ominous, 1, "the spawner is ominous"
    COUNT zombie, 0, "its zombie went away"
    UNTIL TTL_NEXT, 1
    COUNT husk, 1, "the other config has husks"
    COUNT ominous_item_spawner, 0, "no item yet"
    UNTIL TTL_COOL, 0
    COUNT ominous_item_spawner, 0, "for 160 ticks"
    TICKS 1
    COUNT ominous_item_spawner, 1, "then one hangs over them"
    ADR x9, lastent
    ldr x21, [x9]
    cbz x21, trout
    ldr w0, [x21, #EN_STACK+SK_COUNT]
    IS 1, "with one item"
    ldr x22, [x21, #560]                    ; how long
    sub x9, x22, #60
    cmp x9, #60
    COND ls, "that falls after 3 to 6 seconds", x22
    sub w0, w22, #1
    bl ticks
    COUNT ominous_item_spawner, 1, "it waits until then"
    COUNT item, 0, "and has let nothing go"
    TICKS 2
    COUNT ominous_item_spawner, 0, "it is gone"
    CSTR x0, "minecraft:item"
    bl howmany
    IS 1, "its item came down"
    ; done: ominous rewards, a cooldown in which nobody is seen
    KILL husk
    TICKS 2
    TSTATE 3, "one husk was all"
    SET 5, 64, 5, air
    CMD "/effect clear @s"
    NOMORE husk
    NOMORE zombie
    NOMORE ominous_item_spawner
    bl trclean
    LEAVE

skclean:                                    ; stone below, air above from 1..12, a player far from everything
    ENTER
    NOMORE item
    NOMORE pig
    NOMORE experience_orb
    STAND 0, 64, -12
    CMD "/fill 1 64 1 14 68 12 air"
    CMD "/fill 1 63 1 14 63 12 stone"
    ADR x9, _sculk_warn
    stp wzr, wzr, [x9]
    str wzr, [x9, #8]
    TICKS 2
    LEAVE
skhear:                                     ; (w0 distance along x) -> w0 the power of a fresh sensor that hears it
    ENTER
    mov w19, w0
    SET 5, 64, 5, air
    SET 5, 64, 5, sculk_sensor
    TICKS 1
    ADR x0, _lvl_main
    mov w1, #GE_equip                       ; its own block_place a sensor does not hear
    mov x2, #0
    mov x3, #0
    mov w4, #-1
    fmov d3, #5.5
    scvtf d0, w19
    fadd d0, d0, d3
    MOV32 w9, 64
    scvtf d1, w9
    fmov d2, #0.5
    fadd d1, d1, d2
    fmov d2, d3
    CKCALL _ge_post
    TICKS 10
    PROP 5, 64, 5, sculk_sensor_phase, 1, "it hears it"
    STATE 5, 64, 5
    GP w0, power
    LEAVE
.macro STRENGTH d, want
    mov w0, #\d
    bl skhear
    IS \want, "the signal at that distance", #\d
    TICKS 45                                ; its scheduled ticks stay when it is replaced
.endm
skcursors:                                  ; -> w0 sculk blocks around the catalyst
    ENTER
    ADR x28, _bx
    CSTR x0, "minecraft:sculk"
    bl _blk_find
    mov w19, w0
    mov w20, #0
    mov w21, #1
1:  mov w22, #1
2:  ADR x0, _lvl_main
    mov w1, w21
    mov w2, #63
    mov w3, w22
    bl _lvl_get
    BLKOF w9, w0
    cmp w9, w19
    cinc w20, w20, eq
    add w22, w22, #1
    cmp w22, #13
    b.ne 2b
    add w21, w21, #1
    cmp w21, #15
    b.ne 1b
    mov w0, w20
    LEAVE
sculk:
    ENTER 16
    ADR x28, _bx
    MODE GM_SURVIVAL
    bl skclean
    ADR x9, _ge_on
    ldr w0, [x9]
    IS 0, "without a sensor nothing listens"
    ; the player's UUID goes with what they are heard doing and with what they shot, and into the file (sculk.rs vibration_uuid)
    ADR x9, _passive_player_uuid
    ldp x10, x11, [x9]
    stp x10, x11, [sp]
    MOV64 x10, 0x0000000100000002
    MOV64 x11, 0x0000000300000004
    stp x10, x11, [x9]
    SET 5, 64, 5, sculk_sensor
    TICKS 1
    ADR x0, _lvl_main
    mov w1, #GE_equip
    mov x2, #1
    mov x3, #1
    mov w4, #-1
    MOV64 x9, 0x4020800000000000            ; 8.25
    fmov d0, x9
    MOV64 x9, 0x4050200000000000            ; 64.5
    fmov d1, x9
    fmov d2, #5.5
    CKCALL _ge_post
    CMD "/execute if data block 5 64 5 {listener:{selector:{event:{source:[I;1,2,3,4],projectile_owner:[I;1,2,3,4]}}}} run setblock 9 64 9 stone"
    THERE 9, 64, 9, stone, "a sensor keeps the player's UUID, as source and as owner"
    ADR x9, _passive_player_uuid
    ldp x10, x11, [sp]
    stp x10, x11, [x9]
    SET 5, 64, 5, air
    bl skclean
    ; what never heard anything is saved with the defaults (block_entity_nbt.rs), and what the data has stays
    SET 5, 64, 5, sculk_sensor
    CMD "/execute if data block 5 64 5 {last_vibration_frequency:0,listener:{event_delay:0,selector:{tick:-1L}}} run setblock 9 64 9 gold_block"
    THERE 9, 64, 9, gold_block, "a new sensor's data has the defaults"
    SET 5, 64, 5, sculk_shrieker
    CMD "/execute if data block 5 64 5 {warning_level:0,listener:{event_delay:0,selector:{tick:-1L}}} run setblock 9 64 9 iron_block"
    THERE 9, 64, 9, iron_block, "a new shrieker's too"
    SET 5, 64, 5, sculk_catalyst
    CMD "/execute if data block 5 64 5 cursors run setblock 9 64 9 stone"
    THERE 9, 64, 9, stone, "a new catalyst has cursors"
    CMD "/setblock 5 64 5 air"
    CMD "/setblock 5 64 5 sculk_shrieker{warning_level:3}"
    CMD "/execute if data block 5 64 5 {warning_level:3,listener:{event_delay:0}} run setblock 9 64 9 gold_block"
    THERE 9, 64, 9, gold_block, "a shrieker placed with data keeps its level and gets the rest"
    CMD "/setblock 5 64 5 air"
    CMD "/setblock 5 64 5 sculk_sensor{last_vibration_frequency:7,listener:{event_delay:4,selector:{tick:-1L},event:{game_event:'minecraft:step',distance:2.0f,pos:[5.5d,64.5d,7.5d]}}}"
    CMD "/execute if data block 5 64 5 {last_vibration_frequency:7,listener:{event_delay:4,event:{game_event:'minecraft:step'}}} run setblock 9 64 9 stone"
    THERE 9, 64, 9, stone, "a sensor's own data is not touched"
    SET 5, 64, 5, air
    bl skclean
    ; four blocks away: chosen in the tick after, then a tick for each block
    SET 5, 64, 5, sculk_sensor
    TICKS 1
    ADR x9, _ge_on
    ldr w0, [x9]
    IS 1, "now something does"
    EVENT block_place, 9, 64, 5
    TICKS 4
    PHASE 0, "the vibration is still on its way"
    TICKS 1
    PHASE 1, "after four blocks it is there"
    PROP 5, 64, 5, power, 8, "with 8 at half the way"
    EVENT block_place, 5, 64, 6
    TICKS 28
    PHASE 1, "active for 30 ticks"
    TICKS 1
    PHASE 2, "then it rests"
    PROP 5, 64, 5, power, 0, "without power"
    TICKS 9
    PHASE 2, "for 10 ticks"
    TICKS 1
    PHASE 0, "and listens again"
    TICKS 5
    PHASE 0, "what came meanwhile is not heard"
    STRENGTH 0, 15
    STRENGTH 1, 14
    STRENGTH 4, 8
    STRENGTH 8, 1
    ; a comparator reads the frequency
    bl skclean
    SET 5, 64, 5, sculk_sensor
    CMD "/setblock 5 64 6 comparator[facing=north]"
    EVENT eat, 5, 64, 4
    TICKS 6
    PHASE 1, "it hears somebody eat"
    PROP 5, 64, 6, powered, 1, "the comparator is on"
    mov w1, #5
    mov w2, #64
    mov w3, #6
    PK x0, w1, w2, w3
    bl _bx_cmpget
    IS 8, "with the frequency of eating"
    ; what the block handlers tell: a chest (the others: part sculk of e2e_blocks.py)
    bl skclean
    SET 5, 64, 5, sculk_sensor
    SET 7, 64, 5, chest
    TICKS 1
    CALL3 _bg_viewers, 7, 64, 5, 1
    TICKS 3
    HEARD GE_FREQ_open, "a chest opens"
    TICKS 45
    CALL3 _bg_viewers, 7, 64, 5, 0
    TICKS 3
    HEARD GE_FREQ_close, "and closes"
    ; wool in between, wool beside it
    bl skclean
    SET 5, 64, 5, sculk_sensor
    SET 7, 64, 5, white_wool
    TICKS 1
    EVENT block_place, 9, 64, 5
    TICKS 8
    PHASE 0, "wool on the line swallows it"
    SET 7, 64, 5, air
    SET 7, 65, 5, white_wool
    EVENT block_place, 9, 64, 5
    TICKS 8
    PHASE 1, "wool beside the line does not"
    ; out of range, what it cannot hear
    bl skclean
    SET 5, 64, 5, sculk_sensor
    TICKS 1
    EVENT block_place, 14, 64, 5
    EVENT jukebox_play, 6, 64, 5
    TICKS 12
    PHASE 0, "nine blocks are too far, and a jukebox is not heard"
    ; the nearest wins
    EVENT explode, 8, 64, 5
    EVENT step, 6, 64, 5
    TICKS 3
    PHASE 1, "the nearest of a tick arrives first"
    PROP 5, 64, 5, power, 14, "from one block away"
    ; a calibrated sensor: 16 blocks, 10 ticks, one frequency
    bl skclean
    CMD "/setblock 5 64 5 calibrated_sculk_sensor[facing=south]"
    TICKS 1
    EVENT block_place, 13, 64, 5
    TICKS 9
    PHASE 1, "a calibrated sensor hears it 8 blocks away"
    PROP 5, 64, 5, power, 8, "as half the way"
    TICKS 8
    PHASE 1, "it is active for 10 ticks"
    TICKS 1
    PHASE 2, "then it rests"
    TICKS 12
    SET 5, 64, 4, redstone_block
    TICKS 12
    EVENT step, 6, 64, 5
    TICKS 4
    PHASE 0, "with 15 behind it a step is nothing"
    EVENT explode, 6, 64, 5
    TICKS 4
    PHASE 1, "an explosion is what it waits for"
    SET 5, 64, 4, air
    ; the player: walking beside it, sneaking, standing on it
    bl skclean
    SET 5, 64, 5, sculk_sensor
    TICKS 2
    EVENT hit_ground, 6, 64, 5, 1
    TICKS 4
    PHASE 1, "the player lands beside it"
    bl skclean
    SET 5, 64, 5, sculk_sensor
    TICKS 2
    ADR x9, pl
    ldr w10, [x9, #PL_FLAGS]
    mov w19, w10
    orr w10, w10, #PF_SNEAK
    str w10, [x9, #PL_FLAGS]
    EVENT hit_ground, 6, 64, 5, 1
    TICKS 1
    ADR x9, pl
    str w19, [x9, #PL_FLAGS]
    TICKS 4
    PHASE 0, "sneaking they are not heard"
    ; data on its way is saved and read back
    EVENT block_place, 9, 64, 5
    TICKS 2
    ADR x0, _lvl_main
    POS 5, 64, 5
    bl _lvl_be
    mov x19, x0
    CKCALL _sculk_be_save
    mov x0, x19
    CKCALL _sculk_be_free
    TICKS 2
    PHASE 0, "saved and loaded it is still on its way"
    TICKS 1
    PHASE 1, "and arrives when it would have"

    ; shriekers
    bl skclean
    CMD "/setblock 5 64 5 sculk_shrieker[can_summon=true]"
    TICKS 1
    EVENT step, 6, 64, 5, 1
    TICKS 4
    PROP 5, 64, 5, shrieking, 0, "a shrieker does not hear steps"
    EVENT sculk_sensor_tendrils_clicking, 6, 64, 5
    TICKS 4
    PROP 5, 64, 5, shrieking, 0, "nor a sensor that nobody set off"
    EVENT sculk_sensor_tendrils_clicking, 6, 64, 5, 1
    TICKS 2
    PROP 5, 64, 5, shrieking, 1, "but one that the player did"
    WARN 0, 1, "the first warning"
    ADR x9, _sculk_warn
    ldr w0, [x9, #8]
    sub w9, w0, #199
    cmp w9, #1
    COND ls, "no other for 200 ticks", x0
    TICKS 88
    PROP 5, 64, 5, shrieking, 1, "it shrieks for 90 ticks"
    TICKS 2
    PROP 5, 64, 5, shrieking, 0, "then it is over"
    EVENT sculk_sensor_tendrils_clicking, 6, 64, 5, 1
    TICKS 3
    PROP 5, 64, 5, shrieking, 0, "a warned player sets nothing off"
    TICKS 110
    EVENT sculk_sensor_tendrils_clicking, 6, 64, 5, 1
    TICKS 3
    WARN 0, 2, "after that comes the second"
    TICKS 95
    ADR x9, _sculk_warn
    mov w10, #4
    mov w11, #12000
    stp w10, w11, [x9]
    str wzr, [x9, #8]
    TICKS 1
    WARN 0, 3, "after 12000 ticks one is forgotten"
    WARN 4, 0, "and counted from the start"
    ; a placed one warns nobody
    bl skclean
    SET 5, 64, 5, sculk_shrieker
    TICKS 1
    EVENT sculk_sensor_tendrils_clicking, 6, 64, 5, 1
    TICKS 3
    PROP 5, 64, 5, shrieking, 1, "a placed one shrieks too"
    WARN 0, 0, "without a warning"
    ; a sensor sets off a shrieker
    bl skclean
    CMD "/setblock 5 64 5 sculk_shrieker[can_summon=true]"
    SET 5, 64, 8, sculk_sensor
    TICKS 2
    EVENT hit_ground, 6, 64, 8, 1
    TICKS 10
    PROP 5, 64, 5, shrieking, 1, "the player sets off a shrieker through a sensor"
    WARN 0, 1, "and is warned"

    ; catalysts
    bl skclean
    SET 5, 64, 5, sculk_catalyst
    TICKS 1
    CMD "/summon pig 8 64 5 {NoAI:1b}"
    COUNT pig, 1, "a pig"
    CMD "/kill @e[type=pig]"
    TICKS 1
    PROP 5, 64, 5, bloom, 1, "it dies near a catalyst"
    TICKS 6
    PROP 5, 64, 5, bloom, 1, "which blooms for 8 ticks"
    TICKS 2
    PROP 5, 64, 5, bloom, 0, "and not longer"
    COUNT experience_orb, 0, "it leaves no experience"
    TICKS 20
    bl skcursors
    cmp w0, #1
    COND ge, "some stone is sculk now", x0
    bl skclean
    SET 5, 64, 5, sculk_catalyst
    ADR x0, _lvl_main
    fmov d0, #7.5
    MOV32 w9, 64
    scvtf d1, w9
    fmov d2, #5.5
    CKCALL _sculk_catalyst
    mov x19, x0
    cmp x0, #0
    COND ne, "the catalyst is found"
    mov x1, x19
    ADR x0, _lvl_main
    mov w2, #40
    fmov d0, #7.5
    MOV32 w9, 64
    scvtf d1, w9
    fmov d2, #5.5
    CKCALL _sculk_charge
    TICKS 80
    bl skcursors
    cmp w0, #2
    COND ge, "a charge of 40 spreads", x0
    ADR x0, _lvl_main
    fmov d0, #14.5
    MOV32 w9, 64
    scvtf d1, w9
    fmov d2, #5.5
    CKCALL _sculk_catalyst
    cmp x0, #0
    COND eq, "nine blocks away none is found"

    ; farmland that turns to dirt lifts who stands on it (Block.pushEntitiesUp)
    bl skclean
    CMD "/setblock 5 63 5 farmland[moisture=0]"
    STAND 5, 63, 5
    ADR x9, pl
    ldr d0, [x9, #PL_POS+8]
    fmov d1, #0.9375
    fadd d0, d0, d1
    str d0, [x9, #PL_POS+8]
    CMD "/setblock 5 64 7 stone"
    ADR x0, _bx
    ADR x1, _lvl_main
    str x1, [x0, #BX_LVL]
    mov w1, #5
    mov w2, #63
    mov w3, #5
    PK x0, w1, w2, w3
    mov x19, x0
    STATE 5, 63, 5
    mov w1, w0
    mov x0, x19
    mov w2, #NF_PUSH_UP
    bl _bx_notify
    ADR x9, pl
    ldr d0, [x9, #PL_POS+8]
    fcvtzs w0, d0
    IS 64, "farmland turning to dirt lifts the player"
    bl skclean
    LEAVE
; aicore.s does not have this one yet (animal_land_bee.s asks for it): no place found
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
    .globl _ai_rand_air_towards
    .weak_definition _ai_rand_air_towards
_ai_rand_air_towards:
    mov w0, #0
    ret
.text

; ---- the same three in a server's world: they turn and burn by its data and do nothing else. The numbers: Horizon's
; mobs/spawner.rs client_tick (1000 / (delay + 200) a tick), game/blocks/trial_visuals.rs (1000 or 200 / (delay + 200)), a vault 10
; degrees a tick
.set TSM_SPIN, 48
.set TTL_SPIN, 96
.set TVR_SPIN, 88
.macro TOLD what                            ; as remote.s does it when the data has come: x19 BE*, x20 its record after a tick
    ADR x0, _lvl_main
    POS 5, 64, 5
    bl _lvl_be
    mov x19, x0
    bl _trial_client_be
    CTICKS 1
    ldr x20, [x19, #TR_PTR]
    cmp x20, #0
    COND ne, "\what"
    cbz x20, trout
.endm
.macro TURNED at, v, what                    ; how far, in ten thousandths, rounded down
    ldr d0, [x20, #\at]
    MOV32 w9, 10000
    scvtf d1, w9
    fmul d0, d0, d1
    fcvtzs w0, d0
    MOV32 w1, \v
    cmp w0, w1
    COND eq, "\what", x0
.endm
.macro SPARKS lo, hi, what                   ; particles a level event 3015 makes
    bl _pt_clear
    ADR x0, _lvl_main
    POS 5, 64, 5
    mov w4, #1
    mov w5, #0
    CKCALL _trial_client_event
    ADR x0, _lvl_main
    CKCALL _pt_tick
    bl _pt_count
    cmp w0, #\lo
    ccmp w0, #\hi, #2, hs
    COND ls, "\what", x0
.endm
cticks:
    ENTER
    mov w19, w0
1:  ADR x0, _lvl_main
    CKCALL _trial_client_tick
    subs w19, w19, #1
    b.ne 1b
    LEAVE
.data
p_near: .byte 5, 1, 0,0,0,0,0,0,0,1, 0,0,0,0,0,0,0,2, 4
    .ascii "near"
    .byte 0, 3                              ; no properties; a spectator
.set P_NEAR, . - p_near
.zerofill __DATA,__bss,nothing,1024,3       ; no hooks for play.s
.text
.p2align 2
remotes:
    ENTER 128                                   ; NW, NV at 32
    ADR x28, _bx
    MODE GM_SURVIVAL
    bl trclean
    ADR x9, _lvl_main
    ldr x21, [x9, #LVL_TIME]
    CMD "/setblock 5 64 5 spawner{Delay:10,MinSpawnDelay:50,SpawnData:{entity:{id:pig}}}"
    AUTH 0
    TOLD "a server's spawner has a record"
    TURNED TSM_SPIN, 47846, "it turns by 1000/209"
    FIELD TSM_CDELAY, 9, "the client's delay runs"
    FIELD TSM_DELAY, 10, "the server's does not"
    CTICKS 1
    TURNED TSM_SPIN, 95923, "then by 1000/208"
    TURNED TSM_SPIN+8, 47846, "from where it was"
    CTICKS 30
    COUNT pig, 0, "nothing spawns"
    FIELD TSM_CDELAY, 0, "with the delay at its end"
    FIELD TSM_DELAY, 10, "nor is it counted"
    ADR x0, _lvl_main
    POS 5, 64, 5
    mov w4, #0
    mov w5, #1
    CKCALL _trial_client_event
    FIELD TSM_CDELAY, 50, "the block event sets it back to the least"
    ; told again: goes on turning
    TYPEIS TSM_TYPE, pig, "a pig inside"
    ldr d8, [x20, #TSM_SPIN]
    mov x0, sp
    bl _nbtw_init
    mov x0, x19
    mov x1, sp
    CSTR x2, ""
    CKCALL _be_write
    add x0, sp, #32
    ldp x1, x2, [sp]
    bl _nbtr_root
    mov x0, x19
    add x1, sp, #32
    CKCALL _be_load
    mov x0, sp
    bl _nbtw_free
    TOLD "new data makes a new record"
    TYPEIS TSM_TYPE, pig, "still a pig inside"
    ldr d0, [x20, #TSM_SPIN+8]
    fcmp d0, d8
    COND eq, "that turns on from the same place"
    ; nobody near, then somebody else
    STAND 5, 64, -20
    CTICKS 2
    ldr d8, [x20, #TSM_SPIN]
    CTICKS 3
    ldr d0, [x20, #TSM_SPIN]
    fcmp d0, d8
    COND eq, "without a player near it stands still"
    CSTR x0, "minecraft:player"
    bl _ent_find
    mov w1, w0
    ADR x0, _lvl_main
    fmov d0, #5.5
    mov w9, #64
    scvtf d1, w9
    fmov d2, #1.5
    bl _ent_spawn
    mov x22, x0
    cbz x0, 9f
    mov x9, #1
    mov x10, #2
    stp x9, x10, [x22, #EN_UUID]
    CTICKS 1
    ldr d0, [x20, #TSM_SPIN]
    fcmp d0, d8
    COND ne, "another player near it counts"
    ldr d8, [x20, #TSM_SPIN]
    ADR x0, nothing
    bl _play_init
    mov w0, #72                             ; ids.rs: clientbound player_info_update
    ADR x1, p_near
    mov x2, #P_NEAR
    CKCALL _play_packet
    IS 0, "the list of players says"
    CTICKS 1
    ldr d0, [x20, #TSM_SPIN]
    fcmp d0, d8
    COND eq, "a spectator does not"
    STAND 5, 64, 1
    MODE GM_SPECTATOR
    CTICKS 1
    ldr d0, [x20, #TSM_SPIN]
    fcmp d0, d8
    COND eq, "nor does this one as a spectator"
    MODE GM_SURVIVAL
    CTICKS 1
    ldr d0, [x20, #TSM_SPIN]
    fcmp d0, d8
    COND ne, "but in survival"
    ; a trial spawner: 100 ticks until the next mob
    ADR x9, _lvl_main
    mov x10, #1000
    str x10, [x9, #LVL_TIME]
    CMD "/setblock 5 64 5 trial_spawner[trial_spawner_state=active]{next_mob_spawns_at:1100L,spawn_data:{entity:{id:zombie}}}"
    TOLD "a server's trial spawner"
    TURNED TTL_SPIN, 33333, "a fight: 1000/300"
    mov x0, x19
    bl _trial_shown
    mov w23, w0
    CSTR x0, "minecraft:zombie"
    bl _ent_find
    cmp w0, w23
    COND eq, "it shows a zombie", x23
    CTICKS 40
    COUNT zombie, 0, "but makes none"
    TSTATE 2, "and stays as the server says"
    SET 5, 64, 5, air
    CMD "/setblock 5 64 5 trial_spawner[trial_spawner_state=waiting_for_players]{spawn_data:{entity:{id:zombie}}}"
    TOLD "one that waits"
    TURNED TTL_SPIN, 10000, "200/200"
    CTICKS 40
    TSTATE 1, "sees nobody"
    SET 5, 64, 5, air
    CMD "/setblock 5 64 5 trial_spawner[trial_spawner_state=cooldown]{spawn_data:{entity:{id:zombie}}}"
    TOLD "one that rests"
    TURNED TTL_SPIN, 0, "does not turn"
    mov x0, x19
    bl _trial_shown
    IS -1, "and shows nothing"
    ; a vault
    CMD "/setblock 5 64 5 vault[vault_state=active]{shared_data:{display_item:{id:'minecraft:stick',count:3},connected_players:[[I;0,1,0,2]]}}"
    TOLD "a server's vault"
    CTICKS 16
    ldr s0, [x20, #TVR_SPIN]
    fcvtzs w0, s0
    IS 170, "ten degrees a tick"
    CTICKS 1
    ldr s0, [x20, #TVR_SPIN]
    fcvtzs w0, s0
    IS -180, "and around"
    mov x0, x19
    bl _trial_vault_item
    mov w23, #0
    cbz x0, 1f
    ldr w23, [x0, #SK_ITEM]
1:  CSTR x0, "minecraft:stick"
    bl _item_find
    cmp w0, w23
    COND eq, "it shows its stick", x23
    FIELD TVR_NCON, 1, "the server says whom it sees"
    VSTATE 1, "and that it is awake"
    ; the camera at the vault: what is further away than 32 blocks is not made
    ADR x0, 8f
    mov x1, #0
    mov x2, #0
    fmov d0, xzr
    bl _pt_view
    SPARKS 2, 5, "two to five sparks to the other player"
    fmov d0, #5.5
    mov w9, #64
    scvtf d1, w9
    fmov d2, #-1.5
    mov x0, x22
    bl _ent_set_pos
    SPARKS 0, 0, "none beyond four and a half blocks"
    bl _pt_clear
9:  AUTH 1
    ADR x9, _lvl_main
    str x21, [x9, #LVL_TIME]
    cbz x22, 91f
    mov x0, x22
    mov w1, #0
    bl _ent_remove
91: SET 5, 64, 5, air
    CTICKS 1                                ; the list is empty again
    bl trclean
    LEAVE
.section __TEXT,__const
.p2align 3
8:  .double 5.5, 65.5, 3.5
.text
.p2align 2

; ---------------------------------------------------------------- command blocks (command_blocks.rs, command_block.rs)
.set TCV_CMD, 0                                 ; cmdblock.s CV
.set TCV_OUT, 8
.set TCV_MODE, 16
.set TCV_COND, 20
.set TCV_AUTO, 24
.set TCV_TRACK, 28
.zerofill __DATA,__bss,tcv,32,3
.zerofill __DATA,__bss,tcsay,1024,3             ; the last line in the chat
.zerofill __DATA,__bss,tcsaid,8,3               ; how many
.macro SUCC x, y, z, n, what                    ; what a comparator reads
    ADR x0, _lvl_main
    POS \x, \y, \z
    bl _cb_signal
    IS \n, "\what"
.endm
.macro CBVIEW x, y, z
    ADR x0, _lvl_main
    POS \x, \y, \z
    ADR x4, tcv
    bl _cb_view
.endm
.macro CBFIELD at, v, what
    ADR x9, tcv
    ldr w0, [x9, #\at]
    IS \v, "\what"
.endm
.macro CBTEXT at, text, what                    ; the text there ends with this
    ADR x9, tcv
    ldr x0, [x9, #\at]
    CSTR x1, "\text"
    bl endswith
    IS 1, "\what"
.endm
.macro STANDS n, what
    COUNT armor_stand, \n, "\what"
.endm
endswith:                                       ; (cstr, cstr) -> w0 1
    ENTER
    mov x19, x0
    mov x20, x1
    cbz x0, 1f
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
tchear:                                         ; _gc_say_fn
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x1, x0
    ADR x9, tcsaid
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ADR x0, tcsay
    mov x2, #1024
    bl _strlcpy
    ldp x29, x30, [sp], #16
    ret
.macro LINES n, what
    ADR x9, tcsaid
    ldr w0, [x9]
    str wzr, [x9]
    IS \n, "\what"
.endm
cbclean:                                        ; nothing left of the part before
    ENTER
    CMD "/fill 1 64 3 14 67 12 air"
    CMD "/kill @e[type=armor_stand]"
    CMD "/kill @e[type=item]"
    TICKS 2
    CMD "/kill @e[type=armor_stand]"
    ADR x9, tcsaid
    str wzr, [x9]
    LEAVE
commands:
    ENTER 64
    ADR x28, _bx
    ADR x9, _gc_say_fn
    ldr x27, [x9]
    str x27, [sp, #48]
    ADR x10, tchear
    str x10, [x9]
    MODE GM_CREATIVE
    bl trclean
    bl cbclean
    ; a signal, once
    CMD "/setblock 5 64 5 command_block[facing=east]{Command:'summon armor_stand 5 64 8'}"
    TICKS 3
    STANDS 0, "without a signal it does nothing"
    SUCC 5, 64, 5, 0, "and had no success"
    ADR x9, tcsaid
    str wzr, [x9]
    SET 5, 64, 4, redstone_block
    STANDS 0, "nor at the same moment"
    TICKS 1
    STANDS 1, "it runs in the next tick"
    SUCC 5, 64, 5, 1, "one success"
    LINES 1, "the operator hears of it"
    ADR x0, tcsay
    ldr w0, [x0]
    MOV32 w9, 0x5b6fa7c2
    cmp w0, w9
    COND eq, "in italics and brackets", x0
    TICKS 5
    STANDS 1, "once"
    CBVIEW 5, 64, 5
    IS 1, "the screen can read it"
    CBFIELD TCV_MODE, 2, "an impulse block"
    CBFIELD TCV_COND, 0, "without a condition"
    CBFIELD TCV_AUTO, 0, "that needs a signal"
    CBFIELD TCV_TRACK, 1, "and keeps its output"
    CBTEXT TCV_CMD, "summon armor_stand 5 64 8", "its command"
    ADR x9, tcv
    ldr x9, [x9, #TCV_OUT]
    ldrb w0, [x9]
    IS '[', "the output begins with the time"
    ADR x9, tcv
    ldr x9, [x9, #TCV_OUT]
    ldrb w0, [x9, #9]
    IS ']', "of eight characters"
    SET 5, 64, 4, air
    TICKS 2
    SET 5, 64, 4, redstone_block
    TICKS 2
    STANDS 2, "the next signal runs it again"
    CMD "/setblock 6 64 5 stone"
    ; saved and read again
    ADR x0, _lvl_main
    POS 5, 64, 5
    bl _lvl_be
    mov x19, x0
    bl _cb_be_save
    TRSAVED SuccessCount, 1, "saved: its success"
    TRSAVED powered, 1, "the signal"
    TRSAVED auto, 0, "not always active"
    mov x0, x19
    bl _cb_be_free
    CBVIEW 5, 64, 5
    CBTEXT TCV_CMD, "summon armor_stand 5 64 8", "the command is read again"
    ADR x9, tcv
    ldr x9, [x9, #TCV_OUT]
    ldrb w0, [x9]
    IS '[', "and the output"
    SUCC 5, 64, 5, 1, "and the success"
    TICKS 3
    STANDS 2, "loading runs nothing"
    ; repeating
    bl cbclean
    CMD "/setblock 5 64 5 repeating_command_block{Command:'summon armor_stand 5 64 8',auto:1b}"
    TICKS 1
    STANDS 1, "always active: at once"
    TICKS 4
    STANDS 5, "and every tick"
    CMD "/data merge block 5 64 5 {auto:0b}"
    TICKS 1
    STANDS 6, "the tick that was waiting"
    TICKS 3
    STANDS 6, "then it stops"
    CMD "/data merge block 5 64 5 {auto:1b}"
    TICKS 2
    STANDS 8, "until it is active again"
    ; an impulse block that is always active runs once
    bl cbclean
    CMD "/setblock 5 64 5 command_block{Command:'summon armor_stand 5 64 8',auto:1b}"
    TICKS 4
    STANDS 1, "an impulse block once"
    ; how many of a fork were a success, a fork without sources, an error
    bl cbclean
    CMD "/summon armor_stand 5 64 8"
    CMD "/summon armor_stand 6 64 8"
    CMD "/summon armor_stand 7 64 8"
    CMD "/setblock 5 64 5 command_block{Command:'execute as @e[type=armor_stand] run data get entity @s Pos',auto:1b}"
    CMD "/setblock 7 64 5 command_block{Command:'/execute as @e[type=cow] run say no',auto:1b}"
    CMD "/setblock 9 64 5 command_block{Command:'sommon cow',auto:1b,SuccessCount:4}"
    TICKS 1
    SUCC 5, 64, 5, 3, "three of a fork"
    SUCC 7, 64, 5, 0, "none without sources"
    SUCC 9, 64, 5, 0, "none for a line that is no command"
    CBVIEW 9, 64, 5
    ADR x9, tcv
    ldr x0, [x9, #TCV_OUT]
    CSTR x1, "] sommon cow"
    bl _strstr
    cmp x0, #0
    COND ne, "it shows where the error is"
    CMD "/setblock 5 64 6 comparator[facing=north]"
    CMD "/data merge block 5 64 5 {auto:0b}"
    CMD "/data merge block 5 64 5 {auto:1b}"
    TICKS 4
    PROP 5, 64, 6, powered, 1, "a comparator behind it is on"
    CMD "/setblock 5 64 7 redstone_wire"
    TICKS 2
    PROP 5, 64, 7, power, 3, "with a strength of 3"
    ; a chain
    bl cbclean
    CMD "/setblock 6 64 5 chain_command_block[facing=east]{Command:'summon armor_stand 6 64 8',auto:1b}"
    CMD "/setblock 7 64 5 chain_command_block[facing=up]{Command:'kill @e[type=cow]',auto:1b}"
    CMD "/setblock 7 65 5 chain_command_block[facing=up,conditional=true]{Command:'summon armor_stand 6 64 8',auto:1b,SuccessCount:7}"
    CMD "/setblock 7 66 5 chain_command_block[facing=west]{Command:'summon armor_stand 6 64 8'}"
    CMD "/setblock 6 66 5 chain_command_block[facing=west]{Command:'summon armor_stand 6 64 8',auto:1b}"
    CMD "/setblock 4 66 5 chain_command_block[facing=west]{Command:'summon armor_stand 6 64 8',auto:1b}"
    TICKS 3
    STANDS 0, "a chain does not start by itself"
    CMD "/setblock 5 64 5 command_block[facing=east]{Command:'summon armor_stand 5 64 8',auto:1b}"
    TICKS 1
    STANDS 3, "the first, the second and the fifth"
    SUCC 7, 64, 5, 0, "the third found nobody"
    SUCC 7, 65, 5, 0, "so the conditional one behind it did not run"
    SUCC 7, 66, 5, 0, "nor the one that needs a signal"
    SUCC 6, 66, 5, 1, "which the chain passes"
    SUCC 4, 66, 5, 0, "a gap ends it"
    CMD "/summon cow 9 64 9"
    CMD "/data merge block 5 64 5 {auto:0b}"
    CMD "/data merge block 5 64 5 {auto:1b}"
    TICKS 1
    SUCC 7, 64, 5, 1, "now there is one to kill"
    SUCC 7, 65, 5, 1, "and the condition holds"
    STANDS 7, "four more"
    ; no longer than the rule allows
    RULE max_command_sequence_length, 1
    CMD "/data merge block 5 64 5 {auto:0b}"
    CMD "/data merge block 5 64 5 {auto:1b}"
    TICKS 1
    RULE max_command_sequence_length, 65536
    STANDS 9, "the rule cuts a chain"
    ; switched off
    RULE command_blocks_work, 0
    CMD "/data merge block 5 64 5 {auto:0b}"
    CMD "/data merge block 5 64 5 {auto:1b}"
    TICKS 1
    RULE command_blocks_work, 1
    STANDS 9, "the rule switches them off"
    SUCC 5, 64, 5, 0, "with no success"
    ; it takes itself away, and gives itself new data
    bl cbclean
    CMD "/setblock 5 64 5 command_block{Command:'setblock ~ ~ ~ stone',auto:1b}"
    CMD "/setblock 7 64 5 command_block{Command:'data merge block ~ ~ ~ {Command:\"say new\"}',auto:1b}"
    TICKS 1
    THERE 5, 64, 5, stone, "a command may take its own block away"
    CBVIEW 7, 64, 5
    CBTEXT TCV_CMD, "say new", "or change it"
    SUCC 7, 64, 5, 1, "and still counts"
    ; it speaks with its name, chat is not its output
    bl cbclean
    CMD "/setblock 5 64 5 command_block{Command:'say hi',auto:1b,CustomName:{text:'Bo',color:'red'}}"
    TICKS 1
    LINES 2, "the block that was set, then what it says"
    ADR x0, tcsay
    CSTR x1, "[Bo] hi"
    bl endswith
    IS 1, "with its name"
    CMD "/setblock 7 64 5 command_block{Command:'sEARGE',auto:1b}"
    TICKS 1
    CBVIEW 7, 64, 5
    CBTEXT TCV_OUT, "#itzlipofutzli", "somebody's name"
    SUCC 7, 64, 5, 1, "is always a success"
    ; no output, no feedback
    RULE command_block_output, 0
    ADR x9, tcsaid
    str wzr, [x9]
    CMD "/setblock 9 64 5 command_block{Command:'time set 1000',auto:1b}"
    TICKS 1
    RULE command_block_output, 1
    LINES 1, "the rule keeps it from the operators"
    CBVIEW 9, 64, 5
    ADR x9, tcv
    ldr x9, [x9, #TCV_OUT]
    ldrb w0, [x9]
    IS '[', "but the block knows"
    CMD "/setblock 11 64 5 command_block{Command:'time set 1000',auto:1b,TrackOutput:0b}"
    ADR x9, tcsaid
    str wzr, [x9]
    TICKS 1
    LINES 0, "one that keeps none tells nobody"
    CBVIEW 11, 64, 5
    ADR x9, tcv
    ldr x9, [x9, #TCV_OUT]
    ldrb w0, [x9]
    IS 0, "nor itself"
    ; the screen's Done
    CMD "/setblock 5 64 9 command_block[facing=south]{Command:'say old',SuccessCount:3,Mine:7}"
    ADR x20, tcv
    CSTR x9, "summon armor_stand 5 64 7"
    stp x9, xzr, [x20, #TCV_CMD]
    mov w9, #1
    mov w10, #1
    stp w9, w10, [x20, #TCV_MODE]
    stp w9, w10, [x20, #TCV_AUTO]
    ADR x9, tcsaid
    str wzr, [x9]
    ADR x0, _lvl_main
    POS 5, 64, 9
    mov x4, x20
    bl _cb_edit
    IS 1, "an operator changes it"
    LINES 1, "and is told"
    THERE 5, 64, 9, repeating_command_block, "the mode is the block"
    PROP 5, 64, 9, conditional, 1, "the condition its state"
    PROP 5, 64, 9, facing, 3, "it faces as before"
    SUCC 5, 64, 9, 0, "a new command has no success"
    ADR x0, _lvl_main
    POS 5, 64, 9
    bl _lvl_be
    mov x19, x0
    TRSAVED Mine, 7, "what this game does not know stays"
    TICKS 3
    STANDS 0, "nothing behind it: the condition does not hold"
    str wzr, [x20, #TCV_COND]
    ADR x0, _lvl_main
    POS 5, 64, 9
    mov x4, x20
    bl _cb_edit
    TICKS 3
    STANDS 2, "without a condition it runs, once the tick that still found none is over"
    MODE GM_SURVIVAL
    ADR x0, _lvl_main
    POS 5, 64, 9
    mov x4, x20
    bl _cb_edit
    IS 0, "nobody else may"
    ; placed by hand beside a signal
    bl cbclean
    MODE GM_CREATIVE
    RULE send_command_feedback, 0
    SET 6, 64, 4, redstone_block
    HOLD command_block
    CLICK 5, 63, 4, DU, 1, "an operator places one"
    THERE 5, 64, 4, command_block, "there it is"
    HOLD chain_command_block
    CLICK 9, 63, 4, DU, 1, "and a chain block"
    RULE send_command_feedback, 1
    CBVIEW 5, 64, 4
    CBFIELD TCV_TRACK, 0, "it keeps its output when the rule says so"
    CBFIELD TCV_AUTO, 0, "needs a signal"
    CBVIEW 9, 64, 4
    CBFIELD TCV_AUTO, 1, "a chain block does not"
    ADR x0, _lvl_main
    POS 5, 64, 4
    bl _lvl_be
    mov x19, x0
    bl _cb_be_save
    TRSAVED powered, 1, "it noticed the signal beside it"
    MODE GM_SURVIVAL
    HOLD command_block
    ADR x0, _lvl_main
    POS 11, 63, 4
    mov w4, #DU
    bl aim
    ADR x0, ht
    CKCALL _sv_use
    STATE 11, 64, 4
    IS 0, "nobody else can place one"
    MODE GM_CREATIVE
    ADR x9, _save_ws
    str wzr, [x9, #WS_COMMANDS]
    mov w0, #5
    mov w1, #64
    mov w2, #4
    mov w3, #1
    bl _bg_break
    IS -1, "or break one without being an operator"
    ADR x9, _save_ws
    mov w10, #1
    str w10, [x9, #WS_COMMANDS]
    mov w0, #5
    mov w1, #64
    mov w2, #4
    mov w3, #1
    bl _bg_break
    cmp w0, #0
    COND gt, "an operator can"
    bl cbclean
    MODE GM_SURVIVAL
    ADR x9, _gc_say_fn
    ldr x10, [sp, #48]
    str x10, [x9]
    LEAVE

; ---- the same in a minecart (command_minecarts.rs; what is expected is Horizon's own test of it,
; scoped_cart_commands_keep_tick_and_self_removal_rules, and ACTIVATION_DELAY of minecarts.rs)
.macro TCGOT f
    adrp x16, \f@GOTPAGE
    ldr x16, [x16, \f@GOTPAGEOFF]
.endm
.macro CARTRUN v, what                          ; x20 the cart
    mov x0, x20
    TCGOT _cb_cart_run
    blr x16
    IS \v, "\what"
.endm
.macro CARTVIEW
    ldr w0, [x20, #EN_ID]
    ADR x1, tcv
    TCGOT _cb_cart_view
    blr x16
.endm
.macro CARTSUCC v, what
    mov x0, x20
    TCGOT _veh_cart_be
    blr x16
    TCGOT _cb_cart_count
    blr x16
    IS \v, "\what"
.endm
.macro CARTEDIT text, track, v, what            ; Done in the cart's screen
    ADR x1, tcv
    CSTR x9, "\text"
    stp x9, xzr, [x1, #TCV_CMD]
    mov w9, #\track
    str w9, [x1, #TCV_TRACK]
    ldr w0, [x20, #EN_ID]
    TCGOT _cb_cart_edit
    blr x16
    IS \v, "\what"
.endm
cartcmds:
    ENTER 64
    TCGOT _cb_cart_run
    ADR x9, tcnocart
    cmp x16, x9
    b.ne 1f
    CSTR x0, "SKIP command block minecarts: cmdblock.s has no _cb_cart_run yet (mounts-2.patch)\n"
    bl _printf
    LEAVE
1:  ADR x28, _bx
    ADR x9, _gc_say_fn
    ldr x27, [x9]
    str x27, [sp, #48]
    ADR x10, tchear
    str x10, [x9]
    MODE GM_CREATIVE
    bl trclean
    bl cbclean
    CMD "/summon command_block_minecart 8.5 64 8.5 {Command:Searge}"
    WHO command_block_minecart
    CARTRUN 1, "Searge runs"
    CARTSUCC 1, "and is a success"
    CARTVIEW
    IS 1, "the cart's screen can read it"
    CBTEXT TCV_OUT, "#itzlipofutzli", "its answer"
    CBFIELD TCV_TRACK, 1, "it keeps its output"
    ADR x9, tcsaid
    str wzr, [x9]
    CARTEDIT "", 1, 1, "an operator clears the command"
    LINES 0, "nothing is said about none"
    CARTRUN 1, "nothing to run: Searge did not count as this tick's"
    CARTSUCC 0, "no success"
    CARTRUN 0, "but only once in a tick"
    CARTEDIT "execute at @s run setblock ~ ~2 ~ gold_block", 1, 1, "a new command"
    LINES 1, "the operator is told"
    CARTRUN 0, "still the same tick"
    TICKS 1
    CARTRUN 1, "it runs in the next one"
    THERE 8, 66, 8, gold_block, "from where the cart is"
    CARTSUCC 1, "one success"
    CARTVIEW
    ADR x9, tcv
    ldr x9, [x9, #TCV_OUT]
    ldrb w0, [x9]
    IS '[', "its output begins with the time"
    ; not tracked: nothing is kept and nobody hears
    CARTEDIT "setblock ~ ~2 ~ stone", 0, 1, "without its output"
    CARTVIEW
    CBFIELD TCV_TRACK, 0, "not tracked"
    ADR x9, tcsaid
    str wzr, [x9]
    TICKS 1
    CARTRUN 1, "it runs"
    THERE 8, 66, 8, stone, "at the cart without execute too"
    LINES 0, "and nobody hears"
    ; the rule
    RULE command_blocks_work, 0
    TICKS 1
    CARTRUN 1, "without the rule the tick still counts"
    CARTSUCC 0, "but nothing runs"
    RULE command_blocks_work, 1
    ; what is saved comes back
    CARTEDIT "say cart", 1, 1, "a command to save"
    MATCH "type=command_block_minecart,nbt={Command:\"say cart\",SuccessCount:0,TrackOutput:1b}", 1, "saved with the cart"
    MODE GM_SURVIVAL
    CARTEDIT "say no", 1, 0, "nobody else may"
    MODE GM_CREATIVE
    MATCH "type=command_block_minecart,nbt={Command:\"say cart\"}", 1, "and the command stays"
    CARTEDIT "kill @s", 1, 1, "its own end"
    TICKS 1
    CARTRUN 1, "runs"
    COUNT command_block_minecart, 0, "and the cart is gone"
    TICKS 21
    ; a powered activator rail: every fourth tick
    CMD "/setblock 8 64 9 redstone_block"
    CMD "/setblock 8 64 8 activator_rail[powered=true]"
    CMD "/summon command_block_minecart 8.5 64.0625 8.5 {Command:'summon armor_stand 5 64 8'}"
    TICKS 3
    STANDS 0, "three ticks on the rail: not yet"
    TICKS 1
    STANDS 1, "in the fourth it runs"
    TICKS 8
    STANDS 3, "and in every fourth"
    CMD "/kill @e[type=command_block_minecart]"
    TICKS 21
    bl cbclean
    MODE GM_SURVIVAL
    ADR x9, _gc_say_fn
    ldr x10, [sp, #48]
    str x10, [x9]
    LEAVE
; so that this links without them
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
tcnocart:
.irp f, _cb_cart_run, _cb_cart_view, _cb_cart_edit, _cb_cart_count, _veh_cart_be
.globl \f
.weak_definition \f
\f:
.endr
    mov w0, #0
    ret
.text
.p2align 2

; ---------------------------------------------------------------- structure blocks (strblock.s)
.set TSB_NAME, 0                                ; SB in strblock.s
.set TSB_AUTHOR, 8
.set TSB_META, 16
.set TSB_X, 24
.set TSB_Y, 28
.set TSB_Z, 32
.set TSB_SX, 36
.set TSB_SY, 40
.set TSB_SZ, 44
.set TSB_MODE, 48
.set TSB_MIRROR, 52
.set TSB_ROT, 56
.set TSB_FLAGS, 60
.set TSB_INTEG, 64
.set TSB_SEED, 72
.zerofill __DATA,__bss,tsb,80,3
.zerofill __DATA,__bss,tsbox,32,3
.zerofill __DATA,__bss,tswant,1024,3
.macro SBVIEW x, y, z
    ADR x0, _lvl_main
    POS \x, \y, \z
    ADR x4, tsb
    CKCALL _sbk_view
.endm
.macro SBFIELD at, v, what
    ADR x9, tsb
    ldr w0, [x9, #\at]
    IS \v, "\what"
.endm
.macro SBTEXT at, text, what
    ADR x9, tsb
    ldr x0, [x9, #\at]
    CSTR x1, "\text"
    bl _strcmp
    IS 0, "\what"
.endm
.macro SBPUT at, v
    ADR x9, tsb
    MOV32 w10, \v
    str w10, [x9, #\at]
.endm
.macro SBNAMED text
    CSTR x10, "\text"
    ADR x9, tsb
    str x10, [x9, #TSB_NAME]
.endm
.macro SBEDIT x, y, z, what, want, name         ; what the screen does: 0 done, 1 save, 2 load, 3 detect
    ADR x0, _lvl_main
    POS \x, \y, \z
    ADR x4, tsb
    mov w5, #\what
    CKCALL _sbk_edit
    IS \want, "\name"
.endm
.macro SAID key, arg, what                      ; the last line in the chat is this message, about this
    CSTR x0, "\key"
    CSTR x1, "\arg"
    bl tssaid
    IS 1, "\what"
.endm
.macro BOX a, b, c, d, e, f, what               ; the box around the area of the block at 5,64,5
    bl tsbounds
    ADR x9, tsbox
    mov x10, #0
.irp v, \a, \b, \c, \d, \e, \f
    ldr w11, [x9], #4
    MOV32 w12, \v
    eor w11, w11, w12
    orr w10, w10, w11
.endr
    cmp w10, #0
    COND eq, "\what", x10
.endm
.macro RAW x, y, z, name                        ; the default state, and nothing reacts
    CSTR x0, "minecraft:\name"
    bl _st_find
    mov w4, w0
    ADR x0, _lvl_main
    POS \x, \y, \z
    mov w5, #UPD_CLIENTS|16
    bl _lvl_set
.endm
tssaid:
    ENTER KM_SIZE
    str x0, [sp, #KM_KEY]
    mov w9, #1
    mov w10, #-1
    stp w9, w10, [sp, #KM_N]
    mov x9, #A_STR
    stp x9, x1, [sp, #KM_A]
    mov x0, sp
    ADR x1, tswant
    mov x2, #1024
    bl _msg_text
    ADR x0, tswant
    ADR x1, tcsay
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    LEAVE
tsbounds:                                       ; -> w0 how it is drawn
    ENTER
    ADR x0, _lvl_main
    POS 5, 64, 5
    bl _lvl_be
    ADR x1, tsbox
    CKCALL _sbk_box
    LEAVE
.macro SBITEM x, y, z, name, n, what            ; that many in the first slot of the container there
    CSTR x0, "minecraft:\name"
    bl _item_find
    mov w20, w0
    ADR x0, _lvl_main
    POS \x, \y, \z
    bl _lvl_be
    ldp w9, w10, [x0, #BE_ITEMS]
    cmp w9, w20
    mov w0, w10
    csel w0, w0, wzr, eq
    IS \n, "\what"
.endm
.macro SAVEAREA name, z, sx, sy, sz, data="ignoreEntities:1b" ; the area from 5,64,8 becomes a template
    CMD "/setblock 5 64 5 structure_block[mode=save]{mode:'SAVE',name:'\name',posX:0,posY:0,posZ:3,sizeX:\sx,sizeY:\sy,sizeZ:\sz,\data}"
    SBVIEW 5, 64, 5
    SBEDIT 5, 64, 5, 1, 1, "\name: saved"
    SAID "structure_block.save_failure", "\name", "\name: no world is open, so there is no file"
    CMD "/setblock 5 64 5 air"
    CMD "/fill 5 64 8 14 66 12 air"
.endm
.macro LOADER name, x, z, data                  ; and a block at x,64,5 that loads it three away
    CMD "/setblock \x 64 5 structure_block[mode=load]{mode:'LOAD',name:'\name',posX:0,posY:0,posZ:\z,\data}"
.endm
structures:
    ENTER 64
    ADR x28, _bx
    ADR x9, _gc_say_fn
    ldr x27, [x9]
    str x27, [sp, #48]
    ADR x10, tchear
    str x10, [x9]
    MODE GM_CREATIVE
    bl cbclean
    ; its data
    CMD "/setblock 5 64 5 structure_block[mode=corner]"
    SBVIEW 5, 64, 5
    IS 1, "a structure block can be read"
    SBFIELD TSB_MODE, 2, "without data it is what its state says"
    SBFIELD TSB_FLAGS, 0x11, "without entities, with its box"
    SBFIELD TSB_Y, 1, "one above it"
    SBFIELD TSB_INTEG, 0x3f800000, "all blocks stay"
    CMD "/setblock 5 64 5 air"
    SBVIEW 5, 64, 5
    IS 0, "air is none"
    CMD "/setblock 5 64 5 structure_block{posX:99,posY:-99,sizeX:-4,sizeY:100,name:'Bad Name'}"
    SBVIEW 5, 64, 5
    SBFIELD TSB_MODE, 3, "data without a mode: DATA"
    SBFIELD TSB_X, 48, "an offset too large"
    SBFIELD TSB_Y, -48, "or too small"
    SBFIELD TSB_SX, 0, "a size below 0"
    SBFIELD TSB_SY, 48, "or too large"
    SBTEXT TSB_NAME, "", "a name that is none"
    ; its box
    CMD "/setblock 5 64 5 structure_block{mode:'LOAD',posX:0,posY:1,posZ:0,sizeX:3,sizeY:2,sizeZ:4}"
    BOX 0, 1, 0, 3, 2, 4, "the box as it is"
    bl tsbounds
    IS 1, "is drawn"
    CMD "/setblock 5 64 5 structure_block{mode:'LOAD',posX:0,posY:1,posZ:0,sizeX:3,sizeY:2,sizeZ:4,rotation:'CLOCKWISE_90'}"
    BOX -3, 1, 0, 4, 2, 3, "the box turned"
    CMD "/setblock 5 64 5 structure_block{mode:'LOAD',posX:0,posY:1,posZ:0,sizeX:3,sizeY:2,sizeZ:4,mirror:'LEFT_RIGHT'}"
    BOX 0, 1, -3, 3, 2, 4, "the box mirrored"
    CMD "/setblock 5 64 5 structure_block{mode:'LOAD',sizeX:3,sizeY:2,sizeZ:4,showboundingbox:0b}"
    bl tsbounds
    IS 0, "not when it is switched off"
    CMD "/setblock 5 64 5 structure_block{mode:'SAVE',sizeX:3,sizeY:2,sizeZ:4,showair:1b}"
    bl tsbounds
    IS 2, "with what cannot be seen in it"
    ; who may
    bl cbclean
    CMD "/setblock 5 64 5 structure_block{mode:'DATA'}"
    SBVIEW 5, 64, 5
    SBPUT TSB_MODE, 0
    SBNAMED "house"
    MODE GM_SURVIVAL
    SBEDIT 5, 64, 5, 0, 0, "nobody else may change it"
    MODE GM_CREATIVE
    SBEDIT 6, 64, 5, 0, 0, "nor what is none"
    SBPUT TSB_X, 60
    SBPUT TSB_FLAGS, 6
    SBEDIT 5, 64, 5, 0, 1, "an operator may"
    PROP 5, 64, 5, mode, 0, "the state shows the mode"
    SBVIEW 5, 64, 5
    SBTEXT TSB_NAME, "minecraft:house", "the name with its namespace"
    SBFIELD TSB_X, 48, "the offset has its limit"
    SBFIELD TSB_FLAGS, 2, "strict, and no signal of its own making"
    SBNAMED "..:house"
    SBEDIT 5, 64, 5, 1, 1, "a name that may not be"
    SAID "structure_block.invalid_structure_name", "..:house", "is refused"
    ; the corners
    bl cbclean
    CMD "/setblock 5 64 5 structure_block{mode:'SAVE',name:'my:area'}"
    CMD "/setblock 3 64 3 structure_block{mode:'CORNER',name:'my:area'}"
    CMD "/setblock 8 68 9 structure_block{mode:'CORNER',name:'my:area'}"
    CMD "/setblock 12 64 12 structure_block{mode:'CORNER',name:'my:other'}"
    SBVIEW 5, 64, 5
    SBEDIT 5, 64, 5, 3, 1, "looking for the corners"
    SAID "structure_block.size_success", "my:area", "finds them"
    SBVIEW 5, 64, 5
    SBFIELD TSB_X, -1, "the area is between them: x"
    SBFIELD TSB_Y, 1, "y"
    SBFIELD TSB_Z, -1, "z"
    SBFIELD TSB_SX, 4, "size x"
    SBFIELD TSB_SY, 3, "size y"
    SBFIELD TSB_SZ, 5, "size z"
    CMD "/setblock 8 68 9 air"
    SBEDIT 5, 64, 5, 3, 1, "with one corner"
    SAID "structure_block.size_failure", "", "at the same height there is no area"
    ; an area with everything in it
    bl cbclean
    CMD "/setblock 5 64 8 gold_block"
    CMD "/setblock 7 64 8 oak_stairs[facing=east]"
    CMD "/setblock 5 64 9 barrel[facing=up]{Items:[{Slot:0b,id:'minecraft:stick',count:3}]}"
    CMD "/setblock 7 65 9 structure_void"
    CMD "/summon armor_stand 6.25 64 9.5 {Rotation:[30f,0f]}"
    SAVEAREA "my:house", 3, 3, 2, 2, "ignoreEntities:0b"
    CMD "/kill @e[type=armor_stand]"
    TICKS 1
    STANDS 0, "nothing is left"
    LOADER "my:house", 10, 4, "ignoreEntities:0b,mirror:'LEFT_RIGHT',rotation:'CLOCKWISE_90'"
    CMD "/setblock 10 64 10 dirt"
    CMD "/setblock 11 65 11 dirt"
    SBVIEW 10, 64, 5
    SBEDIT 10, 64, 5, 2, 1, "the first LOAD"
    SAID "structure_block.load_prepare", "my:house", "only takes the size"
    THERE 10, 64, 9, air, "and places nothing"
    SBVIEW 10, 64, 5
    SBFIELD TSB_SX, 3, "its size"
    SBFIELD TSB_SY, 2, "its height"
    SBFIELD TSB_SZ, 2, "its depth"
    SBEDIT 10, 64, 5, 2, 1, "the second"
    SAID "structure_block.load_success", "my:house", "places it"
    THERE 10, 64, 9, gold_block, "the corner stays"
    THERE 10, 64, 11, oak_stairs, "x became z"
    PROP 10, 64, 11, facing, DS, "stairs turn"
    THERE 11, 64, 9, barrel, "z became x"
    THERE 10, 64, 10, air, "air of the template clears"
    THERE 11, 65, 11, dirt, "a structure void does not"
    ADR x0, _lvl_main
    POS 11, 64, 9
    bl _lvl_be
    mov x19, x0
    cmp x0, #0
    COND ne, "the barrel has its data"
    cbz x19, 1f
    add x9, x19, #BE_ITEMS
    ldr w0, [x9, #SK_COUNT]
    IS 3, "three sticks in it"
1:  TICKS 1
    STANDS 1, "the armor stand came along"
    ADR x9, lastent
    ldr x20, [x9]
    cbz x20, 2f
    ldr d0, [x20, #EN_POS]
    mov w9, #100
    scvtf d1, w9
    fmul d0, d0, d1
    fcvtns w0, d0
    IS 1150, "where it belongs: x"
    ldr d0, [x20, #EN_POS+16]
    mov w9, #100
    scvtf d1, w9
    fmul d0, d0, d1
    fcvtns w0, d0
    IS 1025, "z"
    ldr s0, [x20, #EN_YAW]
    fcvtns w0, s0
    add w0, w0, #720
    mov w9, #360
    udiv w10, w0, w9
    msub w0, w10, w9, w0
    IS 240, "and looks where it should"
2:  ; what is around it reacts, unless it is strict
    bl cbclean
    RAW 5, 64, 8, oak_fence
    RAW 6, 64, 8, oak_fence
    RAW 7, 64, 8, redstone_block
    SAVEAREA "my:row", 3, 3, 1, 1
    SET 12, 64, 8, redstone_lamp
    LOADER "my:row", 9, 3, "sizeX:3,sizeY:1,sizeZ:1"
    SBVIEW 9, 64, 5
    SBEDIT 9, 64, 5, 2, 1, "a row of fences"
    SAID "structure_block.load_success", "my:row", "placed at once when the size is right"
    PROP 10, 64, 8, west, 1, "the fence joins the next one"
    PROP 10, 64, 8, east, 1, "and the block"
    PROP 9, 64, 8, west, 0, "but not the air"
    PROP 12, 64, 8, lit, 1, "the lamp outside goes on"
    CMD "/fill 9 64 8 12 64 8 air"
    TICKS 5
    SET 12, 64, 8, redstone_lamp
    SBVIEW 9, 64, 5
    SBPUT TSB_FLAGS, 3
    SBEDIT 9, 64, 5, 2, 1, "strict"
    THERE 11, 64, 8, redstone_block, "the same blocks"
    PROP 10, 64, 8, west, 0, "no fence joins"
    PROP 12, 64, 8, lit, 0, "the lamp stays dark"
    ; by a signal
    bl cbclean
    LOADER "my:row", 9, 3, "sizeX:0"
    SET 8, 64, 5, redstone_block
    THERE 9, 64, 8, air, "not between the updates of others"
    TICKS 1
    THERE 9, 64, 8, oak_fence, "a signal loads it, whatever size it knew"
    CMD "/fill 9 64 8 12 64 8 air"
    TICKS 3
    THERE 9, 64, 8, air, "once"
    SET 8, 64, 5, air
    TICKS 1
    SET 8, 64, 5, redstone_block
    TICKS 1
    THERE 9, 64, 8, oak_fence, "the next signal does it again"
    bl cbclean
    SET 5, 64, 8, diamond_block
    CMD "/setblock 5 64 5 structure_block{mode:'SAVE',name:'my:row',posX:0,posY:0,posZ:3,sizeX:1,sizeY:1,sizeZ:1}"
    ADR x9, tcsaid
    str wzr, [x9]
    SET 4, 64, 5, redstone_block
    TICKS 1
    LINES 0, "a signal says nothing"
    LOADER "my:row", 9, 3, "sizeX:1,sizeY:1,sizeZ:1"
    SBVIEW 9, 64, 5
    SBEDIT 9, 64, 5, 2, 1, "saved by a signal"
    THERE 9, 64, 8, diamond_block, "it is the new one"
    CMD "/setblock 5 64 5 structure_block{mode:'CORNER',name:'my:row'}"
    SET 4, 64, 5, air
    TICKS 1
    SET 4, 64, 5, redstone_block
    TICKS 1
    SBVIEW 9, 64, 5
    SBEDIT 9, 64, 5, 2, 1, "a corner with a signal"
    SAID "structure_block.load_not_found", "my:row", "makes the world forget it"
    ; one that replaces the block that loads it
    bl cbclean
    CMD "/setblock 5 64 5 structure_block{mode:'SAVE',name:'my:self',posX:0,posY:0,posZ:0,sizeX:1,sizeY:1,sizeZ:1,metadata:'old'}"
    SBVIEW 5, 64, 5
    SBEDIT 5, 64, 5, 1, 1, "a block saves itself"
    LOADER "my:self", 9, 0, "sizeX:1,sizeY:1,sizeZ:1"
    SBVIEW 9, 64, 5
    SBEDIT 9, 64, 5, 2, 1, "and is loaded over another"
    SAID "structure_block.load_success", "my:self", "which can still say so"
    SBVIEW 9, 64, 5
    IS 1, "there is a structure block"
    SBFIELD TSB_MODE, 0, "with the data of the first: its mode"
    SBTEXT TSB_META, "old", "and its text"
    ; water stays
    bl cbclean
    RAW 5, 64, 8, oak_slab
    RAW 6, 64, 8, oak_slab
    SAVEAREA "my:slabs", 3, 2, 1, 1
    RAW 9, 64, 8, water
    LOADER "my:slabs", 9, 3, "sizeX:2,sizeY:1,sizeZ:1"
    SBVIEW 9, 64, 5
    SBEDIT 9, 64, 5, 2, 1, "slabs into water"
    PROP 9, 64, 8, waterlogged, 1, "hold it"
    PROP 10, 64, 8, waterlogged, 1, "and so does the one beside it"
    bl cbclean
    TICKS 40
    ; a share of the blocks. By hand from java.util.Random(42): nextInt(1), then nextFloat() for each of them
    CMD "/fill 1 64 8 12 64 8 gold_block"
    CMD "/setblock 5 64 5 structure_block{mode:'SAVE',name:'my:part',posX:-4,posY:0,posZ:3,sizeX:12,sizeY:1,sizeZ:1}"
    SBVIEW 5, 64, 5
    SBEDIT 5, 64, 5, 1, 1, "twelve blocks"
    CMD "/fill 1 64 8 12 64 8 air"
    CMD "/setblock 5 64 5 structure_block{mode:'LOAD',name:'my:part',posX:-4,posY:0,posZ:3,sizeX:12,sizeY:1,sizeZ:1,integrity:0.5f,seed:42L}"
    SBVIEW 5, 64, 5
    SBEDIT 5, 64, 5, 2, 1, "half of them"
    mov w20, #0
    mov w21, #0
3:  add w1, w20, #1
    mov w2, #64
    mov w3, #8
    ADR x0, _lvl_main
    bl _lvl_get
    cmp w0, #0
    cset w0, ne
    lsl w0, w0, w20
    orr w21, w21, w0
    add w20, w20, #1
    cmp w20, #12
    b.ne 3b
    mov w0, w21
    IS 0b110100101101, "the ones that the seed keeps"
    ; the game's own
    bl cbclean
    bl _tpl_make
    LOADER "igloo/top", 5, 3, "sizeX:0"
    SBVIEW 5, 64, 5
    SBEDIT 5, 64, 5, 2, 1, "a template of the game"
    SAID "structure_block.load_prepare", "minecraft:igloo/top", "is known"
    LOADER "igloo/none", 5, 3, "sizeX:0"
    SBVIEW 5, 64, 5
    SBEDIT 5, 64, 5, 2, 1, "one it does not have"
    SAID "structure_block.load_not_found", "minecraft:igloo/none", "is not"
    ; placed by hand, saved and read again
    bl cbclean
    HOLD structure_block
    CLICK 5, 63, 4, DU, 1, "an operator places one"
    SBVIEW 5, 64, 4
    SBTEXT TSB_AUTHOR, "Player", "and is its author"
    SBPUT TSB_MODE, 1
    SBPUT TSB_ROT, 3
    SBPUT TSB_MIRROR, 2
    SBNAMED "a/b"
    SBEDIT 5, 64, 4, 0, 1, "changed"
    ADR x0, _lvl_main
    POS 5, 64, 4
    bl _lvl_be
    mov x19, x0
    bl _cb_be_save
    TRSAVED sizeX, 0, "saved"
    mov x0, x19
    bl _cb_be_free
    SBVIEW 5, 64, 4
    SBTEXT TSB_NAME, "minecraft:a/b", "read again: the name"
    SBTEXT TSB_AUTHOR, "Player", "the author"
    SBFIELD TSB_MODE, 1, "the mode"
    SBFIELD TSB_ROT, 3, "the rotation"
    SBFIELD TSB_MIRROR, 2, "the mirror"
    ; in the world's folder. test/structure_file.py reads the file afterwards and wrote the other one
    bl cbclean
    CSTR x0, "build/t_blkgame/ws"
    bl _save_init
    IS 0, "a world is open"
    ADR x9, _save_ws
    mov w10, #1
    str w10, [x9, #WS_COMMANDS]
    CMD "/setblock 5 64 8 gold_block"
    CMD "/setblock 7 64 8 oak_stairs[facing=east]"
    CMD "/setblock 5 64 9 barrel[facing=up]{Items:[{Slot:0b,id:'minecraft:stick',count:3}]}"
    CMD "/setblock 7 65 9 structure_void"
    CMD "/summon armor_stand 6.25 64 9.5 {Rotation:[30f,0f]}"
    CMD "/setblock 5 64 5 structure_block{mode:'SAVE',name:'my:file',posX:0,posY:0,posZ:3,sizeX:3,sizeY:2,sizeZ:2,ignoreEntities:0b}"
    SBVIEW 5, 64, 5
    SBEDIT 5, 64, 5, 1, 1, "into a file"
    SAID "structure_block.save_success", "my:file", "is saved"
    CMD "/fill 5 64 5 7 65 9 air"
    CMD "/kill @e[type=armor_stand]"
    CKCALL _sbk_leave
    LOADER "my:file", 9, 3, "sizeX:3,sizeY:2,sizeZ:2,ignoreEntities:0b"
    SBVIEW 9, 64, 5
    SBEDIT 9, 64, 5, 2, 1, "read from its file"
    SAID "structure_block.load_success", "my:file", "it is the same: its size"
    SBVIEW 9, 64, 5
    SBTEXT TSB_AUTHOR, "?", "a file has no author"
    THERE 9, 64, 8, gold_block, "a block"
    PROP 11, 64, 8, facing, DE, "a state"
    THERE 9, 64, 9, barrel, "one with data"
    ADR x0, _lvl_main
    POS 9, 64, 9
    bl _lvl_be
    cbz x0, 4f
    add x9, x0, #BE_ITEMS
    ldr w0, [x9, #SK_COUNT]
4:  IS 3, "three sticks from the file"
    TICKS 1
    STANDS 1, "and the armor stand"
    CSTR x0, "build/t_blkgame/ws/generated/old/structures/two.nbt"
    mov w1, #4
    bl _access
    cbnz w0, 5f
    bl cbclean
    LOADER "old:two", 9, 3, "sizeX:3,sizeY:1,sizeZ:1"
    SBVIEW 9, 64, 5
    SBEDIT 9, 64, 5, 2, 1, "an older file"
    SAID "structure_block.load_success", "old:two", "is read too"
    ; java.util.Random of the place, by hand: nextInt(2) at 9,64,8 and 10,64,8
    THERE 9, 64, 8, gold_block, "one of its two palettes"
    PROP 11, 64, 8, facing, DW, "its old names of the keys"
    THERE 10, 64, 8, air, "a number that the palette does not have"
    CMD "/fill 9 64 8 11 64 8 air"
    LOADER "old:two", 10, 3, "sizeX:3,sizeY:1,sizeZ:1"
    SBVIEW 10, 64, 5
    SBEDIT 10, 64, 5, 2, 1, "one further"
    THERE 10, 64, 8, diamond_block, "the palette goes by the place"
    bl cbclean
    CMD "/kill @e[type=item]"
    CMD "/setblock 9 64 8 chest{Items:[{Slot:0b,id:'minecraft:dirt',count:5}]}"
    LOADER "old:bare", 9, 3, "sizeX:1,sizeY:1,sizeZ:1"
    SBVIEW 9, 64, 5
    SBEDIT 9, 64, 5, 2, 1, "a chest without data over a full one"
    PROP 9, 64, 8, facing, DE, "turns it"
    SBITEM 9, 64, 8, dirt, 5, "it keeps what is in it"
    COUNT item, 0, "and drops nothing"
    bl packtrials
5:  bl _save_close
    ADR x9, _save_ws
    mov w10, #1
    str w10, [x9, #WS_COMMANDS]
    bl cbclean
    CKCALL _sbk_leave
    bl sbplacing
    bl jigblocks
    bl testblocks
    MODE GM_SURVIVAL
    ADR x9, _gc_say_fn
    ldr x10, [sp, #48]
    str x10, [x9]
    LEAVE

; what templates bring with them. Turned entities by hand from Entity.rotate and Entity.mirror: Horizon turns the direction first and
; then mirrors it, the place the other way round
.macro HANGS name, face, x, y, z, what           ; the one entity of that type looks there and hangs there
    COUNT \name, 1, "\what: there is one"
    ADR x9, lastent
    ldr x20, [x9]
    cbz x20, 7f
    ldr w0, [x20, #HG_FACE]
    IS \face, "\what: its direction"
    ldr w0, [x20, #HG_POS]
    IS \x, "\what: its x"
    ldr w0, [x20, #HG_POS+4]
    IS \y, "\what: its y"
    ldr w0, [x20, #HG_POS+8]
    IS \z, "\what: its z"
7:
.endm
.macro HUNG rot, mir                            ; the wall with a frame at its south and a painting at its east side, placed at 9,64,8
    CMD "/kill @e[type=!player]"
    CMD "/fill 5 64 5 14 66 12 air"
    LOADER "my:wall", 9, 3, "sizeX:2,sizeY:1,sizeZ:2,ignoreEntities:0b,rotation:'\rot',mirror:'\mir'"
    SBVIEW 9, 64, 5
    SBEDIT 9, 64, 5, 2, 1, "a wall: \rot \mir"
.endm
sbplacing:
    ENTER 128                                   ; i64 seed, the table's name at 16
    ; over a chest that is full
    bl cbclean
    CMD "/kill @e[type=item]"
    CMD "/setblock 5 64 8 chest{Items:[{Slot:0b,id:'minecraft:stick',count:3}]}"
    SAVEAREA "my:chest", 3, 1, 1, 1
    CMD "/setblock 9 64 8 chest{Items:[{Slot:0b,id:'minecraft:dirt',count:5},{Slot:1b,id:'minecraft:dirt',count:5}]}"
    LOADER "my:chest", 9, 3, "sizeX:1,sizeY:1,sizeZ:1"
    SBVIEW 9, 64, 5
    SBEDIT 9, 64, 5, 2, 1, "a chest over a full one"
    SBITEM 9, 64, 8, stick, 3, "has its own things"
    COUNT item, 0, "the old ones are gone, not on the ground"
    ; loot: java.util.Random(42).nextLong() by hand
    bl cbclean
    CMD "/setblock 5 64 8 barrel{LootTable:'minecraft:chests/simple_dungeon',LootTableSeed:7L}"
    SAVEAREA "my:loot", 3, 1, 1, 1
    LOADER "my:loot", 9, 3, "sizeX:1,sizeY:1,sizeZ:1,seed:42L"
    SBVIEW 9, 64, 5
    SBEDIT 9, 64, 5, 2, 1, "a barrel with loot"
    ADR x0, _lvl_main
    POS 9, 64, 8
    bl _lvl_be
    mov x1, sp
    add x2, sp, #16
    mov x3, #112
    bl _be_loot
    IS 1, "it is still to be found"
    ldr x0, [sp]
    MOV64 x9, -5025562857975149833
    cmp x0, x9
    COND eq, "with a seed of its own"
    add x0, sp, #16
    CSTR x1, "minecraft:chests/simple_dungeon"
    bl _strcmp
    IS 0, "from its table"
    ; what hangs on a wall
    bl cbclean
    CMD "/setblock 5 64 8 gold_block"
    CMD "/summon item_frame 5 64 9 {Facing:3b,block_pos:[I;5,64,9]}"
    CMD "/summon painting 6 64 8 {facing:3b,block_pos:[I;6,64,8],variant:'minecraft:kebab'}"
    HANGS item_frame, DS, 5, 64, 9, "the frame"
    HANGS painting, DE, 6, 64, 8, "the painting"
    SAVEAREA "my:wall", 3, 2, 1, 2, "ignoreEntities:0b"
    HUNG NONE, NONE
    HANGS item_frame, DS, 9, 64, 9, "as it was: frame"
    HANGS painting, DE, 10, 64, 8, "as it was: painting"
    HUNG CLOCKWISE_90, NONE
    HANGS item_frame, DW, 8, 64, 8, "clockwise: frame"
    HANGS painting, DS, 9, 64, 9, "clockwise: painting"
    HUNG NONE, LEFT_RIGHT
    HANGS item_frame, DN, 9, 64, 7, "left and right: frame"
    HANGS painting, DE, 10, 64, 8, "left and right: painting"
    HUNG COUNTERCLOCKWISE_90, FRONT_BACK
    HANGS item_frame, DW, 10, 64, 8, "both: frame"
    HANGS painting, DN, 9, 64, 9, "both: painting"
    ; and blocks: front and back first, then a quarter back
    CMD "/kill @e[type=!player]"
    bl cbclean
    CMD "/setblock 5 64 8 gold_block"
    CMD "/setblock 7 64 8 oak_stairs[facing=east]"
    CMD "/setblock 5 64 9 oak_stairs[facing=south]"
    SAVEAREA "my:turn", 3, 3, 1, 2
    LOADER "my:turn", 9, 3, "sizeX:3,sizeY:1,sizeZ:2,rotation:'COUNTERCLOCKWISE_90',mirror:'FRONT_BACK'"
    SBVIEW 9, 64, 5
    SBEDIT 9, 64, 5, 2, 1, "turned and mirrored"
    THERE 9, 64, 8, gold_block, "the corner stays"
    PROP 9, 64, 10, facing, DS, "east went west, then south"
    PROP 10, 64, 8, facing, DE, "south went east"
    CMD "/fill 5 64 5 14 66 12 air"
    CMD "/setblock 5 64 5 structure_block{mode:'LOAD',sizeX:3,sizeY:0,sizeZ:4}"
    bl tsbounds
    IS 0, "an area without height has no box"
    bl cbclean
    LEAVE

; jigsaw blocks. The layout is JB in strblock.s
.zerofill __DATA,__bss,tjb,48,3
.macro JBVIEW x, y, z
    ADR x0, _lvl_main
    POS \x, \y, \z
    ADR x4, tjb
    CKCALL _sbk_jview
.endm
.macro JBTXT at, text, what
    ADR x9, tjb
    ldr x0, [x9, #\at]
    CSTR x1, "\text"
    bl _strcmp
    IS 0, "\what"
.endm
.macro JBNUM at, v, what
    ADR x9, tjb
    ldr w0, [x9, #\at]
    IS \v, "\what"
.endm
.macro JBEDIT x, y, z, want, what
    ADR x0, _lvl_main
    POS \x, \y, \z
    ADR x4, tjb
    CKCALL _sbk_jedit
    IS \want, "\what"
.endm
.macro RELOAD x, y, z                           ; as saving and reading the chunk does
    ADR x0, _lvl_main
    POS \x, \y, \z
    bl _lvl_be
    bl _sculk_be_save         ; the first of the chain, as _be_write calls it
.endm
jigblocks:
    ENTER
    bl cbclean
    MODE GM_CREATIVE
    CMD "/setblock 5 64 5 jigsaw[orientation=north_up]"
    JBVIEW 5, 64, 5
    IS 1, "a jigsaw block can be read"
    JBTXT 0, "minecraft:empty", "a new one has no name"
    JBTXT 24, "minecraft:air", "becomes air"
    JBNUM 32, 0, "and is rollable, whatever its facing"
    JBNUM 44, 0, "north is no vertical front"
    CMD "/setblock 9 64 9 air"
    CMD "/execute if data block 5 64 5 {joint:'rollable',final_state:'minecraft:air',pool:'minecraft:empty'} run setblock 9 64 9 gold_block"
    THERE 9, 64, 9, gold_block, "its data says so"
    CMD "/setblock 9 64 9 air"
    RELOAD 5, 64, 5
    JBVIEW 5, 64, 5
    JBNUM 32, 0, "also after it was saved"
    CMD "/setblock 5 64 5 air"
    CMD "/setblock 5 64 5 jigsaw[orientation=north_up]{name:'Bad Name',target:'door'}"
    JBVIEW 5, 64, 5
    JBTXT 0, "minecraft:empty", "a bad name is none"
    JBTXT 8, "minecraft:door", "a target without a namespace"
    JBNUM 32, 1, "data without a joint: aligned at a side"
    CMD "/setblock 5 64 5 air"
    CMD "/setblock 5 64 5 jigsaw[orientation=down_east]{target:'door'}"
    JBVIEW 5, 64, 5
    JBNUM 32, 0, "rollable below"
    JBNUM 44, 1, "a vertical front"
    ; edited
    ADR x9, tjb
    CSTR x10, "bottom"
    CSTR x11, "test:top"
    stp x10, x11, [x9]
    CSTR x10, "village/plains/houses"
    CSTR x11, "minecraft:stone[x=1]"
    stp x10, x11, [x9, #16]
    mov w10, #1
    mov w11, #4
    stp w10, w11, [x9, #32]
    mov w10, #-1
    str w10, [x9, #40]
    MODE GM_SURVIVAL
    JBEDIT 5, 64, 5, 0, "nobody else may"
    MODE GM_CREATIVE
    JBEDIT 6, 64, 5, 0, "air is none"
    JBEDIT 5, 64, 5, 1, "an operator may"
    JBVIEW 5, 64, 5
    JBTXT 0, "minecraft:bottom", "its name"
    JBTXT 8, "test:top", "its target"
    JBTXT 16, "minecraft:village/plains/houses", "its pool"
    JBTXT 24, "minecraft:stone[x=1]", "its final state as it was typed"
    JBNUM 32, 1, "its joint"
    JBNUM 36, 4, "placement priority"
    JBNUM 40, -1, "selection priority"
    ADR x9, tjb
    CSTR x10, "Bad Name"
    str x10, [x9]
    JBEDIT 5, 64, 5, 0, "a bad name changes nothing"
    JBVIEW 5, 64, 5
    JBTXT 0, "minecraft:bottom", "it is still the old one"
    bl cbclean
    LEAVE

; test blocks (T tests in horizon-client-render/src/test_block.rs, S own_signal). TV in strblock.s
.zerofill __DATA,__bss,ttv,16,3
.macro IFDATA x, y, z, data, what              ; the data of the block there has that
    CMD "/setblock 14 64 14 air"
    CMD "/execute if data block \x \y \z \data run setblock 14 64 14 gold_block"
    THERE 14, 64, 14, gold_block, "\what"
.endm
.macro IFMODE x, y, z, mode, what              ; its state has that mode
    CMD "/setblock 14 64 14 air"
    CMD "/execute if block \x \y \z test_block[mode=\mode] run setblock 14 64 14 gold_block"
    THERE 14, 64, 14, gold_block, "\what"
.endm
.macro TBEDIT x, y, z, text, mode, want, what
    ADR x4, ttv
    CSTR x9, "\text"
    mov w10, #\mode
    str x9, [x4]
    stp w10, w10, [x4, #8]
    ADR x0, _lvl_main
    POS \x, \y, \z
    CKCALL _tb_edit
    IS \want, "\what"
.endm
testblocks:
    ENTER
    bl cbclean
    MODE GM_CREATIVE
    CMD "/setblock 5 64 5 test_block[mode=log]"
    IFDATA 5, 64, 5, "{mode:'fail',message:'',powered:0b}", "a test block from a command fails"
    TBEDIT 5, 64, 5, "all done", 3, 1, "it is set"
    IFDATA 5, 64, 5, "{mode:'accept',message:'all done',powered:0b}", "to what the screen had, but not powered by it"
    IFMODE 5, 64, 5, accept, "and shows it"
    ADR x0, _lvl_main
    POS 5, 64, 5
    ADR x4, ttv
    CKCALL _tb_view
    IS 1, "it can be read"
    ADR x9, ttv
    ldr w0, [x9, #8]
    IS 3, "its mode"
    ADR x9, ttv
    ldr x0, [x9]
    CSTR x1, "all done"
    bl _strcmp
    IS 0, "its message"
    TBEDIT 5, 64, 5, "x", 9, 1, "a mode that does not exist"
    IFMODE 5, 64, 5, start, "is start"
    TBEDIT 6, 64, 5, "x", 1, 0, "no test block there"
    MODE GM_SURVIVAL
    TBEDIT 5, 64, 5, "x", 1, 0, "not in survival mode"
    IFMODE 5, 64, 5, start, "nothing changed"
    MODE GM_CREATIVE
    ; one that starts ignores a signal, the others take a rising one
    CMD "/setblock 5 64 6 redstone_block"
    IFDATA 5, 64, 5, "{mode:'start',powered:0b}", "a start block ignores a signal"
    CMD "/setblock 5 64 6 air"
    TBEDIT 5, 64, 5, "heard", 1, 1, "a log block"
    CMD "/setblock 5 64 6 redstone_block"
    IFDATA 5, 64, 5, "{mode:'log',message:'heard',powered:1b}", "is powered by a signal"
    TBEDIT 5, 64, 5, "other", 2, 1, "edited"
    IFDATA 5, 64, 5, "{mode:'fail',message:'other',powered:1b}", "it stays powered"
    CMD "/setblock 5 64 6 air"
    IFDATA 5, 64, 5, "{powered:0b}", "until the signal goes"
    ; a powered one that starts gives 15 to all sides, until its tick
    CMD "/setblock 5 64 5 air"
    CMD "/setblock 5 64 5 test_block[mode=start]{mode:'start',powered:1b}"
    CMD "/setblock 5 64 6 redstone_wire"
    TICKS 1
    PROP 5, 64, 6, power, 15, "a powered start block gives its signal"
    ADR x0, _lvl_main
    mov w9, #5
    mov w10, #64
    PK x1, w9, w10, w9
    CKCALL _tb_reset
    TICKS 1
    IFDATA 5, 64, 5, "{powered:0b}", "its tick takes the power away"
    PROP 5, 64, 6, power, 0, "and its neighbours hear of it"
    CMD "/setblock 5 64 5 air"
    CMD "/setblock 5 64 5 test_block[mode=log]{mode:'start',powered:1b}"
    CMD "/setblock 5 64 6 air"
    CMD "/setblock 5 64 6 redstone_wire"
    TICKS 1
    PROP 5, 64, 6, power, 0, "the state is what counts for the signal"
    ; placed by hand
    STAND 5, 64, -13
    GIVE "test_block[block_state={mode:\"accept\"},block_entity_data={id:\"minecraft:test_block\",mode:\"log\",message:\"mine\"}]"
    PLACE "a test block"
    IFDATA 5, 64, -10, "{mode:'accept',message:'mine'}", "by hand it has the mode of its state"
    SET 5, 64, -10, air
    CMD "/setblock 14 64 14 air"
    bl cbclean
    LEAVE

; ---------------------------------------------------------------- campfires (g/blocks/campfire.rs and its test campfire_tests.rs;
; 600 ticks for beef are the recipe's, the rest is counted by hand)
.macro CFNUM at, v, what                        ; a number of the block entity x19
    ldr w0, [x19, #\at]
    IS \v, "\what"
.endm
.macro CFLIT v                                  ; the campfire at 5,64,5 is lit or not
    CMD "/setblock 5 64 5 campfire[lit=\v]"
    bl cfbe
.endm
.macro CFIN lo, at, what                        ; the last entity lies in the block, half its width from the sides
    ADR x9, lastent
    ldr x9, [x9]
    ldr d0, [x9, #EN_POS+\at]
    fmov d1, #\lo
    fsub d0, d0, d1
    fmov d1, #0.125
    fmov d2, #0.875
    fcmp d0, d1
    fccmp d0, d2, #2, ge
    COND ls, "\what"
.endm
.macro CFCLEAR
    CMD "/kill @e[type=item]"
    CMD "/setblock 5 64 5 air"
    CMD "/kill @e[type=item]"
    TICKS 1
.endm
cfbe:                                           ; -> x19 the block entity at 5,64,5
    stp x29, x30, [sp, #-16]!
    ADR x0, _lvl_main
    POS 5, 64, 5
    bl _lvl_be
    mov x19, x0
    ldp x29, x30, [sp], #16
    ret
campfires:
    ENTER 128                                   ; NW, NV at 32
    ADR x28, _bx                                ; what GP reads
    CFCLEAR
    CFLIT true
    CFNUM BE_NITEMS, 4, "a campfire has four places"
    HOLD beef, 6
    CLICK 5, 64, 5, DU, 2, "beef goes on it"
    HAND 5, "one of six"
    CFNUM BE_ITEMS+SK_COUNT, 1, "it lies in the first place"
    CFNUM 80, 600, "it takes 600 ticks"
    TICKS 10
    CFNUM 64, 10, "it cooks"
    CLICK 5, 64, 5, DU, 2, "a second one"
    CLICK 5, 64, 5, DU, 2, "a third one"
    CLICK 5, 64, 5, DU, 2, "a fourth one"
    CLICK 5, 64, 5, DU, 3, "a fifth finds no room and the click is used up"
    HAND 2, "it stays in the hand"
    CFNUM 76, 0, "the fourth has just begun"
    mov x0, x19
    CKCALL _be_signal
    IS 0, "a comparator reads nothing"
    mov x0, x19
    bl _be_slots
    IS 0, "it is no container"
    TICKS 589
    COUNT item, 0, "not done after 599 ticks"
    TICKS 1
    COUNT item, 1, "done after 600"
    ADR x9, lastent
    ldr x9, [x9]
    ldr w20, [x9, #EN_STACK+SK_ITEM]
    CSTR x0, "minecraft:cooked_beef"
    bl _item_find
    cmp w0, w20
    COND eq, "it is cooked"
    CFNUM BE_ITEMS+SK_COUNT, 0, "its place is free"
    CFNUM BE_ITEMS+SK_SIZE+SK_COUNT, 1, "the second cooks on"
    TICKS 10
    COUNT item, 4, "the other three ten ticks later"
    ; taken away: what lies on it falls down
    CFCLEAR
    CFLIT true
    HOLD beef, 2
    CLICK 5, 64, 5, DU, 2, "beef again"
    SET 5, 64, 5, air
    COUNT item, 1, "without the campfire it falls down"
    CFIN 5, 0, "inside the block, x"
    CFIN 5, 16, "and z"
    ; a cold one: two back each tick
    CFCLEAR
    CMD "/setblock 5 64 5 campfire[lit=false]{Items:[{Slot:1b,id:'minecraft:beef',count:1},{Slot:2b,id:'minecraft:stone',count:1}],CookingTimes:[I;0,5,3,0],CookingTotalTimes:[I;0,600,600,0]}"
    bl cfbe
    CFNUM 68, 5, "the times are read"
    CFNUM 84, 600, "both"
    CFNUM BE_ITEMS+SK_SIZE+SK_COUNT, 1, "and what lies there"
    TICKS 2
    CFNUM 68, 1, "two back each tick"
    CFNUM 72, 0, "not below 0"
    ; written and read again
    mov x0, sp
    bl _nbtw_init
    mov x0, x19
    mov x1, sp
    CSTR x2, ""
    CKCALL _be_write
    str wzr, [x19, #68]
    str wzr, [x19, #84]
    add x0, sp, #32
    ldp x1, x2, [sp]
    bl _nbtr_root
    mov x0, x19
    add x1, sp, #32
    CKCALL _be_load
    mov x0, sp
    bl _nbtw_free
    CFNUM 68, 1, "saved and read: the time"
    CFNUM 84, 600, "the whole time"
    CFNUM BE_ITEMS+SK_SIZE+SK_COUNT, 1, "the beef"
    ; what no recipe takes comes off as it is; a server's client does nothing
    CMD "/setblock 5 64 5 campfire{Items:[{Slot:2b,id:'minecraft:stone',count:1}],CookingTimes:[I;0,0,598,0],CookingTotalTimes:[I;0,0,600,0]}"
    bl cfbe
    ADR x9, _lvl_main
    str wzr, [x9, #LVL_AUTH]
    mov x0, x19
    CKCALL _be_tick
    CFNUM 72, 598, "on a server's client nothing cooks"
    ADR x9, _lvl_main
    mov w10, #1
    str w10, [x9, #LVL_AUTH]
    TICKS 2
    COUNT item, 1, "stone comes off"
    ADR x9, lastent
    ldr x9, [x9]
    ldr w20, [x9, #EN_STACK+SK_ITEM]
    CSTR x0, "minecraft:stone"
    bl _item_find
    cmp w0, w20
    COND eq, "as it was"
    ; a shovel still puts it out, stone does nothing to it
    HOLD iron_shovel
    CLICK 5, 64, 5, DU, 2, "a shovel"
    PROP 5, 64, 5, lit, 0, "puts it out"
    CFCLEAR
    EMPTY
    LEAVE

; ---------------------------------------------------------------- a crash says where: pc and the return addresses, as offsets from _main
.zerofill __DATA,__bss,crstack,65536,4
crashes:                                        ; SIGSEGV and SIGBUS go to crashed, on a stack of its own
    ENTER 48                                    ; stack_t, struct sigaction at 32
    ADR x9, crstack
    mov x10, #65536
    stp x9, x10, [sp]
    str wzr, [sp, #16]
    mov x0, sp
    mov x1, #0
    bl _sigaltstack
    ADR x9, crashed
    str x9, [sp, #32]
    mov w10, #0x41                              ; sys/signal.h SA_ONSTACK | SA_SIGINFO, no mask
    lsl x10, x10, #32
    str x10, [sp, #40]
    mov w0, #11
    add x1, sp, #32
    mov x2, #0
    bl _sigaction
    mov w0, #10
    add x1, sp, #32
    mov x2, #0
    bl _sigaction
    LEAVE
crashed:                                        ; (w0 signal, x1 siginfo_t*, x2 ucontext_t*): arm/_mcontext.h
    ENTER 32
    ldr x19, [x2, #48]                          ; the registers: x0 at 16, fp, lr, sp, pc behind x28
    ADR x20, _main
    ldr x21, [x19, #16+8*32]
    ldr x22, [x19, #16+8*29]
    ldr x23, [x19]                              ; far
    ldr x24, [x19, #16+8*30]
    mov w25, #14
1:  sub x9, x21, x20
    stp x9, x23, [sp]
    CSTR x0, "CRASH at _main%+lld (address %#llx)\n"
    bl _printf
    mov x21, x24
    cbz x22, 2f
    mov x24, x22
    ldr x24, [x22, #8]
    ldr x22, [x22]
    subs w25, w25, #1
    b.ne 1b
2:  mov x0, #0
    bl _fflush
    mov w0, #139
    bl __exit

; The Nether and the End end at y 0 and 255, though every level is stored from -64 to 319 (LVL_DMINY, LVL_DHEIGHT;
; dimension_type/the_nether.json: min_y 0, height 256)
.macro LSET x, y, z, name, want, what       ; _lvl_set of a default state -> \want 1 when it was put there
    SET \x, \y, \z, \name
    cmn w0, #1
    cset w0, ne
    IS \want, "\what"
.endm
; ---- eggs and a portal's piglin: what NOTIFY makes of them. Every branch at its head must reach its own code (one that went
; into bg_pushup crashed the game). g/mobs/creatures/mod.rs hatch_turtles, sniffers.rs, blocks/nether_portal.rs
.macro NOTIFY nf, block                     ; the block at 5 64 5 tells \nf
    CMD "/setblock 5 64 5 \block"
    ADR x0, _bx
    ADR x1, _lvl_main
    str x1, [x0, #BX_LVL]
    STATE 5, 64, 5
    mov w20, w0
    mov w1, #5
    mov w2, #64
    mov w3, #5
    PK x0, w1, w2, w3
    mov w1, w20
    mov w2, #\nf
    bl _bx_notify
.endm
FN _t_hatch
    ENTER 16
    bl skclean
    CMD "/kill @e[type=!player]"
    STAND 8, 64, 8
    NOTIFY NF_HATCH_TURTLES, "turtle_egg[eggs=3,hatch=2]"
    COUNT turtle, 3, "three eggs, three turtles"
    ADR x9, lastent
    ldr x9, [x9]
    ldr w0, [x9, #EN_FLAGS]
    and w0, w0, #EF2_BABY
    IS EF2_BABY, "they are young"
    NOTIFY NF_HATCH_FROGS, "frogspawn"
    CSTR x0, "minecraft:tadpole"
    bl howmany
    sub w0, w0, #2
    cmp w0, #3
    cset w0, ls
    IS 1, "two to five tadpoles"
    NOTIFY NF_HATCH_SNIFFER, "sniffer_egg[hatch=2]"
    COUNT sniffer, 1, "a snifflet"
    CMD "/setblock 5 63 5 obsidian"
    NOTIFY NF_PORTAL_MOB, "nether_portal[axis=x]"
    COUNT zombified_piglin, 1, "one comes out of a portal"
    CMD "/setblock 5 63 5 stone"
    CMD "/kill @e[type=!player]"
    bl skclean
    LEAVE

.macro LIMIT v, what
    ADR x9, _place_limit
    ldr w0, [x9]
    IS \v, "\what"
.endm
FN _t_heights
    ENTER 16
    CLEAN
    ADR x9, _lvl_main
    ldr x10, [x9, #LVL_DMINY]
    str x10, [sp]
    mov w10, #256
    stp wzr, w10, [x9, #LVL_DMINY]
    LSET 8, 256, 8, stone, 0, "nothing at y 256"
    THERE 8, 256, 8, air, "it stays air"
    LSET 8, -1, 8, stone, 0, "nothing at y -1"
    LSET 8, 0, 8, glass, 1, "a block at y 0"
    LSET 8, 255, 8, stone, 1, "a block at y 255"
    HOLD dirt, 3
    STAND 7, 252, 8
    CLICK 8, 255, 8, DU, 0, "no block on the one at 255"
    THERE 8, 256, 8, air, "still air"
    HAND 3, "and keeps the item"
    CLICK 8, 255, 8, DN, 1, "but beside it"
    THERE 8, 255, 7, dirt, "at 255"
    CMD "/fill 8 255 7 8 255 8 air"
    ; scaffolding climbs its own column and tells the limit
    CMD "/setblock 8 253 8 stone"
    CMD "/setblock 8 254 8 scaffolding"
    HOLD scaffolding, 5
    ADR x9, _bg_action_fn
    ADR x10, tellsact
    str x10, [x9]
    ADR x9, told
    str xzr, [x9]
    CLICK 8, 254, 8, DN, 1, "scaffolding on scaffolding"
    THERE 8, 255, 8, scaffolding, "is at 255"
    LIMIT 0, "no limit yet"
    CLICK 8, 254, 8, DN, 0, "and no higher"
    THERE 8, 256, 8, air, "nothing at 256"
    LIMIT 255, "the limit"
    ADR x9, told
    ldr w0, [x9]
    IS 1, "the player is told once"
    ADR x9, _bg_action_fn
    str xzr, [x9]
    CMD "/fill 8 253 8 8 255 8 air"
    ; a piston pushes up to the last block, not through it
    CMD "/setblock 8 253 8 piston[facing=up]"
    CMD "/setblock 8 254 8 stone"
    CMD "/setblock 9 253 8 redstone_block"
    TICKS 5
    THERE 8, 255, 8, stone, "pushed to 255"
    CMD "/fill 8 253 8 9 255 8 air"
    CMD "/setblock 8 254 8 piston[facing=up]"
    CMD "/setblock 8 255 8 stone"
    CMD "/setblock 9 254 8 redstone_block"
    TICKS 5
    THERE 8, 255, 8, stone, "not pushed out"
    THERE 8, 256, 8, air, "nothing above"
    CMD "/fill 8 254 8 9 255 8 air"
    ldr x10, [sp]
    ADR x9, _lvl_main
    str x10, [x9, #LVL_DMINY]
    LSET 8, 256, 8, stone, 1, "there a block fits at 256"
    LSET 8, 256, 8, air, 1, "and goes"
    LSET 8, 0, 8, stone, 1, "the block at y 0 goes"
    LEAVE

; ---------------------------------------------------------------- a decorated pot wobbles (decorated_pot.rs)
.set POTDUST, 7
.zerofill __DATA,__bss,ev_old,8,3
.zerofill __DATA,__bss,ev_rec,16,2             ; how many, a, b, what it answered
.text
; the level's hook for block events, watched
ev_watch:
    stp x29, x30, [sp, #-32]!
    ADR x9, ev_rec
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w5, [x9]
    str w6, [x9, #8]
    ADR x9, ev_old
    ldr x9, [x9]
    blr x9
    ADR x9, ev_rec
    str w0, [x9, #12]
    ldp x29, x30, [sp], #32
    ret
.macro EVENTS n, b, what
    ADR x9, ev_rec
    ldr w0, [x9]
    IS \n, "\what: events"
    ADR x9, ev_rec
    ldr w0, [x9, #4]
    IS 1, "\what: a"
    ADR x9, ev_rec
    ldr w0, [x9, #8]
    IS \b, "\what: b"
    ADR x9, ev_rec
    ldr w0, [x9, #12]
    IS 1, "\what: the clients are told"
.endm

; ---------------------------------------------------------------- what is written on a sign (signs.rs click_action, plain_contents;
; sign_edit.rs use_sign_empty_hand, sign_consumes_click, chains_hanging_sign, use_sign_applicator)
.zerofill __DATA,__bss,sgn,48,3                 ; u32 editors opened, its side, dialogs shown; cstr[32] the last one's name
.globl _dlg_own, _dlgui_show, _srv_sign_held
.p2align 2
sgn_open:                                       ; _bg_sign_fn. Like _ui_sign it is asked for every placed block
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w4, [sp, #16]
    str x28, [sp, #24]
    bl _lvl_get
    ADR x28, _bx
    BNISA w0, Sign, 1f
    ADR x9, sgn
    ldr w10, [x9]
    add w10, w10, #1
    ldr w4, [sp, #16]
    stp w10, w4, [x9]
1:  mov w0, #1
    ldr x28, [sp, #24]
    ldp x29, x30, [sp], #32
    ret
_srv_sign_held:
    ADR x9, sgn+44
    ldr w0, [x9]
    ret
_dlg_own:                                       ; it knows any
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x1, x0
    ADR x0, sgn+12
    mov x2, #32
    bl _strlcpy
    mov w0, #1
    ldp x29, x30, [sp], #16
    ret
_dlgui_show:
    ADR x9, sgn
    ldr w10, [x9, #8]
    add w10, w10, #1
    str w10, [x9, #8]
    mov w0, #1
    ret
.macro EDITOR n, what                           ; that many opened since the last look
    ADR x9, sgn
    ldr w0, [x9]
    str wzr, [x9]
    IS \n, "\what"
.endm
.macro ABOVE n, what
    ADR x9, told
    ldr w0, [x9]
    str xzr, [x9]
    IS \n, "\what"
.endm
.macro SIGN state, data                         ; a new one at 5 64 5
    CMD "/kill @e[type=armor_stand]"
    TICKS 21
    CMD "/setblock 5 64 5 air"
    CMD "/setblock 5 64 5 \state\data"
    ADR x9, tcsaid
    str wzr, [x9]
.endm
.macro PACKET bits, want, what                   ; _bg_use_item on the top of 5 63 5
    POS 5, 63, 5
    mov w4, #DU
    bl aim
    ADR x0, _lvl_main
    ADR x1, ht
    mov w2, #\bits
    CKCALL _bg_use_item
    IS \want, "\what"
.endm
signs:
    ENTER
    ADR x28, _bx
    ; a guest's packet for the block alone leaves the buckets to the one for the air (use_hand.rs; w2 bit 1)
    CMD "/fill 1 64 1 14 68 12 air"
    MODE GM_SURVIVAL
    STAND 5, 64, 5
    ADR x9, pl
    LF s0, 90.0
    str s0, [x9, #PL_PITCH]
    HOLD water_bucket
    PACKET 2, 0, "a guest's click with water on a block"
    THERE 5, 64, 5, air, "pours nothing"
    PACKET 0, 1, "the player's own"
    THERE 5, 64, 5, water, "does"
    CMD "/fill 1 64 1 14 68 12 air"
    HOLD powder_snow_bucket
    PACKET 2, 1, "a guest's powder snow goes to the block"
    CMD "/fill 1 64 1 14 68 12 air"
    ADR x9, _gc_say_fn
    ldr x20, [x9]
    ADR x10, tchear
    str x10, [x9]
    ADR x9, _bg_action_fn
    ADR x10, tellsact
    str x10, [x9]
    ADR x9, told
    str xzr, [x9]
    ADR x9, _bg_sign_fn
    ADR x10, sgn_open
    str x10, [x9]
    ADR x9, sgn
    stp xzr, xzr, [x9]
    MODE GM_SURVIVAL
    CMD "/fill 1 64 1 14 68 12 air"
    CMD "/tag @s remove signed"
    EMPTY
    STAND 5, 64, 8                              ; south of it: before the front of rotation 0
    ; waxed, with a command
    SIGN "oak_sign[rotation=0]", "{is_waxed:1b,allow_op_features:1b,front_text:{messages:['','',{text:'go',click_event:{action:'run_command',command:'/summon armor_stand ~ ~2 ~'}},{text:'on',click_event:{action:'run_command',command:'tag @s add signed'}}]}}"
    CLICK 5, 64, 5, DS, 3, "a waxed sign with commands takes the click"
    STANDS 1, "its command ran"
    LINES 0, "and says nothing"
    CMD "/execute positioned 5.5 66.5 5.5 if entity @e[type=armor_stand,distance=..0.01] run setblock 9 64 9 stone"
    THERE 9, 64, 9, stone, "from the middle of the sign"
    CMD "/execute if entity @s[tag=signed] run setblock 9 64 9 gold_block"
    THERE 9, 64, 9, gold_block, "the second line too, as the player"
    EDITOR 0, "no editor"
    ABOVE 0, "nothing above the hotbar"
    STAND 5, 64, 2
    CLICK 5, 64, 5, DN, 3, "from behind it only says no"
    STANDS 1, "nothing runs on the back"
    STAND 5, 64, 8
    ; a sign that nobody allowed anything
    SIGN "oak_sign[rotation=0]", "{front_text:{messages:[{text:'go',click_event:{action:'run_command',command:'summon armor_stand'}},'','','']}}"
    CLICK 5, 64, 5, DS, 3, "a sign without the right to it"
    STANDS 0, "runs nothing"
    ABOVE 1, "and says so"
    EDITOR 0, "and is not opened"
    ; not waxed, in adventure mode
    SIGN "oak_sign[rotation=0]", "{allow_op_features:1b,front_text:{messages:[[{text:'go',click_event:{action:'run_command',command:'summon armor_stand'}},'x'],'','','']}}"
    MODE GM_ADVENTURE
    CLICK 5, 64, 5, DS, 3, "a list has the click of its first part, in adventure mode too"
    STANDS 1, "it ran"
    MODE GM_SURVIVAL
    ; a dye colours it, then it acts
    HOLD red_dye, 2
    CLICK 5, 64, 5, DS, 2, "a dye on it"
    HAND 1, "is used"
    STANDS 2, "and the sign acts"
    IFDATA 5, 64, 5, "{front_text:{color:'red'}}", "it is red"
    EDITOR 0, "and not opened"
    ; one that takes itself away
    EMPTY
    SIGN "oak_sign[rotation=0]", "{is_waxed:1b,allow_op_features:1b,front_text:{messages:[{text:'go',click_event:{action:'run_command',command:'setblock ~ ~ ~ air'}},{text:'',click_event:{action:'run_command',command:'summon armor_stand'}},'','']}}"
    CLICK 5, 64, 5, DS, 3, "a sign that goes away"
    THERE 5, 64, 5, air, "is gone"
    STANDS 1, "its second line still ran"
    ; dialogs
    SIGN "oak_sign[rotation=0]", "{allow_op_features:1b,front_text:{messages:[{text:'a',click_event:{action:'show_dialog',dialog:'quick_actions'}},{text:'b',click_event:{action:'custom',id:'a:b'}},{text:'c',click_event:{action:'open_url',url:'http://a.b'}},'']}}"
    CLICK 5, 64, 5, DS, 3, "a sign with a dialog"
    ADR x9, sgn
    ldr w0, [x9, #8]
    IS 1, "shows it"
    ADR x0, sgn+12
    CSTR x1, "minecraft:quick_actions"
    bl _strcmp
    IS 0, "by its whole name"
    ; what the editor may open
    SIGN "oak_sign[rotation=0]", "{front_text:{messages:[{text:'red',color:'red'},'','',{text:'c',click_event:{action:'open_url',url:'http://a.b'}}]}}"
    HOLD stone, 3
    CLICK 5, 64, 5, DS, 3, "a red line can be edited"
    EDITOR 1, "the editor opens"
    ADR x9, sgn
    ldr w0, [x9, #4]
    IS 0, "for the front"
    HAND 3, "and no block is placed"
    SIGN "oak_sign[rotation=0]", "{front_text:{messages:['','',{translate:'block.minecraft.stone'},'']}}"
    CLICK 5, 64, 5, DS, 1, "one with a translated line lets the click pass"
    EDITOR 0, "no editor"
    THERE 5, 64, 6, stone, "the block goes beside it"
    HAND 2, "one is used"
    CMD "/setblock 5 64 6 air"
    ; somebody else writes on it (otherPlayerIsEditingSign)
    ADR x9, sgn+44
    mov w10, #1
    str w10, [x9]
    SIGN "oak_sign[rotation=0]", "{allow_op_features:1b,front_text:{messages:['a','','','']}}"
    EMPTY
    CLICK 5, 64, 5, DS, 0, "a sign somebody else writes on does not answer"
    EDITOR 0, "no editor"
    HOLD red_dye, 2
    CLICK 5, 64, 5, DS, 0, "and takes no dye"
    HAND 2, "none is used"
    ADR x9, sgn+44
    str wzr, [x9]
    EMPTY
    STAND 5, 64, 2
    CLICK 5, 64, 5, DN, 3, "its back is empty"
    EDITOR 1, "and can be edited"
    ADR x9, sgn
    ldr w0, [x9, #4]
    IS 1, "as the back"
    STAND 5, 64, 8
    ; hanging signs
    CMD "/setblock 5 68 5 stone"
    CMD "/setblock 5 67 5 oak_hanging_sign[rotation=0,attached=false]"
    HOLD oak_hanging_sign, 5
    CLICK 5, 67, 5, DD, 1, "a hanging sign below another"
    THERE 5, 66, 5, oak_hanging_sign, "hangs there"
    HAND 4, "one is used"
    ADR x9, sgn
    str wzr, [x9]                               ; a new sign is written at once
    CLICK 5, 67, 5, DS, 3, "on its face"
    EDITOR 1, "the editor opens"
    HAND 4, "nothing is placed"
    CMD "/setblock 5 66 5 air"
    CMD "/data merge block 5 67 5 {is_waxed:1b,allow_op_features:1b,front_text:{messages:[{text:'go',click_event:{action:'run_command',command:'setblock 9 64 9 stone'}},'','','']}}"
    CLICK 5, 67, 5, DD, 3, "one with a command keeps the click"
    THERE 9, 64, 9, stone, "and runs it"
    THERE 5, 66, 5, air, "nothing hangs below"
    CMD "/data merge block 5 67 5 {is_waxed:0b}"
    CLICK 5, 67, 5, DD, 1, "without wax"
    THERE 5, 66, 5, oak_hanging_sign, "it chains"
    CMD "/fill 1 64 1 14 68 12 air"
    CMD "/tag @s remove signed"
    CMD "/kill @e[type=armor_stand]"
    ADR x9, _gc_say_fn
    str x20, [x9]
    ADR x9, _bg_action_fn
    str xzr, [x9]
    ADR x9, _bg_sign_fn
    str xzr, [x9]
    EMPTY
    LEAVE

potscene:
    ENTER
    ADR x28, _bx
    ADR x9, _lvl_hooks
    ldr x10, [x9, #32]
    ADR x11, ev_old
    str x10, [x11]
    ADR x10, ev_watch
    str x10, [x9, #32]
    STAND 5, 64, 5
    SET 5, 64, 8, decorated_pot
    TICKS 1
    ADR x0, potcam
    mov x1, #0
    mov x2, #0
    fmov d0, xzr
    bl _pt_view
    bl _pt_clear
    HOLD diamond, 5
    CLICK 5, 64, 8, DN, 2, "something goes in"
    HAND 4, "one of them"
    TICKS 1
    EVENTS 1, 0, "it went in"
    ADR x0, _lvl_main
    CKCALL _pt_tick
    bl _pt_count
    IS POTDUST, "its dust"
    HOLD dirt, 3
    CLICK 5, 64, 8, DN, 2, "something else does not"
    HAND 3, "none is gone"
    TICKS 1
    EVENTS 2, 1, "it did not fit"
    EMPTY
    CLICK 5, 64, 8, DN, 2, "nor does an empty hand"
    TICKS 1
    EVENTS 3, 1, "an empty hand"
    ADR x9, _lvl_hooks
    ADR x10, ev_old
    ldr x10, [x10]
    str x10, [x9, #32]
    SET 5, 64, 8, air
    LEAVE
.data
.p2align 3
potcam: .double 5.5, 65.6, 5.5
.text
