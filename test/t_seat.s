; What does a player's turn change? Every call that a guest's packets or tick will make, one by one, in a world of stone
; with all modules of the game but main, and after each the list of all variables that are different (memdiff.s).
; test/seat.py builds it, runs it and compares the list with docs/seat.txt: a variable that belongs to the player has
; to be in the seat, or the guest's turn would leave it behind in the host's. Then all of it again by a guest with the
; host's seat out, and back: nothing of the host's may be different.
;   python3 -B test/seat.py
.include "test.inc"
.include "parity.inc"
.include "ui.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.zerofill __DATA,__bss,ts_pl,PL_SIZE,4
.zerofill __DATA,__bss,ts_last,8,3
.zerofill __DATA,__bss,ts_seat,8,3
.zerofill __DATA,__bss,ts_left,8,3               ; bytes of the part that is left out
.globl ts_pl
.text

.macro RUN text
    CSTR x0, "\text"
    bl _gc_line
.endm
.macro IS v, name
    MOV32 w9, \v
    cmp w0, w9
    cset x0, eq
    CHECK "\name", #0
.endm
.macro BEG
    bl _md_take
.endm
.macro END name
    CSTR x0, "\name"
    bl Lend
.endm
.macro ACTION what, value                     ; what a menu's screen asks for
    mov x2, \value
    ADR x0, _sv_menu
    mov w1, #\what
    mov x3, #0
    bl _work_action
.endm
.macro GONE                                   ; no entity is left, not even one that is falling over
    RUN "/kill @e[type=!player]"
    TICKS 22
.endm
.macro BLOCK name                             ; that block stands beside the player
    RUN "/setblock 2 64 0 air"
    RUN "/setblock 2 64 0 minecraft:\name"
.endm
.macro HAND text                              ; that is in the hand, nothing else anywhere
    RUN "/clear"
    RUN "/give @s \text"
.endm
.macro USEB name, what, menu                        ; a right click on it, then the menu closed
    BLOCK \name
    BEG
    bl Luse
    END "use \what"
    .ifnb \menu
    OPEN 1, "\what is open"
    .endif
    bl Lshut
.endm
.macro OPEN v, name                          ; a menu is open, or none is
    ADR x9, _sv_open
    ldr w0, [x9]
    IS \v, "\name"
.endm
.macro TICKS n
    mov w27, #\n
77: bl Lwhole
    subs w27, w27, #1
    b.ne 77b
.endm

; Lend(name): the end of an action. The first time: what did it change? While a guest does it (_md_off): the host comes
; back for a moment and is compared with the picture from before the guest's turn, then the guest goes on.
Lend:
    ENTER
    mov x19, x0
    ADR x20, _md_off
    ldr w9, [x20]
    cbz w9, 1f
    ADR x9, ts_seat
    ldr x0, [x9]
    bl _srv_seat_swap
    str wzr, [x20]
    CSTR x0, "a guest's turn"
    bl _md_diff
    mov w9, #1
    str w9, [x20]
    ADR x9, ts_seat
    ldr x0, [x9]
    bl _srv_seat_swap
    LEAVE
1:  mov x0, x19
    bl _md_diff
    LEAVE

Lshut:
    ENTER
    bl _sv_close
    LEAVE

; Lwhole: a tick as in main.s
Lwhole:
    ENTER
    bl _bg_sleep_tick
    cbnz w0, 1f
    bl _veh_ride_tick
    cbnz w0, 1f
    ADR x0, ts_pl
    bl _player_tick
