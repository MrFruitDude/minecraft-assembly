; loot.s against a second implementation of the rules, Horizon's own test values and a few worked by hand.
;   tools/t.sh loot item pack nbt rng
; Needs the player's jar and build/pack; prints SKIP without them.
;   - test/t_loot_ref.py walks the jar's JSON in Python. Every table of the game and the invented ones in
;     test/t_loot_hand.json are rolled in thirteen contexts: stacks, order, enchantments, damage and the state the random
;     is left in must agree. The compiled programs sit against an unreadable page, first at their end, then at their start.
;   - the invented programs with one bit of any word wrong: refused, or accepted. The accepted ones with a low bit wrong
;     must roll without leaving their pages; those with a high bit wrong are not rolled, they ask for billions of items.
;   - literal values: crates/horizon-world/src/loot_fill_tests.rs, loot.rs and horizon-items/src/loot_query_tests.rs,
;     or java.util.Random and the rule named beside them.
.include "test.inc"
.include "parity.inc"
.include "test/stub_level.s"
.include "test/stub_ench.s"

; docs/PARITY-loot.md
.set LC_LEVEL, 0
.set LC_POS, 8
.set LC_RNG, 32
.set LC_RNGKIND, 40
.set LC_STATE, 44
.set LC_TOOL, 48
.set LC_LUCK, 56
.set LC_RADIUS, 60
.set LC_BIOME, 64
.set LC_DAMAGE, 68
.set LC_FLAGS, 72
.set LC_THIS, 80
.set LC_ATTACKER, 88
.set LC_DIRECT, 96
.set LC_BECOMPS, 104
.set LC_DYN, 112
.set LC_NDYN, 120
.set LC_MAPFN, 128
.set LC_MAPCTX, 136
.set LC_SEQS, 144
.set LC_SIZE, 160
.set LE_TYPE, 0
.set LE_FLAGS, 4
.set LE_CUBE, 8
.set LE_COLOR, 12
.set LE_VARIANT, 16
.set LE_MAIN, 24
.set LE_VEHICLE, 32
.set LE_SIZE, 48

; record of t_loot_ref.py
.set RR_TABLE, 0
.set RR_KIND, 4
.set RR_STATE, 8
.set RR_SEED, 12
.set RR_ENT, 16
.set RR_N, 20
.set RR_XORO, 24
.set RR_RNG, 32
.set RR_SIZE, 48
.set MAXDROPS, 4096

.zerofill __DATA,__bss,lc,LC_SIZE,4
.zerofill __DATA,__bss,rng,32,4
.zerofill __DATA,__bss,tools,7*SK_SIZE,4        ; pickaxe, silk touch, fortune 3, shears, looting 3 sword, sword, fortune 1
.zerofill __DATA,__bss,ents,5*LE_SIZE,4         ; this, player, frog, chicken, spare
.zerofill __DATA,__bss,ids,48,4                 ; plains, jungle, player_attack, mob_attack, player, frog, chicken, bobber, generic
.zerofill __DATA,__bss,drops,MAXDROPS*12,4
.zerofill __DATA,__bss,ndrops,8,3
.zerofill __DATA,__bss,slots,32*SK_SIZE,4
.zerofill __DATA,__bss,txt,8192,4
.zerofill __DATA,__bss,txtat,8,3
.zerofill __DATA,__bss,blob,SK_SIZE,4
.zerofill __DATA,__bss,sq,32,4
.zerofill __DATA,__bss,stats1,64,3
.zerofill __DATA,__bss,stats2,64,3
.zerofill __DATA,__bss,maps,32,3

.macro S text                       ; pointer to a string, in a data table
.ifb \text
    .quad 0
.else
    .section __TEXT,__cstring,cstring_literals
Ls\@: .asciz "\text"
    .section __DATA,__data
    .quad Ls\@
.endif
.endm

; a roll written out: table, context, seed, what comes out, the random's next bound(1000) or -1
.macro LIT table, kind, seed, want, next
    S "minecraft:\table"
    .long \kind, \seed
    S "\want"
    .quad \next
.endm
.section __DATA,__data
.p2align 3
lits:
    ; loot.rs pool_filters_by_effective_weight and the luck rules: floor(weight + quality * luck), luck 2.5 in context 9.
    ; java.util.Random(5) gives 487 for its first nextInt(1000): nothing was drawn before.
    LIT "t/luck", 0, 5, "stick*1 ", 487
    LIT "t/luck", 9, 5, "stick*1 stick*1 stick*1 ", 487
    LIT "t/w1", 9, 5, "bread*1 bread*1 bread*1 ", 487
    LIT "t/w2", 0, 5, "", 487
    LIT "t/w2", 9, 5, "apple*1 ", 487
    LIT "t/w3", 9, 5, "", 487
    ; loot_query_tests.rs pool_total_wraps_and_negative_aborts, nested_table_abort_keeps_pre_throw_stacks
    LIT "t/wbig", 0, 3, "stick*1 ", 734
    LIT "t/rolls5", 0, 5, "stick*1 stick*1 stick*1 ", 92         ; 1 + nextInt(5)
    LIT "t/ore", 0, 5, "coal*1 ", 487                            ; no fortune, no draw
    LIT "t/ore", 3, 7, "coal*1 ", 164                            ; max(nextInt(5) - 1, 0) + 1
    LIT "t/uniform_bonus", 3, 7, "redstone*4 ", 164              ; 1 + nextInt(2 * 3 + 1)
    LIT "t/binomial_bonus", 3, 7, "wheat_seeds*7 ", 968          ; 3 + 3 draws, all below 1
    LIT "t/split", 0, 1, "ender_pearl*16 ender_pearl*16 ender_pearl*8 diamond_sword*1 diamond_sword*1 diamond_sword*1 cobblestone*64 cobblestone*64 cobblestone*2 ", 588
    ; the pick, a uniform duration in seconds, the tune (ponder is the horn's own and no component: function_tests.rs
    ; an_items_default_instrument_is_no_patch), the amplifier clamped to 4
    LIT "t/comps", 0, 0, "suspicious_stew*1{suspicious_stew_effects=[{duration=200,id=night_vision}]} goat_horn*1 ominous_bottle*1{ominous_bottle_amplifier=2} potion*1{potion_contents={potion=swiftness}} stick*1{custom_name={text=Twig},item_name=Branch} ", 515
    LIT "t/comps", 0, 2, "suspicious_stew*1{suspicious_stew_effects=[{duration=3,id=saturation}]} goat_horn*1 ominous_bottle*1{ominous_bottle_amplifier=4} potion*1{potion_contents={potion=swiftness}} stick*1{custom_name={text=Twig},item_name=Branch} ", 67
    ; 8 seconds are the default duration of 160 ticks, which is not written
    LIT "t/comps", 0, 4, "suspicious_stew*1{suspicious_stew_effects=[{id=blindness}]} goat_horn*1{instrument=sing_goat_horn} ominous_bottle*1{ominous_bottle_amplifier=1} potion*1{potion_contents={potion=swiftness}} stick*1{custom_name={text=Twig},item_name=Branch} ", 558
    .quad 0

