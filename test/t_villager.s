; villager.s: offers, prices, restocking, the open trade and saving.
;   tools/t.sh villager menu item nbt json snbt loot recipe pack rng
; Needs build/patches/villager.patch (menu.s, loot.s, recipe.s), the player's jar, build/pack and
; reference/horizon; prints SKIP without them.
;   1. test/t_villager_ref.py walks the jar's JSON in Python: every trade set for every villager type and three
;      worlds, twice in a row. Stacks, components, numbers and the state the random is left in must agree.
;   2. Values from the tests in crates/horizon-client/src/merchant.rs, marked H.
;   3. A villager with made-up offers, traded with through menu.s; what is expected is worked out by hand from
;      merchant.rs, menu/click.rs and MerchantMenu's rules as Horizon has them.
.include "test.inc"
.set VILLAGER_DEFS_ONLY, 1
.include "../../src/villager.s"
.set NW_BUF, 0
.set NW_LEN, 8
.set NW_SIZE, 32
.set NV_SIZE, 48
.set G_FREEHOOK, 280

; record of t_villager_ref.py
.set RC_SET, 0
.set RC_TYPE, 48
.set RC_SEED, 80
.set RC_AGAIN, 88
.set RC_N, 92
.set RC_STATE, 96
.set RC_SIZE, 112
.set RO_A, 0            ; item, count, bytes
.set RO_B, 12           ; item, count
.set RO_R, 20           ; item, count, bytes
.set RO_MAX, 32
.set RO_XP, 36
.set RO_MULT, 40
.set RO_SIZE, 48

.globl _ent_g
.zerofill __DATA,__common,_ent_g,512,4
.globl _passive_player_uuid
.zerofill __DATA,__common,_passive_player_uuid,16,3
.zerofill __DATA,__bss,seat,TS_SIZE,4
.zerofill __DATA,__bss,sq,32,3
.zerofill __DATA,__bss,sq2,32,3
.zerofill __DATA,__bss,ol,OL_SIZE,3
.zerofill __DATA,__bss,ol2,OL_SIZE,3
.zerofill __DATA,__bss,ofs,4*OF_SIZE,4
.zerofill __DATA,__bss,td,TD_SIZE,3
.zerofill __DATA,__bss,en,EN_SIZE,4
.zerofill __DATA,__bss,en2,EN_SIZE,4
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,mn,MN_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,nw,NW_SIZE,3
.zerofill __DATA,__bss,nw2,NW_SIZE,3
.zerofill __DATA,__bss,sk,SK_SIZE,3
.zerofill __DATA,__bss,sk2,SK_SIZE,3
; what the stubs saw
.zerofill __DATA,__bss,n_xp,4,2
.zerofill __DATA,__bss,n_orb,4,2
.zerofill __DATA,__bss,n_eff,4,2
.zerofill __DATA,__bss,n_stat,4,2
.zerofill __DATA,__bss,n_crafts,4,2
.zerofill __DATA,__bss,i_craft,4,2
.zerofill __DATA,__bss,n_snd,4,2
.zerofill __DATA,__bss,n_open,4,2
.zerofill __DATA,__bss,n_drop,4,2
.zerofill __DATA,__bss,n_look,4,2
.zerofill __DATA,__bss,hero,4,2
.zerofill __DATA,__bss,title,8,3
.text

.macro COUNT var
    adrp x16, \var@PAGE
    ldr w17, [x16, \var@PAGEOFF]
    add w17, w17, #1
    str w17, [x16, \var@PAGEOFF]