1:  ADR x0, ts_pl
    bl _port_tick
    bl _sv_tick
    bl _gm_tick
    ADR x0, _sv_vit
    bl _sb_tick
    ADR x0, ts_pl
    mov w1, #1
    bl _stat_tick
    bl _sv_hotbar
    bl _sv_hand_tick
    ADR x0, _lvl_main
    ldr x9, [x0, #LVL_TIME]
    add x9, x9, #1
    str x9, [x0, #LVL_TIME]
    bl _gc_tick
    ADR x0, _lvl_main
    bl _lvl_tick
    ADR x0, _lvl_main
    bl _bg_tick
    LEAVE

; Lmine_tick: only what is the player's in it
Lown:
    ENTER
    bl _bg_sleep_tick
    cbnz w0, 1f
    bl _veh_ride_tick
    cbnz w0, 1f
    ADR x0, ts_pl
    bl _player_tick
1:  ADR x0, ts_pl
    bl _port_tick
    bl _iu_tick
    ADR x0, _sv_vit
    ADR x1, ts_pl
    ADR x2, _lvl_main
    bl _vit_tick
    bl _iu_ate
    bl _al_after
    ADR x0, _lvl_main
    bl _itement_pickups
    ADR x0, _sv_menu
    ADR x9, _sv_open
    ldr w9, [x9]
    cbz w9, 2f
    bl _menu_changed
2:  ADR x0, _sv_inv
    mov w1, #0
    bl _book_tick
    bl _gm_tick
    ADR x0, _sv_vit
    bl _sb_tick
    ADR x0, ts_pl
    mov w1, #1
    bl _stat_tick
    bl _sv_hotbar
    bl _sv_hand_tick
    LEAVE

; Luse(): a right click on the top of the block at 2 64 0. Luse_air(): into the air
.set LU_HT, 0
.set LU_EYE, 48
.set LU_LOOK, 72
Luse:
    mov w9, #1
    b 1f
Luse_air:
    mov w9, #0
1:  ENTER 96
    mov w19, w9
    mov w9, #2
    mov w10, #64
    stp w9, w10, [sp, #LU_HT + HT_X]
    mov w10, #FACE_UP
    stp wzr, w10, [sp, #LU_HT + HT_Z]
    fmov d0, #2.5
    mov w9, #65
    scvtf d1, w9
    fmov d2, #0.5
    stp d0, d1, [sp, #LU_HT + HT_POINT]
    str d2, [sp, #LU_HT + HT_POINT + 16]
    ADR x9, ts_pl
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS + 16]
    fmov d3, #1.5
    fadd d1, d1, d3
    stp d0, d1, [sp, #LU_EYE]
    str d2, [sp, #LU_EYE + 16]
    fmov d0, #1.0
    str d0, [sp, #LU_LOOK]
    str xzr, [sp, #LU_LOOK + 8]
    str xzr, [sp, #LU_LOOK + 16]
    cmp w19, #0
    add x0, sp, #LU_HT
    csel x0, x0, xzr, ne
    add x1, sp, #LU_EYE
    add x2, sp, #LU_LOOK
    bl _sv_use
    LEAVE

; Lmob(w0 1 = the right button, 0 = the left): at what stands before the player at 2 64 0
Lmob:
    ENTER 48
    mov w19, w0
    ADR x9, ts_pl
    ldp d0, d1, [x9, #PL_POS]
    ldr d2, [x9, #PL_POS + 16]
    fmov d3, #0.5
    fadd d1, d1, d3
    stp d0, d1, [sp]
    str d2, [sp, #16]
    fmov d0, #1.0
    str d0, [sp, #24]
    stp xzr, xzr, [sp, #32]
    mov x0, sp
    add x1, sp, #24
    fmov d0, #4.0
    cbz w19, 1f
    bl _al_interact
    b 9f
1:  mov w9, #64
    scvtf d0, w9
    bl _sv_attack
    str w0, [sp, #44]
    mov w0, #0
    bl _sv_swing
    ldr w0, [sp, #44]
9:  LEAVE

; the last entity there is -> ts_last
Llast:
    ENTER
    ADR x9, ts_last
    str xzr, [x9]
    ADR x0, _lvl_main
    ADR x1, 1f
    mov x2, #0
    bl _ent_each
    ADR x9, ts_last
    ldr x0, [x9]
    LEAVE
1:  ADR x9, ts_last
    str x0, [x9]
    ret

hush:
    ret

; Lworld: chunks -1..1 with stone at y 60..63, sky light everywhere
Lworld:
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
    mov w22, #0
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

FN _main
    ENTER 32
    mov w0, #60
    bl _alarm
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    IS 0, "pack"
    bl _jm_init
    bl _sv_init
    IS 0, "survive"
    bl _al_init
    bl _gc_init
    ADR x9, _save_ws
    mov w10, #1
    str w10, [x9, #WS_COMMANDS]
    bl _book_init
    bl _sb_init
    bl _stat_init
    ADR x9, _ent_gone_fn
    ADR x10, _sb_gone
    str x10, [x9]
    ADR x9, _gc_say_fn
    ADR x10, hush
    str x10, [x9]
    ADR x0, ts_pl
    ADR x1, _lvl_main
    bl _sv_enter
    fmov d0, #0.5
    mov w9, #64
    scvtf d1, w9
    fmov d2, #0.5
    ADR x0, ts_pl
    bl _player_init
    bl Lworld
    ADR x0, ts_pl
    ADR x1, _lvl_main
    bl _gc_enter
    bl _sb_open
    ADR x0, _sb_me
    bl _stat_open
    RUN "/gamerule spawn_mobs false"
    RUN "/gamerule random_tick_speed 0"
    RUN "/difficulty normal"
    RUN "/scoreboard objectives add hp health"
    TICKS 5
    CSTR x0, "SEAT_SKIP"                      ; test/seat.py forget: this part of the seat is left out
    bl _getenv
    cbz x0, 1f
    bl _atoi
    ADR x9, _seat_table
    add x9, x9, w0, uxtw #4
    ldr x10, [x9, #8]
    ADR x11, ts_left
    str x10, [x11]
    str xzr, [x9, #8]
1:  CSTR x0, "SEAT_OUT"
    bl _getenv
    cbnz x0, 1f
    CSTR x0, "build/t_seat/changed.txt"
1:  bl _md_open
    IS 0, "a list to write to"
    ADR x10, ts_quiet                       ; as serve.s hooks_turn does it
.irp f, _gm_chat_fn, _gm_action_fn, _bg_chat_fn, _bg_action_fn
    ADR x9, \f
    str x10, [x9]
.endr

    ; ---- the tool itself
    BEG
    CSTR x0, "nothing"
    bl _md_diff
    IS 0, "nothing done, nothing changed"
    BEG
    ADR x9, ts_pl
    ldr w10, [x9, #PL_SIZE - 4]
    eor w10, w10, #1
    str w10, [x9, #PL_SIZE - 4]
    CSTR x0, "one bit"
    bl _md_diff
    IS 1, "one bit is one range"
    ADR x9, ts_pl
    ldr w10, [x9, #PL_SIZE - 4]
    eor w10, w10, #1
    str w10, [x9, #PL_SIZE - 4]

    bl Lactions                               ; first: what each call changes

    ; ---- the same by a guest: the host's seat is out meanwhile
    bl _srv_seat_bytes
    mov x20, x0
    mov w9, #30000
    cmp x0, x9
    cset x0, hi
    CHECK "a seat has a size", x20
    add x0, x20, #16
    bl _malloc
    mov x21, x0
    mov x0, x21                               ; the guest starts as a copy of the host
    bl _srv_seat_swap
    mov x0, x21
    bl _srv_seat_swap
    BEG
    mov x0, x21
    bl _srv_seat_swap
    mov x0, x21
    bl _srv_seat_swap
    CSTR x0, "nothing"
    bl _md_diff
    IS 0, "out and in again: all as before"
    ADR x9, ts_seat
    str x21, [x9]
    bl Lcopyseat
    HAND "minecraft:golden_apple 7"           ; the host has something of their own
    RUN "/xp set @s 12 levels"
    RUN "/effect give @s minecraft:speed 1000 2"
    BLOCK chest
    bl Luse
    OPEN 1, "the host looks into a chest"
    BEG
    ADR x9, ts_seat
    ldr x0, [x9]
    bl _srv_seat_swap
    ADR x9, _md_off
    mov w10, #1
    str w10, [x9]
    ADR x0, _sb_me                            ; somebody else
    CSTR x1, "Guest"
    mov x2, #128
    bl _strlcpy
    MOV64 x10, 0x1122334455667788
    ADR x9, _itement_uuid
    stp x10, x10, [x9]
    ADR x9, _passive_player_uuid
    stp x10, x10, [x9]
    bl Lactions
    ADR x9, _md_off
    str wzr, [x9]
    bl Lflip
    ADR x9, ts_seat
    ldr x0, [x9]
    bl _srv_seat_swap
    END "a guest's turn"
    OPEN 1, "the host still looks into the chest"
    ADR x19, _sv_inv
    ldr w0, [x19, #SK_COUNT]
    IS 7, "and has 7 apples"

    ; ---- how long a change takes: 100000 of them, there and back
    bl _mach_absolute_time
    mov x22, x0
    MOV32 w23, 100000
1:  ADR x9, ts_seat
    ldr x0, [x9]
    bl _srv_seat_swap
    subs w23, w23, #1
    b.ne 1b
    bl _mach_absolute_time
    sub x22, x0, x22
    mov x9, #125                              ; ticks of 125/3 ns
    mul x22, x22, x9
    MOV32 w9, 300000
    udiv x22, x22, x9
    stp x20, x22, [sp]
    CSTR x0, "a seat: %ld bytes, one change %ld ns\n"
    bl _printf
    CSTR x0, "seat"
    bl _t_done
9:  LEAVE

; Lflip: every byte of every part changes, also of the part that SEAT_SKIP leaves out: then the guest differs from the
; host in all of them, also where the calls above end in the same values
Lflip:
    ENTER
    CSTR x0, "SEAT_NOFLIP"
    bl _getenv
    cbnz x0, 9f
    ADR x10, _seat_table
    mov w14, #0x55
1:  ldp x11, x12, [x10], #16
    cbz x11, 9f
    cbnz x12, 2f
    ADR x12, ts_left
    ldr x12, [x12]
2:  cbz x12, 1b
    sub x12, x12, #1
    ldrb w13, [x11, x12]
    eor w13, w13, w14
    strb w13, [x11, x12]
    b 2b
9:  LEAVE

; Lcopyseat: what is in goes into ts_seat too
Lcopyseat:
    ENTER
    ADR x9, ts_seat
    ldr x0, [x9]
    ADR x10, _seat_table
1:  ldr x1, [x10], #8
    cbz x1, 9f
    ldr x2, [x10], #8
    add x3, x2, #15
    and x3, x3, #~15
    add x3, x0, x3
    cbz x2, 3f
2:  ldrb w9, [x1], #1
    strb w9, [x0], #1
    subs x2, x2, #1
    b.ne 2b
3:  mov x0, x3
    b 1b
9:  LEAVE

Lactions:
    ENTER 32
    ; ---- ticks
    BEG
    bl Lown
    END "tick, idle"
    ADR x9, ts_pl
    mov w10, #IN_FWD | IN_JUMP | IN_SPRINT
    str w10, [x9, #PL_INPUT]
    BEG
    bl Lown
    bl Lown
    bl Lown
    END "tick, running and jumping"
    ADR x9, ts_pl
    str wzr, [x9, #PL_INPUT]
    TICKS 20
    RUN "/tp @s 0.5 64 0.5"

    ; ---- menus: opened, clicked in, closed
    USEB chest, "chest", 1
    USEB ender_chest, "ender chest", 1
    USEB crafting_table, "crafting table", 1
    USEB furnace, "furnace", 1
    USEB anvil, "anvil", 1
    USEB enchanting_table, "enchanting table", 1
    USEB grindstone, "grindstone", 1
    USEB stonecutter, "stonecutter", 1
    USEB loom, "loom", 1
    USEB cartography_table, "cartography table", 1
    USEB smithing_table, "smithing table", 1
    USEB brewing_stand, "brewing stand", 1
    USEB beacon, "beacon", 1
    USEB hopper, "hopper", 1
    USEB lever, "lever"
    USEB note_block, "note block"
    USEB cake, "cake, not hungry"

    HAND "minecraft:oak_log 10"
    BLOCK crafting_table
    bl Luse
    BEG
    mov w0, #37
    mov w1, #0
    mov w2, #0
    bl _sv_click
    mov w0, #1
    mov w1, #0
    mov w2, #0
    bl _sv_click
    mov w0, #0
    mov w1, #0
    mov w2, #1
    bl _sv_click
    END "click, crafting"
    BEG
    bl _sv_close
    END "close, crafting"
    BEG
    bl _sv_open_inventory
    END "own inventory"
    bl Lshut
    HAND "minecraft:diamond_pickaxe[damage=100]"
    RUN "/give @s minecraft:diamond 8"
    RUN "/xp add @s 40 levels"
    BLOCK anvil
    bl Luse
    BEG
    mov w0, #30
    mov w1, #0
    mov w2, #1
    bl _sv_click
    mov w0, #31
    mov w1, #0
    mov w2, #1
    bl _sv_click
    END "click, anvil"
    BEG
    CSTR x2, "Digger"
    ACTION UA_NAME, x2
    IS 1, "a name at the anvil"
    END "name, anvil"
    bl Lshut
    HAND "minecraft:diamond_sword"
    RUN "/give @s minecraft:lapis_lazuli 8"
    BLOCK enchanting_table
    bl Luse
    BEG
    mov w0, #29
    mov w1, #0
    mov w2, #1
    bl _sv_click
    mov w0, #30
    mov w1, #0
    mov w2, #1
    bl _sv_click
    END "click, enchanting"
    bl Lshut
    HAND "minecraft:stone 8"
    BLOCK stonecutter
    bl Luse
    BEG
    mov w0, #29
    mov w1, #0
    mov w2, #1
    bl _sv_click
    END "click, stonecutter"
    BEG
    ACTION UA_BUTTON, #2
    IS 1, "a stone chosen in the stonecutter"
    END "choose, stonecutter"
    bl Lshut
    HAND "minecraft:white_banner 3"
    RUN "/give @s minecraft:red_dye 3"
    BLOCK loom
    bl Luse
    BEG
    mov w0, #31
    mov w1, #0
    mov w2, #1
    bl _sv_click
    mov w0, #32
    mov w1, #0
    mov w2, #1
    bl _sv_click
    END "click, loom"
    BEG
    ACTION UA_BUTTON, #3
    IS 1, "a pattern chosen in the loom"
    END "choose, loom"
    bl Lshut
    HAND "minecraft:filled_map 1"
    RUN "/give @s minecraft:paper 3"
    BLOCK cartography_table
    bl Luse
    BEG
    mov w0, #30
    mov w1, #0
    mov w2, #1
    bl _sv_click
    mov w0, #31
    mov w1, #0
    mov w2, #1
    bl _sv_click
    END "click, cartography table"
    bl Lshut
    GONE
    RUN "/summon minecraft:chest_minecart 2.5 64 0.5"
    BEG
    mov w0, #1
    bl Lmob
    END "open a cart with a chest"
    OPEN 1, "the cart's chest is open"
    bl Lshut
    GONE
    HAND "minecraft:brush"
    BLOCK suspicious_sand
    BEG
    bl Luse
    END "begin to brush"
    BEG
    TICKS 6
    END "brush"
    BLOCK stone

    ; ---- the hand
    HAND "minecraft:stone 8"
    BLOCK stone
    BEG
    bl Luse
    END "place a block"
    RUN "/setblock 2 65 0 air"
    HAND "minecraft:water_bucket"
    BEG
    bl Luse
    END "empty a bucket"
    RUN "/setblock 2 65 0 air"
    TICKS 10
    HAND "minecraft:bow"
    RUN "/give @s minecraft:arrow 5"
    BEG
    bl Luse_air
    bl Lown
    bl Lown
    bl Lown
    bl Lown
    bl Lown
    bl Lown
    bl _sv_use_end
    END "shoot a bow"
    HAND "minecraft:ender_pearl 3"
    BEG
    bl Luse_air
    END "throw a pearl"
    GONE
    HAND "minecraft:shield"
    BEG
    bl Luse_air
    bl Lown
    bl _sv_use_end
    END "raise a shield"
    RUN "/effect give @s minecraft:hunger 5 100"
    TICKS 60
    HAND "minecraft:suspicious_stew[suspicious_stew_effects=[{id:\"minecraft:night_vision\",duration:100}]]"
    bl Luse_air
    TICKS 30
    BEG
    bl Lown
    bl Lown
    bl Lown
    END "finish eating"
    HAND "minecraft:chorus_fruit 3"
    bl Luse_air
    TICKS 30
    BEG
    bl Lown
    bl Lown
    bl Lown
    END "finish a chorus fruit"
    RUN "/tp @s 0.5 64 0.5"
    BEG
    mov w0, #0
    bl _sv_throw
    END "throw an item"
    BEG
    bl _sv_swap
    END "swap hands"
    TICKS 45
    BEG
    bl Lown
    END "tick, items at the feet"
    BLOCK stone
    BEG
    mov w0, #2
    mov w1, #64
    mov w2, #0
    bl _bg_mine_start
    CSTR x0, "minecraft:stone"
    bl _st_find
    mov w1, #2
    bl _sv_dig
    mov w0, #2
    mov w1, #64
    mov w2, #0
    bl _sv_break
    END "break a block"
    BEG
    bl _sv_miss
    END "a swing at nothing"

    ; ---- mobs
    GONE
    RUN "/summon minecraft:pig 2 64 0.5 {NoAI:1b}"
    TICKS 1
    HAND "minecraft:carrot 4"
    BEG
    mov w0, #1
    bl Lmob
    END "feed a pig"
    HAND "minecraft:iron_sword"
    TICKS 20
    BEG
    mov w0, #0
    bl Lmob
    IS 1, "the pig is hit"
    END "hit a pig"
    GONE
    RUN "/clear"
    RUN "/summon minecraft:villager 2 64 0.5 {NoAI:1b,VillagerData:{profession:\"minecraft:farmer\",level:2,type:\"minecraft:plains\"}}"
    TICKS 1
    BEG
    mov w0, #1
    bl Lmob
    IS 1, "the villager takes the click"
    END "talk to a villager"
    OPEN 1, "the trade is open"
    bl Lshut
    GONE
    RUN "/summon minecraft:oak_boat 2 64 0.5"
    TICKS 1
    BEG
    mov w0, #1
    bl Lmob
    IS 1, "the boat takes the click"
    END "board a boat"
    bl _veh_ride_tick
    IS 1, "the player sits in it"
    ADR x9, ts_pl
    mov w10, #IN_FWD
    str w10, [x9, #PL_INPUT]
    BEG
    bl Lown
    bl Lown
    END "tick, rowing"
    ADR x9, ts_pl
    mov w10, #IN_SNEAK
    str w10, [x9, #PL_INPUT]
    BEG
    bl Lown
    bl Lown
    END "tick, leaving the boat"
    ADR x9, ts_pl
    str wzr, [x9, #PL_INPUT]
    GONE
    RUN "/tp @s 0.5 64 0.5"

    ; saddled animals can not be ridden yet (PARITY-vehicle.md): add them here when they can

    ; ---- in the air
    RUN "/clear"
    RUN "/item replace entity @s armor.chest with minecraft:elytra"
    RUN "/tp @s 0.5 90 0.5"
    TICKS 3
    ADR x9, ts_pl
    mov w10, #IN_JUMP | IN_FWD
    str w10, [x9, #PL_INPUT]
    BEG
    bl Lown
    bl Lown
    END "start to glide"
    ADR x9, ts_pl
    ldrb w0, [x9, #PL_POSE]
    IS 1, "the player glides"
    HAND "minecraft:firework_rocket 3"
    BEG
    bl Luse_air
    bl Lown
    END "a rocket in the air"
    ADR x9, ts_pl
    str wzr, [x9, #PL_INPUT]
    RUN "/tp @s 0.5 64 0.5"
    GONE
    RUN "/clear"
    RUN "/tp @s 0.5 74 0.5"
    TICKS 5
    BEG
    TICKS 25
    END "a fall, the whole world"
    RUN "/tp @s 0.5 64 0.5"
    RUN "/effect give @s minecraft:instant_health 1 4"
    BEG
    RUN "/xp add @s 30 levels"
    END "experience"
    RUN "/summon minecraft:experience_orb 0.5 64.5 0.5 {Value:5s}"
    TICKS 1
    BEG
    bl Lown
    bl Lown
    bl Lown
    END "an orb"

    ; ---- the bed
    RUN "/time set night"
    TICKS 2
    RUN "/setblock 3 64 0 minecraft:red_bed[part=head,facing=east]"
    BLOCK "red_bed[part=foot,facing=east]"
    BEG
    bl Luse
    END "lie down"
    ADR x9, _bg_sleeping
    ldr w0, [x9]
    IS 1, "the player sleeps"
    BEG
    bl Lown
    bl Lown
    END "tick, asleep"
    BEG
    mov w0, #0
    bl _bg_wake
    END "get up"
    RUN "/time set day"
    RUN "/tp @s 0.5 64 0.5"

    ; ---- harm
    TICKS 20
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:generic"
    bl _reg_find
    mov w19, w0
    BEG
    mov w0, w19
    fmov s0, #3.0
    bl _sv_hurt
    bl Lown
    END "hurt"
    TICKS 25
    RUN "/summon minecraft:zombie 2 64 0.5 {NoAI:1b}"
    TICKS 1
    bl Llast
    mov x26, x0
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:mob_attack"
    bl _reg_find
    mov w25, w0
    BEG
    mov w1, w25
    ADR x0, _sv_vit
    fmov s0, #3.0
    mov x2, x26
    bl _vit_hurt
    IS 1, "the zombie hits"
    bl Lown
    END "hurt by a zombie"
    GONE
    TICKS 25
    HAND "minecraft:totem_of_undying"
    BEG
    mov w0, w19
    mov w9, #1000
    scvtf s0, w9
    bl _sv_hurt
    bl Lown
    END "saved by a totem"
    ADR x9, _sv_dead
    ldr w0, [x9]
    IS 0, "alive"
    TICKS 25
    BEG
    RUN "/effect give @s minecraft:poison 20 1"
    bl Lown
    END "poisoned"
    BEG
    RUN "/gamemode creative"
    END "creative"
    BEG
    RUN "/gamemode spectator"
    bl Lown
    END "spectator"
    RUN "/gamemode survival"
    HAND "minecraft:stone 8"
    TICKS 20
    BEG
    mov w0, w19
    mov w9, #1000
    scvtf s0, w9
    bl _sv_hurt
    bl Lwhole
    END "die"
    ADR x9, _sv_dead
    ldr w0, [x9]
    IS 1, "dead"
    BEG
    bl _sv_respawn
    fmov d0, #0.5
    mov w9, #64
    scvtf d1, w9
    fmov d2, #0.5
    ADR x0, ts_pl
    bl _player_init
    bl Lown
    END "respawn"
    BEG
    bl Lwhole
    END "tick, the whole world"
    LEAVE
.text
.p2align 2
ts_quiet:
    ret