; container fills: table, slots, one slot taken before (-1 none), seed, the slots afterwards, next bound(1000)
.macro FILL table, n, taken, seed, want, next
    S "minecraft:\table"
    .long \n, \taken, \seed, \next
    S "\want"
.endm
.p2align 3
fills:
    ; loot_fill_tests.rs
    FILL "t/fill", 5, -1, 37, "iron_ingot*1 diamond*10 gold_ingot*1 emerald*1 diamond*6 ", 706
    FILL "t/fill", 6, 2, 37, "iron_ingot*1 diamond*10 dirt*1 gold_ingot*1 emerald*1 diamond*6 ", 706
    FILL "t/fill", 0, -1, 37, "", 18
    FILL "t/empty", 5, -1, 37, "- - - - - ", 230
    FILL "t/empty", 0, -1, 37, "", 505
    .quad 0

.text
; ---------------------------------------------------------------- collecting what comes out

; Lchecksum(x0 const SK*) -> w0 components apart from damage, w1 checksum: docs/oracle/loot.md, "Drop"
Lchecksum:
    ENTER 256
    ; [sp] NI, [32] NV root, [80] NV child, [128] NI, [160] NV entry
    mov w19, #0
    mov w20, #0
    ldr x9, [x0, #SK_COMP]
    cbz x9, 9f
    add x0, sp, #32
    add x1, x9, #CM_BYTES
    ldr w2, [x9, #CM_LEN]
    bl _nbtr_root
    cbz w0, 9f
    mov x0, sp
    add x1, sp, #32
    bl _nbtr_iter
1:  mov x0, sp
    add x1, sp, #80
    bl _nbtr_next
    cbz w0, 9f
    add w19, w19, #1
    ldr x21, [sp, #80+32]           ; key
    ldr w22, [sp, #80+28]
    mov x0, x21
    CSTR x1, "minecraft:enchantments"
    mov x2, x22
    bl _strncmp
    cbz w0, 2f
    mov x0, x21
    CSTR x1, "minecraft:stored_enchantments"
    mov x2, x22
    bl _strncmp
    cbz w0, 2f
    mov x0, x21
    CSTR x1, "minecraft:potion_contents"
    mov x2, x22
    bl _strncmp
    cbnz w0, 1b
    add x0, sp, #160
    add x1, sp, #80
    CSTR x2, "potion"
    bl _nbtr_get
    cbz w0, 1b
    ldp x0, x1, [sp, #160]
    sub x1, x1, x0
    bl _rt_hash64
    add w20, w20, w0
    b 1b
2:  add x0, sp, #128
    add x1, sp, #80
    bl _nbtr_iter
3:  add x0, sp, #128
    add x1, sp, #160
    bl _nbtr_next
    cbz w0, 1b
    ldr x0, [sp, #160+32]
    ldr w1, [sp, #160+28]
    bl _rt_hash64
    mov w23, w0
    add x0, sp, #160
    bl _nbtr_int
    madd w20, w0, w23, w20
    b 3b
9:  mov w0, w19
    mov w1, w20
    LEAVE

; Lnote(x0 const SK*): appends one Drop to drops
Lnote:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ADR x9, ndrops
    ldr w10, [x9]
    MOV32 w11, MAXDROPS
    cmp w10, w11
    b.hs 9f
    add w11, w10, #1
    str w11, [x9]
    ADR x20, drops
    mov w11, #12
    umaddl x20, w10, w11, x20
    ldp w9, w10, [x19, #SK_ITEM]
    ldr w11, [x19, #SK_DAMAGE]
    strh w9, [x20]
    strh w10, [x20, #2]
    strh w11, [x20, #4]
    mov x0, x19
    bl Lchecksum
    strh w0, [x20, #6]
    str w1, [x20, #8]
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; emit callback: a legal stack, noted
Lemit:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    mov x0, x1
    bl _item_max
    ldr x1, [sp, #16]
    ldr w9, [x1, #SK_COUNT]
    cmp w9, #1
    ccmp w9, w0, #0, ge
    cset w0, le
    ADR x10, lc
    ldr w10, [x10, #LC_FLAGS]
    cmp w9, #0
    ccmp w10, #4, #0, le            ; or an empty one that was asked for
    csinc w0, w0, wzr, lo
    CHECK "a legal stack size", x9
    ldr x0, [sp, #16]
    bl Lnote
    ldp x29, x30, [sp], #32
    ret

; Lout(x0 bytes, x1 n), Louts(x0 cstr), Lnum(x0 i64): append to txt
Louts:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _strlen
    mov x1, x0
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
Lout:
    ADR x9, txtat
    ldr x10, [x9]
    ADR x11, txt
1:  cbz x1, 3f
    ; names of the game lose their namespace
    ldrb w12, [x0], #1
    sub x1, x1, #1
    strb w12, [x11, x10]
    add x10, x10, #1
    cmp w12, #':'
    b.ne 1b
    subs x13, x10, #10
    b.lo 1b
    add x13, x11, x13
    ldr x14, [x13]
    MOV64 x15, 0x66617263656e696d   ; "minecraf"
    cmp x14, x15
    b.ne 1b
    sub x10, x10, #10
    b 1b
3:  strb wzr, [x11, x10]
    str x10, [x9]
    ret
Lnum:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    mov x1, x0
    add x0, sp, #16
    bl _rt_itoa
    add x0, sp, #16
    bl Louts
    ldp x29, x30, [sp], #48
    ret

; Ldump(x0 const NV*): a value as text
Ldump:
    ENTER 96
    mov x19, x0
    ldr w20, [x19, #16]
    cmp w20, #8
    b.eq 2f
    cmp w20, #9
    b.eq 3f
    cmp w20, #10
    b.eq 3f
    bl _nbtr_int
    bl Lnum
    b 9f
2:  ldp x0, x1, [x19]
    sub x1, x1, x0
    bl Lout
    b 9f
3:  mov x0, sp
    mov x1, x19
    bl _nbtr_iter
    cmp w20, #10
    CSTR x0, "{"
    CSTR x1, "["
    csel x0, x0, x1, eq
    bl Louts
    mov w21, #0
4:  mov x0, sp
    add x1, sp, #32
    bl _nbtr_next
    cbz w0, 6f
    cbz w21, 5f
    CSTR x0, ","
    bl Louts
5:  mov w21, #1
    cmp w20, #10
    b.ne 7f
    ldr x0, [sp, #32+32]
    ldr w1, [sp, #32+28]
    bl Lout
    CSTR x0, "="
    bl Louts
7:  add x0, sp, #32
    bl Ldump
    b 4b
6:  cmp w20, #10
    CSTR x0, "}"
    CSTR x1, "]"
    csel x0, x0, x1, eq
    bl Louts
9:  LEAVE

; Lwrite(x0 ctx, x1 const SK*): a stack as text, "name*count/damage{components} ". Also an emit callback.
Lwrite:
    ENTER 64
    mov x19, x1
    ldp w0, w9, [x19, #SK_ITEM]
    cmp w0, #0
    ccmp w9, #0, #4, ne
    b.gt 1f
    CSTR x0, "-"
    bl Louts
    b 8f
1:  bl _item_rec
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    bl Louts
    CSTR x0, "*"
    bl Louts
    ldrsw x0, [x19, #SK_COUNT]
    bl Lnum
    ldr w9, [x19, #SK_DAMAGE]
    cbz w9, 2f
    CSTR x0, "/"
    bl Louts
    ldrsw x0, [x19, #SK_DAMAGE]
    bl Lnum
2:  ldr x9, [x19, #SK_COMP]
    cbz x9, 8f
    mov x0, sp
    add x1, x9, #CM_BYTES
    ldr w2, [x9, #CM_LEN]
    bl _nbtr_root
    mov x0, sp
    bl Ldump
8:  CSTR x0, " "
    bl Louts
    LEAVE

; Lsametext(x0 expected) -> 1 or 0, prints both when they differ. Empties txt.
Lsametext:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ADR x1, txt
    cbnz x0, 1f
    ldrb w9, [x1]
    cmp w9, #0
    cset w9, eq
    b 2f
1:  bl _strcmp
    cmp w0, #0
    cset w9, eq
2:  str x9, [sp, #24]
    cbnz w9, 3f
    ldr x0, [sp, #16]
    cbz x0, 4f
    bl _puts
4:  ADR x0, txt
    bl _puts
3:  ADR x9, txtat
    str xzr, [x9]
    ADR x9, txt
    strb wzr, [x9]
    ldr x0, [sp, #24]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- contexts

; map callback: found, but the map stays as it is
Lmapfound:
    mov w0, #1
    ret

; Lseed(w0 seed, w1 xoroshiro)
Lseed:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    sxtw x9, w0
    ADR x0, rng
    ADR x10, lc
    str x0, [x10, #LC_RNG]
    str w1, [x10, #LC_RNGKIND]
    cbnz w1, 1f
    mov x1, x9
    bl _lr_seed
    b 2f
1:  mov x1, x9
    bl _xr_seed
2:  ldp x29, x30, [sp], #16
    ret

; Lcontext(w0 number, w1 state or -1, w2 entity type): fills lc. The same list as in t_loot_ref.py.
Lcontext:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    ADR x22, lc
    mov x0, x22
    bl _loot_ctx_init
    ADR x23, ids
    ADR x24, ents
    ADR x25, tools
    ADR x9, _stub_level
    str x9, [x22, #LC_LEVEL]
    fmov d0, #0.5
    fmov d1, #10.5
    stp d0, d1, [x22, #LC_POS]
    str d0, [x22, #LC_POS+16]
    mov w9, #1
    str w9, [x22, #LC_FLAGS]
    str w20, [x22, #LC_STATE]
    ldr w9, [x23]
    str w9, [x22, #LC_BIOME]
    ADR x9, Lmapfound
    str x9, [x22, #LC_MAPFN]
    movi v0.2d, #0
    stp q0, q0, [x24]
    str q0, [x24, #32]
    mov w9, #1
    stp w21, w9, [x24, #LE_TYPE]
    tbnz w20, #31, 1f
    ; a double plant stands in its column
    mov w0, w20
    CSTR x1, "half"
    CSTR x2, "upper"
    bl _st_with
    mov w4, w0
    ADR x0, _stub_level
    mov w1, #0
    mov w2, #11
    mov w3, #0
    bl _lvl_set
    mov w0, w20
    CSTR x1, "half"
    CSTR x2, "lower"
    bl _st_with
    mov w4, w0
    ADR x0, _stub_level
    mov w1, #0
    mov w2, #9
    mov w3, #0
    bl _lvl_set
1:  cbz w19, 9f
    cmp w19, #4
    b.hi 2f
    sub w9, w19, #1
    lsl x9, x9, #5
    add x9, x25, x9
    str x9, [x22, #LC_TOOL]
    b 9f
2:  cmp w19, #5
    b.ne 3f
    fmov s0, #4.0
    str s0, [x22, #LC_RADIUS]
    b 9f
3:  cmp w19, #10
    b.ne 7f
    add x9, x25, #6*SK_SIZE
    str x9, [x22, #LC_TOOL]
    b 9f
7:  str x24, [x22, #LC_THIS]
    cmp w19, #11
    b.eq 9f                         ; nobody did it
    add x9, x24, #LE_SIZE           ; the player
    cmp w19, #12
    b.eq 8f
    cmp w19, #8
    b.hs 5f
8:  stp x9, x9, [x22, #LC_ATTACKER]
    mov w10, #3
    str w10, [x22, #LC_FLAGS]
    ldr w10, [x23, #8]
    str w10, [x22, #LC_DAMAGE]
    add x10, x25, #4*SK_SIZE        ; looting 3
    cmp w19, #6
    b.eq 4f
    add x10, x10, #SK_SIZE          ; no enchantment
    cmp w19, #7
    b.ne 4f                         ; its victim burns
    mov w11, #3
    str w11, [x24, #LE_FLAGS]
4:  str x10, [x9, #LE_MAIN]
    b 9f
5:  b.hi 6f
    mov w10, #(1+4+8+16)
    str w10, [x24, #LE_FLAGS]
    mov w10, #1
    mov w11, #14
    stp w10, w11, [x24, #LE_CUBE]
    mov w10, #2
    str w10, [x24, #LE_VARIANT]
    add x10, x24, #3*LE_SIZE
    str x10, [x24, #LE_VEHICLE]
    add x9, x24, #2*LE_SIZE         ; the frog
    stp x9, x9, [x22, #LC_ATTACKER]
    ldr w10, [x23, #12]
    str w10, [x22, #LC_DAMAGE]
    b 9f
6:  ldr w10, [x23, #28]
    mov w11, #32
    stp w10, w11, [x24, #LE_TYPE]
    fmov s0, #2.5
    str s0, [x22, #LC_LUCK]
    ldr w10, [x23, #4]
    str w10, [x22, #LC_BIOME]
9:  LEAVE

; Lsetup(): the stacks, entities and ids the contexts use
Lsetup:
    ENTER
    ADR x19, ids
.macro ID off, reg, name
    CSTR x0, "\reg"
    CSTR x1, "\name"
    bl _reg_find
    str w0, [x19, #\off]
    cmp w0, #0
    cset w0, ge
    CHECK "id of \name", x19
.endm
    CSTR x0, "minecraft:plains"
    bl _biome_find
    str w0, [x19]
    CSTR x0, "minecraft:jungle"
    bl _biome_find
    str w0, [x19, #4]
    ID 8, "minecraft:damage_type", "minecraft:player_attack"
    ID 12, "minecraft:damage_type", "minecraft:mob_attack"
    ID 32, "minecraft:damage_type", "minecraft:generic"
    CSTR x0, "minecraft:player"
    bl _ent_find
    str w0, [x19, #16]
    CSTR x0, "minecraft:frog"
    bl _ent_find
    str w0, [x19, #20]
    CSTR x0, "minecraft:chicken"
    bl _ent_find
    str w0, [x19, #24]
    CSTR x0, "minecraft:fishing_bobber"
    bl _ent_find
    str w0, [x19, #28]
    ADR x20, ents
    mov w9, #1
    ldr w10, [x19, #16]
    stp w10, w9, [x20, #LE_SIZE]
    ldr w10, [x19, #20]
    stp w10, w9, [x20, #2*LE_SIZE]
    str w9, [x20, #2*LE_SIZE+LE_VARIANT]
    ldr w10, [x19, #24]
    stp w10, w9, [x20, #3*LE_SIZE]
    ADR x20, tools
.macro TOOL i, item, ench, level
    add x0, x20, #(\i * SK_SIZE)
    CSTR x1, "minecraft:\item"
    mov w2, #1
.ifb \ench
    mov x3, #0
.else
    CSTR x3, "minecraft:\ench"
.endif
    mov w4, #\level
    bl _mk_stack
.endm
    TOOL 0, diamond_pickaxe, , 0
    TOOL 1, diamond_pickaxe, silk_touch, 1
    TOOL 2, diamond_pickaxe, fortune, 3
    TOOL 3, shears, , 0
    TOOL 4, diamond_sword, looting, 3
    TOOL 5, diamond_sword, , 0
    TOOL 6, diamond_pickaxe, fortune, 1
    LEAVE

; ---------------------------------------------------------------- programs against an unreadable page

; Lbind(x0 bundle bytes, w1 1 = its end touches the page behind, 0 = its start the page before) -> the program
Lbind:
    ENTER
    mov x19, x0
    mov w20, w1
    ldp w21, w22, [x19, #8]         ; tables, string bytes
    ldr w23, [x19, #16]             ; data bytes
    MOV32 w9, 32767
    add w24, w23, w9
    and w24, w24, #0xffffc000
    add w24, w24, #16384            ; the pages it needs and one to spare, between two locked ones
    add x1, x24, #32768
    mov x0, #0
    mov w2, #3
    mov w3, #0x1002
    mov w4, #-1
    mov x5, #0
    bl _mmap
    mov x25, x0
    mov x1, #16384
    mov w2, #0
    bl _mprotect
    add x0, x25, #16384
    add x0, x0, x24
    mov x1, #16384
    mov w2, #0
    bl _mprotect
    add x26, x25, #16384
    cbz w20, 1f
    add x26, x26, x24
    sub x26, x26, x23
1:  add x27, x19, #32               ; LT records
    add x28, x27, x21, lsl #4       ; their names
    mov x0, x26
    add x1, x28, x22
    mov x2, x23
    bl _memcpy
    mov x0, x27
    mov w1, w21
    mov x2, x26
    mov x3, x23
    mov x4, x28
    CKCALL _loot_bind
    cmp w0, #0
    cset w0, eq
    CHECK "loot_bind", x20
    mov x0, x26
    LEAVE

; emit callback for programs that may make anything
Lignore:
    ret

; Lrebind(): binds the bundle x19 with its program at x20 again -> w0
Lrebind:
    ldp w1, w9, [x19, #8]
    ldr w3, [x19, #16]
    add x0, x19, #32
    add x4, x0, x1, lsl #4
    mov x2, x20
    b _loot_bind

; Lbroken(x0 bundle bytes): one bit of one word wrong. Such a program is refused, or with a low bit wrong it
; rolls without leaving its pages: the locked page behind it would end the test.
Lbroken:
    ENTER 32
    mov x19, x0
    mov w1, #1
    bl Lbind
    mov x20, x0
    ldr w21, [x20, #8]              ; words
    stp xzr, xzr, [sp]              ; refused, rolled
    mov w22, #0
1:  mov w23, #0
2:  ADR x9, Lflips
    ldr w24, [x9, x23, lsl #2]
    ldr w25, [x20, x22, lsl #2]
    eor w9, w25, w24
    str w9, [x20, x22, lsl #2]
    bl Lrebind
    cbz w0, 3f
    ldr x9, [sp]
    add x9, x9, #1
    str x9, [sp]
    b 6f
3:  cmp w23, #3                     ; the large ones would make huge numbers of items
    b.hs 6f
    ldr x9, [sp, #8]
    add x9, x9, #1
    str x9, [sp, #8]
    mov w26, #0
4:  add w9, w22, w26
    mov w10, #13
    udiv w11, w9, w10
    msub w0, w11, w10, w9
    mov w1, #-1
    ADR x9, ids
    ldr w2, [x9, #24]
    bl Lcontext
    add w0, w22, w23
    mov w1, #0
    bl Lseed
    ADR x0, lc
    mov w1, w26
    ADR x2, Lignore
    mov x3, #0
    bl _loot_run
    ldr w9, [x19, #8]
    add w26, w26, #1
    cmp w26, w9
    b.lo 4b
6:  str w25, [x20, x22, lsl #2]
    add w23, w23, #1
    cmp w23, #5
    b.lo 2b
    add w22, w22, #1
    cmp w22, w21
    b.lo 1b
    CSTR x0, "loot: %llu damaged programs refused, %llu rolled"
    bl _printf
    mov w0, #10
    bl _putchar

    ; What must be refused: sizes, offsets and references in the header and in every table
    mov w22, #2
7:  mov w0, w22
    bl Lmustfail
    add w22, w22, #1
    cmp w22, #12
    b.lo 7b
    mov w23, #0
8:  add x9, x19, #32
    add x9, x9, x23, lsl #4
    ldp w9, w24, [x9, #4]           ; LT_OFF, LT_LEN
    lsr w22, w9, #2
    lsr w24, w24, #2
    add w24, w24, w22
9:  mov w0, w22
    bl Lmustfail
    add w22, w22, #1
    cmp w22, w24
    b.lo 9b
    ldr w9, [x19, #8]
    add w23, w23, #1
    cmp w23, w9
    b.lo 8b
    bl Lrebind
    cmp w0, #0
    cset w0, eq
    CHECK "the program is whole again", x0
    LEAVE

; Lmustfail(w0 word): uses x19 and x20 of Lbroken
Lmustfail:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, xzr, [sp, #16]
    ldr w9, [x20, w0, uxtw #2]
    str w9, [sp, #24]
    eor w9, w9, #0x40000000
    str w9, [x20, w0, uxtw #2]
    bl Lrebind
    cmn w0, #1
    cset w0, eq
    ldr x1, [sp, #16]
    CHECK "a damaged reference is refused", x1
    ldp w0, w9, [sp, #16]
    ldr w9, [sp, #24]
    str w9, [x20, w0, uxtw #2]
    ldp x29, x30, [sp], #32
    ret

; Lreference(x0 records, x1 bytes): rolls every one again
Lreference:
    ENTER 32
    mov x19, x0
    add x20, x0, x1
    mov x21, #0
1:  cmp x19, x20
    b.hs 9f
    ldr w0, [x19, #RR_KIND]
    ubfx w22, w0, #8, #1            ; a container fill
    and w0, w0, #0xff
    ldr w1, [x19, #RR_STATE]
    ldr w2, [x19, #RR_ENT]
    bl Lcontext
    ldr w0, [x19, #RR_KIND]
    tbz w0, #9, 8f
    ; Horizon's files: a player broke the block, cubes have size 1, a death without an
    ; attacker is generic damage (tools/oracle2/src/client/loot.rs)
    ADR x9, lc
    ADR x10, ents
    ldr x11, [x9, #LC_THIS]
    cbnz x11, 7f
    ldr w11, [x19, #RR_STATE]
    tbnz w11, #31, 8f               ; the chests have nobody
    add x11, x10, #LE_SIZE
    str x11, [x9, #LC_THIS]
    b 8f
7:  mov w12, #1
    str w12, [x11, #LE_CUBE]
    ldr w12, [x9, #LC_DAMAGE]
    tbz w12, #31, 8f
    ADR x12, ids
    ldr w12, [x12, #32]
    str w12, [x9, #LC_DAMAGE]
8:  ldr w0, [x19, #RR_KIND]
    tbz w0, #10, 8f
    ADR x9, lc                      ; and with the empty stacks
    ldr w10, [x9, #LC_FLAGS]
    orr w10, w10, #4
    str w10, [x9, #LC_FLAGS]
8:  ldr w0, [x19, #RR_SEED]
    ldr w1, [x19, #RR_XORO]
    bl Lseed
    ADR x9, ndrops
    str wzr, [x9]
    ADR x0, lc
    ldr w1, [x19, #RR_TABLE]
    cbnz w22, 2f
    ADR x2, Lemit
    mov x3, #0
    CKCALL _loot_run
    cmp w0, #0
    cset w0, ge
    CHECK "loot_run", x21
    b 4f
2:  ADR x2, slots
    mov w3, #27
    CKCALL _loot_fill
    ADR x23, slots
    mov w24, #27
3:  mov x0, x23
    bl Lnote
    mov x0, x23
    bl _item_clear
    add x23, x23, #SK_SIZE
    subs w24, w24, #1
    b.ne 3b
4:  ADR x9, ndrops
    ldr w23, [x9]
    ldr w24, [x19, #RR_N]
    cmp w23, w24
    cset w25, eq
    mov x0, x25
    CHECK "number of stacks", x21
    cbz w25, 5f
    ADR x0, drops
    add x1, x19, #RR_SIZE
    mov w2, #12
    umull x2, w2, w24
    bl _memcmp
    cmp w0, #0
    cset w25, eq
    mov x0, x25
    CHECK "stacks", x21
    cbz w25, 5f
    ADR x9, rng
    ldp x10, x11, [x9]
    ldp x12, x13, [x19, #RR_RNG]
    ldr w14, [x19, #RR_XORO]
    cmp w14, #0
    csel x11, x11, x13, ne
    cmp x10, x12
    ccmp x11, x13, #0, eq
    cset w25, eq
    mov x0, x25
    CHECK "random state", x21
5:  cbnz w25, 6f
    ; which one it was
    ADR x9, Lshown
    ldr w10, [x9]
    cmp w10, #12
    b.hs 6f
    add w10, w10, #1
    str w10, [x9]
    ldp w9, w10, [x19, #RR_TABLE]
    ldp w11, w12, [x19, #RR_STATE]
    stp x9, x10, [sp]
    stp x11, x12, [sp, #16]
    CSTR x0, "   table %u context %u state %d seed %d"
    bl _printf
    mov w0, #10
    bl _putchar
6:  mov w9, #12
    umaddl x19, w24, w9, x19
    add x19, x19, #RR_SIZE
    add x21, x21, #1
    b 1b
9:  mov x0, x21
    LEAVE
.data
.p2align 2
Lflips: .long 1, 2, 8, 0x40000000, 0x80000000
Lshown: .long 0
; the first four 1 + nextInt(60) of minecraft:t/own in world 42: seed ^ salt, xored with the name's MD5, mixed
; (random_sequences.rs create), worked out in Python with hashlib
Lseqwant: .long 43, 6, 36, 10
.text

; Lfile(x0 path, x1 u64 *size) -> bytes, or stops
Lfile:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _rt_read_file
    cbnz x0, 1f
    CSTR x0, "a file the test just made cannot be read"
    bl _rt_panic
1:  ldp x29, x30, [sp], #16
    ret

; Lnext() -> w0 bound(1000) from rng
Lnext:
    ADR x0, rng
    mov w1, #1000
    ADR x9, lc
    ldr w9, [x9, #LC_RNGKIND]
    cbnz w9, 1f
    b _lr_bound
1:  b _xr_bound

.globl _main
_main:
    ENTER 32
    ; The generators run side by side
    CSTR x0, "test -f build/pack/26.4.1.pack || exit 1; L='python3 -I tools/pack/loot.py --pack-ids --bundle build/t_loot'; R='python3 -I test/t_loot_ref.py'; $L/all.bin & a=$!; $L/hand.bin --json test/t_loot_hand.json & b=$!; $R build/t_loot/ref.bin & c=$!; $R build/t_loot/ref_hand.bin test/t_loot_hand.json & d=$!; $R --fixtures build/t_loot/ref_fix.bin & e=$!; wait $a && wait $b && wait $c && wait $d && wait $e"
    bl _system
    cbz w0, 1f
    CSTR x0, "SKIP loot: needs build/pack and the player's jar"
    bl _puts
    b 99f
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    bl _stub_reset
    bl Lsetup

    ; the tables inside the pack
    CKCALL _loot_init
    cmp w0, #0
    cset w0, eq
    CHECK "loot_init", x0
    mov w0, #SEC_LOOT
    mov x1, sp
    bl _pack_sec
    mov x19, x0
    ldr x20, [sp]
    lsr x20, x20, #4
    mov w21, #0
2:  add x9, x19, x21, lsl #4
    ldr w0, [x9]
    bl _pack_str
    CKCALL _loot_find
    cmp w0, w21
    cset w0, eq
    CHECK "loot_find", x21
    add w21, w21, #1
    cmp w21, w20
    b.lo 2b
    CSTR x0, "minecraft:blocks/stonf"
    bl _loot_find
    cmn w0, #1
    cset w0, eq
    CHECK "loot_find of nothing", x0

    ; the invented tables, then all of the game's, each at both ends of its pages
    CSTR x0, "build/t_loot/hand.bin"
    mov x1, sp
    bl Lfile
    mov x19, x0
    CSTR x0, "build/t_loot/ref_hand.bin"
    add x1, sp, #8
    bl Lfile
    mov x20, x0
    mov w22, #2
3:  sub w22, w22, #1
    mov x0, x19
    mov w1, w22
    bl Lbind
    mov x0, x20
    ldr x1, [sp, #8]
    bl Lreference
    cbnz w22, 3b
    mov x23, x0
    CSTR x0, "build/t_loot/all.bin"
    mov x1, sp
    bl Lfile
    mov x24, x0
    CSTR x0, "build/t_loot/ref.bin"
    add x1, sp, #8
    bl Lfile
    mov x25, x0
    mov w22, #2
4:  sub w22, w22, #1
    mov x0, x24
    mov w1, w22
    bl Lbind
    cbnz w22, 5f
    mov x0, #0                      ; the second time must leave no memory behind
    ADR x1, stats1
    bl _malloc_zone_statistics
5:  mov x0, x25
    ldr x1, [sp, #8]
    bl Lreference
    mov x26, x0
    cbnz w22, 4b
    mov x0, #0
    ADR x1, stats2
    bl _malloc_zone_statistics
    ADR x9, stats1
    ldr w9, [x9]
    ADR x10, stats2
    ldr w10, [x10]
    sub w10, w10, w9
    cmp w10, #8
    cset w0, le
    CHECK "nothing leaks", x10
    stp x23, x26, [sp]
    CSTR x0, "loot: %llu rolls of invented and %llu of the game's tables compared, twice each"
    bl _printf
    mov w0, #10
    bl _putchar

    ; Horizon's own rolls, once there are any
    CSTR x0, "build/t_loot/ref_fix.bin"
    add x1, sp, #8
    bl _rt_read_file
    cbz x0, 6f
    ldr x1, [sp, #8]
    cbz x1, 6f
    bl Lreference
    str x0, [sp]
    CSTR x0, "loot: %llu rolls of Horizon's compared"
    bl _printf
    mov w0, #10
    bl _putchar
6:
    mov x0, x19
    bl Lbroken

    ; values written out
    mov x0, x19
    mov w1, #1
    bl Lbind
    ADR x19, lits
    mov x20, #0
10: ldr x0, [x19]
    cbz x0, 19f
    bl _loot_find
    mov w21, w0
    cmp w0, #0
    cset w0, ge
    CHECK "table of a literal", x20
    ldr w0, [x19, #8]
    mov w1, #-1
    ADR x9, ids
    ldr w2, [x9, #16]
    bl Lcontext
    ldr w0, [x19, #12]
    mov w1, #0
    bl Lseed
    ADR x0, lc
    mov w1, w21
    ADR x2, Lwrite
    mov x3, #0
    CKCALL _loot_run
    ldr x0, [x19, #16]
    bl Lsametext
    CHECK "literal", x20
    ldr x21, [x19, #24]
    tbnz x21, #63, 11f
    bl Lnext
    cmp w0, w21
    cset w0, eq
    CHECK "literal, next draw", x20
11: add x19, x19, #32
    add x20, x20, #1
    b 10b
19:
    ADR x19, fills
    mov x20, #0
20: ldr x0, [x19]
    cbz x0, 29f
    bl _loot_find
    mov w21, w0
    mov w0, #0
    mov w1, #-1
    mov w2, #0
    bl Lcontext
    ldr w0, [x19, #16]
    mov w1, #0
    bl Lseed
    ldr w9, [x19, #12]
    tbnz w9, #31, 21f
    ADR x0, slots
    add x0, x0, x9, lsl #5
    CSTR x1, "minecraft:dirt"
    mov w2, #1
    mov x3, #0
    bl _mk_stack
21: ADR x0, lc
    mov w1, w21
    ADR x2, slots
    ldr w3, [x19, #8]
    CKCALL _loot_fill
    ADR x22, slots
    ldr w23, [x19, #8]
22: cbz w23, 23f
    mov x0, #0
    mov x1, x22
    bl Lwrite
    mov x0, x22
    bl _item_clear
    add x22, x22, #SK_SIZE
    sub w23, w23, #1
    b 22b
23: ldr x0, [x19, #24]
    bl Lsametext
    CHECK "container", x20
    bl Lnext
    ldr w1, [x19, #20]
    cmp w0, w1
    cset w0, eq
    CHECK "container, next draw", x20
    add x19, x19, #32
    add x20, x20, #1
    b 20b
29:
    ; fortune III on ore: 1, 1, 2, 3, 4 with 1/5 each: mean 2.2 (horizon-items items.rs), sigma of 20000 = 0.0082
    CSTR x0, "minecraft:t/ore"
    bl _loot_find
    mov w21, w0
    mov w0, #3
    mov w1, #-1
    mov w2, #0
    bl Lcontext
    mov w0, #7
    mov w1, #0
    bl Lseed
    mov w20, #20000
    mov w22, #0
30: ADR x9, ndrops
    str wzr, [x9]
    ADR x0, lc
    mov w1, w21
    ADR x2, Lemit
    mov x3, #0
    bl _loot_run
    ADR x9, drops
    ldrh w9, [x9, #2]
    add w22, w22, w9
    subs w20, w20, #1
    b.ne 30b
    MOV32 w9, 43180                 ; 44000 +- 5 sigma of 164
    sub w0, w22, w9
    MOV32 w9, 1640
    cmp w0, w9
    cset w0, ls
    CHECK "fortune III mean", x22

    ; a map the game found replaces the stack; the request carries what the table asks for
    CSTR x0, "minecraft:t/map"
    bl _loot_find
    mov w21, w0
    mov w0, #0
    mov w1, #-1
    mov w2, #0
    bl Lcontext
    ADR x9, lc
    ADR x10, Lmapmade
    ADR x11, maps
    stp x10, x11, [x9, #LC_MAPFN]
    mov w0, #1
    mov w1, #0
    bl Lseed
    ADR x0, lc
    mov w1, w21
    ADR x2, Lwrite
    mov x3, #0
    CKCALL _loot_run
    CSTR x0, "filled_map*1{enchantments={mending=1},item_name=Found} "
    bl Lsametext
    CHECK "a found map", x0
    ADR x9, maps
    ldr w0, [x9]
    CHECK "map request", x0
    ; one that is not found is discarded, and so is one nobody can look for
    ADR x9, lc
    ADR x10, Lmapnone
    str x10, [x9, #LC_MAPFN]
    ADR x0, lc
    mov w1, w21
    ADR x2, Lwrite
    mov x3, #0
    bl _loot_run
    ADR x9, lc
    str xzr, [x9, #LC_MAPFN]
    ADR x0, lc
    mov w1, w21
    ADR x2, Lwrite
    mov x3, #0
    bl _loot_run
    mov x0, #0
    bl Lsametext
    CHECK "a map not found", x0

    ; random sequences: the state after creation, then a table drawing from its own
    ADR x0, sq
    mov x1, #42
    CKCALL _loot_seq_init
    ADR x0, sq
    CSTR x1, "minecraft:t/own"
    CKCALL _loot_seq_get
    mov x22, x0
    ldp x9, x10, [x0]
    MOV64 x11, 0xacbeb0c1f6168b08
    MOV64 x12, 0xfac7da62e3af548b
    cmp x9, x11
    ccmp x10, x12, #0, eq
    cset w0, eq
    CHECK "sequence seed", x0
    CSTR x0, "minecraft:t/sequence"
    bl _loot_find
    mov w21, w0
    mov w0, #0
    mov w1, #-1
    mov w2, #0
    bl Lcontext
    ADR x9, lc
    str xzr, [x9, #LC_RNG]
    ADR x10, sq
    str x10, [x9, #LC_SEQS]
    mov w23, #0
40: ADR x9, ndrops
    str wzr, [x9]
    ADR x0, lc
    mov w1, w21
    ADR x2, Lemit
    mov x3, #0
    CKCALL _loot_run
    ADR x9, ndrops
    ldr w0, [x9]
    ADR x9, Lseqwant
    ldr w9, [x9, w23, uxtw #2]
    cmp w0, w9
    cset w0, eq
    CHECK "rolls from a sequence", x23
    add w23, w23, #1
    cmp w23, #4
    b.lo 40b
    ; saved and loaded again it goes on where it was
    ldp x2, x3, [x22]
    stp x2, x3, [sp]
    ADR x0, sq
    CKCALL _loot_seq_free
    ADR x0, sq
    CSTR x1, "minecraft:t/own"
    ldp x2, x3, [sp]
    CKCALL _loot_seq_put
    ADR x0, sq
    CSTR x1, "minecraft:t/own"
    bl _loot_seq_get
    ldp x9, x10, [x0]
    ldp x2, x3, [sp]
    cmp x9, x2
    ccmp x10, x3, #0, eq
    cset w0, eq
    CHECK "sequence from a save", x0
    ADR x0, sq
    ADR x1, Lcountseq
    add x2, sp, #16
    str wzr, [sp, #16]
    CKCALL _loot_seq_each
    ldr w0, [sp, #16]
    cmp w0, #1
    cset w0, eq
    CHECK "sequences listed", x0
    ADR x0, sq
    bl _loot_seq_free
    ; without sequences a table uses the level's own random
    ADR x9, lc
    str xzr, [x9, #LC_SEQS]
    ADR x9, _stub_level
    ldr x22, [x9, #LVL_RNG]
    ADR x0, lc
    mov w1, w21
    ADR x2, Lemit
    mov x3, #0
    bl _loot_run
    ADR x9, _stub_level
    ldr x9, [x9, #LVL_RNG]
    cmp x9, x22
    cset w0, ne
    CHECK "the level's random", x0
    ADR x9, lc
    str xzr, [x9, #LC_LEVEL]
    ADR x0, lc
    mov w1, w21
    ADR x2, Lemit
    mov x3, #0
    bl _loot_run
    cmn w0, #1
    cset w0, eq
    CHECK "no random at all", x0

    ; the game's own tables with a block entity: a named shulker box keeps its name and contents, and a cracked pot falls apart into its sherds
    bl _loot_init
    bl Lblockentity
99: CSTR x0, "loot"
    bl _t_done
    LEAVE

Lcountseq:
    ldr w9, [x0]
    add w9, w9, #1
    str w9, [x0]
    ret

; map callback: checks the request and gives an enchanted filled map
Lmapmade:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    ldr x0, [x20]
    CSTR x1, "#t/shops"
    bl _strcmp
    mov w22, w0
    ldr x0, [x20, #8]
    CSTR x1, "minecraft:red_x"
    bl _strcmp
    orr w22, w22, w0
    ldp w9, w10, [x20, #16]
    ldr w11, [x20, #24]
    eor w9, w9, #1
    orr w22, w22, w9
    mov w9, #9
    eor w10, w10, w9
    orr w22, w22, w10
    orr w22, w22, w11
    cmp w22, #0
    cset w9, eq
    str w9, [x19]
    mov x0, x21
    CSTR x1, "minecraft:filled_map"
    mov w2, #1
    CSTR x3, "minecraft:mending"
    mov w4, #1
    bl _mk_stack
    mov w0, #1
    LEAVE
Lmapnone:
    mov w0, #0
    ret

; Lblockentity(): see above
Lblockentity:
    ENTER 96
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "minecraft:custom_name"
    CSTR x2, "Box"
    bl _nbtw_string
    mov x0, sp
    CSTR x1, "minecraft:container"
    mov w2, #10
    mov w3, #1
    bl _nbtw_list
    mov x0, sp
    mov x1, #0
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "slot"
    mov x2, #4
    bl _nbtw_int
    mov x0, sp
    bl _nbtw_end
    mov x0, sp
    bl _nbtw_end
    mov x0, sp
    bl _nbtw_end
    add x0, sp, #32
    ldp x1, x2, [sp]
    bl _nbtr_root
    CHECK "block entity components", x0
    ADR x19, blob
    mov x0, x19
    CSTR x1, "minecraft:shulker_box"
    mov w2, #1
    mov x3, #0
    bl _mk_stack
    mov x0, x19
    add x1, sp, #32
    bl _item_comp_set
    mov x0, sp
    bl _nbtw_free
    CSTR x0, "minecraft:shulker_box"
    bl _st_find
    mov w1, w0
    mov w0, #0
    mov w2, #0
    bl Lcontext
    ADR x20, lc
    ldr x9, [x19, #SK_COMP]
    str x9, [x20, #LC_BECOMPS]
    mov w0, #1
    mov w1, #0
    bl Lseed
    mov x0, x20
    ADR x1, Lwrite
    mov x2, #0
    CKCALL _loot_block
    CSTR x0, "shulker_box*1{container=[{slot=4}],custom_name=Box} "
    bl Lsametext
    CHECK "shulker box", x0
    mov x0, x19
    bl _item_clear

    ; a block state copied to the item, and four sherds
    CSTR x0, "minecraft:decorated_pot[cracked=true]"
    bl _st_find
    mov w1, w0
    mov w0, #0
    mov w2, #0
    bl Lcontext
    mov w0, #1
    mov w1, #0
    bl Lseed
    ADR x9, tools+5*SK_SIZE
    str x9, [x20, #LC_TOOL]
    ADR x21, slots
    mov x0, x21
    CSTR x1, "minecraft:brick"
    mov w2, #1
    mov x3, #0
    bl _mk_stack
    add x0, x21, #SK_SIZE
    CSTR x1, "minecraft:angler_pottery_sherd"
    mov w2, #1
    mov x3, #0
    bl _mk_stack
    str x21, [x20, #LC_DYN]
    mov w9, #2
    str w9, [x20, #LC_NDYN]
    mov x0, x20
    ADR x1, Lwrite
    mov x2, #0
    CKCALL _loot_block
    CSTR x0, "brick*1 angler_pottery_sherd*1 "
    bl Lsametext
    CHECK "sherds", x0
    CSTR x0, "minecraft:bee_nest[honey_level=3]"
    bl _st_find
    mov w1, w0
    mov w0, #2
    mov w2, #0
    bl Lcontext
    mov w0, #1
    mov w1, #0
    bl Lseed
    mov x0, x20
    ADR x1, Lwrite
    mov x2, #0
    bl _loot_block
    CSTR x0, "bee_nest*1{block_state={honey_level=3}} "
    bl Lsametext
    CHECK "copied state", x0
    ; a block without a table
    mov w0, #0
    mov w1, #0
    mov w2, #0
    bl Lcontext
    mov w0, #1
    mov w1, #0
    bl Lseed
    mov x0, x20
    ADR x1, Lwrite
    mov x2, #0
    CKCALL _loot_block
    cmp w0, #0
    cset w0, eq
    CHECK "air", x0
    LEAVE
