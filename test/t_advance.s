; src/advance.s but for the conditions themselves, which test/t_advance_eval.s has: the tables, what the real server granted for single
; items, the files, the player's compound, the announcement, every hook with an event that counts and one that does not, the ticks.
;   TN=advance tools/t.sh item blocks json nbt netbuf pack recipe loot
; PACK=path takes another pack than build/pack/26.4.1.pack. Writes below build/t_advance/w only. What stands in build/t_advance/ref
; (gives of the real server) and build/t_advance/real (files of the real game) is optional.
.include "../advance.s"
.include "test.inc"

.set NENT, 8
.zerofill __DATA,__bss,ents,EN_SIZE*NENT,4
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,lvl,LVL_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,vt,VT_SIZE+1024,4
.zerofill __DATA,__bss,one,SK_SIZE*4,3
.zerofill __DATA,__bss,known,1024,3             ; by recipe
.zerofill __DATA,__bss,before,4*8192,3
.zerofill __DATA,__bss,silent,4,2
.zerofill __DATA,__bss,learned,4,2
.zerofill __DATA,__bss,xp,4,2
.zerofill __DATA,__bss,fall,8,3
.zerofill __DATA,__bss,blk,4,2
.zerofill __DATA,__bss,bio,4,2
.zerofill __DATA,__bss,rides,4,2                ; id of what the player rides
.zerofill __DATA,__bss,looks,8,3                ; EN* the player looks at
.zerofill __DATA,__bss,rule,4,2
.zerofill __DATA,__bss,lines,4,2
.zerofill __DATA,__bss,line,1024,3
.zerofill __DATA,__bss,_sv_menu,512,4
.zerofill __DATA,__bss,_sv_open,4,2
.zerofill __DATA,__bss,_sv_rules,256,2
.zerofill __DATA,__bss,_ui,1024,4
.globl _sv_menu, _sv_open, _sv_rules, _ui
.data
.p2align 3
.globl _spawn_biome_fn
_spawn_biome_fn: .quad abiome
owner: .byte 0x01,0x23,0x45,0x67,0x89,0xab,0xcd,0xef,0xfe,0xdc,0xba,0x98,0x76,0x54,0x32,0x10
list: .quad ents, ents+EN_SIZE, ents+2*EN_SIZE, ents+3*EN_SIZE, ents+4*EN_SIZE, ents+5*EN_SIZE
place1: .double 10.5, 70.0, -20.25
.text
.p2align 2

; ---- the neighbours
abiome:
    LDV w0, bio
    ret
FN _world_get_block
    LDV w0, blk
    ret
FN _combat_pick
    LDV x9, looks
    str x9, [x3]
    cmp x9, #0
    cset w0, ne
    ret
FN _ai_clear
    mov w0, #1
    ret
FN _jm_look
    ret
