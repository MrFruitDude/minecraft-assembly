; Scoreboard and teams: one store for a world of our own and for a server's. Main thread only.
; docs/PARITY-score.md has the interface for the other modules, src/inc/score.inc the records.
; Ported from reference/horizon: crates/horizon-client-core/src/scoreboard.rs (Scoreboard, criteria, team rules, pack,
; unpack), fastutil_order.rs (OpenOrder, HashSetOrder), crates/horizon-client/src/game/interface/scoreboard/mod.rs
; (criteria that follow the player, sidebar_objective), game/network/remote/scoreboard.rs and apply_packet.rs (packets),
; game/interface/names.rs (below_name_text), crates/horizon-client-render/src/hud_overlays.rs (sidebar_contents).
;
; The records sit in the tables Java keeps them in, so that listing and saving follow vanilla's order.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "score.inc"

.set NW_BUF, 0                  ; nbt.s
.set NW_LEN, 8
.set NW_SIZE, 32
.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set NV_SIZE, 48
.set NI_SIZE, 32
.set TAG_BYTE, 1
.set TAG_INT, 3
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set RB_SIZE, 32                ; netbuf.s
.set TS_SIZE, 16

.set MAXOBJ, 1024               ; MAX_OBJECTIVES
.set MAXBOARD, 64 << 20         ; MAX_SCOREBOARD_BYTES
.set NAMECAP, 98304             ; a name in a packet: 32767 characters of up to 3 bytes
.set TEXTCAP, 16384             ; a component as text
.set MAXSPAN, 512
.set OUTCAP, 65536              ; the lines of a sidebar

; OT: fastutil's Object2ObjectOpenHashMap, only its keys: records that start with RN_HASH and RN_NAME
.set OT_TAB, 0
.set OT_MASK, 8                 ; u32 slots - 1
.set OT_SIZE, 12                ; u32
.set OT_MIN, 16                 ; u32 slots at the start
.set OT_LOAD, 20                ; u32 load factor in quarters
.set OT_BYTES, 24

.zerofill __DATA,__bss,sb_tabs,OT_BYTES*3,3     ; by SBN_*
.zerofill __DATA,__bss,sb_members,OT_BYTES,3    ; MB: whose team. Its order matters to nobody
.zerofill __DATA,__bss,sb_first,8,3             ; OB*, the objectives in the order they were made
.zerofill __DATA,__bss,sb_slots,DS_N*8,3        ; OB* or 0
.zerofill __DATA,__common,_sb_held,8,3              ; bytes of objectives, teams and members
.zerofill __DATA,__bss,sb_mine,4,2              ; 1 = the board of a world of our own
.zerofill __DATA,__bss,sb_onfile,4,2            ; 1 = scoreboard.dat exists
.zerofill __DATA,__bss,sb_seen,8,3              ; _save_dat_write
.zerofill __DATA,__bss,sb_rec,24,3              ; what the player's scores were last set to: f32, i32[5]
.zerofill __DATA,__bss,sb_has,4,2               ; bit n: sb_rec[n] is set
.zerofill __DATA,__bss,sb_player,4,2            ; entity type of players
; What of it is the player's: {address, bytes}, ended by 0. serve.s lets a guest's take its place (docs/seat.txt)
.section __DATA,__const
.p2align 3
.globl _sb_seat
_sb_seat:
    .quad sb_rec, 24
    .quad sb_has, 4
    .quad _sb_me, 128
    .quad 0
.text
.zerofill __DATA,__bss,sb_locale,8,3
.globl _sb_version, _sb_me, _sb_held
.zerofill __DATA,__common,_sb_version,4,2
.zerofill __DATA,__common,_sb_me,128,3
.zerofill __DATA,__bss,sb_name1,NAMECAP,3
.zerofill __DATA,__bss,sb_name2,NAMECAP,3
.zerofill __DATA,__bss,sb_raw,TEXTCAP,3
.zerofill __DATA,__bss,sb_spans,MAXSPAN*TS_SIZE,3
.zerofill __DATA,__bss,sb_codes,TEXTCAP+MAXSPAN*24,3
.zerofill __DATA,__bss,sb_out,OUTCAP,3
.zerofill __DATA,__bss,sb_nameout,TEXTCAP,3
.zerofill __DATA,__bss,sb_lineout,TEXTCAP,3
.zerofill __DATA,__bss,sb_who,40,3

.section __TEXT,__const
.p2align 2
colors:                         ; horizon-client-core/src/text.rs COLORS
    .long 0x000000, 0x0000AA, 0x00AA00, 0x00AAAA, 0xAA0000, 0xAA00AA, 0xFFAA00, 0xAAAAAA
    .long 0x555555, 0x5555FF, 0x55FF55, 0x55FFFF, 0xFF5555, 0xFF55FF, 0xFFFF55, 0xFFFFFF
