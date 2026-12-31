; stats.s with score.s and the real files in build/t_stats/w. H = the case is from the tests in
; reference/horizon/crates/horizon-gameplay/src/stats.rs; the rest was worked out by hand from that file and from
; horizon-client/src/game/interface/stats.rs.
;   tools/t.sh stats score blocks json nbt netbuf pack
.include "test.inc"
.include "parity.inc"
.include "score.inc"
.include "stats.inc"

.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,len,8,3
.zerofill __DATA,__bss,feet,4,2                 ; states _world_get_block answers with
.zerofill __DATA,__bss,eyes,4,2
.zerofill __DATA,__bss,climb,4,2
.zerofill __DATA,__bss,water,4,2
.section __TEXT,__const
uuid: .byte 0,0,0,1, 0,0,0,2, 0,0,0,3, 0,0,0,4
.p2align 3
c100: .double 0.01
f199: .double 1.99
f200: .double 2.0
f346: .double 3.456
.text
.p2align 2

; ---- the neighbours
FN _vit_attr
    movi d0, #0
    ret
FN _save_dat_write
    mov w0, #0
    ret
FN _save_dat_read
    mov x0, #0
    ret
FN _save_owner_ids
    ADR x0, uuid
    ret
FN _save_path                                   ; (out, cap, SP_*, name)
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    str x3, [sp, #-16]!
    CSTR x2, "build/t_stats/w/%s"
    bl _snprintf
    add sp, sp, #16
    ldp x29, x30, [sp], #16
    ret
FN _world_get_block                             ; the feet are at y 64
    ADR x9, feet
    ADR x10, eyes
    cmp w1, #64
    csel x9, x9, x10, eq
    ldr w0, [x9]
    ret
FN _player_on_climbable
    ADR x9, climb
    ldr w0, [x9]
    ret

; ---- checks
.macro EQ name, v                               ; w0 == v
    MOV32 w9, (\v)
    cmp w0, w9
    cset x0, eq
    CHECK "\name", x0
.endm
.macro STC name, v                              ; the numbers of stats.inc are those of score.s
    CSTR x0, "\name"
    bl _sb_custom
    EQ "number of \name", \v
.endm
.macro VAL name, type, id, v
    mov w0, #\type
    mov w1, \id
    CKCALL _stat_get
    EQ "\name", \v
.endm
.macro CUST name, id, v
    VAL "\name", SBT_CUSTOM, #\id, \v
.endm
.macro ADDS id, n
    mov w0, #\id
    MOV32 w1, \n
    CKCALL _stat_custom
.endm
.macro JSON name, text
    CSTR x0, "\text"
    CSTR x1, "\name"
    bl Ljson
.endm
.macro SH name, cmd                             ; the command succeeds
    CSTR x0, "\cmd"
    bl _system
    EQ "\name", 0
.endm
.macro OPEN name, v
    CSTR x0, "Steve"
    CKCALL _stat_open
    EQ "\name", \v
.endm
; Ljson(want, name): the text that would be written
Ljson:
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x0, len
    CKCALL _stat_json
    mov x21, x0
    mov x1, x19
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    mov x22, x0
    mov x1, x20
    mov x2, #0
    bl _t_check
    cbnz x22, 1f
    mov x0, x21
    bl _puts
1:  mov x0, x21
    bl _strlen
    ADR x9, len
    ldr x9, [x9]
    cmp x0, x9
    cset x0, eq
    CHECK "its length", x0
    mov x0, x21
    bl _rt_free
    LEAVE
; MOVE dx, dy, dz in cm, flags, bits: one tick
.macro MOVE dx, dy, dz, flags=PF_GROUND, bits=STT_ALIVE
    MOV32 w0, (\dx)
    MOV32 w1, (\dy)
    MOV32 w2, (\dz)
    mov w3, #\flags
    mov w4, #\bits
    bl Lmove
.endm
Lmove:
    ENTER
    ADR x19, pl
    ADR x9, c100
    ldr d3, [x9]
    scvtf d0, w0
    scvtf d1, w1
    scvtf d2, w2
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    mov w9, #1                                  ; from 1, 64.25 - dy, 1: the feet stay in block 64
    scvtf d4, w9
    mov w9, #257
    scvtf d5, w9
    fmov d6, #0.25
    fmul d5, d5, d6
    fadd d6, d4, d0
    fadd d7, d4, d2
    fsub d16, d5, d1
    stp d4, d16, [x19, #PL_PREV]
    str d4, [x19, #PL_PREV+16]
    stp d6, d5, [x19, #PL_POS]
    str d7, [x19, #PL_POS+16]
    MOV32 w9, 0x3fcf5c29                        ; 1.62
    str w9, [x19, #PL_EYE]
    str w3, [x19, #PL_FLAGS]
    mov x0, x19
    mov w1, w4
    CKCALL _stat_tick
    LEAVE
; SCORE name, value: the player's score of objective x26
.macro SCORE name, v
    CSTR x0, "Steve"
    mov x1, x26
    bl _sb_score
    ldr w0, [x0, #SC_VALUE]
    EQ "\name", \v
.endm

.macro TENTHS name, bits, v                     ; STC_DAMAGE_TAKEN after another amount
    MOV32 w9, \bits
    fmov s0, w9
    mov w0, #STC_DAMAGE_TAKEN
    CKCALL _stat_tenths
    CUST "\name", STC_DAMAGE_TAKEN, \v
.endm
.macro HASNT name, type, id                     ; nothing was ever counted there
    mov w0, #\type
    mov w1, #\id
    CKCALL _stat_get
    cmp w1, #0
    cset x0, eq
    CHECK "\name", x0
.endm
.macro HAS name, type, id
    mov w0, #\type
    mov w1, #\id
    CKCALL _stat_get
    mov w0, w1
    EQ "\name", 1
.endm
.macro FALL name, lit, v
    ADR x9, \lit
    ldr d0, [x9]
    CKCALL _stat_fall
    CUST "\name", STC_FALL_ONE_CM, \v
.endm
.macro OPENED block, stc, v
    CSTR x0, "minecraft:\block"
    bl _blk_find
    CKCALL _stat_opened
    CUST "opened \block", \stc, \v
.endm

FN _main
    ENTER 32
    CSTR x0, "build/pack/26.4.1.pack"
    bl _access1
    cbz w0, 1f
    CSTR x0, "stats: SKIP, no pack"
    bl _puts
    mov w0, #0
    LEAVE
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    EQ "blocks", 0
    CKCALL _sb_init
    CKCALL _stat_init
    CSTR x0, "rm -rf build/t_stats/w; mkdir -p build/t_stats/w"
    bl _system

    STC "leave_game", STC_LEAVE_GAME
    STC "play_time", STC_PLAY_TIME
    STC "total_world_time", STC_TOTAL_WORLD_TIME
    STC "time_since_death", STC_TIME_SINCE_DEATH
    STC "time_since_rest", STC_TIME_SINCE_REST
    STC "sneak_time", STC_SNEAK_TIME
    STC "walk_one_cm", STC_WALK_ONE_CM
    STC "crouch_one_cm", STC_CROUCH_ONE_CM
    STC "sprint_one_cm", STC_SPRINT_ONE_CM
    STC "walk_on_water_one_cm", STC_WALK_ON_WATER_ONE_CM
    STC "fall_one_cm", STC_FALL_ONE_CM
    STC "climb_one_cm", STC_CLIMB_ONE_CM
    STC "fly_one_cm", STC_FLY_ONE_CM
    STC "walk_under_water_one_cm", STC_WALK_UNDER_WATER_ONE_CM
    STC "minecart_one_cm", STC_MINECART_ONE_CM
    STC "boat_one_cm", STC_BOAT_ONE_CM
    STC "pig_one_cm", STC_PIG_ONE_CM
    STC "happy_ghast_one_cm", STC_HAPPY_GHAST_ONE_CM
    STC "horse_one_cm", STC_HORSE_ONE_CM
    STC "aviate_one_cm", STC_AVIATE_ONE_CM
    STC "swim_one_cm", STC_SWIM_ONE_CM
    STC "strider_one_cm", STC_STRIDER_ONE_CM
    STC "nautilus_one_cm", STC_NAUTILUS_ONE_CM
    STC "jump", STC_JUMP
    STC "drop", STC_DROP
    STC "damage_dealt", STC_DAMAGE_DEALT
    STC "damage_dealt_absorbed", STC_DAMAGE_DEALT_ABSORBED
    STC "damage_dealt_resisted", STC_DAMAGE_DEALT_RESISTED
    STC "damage_taken", STC_DAMAGE_TAKEN
    STC "damage_blocked_by_shield", STC_DAMAGE_BLOCKED_BY_SHIELD
    STC "damage_absorbed", STC_DAMAGE_ABSORBED
    STC "damage_resisted", STC_DAMAGE_RESISTED
    STC "deaths", STC_DEATHS
    STC "mob_kills", STC_MOB_KILLS
    STC "animals_bred", STC_ANIMALS_BRED
    STC "player_kills", STC_PLAYER_KILLS
    STC "fish_caught", STC_FISH_CAUGHT
    STC "talked_to_villager", STC_TALKED_TO_VILLAGER
    STC "traded_with_villager", STC_TRADED_WITH_VILLAGER
    STC "eat_cake_slice", STC_EAT_CAKE_SLICE
    STC "fill_cauldron", STC_FILL_CAULDRON
    STC "use_cauldron", STC_USE_CAULDRON
    STC "clean_armor", STC_CLEAN_ARMOR
    STC "clean_banner", STC_CLEAN_BANNER
    STC "clean_shulker_box", STC_CLEAN_SHULKER_BOX
    STC "interact_with_brewingstand", STC_INTERACT_WITH_BREWINGSTAND
    STC "interact_with_beacon", STC_INTERACT_WITH_BEACON
    STC "inspect_dropper", STC_INSPECT_DROPPER
    STC "inspect_hopper", STC_INSPECT_HOPPER
    STC "inspect_dispenser", STC_INSPECT_DISPENSER
    STC "play_noteblock", STC_PLAY_NOTEBLOCK
    STC "tune_noteblock", STC_TUNE_NOTEBLOCK
    STC "pot_flower", STC_POT_FLOWER
    STC "trigger_trapped_chest", STC_TRIGGER_TRAPPED_CHEST
    STC "open_enderchest", STC_OPEN_ENDERCHEST
    STC "enchant_item", STC_ENCHANT_ITEM
    STC "play_record", STC_PLAY_RECORD
    STC "interact_with_furnace", STC_INTERACT_WITH_FURNACE
    STC "interact_with_crafting_table", STC_INTERACT_WITH_CRAFTING_TABLE
    STC "open_chest", STC_OPEN_CHEST
    STC "sleep_in_bed", STC_SLEEP_IN_BED
    STC "sleep_in_straw_bed", STC_SLEEP_IN_STRAW_BED
    STC "open_shulker_box", STC_OPEN_SHULKER_BOX
    STC "open_barrel", STC_OPEN_BARREL
    STC "interact_with_blast_furnace", STC_INTERACT_WITH_BLAST_FURNACE
    STC "interact_with_smoker", STC_INTERACT_WITH_SMOKER
    STC "interact_with_lectern", STC_INTERACT_WITH_LECTERN
    STC "interact_with_campfire", STC_INTERACT_WITH_CAMPFIRE
    STC "interact_with_cartography_table", STC_INTERACT_WITH_CARTOGRAPHY_TABLE
    STC "interact_with_loom", STC_INTERACT_WITH_LOOM
    STC "interact_with_stonecutter", STC_INTERACT_WITH_STONECUTTER
    STC "bell_ring", STC_BELL_RING
    STC "raid_trigger", STC_RAID_TRIGGER
    STC "raid_win", STC_RAID_WIN
    STC "interact_with_anvil", STC_INTERACT_WITH_ANVIL
    STC "interact_with_grindstone", STC_INTERACT_WITH_GRINDSTONE
    STC "target_hit", STC_TARGET_HIT
    STC "interact_with_smithing_table", STC_INTERACT_WITH_SMITHING_TABLE
    mov w0, #STC_N
    ADR x9, _sb_custom_names
    ldr x0, [x9, w0, uxtw #3]
    cmp x0, #0
    cset x0, eq
    CHECK "and no more", x0

    ; ids by name
    CSTR x0, "minecraft:block"
    CSTR x1, "minecraft:stone"
    bl _reg_find
    mov w20, w0
    CSTR x0, "minecraft:item"
    CSTR x1, "minecraft:stone"
    bl _reg_find
    mov w21, w0
    CSTR x0, "minecraft:entity_type"
    CSTR x1, "minecraft:zombie"
    bl _reg_find
    mov w22, w0

    ; ---- closed: nothing counts
    ADDS STC_JUMP, 1
    CUST "nothing without a world", STC_JUMP, 0

    OPEN "no file yet", 0
    JSON "an empty one", "{\n  \"DataVersion\": 5141,\n  \"stats\": {}\n}"
    ; H counters_events_and_dirty_entries
    ADDS STC_PLAY_TIME, 1
    ADDS STC_PLAY_TIME, 1
    mov w0, #SBT_MINED
    mov w1, w20
    mov w2, #2
    CKCALL _stat_add
    CUST "H play_time", STC_PLAY_TIME, 2
    VAL "H mined stone", SBT_MINED, w20, 2
    mov w0, #SBT_USED
    mov w1, w21
    CKCALL _stat_reset
    VAL "a type without entries", SBT_USED, w21, 0
    mov w0, #SBT_USED
    mov w1, w21
    bl _stat_get
    mov w0, w1
    EQ "and gets no entry", 0
    ; H reset_custom_non_tick_key_creates_category_when_inline_counters_present
    mov w0, #SBT_CUSTOM
    mov w1, #STC_JUMP
    CKCALL _stat_reset
    JSON "H a reset one is written as 0", "{\n  \"DataVersion\": 5141,\n  \"stats\": {\n    \"minecraft:custom\": {\n      \"minecraft:jump\": 0,\n      \"minecraft:play_time\": 2\n    },\n    \"minecraft:mined\": {\n      \"minecraft:stone\": 2\n    }\n  }\n}"
    ; the limits
    ADDS STC_DROP, 0x7ffffffe
    ADDS STC_DROP, 5
    CUST "saturates", STC_DROP, 0x7fffffff
    ADDS STC_DROP, -0x7fffffff
    CUST "and goes down", STC_DROP, 0
    ADDS STC_DROP, -0x7fffffff
    ADDS STC_DROP, -5
    CUST "saturates below", STC_DROP, -0x80000000
    mov w0, #SBT_CUSTOM
    mov w1, #STC_N
    mov w2, #1
    CKCALL _stat_add                            ; no such one: nothing is written past the end
    mov w0, #SBT_CUSTOM+1
    mov w1, #0
    mov w2, #1
    CKCALL _stat_add
    mov w0, #SBT_MINED
    mov w1, #-1
    mov w2, #1
    CKCALL _stat_add
    CUST "the first custom one", STC_LEAVE_GAME, 0

    ; ---- the file
    CKCALL _stat_save
    EQ "saved", 0
    CKCALL _stat_close
    CUST "0 without a world", STC_PLAY_TIME, 0
    OPEN "there is a file", 1
    CUST "play_time from it", STC_PLAY_TIME, 2
    VAL "mined from it", SBT_MINED, w20, 2
    SH "in its place", "test -f build/t_stats/w/players/stats/00000001-0000-0002-0000-000300000004.json"

    ; what others wrote: unknown types and names stay, what is no whole number does not
    SH "a file of others", "printf '%s' ' {\"x\":[1,{\"stats\":2}], \"stats\" : {\"mod:t\":{\"b\\\"}\":-3,\"a\":1,\"a\":2},\"minecraft:used\":{\"minecraft:stone\":4294967297,\"mod:thing\":7},\"minecraft:killed\":[1,{\"a\":[]}],\"minecraft:custom\":{\"minecraft:jump\":1.5,\"minecraft:drop\":1e3,\"minecraft:deaths\":-0,\"minecraft:mob_kills\":\"3\",\"jump\":9,\"minecraft:fly_one_cm\":9223372036854775807,\"minecraft:swim_one_cm\":9223372036854775808,\"minecraft:climb_one_cm\":-9223372036854775808,\"minecraft:walk_one_cm\":null,\"minecraft:sprint_one_cm\":12}},\"y\":true}' > build/t_stats/w/players/stats/00000001-0000-0002-0000-000300000004.json"
    OPEN "read", 1
    JSON "of others", "{\n  \"DataVersion\": 5141,\n  \"stats\": {\n    \"minecraft:custom\": {\n      \"jump\": 9,\n      \"minecraft:climb_one_cm\": 0,\n      \"minecraft:fly_one_cm\": -1,\n      \"minecraft:sprint_one_cm\": 12\n    },\n    \"minecraft:used\": {\n      \"minecraft:stone\": 1,\n      \"mod:thing\": 7\n    },\n    \"mod:t\": {\n      \"a\": 2,\n      \"b\\\"}\": -3\n    }\n  }\n}"

    ; H damaged_records_are_set_aside_once_and_new_progress_saves
    SH "a damaged file", "printf '%s' '{\"stats\":' > build/t_stats/w/players/stats/00000001-0000-0002-0000-000300000004.json"
    OPEN "H damaged", 0
    SH "H is not there any more", "test ! -e build/t_stats/w/players/stats/00000001-0000-0002-0000-000300000004.json"
    ADDS STC_JUMP, 7
    CKCALL _stat_save
    EQ "H saves", 0
    OPEN "H again", 1
    CUST "H the new progress", STC_JUMP, 7
    SH "H one copy as it was", "test \"$(cat build/t_stats/w/players/stats/00000001-0000-0002-0000-000300000004_corrupted_20[0-9][0-9]-[0-9][0-9]-[0-9][0-9]_[0-9][0-9]-[0-9][0-9]-[0-9][0-9].json)\" = '{\"stats\":'"

    ; H statistics_stay_unsaved_after_a_transient_read_failure
    SH "a folder there", "cd build/t_stats/w/players/stats && rm 0*4.json && mkdir 00000001-0000-0002-0000-000300000004.json"
    OPEN "H cannot be read", 0
    ADDS STC_JUMP, 3
    CUST "counts all the same", STC_JUMP, 3
    SH "H then the file is back", "cd build/t_stats/w/players/stats && rmdir 0*4.json && printf 42 > 00000001-0000-0002-0000-000300000004.json"
    CKCALL _stat_save
    EQ "H nothing to report", 0
    SH "H it stays as it is", "test \"$(cat build/t_stats/w/players/stats/00000001-0000-0002-0000-000300000004.json)\" = 42"

    ; H an_old_stats_file_named_after_the_player_moves_to_its_uuid
    SH "H named after the player", "cd build/t_stats/w/players/stats && rm 0*4.json && printf '%s' '{\"stats\":{\"minecraft:custom\":{\"minecraft:jump\":42}}}' | tee notch.json > Notch2.json"
    CSTR x0, "Notch2"
    CKCALL _stat_open
    EQ "H not with a capital letter", 0
    CSTR x0, "no/tch"
    CKCALL _stat_open
    EQ "H not with a slash", 0
    CSTR x0, "notch"
    CKCALL _stat_open
    EQ "H moved", 1
    CUST "H and read", STC_JUMP, 42
    SH "H not left behind", "cd build/t_stats/w/players/stats && test ! -e notch.json && test -f 00000001-0000-0002-0000-000300000004.json"
    SH "H another one", "cp build/t_stats/w/players/stats/00000001-0000-0002-0000-000300000004.json build/t_stats/w/players/stats/notch.json"
    CSTR x0, "notch"
    CKCALL _stat_open
    SH "H is left alone", "test -f build/t_stats/w/players/stats/notch.json"

    ; ---- per tick
    SH "a new start", "rm build/t_stats/w/players/stats/0*4.json build/t_stats/w/players/stats/notch.json"
    OPEN "nothing", 0
    MOVE 0, 0, 0, PF_GROUND, STT_ALIVE|STT_SNEAKKEY
    MOVE 0, 0, 0, PF_GROUND, STT_ALIVE|STT_ASLEEP
    MOVE 0, 0, 0, PF_GROUND, 0
    CKCALL _stat_paused
    CUST "play_time", STC_PLAY_TIME, 3
    CUST "total_world_time", STC_TOTAL_WORLD_TIME, 4
    CUST "time_since_death", STC_TIME_SINCE_DEATH, 2
    CUST "sneak_time", STC_SNEAK_TIME, 1
    CUST "time_since_rest", STC_TIME_SINCE_REST, 2
    ; ways, each once. 30, 40 is 50 to the side
    MOVE 30, 0, 40
    CUST "walk", STC_WALK_ONE_CM, 50
    MOVE 30, 0, 40, PF_GROUND|PF_SNEAK
    CUST "crouch", STC_CROUCH_ONE_CM, 50
    MOVE 30, 0, 40, PF_GROUND|PF_SNEAK|PF_SPRINT
    CUST "sprint comes first", STC_SPRINT_ONE_CM, 50
    MOVE 0, 20, 0                               ; straight up a step
    CUST "up is no way", STC_WALK_ONE_CM, 50
    MOVE 30, 0, 40, 0
    CUST "in the air", STC_FLY_ONE_CM, 50
    MOVE 25, 0, 0, 0
    CUST "25 is not enough", STC_FLY_ONE_CM, 50
    MOVE 26, 0, 0, 0
    CUST "26 is", STC_FLY_ONE_CM, 76
    MOVE 1000, 0, 0
    CUST "10 m", STC_WALK_ONE_CM, 1050
    MOVE 1001, 0, 0
    CUST "more is a teleport", STC_WALK_ONE_CM, 1050
    ADR x9, climb
    mov w10, #1
    str w10, [x9]
    MOVE 10, 12, 0, 0
    CUST "climb: only up", STC_CLIMB_ONE_CM, 12
    MOVE 10, -12, 0, PF_GROUND
    CUST "not down", STC_CLIMB_ONE_CM, 12
    CUST "nor as a walk", STC_WALK_ONE_CM, 1050
    CSTR x0, "minecraft:block"
    CSTR x1, "minecraft:water"
    bl _reg_find
    mov w19, w0
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    add x0, x0, x19, lsl #6
    ldr w0, [x0, #BK_DEFAULT]
    mov w19, w0
    ADR x9, feet
    str w19, [x9]
    MOVE 30, 5, 40, PF_GROUND                   ; before the ladder
    CUST "feet in water", STC_WALK_ON_WATER_ONE_CM, 50
    CUST "no climb", STC_CLIMB_ONE_CM, 12
    ADR x9, eyes
    str w19, [x9]
    MOVE 0, 60, 80, 0
    CUST "eyes in water: the whole way", STC_WALK_UNDER_WATER_ONE_CM, 100

    ; ---- the scoreboard follows, once
    CKCALL _sb_open
    ADR x0, _sb_me
    CSTR x1, "Steve"
    bl _strcpy
    CSTR x0, "z"
    CSTR x1, "minecraft.killed_by:minecraft.zombie"
    mov x2, #0
    mov w3, #0
    mov w4, #0
    mov x5, #0
    bl _sb_add_objective
    mov x24, x0
    CSTR x0, "r"
    CSTR x1, "minecraft.custom:minecraft.time_since_rest"
    mov x2, #0
    mov w3, #0
    mov w4, #0
    mov x5, #0
    bl _sb_add_objective
    mov x25, x0
    CSTR x0, "d"
    CSTR x1, "deathCount"
    mov x2, #0
    mov w3, #0
    mov w4, #0
    mov x5, #0
    bl _sb_add_objective
    mov x23, x0
    MOVE 0, 0, 0
    MOVE 0, 0, 0
    mov x26, x25
    SCORE "the criterion counts from now on", 2
    mov w0, w22
    CKCALL _stat_died
    SCORE "back to 0", 0
    mov x26, x24
    SCORE "killed_by", 1
    mov x26, x23
    SCORE "deathCount", 1
    CUST "deaths", STC_DEATHS, 1
    CUST "H time_since_death", STC_TIME_SINCE_DEATH, 0
    CUST "H time_since_rest", STC_TIME_SINCE_REST, 0
    VAL "killed by a zombie", SBT_KILLED_BY, w22, 1
    mov w0, #-1
    CKCALL _stat_died
    CUST "deaths without a killer", STC_DEATHS, 2
    VAL "no other killer", SBT_KILLED_BY, w22, 1
    fmov s0, #2.5
    mov w0, #STC_DAMAGE_DEALT
    CKCALL _stat_tenths
    CUST "damage in tenths", STC_DAMAGE_DEALT, 25
    movi d0, #0
    mov w0, #STC_DAMAGE_DEALT
    CKCALL _stat_tenths
    CUST "none", STC_DAMAGE_DEALT, 25

    ; ---- what the award sites call. Nothing in this world was used, dropped or opened before
    HASNT "H too little: no entry before", SBT_CUSTOM, STC_DAMAGE_TAKEN
    TENTHS "0", 0, 0
    TENTHS "minus 1", 0xbf800000, 0
    TENTHS "not a number", 0x7fc00000, 0
    TENTHS "infinite", 0x7f800000, 0
    TENTHS "the limit itself", 0x7dcccccc, 0
    HASNT "none of these makes an entry", SBT_CUSTOM, STC_DAMAGE_TAKEN
    TENTHS "0.04 adds 0", 0x3d23d70a, 0
    HAS "but makes an entry", SBT_CUSTOM, STC_DAMAGE_TAKEN
    TENTHS "0.25 adds 3", 0x3e800000, 3
    TENTHS "1.5 adds 15", 0x3fc00000, 18
    HASNT "no fall yet", SBT_CUSTOM, STC_FALL_ONE_CM
    FALL "1.99 blocks do not count", f199, 0
    HASNT "and make no entry", SBT_CUSTOM, STC_FALL_ONE_CM
    FALL "2 blocks", f200, 200
    FALL "3.456 blocks: 346 cm", f346, 546
    mov w0, #17
    CKCALL _stat_used
    VAL "used", SBT_USED, #17, 1
    mov w0, #18
    CKCALL _stat_broke
    VAL "broken", SBT_BROKEN, #18, 1
    mov w0, #19
    mov w1, #0
    CKCALL _stat_crafted
    HASNT "nothing crafted", SBT_CRAFTED, 19
    mov w0, #19
    mov w1, #4
    CKCALL _stat_crafted
    VAL "crafted", SBT_CRAFTED, #19, 4
    mov x0, #0
    mov w1, #0
    mov w2, #7
    CKCALL _stat_taken
    HASNT "an orb is not picked up", SBT_PICKED_UP, 0
    mov x0, #0
    mov w1, #20
    mov w2, #7
    CKCALL _stat_taken
    VAL "picked up", SBT_PICKED_UP, #20, 7
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    add x0, sp, #0
    CKCALL _stat_dropped
    HASNT "an empty stack is not dropped", SBT_CUSTOM, STC_DROP
    mov w9, #21
    str w9, [sp, #SK_ITEM]
    mov w9, #12
    str w9, [sp, #SK_COUNT]
    add x0, sp, #0
    CKCALL _stat_dropped
    VAL "12 dropped", SBT_DROPPED, #21, 12
    CUST "in one go", STC_DROP, 1
    OPENED crafting_table, STC_INTERACT_WITH_CRAFTING_TABLE, 1
    OPENED furnace, STC_INTERACT_WITH_FURNACE, 1
    OPENED blast_furnace, STC_INTERACT_WITH_BLAST_FURNACE, 1
    OPENED anvil, STC_INTERACT_WITH_ANVIL, 1
    OPENED damaged_anvil, STC_INTERACT_WITH_ANVIL, 2
    OPENED chest, STC_OPEN_CHEST, 1
    OPENED trapped_chest, STC_TRIGGER_TRAPPED_CHEST, 1
    OPENED ender_chest, STC_OPEN_ENDERCHEST, 1
    CUST "those two are no chests", STC_OPEN_CHEST, 1
    OPENED barrel, STC_OPEN_BARREL, 1
    OPENED red_shulker_box, STC_OPEN_SHULKER_BOX, 1
    OPENED hopper, STC_INSPECT_HOPPER, 1
    OPENED stone, STC_OPEN_CHEST, 1
    mov w0, #-1
    CKCALL _stat_opened                         ; must not crash

    CSTR x0, "stats"
    bl _t_done
    LEAVE
_access1:
    mov w1, #4                                  ; R_OK
    b _access