FN _ent_eye_y
    ADR x9, pl
    ldr d0, [x9, #PL_POS+8]
    ret
FN _ent_by_id                                   ; ids are 1 and up
    sub w9, w0, #1
    mov w10, #EN_SIZE
    ADR x0, ents
    umaddl x0, w9, w10, x0
    ret
FN _veh_of
    MOV32 w10, PLAYER_ID
    LDV w9, rides
    cmp w0, w10
    csel w0, w9, wzr, eq
    ret
FN _veh_riders                                  ; the first thing the player rides carries entity 1 too
    ldr w9, [x0, #EN_ID]
    mov w0, #0
    cmp w9, #1
    b.ne 1f
    ADR x10, ents+EN_SIZE
    str x10, [x1]
    mov w0, #1
1:  ret
FN _ent_on_pos
    ldp d1, d2, [x0, #EN_POS]
    ldr d3, [x0, #EN_POS+16]
    fcvtms w9, d1
    fcvtms w10, d2
    fcvtms w11, d3
    stp w9, w10, [x1]
    str w11, [x1, #8]
    ret
FN _entsave_put
    ENTER
    mov x19, x0
    bl _nbtw_begin
    mov x0, x19
    CSTR x1, "variant"
    CSTR x2, "minecraft:tabby"
    bl _nbtw_string
    mov x0, x19
    bl _nbtw_end
    LEAVE
FN _book_learn                                  ; 1 when it is new
    ADR x9, known
    lsr w10, w0, #3
    and w11, w0, #7
    mov w12, #1
    lsl w12, w12, w11
    ldrb w13, [x9, x10]
    tst w13, w12
    orr w13, w13, w12
    strb w13, [x9, x10]
    cset w0, eq
    LDV w9, learned
    add w9, w9, w0
    STV w9, learned
    ret
FN _vit_xp_add
    LDV w9, xp
    add w9, w9, w1
    STV w9, xp
    ret
FN _vit_fall
    LDV d0, fall
    ret
FN _rule_find
    mov w0, #3
    ret
FN _save_owner_ids
    ADR x0, owner
    ret
FN _save_path                                   ; (out, w1 cap, w2 root, x3 name)
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x3, [sp, #16]
    ldr x9, [sp, #16]
    str x9, [sp, #-16]!
    sxtw x1, w1
    CSTR x2, "build/t_advance/w/%s"
    bl _snprintf
    mov sp, x29
    ldp x29, x30, [sp], #32
    ret
FN _gui_tr
    ret
FN _gui_fmt                                     ; (out, cap, format, args[], n): "format|first|second"
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldp x9, x10, [x3]
    cmp w4, #2
    CSTR x11, ""
    csel x10, x10, x11, eq
    sub sp, sp, #32
    stp x2, x9, [sp]
    str x10, [sp, #16]
    CSTR x2, "%s|%s|%s"
    bl _snprintf
    mov sp, x29
    ldp x29, x30, [sp], #16
    ret
FN _ui_chat
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    LDV w9, lines
    add w9, w9, #1
    STV w9, lines
    mov x1, x0
    ADR x0, line
    mov x2, #1024
    bl _strlcpy
    ldp x29, x30, [sp], #16
    ret
.irp f, _lr_bool, _lr_bound, _lr_float, _lvl_get, _st_rec, _xr_bool, _xr_bound, _xr_float, _xr_from_state, _xr_hash
.weak_definition \f
FN \f
    bl _abort
.endr

; ---- helpers

; crit_of(cstr advancement, cstr criterion) -> w0. Both have to exist
crit_of:
    ENTER
    mov x19, x0
    mov x20, x1
    CKCALL _adv_find
    mov w21, w0
    tbnz w0, #31, 8f
    mov x1, x20
    CKCALL _adv_criterion
    tbnz w0, #31, 8f
    LEAVE
8:  mov x0, x19
    bl _puts
    mov x0, x20
    bl _puts
    mov x0, #0
    CHECK "the test names something that is not there", x21
    mov w0, #0
    LEAVE
.macro HAS adv, crit
    CSTR x0, "\adv"
    CSTR x1, "\crit"
    bl crit_of
    CKCALL _adv_has
    cmp x0, #0
    cset x0, ne
    CHECK "granted: \adv \crit", #0
.endm
.macro HASNT adv, crit
    CSTR x0, "\adv"
    CSTR x1, "\crit"
    bl crit_of
    CKCALL _adv_has
    cmp x0, #0
    cset x0, eq
    CHECK "not granted: \adv \crit", #0
.endm
.macro REG r, reg, name                         ; a number by its name
    CSTR x0, "minecraft:\reg"
    CSTR x1, "minecraft:\name"
    bl reg
    mov \r, w0
.endm
reg:
    ENTER
    mov x19, x1
    bl _reg_find
    mov w20, w0
    tbz w0, #31, 1f
    mov x0, x19
    bl _puts
1:  mvn w0, w20
    lsr w0, w0, #31
    CHECK "a name of the registry", x20
    mov w0, w20
    LEAVE
.macro MOB i, name                              ; entity i, where the player is
    REG w1, entity_type, \name
    mov w0, #\i
    bl mob
.endm
mob:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w9, #EN_SIZE
    ADR x21, ents
    umaddl x21, w19, w9, x21
    mov x0, x21
    mov x1, #EN_SIZE
    bl _bzero
    add w9, w19, #1
    str w9, [x21, #EN_ID]
    str w20, [x21, #EN_TYPE]
    ADR x9, pl
    ldp q0, q1, [x9, #PL_POS]
    str q0, [x21, #EN_POS]
    str d1, [x21, #EN_POS+16]
    mov x0, x21
    LEAVE
.macro E r, i
    ADR \r, ents+\i*EN_SIZE
.endm
.macro ITEM name, i=0                           ; one[i] = one of that
    REG w1, item, \name
    ADR x0, one+\i*SK_SIZE
    bl item1
.endm
item1:
    ENTER
    mov x19, x0
    mov w20, w1
    bl _item_clear
    mov w9, #1
    stp w20, w9, [x19, #SK_ITEM]
    str wzr, [x19, #SK_DAMAGE]
    mov x0, x19
    LEAVE
.macro STATE name                               ; w0 = the default state
    CSTR x0, "minecraft:\name"
    bl state
.endm
state:
    ENTER
    bl _block_by_name
    mov w19, w0
    mvn w0, w0
    lsr w0, w0, #31
    CHECK "a block", x19
    mov w0, w19
    LEAVE
; empty(): a new world, no file, one tick done
empty:
    ENTER
    CSTR x0, "build/t_advance/w/players/advancements/01234567-89ab-cdef-fedc-ba9876543210.json"
    bl _unlink
.irp a, pl, lvl, vt, known
    ADR x0, \a
    mov x1, #1024
    bl _bzero
.endr
    mov w19, #0
1:  ADR x0, iv
    add x0, x0, x19, lsl #5
    bl _item_clear
    add w19, w19, #1
    cmp w19, #IV_N
    b.lo 1b
    ADR x9, iv
    str wzr, [x9, #IV_SELECTED]
.irp a, learned, xp, blk, rides, lines, _adv_queued, _adv_quiet, _sv_open, bio
    STV wzr, \a
.endr
    STV xzr, looks
    STV xzr, fall
    mov w9, #1
    ADR x10, _sv_rules
    str w9, [x10, #12]
    fmov s0, #20.0
    ADR x9, vt
    str s0, [x9, #VT_HEALTH]
    CSTR x0, "Player"
    CKCALL _adv_open
    cmp w0, #0
    cset x0, eq
    CHECK "no file is no progress", #0
    bl tick
    LEAVE
tick:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, pl
    ADR x1, lvl
    ADR x2, iv
    ADR x3, vt
    CKCALL _adv_tick
    ldp x29, x30, [sp], #16
    ret
; ticks(w0 n)
ticks:
    ENTER
    mov w19, w0
1:  bl tick
    sub w19, w19, #1
    cbnz w19, 1b
    LEAVE
; slot(w0 slot, w1 item, w2 count)
slot:
    ENTER
    ADR x19, iv
    ubfiz x9, x0, #5, #32
    add x19, x19, x9
    mov w20, w1
    mov w21, w2
    mov x0, x19
    bl _item_clear
    stp w20, w21, [x19, #SK_ITEM]
    LEAVE
; at(d0, d1, d2): the player stands there
stand:
    ADR x9, pl
    stp d0, d1, [x9, #PL_POS]
    str d2, [x9, #PL_POS+16]
    ret
.macro STAND x, y, z
    MOV64 x9, \x
    MOV64 x10, \y
    MOV64 x11, \z
    scvtf d0, x9
    scvtf d1, x10
    scvtf d2, x11
    bl stand
.endm
; effect(w0 effect, w1 ticks): one more
effect:
    ADR x9, vt
    ldr w10, [x9, #VT_NEFF]
    add w11, w10, #1
    str w11, [x9, #VT_NEFF]
    add x9, x9, #VT_EFF
    mov w11, #EI_SIZE
    umaddl x9, w10, w11, x9
    stp w0, wzr, [x9]
    stp w1, wzr, [x9, #8]
    ret

FN _main
    ENTER 32
    CSTR x0, "PACK"
    bl _getenv
    CSTR x9, "build/pack/26.4.1.pack"
    cmp x0, #0
    csel x0, x9, x0, eq
    bl _blocks_init
    cmp w0, #0
    cset x0, eq
    CHECK "the pack", x0
    bl _recipe_init
    bl _loot_init
    CKCALL _adv_init
    CKCALL _adv_count
    mov w19, w0
    cmp w0, #0
    cset x0, ne
    CHECK "it has the row mcasm/advancements", x0
    cbz w19, 1f
    CSTR x0, "build/t_advance/w/players/advancements"
    bl _rt_mkdirs
    bl tables
    bl rewards
    bl gives
    bl files
    bl broken
    bl marks_nbt
    bl hooks
    bl over_time
    bl menus
    bl speed
1:  CKCALL _adv_close
    mov w0, #TR_SLEPT_IN_BED
    CKCALL _adv_player
    LDV w9, av_grants
    CKCALL _adv_save
    cmp w0, #0
    cset x0, eq
    CHECK "nothing is saved without a world", #0
    CSTR x0, "advance"
    bl _t_done
    LEAVE

; ---------------------------------------------------------------- the tables
tables:
    ENTER
    CKCALL _adv_count
    mov w19, w0
    mov w20, #0
    mov w26, #0                                 ; roots
    mov w27, #0                                 ; children
1:  mov w0, w20
    CKCALL _adv_rec
    mov x21, x0
    ldr w0, [x21, #AD_NAME]
    bl _pack_str
    mov x22, x0
    CKCALL _adv_find
    cmp w0, w20
    cset x0, eq
    CHECK "found by its id", x20
    add x0, x22, #10
    CKCALL _adv_find
    cmp w0, w20
    cset x0, eq
    CHECK "found without minecraft:", x20
    ldp w23, w24, [x21, #AD_CRIT]
2:  cbz w24, 3f
    mov w9, w23
    bl crit
    ldr w9, [x10, #CR_ADV]
    cmp w9, w20
    cset x0, eq
    ldr w25, [x10, #CR_NAME]
    CHECK "a criterion knows its advancement", x23
    mov w0, w25
    bl _pack_str
    mov x1, x0
    mov w0, w20
    CKCALL _adv_criterion
    cmp w0, w23
    cset x0, eq
    CHECK "a criterion is found by its name", x23
    add w23, w23, #1
    sub w24, w24, #1
    b 2b
3:  mov w0, w20
    CKCALL _adv_progress
    cmp w0, #0
    ccmp w1, #0, #4, eq
    cset x0, ne
    CHECK "nothing is met before a world is open", x20
    ldr w9, [x21, #AD_RECIPES]
    cbz w9, 4f
    LDV x10, av_row
    ldr w9, [x10, w9, uxtw #2]
    cmp w9, #MAX_NEW
    cset x0, ls
    CHECK "the recipes fit into award()", x20
4:  ldr w9, [x21, #AD_PARENT]
    cmp w9, #0
    cinc w26, w26, eq
    mov w0, w20
    CKCALL _adv_kids
    mov x23, x0
    mov w24, w1
5:  cbz w24, 6f
    ldr w0, [x23], #4
    bl _adv_rec
    ldr w9, [x0, #AD_PARENT]
    sub w9, w9, #1
    cmp w9, w20
    cset x0, eq
    CHECK "a child's parent", x20
    add w27, w27, #1
    sub w24, w24, #1
    b 5b
6:  add w20, w20, #1
    cmp w20, w19
    b.lo 1b
    add w9, w26, w27
    cmp w9, w19
    cset x0, eq
    CHECK "every advancement is a root or somebody's child", x9
.irp n, "", "minecraft:", "minecraft:story/roo", "minecraft:story/root2", "story/root ", "minecraft:zzz", "other:story/root", "minecraft:story"
    CSTR x0, "\n"
    CKCALL _adv_find
    cmn w0, #1
    cset x0, eq
    CHECK "not an advancement: \n", #0
.endr
    CSTR x0, "story/root"
    bl _adv_find
    CSTR x1, "crafting"
    CKCALL _adv_criterion
    cmn w0, #1
    cset x0, eq
    CHECK "not a criterion", #0
    LEAVE

; ---------------------------------------------------------------- what one brings
.macro SAME what, text, name
    ADR x0, \what
    CSTR x1, "\text"
    bl same_line
    CHECK "\name", #0
.endm
same_line:
    ENTER
    mov x19, x0
    bl _strcmp
    cbz w0, 1f
    mov x0, x19
    bl _puts
    mov x0, #0
    LEAVE
1:  mov x0, #1
    LEAVE
.macro IS var, n, name
    LDV w9, \var
    cmp w9, #\n
    cset x0, eq
    CHECK "\name", x9
.endm
.macro GRANT adv, n, crit=-1
    CSTR x0, "\adv"
    bl _adv_find
    mov w1, #\crit
    CKCALL _adv_grant
    cmp w0, #\n
    cset x0, eq
    CHECK "grant \adv", x0
.endm
rewards:
    ENTER
    bl empty
    ADR x9, _ui
    CSTR x10, "Anna"
    str x10, [x9, #UI_NAME]
    STV wzr, learned
    STV wzr, _adv_queued
    GRANT "story/mine_stone", 1
    IS lines, 1, "a line in the chat"
    SAME line, "chat.type.advancement.task|Anna|\302\247achat.square_brackets|advancements.story.mine_stone.title|\302\247r", "the line of a task"
    IS _adv_queued, 1, "a toast"
    ADR x9, _adv_queue
    ldp w19, w20, [x9]
    CSTR x0, "story/mine_stone"
    bl _adv_find
    cmp w0, w20
    ccmp w19, #0, #0, eq
    cset x0, eq
    CHECK "the toast names it", x20
    CSTR x0, "story/mine_stone"
    bl _adv_find
    CKCALL _adv_done
    CHECK "it is done", x0
    GRANT "story/mine_stone", 0
    IS lines, 1, "not twice"
    ; a challenge with experience
    GRANT "adventure/kill_all_mobs", 42
    SAME line, "chat.type.advancement.challenge|Anna|\302\2475chat.square_brackets|advancements.adventure.kill_all_mobs.title|\302\247r", "the line of a challenge"
    IS xp, 100, "its experience"
    GRANT "nether/create_full_beacon", 1
    SAME line, "chat.type.advancement.goal|Anna|\302\247achat.square_brackets|advancements.nether.create_full_beacon.title|\302\247r", "the line of a goal"
    ; revoke
    CSTR x0, "adventure/kill_all_mobs"
    bl _adv_find
    mov w19, w0
    mov w1, #-1
    CKCALL _adv_revoke
    cmp w0, #42
    cset x0, eq
    CHECK "revoke says how many", x0
    mov w0, w19
    CKCALL _adv_done
    eor w0, w0, #1
    CHECK "it is not done any more", x0
    mov w0, w19
    mov w1, #-1
    CKCALL _adv_revoke
    cmp w0, #0
    cset x0, eq
    CHECK "nothing left to revoke", x0
    ; the game rule, and quiet
    ADR x9, _sv_rules
    str wzr, [x9, #12]
    STV wzr, lines
    STV wzr, _adv_queued
    GRANT "story/smelt_iron", 1
    IS lines, 0, "the game rule forbids the line"
    IS _adv_queued, 1, "but not the toast"
    mov w9, #1
    STV w9, _adv_quiet
    GRANT "story/iron_tools", 1
    IS _adv_queued, 1, "no toast while it is quiet"
    STV wzr, _adv_quiet
    ; a hidden root without toast or line
    GRANT "story/root", 1
    IS lines, 0, "a root is not announced"
    ; recipes: a toast each, and the criteria that wait for them
    ADR x9, _sv_rules
    mov w10, #1
    str w10, [x9, #12]
    STV wzr, learned
    STV wzr, _adv_queued
    GRANT "recipes/building_blocks/stone_bricks", 2
    IS learned, 1, "the recipe is learned"
    IS _adv_queued, 1, "a toast for the recipe"
    IS lines, 0, "no line for a recipe"
    CSTR x0, "minecraft:stone_bricks"
    bl _recipe_find
    ADR x9, _adv_queue
    ldp w10, w11, [x9]
    cmp w10, #1
    ccmp w11, w0, #0, eq
    cset x0, eq
    CHECK "the toast names the recipe", x11
    ; the same recipe by /recipe give
    bl empty
    CSTR x0, "minecraft:stone_bricks"
    bl _recipe_find
    str w0, [sp, #-16]!
    mov x0, sp
    mov w1, #1
    CKCALL _adv_recipes
    add sp, sp, #16
    HAS "recipes/building_blocks/stone_bricks", "has_the_recipe"
    LEAVE

; ---------------------------------------------------------------- what is taken from a result
.zerofill __DATA,__bss,cuts,64*4,2
; taught(w0 recipe) -> is it learned
taught:
    ADR x9, known
    lsr w10, w0, #3
    ldrb w9, [x9, x10]
    and w10, w0, #7
    lsr w9, w9, w10
    and w0, w9, #1
    ret
stations:
    ENTER
    bl empty
    ; a smithing table: the recipe is worked out from the three inputs
    ITEM coast_armor_trim_smithing_template, 0
    ITEM iron_chestplate, 1
    ITEM diamond, 2
    ADR x0, one
    mov w1, #3
    mov w2, #0
    CKCALL _adv_station
    HAS "adventure/trim_with_any_armor_pattern", "armor_trimmed_minecraft:coast_armor_trim_smithing_template_smithing_trim"
    ITEM dirt, 2                                ; makes nothing
    ADR x0, one
    mov w1, #3
    mov w2, #0
    CKCALL _adv_station
    ; a stonecutter: the third of what stone gives, and only that
    ITEM stone, 0
    ADR x0, one
    ADR x1, cuts
    mov w2, #64
    bl _recipe_stonecut
    mov w19, w0
    cmp w0, #3
    cset x0, hi
    CHECK "stone is cut into several things", x11
    ADR x20, cuts
    STV wzr, learned
    ADR x0, one
    mov w1, #1
    mov w2, w19                                 ; none of them
    CKCALL _adv_station
    IS learned, 0, "no recipe behind the last"
    ADR x0, one
    mov w1, #1
    mov w2, #2
    CKCALL _adv_station
    IS learned, 1, "a cut teaches one recipe"
    ldr w0, [x20, #8]
    bl taught
    CHECK "the one that was chosen", x11
    ldr w0, [x20, #4]
    bl taught
    eor w0, w0, #1
    CHECK "not the one before it", x11
    ADR x0, one
    mov w1, #1
    mov w2, #2
    CKCALL _adv_station
    IS learned, 1, "again teaches nothing"
    ; several at once, some known: a furnace
    ldr w9, [x20, #8]
    str w9, [x20, #12]
    mov x0, x20
    mov w1, #4
    CKCALL _adv_teach
    cmp w0, #2
    cset x0, eq
    CHECK "two of the four were new", x11
    IS learned, 3, "and are learned"
    LEAVE

; ---------------------------------------------------------------- the gives of the real server
gives:
    ENTER 16
    CSTR x0, "build/t_advance/ref/give.bin"
    mov x1, sp
    bl _rt_read_file
    cbz x0, 99f
    add x19, x0, #4
    ldr w20, [x0]
    mov w27, #0                                 ; the case
1:  cmp w27, w20
    b.hs 9f
    bl empty
    LDV x21, av_when
    LDV w28, av_grants
    ADR x0, before                              ; the start brings some by itself
    mov x1, x21
    LDV x9, av_row
    ldr w2, [x9, #AH_NCRIT]
    lsl x2, x2, #2
    bl _memcpy
    mov w0, #0
    ldr w1, [x19], #4
    mov w2, #1
    bl slot
    bl tick
    ldr w24, [x19], #4
    mov w26, #0
3:  cmp w26, w24
    b.hs 4f
    ldr w9, [x19], #4
    add w26, w26, #1
    ldr w9, [x21, w9, uxtw #2]
    cmp w9, #0
    cset x0, ne
    ldur w25, [x19, #-4]
    CHECK "the server granted it for the item", x25
    b 3b
4:  ; and nothing else. The server is silent about one that has a display and is neither done nor visible yet
    mov w26, #0
    mov w23, #0
41: LDV x9, av_row
    ldr w9, [x9, #AH_NCRIT]
    cmp w23, w9
    b.hs 5f
    ldr w10, [x21, w23, uxtw #2]
    ADR x9, before
    ldr w11, [x9, w23, uxtw #2]
    cmp w10, w11
    b.eq 43f
    add w26, w26, #1
    mov w9, w23
    bl crit
    ldr w25, [x10, #CR_ADV]
    mov w0, w25
    bl _adv_done
    cbnz w0, 43f
    mov w0, w25
    bl _adv_rec
    ldr w9, [x0, #AD_FLAGS]
    tst w9, #ADF_DISPLAY
    b.eq 43f
    LDV w9, silent
    add w9, w9, #1
    STV w9, silent
    sub w26, w26, #1
43: add w23, w23, #1
    b 41b
5:  ; some of what the server did tell may be of that kind too
    cmp w26, w24
    cset x0, ls
    CHECK "as many as the server", x27
    add w27, w27, #1
    b 1b
9:  LDV w9, silent
    CSTR x0, "%d gives of the real server, %d criteria of advancements that may be unseen\n"
    stp x27, x9, [sp, #-16]!
    bl _printf
    add sp, sp, #16
99: LEAVE

; ---------------------------------------------------------------- files
.macro HERE r
    CSTR \r, "build/t_advance/w/players/advancements/01234567-89ab-cdef-fedc-ba9876543210.json"
.endm
; trip(x0 text, x1 length, w2 index): written, opened, written back: the same bytes, both by _adv_json and by _adv_save
trip:
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov w21, w2
    HERE x0
    mov x1, x19
    mov x2, x20
    bl _rt_write_file
    CSTR x0, "Player"
    CKCALL _adv_open
    CHECK "a file was read", x21
    mov x0, sp
    CKCALL _adv_json
    mov x22, x0
    ldr x9, [sp]
    cmp x9, x20
    b.ne 1f
    mov x1, x19
    mov x2, x20
    bl _memcmp
    cmp w0, #0
1:  cset x0, eq
    cbnz x0, 2f
    CSTR x0, "build/t_advance/w/differs.json"
    mov x1, x22
    ldr x2, [sp]
    bl _rt_write_file
    mov x0, #0
2:  CHECK "the file comes back byte for byte", x21
    mov x0, x22
    bl _rt_free
    HERE x0
    bl _unlink
    CKCALL _adv_save
    cmp w0, #0
    cset x0, eq
    CHECK "saved", x21
    HERE x0
    mov x1, sp
    bl _rt_read_file
    mov x22, x0
    cbz x0, 3f
    ldr x9, [sp]
    cmp x9, x20
    b.ne 3f
    mov x1, x19
    mov x2, x20
    bl _memcmp
    cmp w0, #0
    cset x0, eq
    b 4f
3:  mov x0, #0
4:  CHECK "what was saved is the same", x21
    LEAVE
files:
    ENTER 96
    mov w19, #0
1:  str x19, [sp, #-16]!
    add x0, sp, #32
    mov x1, #64
    CSTR x2, "build/t_advance/real/%d.json"
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #16
    mov x1, sp
    bl _rt_read_file
    cbz x0, 2f
    ldr x1, [sp]
    mov w2, w19
    bl trip
    add w19, w19, #1
    b 1b
2:  str x19, [sp, #-16]!
    CSTR x0, "%d files of the real game\n"
    bl _printf
    add sp, sp, #16
    LEAVE

; read_as(x0 text, x1 what it is to become, w2 1 = as it is)
.macro FILE in, out
    CSTR x0, "\in"
    CSTR x1, "\out"
    mov w2, #\@
    bl read_as
.endm
read_as:
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov w21, w2
    bl _strlen
    mov x2, x0
    HERE x0
    mov x1, x19
    bl _rt_write_file
    CSTR x0, "Player"
    CKCALL _adv_open
    CHECK "read", x21
    mov x0, sp
    CKCALL _adv_json
    mov x22, x0
    ldr x9, [sp]
    strb wzr, [x22, x9]
    mov x1, x20
    bl same_line
    CHECK "the text it is written as", x21
    LEAVE
broken:
    ENTER 16
    FILE "{\"DataVersion\":5141}", "{\n  \"DataVersion\": 5141\n}"
    FILE " { } ", "{\n  \"DataVersion\": 5141\n}"
    ; what nobody knows stays: an advancement, a criterion of a known one; an unknown one is never done
    FILE "{\"zz:mine\":{\"criteria\":{\"b\":\"2020-01-01 00:00:00 +0000\",\"a\":\"x\"},\"done\":true},\"minecraft:story/root\":{\"done\":false,\"criteria\":{\"crafting_table\":\"2021-02-03 04:05:06 +0000\",\"gone\":\"y\"}},\"DataVersion\":1}", "{\n  \"DataVersion\": 5141,\n  \"minecraft:story/root\": {\n    \"criteria\": {\n      \"crafting_table\": \"2021-02-03 04:05:06 +0000\",\n      \"gone\": \"y\"\n    },\n    \"done\": true\n  },\n  \"zz:mine\": {\n    \"criteria\": {\n      \"a\": \"x\",\n      \"b\": \"2020-01-01 00:00:00 +0000\"\n    },\n    \"done\": false\n  }\n}"
    ; shapes that are no advancements, escapes, a date that is no text
    FILE "{\"a\":[1,{\"b\":\"}\"}],\"b\":null,\"c\":{\"criteria\":[\"x\"],\"done\":1},\"d\":{\"x\":{},\"criteria\":{\"q\\\"r\":\"s\\\\\\\"t\",\"n\":5}}}", "{\n  \"DataVersion\": 5141,\n  \"d\": {\n    \"criteria\": {\n      \"n\": \"\",\n      \"q\\\"r\": \"s\\\\\\\"t\"\n    },\n    \"done\": false\n  }\n}"
    ; damaged: under another name, and progress starts again
    HERE x0
    CSTR x1, "{\"minecraft:story/root\":{\"criteria\""
    mov x2, #34
    bl _rt_write_file
    CSTR x0, "Player"
    CKCALL _adv_open
    cmp w0, #0
    cset x0, eq
    CHECK "a damaged file is not read", x0
    HERE x0
    mov w1, #0
    bl kind
    cmp w0, #0
    cset x0, eq
    CHECK "it stands under another name", x0
    CKCALL _adv_save
    HERE x0
    mov w1, #0
    bl kind
    cmp w0, #1
    cset x0, eq
    CHECK "a new one is saved", x0
    ; a folder in its place: nothing is read and nothing written
    HERE x0
    bl _unlink
    HERE x0
    mov w1, #0755
    bl _mkdir
    CSTR x0, "Player"
    CKCALL _adv_open
    CKCALL _adv_save
    HERE x0
    mov w1, #0
    bl kind
    cmn w0, #1
    cset x0, eq
    CHECK "what is no file is left alone", x0
    HERE x0
    bl _rmdir
    ; the file of an old version, by the player's name
    CSTR x0, "build/t_advance/w/players/advancements/anna.json"
    CSTR x1, "{\"minecraft:story/root\":{\"criteria\":{\"crafting_table\":\"d\"},\"done\":true}}"
    mov x19, x1
    mov x20, x0
    mov x0, x1
    bl _strlen
    mov x2, x0
    mov x0, x20
    mov x1, x19
    bl _rt_write_file
    CSTR x0, "../anna"
    CKCALL _adv_open
    cmp w0, #0
    cset x0, eq
    CHECK "a name that is no file name", x0
    CSTR x0, "anna"
    CKCALL _adv_open
    CHECK "the file by name was moved and read", x0
    CSTR x0, "story/root"
    bl _adv_find
    CKCALL _adv_done
    CHECK "with what stood in it", x0
    LEAVE

; ---------------------------------------------------------------- the player's compound
.macro NEAR d, v, name
    fmov d1, \v
    fcmp \d, d1
    cset x0, eq
    CHECK "\name", #0
.endm
marks_nbt:
    ENTER NW_SIZE+2*NV_SIZE
    bl empty
    mov w0, #0
    mov w1, #1
    ADR x2, place1
    CKCALL _adv_dimension
    ADR x0, place1
    mov x1, #0
    CKCALL _adv_blast
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CKCALL _adv_nbt_write
    mov x0, sp
    bl _nbtw_end
    CSTR x0, "Player"
    bl _adv_open
    LDV w9, av_marks
    cmp w9, #0
    cset x0, eq
    CHECK "a new world has no marks", x9
.irp a, av_nether, av_blast
    ADR x9, \a
    stp xzr, xzr, [x9]
    str xzr, [x9, #16]
.endr
    ldp x1, x2, [sp]
    add x0, sp, #NW_SIZE
    bl _nbtr_root
    add x0, sp, #NW_SIZE
    CKCALL _adv_nbt_read
    LDV w9, av_marks
    cmp w9, #MA_NETHER | MA_BLAST
    cset x0, eq
    CHECK "both places are back", x9
.irp a, av_nether, av_blast
    ADR x0, \a
    ADR x1, place1
    mov x2, #24
    bl _memcmp
    cmp w0, #0
    cset x0, eq
    CHECK "where \a was", #0
.endr
    ; the turn of a guest: nothing of it is the host's
    mov w0, #1
    CKCALL _adv_hold
    ADR x0, one                         ; any other place
    mov x1, #0
    CKCALL _adv_blast
    ldr x19, [sp, #NW_LEN]
    mov x0, sp
    CKCALL _adv_nbt_write
    ldr x9, [sp, #NW_LEN]
    cmp x9, x19
    cset x0, eq
    CHECK "a guest's compound gets no places", x9
    add x0, sp, #NW_SIZE                ; his has none: they stay all the same
    movi v0.2d, #0
    str q0, [sp, #NW_SIZE+NV_SIZE]
    add x0, sp, #NW_SIZE+NV_SIZE
    CKCALL _adv_nbt_read
    ITEM lava_bucket
    ADR x1, one
    mov w0, #TR_FILLED_BUCKET
    CKCALL _adv_item
    LDV x9, av_pl
    cmp x9, #0
    cset x0, eq
    CHECK "nobody to count for", #0
    mov w0, #0
    CKCALL _adv_hold
    LDV w9, av_marks
    cmp w9, #MA_NETHER | MA_BLAST
    cset x0, eq
    CHECK "the host's marks stay", x9
    ADR x0, av_blast
    ADR x1, place1
    mov x2, #24
    bl _memcmp
    cmp w0, #0
    cset x0, eq
    CHECK "and where he was thrown", #0
    LDV w9, av_on
    cmp w9, #1
    cset x0, eq
    CHECK "his world counts again", x9
    mov x0, sp
    bl _nbtw_free
    ; a compound without them
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "entered_nether_pos"
    CSTR x2, "no list"
    bl _nbtw_string
    mov x0, sp
    bl _nbtw_end
    ldp x1, x2, [sp]
    add x0, sp, #NW_SIZE
    bl _nbtr_root
    add x0, sp, #NW_SIZE
    CKCALL _adv_nbt_read
    LDV w9, av_marks
    cmp w9, #0
    cset x0, eq
    CHECK "no places", x9
    mov x0, sp
    bl _nbtw_free
    LEAVE

; ---------------------------------------------------------------- the hooks
.macro PLAYER_HOOK tr, adv, crit
    HASNT "\adv", "\crit"
    mov w0, #\tr
    CKCALL _adv_player
    HAS "\adv", "\crit"
.endm
.macro ITEM_HOOK tr, item, adv, crit
    ITEM stick
    mov x1, x0
    mov w0, #\tr
    CKCALL _adv_item
    HASNT "\adv", "\crit"
    ITEM \item
    mov x1, x0
    mov w0, #\tr
    CKCALL _adv_item
    HAS "\adv", "\crit"
.endm
.macro ENTITY_HOOK tr, mob, adv, crit
    MOB 0, pig
    mov x1, x0
    mov w0, #\tr
    CKCALL _adv_entity
    HASNT "\adv", "\crit"
    MOB 0, \mob
    mov x1, x0
    mov w0, #\tr
    CKCALL _adv_entity
    HAS "\adv", "\crit"
.endm
.macro PAIR_HOOK tr, item, mob, adv, crit, wrong=pig
    MOB 0, \wrong
    ITEM \item
    mov x1, x0
    E x2, 0
    mov w0, #\tr
    CKCALL _adv_item_entity
    HASNT "\adv", "\crit"
    MOB 0, \mob
    ADR x1, one
    E x2, 0
    mov w0, #\tr
    CKCALL _adv_item_entity
    HAS "\adv", "\crit"
.endm
hooks:
    ENTER 32
    bl empty
    PLAYER_HOOK TR_SLEPT_IN_BED, "adventure/sleep_in_bed", "slept_in_bed"
    PLAYER_HOOK TR_HERO_OF_THE_VILLAGE, "adventure/hero_of_the_village", "hero_of_the_village"
    PLAYER_HOOK TR_AVOID_VIBRATION, "adventure/avoid_vibration", "avoid_vibration"
    mov w0, #TR_STARTED_RIDING
    CKCALL _adv_player
    HASNT "husbandry/ride_a_boat_with_a_goat", "ride_a_boat_with_a_goat"
    MOB 0, oak_boat
    MOB 1, goat
    mov w9, #1
    STV w9, rides
    PLAYER_HOOK TR_STARTED_RIDING, "husbandry/ride_a_boat_with_a_goat", "ride_a_boat_with_a_goat"
    STV wzr, rides
    ITEM_HOOK TR_CONSUME_ITEM, apple, "husbandry/balanced_diet", "apple"
    ITEM_HOOK TR_USED_TOTEM, totem_of_undying, "adventure/totem_of_undying", "used_totem"
    ITEM_HOOK TR_SHOT_CROSSBOW, crossbow, "adventure/ol_betsy", "shot_crossbow"
    ITEM_HOOK TR_FILLED_BUCKET, cod_bucket, "husbandry/tactical_fishing", "cod_bucket"
    ITEM_HOOK TR_FISHING_ROD_HOOKED, salmon, "husbandry/fishy_business", "salmon"
    HASNT "nether/brew_potion", "potion"
    ITEM stick
    mov x1, x0
    mov w0, #TR_BREWED_POTION
    CKCALL _adv_item
    HAS "nether/brew_potion", "potion"
    ADR x1, one
    mov w0, #TR_ENCHANTED_ITEM
    CKCALL _adv_item
    HAS "story/enchant_item", "enchanted_item"
    MOB 2, parrot
    STV x0, looks
    ITEM_HOOK TR_USING_ITEM, spyglass, "adventure/spyglass_at_parrot", "spyglass_at_parrot"
    HASNT "adventure/spyglass_at_ghast", "spyglass_at_ghast"
    STV xzr, looks
    ; durability
    ITEM warped_fungus_on_a_stick
    mov w1, #1
    CKCALL _adv_durability
    HASNT "nether/ride_strider", "used_warped_fungus_on_a_stick"
    MOB 0, strider
    mov w9, #1
    STV w9, rides
    ADR x0, one
    mov w1, #1
    CKCALL _adv_durability
    HAS "nether/ride_strider", "used_warped_fungus_on_a_stick"
    STV wzr, rides
    ; entities
    ENTITY_HOOK TR_TAME_ANIMAL, cat, "husbandry/complete_catalogue", "minecraft:tabby"
    HASNT "husbandry/complete_catalogue", "minecraft:black"
    ENTITY_HOOK TR_SUMMONED_ENTITY, iron_golem, "adventure/summon_iron_golem", "summoned_golem"
    E x1, 0
    mov w0, #TR_CURED_ZOMBIE_VILLAGER
    CKCALL _adv_entity
    HAS "story/cure_zombie_villager", "cured_zombie"
    PAIR_HOOK TR_PLAYER_INTERACTED_WITH_ENTITY, brush, armadillo, "adventure/brush_armadillo", "brush_armadillo"
    PAIR_HOOK TR_THROWN_ITEM_PICKED_UP_BY_ENTITY, gold_ingot, piglin, "nether/distract_piglin", "distract_piglin"
    PAIR_HOOK TR_THROWN_ITEM_PICKED_UP_BY_PLAYER, stick, allay, "husbandry/allay_deliver_item_to_player", "allay_deliver_item_to_player"
    PAIR_HOOK TR_PLAYER_SHEARED_EQUIPMENT, wolf_armor, wolf, "husbandry/remove_wolf_armor", "remove_wolf_armor"
    ADR x1, one
    E x2, 0
    mov w0, #TR_VILLAGER_TRADE
    CKCALL _adv_item_entity
    HAS "adventure/trade", "traded"
    HASNT "adventure/trade_at_world_height", "trade_at_world_height"
    STAND 0, 319, 0
    ADR x1, one
    E x2, 0
    mov w0, #TR_VILLAGER_TRADE
    CKCALL _adv_item_entity
    HAS "adventure/trade_at_world_height", "trade_at_world_height"
    STAND 0, 0, 0
    ; numbers
    mov w0, #TR_CONSTRUCT_BEACON
    mov w1, #3
    CKCALL _adv_num
    HAS "nether/create_beacon", "beacon"
    HASNT "nether/create_full_beacon", "beacon"
    mov w0, #TR_CONSTRUCT_BEACON
    mov w1, #4
    CKCALL _adv_num
    HAS "nether/create_full_beacon", "beacon"
    mov w0, #TR_SPEAR_MOBS
    mov w1, #4
    CKCALL _adv_num
    HASNT "adventure/spear_many_mobs", "spear_many_mobs"
    mov w0, #TR_SPEAR_MOBS
    mov w1, #5
    CKCALL _adv_num
    HAS "adventure/spear_many_mobs", "spear_many_mobs"
    ; a target from 30 blocks away
    MOB 0, arrow
    mov w1, #15
    CKCALL _adv_target
    HASNT "adventure/bullseye", "bullseye"
    STAND 30, 0, 0
    E x0, 0
    mov w1, #14
    CKCALL _adv_target
    HASNT "adventure/bullseye", "bullseye"
    E x0, 0
    mov w1, #15
    CKCALL _adv_target
    HAS "adventure/bullseye", "bullseye"
    STAND 0, 0, 0
    ; blocks
    STATE note_block
    STV w0, blk
    ITEM cake
    mov x4, x0
    mov w0, #TR_ALLAY_DROP_ITEM_ON_BLOCK
    mov w1, #1
    mov w2, #2
    mov w3, #3
    CKCALL _adv_block
    HAS "husbandry/allay_deliver_cake_to_note_block", "allay_deliver_cake_to_note_block"
    STATE wheat
    STV w0, blk
    ITEM wheat_seeds
    mov x4, x0
    mov w0, #TR_PLACED_BLOCK
    mov w1, #1
    mov w2, #2
    mov w3, #3
    CKCALL _adv_block
    HAS "husbandry/plant_seed", "wheat"
    HASNT "husbandry/plant_seed", "beetroots"
    ; a click that changed its block: what was there counts too, and only for that click
    STATE waxed_copper_block
    STV w0, blk
    ITEM honeycomb
    mov x4, x0
    mov w0, #TR_ITEM_USED_ON_BLOCK
    mov w1, #1
    mov w2, #2
    mov w3, #3
    CKCALL _adv_block
    HASNT "husbandry/wax_on", "wax_on"
    STATE copper_block
    mov w19, w0
    ITEM honeycomb
    mov x4, x0
    mov w0, #TR_ITEM_USED_ON_BLOCK
    mov w1, #1
    mov w2, #2
    mov w3, #3
    mov w5, w19
    CKCALL _adv_block_was
    HAS "husbandry/wax_on", "wax_on"
    HASNT "husbandry/wax_off", "wax_off"
    STATE copper_block
    STV w0, blk
    ITEM diamond_axe
    mov x4, x0
    mov w0, #TR_ITEM_USED_ON_BLOCK
    mov w1, #1
    mov w2, #2
    mov w3, #3
    CKCALL _adv_block
    HASNT "husbandry/wax_off", "wax_off"
    STATE lodestone
    STV w0, blk
    ITEM compass
    mov x4, x0
    mov w0, #TR_ITEM_USED_ON_BLOCK
    mov w1, #1
    mov w2, #2
    mov w3, #3
    mov w5, #0
    CKCALL _adv_block_was               ; and what is there now
    HAS "adventure/use_lodestone", "use_lodestone"
    ; the tick reports the water one is in
    STATE water
    STV w0, blk
    bl tick
    HASNT "recipes/transportation/oak_boat", "in_water"
    ADR x9, pl
    ldr w10, [x9, #PL_FLAGS]
    orr w10, w10, #PF_INWATER
    str w10, [x9, #PL_FLAGS]
    STATE stone
    STV w0, blk
    bl tick
    HASNT "recipes/transportation/oak_boat", "in_water"
    STATE water
    STV w0, blk
    bl tick
    HAS "recipes/transportation/oak_boat", "in_water"
    ADR x9, pl
    ldr w10, [x9, #PL_FLAGS]
    bic w10, w10, #PF_INWATER
    str w10, [x9, #PL_FLAGS]
    STATE honey_block
    mov w1, w0
    mov w0, #TR_ENTER_BLOCK
    CKCALL _adv_state
    HASNT "end/enter_end_gateway", "entered_end_gateway"
    HASNT "adventure/honey_block_slide", "honey_block_slide"
    STATE honey_block
    mov w1, w0
    mov w0, #TR_SLIDE_DOWN_BLOCK
    CKCALL _adv_state
    HAS "adventure/honey_block_slide", "honey_block_slide"
    STATE end_gateway
    mov w1, w0
    mov w0, #TR_ENTER_BLOCK
    CKCALL _adv_state
    HAS "end/enter_end_gateway", "entered_end_gateway"
    ; a nest with three bees, silk touch or not
    STATE bee_nest
    mov w19, w0
    ITEM diamond_pickaxe
    mov x1, x0
    mov w0, w19
    mov w2, #3
    CKCALL _adv_bees
    HASNT "husbandry/silk_touch_nest", "silk_touch_nest"
    bl silk
    ADR x1, one
    mov w0, w19
    mov w2, #2
    CKCALL _adv_bees
    HASNT "husbandry/silk_touch_nest", "silk_touch_nest"
    ADR x1, one
    mov w0, w19
    mov w2, #3
    CKCALL _adv_bees
    HAS "husbandry/silk_touch_nest", "silk_touch_nest"
    ; kills: by a hand, by its own charge
    REG w20, damage_type, wind_charge
    REG w21, damage_type, player_attack
    MOB 0, breeze
    MOB 1, breeze_wind_charge
    E x1, 0
    mov w0, #TR_PLAYER_KILLED_ENTITY
    mov w2, w21
    mov x3, #1
    CKCALL _adv_killed
    HAS "adventure/kill_a_mob", "minecraft:breeze"
    HASNT "adventure/blowback", "blowback"
    E x1, 0
    mov w0, #TR_PLAYER_KILLED_ENTITY
    mov w2, w20
    E x3, 1
    CKCALL _adv_killed
    HAS "adventure/blowback", "blowback"
    mov w0, #TR_KILL_MOB_NEAR_SCULK_CATALYST
    E x1, 0
    mov w2, w21
    mov x3, #1
    CKCALL _adv_killed
    HAS "adventure/kill_mob_near_sculk_catalyst", "kill_mob_near_sculk_catalyst"
    bl empty                                    ; the root is done by either
    REG w20, damage_type, player_attack
    MOB 0, breeze
    mov x1, x0
    mov w0, #TR_ENTITY_KILLED_PLAYER
    mov w2, w20
    mov x3, #0
    CKCALL _adv_killed
    HAS "adventure/root", "killed_by_something"
    E x1, 0
    mov w0, #TR_PLAYER_KILLED_ENTITY
    mov w2, w20
    mov x3, #1
    CKCALL _adv_killed
    HASNT "adventure/root", "killed_something"
    ; hits
    REG w20, damage_type, arrow
    REG w21, damage_type, mace_smash
    MOB 0, cow
    MOB 1, arrow
    E x0, 0
    mov w1, w20
    E x2, 1
    fmov s0, #2.0
    CKCALL _adv_hurt
    HASNT "adventure/shoot_arrow", "shot_arrow"      ; somebody else's
    E x9, 1
    MOV32 w10, 0x7fffffff
    str w10, [x9, #EN_OWNER]
    E x0, 0
    mov w1, w20
    E x2, 1
    fmov s0, #2.0
    CKCALL _adv_hurt
    HAS "adventure/shoot_arrow", "shot_arrow"
    HASNT "adventure/throw_trident", "shot_trident"
    MOB 1, trident                              ; the entity hears of the player, projectile.s says with what
    E x9, 1
    MOV32 w10, 0x7fffffff
    str w10, [x9, #EN_OWNER]
    REG w22, damage_type, trident
    E x0, 0
    mov w1, w22
    mov x2, #1
    fmov s0, #8.0
    CKCALL _adv_hurt
    HASNT "adventure/throw_trident", "shot_trident"
    E x0, 1
    bl _adv_shot
    E x0, 0
    mov w1, w22
    mov x2, #1
    fmov s0, #8.0
    CKCALL _adv_hurt
    mov x0, #0
    bl _adv_shot
    HAS "adventure/throw_trident", "shot_trident"
    REG w1, item, mace
    mov w0, #0
    mov w2, #1
    bl slot
    E x0, 0
    mov w1, w21
    mov x2, #1
    MOV32 w9, 0x42c60000                        ; 99
    fmov s0, w9
    CKCALL _adv_hurt
    HASNT "adventure/overoverkill", "overoverkill"
    E x0, 0
    mov w1, w21
    mov x2, #1
    MOV32 w9, 0x42c80000                        ; 100
    fmov s0, w9
    CKCALL _adv_hurt
    HAS "adventure/overoverkill", "overoverkill"
    mov w0, w20
    E x1, 1
    fmov s0, #2.0
    mov w2, #0
    CKCALL _adv_hurt_me
    HASNT "story/deflect_arrow", "deflected_projectile"
    mov w0, w20
    E x1, 1
    fmov s0, #2.0
    mov w2, #1
    CKCALL _adv_hurt_me
    HAS "story/deflect_arrow", "deflected_projectile"
    ; one arrow
    MOB 0, phantom
    MOB 1, phantom
    MOB 2, pig
    MOB 3, cow
    MOB 4, sheep
    MOB 5, phantom
    ITEM crossbow
    mov x2, x0
    ADR x0, list
    mov w1, #1
    CKCALL _adv_arrow
    HASNT "adventure/two_birds_one_arrow", "two_birds"
    ADR x0, list
    mov w1, #6
    ADR x2, one
    CKCALL _adv_arrow
    HAS "adventure/two_birds_one_arrow", "two_birds"
    HASNT "adventure/arbalistic", "arbalistic"       ; six, but of four types
    MOB 5, goat
    ADR x0, list
    mov w1, #6
    ADR x2, one
    CKCALL _adv_arrow
    HAS "adventure/arbalistic", "arbalistic"
    ; lightning
    MOB 0, villager
    MOB 6, lightning_bolt
    mov w1, #1
    ADR x2, list
    mov w3, #1
    CKCALL _adv_bolt
    HASNT "adventure/lightning_rod_with_villager_no_fire", "lightning_rod_with_villager_no_fire"
    E x0, 6
    mov w1, #0
    ADR x2, list+8
    mov w3, #1
    CKCALL _adv_bolt
    HASNT "adventure/lightning_rod_with_villager_no_fire", "lightning_rod_with_villager_no_fire"
    E x0, 6
    mov w1, #0
    ADR x2, list
    mov w3, #1
    CKCALL _adv_bolt
    HAS "adventure/lightning_rod_with_villager_no_fire", "lightning_rod_with_villager_no_fire"
    ADR x0, list+8
    mov w1, #1
    CKCALL _adv_channeled
    HASNT "adventure/very_very_frightening", "struck_villager"
    ADR x0, list
    mov w1, #2
    CKCALL _adv_channeled
    HAS "adventure/very_very_frightening", "struck_villager"
    ; breeding: the child counts
    MOB 0, axolotl
    MOB 1, axolotl
    MOB 2, bee
    E x0, 0
    E x1, 1
    mov x2, #0
    CKCALL _adv_bred
    HASNT "husbandry/bred_all_animals", "minecraft:axolotl"
    E x0, 0
    E x1, 1
    E x2, 2
    CKCALL _adv_bred
    HAS "husbandry/bred_all_animals", "minecraft:bee"
    HASNT "husbandry/bred_all_animals", "minecraft:axolotl"
    ; crafting
    CSTR x0, "minecraft:decorated_pot"
    bl _recipe_find
    mov w19, w0
    ITEM angler_pottery_sherd, 0
    ITEM archer_pottery_sherd, 1
    ITEM arms_up_pottery_sherd, 2
    ITEM brick, 3
    mov w0, #TR_RECIPE_CRAFTED
    mov w1, w19
    ADR x2, one
    mov w3, #4
    CKCALL _adv_crafted
    HASNT "adventure/craft_decorated_pot_using_only_sherds", "pot_crafted_using_only_sherds"
    ITEM blade_pottery_sherd, 3
    mov w0, #TR_RECIPE_CRAFTED
    mov w1, w19
    ADR x2, one
    mov w3, #4
    CKCALL _adv_crafted
    HAS "adventure/craft_decorated_pot_using_only_sherds", "pot_crafted_using_only_sherds"
    bl stations
    CSTR x0, "minecraft:crafter"
    bl _recipe_find
    mov w1, w0
    mov w0, #TR_CRAFTER_RECIPE_CRAFTED
    ADR x2, one
    mov w3, #0
    CKCALL _adv_crafted
    HAS "adventure/crafters_crafting_crafters", "crafter_crafted_crafter"
    CSTR x0, "minecraft:archaeology/desert_well"
    bl _loot_find
    CKCALL _adv_loot
    HAS "adventure/salvage_sherd", "desert_well"
    HASNT "adventure/salvage_sherd", "desert_pyramid"
    ; another dimension
    mov w0, #0
    mov w1, #1
    ADR x2, place1
    CKCALL _adv_dimension
    HAS "nether/root", "entered_nether"
    HAS "story/enter_the_nether", "entered_nether"
    HASNT "end/root", "entered_end"
    ; effects by an axolotl
    REG w0, mob_effect, regeneration
    mov w1, #100
    bl effect
    MOB 0, pig
    CKCALL _adv_effects_by
    HASNT "husbandry/kill_axolotl_target", "kill_axolotl_target"
    MOB 0, axolotl
    CKCALL _adv_effects_by
    HAS "husbandry/kill_axolotl_target", "kill_axolotl_target"
    LEAVE
silk:                                           ; silk touch 1 for one[0]
    ENTER NW_SIZE+NV_SIZE
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "minecraft:enchantments"
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "minecraft:silk_touch"
    mov w2, #1
    bl _nbtw_int
    mov x0, sp
    bl _nbtw_end
    mov x0, sp
    bl _nbtw_end
    ldp x1, x2, [sp]
    add x0, sp, #NW_SIZE
    bl _nbtr_root
    ADR x0, one
    add x1, sp, #NW_SIZE
    bl _item_comp_set
    mov x0, sp
    bl _nbtw_free
    LEAVE

; ---------------------------------------------------------------- what the ticks see
; what a tick costs when nothing changes, with a full inventory: said, not checked. The first ticks see the items
speed:
    ENTER 16
    bl empty
    mov w20, #0
1:  REG w1, item, stone
    ADR x0, iv
    add x0, x0, x20, lsl #5
    bl item1
    add w20, w20, #1
    cmp w20, #36
    b.lo 1b
    mov w0, #40
    bl ticks
    mov w0, #4
    bl _clock_gettime_nsec_np
    mov x19, x0
    MOV32 w21, 100000
2:  ADR x0, pl
    ADR x1, lvl
    ADR x2, iv
    ADR x3, vt
    bl _adv_tick
    subs w21, w21, #1
    b.ne 2b
    mov w0, #4
    bl _clock_gettime_nsec_np
    sub x0, x0, x19
    MOV32 w9, 100000
    udiv x0, x0, x9
    str x0, [sp, #-16]!
    CSTR x0, "%lld ns for a tick in which nothing changes\n"
    bl _printf
    add sp, sp, #16
    LEAVE
over_time:
    ENTER
    ; levitation: 50 blocks up while it lasts
    bl empty
    REG w0, mob_effect, levitation
    mov w1, #-1
    bl effect
    STAND 0, 10, 0
    bl tick
    STAND 0, 59, 0
    bl tick
    HASNT "end/levitate", "levitated"
    ADR x9, vt                                  ; it ends, and begins again from here
    str wzr, [x9, #VT_NEFF]
    bl tick
    REG w0, mob_effect, levitation
    mov w1, #-1
    bl effect
    bl tick
    STAND 0, 70, 0
    bl tick
    HASNT "end/levitate", "levitated"
    STAND 0, 109, 0
    bl tick
    HAS "end/levitate", "levitated"
    ; a fall from the top of the world to its bottom
    bl empty
    STAND 0, 320, 0
    fmov d0, #1.0
    STV d0, fall
    bl tick
    STAND 0, -60, 0
    bl tick
    HASNT "adventure/fall_from_world_height", "fall_from_world_height"
    STV xzr, fall
    bl tick
    HAS "adventure/fall_from_world_height", "fall_from_world_height"
    bl empty                                    ; the same without surviving it
    STAND 0, 320, 0
    fmov d0, #1.0
    STV d0, fall
    bl tick
    STAND 0, -60, 0
    STV xzr, fall
    ADR x9, vt
    str wzr, [x9, #VT_HEALTH]
    bl tick
    HASNT "adventure/fall_from_world_height", "fall_from_world_height"
    ; a wind charge throws the player up, who falls from more than 7 blocks above it
.irp up, 6, 7
    bl empty
    STAND 0, 64, 0
    MOB 0, wind_charge
    ADR x9, pl
    add x0, x9, #PL_POS
    E x1, 0
    CKCALL _adv_blast
    E x0, 0                                     ; it is gone
    mov x1, #EN_SIZE
    bl _bzero
    STAND 0, 64+\up, 0
    fmov d0, #1.0
    STV d0, fall
    bl tick
.if \up == 7
    HAS "adventure/who_needs_rockets", "who_needs_rockets"
.else
    HASNT "adventure/who_needs_rockets", "who_needs_rockets"
.endif
.endr
    ; a strider in the lava of the overworld
    bl empty
    MOB 0, strider
    MOV32 w9, EF2_INLAVA
    str w9, [x0, #EN_FLAGS]
    mov w9, #1
    STV w9, rides
    STAND 0, 64, 0
    bl tick
    STAND 49, 64, 0
    bl tick
    HASNT "nether/ride_strider_in_overworld_lava", "ride_entity_distance"
    STAND 50, 64, 0
    bl tick
    HAS "nether/ride_strider_in_overworld_lava", "ride_entity_distance"
    ; 7,000 blocks through the Nether
    bl empty
    STAND 0, 64, 0
    mov w0, #0
    mov w1, #1
    ADR x2, pl+PL_POS
    CKCALL _adv_dimension
    mov w9, #1
    ADR x10, lvl
    str w9, [x10, #LVL_DIM]
    STAND 875, 64, 0
    bl tick
    HASNT "nether/fast_travel", "travelled"
    ADR x10, lvl
    str wzr, [x10, #LVL_DIM]
    STAND 7000, 64, 0
    bl tick
    HAS "nether/fast_travel", "travelled"
    ; all effects at once, seen by the tick
    bl empty
    LDV x19, av_row
    CSTR x0, "nether/all_potions"
    CSTR x1, "all_effects"
    bl crit_of
    mov w9, w0
    bl crit
    ldr w9, [x10, #CR_ARG]
    add x20, x19, w9, uxtw #2                   ; OP_EFFECTS, a set {n, ids}
    mov w21, #0
    REG w22, mob_effect, absorption             ; not one of them
    ADR x23, vt
1:  mov w0, w21
    CSTR x1, "minecraft:mob_effect"
    cmp w21, w22
    b.eq 2f
    mov w0, w21
    mov w1, #200
    bl effect
2:  add w21, w21, #1
    CSTR x0, "minecraft:mob_effect"
    mov w1, w21
    bl _reg_name
    cbnz x0, 1b
    bl tick
    HAS "nether/all_potions", "all_effects"
    HASNT "nether/all_effects", "all_effects"
    ; biomes: every 20 ticks, and only when something changed
    bl empty
    mov w0, #19
    bl ticks
    REG w0, worldgen/biome, desert
    STV w0, bio
    HASNT "adventure/adventuring_time", "minecraft:desert"
    bl tick
    HAS "adventure/adventuring_time", "minecraft:desert"
    HASNT "adventure/adventuring_time", "minecraft:beach"
    CSTR x0, "adventure/adventuring_time"       ; taken away while the player stands there: asked again
    bl _adv_find
    mov w1, #-1
    CKCALL _adv_revoke
    mov w0, #20
    bl ticks
    HAS "adventure/adventuring_time", "minecraft:desert"
    ; tick: the crafting table's recipe comes with the first one
    bl empty
    HAS "recipes/decorations/crafting_table", "unlock_right_away"
    LEAVE

; ---------------------------------------------------------------- items while a menu is open
menus:
    ENTER
    REG w19, item, cobblestone
    REG w20, item, diamond
    REG w21, item, elytra
    ; a slot under an open menu, and one of the armour
    bl empty
    mov w9, #1
    STV w9, _sv_open
    ADR x10, _sv_menu
    mov w11, #MK_CHEST
    str w11, [x10, #MN_KIND]
    mov w11, #7
    str w11, [x10, #MN_ID]
    mov w0, #5
    mov w1, w19
    mov w2, #1
    bl slot
    mov w0, #38
    mov w1, w21
    mov w2, #1
    bl slot
    bl tick
    HAS "story/mine_stone", "get_stone"
    HASNT "end/elytra", "elytra"
    STV wzr, _sv_open
    bl tick
    HAS "end/elytra", "elytra"
    ; an item that was there when it was revoked counts again only when a menu opens
    bl empty
    mov w0, #0
    mov w1, w20
    mov w2, #3
    bl slot
    bl tick
    HAS "story/mine_diamond", "diamond"
    CSTR x0, "story/mine_diamond"
    bl _adv_find
    mov w1, #-1
    bl _adv_revoke
    bl tick
    HASNT "story/mine_diamond", "diamond"
    mov w9, #1
    STV w9, _sv_open
    bl tick
    HAS "story/mine_diamond", "diamond"
    ; a count that changes is a change; an empty slot is none
    CSTR x0, "story/mine_diamond"
    bl _adv_find
    mov w1, #-1
    bl _adv_revoke
    STV wzr, _sv_open
    bl tick
    HASNT "story/mine_diamond", "diamond"
    ADR x9, iv
    mov w10, #2
    str w10, [x9, #SK_COUNT]
    bl tick
    HAS "story/mine_diamond", "diamond"
    CSTR x0, "story/mine_diamond"
    bl _adv_find
    mov w1, #-1
    bl _adv_revoke
    ADR x9, iv
    str wzr, [x9, #SK_COUNT]
    bl tick
    HASNT "story/mine_diamond", "diamond"
    LEAVE