.endm
FN _ent_by_id
    ADR x9, en
    ldr w10, [x9, #EN_ID]
    cmp w0, w10
    csel x0, x9, xzr, eq
    cmp w0, #0
    csel x0, x0, xzr, ne
    ret
FN _ent_add_effect
    COUNT n_eff
    ret
FN _lvl_sound
    COUNT n_snd
    ret
FN _xp_spawn
    adrp x9, n_orb@PAGE
    str w1, [x9, n_orb@PAGEOFF]
    COUNT n_xp
    ret
FN _nav_stop
    ret
FN _ai_look_at
    COUNT n_look
    ret
FN _vit_effect
    adrp x9, hero@PAGE
    ldr w0, [x9, hero@PAGEOFF]
    ret
FN _combat_reach
    fmov d0, #3.0
    ret
FN _hostile_villager_type
    mov w0, #4
    ret
FN _passive_nbt_read
    ret
FN _passive_nbt_write
    ret
FN _name_get
    mov x0, #0
    ret
FN _entsave_nbt
    mov w0, #0
    ret
FN _sb_comp
    mov x0, #0
    ret
FN _sb_comp_free
    ret
FN _lvl_get
    mov w0, #0
    ret
; stats.s: how often, how many of what
FN _stat_custom
    COUNT n_stat
    ret
FN _stat_crafted
    adrp x9, n_crafts@PAGE
    ldr w10, [x9, n_crafts@PAGEOFF]
    add w10, w10, w1
    str w10, [x9, n_crafts@PAGEOFF]
    adrp x9, i_craft@PAGE
    str w0, [x9, i_craft@PAGEOFF]
    ret
Ldrop:
    COUNT n_drop
    ret
; opens the menu, as _sv_open_merchant does
Lopen:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    adrp x9, title@PAGE
    str x0, [x9, title@PAGEOFF]
    COUNT n_open
    ADR x0, mn
    mov w1, #MK_MERCHANT
    ADR x2, iv
    mov x3, #0
    mov x4, #0
    bl _menu_open
    ldp x29, x30, [sp], #16
    ret

; give(SK*, cstr item, w2 count)
Lgive:
    ENTER
    mov x19, x0
    mov w20, w2
    mov x0, x1
    bl _item_find
    mov w1, w0
    mov w2, w20
    mov x0, x19
    bl _item_set
    LEAVE
.macro GIVE base, off, name, n
    ADR x0, \base
    add x0, x0, #\off
    CSTR x1, "minecraft:\name"
    mov w2, #\n
    bl Lgive
.endm
; stackis(const SK*, cstr item or NULL for empty, w2 count) -> w0
Lstackis:
    ENTER
    mov x19, x0
    mov w20, w2
    mov x21, x1
    bl _item_empty
    cbz x21, 9f
    mov x0, x21
    bl _item_find
    ldp w9, w10, [x19]
    cmp w9, w0
    ccmp w10, w20, #0, eq
    cset w0, eq
9:  LEAVE
.macro STACKIS name, base, off, item, n
    ADR x0, \base
    add x0, x0, #\off
    CSTR x1, "minecraft:\item"
    mov w2, #\n
    bl Lstackis
    ADR x9, \base
    add x9, x9, #\off
    ldr w9, [x9, #SK_COUNT]
    CHECK "\name", x9
.endm
.macro NOSTACK name, base, off
    ADR x0, \base
    add x0, x0, #\off
    mov x1, #0
    bl Lstackis
    ADR x9, \base
    add x9, x9, #\off
    ldr w9, [x9, #SK_COUNT]
    CHECK "\name", x9
.endm
; EQ name, w: the register is that number
.macro EQ name, w, n
    mov w19, \w
    MOV32 w9, \n
    cmp w19, w9
    cset w0, eq
    sxtw x9, w19
    CHECK "\name", x9
.endm
.macro VAR name, base, off, n
    ADR x9, \base
    ldr w9, [x9, #\off]
    EQ "\name", w9, \n
.endm
.macro CLICK slot, button, kind
    ADR x0, mn
    mov w1, #\slot
    mov w2, #\button
    mov w3, #\kind
    CKCALL _menu_click
.endm

; blobis(const SK*, w1 bytes, const u8*) -> w0
Lblobis:
    ldr x9, [x0, #SK_COMP]
    cbz x9, 1f
    ldr w10, [x9, #CM_LEN]
    cmp w10, w1
    b.ne 2f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x9, #CM_BYTES
    mov x9, x2
    mov w2, w1
    mov x1, x9
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret
1:  cmp w1, #0
    cset w0, eq
    ret
2:  mov w0, #0
    ret

; ---- 1
Lrolls:
    ENTER 48
    CSTR x0, "build/t_villager/ref.bin"
    CSTR x1, "rb"
    bl _fopen
    cbz x0, 9f
    mov x19, x0
    mov x1, #0
    mov w2, #2
    bl _fseek
    mov x0, x19
    bl _ftell
    mov x20, x0
    mov x0, x19
    bl _rewind
    mov x0, x20
    bl _malloc
    mov x21, x0
    mov x1, #1
    mov x2, x20
    mov x3, x19
    bl _fread
    mov x0, x19
    bl _fclose
    add x20, x21, x20               ; end
    mov w22, #0                     ; roll
    str wzr, [sp, #40]              ; offers
1:  cmp x21, x20
    b.hs 8f
    ldr w9, [x21, #RC_AGAIN]
    cbnz w9, 2f
    ADR x0, sq
    bl _loot_seq_free
    ADR x0, sq
    ldr x1, [x21, #RC_SEED]
    bl _loot_seq_init
2:  ADR x0, ol
    bl _vil_list_free
    ADR x0, ol
    ADR x1, sq
    add x2, x21, #RC_SET
    add x3, x21, #RC_TYPE
    stp xzr, xzr, [sp]
    str xzr, [sp, #16]
    mov x4, sp
    CKCALL _vil_roll
    ldr w23, [x21, #RC_N]
    cmp w0, w23
    cset w24, eq
    mov w0, w24
    CHECK "roll: offers", x22
    ; the state of the sequence, reached by its name
    ADR x9, sq
    ldr x9, [x9, #16]
    ldp x25, x26, [x21, #RC_STATE]
    bl Lseqstate
    cmp x0, x25
    ccmp x1, x26, #0, eq
    cset w0, eq
    CHECK "roll: random after it", x22
    add x21, x21, #RC_SIZE
    ADR x9, ol
    ldr x25, [x9, #OL_PTR]
    ldr w9, [x9, #OL_N]
    cmp w9, w23
    b.ne 8f                         ; the rest would be out of step
3:  cbz w23, 6f
.macro SAME name, at, ofat
    ldr w9, [x21, #\at]
    ldr w10, [x25, #\ofat]
    cmp w9, w10
    cset w0, eq
    CHECK "roll: \name", x22
.endm
    SAME "first item", RO_A, OF_A+SK_ITEM
    SAME "first count", RO_A+4, OF_A+SK_COUNT
    SAME "second item", RO_B, OF_B+SK_ITEM
    SAME "second count", RO_B+4, OF_B+SK_COUNT
    SAME "given item", RO_R, OF_R+SK_ITEM
    SAME "given count", RO_R+4, OF_R+SK_COUNT
    SAME "most uses", RO_MAX, OF_MAX
    SAME "experience", RO_XP, OF_XP
    SAME "multiplier", RO_MULT, OF_MULT
    ldr w1, [x21, #RO_A+8]
    add x26, x21, #RO_SIZE
    add x0, x25, #OF_A
    mov x2, x26
    bl Lblobis
    CHECK "roll: first components", x22
    ldr w9, [x21, #RO_A+8]
    add w9, w9, #3
    and w9, w9, #~3
    add x26, x26, x9
    ldr w1, [x21, #RO_R+8]
    add x0, x25, #OF_R
    mov x2, x26
    bl Lblobis
    CHECK "roll: given components", x22
    ldr w9, [x21, #RO_R+8]
    add w9, w9, #3
    and w9, w9, #~3
    add x21, x26, x9
    ldr w9, [sp, #40]
    add w9, w9, #1
    str w9, [sp, #40]
    add x25, x25, #OF_SIZE
    sub w23, w23, #1
    b 3b
6:  add w22, w22, #1
    b 1b
8:  cmp x21, x20
    cset w0, eq
    CHECK "roll: all of them", x22
    ADR x9, _vil_unknown
    ldr w9, [x9]
    EQ "nothing in the tables is unknown", w9, 0
    ldr w9, [sp, #40]
    stp x22, x9, [sp, #-16]!
    CSTR x0, "%ld rolls, %ld offers\n"
    bl _printf
    add sp, sp, #16
    ADR x0, ol
    bl _vil_list_free
    LEAVE
9:  mov w0, #0
    CHECK "ref.bin", x0
    LEAVE
; x9 the only node of a sequence list -> x0, x1 its state. _loot_seq_each hands it out
Lseqstate:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ADR x0, sq
    ADR x1, 1f
    add x2, sp, #16
    bl _loot_seq_each
    ldp x0, x1, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
1:  ldp x9, x10, [x2]
    stp x9, x10, [x0]
    ret

; ---- 2
; offer(w0 index in ofs, w1 cost, f32 0.2): emeralds for iron boots, 12 uses, 1 experience
Lmake:
    ENTER
    mov w20, w1
    ADR x19, ofs
    add x19, x19, w0, uxtw #4
    add x19, x19, w0, uxtw #4
    add x19, x19, w0, uxtw #4
    add x19, x19, w0, uxtw #4
    add x19, x19, w0, uxtw #4
    add x19, x19, w0, uxtw #4
    add x19, x19, w0, uxtw #4
    add x19, x19, w0, uxtw #4       ; * 128
    mov x0, x19
    mov x1, #OF_SIZE
    bl _bzero
    mov x0, x19
    CSTR x1, "minecraft:emerald"
    mov w2, w20
    bl Lgive
    add x0, x19, #OF_R
    CSTR x1, "minecraft:iron_boots"
    mov w2, #1
    bl Lgive
    mov w9, #12
    str w9, [x19, #OF_MAX]
    mov w9, #1
    str w9, [x19, #OF_XP]
    str w9, [x19, #OF_REWARD]
    MOV32 w9, 0x3e4ccccd            ; 0.2f
    str w9, [x19, #OF_MULT]
    LEAVE
.macro COST name, n
    ADR x0, ofs
    CKCALL _vil_cost_a
    EQ "\name", w0, \n
.endm
.macro SETOF at, off, n
    ADR x9, ofs
    MOV32 w10, \n
    str w10, [x9, #\at*OF_SIZE+\off]
.endm
.macro PRICES n, rep, hero
    ADR x0, ofs
    mov w1, #\n
    mov w2, #\rep
    mov w3, #\hero
    CKCALL _vil_prices
.endm
Lprices:
    ENTER
    ; H demand_raises_prices
    mov w0, #0
    mov w1, #4
    bl Lmake
    COST "H price", 4
    SETOF 0, OF_DEMAND, 12
    COST "H price with demand", 13
    SETOF 0, OF_SPECIAL, -20
    COST "H price is at least 1", 1
    ; H cost_clamps_to_the_payments_own_stack_limit
    mov w0, #0
    mov w1, #10
    bl Lmake
    SETOF 0, OF_DEMAND, 20
    COST "H price 50", 50
    ADR x0, ofs
    CSTR x1, "{max_stack_size:16}"
    bl Lcomps
    COST "H price up to the stack's own limit", 16
    ADR x0, ofs
    bl _item_clear
    ; prices of trading.rs modified_cost_count
    mov w0, #0
    mov w1, #10
    bl Lmake
    SETOF 0, OF_DEMAND, 3
    COST "H 10 and demand 3", 16
    SETOF 0, OF_DEMAND, -3
    COST "H 10 and demand -3", 10
    SETOF 0, OF_DEMAND, 3
    SETOF 0, OF_SPECIAL, -30
    COST "H 10 and demand 3, 30 off", 1
    ; H reputation_and_heroes_lower_prices
    mov w0, #0
    mov w1, #10
    bl Lmake
    mov w0, #1
    mov w1, #1
    bl Lmake
    PRICES 2, 50, -1
    VAR "H reputation 50", ofs, OF_SPECIAL, -10
    COST "H reputation 50, price", 1
    VAR "H reputation 50, second", ofs, OF_SIZE+OF_SPECIAL, -10
    PRICES 2, -30, -1
    VAR "H reputation -30", ofs, OF_SPECIAL, 6
    COST "H reputation -30, price", 16
    PRICES 2, 0, 0
    VAR "H hero", ofs, OF_SPECIAL, -3
    VAR "H hero, second", ofs, OF_SIZE+OF_SPECIAL, -1
    PRICES 2, 0, 2
    VAR "H hero III", ofs, OF_SPECIAL, -4
    PRICES 2, 25, 0
    VAR "H both", ofs, OF_SPECIAL, -8
    PRICES 2, 0, -1
    VAR "H neither", ofs, OF_SPECIAL, 0
    LEAVE
; comps(SK*, cstr snbt): gives the stack these components
Lcomps:
    ENTER 64
    mov x19, x0
    mov x20, x1
    add x0, sp, #0
    bl _nbtw_init
    mov x0, x20
    mov x1, sp
    bl _snbt_compound
    CHECK "test: components", x0
    ldp x1, x2, [sp]
    ADR x0, sk2
    sub sp, sp, #NV_SIZE
    mov x0, sp
    bl _nbtr_root
    mov x0, x19
    mov x1, sp
    bl _item_comp_set
    add sp, sp, #NV_SIZE
    mov x0, sp
    bl _nbtw_free
    LEAVE

; H restocks_twice_a_day
.macro SHOULD name, time, day, want
    ADR x0, td
    mov x1, #\time
    mov x2, #\day
    CKCALL _vil_should_restock
    EQ "\name", w0, \want
.endm
.macro RESTOCK time
    ADR x0, td
    mov x1, #\time
    CKCALL _vil_restock
.endm
Lstock:
    ENTER
    mov w0, #0
    mov w1, #4
    bl Lmake
    ADR x9, td
    ADR x10, ofs
    str x10, [x9, #TD_LIST+OL_PTR]
    mov w10, #1
    str w10, [x9, #TD_LIST+OL_N]
    SHOULD "H nothing used yet", 100, 0, 0
    SETOF 0, OF_USES, 12
    SHOULD "H used up", 100, 0, 1
    RESTOCK 100
    VAR "H uses after it", ofs, OF_USES, 0
    VAR "H demand after it", ofs, OF_DEMAND, 12
    VAR "H restocks today", td, TD_TODAY, 1
    SETOF 0, OF_USES, 1
    SHOULD "H too soon", 2000, 0, 0
    SHOULD "H 2500 later", 2600, 0, 1
    RESTOCK 2600
    SETOF 0, OF_USES, 1
    SHOULD "H two a day", 6000, 0, 0
    SHOULD "H the next day", 30000, 1, 1
    VAR "H restocks that day", td, TD_TODAY, 0
    LEAVE

; ---- 3
; villager(w0 profession, w1 flags): en as a new villager without offers
Lvillager:
    ENTER
    mov w19, w0
    mov w20, w1
    ADR x0, en
    ADR x9, _ent_g
    ldr x9, [x9, #G_FREEHOOK]
    blr x9
    ADR x0, en
    mov x1, #EN_SIZE
    bl _bzero
    CSTR x0, "minecraft:villager"
    bl _ent_find
    ADR x21, en
    str w0, [x21, #EN_TYPE]
    mov w9, #7
    str w9, [x21, #EN_ID]
    str w20, [x21, #EN_FLAGS]
    strb w19, [x21, #P_VAR2]
    mov w9, #1
    strb w9, [x21, #P_COLOR]
    MOV32 w9, 0x3f19999a            ; 0.6
    MOV32 w10, 0x3ff9999a           ; 1.95
    stp w9, w10, [x21, #EN_WIDTH]
    add x0, x21, #EN_RNG
    mov x1, #5
    bl _lr_seed
    LEAVE
.macro INTERACT name, held, want
    ADR x0, en
.ifc \held,0
    mov x1, #0
.else
    ADR x1, \held
.endif
    ADR x2, pl
    CKCALL _vil_interact
    EQ "\name", w0, \want
.endm
.set A_SLOT, MN_CRAFT+SK_SIZE
.set B_SLOT, MN_CRAFT+2*SK_SIZE

Ltrade:
    ENTER
    ADR x9, _vil_env
    ADR x10, sq
    str x10, [x9, #VE_SEQS]
    ADR x10, pl
    str x10, [x9, #VE_VIT]
    ADR x10, Lopen
    str x10, [x9, #VE_OPEN]
    adrp x9, hero@PAGE
    mov w10, #-1
    str w10, [x9, hero@PAGEOFF]
    ADR x0, sq
    bl _loot_seq_free
    ADR x0, sq
    mov x1, #42
    bl _loot_seq_init

    ; no profession, a child, a spawn egg, a name tag
    mov w0, #0
    mov w1, #EF2_ALIVE
    bl Lvillager
    INTERACT "without a profession it takes the click", 0, 1
    VAR "and shakes its head", en, P_SHAKE, 40
    VAR "and no menu opens", n_open, 0, 0
    mov w0, #1
    mov w1, #EF2_ALIVE | EF2_BABY
    bl Lvillager
    INTERACT "a child takes the click", 0, 1
    VAR "a child shakes its head", en, P_SHAKE, 40
    mov w0, #1
    mov w1, #EF2_ALIVE
    bl Lvillager
    GIVE sk, 0, villager_spawn_egg, 1
    INTERACT "its spawn egg goes first", sk, 0
    GIVE sk, 0, name_tag, 1
    ADR x0, sk
    CSTR x1, "{custom_name:\"Bob\"}"
    bl Lcomps
    INTERACT "a name tag with a name goes first", sk, 0
    ADR x0, sk
    bl _item_clear
    mov w0, #1
    mov w1, #EF2_ALIVE | EF2_REMOTE
    bl Lvillager
    INTERACT "a server's villager is the server's", 0, 0

    ; an armorer with three made-up offers
    mov w0, #1
    mov w1, #EF2_ALIVE
    bl Lvillager
    ADR x0, en
    CKCALL _vil_data
    mov x26, x0
    ldr w9, [x26, #TD_FLAGS]
    orr w9, w9, #TDF_OFFERS
    str w9, [x26, #TD_FLAGS]
    mov w0, #0
    mov w1, #5
    bl Lmake
    mov w0, #1
    mov w1, #1
    bl Lmake
    GIVE ofs, OF_SIZE+OF_B, book, 1
    GIVE ofs, OF_SIZE+OF_R, diamond, 1
    SETOF 1, OF_MAX, 2
    mov w0, #2
    mov w1, #4
    bl Lmake
    GIVE ofs, 2*OF_SIZE+OF_R, bread, 6
    SETOF 2, OF_XP, 7
    ADR x27, ofs
    mov w28, #3
1:  add x0, x26, #TD_LIST
    mov x1, x27
    CKCALL _vil_list_add
    add x27, x27, #OF_SIZE
    subs w28, w28, #1
    b.ne 1b
    GIVE iv, 0, emerald, 64
    GIVE iv, 9*SK_SIZE, book, 3
    INTERACT "it trades", 0, 1
    VAR "the menu opens", n_open, 0, 1
    adrp x9, title@PAGE
    ldr x0, [x9, title@PAGEOFF]
    CSTR x1, "entity.minecraft.villager.armorer"
    bl _strcmp
    EQ "title", w0, 0
    VAR "slots of the menu", mn, MN_NSLOTS, 39
    VAR "offers of the open trade", _vil_ts, TS_N, 3
    VAR "level of the open trade", _vil_ts, TS_LEVEL, 1
    VAR "flags of the open trade", _vil_ts, TS_FLAGS, TSF_PROGRESS|TSF_RESTOCK
    ADR x9, mn
    ldrsh w20, [x9, #MN_SLOTS+2*MS_SIZE+MS_X]
    EQ "x of the result", w20, 220
    INTERACT "a second player's click goes on", 0, 0

.macro CRAFTS what, item, n         ; the last item counted as crafted, and how many of anything so far
    VAR "\what: crafted", n_crafts, 0, \n
    CSTR x0, "minecraft:item"
    CSTR x1, "minecraft:\item"
    bl _reg_find
    adrp x9, i_craft@PAGE
    ldr w9, [x9, i_craft@PAGEOFF]
    cmp w0, w9
    cset w0, eq
    CHECK "\what: which item", x9
.endm
.macro SELECT i
    ADR x0, mn
    mov w1, #\i
    CKCALL _vil_select
.endm
    ; five emeralds for boots
    SELECT 0
    STACKIS "all emeralds are laid out", mn, A_SLOT, emerald, 64
    NOSTACK "they left the hotbar", iv, 0
    STACKIS "it offers boots", mn, MN_CRAFT, iron_boots, 1
    VAR "active", _vil_ts, TS_ACTIVE, 0
    VAR "experience to come", _vil_ts, TS_FUTURE, 1
    CLICK 2, 0, CK_PICKUP
    STACKIS "boots in hand", mn, MN_CARRIED, iron_boots, 1
    CRAFTS "boots", iron_boots, 1
    STACKIS "five emeralds paid", mn, A_SLOT, emerald, 59
    ldr x9, [x26, #TD_LIST+OL_PTR]
    ldr w20, [x9, #OF_USES]
    EQ "used once", w20, 1
    ldr w20, [x26, #TD_XP]
    EQ "its experience", w20, 1
    VAR "an orb", n_xp, 0, 1
    ADR x9, n_orb
    ldr w9, [x9]
    sub w9, w9, #3
    cmp w9, #4
    cset w0, lo
    CHECK "orb of 3 to 6", x9
    CLICK 2, 0, CK_PICKUP
    STACKIS "boots do not stack: nothing taken", mn, A_SLOT, emerald, 59
    CRAFTS "nothing taken", iron_boots, 1
    CLICK 4, 0, CK_PICKUP
    STACKIS "boots put away", iv, 10*SK_SIZE, iron_boots, 1

    ; an emerald and a book for a diamond, twice at most, with Shift
    SELECT 1
    STACKIS "emeralds again", mn, A_SLOT, emerald, 59
    STACKIS "books", mn, B_SLOT, book, 3
    STACKIS "it offers a diamond", mn, MN_CRAFT, diamond, 1
    CLICK 2, 0, CK_QUICK_MOVE
    STACKIS "two diamonds, from the hotbar's end", iv, 8*SK_SIZE, diamond, 2
    STACKIS "two emeralds paid", mn, A_SLOT, emerald, 57
    STACKIS "two books paid", mn, B_SLOT, book, 1
    CRAFTS "with Shift", diamond, 3
    NOSTACK "used up", mn, MN_CRAFT
    ldr x9, [x26, #TD_LIST+OL_PTR]
    add x0, x9, #OF_SIZE
    CKCALL _vil_out
    EQ "used up, says _vil_out", w0, 1
    ldr w20, [x26, #TD_XP]
    EQ "experience after three", w20, 3
    CLICK 2, 0, CK_PICKUP
    NOSTACK "nothing in hand", mn, MN_CARRIED

    ; the seventh point makes ten: level 2
    adrp x9, n_xp@PAGE
    str wzr, [x9, n_xp@PAGEOFF]
    SELECT 2
    STACKIS "the book went back after the emeralds", iv, 6*SK_SIZE, book, 1
    STACKIS "it offers bread", mn, MN_CRAFT, bread, 6
    VAR "no effect yet", n_eff, 0, 0
    CLICK 2, 0, CK_PICKUP
    STACKIS "bread in hand", mn, MN_CARRIED, bread, 6
    CRAFTS "six loaves", bread, 9
    VAR "talked twice (once without a profession), traded four times", n_stat, 0, 6
    STACKIS "four emeralds paid", mn, A_SLOT, emerald, 53
    VAR "experience on the screen", _vil_ts, TS_XP, 10
    VAR "level 2 on the screen", _vil_ts, TS_LEVEL, 2
    VAR "regeneration", n_eff, 0, 1
    ADR x9, n_orb
    ldr w9, [x9]
    sub w9, w9, #8
    cmp w9, #4
    cset w0, lo
    CHECK "orb of 8 to 11", x9
    ; the new offers are those of a fresh world with that seed
    ADR x0, sq2
    mov x1, #42
    bl _loot_seq_init
    ADR x0, ol2
    ADR x1, sq2
    CSTR x2, "armorer/level_2"
    CSTR x3, "minecraft:plains"
    ADR x4, pl
    bl _vil_roll
    mov w27, w0
    cmp w27, #0
    cset w0, gt
    CHECK "level 2 has offers", x27
    ldr w20, [x26, #TD_LIST+OL_N]
    sub w20, w20, #3
    cmp w20, w27
    cset w0, eq
    CHECK "offers of level 2", x20
    ldr x24, [x26, #TD_LIST+OL_PTR]
    add x24, x24, #3*OF_SIZE
    ADR x25, ol2
    ldr x25, [x25]
2:  cbz w27, 3f
    ldp w9, w10, [x24, #OF_R]
    ldp w11, w12, [x25, #OF_R]
    cmp w9, w11
    ccmp w10, w12, #0, eq
    ldr w9, [x24, #OF_A+SK_COUNT]
    ldr w11, [x25, #OF_A+SK_COUNT]
    ccmp w9, w11, #0, eq
    cset w0, eq
    CHECK "offer of level 2", x27
    add x24, x24, #OF_SIZE
    add x25, x25, #OF_SIZE
    sub w27, w27, #1
    b 2b
3:  ADR x0, ol2
    bl _vil_list_free
    ADR x0, sq2
    bl _loot_seq_free

    ; the wrong payment, then the payment in the second slot only
    CLICK 5, 0, CK_PICKUP           ; bread away
    CLICK 0, 0, CK_PICKUP
    NOSTACK "no payment, no result", mn, MN_CRAFT
    CLICK 1, 0, CK_PICKUP
    STACKIS "the second slot pays too", mn, MN_CRAFT, bread, 6
    CLICK 1, 0, CK_PICKUP
    CLICK 0, 0, CK_PICKUP
    ADR x0, en
    CKCALL _vil_ai
    VAR "it looks at the player", n_look, 0, 1
    ADR x0, pl
    CKCALL _vil_menu_valid
    EQ "near enough", w0, 1
    ADR x9, pl
    fmov d0, #8.0
    str d0, [x9, #PL_POS]
    ADR x0, pl
    CKCALL _vil_menu_valid
    EQ "7.7 blocks are too far", w0, 0
    ADR x9, pl
    fmov d0, #7.0
    str d0, [x9, #PL_POS]
    ADR x0, pl
    CKCALL _vil_menu_valid
    EQ "6.7 blocks are not", w0, 1
    ADR x9, pl
    str xzr, [x9, #PL_POS]
    ADR x0, mn
    ADR x1, Ldrop
    mov x2, #0
    CKCALL _menu_close
    VAR "closed", _vil_ts, TS_OPEN, 0
    VAR "nothing dropped", n_drop, 0, 0
    STACKIS "the emeralds are back", iv, 0, emerald, 53
    LEAVE

; a villager written, read into another, written again: the same bytes
Lsave:
    ENTER
    ADR x9, en
    ldr x26, [x9, #P_TD]
    mov x9, #1234
    str x9, [x26, #TD_LAST]
    mov w9, #1
    str w9, [x26, #TD_TODAY]
    ldr x9, [x26, #TD_LIST+OL_PTR]
    mov w10, #-3
    str w10, [x9, #OF_DEMAND]
    mov w10, #5
    str w10, [x9, #OF_SPECIAL]
    str wzr, [x9, #OF_REWARD]
.macro WRITE who, to
    ADR x0, \to
    bl _nbtw_init
    ADR x0, \to
    CSTR x1, ""
    bl _nbtw_begin
    ADR x0, \who
    ADR x1, \to
    CKCALL _vil_nbt_write
    ADR x0, \to
    bl _nbtw_end
.endm
    WRITE en, nw
    ADR x9, en
    ldr w10, [x9, #EN_TYPE]
    ADR x9, en2
    str w10, [x9, #EN_TYPE]
    sub sp, sp, #NV_SIZE
    mov x0, sp
    ADR x9, nw
    ldp x1, x2, [x9]
    bl _nbtr_root
    CHECK "what it writes is NBT", x0
    ADR x0, en2
    mov x1, sp
    CKCALL _vil_nbt_read
    add sp, sp, #NV_SIZE
    WRITE en2, nw2
    ADR x9, nw
    ldp x0, x2, [x9]
    ADR x9, nw2
    ldp x1, x10, [x9]
    cmp x2, x10
    cset w20, eq
    b.ne 1f
    bl _memcmp
    cmp w0, #0
    cset w20, eq
1:  mov w0, w20
    CHECK "written, read and written again", x0
    ADR x9, en2
    ldrb w20, [x9, #P_COLOR]
    EQ "level from the save", w20, 2
    ADR x9, en2
    ldrb w20, [x9, #P_VAR2]
    EQ "profession from the save", w20, 1
    ADR x9, en2
    ldr x25, [x9, #P_TD]
    ldr w20, [x25, #TD_XP]
    EQ "experience from the save", w20, 10
    ldr w20, [x25, #TD_LIST+OL_N]
    ldr w21, [x26, #TD_LIST+OL_N]
    cmp w20, w21
    cset w0, eq
    CHECK "offers from the save", x20
    ldr x9, [x25, #TD_LIST+OL_PTR]
    ldr w20, [x9, #OF_REWARD]
    EQ "no experience for the player, from the save", w20, 0
    ADR x0, en2
    ADR x9, _ent_g
    ldr x9, [x9, #G_FREEHOOK]
    blr x9
    ADR x9, en2
    ldr x20, [x9, #P_TD]
    cmp x20, #0
    cset w0, eq
    CHECK "freed", x0
    ; a profession vanilla does not have stays as it was saved: not written, does not trade
    sub sp, sp, #NV_SIZE
    ADR x0, nw
    bl _nbtw_free
    ADR x0, nw
    bl _nbtw_init
    CSTR x0, "{VillagerData:{type:\"minecraft:plains\",profession:\"mod:pilot\",level:3},Xp:7}"
    ADR x1, nw
    bl _snbt_compound
    mov x0, sp
    ADR x9, nw
    ldp x1, x2, [x9]
    bl _nbtr_root
    ADR x0, en2
    mov x1, sp
    CKCALL _vil_nbt_read
    add sp, sp, #NV_SIZE
    ADR x9, en2
    ldr x9, [x9, #P_TD]
    ldr w20, [x9, #TD_FLAGS]
    and w20, w20, #TDF_FOREIGN
    EQ "a profession of a mod", w20, TDF_FOREIGN
    LEAVE


; two players: whoever comes second is refused until the first one closes; a trade that was put away and comes back
; (serve.s) shows what the villager has now
.macro PLAYER a
    ADR x9, _passive_player_uuid
    mov x10, #\a
    mov x11, #7
    stp x10, x11, [x9]
.endm
.macro SEATSWAP                     ; _vil_ts and seat change places
    ADR x9, _vil_ts
    ADR x10, seat
    mov x11, #TS_SIZE
1:  ldr x12, [x9]
    ldr x13, [x10]
    str x12, [x10], #8
    str x13, [x9], #8
    subs x11, x11, #8
    b.ne 1b
.endm
Ltwo:
    ENTER
    mov w0, #1
    mov w1, #EF2_ALIVE
    bl Lvillager
    ADR x0, en
    CKCALL _vil_held
    cmp x0, #0
    cset w0, ne
    EQ "nobody trades with it", w0, 0
    PLAYER 1
    INTERACT "the first player trades", 0, 1
    ADR x0, en
    CKCALL _vil_held
    cbz x0, 2f
    ldr x0, [x0]
2:  EQ "it knows who", w0, 1
    SEATSWAP
    PLAYER 2
    INTERACT "the second is refused", 0, 0
    VAR "and has no trade", _vil_ts, TS_OPEN, 0
    CKCALL _vil_resume              ; nothing open: nothing happens
    VAR "nor offers", _vil_ts, TS_N, 0
    SEATSWAP
    PLAYER 1
    ADR x9, _vil_ts                 ; what a seat may hold after the list has moved
    mov x10, #16
    str x10, [x9, #TS_OFFERS]
    str wzr, [x9, #TS_N]
    CKCALL _vil_resume
    ADR x9, _vil_ts
    ldr x20, [x9, #TS_OFFERS]
    ADR x10, en
    ldr x10, [x10, #P_TD]
    ldr x10, [x10, #TD_LIST+OL_PTR]
    cmp x20, x10
    cset w0, eq
    CHECK "back again: the villager's offers", x20
    ADR x0, mn
    ADR x1, Ldrop
    mov x2, #0
    CKCALL _menu_close
    ADR x0, en
    CKCALL _vil_held
    cmp x0, #0
    cset w0, ne
    EQ "closed: nobody trades with it", w0, 0
    PLAYER 2
    INTERACT "now the second may", 0, 1
    SEATSWAP
    mov w0, #1
    mov w1, #EF2_ALIVE
    bl Lvillager                    ; it goes while that trade is put away
    SEATSWAP
    CKCALL _vil_resume
    ADR x0, mn
    ADR x1, Ldrop
    mov x2, #0
    CKCALL _menu_close
    VAR "closed", _vil_ts, TS_OPEN, 0
    ADR x9, _passive_player_uuid
    stp xzr, xzr, [x9]
    LEAVE

; the villager goes while the menu is open: the screen must not read what is freed
Lgone:
    ENTER
    mov w0, #1
    mov w1, #EF2_ALIVE
    bl Lvillager
    INTERACT "a new villager trades", 0, 1
    ADR x9, _vil_ts
    ldr w20, [x9, #TS_N]
    cmp w20, #0
    cset w0, gt
    CHECK "it has offers", x20
    mov w0, #1
    mov w1, #EF2_ALIVE
    bl Lvillager                    ; frees what the last one had
    VAR "no offers of a villager that is gone", _vil_ts, TS_N, 0
    ADR x9, _vil_ts
    ldr x20, [x9, #TS_OFFERS]
    cmp x20, #0
    cset w0, eq
    CHECK "nothing freed is shown", x20
    ADR x0, mn
    ADR x1, Ldrop
    mov x2, #0
    CKCALL _menu_close
    LEAVE

; a server's merchant
Lclient:
    ENTER
    ADR x0, mn
    mov x1, #MN_SIZE
    bl _bzero
    ADR x0, iv
    mov x1, #IV_SIZE
    bl _bzero
    GIVE iv, 0, emerald, 10
    bl Lopen
    mov w0, #2
    CKCALL _vil_client_begin
    mov x19, x0
    CSTR x1, "minecraft:emerald"
    mov w2, #2
    bl Lgive
    add x0, x19, #OF_R
    CSTR x1, "minecraft:bread"
    mov w2, #6
    bl Lgive
    mov w9, #3
    str w9, [x19, #OF_MAX]
    str w9, [x19, #OF_XP]
    add x0, x19, #OF_SIZE
    CSTR x1, "minecraft:book"
    mov w2, #1
    bl Lgive
    add x0, x19, #OF_SIZE+OF_R
    CSTR x1, "minecraft:diamond"
    mov w2, #1
    bl Lgive
    mov w0, #3
    mov w1, #80
    mov w2, #TSF_PROGRESS|TSF_RESTOCK
    CKCALL _vil_client_end
    VAR "a server's offers", _vil_ts, TS_N, 2
    VAR "a server's level", _vil_ts, TS_LEVEL, 3
    SELECT 0
    STACKIS "a server's bread", mn, MN_CRAFT, bread, 6
    CLICK 2, 0, CK_PICKUP
    STACKIS "bread from a server's trade", mn, MN_CARRIED, bread, 6
    STACKIS "paid", mn, A_SLOT, emerald, 8
    VAR "a server's experience", _vil_ts, TS_XP, 83
    mov w0, #0
    CKCALL _vil_client_begin
    cmp x0, #0
    cset w0, eq
    CHECK "no offers", x0
    ADR x0, mn
    ADR x1, Ldrop
    mov x2, #0
    CKCALL _menu_close
    VAR "a server's trade closed", _vil_ts, TS_OPEN, 0
    LEAVE

.globl _main
_main:
    ENTER
    CSTR x0, "test -f build/pack/26.4.1.pack && python3 -I test/t_villager_ref.py build/t_villager/ref.bin"
    bl _system
    cbz w0, 1f
    CSTR x0, "SKIP villager: needs build/pack, the player's jar and reference/horizon"
    bl _puts
    mov w0, #0
    LEAVE
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cmp w0, #0
    cset w0, eq
    CHECK "pack", x0
    bl _loot_init
    CKCALL _vil_init
    bl Lrolls
    bl Lprices
    bl Lstock
    bl Ltrade
    bl Lsave
    bl Lgone
    bl Ltwo
    bl Lclient
    CSTR x0, "villager"
    bl _t_done
    LEAVE