codes: .ascii "0123456789abcdef"
fmt_red:    .byte 0xc2, 0xa7, 'c', 1, 0         ; NumberFormat::sidebar_default
fmt_yellow: .byte 0xc2, 0xa7, 'e', 1, 0         ; player_list_default
fmt_plain:  .byte 1, 0                          ; StyledFormat.NO_STYLE
style_head: .byte 10, 8, 0, 4                   ; {"text": "\x01"
    .ascii "text"
    .byte 0, 1, 1
.set STYLE_HEAD, 11
.p2align 2

.macro NAMES label, list:vararg
    .section __TEXT,__const
    .p2align 3
.irp n, \list
    .section __TEXT,__cstring,cstring_literals
77: .asciz "\n"
    .section __DATA,__const
    .p2align 3
.ifndef \label
\label:
.endif
    .quad 77b
.endr
    .quad 0
    .text
.endm
NAMES color_names, black, dark_blue, dark_green, dark_aqua, dark_red, dark_purple, gold, gray, dark_gray, blue, green, aqua, red, light_purple, yellow, white
NAMES vis_names, always, never, hideForOtherTeams, hideForOwnTeam
NAMES coll_names, always, never, pushOtherTeams, pushOwnTeam
NAMES crit_names, dummy, trigger, deathCount, playerKillCount, totalKillCount, health, food, air, armor, xp, level
NAMES stat_names, mined, crafted, used, broken, picked_up, dropped, killed, killed_by, custom
NAMES slot_names, list, sidebar, below_name, sidebar.team.black, sidebar.team.dark_blue, sidebar.team.dark_green, sidebar.team.dark_aqua, sidebar.team.dark_red, sidebar.team.dark_purple, sidebar.team.gold, sidebar.team.gray, sidebar.team.dark_gray, sidebar.team.blue, sidebar.team.green, sidebar.team.aqua, sidebar.team.red, sidebar.team.light_purple, sidebar.team.yellow, sidebar.team.white
; CUSTOM_STATS
NAMES custom_names, leave_game, play_time, total_world_time, time_since_death, time_since_rest, sneak_time, walk_one_cm, crouch_one_cm, sprint_one_cm, walk_on_water_one_cm, fall_one_cm, climb_one_cm, fly_one_cm, walk_under_water_one_cm, minecart_one_cm, boat_one_cm, pig_one_cm, happy_ghast_one_cm, horse_one_cm, aviate_one_cm, swim_one_cm, strider_one_cm, nautilus_one_cm, jump, drop, damage_dealt, damage_dealt_absorbed, damage_dealt_resisted, damage_taken, damage_blocked_by_shield, damage_absorbed, damage_resisted, deaths, mob_kills, animals_bred, player_kills, fish_caught, talked_to_villager, traded_with_villager, eat_cake_slice, fill_cauldron, use_cauldron, clean_armor, clean_banner, clean_shulker_box, interact_with_brewingstand, interact_with_beacon, inspect_dropper, inspect_hopper, inspect_dispenser, play_noteblock, tune_noteblock, pot_flower, trigger_trapped_chest, open_enderchest, enchant_item, play_record, interact_with_furnace, interact_with_crafting_table, open_chest, sleep_in_bed, sleep_in_straw_bed, open_shulker_box, open_barrel, interact_with_blast_furnace, interact_with_smoker, interact_with_lectern, interact_with_campfire, interact_with_cartography_table, interact_with_loom, interact_with_stonecutter, bell_ring, raid_trigger, raid_win, interact_with_anvil, interact_with_grindstone, target_hit, interact_with_smithing_table
.globl _sb_color_names, _sb_vis_names, _sb_coll_names, _sb_crit_names, _sb_stat_names, _sb_slot_names, _sb_custom_names
.set _sb_color_names, color_names           ; cstr[] up to a 0, for commands
.set _sb_vis_names, vis_names
.set _sb_coll_names, coll_names
.set _sb_crit_names, crit_names
.set _sb_stat_names, stat_names
.set _sb_slot_names, slot_names
.set _sb_custom_names, custom_names

.macro PUSH
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.endm
.macro POP
    ldp x29, x30, [sp], #16
    ret
.endm

; _sb_index(cstr, const char *const *names) -> its place, or -1
FN _sb_index
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, #0
1:  ldr x1, [x20, w21, uxtw #3]
    cbz x1, 8f
    mov x0, x19
    bl _strcmp
    cbz w0, 9f
    add w21, w21, #1
    b 1b
8:  mov w21, #-1
9:  mov w0, w21
    LEAVE

; ---------------------------------------------------------------- memory. Lget and Lput count, for the limit

; Lget(x0 bytes) -> zeroed memory
Lget:
    PUSH
    bl _rt_alloc
    stp x0, xzr, [sp, #-16]!
    bl _malloc_size
    ADR x9, _sb_held
    ldr x10, [x9]
    add x10, x10, x0
    str x10, [x9]
    ldr x0, [sp], #16
    POP
; Lput(ptr or 0)
Lput:
    cbz x0, 1f
    PUSH
    stp x0, xzr, [sp, #-16]!
    bl _malloc_size
    ADR x9, _sb_held
    ldr x10, [x9]
    sub x10, x10, x0
    str x10, [x9]
    ldr x0, [sp], #16
    bl _rt_free
    POP
1:  ret
; Lkeep(cstr) -> a copy
Lkeep:
    ENTER
    mov x19, x0
    bl _strlen
    add x20, x0, #1
    mov x0, x20
    bl Lget
    mov x1, x19
    mov x2, x20
    bl _memcpy
    LEAVE
; Lz(x0 bytes, x1 len, x2 buf of NAMECAP) -> buf as cstr
Lz: ENTER
    mov x19, x2
    MOV32 w9, NAMECAP-1
    cmp x1, x9
    csel x20, x1, x9, lo
    mov x1, x0
    mov x0, x19
    mov x2, x20
    bl _memcpy
    strb wzr, [x19, x20]
    mov x0, x19
    LEAVE

; ---------------------------------------------------------------- names

; Lcp: the next character of the text at x0 -> w9, 0 at the end. Leaf, clobbers w10, w11
Lcp:
    ldrb w9, [x0]
    cbz w9, 9f
    add x0, x0, #1
    tbz w9, #7, 9f
    mov w12, #1                     ; bytes that follow
    cmp w9, #0xe0
    and w10, w9, #0x1f
    b.lo 1f
    mov w12, #2
    cmp w9, #0xf0
    and w10, w9, #0x0f
    b.lo 1f
    mov w12, #3
    and w10, w9, #0x07
1:  mov w9, w10
2:  ldrb w10, [x0]
    and w11, w10, #0xc0
    cmp w11, #0x80
    b.ne 8f
    add x0, x0, #1
    and w10, w10, #0x3f
    orr w9, w10, w9, lsl #6
    subs w12, w12, #1
    b.ne 2b
    ret
8:  mov w9, #0xfffd
9:  ret

; Lhash(cstr) -> w0 HashCommon.mix(String.hashCode), w1 String.hashCode. UTF-16 units count. Clobbers x9-x14
Lhash:
    stp x29, x30, [sp, #-16]!
    mov w14, #0
    mov w13, #31
1:  bl Lcp
    cbz w9, 3f
    lsr w10, w9, #16
    cbz w10, 2f
    sub w10, w9, #0x10, lsl #12
    lsr w10, w10, #10
    mov w11, #0xd800
    add w10, w10, w11
    madd w14, w14, w13, w10
    and w9, w9, #0x3ff
    mov w11, #0xdc00
    add w9, w9, w11
2:  madd w14, w14, w13, w9
    b 1b
3:  mov w1, w14
    MOV32 w9, 0x9E3779B9
    mul w0, w14, w9
    eor w0, w0, w0, lsr #16
    ldp x29, x30, [sp], #16
    ret

; Lunits(w9 character) -> w9: a number that sorts as its UTF-16 units do. Leaf, clobbers w10
Lunits:
    lsr w10, w9, #16
    cbz w10, 1f
    sub w9, w9, #0x10, lsl #12
    lsr w10, w9, #10
    and w9, w9, #0x3ff
    bfi w9, w10, #16, #10
    MOV32 w10, 0xd800dc00
    add w9, w9, w10
    ret
1:  lsl w9, w9, #16
    ret

; _sb_cmp16(a, b) -> <0, 0, >0: String.compareTo
FN _sb_cmp16
    mov w2, #0
    b 1f
; _sb_cmpi(a, b): String.CASE_INSENSITIVE_ORDER, hud_overlays.rs compare_ignore_case
FN _sb_cmpi
    mov w2, #1
1:  ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
2:  mov x0, x19
    bl Lcp
    mov x19, x0
    mov w22, w9
    mov x0, x20
    bl Lcp
    mov x20, x0
    mov w23, w9
    cmp w22, w23
    b.ne 3f
    cbnz w22, 2b
    mov w0, #0
    LEAVE
3:  cbz w22, 7f
    cbz w23, 7f
    cbz w21, 7f
    mov w0, w22
    bl Lfold
    mov w22, w0
    mov w0, w23
    bl Lfold
    mov w23, w0
    cmp w22, w23
    b.eq 2b
7:  mov w9, w22
    bl Lunits
    mov w22, w9
    mov w9, w23
    bl Lunits
    cmp w22, w9
    mov w0, #1
    cneg w0, w0, lo
    LEAVE
; Lfold(w0 character) -> w0 lower case of its upper case. Java compares units, so a pair stays as it is
Lfold:
    cmp w0, #0x80
    b.hs 1f
    sub w9, w0, #'A'
    cmp w9, #26
    add w9, w0, #32
    csel w0, w9, w0, lo
    ret
1:  lsr w9, w0, #16
    cbz w9, 2f
    ret
2:  ENTER
    mov w19, w0
    ADR x20, sb_locale
    ldr x21, [x20]
    cbnz x21, 3f
    mov w0, #2                      ; LC_CTYPE_MASK
    CSTR x1, "UTF-8"
    mov x2, #0
    bl _newlocale
    mov x21, x0
    str x0, [x20]
3:  mov w0, w19
    mov x1, x21
    bl _towupper_l
    mov x1, x21
    bl _towlower_l
    LEAVE

; ---------------------------------------------------------------- fastutil's table

; Lslots(w0 expected, w1 load) -> w0: HashCommon.arraySize
Lslots:
    lsl w0, w0, #2
    add w0, w0, w1
    sub w0, w0, #1
    udiv w0, w0, w1                 ; rounded up
    mov w9, #2
    cmp w0, w9
    csel w0, w0, w9, hi
    sub w0, w0, #1
    clz w9, w0
    mov w10, #32
    sub w9, w10, w9
    mov w10, #1
    lsl w0, w10, w9
    ret
; Lfill(w0 slots, w1 load) -> w0: HashCommon.maxFill
Lfill:
    madd w9, w0, w1, wzr
    add w9, w9, #3
    lsr w9, w9, #2
    sub w0, w0, #1
    cmp w9, w0
    csel w0, w9, w0, lo
    ret

; Lot_init(OT*, w1 load)
Lot_init:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w0, #16
    bl Lslots
    sub w9, w0, #1
    stp w9, wzr, [x19, #OT_MASK]
    stp w0, w20, [x19, #OT_MIN]
    ubfiz x0, x0, #3, #32
    bl _rt_alloc
    str x0, [x19, #OT_TAB]
    LEAVE

; Lot_find(OT*, cstr) -> record or 0, w1 the name's mixed hash, w2 its hashCode
Lot_find:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, x1
    bl Lhash
    mov w21, w0
    mov w25, w1
    ldr x22, [x19, #OT_TAB]
    ldr w23, [x19, #OT_MASK]
    and w24, w21, w23
1:  ldr x26, [x22, w24, uxtw #3]
    cbz x26, 9f
    ldr w9, [x26, #RN_HASH]
    cmp w9, w21
    b.ne 2f
    ldr x0, [x26, #RN_NAME]
    mov x1, x20
    bl _strcmp
    cbz w0, 9f
2:  add w24, w24, #1
    and w24, w24, w23
    b 1b
9:  mov x0, x26
    mov w1, w21
    mov w2, w25
    LEAVE

; Lplace: record x11 into the table x9, mask w10. Leaf, clobbers w12, x13
Lplace:
    ldr w12, [x11, #RN_HASH]
1:  and w12, w12, w10
    ldr x13, [x9, w12, uxtw #3]
    cbz x13, 2f
    add w12, w12, #1
    b 1b
2:  str x11, [x9, w12, uxtw #3]
    ret

; Lot_add(OT*, record that is not in it)
Lot_add:
    ENTER
    mov x19, x0
    mov x11, x1
    ldr x9, [x19, #OT_TAB]
    ldr w10, [x19, #OT_MASK]
    bl Lplace
    ldr w20, [x19, #OT_SIZE]
    add w9, w20, #1
    str w9, [x19, #OT_SIZE]
    ldr w0, [x19, #OT_MASK]
    add w0, w0, #1
    ldr w1, [x19, #OT_LOAD]
    bl Lfill
    cmp w20, w0
    b.lo 1f
    add w0, w20, #2
    ldr w1, [x19, #OT_LOAD]
    bl Lslots
    mov w1, w0
    mov x0, x19
    bl Lrehash
1:  LEAVE

; Lrehash(OT*, w1 slots): from the last slot down
Lrehash:
    ENTER
    mov x19, x0
    mov w20, w1
    ubfiz x0, x1, #3, #32
    bl _rt_alloc
    mov x21, x0
    ldr x22, [x19, #OT_TAB]
    ldr w23, [x19, #OT_MASK]
    add w23, w23, #1
    mov x9, x21
    sub w10, w20, #1
1:  subs w23, w23, #1
    b.lo 2f
    ldr x11, [x22, w23, uxtw #3]
    cbz x11, 1b
    bl Lplace
    b 1b
2:  mov x0, x22
    bl _rt_free
    str x21, [x19, #OT_TAB]
    sub w9, w20, #1
    str w9, [x19, #OT_MASK]
    LEAVE

; Lot_del(OT*, record that is in it): what follows it moves back
Lot_del:
    ENTER
    mov x19, x0
    ldr x9, [x19, #OT_TAB]
    ldr w10, [x19, #OT_MASK]
    ldr w11, [x1, #RN_HASH]
1:  and w11, w11, w10               ; w11 = last, the hole
    ldr x12, [x9, w11, uxtw #3]
    cmp x12, x1
    b.eq 2f
    add w11, w11, #1
    b 1b
2:  mov w12, w11                    ; w12 = pos
3:  add w12, w12, #1
    and w12, w12, w10
    ldr x13, [x9, w12, uxtw #3]
    cbz x13, 6f
    ldr w14, [x13, #RN_HASH]
    and w14, w14, w10               ; where it wants to be
    cmp w11, w14
    cset w15, hs
    cmp w14, w12
    cset w16, hi
    orr w17, w15, w16
    and w15, w15, w16
    cmp w11, w12
    csel w15, w17, w15, ls
    cbz w15, 3b
    str x13, [x9, w11, uxtw #3]
    mov w11, w12
    b 3b
6:  str xzr, [x9, w11, uxtw #3]
    ldr w20, [x19, #OT_SIZE]
    sub w20, w20, #1
    str w20, [x19, #OT_SIZE]
    add w21, w10, #1                ; slots
    ldr w9, [x19, #OT_MIN]
    cmp w21, w9
    b.ls 9f
    cmp w21, #16
    b.ls 9f
    mov w0, w21
    ldr w1, [x19, #OT_LOAD]
    bl Lfill
    cmp w20, w0, lsr #2
    b.hs 9f
    mov x0, x19
    lsr w1, w21, #1
    bl Lrehash
9:  LEAVE

; _sb_next(w0 SBN_* which, w1 SBN_LIST or SBN_STREAM, u32 *pos) -> OB*, HO* or TM*, 0 at the end. pos is 0 at first.
; Nothing may be added or removed in between. Leaf
FN _sb_next
    ADR x9, sb_tabs
    mov w10, #OT_BYTES
    umaddl x9, w0, w10, x9
    ldr x10, [x9, #OT_TAB]
    ldr w11, [x9, #OT_MASK]
    ldr w12, [x2]
1:  cmp w12, w11
    b.hi 8f
    sub w13, w11, w12
    cmp w1, #0
    csel w13, w13, w12, eq
    add w12, w12, #1
    ldr x0, [x10, w13, uxtw #3]
    cbz x0, 1b
    str w12, [x2]
    ret
8:  mov x0, #0
    ret

; ---------------------------------------------------------------- components

; Lcodes(x0 tag as in a packet, x1 len) -> sb_codes: the component as text with codes for its styles. A color that is
; none of the 16 becomes the nearest
Lcodes:
    ENTER RB_SIZE+NV_SIZE
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nb_init
    mov x19, #0                     ; bytes
    mov w20, #0                     ; spans
    mov x0, sp
    add x1, sp, #RB_SIZE
    bl _nb_nbt_trusted
    cbz w0, 1f
    ADR x0, sb_raw
    mov x1, #TEXTCAP
    add x2, sp, #RB_SIZE
    ADR x3, sb_spans
    mov w4, #MAXSPAN
    bl _nb_text
    mov x19, x0
    mov w20, w1
1:  ADR x22, sb_codes               ; write here
    ADR x23, sb_spans
    ADR x24, sb_raw
    mov x25, #0                     ; read there
2:  cbz w20, 8f
    ldp w10, w11, [x23]             ; start, length
    ldp w12, w13, [x23, #8]         ; color, flags
    add x23, x23, #TS_SIZE
    sub w20, w20, #1
    cmp x10, x25
    b.lo 2b
    add x11, x10, x11
    cmp x11, x19
    b.hi 8f
    bl 7f
    cmn w12, #1                     ; plain text has a span as well
    ccmp w13, #0, #0, eq
    b.eq 5f
    cmn w12, #1
    b.eq 3f
    mov w0, w12
    bl Lnearest
    ADR x14, codes
    ldrb w9, [x14, w0, uxtw]
    bl 6f
3:
.irp c, 'l', 'o', 'n', 'm', 'k'     ; bold, italic, underlined, strikethrough, obfuscated
    tbz w13, #0, 31f
    mov w9, #\c
    bl 6f
31: lsr w13, w13, #1
.endr
    mov x10, x11
    bl 7f
    mov w9, #'r'
    bl 6f
    b 2b
5:  mov x10, x11
    bl 7f
    b 2b
6:  mov w16, #0xa7c2                ; w9: a code
    strh w16, [x22], #2
    strb w9, [x22], #1
    ret
7:  cmp x25, x10                    ; the text up to x10
    b.hs 71f
    ldrb w16, [x24, x25]
    strb w16, [x22], #1
    add x25, x25, #1
    b 7b
71: ret
8:  mov x10, x19
    bl 7b
    strb wzr, [x22]
    LEAVE
; Lnearest(w0 RGB) -> w0 0..15. Leaf, clobbers x2-x4, x9, x14-x17
Lnearest:
    ADR x14, colors
    mov w15, #0
    mov w16, #-1
    mov w17, #0
1:  ldr w2, [x14, w15, uxtw #2]
    mov w9, #0
.irp lo, 0, 8, 16
    ubfx w3, w2, #\lo, #8
    ubfx w4, w0, #\lo, #8
    sub w3, w3, w4
    madd w9, w3, w3, w9
.endr
    cmp w9, w16
    csel w16, w9, w16, lo
    csel w17, w15, w17, lo
    add w15, w15, #1
    cmp w15, #16
    b.lo 1b
    mov w0, w17
    ret

; _sb_comp(x0 tag as in a packet: type byte and payload, x1 len, w2 CTK_*) -> CT*, for a field of a record or _sb_comp_free.
; CTK_BLANK reads nothing; CTK_STYLED takes the style as a compound
FN _sb_comp
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    ADR x22, sb_codes
    cbz w21, 3f
    cmp w21, #CTK_STYLED
    b.eq 1f
    bl Lcodes
    b 4f
1:  cmp x20, #2
    b.lo 2f
    ldrb w9, [x19]
    cmp w9, #TAG_COMPOUND
    b.ne 2f
    add x0, x20, #STYLE_HEAD
    bl _rt_alloc
    mov x23, x0
    ADR x1, style_head
    mov x2, #STYLE_HEAD
    bl _memcpy
    add x0, x23, #STYLE_HEAD
    add x1, x19, #1
    sub x2, x20, #1
    bl _memcpy
    mov x0, x23
    add x1, x20, #STYLE_HEAD-1
    bl Lcodes
    mov x0, x23
    bl _rt_free
    b 4f
2:  mov w9, #1                      ; no style
    strh w9, [x22]
    b 4f
3:  mov x20, #0
    strb wzr, [x22]
4:  mov x0, x22
    bl _strlen
    mov x23, x0
    add x0, x0, x20
    add x0, x0, #CT_DATA+1
    bl Lget
    mov x24, x0
    stp w20, w21, [x24, #CT_LEN]
    add x0, x24, #CT_DATA
    mov x1, x19
    mov x2, x20
    bl _memcpy
    add x0, x24, #CT_DATA
    add x0, x0, x20
    str x0, [x24, #CT_TEXT]
    mov x1, x22
    add x2, x23, #1
    bl _memcpy
    mov x0, x24
    LEAVE
; _sb_comp_free(CT* or 0)
FN _sb_comp_free
    b Lput

; _sb_literal(cstr) -> CT*: a component that is only this text
FN _sb_literal
    ENTER
    mov x19, x0
    bl _strlen
    mov x20, x0
    add x0, x0, x0, lsr #1          ; four bytes may become six
    add x0, x0, #8
    bl _rt_alloc
    mov x21, x0
    mov w9, #TAG_STRING
    strb w9, [x21]
    mov x1, x19
    add x0, x21, #3
    add x2, x20, x20, lsr #1
    add x2, x2, #4
    bl _nbt_mutf8
    cmp x0, #0
    csel x0, x0, xzr, gt
    mov w9, #65535
    cmp x0, x9
    csel x0, x0, xzr, ls
    rev16 w9, w0
    strh w9, [x21, #1]
    add x1, x0, #3
    mov x0, x21
    mov w2, #CTK_TEXT
    bl _sb_comp
    mov x19, x0
    mov x0, x21
    bl _rt_free
    mov x0, x19
    LEAVE

; Lswap(CT **field, CT* or 0): the old one goes
Lswap:
    ldr x9, [x0]
    str x1, [x0]
    mov x0, x9
    b Lput

; Lplain(const CT*) -> x0 payload of the string (u16 length, text), x1 its bytes, when the component is only a text:
; canonical_component makes {"text": "x"} the string "x". Otherwise x0 = 0. Leaf
Lplain:
    ldr w9, [x0, #CT_LEN]
    ldrb w10, [x0, #CT_DATA]
    add x0, x0, #CT_DATA
    cmp w10, #TAG_STRING
    b.eq 1f
    cmp w10, #TAG_COMPOUND
    b.ne 8f
    cmp w9, #11
    b.lo 8f
    ldr w10, [x0, #1]
    MOV32 w11, 0x74040008           ; 8, 0, 4, 't'
    cmp w10, w11
    b.ne 8f
    ldr w10, [x0, #4]
    MOV32 w11, 0x74786574           ; "text"
    cmp w10, w11
    b.ne 8f
    ldrh w10, [x0, #8]
    rev16 w10, w10
    add w10, w10, #11
    cmp w9, w10
    b.ne 8f
    add x0, x0, #8
    sub w1, w9, #9
    ret
1:  add x0, x0, #1
    sub w1, w9, #1
    ret
8:  mov x0, #0
    ret

; ---------------------------------------------------------------- criteria

; Lident(x0 text, x1 its end, x2 out): Identifier.bySeparator with '.': "ns:path" -> w0 1, or 0 for characters an
; identifier cannot hold
Lident:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x0
1:  cmp x22, x20
    b.hs 2f                         ; no separator
    ldrb w9, [x22]
    cmp w9, #'.'
    b.eq 3f
    add x22, x22, #1
    b 1b
2:  mov x22, x19
    b 4f
3:  cmp x22, x19
    b.ne 5f
    add x22, x22, #1                ; it stands first: no namespace
4:  CSTR x1, "minecraft:"
    mov x0, x21
    bl _strcpy
    add x21, x21, #10
    b 6f
5:  mov w23, #0                     ; the namespace
51: cmp x19, x22
    b.hs 52f
    ldrb w9, [x19], #1
    bl 8f
    cbz w10, 9f
    strb w9, [x21], #1
    b 51b
52: mov w9, #':'
    strb w9, [x21], #1
    add x22, x22, #1
6:  mov w23, #1                     ; the path takes a '/' as well
61: cmp x22, x20
    b.hs 62f
    ldrb w9, [x22], #1
    bl 8f
    cbz w10, 9f
    strb w9, [x21], #1
    b 61b
62: strb wzr, [x21]
    mov w0, #1
    LEAVE
8:  sub w10, w9, #'a'               ; w9 fits -> w10
    cmp w10, #26
    b.lo 81f
    sub w10, w9, #'0'
    cmp w10, #10
    b.lo 81f
    cmp w9, #'_'
    b.eq 81f
    sub w10, w9, #'-'               ; '-' and '.' are neighbours
    cmp w10, #2
    b.lo 81f
    cmp w9, #'/'
    cset w10, eq
    and w10, w10, w23
    ret
81: mov w10, #1
    ret
9:  mov w0, #0
    LEAVE

; _sb_criterion(cstr, char *canonical or 0) -> w0 CK_*, w1 what it counts; w0 CK_NONE when there is no such criterion and
; -2 where vanilla throws on an invalid identifier. ObjectiveCriteria.byName. canonical holds strlen + 32 bytes
.set CR_TY, 0
FN _sb_criterion
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov x28, #0
    ADR x1, crit_names
    bl _sb_index
    mov w21, w0
    mov w22, #0
    tbz w0, #31, 7f
    ; teamkill.<color>, killedByTeam.<color>
.irp n, 11, 12
    mov x0, x19
.if \n == 11
    CSTR x1, "teamkill."
    mov x2, #9
.else
    CSTR x1, "killedByTeam."
    mov x2, #13
.endif
    mov x23, x2
    bl _strncmp
    cbnz w0, 1f
    add x0, x19, x23
    ADR x1, color_names
    bl _sb_index
    mov w22, w0
    mov w21, #\n
    tbz w0, #31, 7f
1:
.endr
    mov x0, x19
    mov w1, #':'
    bl _strchr
    mov w21, #CK_NONE
    cbz x0, 9f
    mov x23, x0
    mov x0, x19
    bl _strlen
    mov x24, x0
    lsl x0, x0, #1
    add x0, x0, #64
    bl _rt_alloc
    mov x28, x0                     ; the type
    add x25, x28, #32
    add x25, x25, x24               ; the key
    mov x0, x19
    mov x1, x23
    mov x2, x28
    bl Lident
    mov w21, #-2
    cbz w0, 9f
    mov x0, x28
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    mov w21, #CK_NONE
    cbnz w0, 9f
    add x0, x28, #10
    ADR x1, stat_names
    bl _sb_index
    tbnz w0, #31, 9f
    mov w26, w0
    add x0, x23, #1
    add x1, x19, x24
    mov x2, x25
    bl Lident
    mov w21, #-2
    cbz w0, 9f
    mov x0, x25
    cbz w26, 3f
    cmp w26, #SBT_CUSTOM
    b.eq 4f
    cmp w26, #SBT_KILLED
    b.hs 2f
    bl _item_find
    b 5f
2:  bl _ent_find
    b 5f
3:  bl _blk_find
    b 5f
4:  CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    mov w9, w0
    mov w0, #-1
    cbnz w9, 5f
    add x0, x25, #10
    ADR x1, custom_names
    bl _sb_index
5:  mov w21, #CK_NONE
    tbnz w0, #31, 9f
    mov w22, w0
    add w21, w26, #CK_STAT
    cbz x20, 9f
    mov x0, x25                     ; Stat.buildName
    mov w1, #':'
    bl _strchr
    mov w9, #'.'
    strb w9, [x0]
    ADR x9, stat_names
    ldr x9, [x9, w26, uxtw #3]
    stp x9, x25, [sp]
    mov x0, x20
    add x1, x24, #32
    CSTR x2, "minecraft.%s:%s"
    bl _snprintf
    b 9f
7:  cbz x20, 9f
    mov x0, x20
    mov x1, x19
    bl _strcpy
9:  mov x0, x28
    bl _rt_free
    mov w0, w21
    mov w1, w22
    LEAVE

; _sb_custom(cstr such as "jump") -> the number _sb_stat takes for a custom statistic, or -1
FN _sb_custom
    ADR x1, custom_names
    b _sb_index

; ---------------------------------------------------------------- objectives

; _sb_touch(): something a drawing shows has changed. Leaf
FN _sb_touch
Lt: ADR x9, _sb_version
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret

; _sb_objective(cstr) -> OB* or 0
FN _sb_objective
    mov x1, x0
    ADR x0, sb_tabs
    b Lot_find
; _sb_team(cstr) -> TM* or 0
FN _sb_team
    mov x1, x0
    ADR x0, sb_tabs+2*OT_BYTES
    b Lot_find

; _sb_add_objective(cstr name, cstr criterion, CT *title or 0 = the name, w3 hearts, w4 auto update, CT *format or 0)
; -> OB*, or 0 when the name is taken: then the texts still belong to the caller
FN _sb_add_objective
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    mov w23, w4
    mov x24, x5
    bl _sb_objective
    mov x25, #0
    cbnz x0, 9f
    mov w26, w1
    mov x0, #OB_SIZE
    bl Lget
    mov x25, x0
    str w26, [x25, #RN_HASH]
    mov x0, x19
    bl Lkeep
    str x0, [x25, #OB_NAME]
    mov x0, x20
    bl Lkeep
    str x0, [x25, #OB_CRIT]
    cbnz x21, 1f
    mov x0, x19
    bl _sb_literal
    mov x21, x0
1:  stp x21, x24, [x25, #OB_TITLE]
    stp w22, w23, [x25, #OB_RENDER]

    ; what counts it. Statistics are looked for by their canonical name only
    mov x0, x20
    bl _strlen
    add x0, x0, #32
    bl _rt_alloc
    mov x26, x0
    mov x1, x0
    mov x0, x20
    bl _sb_criterion
    cmp w0, #CK_NONE
    csinv w0, w0, wzr, ge
    stp w0, w1, [x25, #OB_KIND]
    mov x0, x20
    mov x1, x26
    bl _strcmp
    cbz w0, 2f
    mov w9, #CK_NONE
    str w9, [x25, #OB_KIND]
2:  mov x0, x26
    bl _rt_free

    ADR x9, sb_first                ; it goes last
3:  ldr x10, [x9]
    cbz x10, 4f
    add x9, x10, #OB_NEXT
    b 3b
4:  str x25, [x9]
    ADR x0, sb_tabs
    mov x1, x25
    bl Lot_add
    bl Lt
9:  mov x0, x25
    LEAVE

; _sb_del_objective(OB*): with its scores, and out of the slots. Holders stay, even without a score
FN _sb_del_objective
    ENTER 16
    mov x19, x0
    str wzr, [sp]
1:  mov w0, #SBN_HOLDERS
    mov w1, #0
    mov x2, sp
    bl _sb_next
    cbz x0, 2f
    mov x1, x19
    bl Ldrop
    b 1b
2:  ADR x9, sb_slots
    mov w10, #DS_N
3:  ldr x11, [x9]
    cmp x11, x19
    csel x11, xzr, x11, eq
    str x11, [x9], #8
    subs w10, w10, #1
    b.ne 3b
    ADR x9, sb_first
4:  ldr x10, [x9]
    cmp x10, x19
    b.eq 5f
    add x9, x10, #OB_NEXT
    b 4b
5:  ldr x10, [x19, #OB_NEXT]
    str x10, [x9]
    ADR x0, sb_tabs
    mov x1, x19
    bl Lot_del
    ldr x0, [x19, #OB_NAME]
    bl Lput
    ldr x0, [x19, #OB_CRIT]
    bl Lput
    ldr x0, [x19, #OB_TITLE]
    bl Lput
    ldr x0, [x19, #OB_FORMAT]
    bl Lput
    mov x0, x19
    bl Lput
    bl Lt
    LEAVE

; _sb_display(w0 DS_*, OB* or 0): what the slot shows
FN _sb_display
    cmp w0, #DS_N
    b.hs 1f
    ADR x9, sb_slots
    str x1, [x9, w0, uxtw #3]
    b Lt
1:  ret
; _sb_shown(w0 DS_*) -> OB* or 0
FN _sb_shown
    ADR x9, sb_slots
    ldr x0, [x9, w0, uxtw #3]
    ret

; ---------------------------------------------------------------- scores

; _sb_holder(cstr who) -> HO* or 0
FN _sb_holder
    mov x1, x0
    ADR x0, sb_tabs+OT_BYTES
    b Lot_find

; _sb_score(cstr who, OB*) -> SC* or 0
FN _sb_score
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    bl _sb_holder
    ldr x1, [sp, #16]
    ldp x29, x30, [sp], #32
    cbz x0, 9f
Lof: ldr x0, [x0, #HO_SCORES]        ; (HO*, OB*) -> SC* or 0
1:  cbz x0, 9f
    ldr x9, [x0, #SC_OBJ]
    cmp x9, x1
    b.eq 9f
    ldr x0, [x0]
    b 1b
9:  ret

; _sb_score_new(cstr who, OB*) -> SC*: getOrCreatePlayerScore. A new one is 0 and locked
FN _sb_score_new
    ENTER
    mov x19, x0
    mov x20, x1
    bl _sb_holder
    mov x21, x0
    cbnz x0, 1f
    mov w22, w1
    mov x0, x19
    bl _strlen
    mov x23, x0
    add x0, x0, #HO_TEXT+1
    bl _rt_alloc
    mov x21, x0
    str w22, [x21, #RN_HASH]
    add x0, x21, #HO_TEXT
    str x0, [x21, #HO_WHO]
    mov x1, x19
    add x2, x23, #1
    bl _memcpy
    ADR x0, sb_tabs+OT_BYTES
    mov x1, x21
    bl Lot_add
1:  mov x0, x21
    mov x1, x20
    bl Lof
    cbnz x0, 9f
    mov x0, #SC_SIZE
    bl _rt_alloc
    ldr x9, [x21, #HO_SCORES]
    stp x9, x20, [x0]
    str x0, [x21, #HO_SCORES]
    mov w9, #1
    str w9, [x0, #SC_LOCKED]
    mov x19, x0
    bl Lt
    mov x0, x19
9:  LEAVE

; Ldrop(HO*, OB*): that score goes, its holder stays
Ldrop:
    ENTER
    add x19, x0, #HO_SCORES
1:  ldr x20, [x19]
    cbz x20, 9f
    ldr x9, [x20, #SC_OBJ]
    cmp x9, x1
    b.eq 2f
    mov x19, x20
    b 1b
2:  ldr x9, [x20]
    str x9, [x19]
    ldr x0, [x20, #SC_DISPLAY]
    bl Lput
    ldr x0, [x20, #SC_FORMAT]
    bl Lput
    mov x0, x20
    bl _rt_free
9:  LEAVE

; _sb_unscore(cstr who, OB* or 0 = all): resetSinglePlayerScore, resetAllPlayerScores. A holder without scores is
; forgotten
FN _sb_unscore
    ENTER
    mov x20, x1
    bl _sb_holder
    cbz x0, 9f
    mov x19, x0
    cbz x20, 1f
    mov x1, x20
    bl Ldrop
    b 2f
1:  ldr x9, [x19, #HO_SCORES]
    cbz x9, 2f
    ldr x1, [x9, #SC_OBJ]
    mov x0, x19
    bl Ldrop
    b 1b
2:  bl Lt
    ldr x9, [x19, #HO_SCORES]
    cbnz x9, 9f
    ADR x0, sb_tabs+OT_BYTES
    mov x1, x19
    bl Lot_del
    mov x0, x19
    bl _rt_free
9:  LEAVE

; _sb_set(cstr who, OB*, w2 value, w3 1 = who is the player): ScoreAccess.set. An objective that updates its display
; copies the player's display name to the score. -> SC*
FN _sb_set
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    bl _sb_score_new
    mov x23, x0
    ldr w9, [x23, #SC_VALUE]
    str w21, [x23, #SC_VALUE]
    cmp w9, w21
    b.eq 1f
    bl Lt
1:  ldr w9, [x20, #OB_AUTO]
    cbz w9, 9f
    cbz w22, 9f
    mov x0, x19
    bl _sb_display_name
    mov x24, x0
    ldr x9, [x23, #SC_DISPLAY]
    cbz x9, 2f
    ldr w2, [x9, #CT_LEN]
    ldr w10, [x24, #CT_LEN]
    cmp w2, w10
    b.ne 2f
    add x0, x9, #CT_DATA
    add x1, x24, #CT_DATA
    bl _memcmp
    cbnz w0, 2f
    mov x0, x24                     ; it has that one
    bl Lput
    b 9f
2:  add x0, x23, #SC_DISPLAY
    mov x1, x24
    bl Lswap
    bl Lt
9:  mov x0, x23
    LEAVE

; _sb_display_name(cstr who) -> CT*, the caller's: Player.getDisplayName, Team::formatted_name_comp: the name, with a
; team {"text": "", "extra": [prefix, name, suffix], "color": color}
FN _sb_display_name
    ENTER NW_SIZE+32                ; NW, then CT*[3]
    mov x19, x0
    bl _sb_team_of
    mov x20, x0
    mov x0, x19
    bl _sb_literal
    cbz x20, 9f
    mov x21, x0
    ldp x9, x10, [x20, #TM_PREFIX]
    stp x9, x21, [sp, #NW_SIZE]
    str x10, [sp, #NW_SIZE+16]
    mov w22, #TAG_STRING            ; a list has one type: texts, or else compounds, with {"": x} for what is none
    ldrb w9, [x9, #CT_DATA]
    ldrb w10, [x10, #CT_DATA]
    cmp w9, #TAG_STRING
    ccmp w10, #TAG_STRING, #0, eq
    mov w9, #TAG_COMPOUND
    csel w22, w22, w9, eq
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, "\n"                   ; TAG_Compound
    mov x2, #1
    bl _nbtw_raw
    mov x0, sp
    CSTR x1, "text"
    CSTR x2, ""
    bl _nbtw_string
    mov x0, sp
    CSTR x1, "extra"
    mov w2, w22
    mov w3, #3
    bl _nbtw_list
    add x23, sp, #NW_SIZE
    mov w24, #3
1:  ldr x25, [x23], #8
    ldrb w9, [x25, #CT_DATA]
    cmp w9, w22
    cset w26, ne
    cbz w26, 2f
    mov x0, sp                      ; the type and an empty name
    add x1, x25, #CT_DATA
    mov x2, #1
    bl _nbtw_raw
    mov x0, sp
    ADR x1, zeros
    mov x2, #2
    bl _nbtw_raw
2:  mov x0, sp
    add x1, x25, #CT_DATA+1
    ldr w2, [x25, #CT_LEN]
    subs x2, x2, #1
    b.ls 3f
    bl _nbtw_raw
3:  cbz w26, 4f
    mov x0, sp
    bl _nbtw_end
4:  subs w24, w24, #1
    b.ne 1b
    ldr w9, [x20, #TM_COLOR]
    tbnz w9, #31, 5f
    ADR x10, color_names
    ldr x2, [x10, w9, uxtw #3]
    mov x0, sp
    CSTR x1, "color"
    bl _nbtw_string
5:  mov x0, sp
    bl _nbtw_end
    mov x0, x21
    bl Lput
    ldp x0, x1, [sp]
    mov w2, #CTK_TEXT
    bl _sb_comp
    mov x21, x0
    mov x0, sp
    bl _nbtw_free
    mov x0, x21
9:  LEAVE
.section __TEXT,__const
zeros: .long 0
.text
.p2align 2

; ---------------------------------------------------------------- teams

; _sb_add_team(cstr) -> TM*, the one that is there or a new one
FN _sb_add_team
    ENTER
    mov x19, x0
    bl _sb_team
    cbnz x0, 9f
    mov w20, w1
    mov x0, #TM_SIZE
    bl Lget
    mov x21, x0
    str w20, [x21, #RN_HASH]
    mov w9, #-1
    mov w10, #TMO_FRIENDLYFIRE | TMO_SEEINVISIBLE
    stp w9, w10, [x21, #TM_COLOR]
    mov x0, x19
    bl Lkeep
    str x0, [x21, #TM_NAME]
    mov x0, x19
    bl _sb_literal
    str x0, [x21, #TM_TITLE]
    CSTR x0, ""
    bl _sb_literal
    str x0, [x21, #TM_PREFIX]
    CSTR x0, ""
    bl _sb_literal
    str x0, [x21, #TM_SUFFIX]
    ADR x0, sb_tabs+2*OT_BYTES
    mov x1, x21
    bl Lot_add
    bl Lt
    mov x0, x21
9:  LEAVE

; _sb_del_team(TM*): its members are in none then
FN _sb_del_team
    ENTER
    mov x19, x0
1:  mov x0, x19
    mov x1, #0
    bl _sb_member
    cbz x0, 2f
    bl Lquit
    b 1b
2:  ADR x0, sb_tabs+2*OT_BYTES
    mov x1, x19
    bl Lot_del
    ldr x0, [x19, #TM_TAB]
    bl Lput
    ldr x0, [x19, #TM_NAME]
    bl Lput
    ldr x0, [x19, #TM_TITLE]
    bl Lput
    ldr x0, [x19, #TM_PREFIX]
    bl Lput
    ldr x0, [x19, #TM_SUFFIX]
    bl Lput
    mov x0, x19
    bl Lput
    bl Lt
    LEAVE

; Lbucket(TM*, w1 hashCode) -> x9 the link to its bucket's first member. Leaf, clobbers x10, x11
Lbucket:
    eor w10, w1, w1, lsr #16        ; HashMap.hash
    ldr w11, [x0, #TM_NTAB]
    sub w11, w11, #1
    and w10, w10, w11
    ldr x9, [x0, #TM_TAB]
    add x9, x9, w10, uxtw #3
    ret

; _sb_member(TM*, MB* or 0) -> the member after that one, or the first; 0 at the end. In the order of a HashSet
FN _sb_member
    PUSH
    ldr x13, [x0, #TM_TAB]
    ldr w14, [x0, #TM_NTAB]
    add x14, x13, w14, uxtw #3
    cbz x1, 1f
    mov x12, x1
    ldr w1, [x12, #MB_JHASH]
    bl Lbucket
    add x13, x9, #8
    ldr x0, [x12, #MB_NEXT]
    cbnz x0, 9f
1:  cmp x13, x14
    b.hs 8f
    ldr x0, [x13], #8
    cbz x0, 1b
9:  POP
8:  mov x0, #0
    POP

; Lgrow(TM*): HashMap.resize: twice the buckets, each one split in order
Lgrow:
    ENTER
    mov x19, x0
    ldr x20, [x19, #TM_TAB]
    ldr w21, [x19, #TM_NTAB]
    lsl w22, w21, #1
    ubfiz x0, x22, #3, #32
    bl Lget
    str x0, [x19, #TM_TAB]
    str w22, [x19, #TM_NTAB]
    mov x23, x20
1:  ldr x24, [x23], #8
2:  cbz x24, 3f
    ldr x25, [x24, #MB_NEXT]
    mov x0, x19
    mov x1, x24
    bl Lappend
    mov x24, x25
    b 2b
3:  subs w21, w21, #1
    b.ne 1b
    mov x0, x20
    bl Lput
    LEAVE
; Lappend(TM*, MB*) -> w0 members of its bucket now
Lappend:
    PUSH
    mov x12, x1
    ldr w1, [x12, #MB_JHASH]
    bl Lbucket
    mov w0, #1
1:  ldr x10, [x9]
    cbz x10, 2f
    add x9, x10, #MB_NEXT
    add w0, w0, #1
    b 1b
2:  str x12, [x9]
    str xzr, [x12, #MB_NEXT]
    POP

; _sb_join(cstr who, TM*): addPlayerToTeam: leaves the old one first, even when it is the same
FN _sb_join
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x0, sb_members
    mov x1, x19
    bl Lot_find
    mov w21, w1
    mov w22, w2
    mov x23, #0
    cbz x0, 1f
    bl Lquit
1:  mov x0, x19
    bl _strlen
    mov x24, x0
    add x0, x0, #MB_TEXT+1
    bl Lget
    mov x23, x0
    stp w21, w22, [x23]
    add x0, x23, #MB_TEXT
    stp x0, x20, [x23, #MB_WHO]
    mov x1, x19
    add x2, x24, #1
    bl _memcpy
    ADR x0, sb_members
    mov x1, x23
    bl Lot_add
    ldr x9, [x20, #TM_TAB]
    cbnz x9, 2f
    mov x0, #16*8                   ; HashMap.resize on the first put
    bl Lget
    str x0, [x20, #TM_TAB]
    mov w9, #16
    str w9, [x20, #TM_NTAB]
2:  mov x0, x20
    mov x1, x23
    bl Lappend
    ldr w9, [x20, #TM_N]
    add w9, w9, #1
    str w9, [x20, #TM_N]
    cmp w0, #9                      ; HashMap.treeifyBin: a small table grows instead
    b.lo 3f
    ldr w9, [x20, #TM_NTAB]
    cmp w9, #64
    b.hs 3f
    mov x0, x20
    bl Lgrow
3:  ldp w10, w9, [x20, #TM_NTAB]    ; more than three quarters full
    add w10, w10, w10, lsl #1
    cmp w9, w10, lsr #2
    b.ls 4f
    mov x0, x20
    bl Lgrow
4:  bl Lt
    LEAVE

; Lquit(MB*): out of its team and gone
Lquit:
    ENTER
    mov x19, x0
    ldr x20, [x19, #MB_TEAM]
    mov x0, x20
    ldr w1, [x19, #MB_JHASH]
    bl Lbucket
1:  ldr x10, [x9]
    cmp x10, x19
    b.eq 2f
    add x9, x10, #MB_NEXT
    b 1b
2:  ldr x10, [x19, #MB_NEXT]
    str x10, [x9]
    ldr w9, [x20, #TM_N]
    sub w9, w9, #1
    str w9, [x20, #TM_N]
    ADR x0, sb_members
    mov x1, x19
    bl Lot_del
    mov x0, x19
    bl Lput
    bl Lt
    LEAVE

; _sb_leave(cstr who) -> w0 1, or 0 when it was in no team
FN _sb_leave
    PUSH
    mov x1, x0
    ADR x0, sb_members
    bl Lot_find
    cbz x0, 1f
    bl Lquit
    mov w0, #1
1:  POP

; _sb_team_of(cstr who) -> TM* or 0
FN _sb_team_of
    ADR x9, sb_members
    ldr w9, [x9, #OT_SIZE]
    cbz w9, 1f
    PUSH
    mov x1, x0
    ADR x0, sb_members
    bl Lot_find
    cbz x0, 2f
    ldr x0, [x0, #MB_TEAM]
2:  POP
1:  mov x0, #0
    ret

; ---------------------------------------------------------------- the board as a whole

; _sb_init(): once, after _pack_open
FN _sb_init
    ENTER
    ADR x0, sb_tabs                 ; objectives and holders at half, teams at three quarters
    mov w1, #2
    bl Lot_init
    ADR x0, sb_tabs+OT_BYTES
    mov w1, #2
    bl Lot_init
    ADR x0, sb_tabs+2*OT_BYTES
    mov w1, #3
    bl Lot_init
    ADR x0, sb_members
    mov w1, #3
    bl Lot_init
    CSTR x0, "minecraft:player"
    bl _ent_find
    ADR x9, sb_player
    str w0, [x9]
    CSTR x1, "Player"               ; interface/chat.rs PLAYER_NAME. Only who joins a server changes it
    ADR x0, _sb_me
    bl _strcpy
    LEAVE

; Lempty(): nothing is left, and the tables are as new: their size decides the order
Lempty:
    ENTER
    ADR x9, sb_slots
    mov w10, #DS_N
1:  str xzr, [x9], #8
    subs w10, w10, #1
    b.ne 1b
    ADR x9, sb_first
    str xzr, [x9]
    mov w24, #0                     ; objectives, holders, teams, members
2:  ADR x19, sb_tabs
    mov w9, #OT_BYTES
    umaddl x19, w24, w9, x19
    ADR x9, sb_members
    cmp w24, #3
    csel x19, x9, x19, eq
    ldr x20, [x19, #OT_TAB]
    ldr w21, [x19, #OT_MASK]
3:  ldr x22, [x20, w21, uxtw #3]
    cbz x22, 8f
    cmp w24, #1
    b.eq 5f
    b.hi 6f
    ldr x0, [x22, #OB_NAME]
    bl Lput
    ldr x0, [x22, #OB_CRIT]
    bl Lput
    ldr x0, [x22, #OB_TITLE]
    bl Lput
    ldr x0, [x22, #OB_FORMAT]
    bl Lput
    b 7f
5:  ldr x23, [x22, #HO_SCORES]
51: cbz x23, 52f
    ldr x0, [x23, #SC_DISPLAY]
    bl Lput
    ldr x0, [x23, #SC_FORMAT]
    bl Lput
    mov x0, x23
    ldr x23, [x23]
    bl _rt_free
    b 51b
52: mov x0, x22
    bl _rt_free
    b 8f
6:  cmp w24, #2
    b.ne 7f
    ldr x0, [x22, #TM_NAME]
    bl Lput
    ldr x0, [x22, #TM_TITLE]
    bl Lput
    ldr x0, [x22, #TM_PREFIX]
    bl Lput
    ldr x0, [x22, #TM_SUFFIX]
    bl Lput
    ldr x0, [x22, #TM_TAB]
    bl Lput
7:  mov x0, x22
    bl Lput
8:  subs w21, w21, #1
    b.hs 3b
    mov x0, x20
    bl _rt_free
    mov x0, x19
    ldr w1, [x19, #OT_LOAD]
    bl Lot_init
    add w24, w24, #1
    cmp w24, #4
    b.lo 2b
    bl Lt
    LEAVE

; _sb_reset(): an empty board that belongs to no world: nothing is saved or counted
FN _sb_reset
    ADR x9, sb_mine
    str wzr, [x9]
    b Lempty

; Lfull() -> w0 1, or 0 when a server went past Horizon's limits. Leaf
Lfull:
    ADR x9, _sb_held
    ldr x9, [x9]
    MOV32 x10, MAXBOARD
    cmp x9, x10
    ADR x9, sb_tabs
    ldr w9, [x9, #OT_SIZE]
    mov w10, #MAXOBJ
    ccmp w9, w10, #2, ls
    cset w0, ls
    ret

; ---------------------------------------------------------------- packets. x0 = fields of 8 bytes; a text takes two

; Lformat(const u64 *has: has, kind, styled ptr len, fixed ptr len) -> CT* or 0
Lformat:
    ldr w9, [x0]
    cbz w9, 1f
    ldr w2, [x0, #8]
    ldp x9, x10, [x0, #16]
    ldp x11, x12, [x0, #32]
    cmp w2, #CTK_STYLED
    csel x1, x10, x12, eq
    csel x0, x9, x11, eq
    b _sb_comp
1:  mov x0, #0
    ret

; _sb_on_objective(fields) -> 1 or 0: name, method 0 add 1 remove 2 change, (title, render, ?format)
FN _sb_on_objective
    ENTER
    mov x19, x0
    ldr w20, [x19, #2*8]
    ldp x0, x1, [x19]
    ADR x2, sb_name1
    bl Lz
    mov x21, x0
    bl _sb_objective
    mov x22, x0
    cmp w20, #1
    b.ne 1f
    cbz x22, 8f
    bl _sb_del_objective
    b 8f
1:  tst w20, #~2
    b.ne 8f
    cbz w20, 2f
    cbz x22, 8f                     ; nobody knows it
    b 3f
2:  cbnz x22, 8f                    ; it is there already and stays as it is
    ADR x9, sb_tabs
    ldr w9, [x9, #OT_SIZE]
    mov w0, #0
    cmp w9, #MAXOBJ
    b.hs 9f
3:  ldp x0, x1, [x19, #3*8]
    mov w2, #CTK_TEXT
    bl _sb_comp
    mov x23, x0
    add x0, x19, #6*8
    bl Lformat
    mov x24, x0
    ldr w9, [x19, #5*8]
    cmp w9, #1
    cset w25, eq
    cbz x22, 4f
    add x0, x22, #OB_TITLE
    mov x1, x23
    bl Lswap
    add x0, x22, #OB_FORMAT
    mov x1, x24
    bl Lswap
    str w25, [x22, #OB_RENDER]
    bl Lt
    b 8f
4:  mov x0, x21
    CSTR x1, "dummy"
    mov x2, x23
    mov w3, w25
    mov w4, #0
    mov x5, x24
    bl _sb_add_objective
8:  bl Lfull
9:  LEAVE

; _sb_on_display(fields): slot, objective. An unknown slot is the sidebar, an unknown objective clears the slot
FN _sb_on_display
    ENTER
    ldr w19, [x0]
    mov w9, #DS_SIDEBAR
    cmp w19, #DS_N
    csel w19, w19, w9, lo
    ldp x0, x1, [x0, #8]
    ADR x2, sb_name1
    bl Lz
    bl _sb_objective
    mov x1, x0
    mov w0, w19
    bl _sb_display
    LEAVE

; _sb_on_score(fields) -> 1 or 0: who, objective, value, ?display, ?format
FN _sb_on_score
    ENTER
    mov x19, x0
    ldp x0, x1, [x19, #2*8]
    ADR x2, sb_name1
    bl Lz
    bl _sb_objective
    cbz x0, 8f
    mov x20, x0
    ldp x0, x1, [x19]
    ADR x2, sb_name2
    bl Lz
    mov x1, x20
    bl _sb_score_new
    mov x21, x0
    ldr w9, [x19, #4*8]
    str w9, [x21, #SC_VALUE]
    mov x0, #0
    ldr w9, [x19, #5*8]
    cbz w9, 1f
    ldp x0, x1, [x19, #6*8]
    mov w2, #CTK_TEXT
    bl _sb_comp
1:  mov x1, x0
    add x0, x21, #SC_DISPLAY
    bl Lswap
    add x0, x19, #8*8
    bl Lformat
    mov x1, x0
    add x0, x21, #SC_FORMAT
    bl Lswap
    bl Lt
8:  bl Lfull
    LEAVE

; _sb_on_unscore(fields): who, ?objective
FN _sb_on_unscore
    ENTER
    mov x19, x0
    mov x1, #0
    ldr w9, [x19, #2*8]
    cbz w9, 1f
    ldp x0, x1, [x19, #3*8]
    ADR x2, sb_name1
    bl Lz
    bl _sb_objective
    mov x1, x0
    cbnz x0, 1f
    mov x1, #-1                     ; none has it: only a holder without scores goes
1:  mov x20, x1
    ldp x0, x1, [x19]
    ADR x2, sb_name2
    bl Lz
    mov x1, x20
    bl _sb_unscore
    LEAVE

; _sb_on_team(fields) -> 1 or 0: name, method 0 add 1 remove 2 change 3 join 4 leave, (title, prefix, suffix, visible,
; collision, ?color, options), count and names
FN _sb_on_team
    ENTER
    mov x19, x0
    ldr w20, [x19, #2*8]
    ldp x0, x1, [x19]
    ADR x2, sb_name1
    bl Lz
    mov x22, x0
    bl _sb_team
    mov x21, x0
    cmp w20, #1
    b.ne 1f
    cbz x21, 9f
    bl _sb_del_team
    b 9f
1:  cbnz x21, 2f
    cbnz w20, 9f                    ; nobody knows that team
    mov x0, x22
    bl _sb_add_team
    mov x21, x0
2:  tst w20, #~2
    b.ne 5f
.irp n, 0, 1, 2                     ; title, prefix, suffix
    ldp x0, x1, [x19, #(3+2*\n)*8]
    mov w2, #CTK_TEXT
    bl _sb_comp
    mov x1, x0
    add x0, x21, #TM_TITLE+8*\n
    bl Lswap
.endr
    ldr w9, [x19, #9*8]
    cmp w9, #4
    csel w9, w9, wzr, lo
    str w9, [x21, #TM_VIS]
    ldr w9, [x19, #10*8]
    cmp w9, #4
    csel w9, w9, wzr, lo
    str w9, [x21, #TM_COLL]
    ldr w9, [x19, #11*8]
    ldr w10, [x19, #12*8]
    mov w11, #-1
    cbz w9, 3f
    cmp w10, #16
    csel w11, w10, w11, lo
3:  str w11, [x21, #TM_COLOR]
    ldr w9, [x19, #13*8]
    and w9, w9, #3
    str w9, [x21, #TM_OPT]
    bl Lt
5:  cbz w20, 6f
    cmp w20, #3
    b.lo 9f
    cmp w20, #4
    b.hi 9f
6:  ldr w22, [x19, #14*8]           ; the names: a varint of bytes and the text
    ldp x23, x24, [x19, #15*8]
    add x24, x23, x24
7:  cbz w22, 9f
    sub w22, w22, #1
    mov w1, #0
    mov w9, #0
71: cmp x23, x24
    b.hs 9f
    ldrb w10, [x23], #1
    and w11, w10, #0x7f
    lsl w11, w11, w9
    orr w1, w1, w11
    add w9, w9, #7
    tbnz w10, #7, 71b
    sub x9, x24, x23
    cmp x9, w1, uxtw
    b.lo 9f
    mov x0, x23
    add x23, x23, w1, uxtw
    ADR x2, sb_name2
    bl Lz
    mov x25, x0
    cmp w20, #4
    b.eq 72f
    mov x1, x21
    bl _sb_join
    b 7b
72: bl _sb_team_of                  ; only out of this one
    cmp x0, x21
    b.ne 7b
    mov x0, x25
    bl _sb_leave
    b 7b
9:  bl Lfull
    LEAVE

; ---------------------------------------------------------------- texts to draw

; Ladd: x0 text, x21 where, x22 the end -> x21. w1 = 0, or the character of a color every reset goes back to
Ladd:
    cbz w1, 1f
    mov x10, x30
    bl 6f
    mov x30, x10
1:  cmp x21, x22
    b.hs 9f
    ldrb w9, [x0], #1
    cbz w9, 9f
    strb w9, [x21], #1
    cbz w1, 1b
    cmp w9, #0xc2
    b.ne 1b
    ldrb w9, [x0]
    cmp w9, #0xa7
    b.ne 1b
    strb w9, [x21], #1
    add x0, x0, #1
    ldrb w9, [x0]
    cbz w9, 9f
    strb w9, [x21], #1
    add x0, x0, #1
    orr w9, w9, #0x20
    cmp w9, #'r'
    b.ne 1b
    mov x10, x30
    bl 6f
    mov x30, x10
    b 1b
6:  mov w9, #0xa7c2
    strh w9, [x21], #2
    strb w1, [x21], #1
9:  ret

; Lnumber: x0 format as text, w1 value, x21 where, x22 the end -> x21
Lnumber:
    ENTER 32
    mov x19, x0
    sxtw x9, w1
    str x9, [sp]
    add x0, sp, #16
    mov x1, #16
    CSTR x2, "%ld"
    bl _snprintf
    mov x0, x19
1:  ldrb w9, [x0], #1
    cbz w9, 4f
    cmp x21, x22
    b.hs 4f
    cmp w9, #1
    b.eq 2f
    strb w9, [x21], #1
    b 1b
2:  add x10, sp, #16
3:  ldrb w9, [x10], #1
    cbz w9, 1b
    strb w9, [x21], #1
    b 3b
4:  mov x0, x21
    mov sp, x29
    ldp x19, x20, [sp, #16]
    ldp x23, x24, [sp, #48]
    ldp x25, x26, [sp, #64]
    ldp x27, x28, [sp, #80]
    ldp x29, x30, [sp], #176        ; x21 stays as it is now, d8-d15 were not touched
    ret

; Lmember: x0 TM* or 0, x1 name as text, x21, x22 -> x21: Team::formatted_name
Lmember:
    PUSH
    stp x0, x1, [sp, #-16]!
    cbz x0, 2f
    ldr w9, [x0, #TM_COLOR]
    ADR x10, codes
    ldrb w10, [x10, w9, sxtw]
    mov w11, #'r'                   ; without a color a reset is only that
    cmp w9, #0
    csel w1, w10, w11, ge
    str w1, [sp, #-16]!
    ldr x0, [x0, #TM_PREFIX]
    ldr x0, [x0, #CT_TEXT]
    ldrb w9, [x0]
    cbz w9, 3f
    bl Ladd
3:  ldr x0, [sp, #24]
    ldr w1, [sp]
    bl Ladd
    ldr x0, [sp, #16]
    ldr x0, [x0, #TM_SUFFIX]
    ldr x0, [x0, #CT_TEXT]
    ldrb w9, [x0]
    cbz w9, 1f
    ldr w1, [sp]
    bl Ladd
1:  mov sp, x29
    POP
2:  mov x0, x1
    mov w1, #0
    bl Ladd
    mov sp, x29
    POP

; Lsidebar() -> OB* or 0: the slot of the player's team color, else the sidebar's
Lsidebar:
    PUSH
    ADR x0, _sb_me
    bl _sb_team_of
    cbz x0, 1f
    ldr w9, [x0, #TM_COLOR]
    tbnz w9, #31, 1f
    ADR x10, sb_slots+DS_TEAM*8
    ldr x0, [x10, w9, uxtw #3]
    cbnz x0, 2f
1:  ADR x10, sb_slots
    ldr x0, [x10, #DS_SIDEBAR*8]
2:  POP

; _sb_sidebar(SBL out[SBL_MAX]) -> x0 title or 0, w1 lines. sidebar_entries: the 15 highest, equal ones by name without
; case, holders with a '#' hidden
.set SI_POS, 0
.set SI_TOP, 16                     ; {HO*, SC*}[16]
FN _sb_sidebar
    ENTER SI_TOP+16*16
    mov x19, x0
    bl Lsidebar
    mov x20, x0
    mov w23, #0                     ; lines
    cbz x0, 9f
    str wzr, [sp, #SI_POS]
1:  mov w0, #SBN_HOLDERS
    mov w1, #SBN_LIST
    add x2, sp, #SI_POS
    bl _sb_next
    cbz x0, 5f
    mov x24, x0
    ldr x9, [x24, #HO_WHO]
    ldrb w9, [x9]
    cmp w9, #'#'
    b.eq 1b
    mov x1, x20
    bl Lof
    cbz x0, 1b
    mov x25, x0
    ldr w26, [x25, #SC_VALUE]
    mov w27, w23                    ; from the end up: behind those that are not lower
2:  cbz w27, 3f
    add x28, sp, #SI_TOP
    add x28, x28, w27, uxtw #4
    ldp x0, x9, [x28, #-16]
    ldr w9, [x9, #SC_VALUE]
    cmp w9, w26
    b.gt 3f
    b.lt 21f
    ldr x0, [x0, #HO_WHO]
    ldr x1, [x24, #HO_WHO]
    bl _sb_cmpi
    cmp w0, #0
    b.le 3f
21: ldp x9, x10, [x28, #-16]        ; one down
    stp x9, x10, [x28]
    sub w27, w27, #1
    b 2b
3:  add x28, sp, #SI_TOP            ; place 16 is only for the one that falls out
    add x28, x28, w27, uxtw #4
    stp x24, x25, [x28]
    cmp w23, #SBL_MAX
    cinc w23, w23, lo
    b 1b

5:  ADR x21, sb_out
    mov w9, #OUTCAP-1024
    add x22, x21, x9
    add x24, sp, #SI_TOP
    mov w25, w23
6:  cbz w25, 9f
    ldp x26, x27, [x24], #16
    str x21, [x19, #SBL_NAME]
    ldr x0, [x26, #HO_WHO]
    mov x28, x0
    bl _sb_team_of
    ldr x9, [x27, #SC_DISPLAY]
    cbz x9, 61f
    ldr x28, [x9, #CT_TEXT]
61: mov x1, x28
    bl Lmember
    strb wzr, [x21], #1
    str x21, [x19, #SBL_SCORE]
    ADR x2, fmt_red
    mov x0, x27
    mov x1, x20
    bl Lvalue
    strb wzr, [x21], #1
    ldr w9, [x27, #SC_VALUE]
    str w9, [x19, #SBL_VALUE]
    add x19, x19, #SBL_SIZE
    sub w25, w25, #1
    b 6b
9:  mov x0, #0
    cbz x20, 91f
    ldr x0, [x20, #OB_TITLE]
    ldr x0, [x0, #CT_TEXT]
91: mov w1, w23
    LEAVE
; Lvalue: x0 SC*, x1 OB*, x2 default as text, x21, x22 -> x21: in the score's format, else the objective's
Lvalue:
    ldr x9, [x0, #SC_FORMAT]
    ldr w10, [x0, #SC_VALUE]
    cbnz x9, 1f
    ldr x9, [x1, #OB_FORMAT]
    mov x0, x2
    cbz x9, 2f
1:  ldr x0, [x9, #CT_TEXT]
2:  mov w1, w10
    b Lnumber

; _sb_list_kind() -> 0 no objective in the player list, 1 numbers, 2 hearts. Leaf
FN _sb_list_kind
    ADR x9, sb_slots
    ldr x9, [x9, #DS_LIST*8]
    mov w0, #0
    cbz x9, 1f
    ldr w0, [x9, #OB_RENDER]
    add w0, w0, #1
1:  ret

; _sb_list(cstr who) -> x0 number as text or 0, w1 value
FN _sb_list
    ENTER
    ADR x9, sb_slots
    ldr x20, [x9, #DS_LIST*8]
    cbz x20, 8f
    mov x1, x20
    bl _sb_score
    cbz x0, 8f
    mov x19, x0
    ADR x21, sb_lineout
    mov w9, #TEXTCAP-64
    add x22, x21, x9
    mov x1, x20
    ADR x2, fmt_yellow
    bl Lvalue
    strb wzr, [x21]
    ADR x0, sb_lineout
    ldr w1, [x19, #SC_VALUE]
    LEAVE
8:  mov x0, #0
    mov w1, #0
    LEAVE

; _sb_below(cstr who) -> cstr or 0: names.rs below_name_text
FN _sb_below
    ENTER
    ADR x9, sb_slots
    ldr x20, [x9, #DS_BELOW*8]
    cbz x20, 8f
    mov x1, x20
    bl _sb_score
    cbz x0, 8f
    ADR x21, sb_lineout
    mov w9, #TEXTCAP-64
    add x22, x21, x9
    mov x1, x20
    ADR x2, fmt_plain
    bl Lvalue
    CSTR x0, " "
    mov w1, #0
    bl Ladd
    ldr x0, [x20, #OB_TITLE]
    ldr x0, [x0, #CT_TEXT]
    mov w1, #0
    bl Ladd
    strb wzr, [x21]
    ADR x0, sb_lineout
    LEAVE
8:  mov x0, #0
    LEAVE

; _sb_name(cstr who, cstr name or 0) -> cstr: in the style of who's team
FN _sb_name
    ENTER
    cmp x1, #0
    csel x19, x0, x1, eq
    bl _sb_team_of
    cbz x0, 9f
    ADR x21, sb_nameout
    mov w9, #TEXTCAP-64
    add x22, x21, x9
    mov x1, x19
    bl Lmember
    strb wzr, [x21]
    ADR x19, sb_nameout
9:  mov x0, x19
    LEAVE

; _sb_who(const EN*) -> cstr: an entity's name on the board, its UUID
FN _sb_who
    ENTER 48
    ldp x9, x10, [x0, #EN_UUID]
    lsr x11, x9, #32
    ubfx x12, x9, #16, #16
    and x13, x9, #0xffff
    lsr x14, x10, #48
    and x15, x10, #0xffffffffffff
    stp x11, x12, [sp]
    stp x13, x14, [sp, #16]
    str x15, [sp, #32]
    ADR x0, sb_who
    mov x1, #40
    CSTR x2, "%08lx-%04lx-%04lx-%04lx-%012lx"
    bl _snprintf
    ADR x0, sb_who
    LEAVE

; ---------------------------------------------------------------- rules

; Lboth(x0 cstr, x1 cstr) -> x0 and x1 their TM* or 0
Lboth:
    ENTER
    mov x19, x1
    bl _sb_team_of
    mov x20, x0
    mov x0, x19
    bl _sb_team_of
    mov x1, x0
    mov x0, x20
    LEAVE

; _sb_may_hurt(cstr own, cstr other) -> w0 1, or 0: allies in a team without friendly fire
FN _sb_may_hurt
    PUSH
    bl Lboth
    mov w9, #1
    cbz x0, 1f
    cmp x0, x1
    b.ne 1f
    ldr w9, [x0, #TM_OPT]
    and w9, w9, #TMO_FRIENDLYFIRE
1:  mov w0, w9
    POP

; _sb_may_push(cstr own, cstr other) -> w0: pushable_by, without whether other can be pushed at all
FN _sb_may_push
    PUSH
    bl Lboth
    mov w9, #0                      ; the rules
    mov w10, #0
    cbz x0, 1f
    ldr w9, [x0, #TM_COLL]
1:  cbz x1, 2f
    ldr w10, [x1, #TM_COLL]
2:  cmp x0, #0
    ccmp x0, x1, #0, ne
    cset w11, eq                    ; allied
    cmp w9, #1
    ccmp w10, #1, #4, ne
    b.eq 8f                         ; one of them never
    cmp w9, #3
    ccmp w10, #3, #4, ne
    b.ne 3f
    cbnz w11, 8f
3:  cmp w9, #2
    ccmp w10, #2, #4, ne
    cset w0, ne
    orr w0, w0, w11
    POP
8:  mov w0, #0
    POP

; _sb_invisible(cstr who, cstr viewer, w2 the viewer spectates, w3 who is invisible) -> w0
FN _sb_invisible
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w2, w3, [sp, #16]
    bl Lboth
    ldp w2, w3, [sp, #16]
    ldp x29, x30, [sp], #32
    cbnz w2, 8f
    cbz x0, 1f
    cmp x0, x1
    b.ne 1f
    ldr w9, [x0, #TM_OPT]
    tbnz w9, #1, 8f
1:  cmp w3, #0
    cset w0, ne
    ret
8:  mov w0, #0
    ret

; _sb_shows_name(cstr who, cstr viewer, w2 the viewer sees who) -> w0 1, 0, or -1 without a team: team_shows_name
FN _sb_shows_name
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w2, [sp, #16]
    bl Lboth
    ldr w2, [sp, #16]
    ldp x29, x30, [sp], #32
    cmp w2, #0
    cset w2, ne
    mov x9, x0
    mov w0, #-1
    cbz x9, 9f
    ldr w10, [x9, #TM_VIS]
    mov w0, #0
    cmp w10, #1
    b.eq 9f
    mov w0, w2
    b.lo 9f
    cbz x1, 9f
    cmp x9, x1
    cset w11, eq
    cmp w10, #2
    b.eq 1f
    bic w0, w2, w11
    ret
1:  ldr w12, [x9, #TM_OPT]
    ubfx w12, w12, #1, #1
    orr w0, w2, w12
    and w0, w0, w11
9:  ret

; _sb_hears_death(cstr dying, cstr other) -> w0: death_message_reaches
FN _sb_hears_death
    ENTER
    mov x19, x0
    mov x20, x1
    bl Lboth
    mov w21, #1
    cbz x0, 9f
    ldr w22, [x0, #TM_DVIS]
    cmp x0, x1
    cset w23, eq
    cbz w22, 9f
    mov w21, #0
    cmp w22, #1
    b.eq 9f
    eor w21, w23, #1
    cmp w22, #3
    b.eq 9f
    mov w21, #0
    cbz w23, 9f
    mov x0, x19                     ; the dying one sees it on the screen
    mov x1, x20
    bl _strcmp
    cmp w0, #0
    cset w21, ne
9:  mov w0, w21
    LEAVE

; ---------------------------------------------------------------- counting

; COUNTS: goes on when this is a board of our own with an objective. Clobbers x9, x10
.macro COUNTS
    ADR x9, sb_mine
    ldr w9, [x9]
    ADR x10, sb_first
    ldr x10, [x10]
    cmp w9, #0
    ccmp x10, #0, #4, ne
    b.ne 78f
    ret
78:
.endm

; Lall(w0 CK_*, w1 what, cstr who, w3 value, w4 1 = add it, w5 1 = who is the player): forAllObjectives, in the order
; they were made, writable or not
Lall:
    ENTER
    mov w19, w0
    mov w20, w1
    mov x21, x2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    ADR x9, sb_first
    ldr x25, [x9]
1:  cbz x25, 9f
    ldp w9, w10, [x25, #OB_KIND]
    cmp w9, w19
    ccmp w10, w20, #0, eq
    b.ne 2f
    mov x0, x21
    mov x1, x25
    bl _sb_score_new
    ldr w2, [x0, #SC_VALUE]
    add w2, w2, w22
    cmp w23, #0
    csel w2, w2, w22, ne
    mov x0, x21
    mov x1, x25
    mov w3, w24
    bl _sb_set
2:  ldr x25, [x25, #OB_NEXT]
    b 1b
9:  LEAVE

; _sb_stat(w0 SBT_*, w1 id, w2 n): a statistic of the player went up. Its criterion follows, stat_criteria_changed
FN _sb_stat
    COUNTS
    add w0, w0, #CK_STAT
    mov w3, w2
    ADR x2, _sb_me
    mov w4, #1
    mov w5, #0
    b Lall

; _sb_unstat(w0 SBT_*, w1 id): a statistic of the player went back to 0: ServerPlayer.resetStat
FN _sb_unstat
    COUNTS
    add w0, w0, #CK_STAT
    ADR x2, _sb_me
    mov w3, #0
    mov w4, #0
    mov w5, #0
    b Lall

; _sb_died(): the player's deathCount
FN _sb_died
    COUNTS
    mov w0, #CK_DEATHS
Lone: mov w1, #0
Lone_of:
    ADR x2, _sb_me
    mov w3, #1
    mov w4, #1
    mov w5, #1
    b Lall

; _sb_killed(const EN*): the player killed it: ServerPlayer.awardKillScore
FN _sb_killed
    COUNTS
    ENTER
    mov x19, x0
    mov w0, #CK_TOTALKILLS
    bl Lone
    ldr w9, [x19, #EN_TYPE]
    ADR x10, sb_player
    ldr w10, [x10]
    cmp w9, w10
    b.ne 1f
    mov w0, #CK_PLAYERKILLS
    bl Lone
1:  mov x0, x19
    bl _sb_who
    mov x20, x0
    ADR x1, _sb_me
    bl Lboth
    mov x21, x1
    cbz x0, 2f
    ldr w1, [x0, #TM_COLOR]
    tbnz w1, #31, 2f
    mov w0, #CK_TEAMKILL
    bl Lone_of
2:  cbz x21, 3f
    ldr w1, [x21, #TM_COLOR]
    tbnz w1, #31, 3f
    mov w0, #CK_KILLEDBYTEAM
    mov x2, x20
    mov w3, #1
    mov w4, #1
    mov w5, #0
    bl Lall
3:  LEAVE

; _sb_gone(const EN*): an entity that is no player is destroyed, not unloaded: Scoreboard.entityRemoved
FN _sb_gone
    ADR x9, sb_mine
    ldr w9, [x9]
    cbz w9, 1f
    ADR x9, sb_tabs+OT_BYTES
    ldr w9, [x9, #OT_SIZE]
    ADR x10, sb_members
    ldr w10, [x10, #OT_SIZE]
    orr w9, w9, w10
    cbz w9, 1f
    ENTER
    bl _sb_who
    mov x19, x0
    mov x1, #0
    bl _sb_unscore
    mov x0, x19
    bl _sb_leave
    LEAVE
1:  ret

; _sb_tick(const VT*): once per tick: ServerPlayer.doTick: health, food, air, armor, xp and level follow what changed.
; While there is no objective nothing is noted, so the first one gets every value at once and a later one waits for a
; change
FN _sb_tick
    COUNTS
    ENTER 32
    mov x19, x0
    ldp s0, s1, [x19, #VT_HEALTH]
.if VT_ABSORB != VT_HEALTH + 4
    .error "VT_ABSORB"
.endif
    fadd s0, s0, s1
    ldr w10, [x19, #VT_FOOD]
    ldr w11, [x19, #VT_AIR]
    str s0, [sp]
    stp w10, w11, [sp, #4]
    ldr w10, [x19, #VT_XPTOTAL]
    ldr w11, [x19, #VT_XPLEVEL]
    stp w10, w11, [sp, #16]
    mov x0, x19
    mov w1, #8                      ; vitals.s AT_ARMOR
    bl _vit_attr
    fcvtms w9, d0                   ; getArmorValue
    str w9, [sp, #12]
    ADR x20, sb_rec
    ADR x21, sb_has
    ldr w22, [x21]
    mov w23, #0
1:  ldr w9, [sp, w23, uxtw #2]
    ldr w10, [x20, w23, uxtw #2]
    lsr w11, w22, w23
    tbz w11, #0, 2f
    cmp w9, w10
    b.eq 3f
2:  str w9, [x20, w23, uxtw #2]
    mov w11, #1
    lsl w11, w11, w23
    orr w22, w22, w11
    mov w3, w9
    cbnz w23, 21f
    fmov s0, w9
    fcvtps w3, s0
21: add w0, w23, #CK_HEALTH
    mov w1, #0
    ADR x2, _sb_me
    mov w4, #0
    mov w5, #1
    bl Lall
3:  add w23, w23, #1
    cmp w23, #6
    b.lo 1b
    str w22, [x21]
    LEAVE

; ---------------------------------------------------------------- scoreboard.dat

.set F_V, 0                         ; NV
.set F_DATA, 48
.set F_E, 96
.set F_NW, 144
.set F_IT, 176
.set F_POS, 208
.set F_BUF, 224                     ; char[64]
.set F_SIZE, 288
.macro GETK out, from, key
    add x0, sp, #\out
    add x1, sp, #\from
    CSTR x2, "\key"
    bl _nbtr_get
.endm

; Ltext(const NV*) -> a cstr for _rt_free, or 0 when it is no string
Ltext:
    ENTER
    mov x19, x0
    ldr w9, [x19, #NV_TYPE]
    mov x20, #0
    cmp w9, #TAG_STRING
    b.ne 9f
    ldr w0, [x19, #NV_COUNT]
    add x0, x0, #1
    bl _rt_alloc
    mov x20, x0
    mov x1, x0
    mov x0, x19
    ldr w2, [x19, #NV_COUNT]
    add x2, x2, #1
    bl _nbtr_str
9:  mov x0, x20
    LEAVE

; Lcomp_of(const NV* with a name, w1 CTK_*) -> CT*
Lcomp_of:
    ENTER
    mov x19, x0
    mov w20, w1
    ldr x21, [x19, #NV_KEY]
    ldr w9, [x19, #NV_KEYLEN]
    add x21, x21, x9                ; the payload with its length
    ldr x22, [x19, #NV_END]
    sub x22, x22, x21
    add x0, x22, #1
    bl _rt_alloc
    mov x23, x0
    ldr w9, [x19, #NV_TYPE]
    strb w9, [x23]
    add x0, x23, #1
    mov x1, x21
    mov x2, x22
    bl _memcpy
    mov x0, x23
    add x1, x22, #1
    mov w2, w20
    bl _sb_comp
    mov x19, x0
    mov x0, x23
    bl _rt_free
    mov x0, x19
    LEAVE

; Lformat_of(const NV*) -> CT* or 0: NumberFormat::from_tag
Lformat_of:
    ENTER F_SIZE
    mov x19, x0
    mov x20, #0
    ldr w9, [x19, #NV_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 9f
    add x0, sp, #F_V
    mov x1, x19
    CSTR x2, "type"
    bl _nbtr_get
    add x0, sp, #F_V
    bl Ltext
    cbz x0, 9f
    mov x21, x0
    mov x22, x0
1:  mov x0, x22                     ; with or without its namespace
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    cbnz w0, 2f
    add x22, x22, #10
    b 1b
2:  mov x0, x22
    CSTR x1, "blank"
    bl _strcmp
    cbnz w0, 3f
    mov x0, #0
    mov x1, #0
    mov w2, #CTK_BLANK
    bl _sb_comp
    mov x20, x0
    b 8f
3:  mov x0, x22
    CSTR x1, "fixed"
    bl _strcmp
    cbnz w0, 4f
    add x0, sp, #F_V
    mov x1, x19
    CSTR x2, "value"
    bl _nbtr_get
    cbz w0, 8f
    add x0, sp, #F_V
    mov w1, #CTK_FIXED
    bl Lcomp_of
    mov x20, x0
    b 8f
4:  mov x0, x22
    CSTR x1, "styled"
    bl _strcmp
    cbnz w0, 8f
    add x23, sp, #F_NW              ; the same compound without its type
    mov x0, x23
    bl _nbtw_init
    mov x0, x23
    CSTR x1, "\n"
    mov x2, #1
    bl _nbtw_raw
    add x0, sp, #F_IT
    mov x1, x19
    bl _nbtr_iter
5:  add x0, sp, #F_IT
    add x1, sp, #F_E
    bl _nbtr_next
    cbz w0, 6f
    ldr x24, [sp, #F_E+NV_KEY]
    ldr w9, [sp, #F_E+NV_KEYLEN]
    cmp w9, #4
    b.ne 51f
    ldr w9, [x24]
    MOV32 w10, 0x65707974           ; "type"
    cmp w9, w10
    b.eq 5b
51: mov x0, x23
    sub x1, x24, #3
    ldr x2, [sp, #F_E+NV_END]
    sub x2, x2, x1
    bl _nbtw_raw
    b 5b
6:  mov x0, x23
    bl _nbtw_end
    ldp x0, x1, [x23]
    mov w2, #CTK_STYLED
    bl _sb_comp
    mov x20, x0
    mov x0, x23
    bl _nbtw_free
8:  mov x0, x21
    bl _rt_free
9:  mov x0, x20
    LEAVE

; Lbool(const NV *compound, cstr key, w2 default) -> w0: only a byte counts
Lbool:
    ENTER NV_SIZE
    mov w19, w2
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nbtr_get
    cmp w0, #TAG_BYTE
    b.ne 1f
    mov x0, sp
    bl _nbtr_int
    cmp x0, #0
    cset w19, ne
1:  mov w0, w19
    LEAVE
; Lword(const NV *compound, cstr key, names) -> w0 which of the names it has, or -1
Lword:
    ENTER NV_SIZE
    mov x19, x2
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nbtr_get
    mov w20, #-1
    cbz w0, 1f
    mov x0, sp
    bl Ltext
    cbz x0, 1f
    mov x21, x0
    mov x1, x19
    bl _sb_index
    mov w20, w0
    mov x0, x21
    bl _rt_free
1:  mov w0, w20
    LEAVE
; Lkeytext(const NV *compound, cstr key) -> a cstr for _rt_free or 0
Lkeytext:
    ENTER NV_SIZE
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nbtr_get
    mov x9, x0
    mov x0, #0
    cbz w9, 1f
    mov x0, sp
    bl Ltext
1:  LEAVE
; Lkeycomp(const NV *compound, cstr key) -> CT* or 0
Lkeycomp:
    ENTER NV_SIZE
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nbtr_get
    mov x9, x0
    mov x0, #0
    cbz w9, 1f
    mov x0, sp
    mov w1, #CTK_TEXT
    bl Lcomp_of
1:  LEAVE

; _sb_open() -> w0 1, or 0 without a file: the board of a world of our own, after _save_load_level
FN _sb_open
    ENTER F_SIZE
    bl _sb_reset
    ADR x9, sb_has
    str wzr, [x9]
    ADR x9, sb_seen
    str xzr, [x9]
    add x0, sp, #F_DATA
    CSTR x1, "scoreboard"
    bl _save_dat_read
    mov x28, x0
    cmp x0, #0
    cset w19, ne
    ADR x9, sb_onfile
    str w19, [x9]
    cbz x28, 1f
    add x0, sp, #F_DATA
    bl _sb_unpack
    mov x0, x28
    bl _free
1:  ADR x9, sb_mine
    mov w10, #1
    str w10, [x9]
    mov w0, w19
    LEAVE

; EACH key, end: x-registers free; F_E is each compound of that list in turn. NEXT goes on
.macro EACH key, end
    GETK F_V, F_DATA, "\key"
    cmp w0, #TAG_LIST
    b.ne \end
    add x0, sp, #F_IT
    add x1, sp, #F_V
    bl _nbtr_iter
.endm

; _sb_unpack(const NV *data): Scoreboard::unpack, on top of an empty board
FN _sb_unpack
    ENTER F_SIZE
    ldp q0, q1, [x0]
    ldr q2, [x0, #32]
    stp q0, q1, [sp, #F_DATA]
    str q2, [sp, #F_DATA+32]

    EACH "Objectives", 20f
10: add x0, sp, #F_IT
    add x1, sp, #F_E
    bl _nbtr_next
    cbz w0, 20f
    add x0, sp, #F_E
    CSTR x1, "Name"
    bl Lkeytext
    cbz x0, 10b
    mov x19, x0
    add x0, sp, #F_E
    CSTR x1, "CriteriaName"
    bl Lkeytext
    mov x20, x0
    add x0, sp, #F_E
    CSTR x1, "DisplayName"
    bl Lkeycomp
    mov x21, x0
    add x0, sp, #F_E
    CSTR x1, "RenderType"
    bl Lkeytext
    mov w22, #0
    cbz x0, 11f
    mov x23, x0
    CSTR x1, "hearts"
    bl _strcmp
    cmp w0, #0
    cset w22, eq
    mov x0, x23
    bl _rt_free
11: add x0, sp, #F_E
    CSTR x1, "display_auto_update"
    mov w2, #0
    bl Lbool
    mov w23, w0
    mov x24, #0
    GETK F_V, F_E, "format"
    cbz w0, 12f
    add x0, sp, #F_V
    bl Lformat_of
    mov x24, x0
12: mov x0, x19
    CSTR x1, "dummy"
    cmp x20, #0
    csel x1, x1, x20, eq
    mov x2, x21
    mov w3, w22
    mov w4, w23
    mov x5, x24
    bl _sb_add_objective
    cbnz x0, 13f
    mov x0, x21                     ; that name was there
    bl Lput
    mov x0, x24
    bl Lput
13: mov x0, x19
    bl _rt_free
    mov x0, x20
    bl _rt_free
    b 10b

20: EACH "PlayerScores", 30f
21: add x0, sp, #F_IT
    add x1, sp, #F_E
    bl _nbtr_next
    cbz w0, 30f
    add x0, sp, #F_E
    CSTR x1, "Name"
    bl Lkeytext
    mov x19, x0
    cbz x0, 21b
    add x0, sp, #F_E
    CSTR x1, "Objective"
    bl Lkeytext
    mov x20, x0
    cbz x0, 25f
    bl _sb_objective
    cbz x0, 25f
    mov x1, x0
    mov x0, x19
    bl _sb_score_new
    mov x21, x0
    mov w22, #0
    GETK F_V, F_E, "Score"
    sub w0, w0, #1
    cmp w0, #TAG_INT
    b.hs 22f                        ; no byte, short or int
    add x0, sp, #F_V
    bl _nbtr_int
    mov w22, w0
22: str w22, [x21, #SC_VALUE]
    add x0, sp, #F_E
    CSTR x1, "Locked"
    mov w2, #0
    bl Lbool
    str w0, [x21, #SC_LOCKED]
    add x0, sp, #F_E
    CSTR x1, "display"
    bl Lkeycomp
    mov x1, x0
    add x0, x21, #SC_DISPLAY
    bl Lswap
    mov x23, #0
    GETK F_V, F_E, "format"
    cbz w0, 23f
    add x0, sp, #F_V
    bl Lformat_of
    mov x23, x0
23: add x0, x21, #SC_FORMAT
    mov x1, x23
    bl Lswap
25: mov x0, x19
    bl _rt_free
    mov x0, x20
    bl _rt_free
    b 21b

30: GETK F_V, F_DATA, "DisplaySlots"
    cmp w0, #TAG_COMPOUND
    b.ne 40f
    mov w19, #0
31: ADR x9, slot_names
    ldr x2, [x9, w19, uxtw #3]
    cbz x2, 40f
    add x0, sp, #F_V
    mov x1, x2
    bl Lkeytext
    cbz x0, 32f
    mov x20, x0
    bl _sb_objective
    mov x1, x0
    mov w0, w19
    bl _sb_display
    mov x0, x20
    bl _rt_free
32: add w19, w19, #1
    b 31b

40: EACH "Teams", 50f
41: add x0, sp, #F_IT
    add x1, sp, #F_E
    bl _nbtr_next
    cbz w0, 50f
    add x0, sp, #F_E
    CSTR x1, "Name"
    bl Lkeytext
    cbz x0, 41b
    mov x19, x0
    bl _sb_add_team
    mov x20, x0
    mov x0, x19
    bl _rt_free
.irp f, TITLE, PREFIX, SUFFIX
    add x0, sp, #F_E
.ifc \f, TITLE
    CSTR x1, "DisplayName"
.endif
.ifc \f, PREFIX
    CSTR x1, "MemberNamePrefix"
.endif
.ifc \f, SUFFIX
    CSTR x1, "MemberNameSuffix"
.endif
    bl Lkeycomp
    cbz x0, 42f
    mov x1, x0
    add x0, x20, #TM_\f
    bl Lswap
42:
.endr
    add x0, sp, #F_E
    CSTR x1, "TeamColor"
    ADR x2, color_names
    bl Lword
    str w0, [x20, #TM_COLOR]
    add x0, sp, #F_E
    CSTR x1, "AllowFriendlyFire"
    mov w2, #1
    bl Lbool
    mov w21, w0
    add x0, sp, #F_E
    CSTR x1, "SeeFriendlyInvisibles"
    mov w2, #1
    bl Lbool
    orr w21, w21, w0, lsl #1
    str w21, [x20, #TM_OPT]
.macro WORDS key, names, field
    add x0, sp, #F_E
    CSTR x1, "\key"
    ADR x2, \names
    bl Lword
    cmp w0, #0
    csel w0, w0, wzr, gt
    str w0, [x20, #\field]
.endm
    WORDS "NameTagVisibility", vis_names, TM_VIS
    WORDS "DeathMessageVisibility", vis_names, TM_DVIS
    WORDS "CollisionRule", coll_names, TM_COLL
    GETK F_V, F_E, "Players"
    cmp w0, #TAG_LIST
    b.ne 41b
    ldp q0, q1, [sp, #F_IT]         ; the walk through the teams waits
    str q0, [sp, #F_NW]
    str q1, [sp, #F_NW+16]
    add x0, sp, #F_IT
    add x1, sp, #F_V
    bl _nbtr_iter
43: add x0, sp, #F_IT
    add x1, sp, #F_E
    bl _nbtr_next
    cbz w0, 44f
    add x0, sp, #F_E
    bl Ltext
    cbz x0, 43b
    mov x21, x0
    mov x1, x20
    bl _sb_join
    mov x0, x21
    bl _rt_free
    b 43b
44: ldr q0, [sp, #F_NW]
    ldr q1, [sp, #F_NW+16]
    stp q0, q1, [sp, #F_IT]
    b 41b
50: LEAVE

; Lw_comp(NW*, cstr key, const CT*): a component under a name. One that is only a text is written as a string
Lw_comp:
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov x0, x2
    ldr w22, [x2, #CT_LEN]
    add x21, x2, #CT_DATA+1
    subs w22, w22, #1
    b.lo 9f
    ldrb w23, [x2, #CT_DATA]
    bl Lplain
    cbz x0, 1f
    mov x21, x0
    mov w22, w1
    mov w23, #TAG_STRING
1:  mov x0, x20
    bl _strlen
    mov x24, x0
    strb w23, [sp]
    rev16 w9, w0
    sturh w9, [sp, #1]
    mov x0, x19
    mov x1, sp
    mov x2, #3
    bl _nbtw_raw
    mov x0, x19
    mov x1, x20
    mov x2, x24
    bl _nbtw_raw
    mov x0, x19
    mov x1, x21
    mov w2, w22
    bl _nbtw_raw
9:  LEAVE

; Lw_format(NW*, const CT* or 0): NumberFormat::to_tag under "format"
Lw_format:
    cbz x1, 1f
    ENTER
    mov x19, x0
    mov x20, x1
    CSTR x1, "format"
    bl _nbtw_begin
    ldr w21, [x20, #CT_KIND]
    cmp w21, #CTK_FIXED
    b.ne 2f
    mov x0, x19
    CSTR x1, "value"
    mov x2, x20
    bl Lw_comp
2:  cmp w21, #CTK_STYLED
    b.ne 3f
    ldr w2, [x20, #CT_LEN]
    subs w2, w2, #2                 ; without its type and its end
    b.ls 3f
    mov x0, x19
    add x1, x20, #CT_DATA+1
    bl _nbtw_raw
3:  CSTR x9, "minecraft:blank"
    CSTR x10, "minecraft:styled"
    CSTR x11, "minecraft:fixed"
    cmp w21, #CTK_STYLED
    csel x2, x9, x10, lo
    csel x2, x11, x2, hi
    mov x0, x19
    CSTR x1, "type"
    bl _nbtw_string
    mov x0, x19
    bl _nbtw_end
    LEAVE
1:  ret

.macro WSTR key, reg
    mov x0, x19
    CSTR x1, "\key"
    mov x2, \reg
    bl _nbtw_string
.endm
.macro WBYTE key, val
    mov x0, x19
    CSTR x1, "\key"
    mov w2, #\val
    bl _nbtw_byte
.endm
.macro WLIST key, count
    mov x0, x19
    CSTR x1, "\key"
    mov w3, \count
    cmp w3, #0
    mov w9, #TAG_COMPOUND
    csel w2, wzr, w9, eq
    bl _nbtw_list
.endm
.macro STREAM which, pos
    mov w0, #\which
    mov w1, #SBN_STREAM
    add x2, sp, #\pos
    bl _sb_next
.endm

; _sb_pack(NW*): Scoreboard::pack: the entries of `data` into an open compound. All four are always written, even empty:
; _save_dat_write keeps an old entry that is left out, and what the player removed would come back
FN _sb_pack
    ENTER 16
    mov x19, x0
    ADR x20, sb_tabs

    ldr w21, [x20, #OT_SIZE]
    WLIST "Objectives", w21
    str wzr, [sp]
1:  STREAM SBN_OBJECTIVES, 0
    cbz x0, 2f
    mov x22, x0
    ldr x23, [x22, #OB_NAME]
    WSTR "Name", x23
    mov x0, x19
    CSTR x1, "DisplayName"
    ldr x2, [x22, #OB_TITLE]
    bl Lw_comp
    ldr x23, [x22, #OB_CRIT]
    mov x0, x23
    CSTR x1, "dummy"
    bl _strcmp
    cbz w0, 11f
    WSTR "CriteriaName", x23
11: ldr w9, [x22, #OB_RENDER]
    cbz w9, 12f
    CSTR x23, "hearts"
    WSTR "RenderType", x23
12: ldr w9, [x22, #OB_AUTO]
    cbz w9, 13f
    WBYTE "display_auto_update", 1
13: mov x0, x19
    ldr x1, [x22, #OB_FORMAT]
    bl Lw_format
    mov x0, x19
    bl _nbtw_end
    b 1b

2:  mov w21, #0                     ; how many scores
    str wzr, [sp]
21: STREAM SBN_HOLDERS, 0
    cbz x0, 3f
    ldr x0, [x0, #HO_SCORES]
22: cbz x0, 21b
    add w21, w21, #1
    ldr x0, [x0]
    b 22b
3:  WLIST "PlayerScores", w21
    str wzr, [sp]
31: STREAM SBN_HOLDERS, 0
    cbz x0, 4f
    mov x22, x0
    str wzr, [sp, #4]
32: STREAM SBN_OBJECTIVES, 4
    cbz x0, 31b
    mov x23, x0
    mov x1, x0
    mov x0, x22
    bl Lof
    cbz x0, 32b
    mov x24, x0
    ldr x25, [x22, #HO_WHO]
    WSTR "Name", x25
    ldr x25, [x23, #OB_NAME]
    WSTR "Objective", x25
    ldr w2, [x24, #SC_VALUE]
    cbz w2, 33f
    mov x0, x19
    CSTR x1, "Score"
    bl _nbtw_int
33: ldr w9, [x24, #SC_LOCKED]
    cbz w9, 34f
    WBYTE "Locked", 1
34: ldr x2, [x24, #SC_DISPLAY]
    cbz x2, 35f
    mov x0, x19
    CSTR x1, "display"
    bl Lw_comp
35: mov x0, x19
    ldr x1, [x24, #SC_FORMAT]
    bl Lw_format
    mov x0, x19
    bl _nbtw_end
    b 32b

4:  mov x0, x19
    CSTR x1, "DisplaySlots"
    bl _nbtw_begin
    mov w21, #0
41: ADR x9, sb_slots
    ldr x9, [x9, w21, uxtw #3]
    cbz x9, 42f
    ldr x2, [x9, #OB_NAME]
    ADR x9, slot_names
    ldr x1, [x9, w21, uxtw #3]
    mov x0, x19
    bl _nbtw_string
42: add w21, w21, #1
    cmp w21, #DS_N
    b.lo 41b
    mov x0, x19
    bl _nbtw_end

    ldr w21, [x20, #2*OT_BYTES+OT_SIZE]
    WLIST "Teams", w21
    str wzr, [sp]
5:  STREAM SBN_TEAMS, 0
    cbz x0, 9f
    mov x22, x0
    ldr x23, [x22, #TM_NAME]
    WSTR "Name", x23
    mov x0, x19
    CSTR x1, "DisplayName"
    ldr x2, [x22, #TM_TITLE]
    bl Lw_comp
    ldr w9, [x22, #TM_COLOR]
    tbnz w9, #31, 51f
    ADR x10, color_names
    ldr x23, [x10, w9, uxtw #3]
    WSTR "TeamColor", x23
51: ldr w23, [x22, #TM_OPT]
    tbnz w23, #0, 52f
    WBYTE "AllowFriendlyFire", 0
52: tbnz w23, #1, 53f
    WBYTE "SeeFriendlyInvisibles", 0
53:
.irp f, PREFIX, SUFFIX
    ldr x23, [x22, #TM_\f]
    mov x0, x23
    bl Lplain
    cbz x0, 54f
    cmp w1, #2                      ; an empty text stays out
    b.eq 55f
54: mov x0, x19
.ifc \f, PREFIX
    CSTR x1, "MemberNamePrefix"
.else
    CSTR x1, "MemberNameSuffix"
.endif
    mov x2, x23
    bl Lw_comp
55:
.endr
.macro WWORD key, names, field
    ldr w9, [x22, #\field]
    cbz w9, 56f
    ADR x10, \names
    ldr x23, [x10, w9, uxtw #3]
    WSTR "\key", x23
56:
.endm
    WWORD "NameTagVisibility", vis_names, TM_VIS
    WWORD "DeathMessageVisibility", vis_names, TM_DVIS
    WWORD "CollisionRule", coll_names, TM_COLL
    ldr w3, [x22, #TM_N]
    cbz w3, 58f
    mov x0, x19
    CSTR x1, "Players"
    mov w2, #TAG_STRING
    bl _nbtw_list
    mov x24, #0
57: mov x0, x22
    mov x1, x24
    bl _sb_member
    cbz x0, 58f
    mov x24, x0
    ldr x0, [x24, #MB_WHO]          ; a string without a name: the payload of a literal
    bl _sb_literal
    mov x25, x0
    mov x0, x19
    add x1, x25, #CT_DATA+1
    ldr w2, [x25, #CT_LEN]
    sub w2, w2, #1
    bl _nbtw_raw
    mov x0, x25
    bl Lput
    b 57b
58: mov x0, x19
    bl _nbtw_end
    b 5b
9:  LEAVE

; _sb_save() -> w0 0 or -1: scoreboard.dat, when this is the board of our own world. An empty board makes no file
FN _sb_save
    ENTER NW_SIZE
    ADR x9, sb_mine
    ldr w9, [x9]
    cbz w9, 8f
    ADR x9, sb_onfile
    ldr w9, [x9]
    cbnz w9, 1f
    ADR x9, sb_tabs
    ldr w10, [x9, #OT_SIZE]
    ldr w11, [x9, #OT_BYTES+OT_SIZE]
    ldr w12, [x9, #2*OT_BYTES+OT_SIZE]
    orr w10, w10, w11
    orr w10, w10, w12
    cbz w10, 8f
1:  mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    bl _sb_pack
    mov x0, sp
    bl _nbtw_end
    CSTR x0, "scoreboard"
    mov x1, sp
    ADR x2, sb_seen
    bl _save_dat_write
    mov w19, w0
    mov x0, sp
    bl _nbtw_free
    cbnz w19, 2f
    ADR x9, sb_onfile
    mov w10, #1
    str w10, [x9]
2:  mov w0, w19
    LEAVE
8:  mov w0, #0
    LEAVE
