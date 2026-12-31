; Villagers: offers and trading. Ported from reference/horizon/crates/horizon-client/src/merchant.rs,
; merchant/offer.rs, game/items/trading.rs and the merchant parts of menu.rs. Main thread.
;
; The trades are read from the player's own pack (trade_set/*, villager_trade/* and the villager_trade
; tags) when they are rolled; nothing about a single trade is in here.
;
; The open trade is _vil_ts (TS_*), for one player at a time. The menu is an ordinary MN of kind
; MK_MERCHANT: slot 0 and 1 the payment, 2 the result, 3..29 the inventory, 30..38 the hotbar.
;   Reading:   TS_OFFERS + i * OF_SIZE for i < TS_N. Both change when a villager levels up: read them
;              again every frame. _vil_cost_a(OF*) is the price of the first payment with everything on
;              it, OF_A's count the price before; _vil_out(OF*) is 1 for a trade that is used up.
;   Choosing:  _vil_select(MN*, w1 index). A client of a server also sends the index.
;   Taking:    _menu_click on slot 2, as in any other menu.
;   Closing:   _menu_close, as any other menu.
; A server's merchant: _vil_client_begin(n) -> OF* zeroed, fill them, _vil_client_end(level, xp, flags).
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "stats.inc"
.include "advance.inc"

; OF: one offer
.set OF_A, 0            ; SK first payment, its count is the price without demand and discounts
.set OF_B, 32           ; SK second payment, empty = none
.set OF_R, 64           ; SK what one gets
.set OF_USES, 96        ; i32
.set OF_MAX, 100        ; i32
.set OF_XP, 104         ; i32 experience for the villager
.set OF_SPECIAL, 108    ; i32 added to the first price: reputation, Hero of the Village
.set OF_DEMAND, 112     ; i32
.set OF_MULT, 116       ; f32 price multiplier
.set OF_REWARD, 120     ; u32 1 = gives the player experience
.set OF_SIZE, 128

; OL: a growing list of offers
.set OL_PTR, 0
.set OL_N, 8            ; u32
.set OL_CAP, 12         ; u32
.set OL_SIZE, 16

; TS: the open trade
.set TS_OFFERS, 0       ; OF*
.set TS_N, 8            ; u32
.set TS_LEVEL, 12       ; i32 1..5
.set TS_XP, 16          ; i32 the villager's experience
.set TS_FUTURE, 20      ; i32 what the trade laid out would add to it
.set TS_FLAGS, 24       ; u32 TSF_*
.set TS_HINT, 28        ; u32 the chosen offer
.set TS_ACTIVE, 32      ; i32 the offer the payment fits, -1 none
.set TS_ENT, 36         ; i32 entity id of the merchant, 0 for a server's
.set TS_REP, 40         ; i32 the player's reputation
.set TS_HERO, 44        ; i32 amplifier of Hero of the Village, -1 without
.set TS_PROF, 48        ; cstr "armorer", "wandering_trader", ...
.set TS_PL, 56          ; PL*
.set TS_OWN, 64         ; OL of a server's merchant
.set TS_OPEN, 80        ; u32
.set TS_SIZE, 96
.set TSF_PROGRESS, 1    ; a villager: experience bar and level in the title
.set TSF_CLIENT, 2      ; a server's merchant
.set TSF_RESTOCK, 4     ; says that it restocks when a trade is used up

; TD: what a villager or wandering trader keeps, made when it is first needed
.set TD_LIST, 0         ; OL
.set TD_FLAGS, 16       ; u32 TDF_*
.set TD_XP, 20          ; i32
.set TD_LAST, 24        ; i64 game time of the last restock
.set TD_TODAY, 32       ; i32 restocks today
.set TD_TRADED, 36      ; u32 1 = traded with a player since the last look (gossip)
.set TD_CHECK, 40       ; i64 day of the last look at the stock
.set TD_BR, 48           ; BR* of vilbrain.s, 0 before it thinks
.set TD_FOOD, 56          ; i32 FoodLevel
.set TD_HURTAGE, 60       ; i32 the last hit that vilfolk.s counted
.set TD_GTIME, 64         ; i64 lastGossipTime
.set TD_DECAY, 72         ; i64 LastGossipDecay
.set TD_GOS, 80           ; ptr, u32 n, u32 cap: GS of vilfolk.s
.set TD_INVN, 96          ; u32 occupied slots of
.set TD_INV, 112          ; SK[8] what it carries
.set TD_HOLD, 368         ; u64[2] uuid of the player who trades with it now, 0 = nobody
.set TD_SIZE, 384
.set TDF_OFFERS, 1      ; the offers are made, even if there are none
.set TDF_FINAL, 2       ; VillagerDataFinalized
.set TDF_FOREIGN, 4     ; its type or profession is not vanilla's: kept as saved, does not trade

; Shared with passive.s and entmodel.s
.set P_VAR, EN_DATA0+1      ; u8 type: plains desert jungle savanna snow swamp taiga
.set P_VAR2, EN_DATA0+2     ; u8 profession, 0 none, then by name
.set P_COLOR, EN_DATA0+4    ; u8 level
.set P_AMB, EN_DATA0+32     ; i32 ambient sound clock
.set P_TD, EN_EXTRA+40      ; TD* or 0
.set P_SHAKE, EN_EXTRA+48   ; i32 ticks it still shakes its head
.set AMB_EVERY, 80

; The functions menu.s calls for a merchant, _menu_merchant
.set MM_CHANGED, 0      ; fn(MN*): a payment slot or the result changed
.set MM_PICKUP, 8       ; fn(MN*) -> 1 if the result may be taken
.set MM_TAKE, 16        ; fn(MN*): the result was taken
.set MM_SOUND, 24       ; fn(MN*): the result was taken with Shift
.set MM_CLOSE, 32       ; fn(MN*): the menu is closed
.set MM_VALID, 40       ; fn(const PL*) -> 1 while the merchant is alive and near
.set MM_SIZE, 48

; What the game lends this module, _vil_env. Set by alive.s
.set VE_SEQS, 0         ; SQ*: the world's random sequences
.set VE_VIT, 8          ; VT*: the player's, for Hero of the Village
.set VE_OPEN, 16        ; fn(cstr title: a key or a name) -> w0 1: opens the menu of kind MK_MERCHANT
.set VE_MAP, 24         ; fn(SK*, const JV *modifier, const f64 pos[3]) -> w0 1 when it made the map, or 0:
                        ; without it a map trade finds nothing and another trade is drawn, as in Horizon
.set VE_SIZE, 32

.ifndef VILLAGER_DEFS_ONLY
.set TAG_INT, 3
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set NW_BUF, 0
.set NW_LEN, 8
.set NW_SIZE, 32
.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_ELEM, 24
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set NV_SIZE, 48
.set NI_SIZE, 32
.set G_FREEHOOK, 280
.set EH_MAX, 4          ; in a record of SEC_ENCHANTS: highest level
.set TAGS_ENCH, 6
.set TAGS_OTHER, 7

.globl _vil_ts, _vil_env, _vil_unknown
.zerofill __DATA,__common,_vil_ts,TS_SIZE,3
.zerofill __DATA,__common,_vil_env,VE_SIZE,3
.zerofill __DATA,__common,_vil_unknown,4,2      ; kinds of modifier or number the tables have and this file has not
.zerofill __DATA,__bss,vil_ids,128,3
.zerofill __DATA,__bss,vil_oldfree,8,3
.zerofill __DATA,__bss,vil_title,256,3          ; of the open trade
; What of it is the player's: {address, bytes}, ended by 0. serve.s lets a guest's take its place (docs/seat.txt) and
; calls _vil_resume then. _vil_env is the world's
.section __DATA,__const
.p2align 3
.globl _vil_seat
_vil_seat:
    .quad _vil_ts, TS_SIZE
    .quad vil_title, 256
    .quad 0
.text

; Ids found at init
.set V_VILLAGER, 0
.set V_TRADER, 4
.set V_BOOK, 8
.set V_EBOOK, 12
.set V_EGG, 16
.set V_NAMETAG, 20
.set V_STEW, 24
.set V_YES, 28
.set V_NO, 32
.set V_TYES, 36
.set V_TNO, 40
.set V_REGEN, 44
.set V_HERO, 48
.set V_NENCH, 52
; w = the id at offset \at. Clobbers x17.
.macro ID w, at
    adrp x17, vil_ids@PAGE
    add x17, x17, vil_ids@PAGEOFF
    ldr \w, [x17, #\at]
.endm
.macro FIND fn, name
    .section __TEXT,__cstring,cstring_literals
Lfn\@: .asciz "\name"
    .section __DATA,__const
    .quad \fn, Lfn\@
.endm
.macro NAME name
    .section __TEXT,__cstring,cstring_literals
Lnm\@: .asciz "\name"
    .section __DATA,__const
    .quad Lnm\@
.endm
.section __DATA,__const
.p2align 3
Lfinds:
    FIND _ent_find, "minecraft:villager"
    FIND _ent_find, "minecraft:wandering_trader"
    FIND _item_find, "minecraft:book"
    FIND _item_find, "minecraft:enchanted_book"
    FIND _item_find, "minecraft:villager_spawn_egg"
    FIND _item_find, "minecraft:name_tag"
    FIND _item_find, "minecraft:suspicious_stew"
    FIND _snd_find, "minecraft:entity.villager.yes"
    FIND _snd_find, "minecraft:entity.villager.no"
    FIND _snd_find, "minecraft:entity.wandering_trader.yes"
    FIND _snd_find, "minecraft:entity.wandering_trader.no"
    FIND _eff_find, "minecraft:regeneration"
    FIND _eff_find, "minecraft:hero_of_the_village"
    .quad 0
; P_VAR and P_VAR2 in registry order (render.rs VILLAGER_TYPES, villager.rs)
.set NTYPES, 7
Ltypes:
.irp n, plains, desert, jungle, savanna, snow, swamp, taiga
    NAME "minecraft:\n"
.endr
.set NPROFS, 15
Lprofs:
.irp n, none, armorer, butcher, cartographer, cleric, farmer, fisherman, fletcher, leatherworker, librarian, mason, nitwit, shepherd, toolsmith, weaponsmith
    NAME "minecraft:\n"
.endr
.section __TEXT,__const
.p2align 2
Llevelxp: .long 0, 10, 70, 150, 250     ; VillagerData.NEXT_LEVEL_XP_THRESHOLDS
.text

; ISEMPTY sk: Z set when the stack is empty. Clobbers w9, w10.
.macro ISEMPTY sk
    ldp w9, w10, [\sk, #SK_ITEM]
    cmp w10, #0
    ccmp w9, #0, #4, gt
.endm

; _vil_init(): after the pack is open and entity.s and passive.s are ready
FN _vil_init
    ENTER
    ADR x19, vil_ids
    ADR x20, Lfinds
1:  ldp x9, x0, [x20], #16
    cbz x9, 2f
    blr x9
    str w0, [x19], #4
    b 1b
2:  mov w0, #SEC_ENCHANTS
    str xzr, [sp, #-16]!
    mov x1, sp
    bl _pack_sec
    ldr x9, [sp], #16
    mov x10, #68
    udiv x9, x9, x10
    str w9, [x19]
    bl _vf_init
    ADR x9, _menu_merchant
    ADR x10, _vil_update
    ADR x11, Lmay_take
    stp x10, x11, [x9, #MM_CHANGED]
    ADR x10, Ltaken
    ADR x11, Lshift_sound
    stp x10, x11, [x9, #MM_TAKE]
    ADR x10, Lclosed
    ADR x11, _vil_menu_valid
    stp x10, x11, [x9, #MM_CLOSE]
    ADR x9, _ent_g
    ldr x10, [x9, #G_FREEHOOK]
    ADR x11, Lfreed
    cmp x10, x11
    b.eq 3f
    str x11, [x9, #G_FREEHOOK]
    ADR x9, vil_oldfree
    str x10, [x9]
3:  ADR x9, _vil_ts
    mov w10, #-1
    str w10, [x9, #TS_ACTIVE]
    mov w0, #0
    LEAVE

; Lfreed(EN*): a record is about to be used again
Lfreed:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    bl _vil_trader
    cbz w0, 1f
    ldr x20, [x19, #P_TD]
    str xzr, [x19, #P_TD]
    cbz x20, 1f
    mov x0, x19
    mov x1, x20
    bl Ldropoffers
    mov x0, x20
    bl _vbr_free
    mov x0, x20
    bl _vf_free
    mov x0, x20
    bl _rt_free
1:  mov x0, x19
    ADR x9, vil_oldfree
    ldr x9, [x9]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    cbz x9, 2f
    br x9
2:  ret

; dropoffers(const EN*, TD*): frees its offers. The screen reads them every frame: an open trade with it is
; left without any
Ldropoffers:
    ADR x9, _vil_ts
    ldr w10, [x0, #EN_ID]
    ldr w11, [x9, #TS_ENT]
    cbz w11, 1f
    cmp w10, w11
    b.ne 1f
    str xzr, [x9, #TS_OFFERS]
    str wzr, [x9, #TS_N]
    mov w10, #-1
    str w10, [x9, #TS_ACTIVE]
1:  add x0, x1, #TD_LIST
    b _vil_list_free

; _vil_trader(const EN*) -> w0 1 villager, 2 wandering trader, 0 neither. Leaf, clobbers x9, x10, x17.
FN _vil_trader
    ldr w9, [x0, #EN_TYPE]
    mov w0, #1
    ID w10, V_VILLAGER
    cmp w9, w10
    b.eq 1f
    mov w0, #2
    ID w10, V_TRADER
    cmp w9, w10
    csel w0, w0, wzr, eq
1:  ret

; _vil_data(EN*) -> its TD*, made if it has none
FN _vil_data
    ldr x9, [x0, #P_TD]
    cbz x9, 1f
    mov x0, x9
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x0, #TD_SIZE
    bl _rt_alloc
    mov w9, #TDF_FINAL
    str w9, [x0, #TD_FLAGS]
    ldr x9, [sp, #16]
    str x0, [x9, #P_TD]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- lists of offers

; offer_clear(OF*): releases its stacks and makes it zero
Loffer_clear:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl _item_clear
    add x0, x19, #OF_B
    bl _item_clear
    add x0, x19, #OF_R
    bl _item_clear
    stp xzr, xzr, [x19, #OF_USES]
    stp xzr, xzr, [x19, #OF_DEMAND]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _vil_list_free(OL*)
FN _vil_list_free
    ENTER
    mov x19, x0
    ldr x20, [x19, #OL_PTR]
    ldr w21, [x19, #OL_N]
    mov x22, x20
1:  cbz w21, 2f
    mov x0, x22
    bl Loffer_clear
    add x22, x22, #OF_SIZE
    sub w21, w21, #1
    b 1b
2:  mov x0, x20
    bl _rt_free
    stp xzr, xzr, [x19]
    LEAVE

; _vil_list_add(OL*, OF *from) -> the new OF*. Its stacks move over: from is zero afterwards.
FN _vil_list_add
    ENTER
    mov x19, x0
    mov x20, x1
    ldp w21, w22, [x19, #OL_N]
    cmp w21, w22
    b.lo 1f
    lsl w22, w22, #1
    mov w9, #8
    cmp w22, w9
    csel w22, w22, w9, hi
    lsl x0, x22, #7
    bl _rt_alloc
    mov x23, x0
    ldr x24, [x19, #OL_PTR]
    str x23, [x19, #OL_PTR]
    str w22, [x19, #OL_CAP]
    cbz x24, 1f
    mov x1, x24
    lsl x2, x21, #7
    bl _memcpy
    mov x0, x24
    bl _rt_free
1:  ldr x0, [x19, #OL_PTR]
    add x0, x0, x21, lsl #7
    add w9, w21, #1
    str w9, [x19, #OL_N]
.irp at, 0, 32, 64, 96
    ldp q0, q1, [x20, #\at]
    stp q0, q1, [x0, #\at]
    stp xzr, xzr, [x20, #\at]
    stp xzr, xzr, [x20, #\at+16]
.endr
    LEAVE

; ---------------------------------------------------------------- reading the tables

; JSUB jv, path, at: finds path in the JSON value \jv, into the JV at [sp,#\at]. Z set when it is there.
.macro JSUB jv, path, at
    ldp x0, x1, [\jv, #JV_PTR]
    CSTR x2, "\path"
    add x3, sp, #\at
    bl _json_find
    cmp w0, #1
.endm
; JIS at, name: w0 = 1 if the string in the JV at [sp,#\at] is minecraft:\name
.macro JIS at, name
    add x0, sp, #\at
    CSTR x1, "minecraft:\name"
    bl Ljis
.endm

; jfull(const JV*, char out[256]) -> w0 1, or 0 when it is no string: the name with its namespace. A
; leading # is left out.
Ljfull:
    ENTER 272
    mov x19, x1
    strb wzr, [x19]
    ldr w9, [x0, #JV_TYPE]
    cmp w9, #'s'
    b.ne 8f
    add x20, sp, #16
    strb wzr, [x20]
    mov x1, x20
    mov x2, #256
    bl _json_str
    ldrb w9, [x20]
    cmp w9, #'#'
    cinc x20, x20, eq
    mov x0, x20
    mov w1, #':'
    bl _strchr
    CSTR x2, "%s"
    CSTR x9, "minecraft:%s"
    cmp x0, #0
    csel x2, x2, x9, ne
    str x20, [sp]
    mov x0, x19
    mov x1, #256
    bl _snprintf
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; jis(const JV*, cstr full name) -> w0 1 if it is that name, with or without namespace
Ljis:
    ENTER 256
    mov x19, x1
    mov x1, sp
    bl Ljfull
    cbz w0, 9f
    mov x0, sp
    mov x1, x19
    bl _strcmp
    cmp w0, #0
    cset w0, eq
9:  LEAVE

; jelem(const JV *array, w1 index, JV *out) -> w0 1 or 0
Ljelem:
    ENTER 32
    mov x19, x0
    mov x20, x2
    str x1, [sp]
    add x0, sp, #16
    mov x1, #16
    CSTR x2, "%d"
    bl _snprintf
    ldp x0, x1, [x19, #JV_PTR]
    add x2, sp, #16
    mov x3, x20
    bl _json_find
    cmp w0, #1
    cset w0, eq
    LEAVE

; int(XR*, const JV*) -> w0: an int provider. merchant.rs int_provider
Lint:
    ENTER 48
    ; [sp] JV, [sp,#24] JV
    mov x19, x0
    mov x20, x1
    ldr w9, [x20, #JV_TYPE]
    cmp w9, #'n'
    b.eq 1f
    cmp w9, #'o'
    b.ne 8f
    JSUB x20, "type", 0
    b.ne 5f
    JIS 0, "uniform"
    cbnz w0, 2f
    JIS 0, "add"
    cbnz w0, 3f
    JIS 0, "binomial"
    cbnz w0, 4f
    JIS 0, "constant"
    cbnz w0, 5f
    bl Lunknown
5:  JSUB x20, "value", 0
    b.ne 8f
    ldr w9, [sp, #JV_TYPE]
    cmp w9, #'n'
    b.ne 8f
    mov x20, sp
1:  ldr x0, [x20, #JV_PTR]
    mov x1, #0
    mov w2, #10
    bl _strtol
    b 9f
2:  JSUB x20, "min", 0
    b.ne 8f
    JSUB x20, "max", 24
    b.ne 8f
    ldr x0, [sp]
    mov x1, #0
    mov w2, #10
    bl _strtol
    mov w21, w0
    ldr x0, [sp, #24]
    mov x1, #0
    mov w2, #10
    bl _strtol
    subs w1, w0, w21
    mov w0, w21
    b.le 9f
    add w1, w1, #1
    mov x0, x19
    bl _xr_bound
    add w0, w0, w21
    b 9f
3:  JSUB x20, "inputs", 0
    b.ne 8f
    mov w21, #0
    mov x22, #0                     ; summed in a long, then clamped
31: mov x0, sp
    mov w1, w21
    add x2, sp, #24
    bl Ljelem
    cbz w0, 32f
    mov x0, x19
    add x1, sp, #24
    bl Lint
    add x22, x22, w0, sxtw
    add w21, w21, #1
    b 31b
32: mov x9, #0x7fffffff
    cmp x22, x9
    csel x22, x22, x9, lt
    mvn x9, x9
    cmp x22, x9
    csel x0, x22, x9, gt
    b 9f
4:  JSUB x20, "n", 0
    b.ne 8f
    mov x0, x19
    mov x1, sp
    bl Lint
    mov w21, w0
    JSUB x20, "p", 0
    b.ne 8f
    mov x0, x19
    mov x1, sp
    bl Lfloat
    fmov s8, s0
    mov w22, #0
41: cmp w21, #0
    b.le 42f
    mov x0, x19
    bl _xr_float
    fcmp s0, s8
    cinc w22, w22, mi
    sub w21, w21, #1
    b 41b
42: mov w0, w22
    b 9f
8:  mov w0, #0
9:  LEAVE

; float(XR*, const JV*) -> s0: a float provider. merchant.rs float_provider
Lfloat:
    ENTER 32
    mov x19, x0
    mov x20, x1
    ldr w9, [x20, #JV_TYPE]
    cmp w9, #'n'
    b.eq 1f
    cmp w9, #'o'
    b.ne 8f
    JSUB x20, "type", 0
    b.ne 2f
    JIS 0, "uniform"
    cbnz w0, 3f
2:  JSUB x20, "value", 0
    b.ne 8f
    mov x20, sp
1:  ldr x0, [x20, #JV_PTR]
    mov x1, #0
    bl _strtod
    fcvt s0, d0
    b 9f
3:  JSUB x20, "min", 0
    b.ne 8f
    mov x0, x19
    mov x1, sp
    bl Lfloat
    fmov s8, s0
    JSUB x20, "max", 0
    b.ne 8f
    mov x0, x19
    mov x1, sp
    bl Lfloat
    fmov s9, s0
    mov x0, x19
    bl _xr_float
    fsub s1, s9, s8
    fmul s0, s0, s1
    fadd s0, s0, s8
    b 9f
8:  fmov s0, wzr
9:  LEAVE

; unknown(): counts something the tables ask for and this file does not know. Leaf.
Lunknown:
    ADR x9, _vil_unknown
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret

; taglist(w0 tag or -1) -> x0 its ids in vanilla's order, w1 how many. SEC_RECDATA word 2 is the index of
; {n, n lists by tag}; list 0 means ascending, as in SEC_TAGIDS.
Ltaglist:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov w19, w0
    tbnz w0, #31, 8f
    mov w0, #SEC_RECDATA
    mov x1, #0
    bl _pack_sec
    ldr w9, [x0, #8]
    add x9, x0, x9, lsl #2
    ldr w10, [x9], #4
    cmp w19, w10
    b.hs 1f
    ldr w9, [x9, w19, uxtw #2]
    cbz w9, 1f
    add x0, x0, x9, lsl #2
    ldr w1, [x0], #4
    b 9f
1:  mov w0, #SEC_TAGS
    mov x1, #0
    bl _pack_sec
    add x9, x0, w19, uxtw #4
    ldp w19, w20, [x9, #TG_FIRST]
    mov w0, #SEC_TAGIDS
    mov x1, #0
    bl _pack_sec
    add x0, x0, w19, uxtw #2
    mov w1, w20
    b 9f
8:  mov x0, #0
    mov w1, #0
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- components

; edit(const SK*, cstr key, NW*): opens a compound with all its components but `key`
Ledit:
    ENTER 128
    ; [sp] NI, [sp,#32] NV, [sp,#80] NV of the root
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x0, x21
    bl _nbtw_init
    mov x0, x21
    CSTR x1, ""
    bl _nbtw_begin
    ldr x9, [x19, #SK_COMP]
    cbz x9, 3f
    add x0, sp, #80
    add x1, x9, #CM_BYTES
    ldr w2, [x9, #CM_LEN]
    bl _nbtr_root
    cbz w0, 3f
    mov x0, x20
    bl _strlen
    mov x22, x0
    mov x0, sp
    add x1, sp, #80
    bl _nbtr_iter
1:  mov x0, sp
    add x1, sp, #32
    bl _nbtr_next
    cbz w0, 3f
    ldr w9, [sp, #32+NV_KEYLEN]
    cmp w9, w22
    b.ne 2f
    ldr x0, [sp, #32+NV_KEY]
    mov x1, x20
    mov x2, x22
    bl _memcmp
    cbz w0, 1b
2:  mov x0, x21
    add x1, sp, #32
    bl Lentry
    b 1b
3:  ldr w2, [x19, #SK_DAMAGE]
    cbz w2, 4f
    mov x0, x21
    CSTR x1, "minecraft:damage"
    bl _nbtw_int
4:  LEAVE

; entry(NW*, const NV*): an entry of a compound as it was read, type and key included
Lentry:
    ldr x9, [x1, #NV_KEY]
    sub x9, x9, #3
    ldr x2, [x1, #NV_END]
    sub x2, x2, x9
    mov x1, x9
    b _nbtw_raw

; edited(SK*, NW*): closes the compound and makes it the stack's components
Ledited:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    mov x0, x1
    bl _nbtw_end
    ldr x9, [sp, #24]
    add x0, sp, #32
    ldp x1, x2, [x9, #NW_BUF]
    bl _nbtr_root
    cbz w0, 1f
    ldr x0, [sp, #16]
    add x1, sp, #32
    bl _item_comp_set
1:  ldr x0, [sp, #24]
    bl _nbtw_free
    ldp x29, x30, [sp], #80
    ret

; enchant(SK*, w1 enchantment, w2 level): ItemStack.enchant: books store it, and a level only rises
Lenchant:
    ENTER 192
    ; [sp] NW, [sp,#32] NI, [sp,#64] NV of the old list, [sp,#112] NV
    mov x19, x0
    mov w22, w2
    mov w20, w1
    mov w0, #SEC_ENCHANTS
    mov x1, #0
    bl _pack_sec
    ldr w0, [x0, w20, uxtw #2]
    bl _pack_str
    mov x20, x0                     ; its name
    CSTR x21, "minecraft:enchantments"
    CSTR x9, "minecraft:stored_enchantments"
    ldr w10, [x19, #SK_ITEM]
    ID w11, V_EBOOK
    cmp w10, w11
    csel x21, x9, x21, eq
    mov x0, x19
    mov x1, x21
    mov x2, sp
    bl Ledit
    mov x0, sp
    mov x1, x21
    bl _nbtw_begin
    mov x0, x19
    mov x1, x21
    add x2, sp, #64
    bl _item_comp_get
    cmp w0, #TAG_COMPOUND
    b.ne 3f
    mov x0, x20
    bl _strlen
    mov x23, x0
    add x0, sp, #32
    add x1, sp, #64
    bl _nbtr_iter
1:  add x0, sp, #32
    add x1, sp, #112
    bl _nbtr_next
    cbz w0, 3f
    ldr w9, [sp, #112+NV_KEYLEN]
    cmp w9, w23
    b.ne 2f
    ldr x0, [sp, #112+NV_KEY]
    mov x1, x20
    mov x2, x23
    bl _memcmp
    cbnz w0, 2f
    add x0, sp, #112
    bl _nbtr_int
    cmp w0, w22
    csel w22, w0, w22, gt
    b 1b
2:  mov x0, sp
    add x1, sp, #112
    bl Lentry
    b 1b
3:  mov x0, sp
    mov x1, x20
    mov w2, w22
    bl _nbtw_int
    mov x0, sp
    bl _nbtw_end
    mov x0, x19
    mov x1, sp
    bl Ledited
    LEAVE

; set_potion(SK*, cstr full name)
Lset_potion:
    ENTER 32
    mov x19, x0
    mov x20, x1
    CSTR x1, "minecraft:potion_contents"
    mov x2, sp
    bl Ledit
    mov x0, sp
    CSTR x1, "minecraft:potion_contents"
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "potion"
    mov x2, x20
    bl _nbtw_string
    mov x0, sp
    bl _nbtw_end
    mov x0, x19
    mov x1, sp
    bl Ledited
    LEAVE

; ---------------------------------------------------------------- rolling offers

; RS: one roll of a trade set
.set RS_RNG, 0          ; XR*
.set RS_TYPE, 8         ; cstr full villager type
.set RS_POS, 16         ; const f64[3]
.set RS_LIST, 24        ; OL*
.set RS_OF, 32          ; the offer in the making
.set RS_SIZE, RS_OF+OF_SIZE
.set MAXPOOL, 256       ; trades of a set, enchantments or potions of a list

; _vil_roll(OL*, SQ*, cstr set "armorer/level_1", cstr full villager type, const f64 pos[3]) -> w0 offers
; added, or -1 when there is no such set. AbstractVillager.addOffersFromTradeSet
.set LR_PATH, RS_SIZE
.set LR_JV, LR_PATH+512
.set LR_POT, LR_JV+32
.set LR_SIZE, LR_POT+MAXPOOL*4
FN _vil_roll
    ENTER LR_SIZE
    mov x19, sp
    mov x20, x1                     ; SQ
    mov x21, x2
    stp x3, x4, [x19, #RS_TYPE]
    str x0, [x19, #RS_LIST]
    add x0, sp, #RS_OF
    mov x1, #OF_SIZE
    bl _bzero
    str x21, [sp, #-16]!
    add x0, sp, #16+LR_PATH
    mov x1, #256
    CSTR x2, "trade_set/%s"
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #LR_PATH
    add x1, sp, #LR_JV+JV_LEN
    bl _json_file
    cbz x0, 8f
    str x0, [sp, #LR_JV+JV_PTR]
    mov w9, #'o'
    str w9, [sp, #LR_JV+JV_TYPE]
    add x9, sp, #LR_JV
    ldp x22, x23, [x9]              ; the set's text
    mov w28, #0                     ; offers made
    mov x0, x22
    mov x1, x23
    CSTR x2, "random_sequence"
    add x3, sp, #LR_JV
    bl _json_find
    cmp w0, #1
    b.ne 7f
    add x0, sp, #LR_JV
    add x1, sp, #LR_PATH
    bl Ljfull
    cbz w0, 7f
    mov x0, x20
    add x1, sp, #LR_PATH
    bl _loot_seq_get
    str x0, [x19, #RS_RNG]
    ; what may come up: a tag's trades in its order
    mov x0, x22
    mov x1, x23
    CSTR x2, "trades"
    add x3, sp, #LR_JV
    bl _json_find
    cmp w0, #1
    b.ne 7f
    add x0, sp, #LR_JV
    add x1, sp, #LR_PATH
    bl Ljfull
    cbz w0, 6f
    add x9, sp, #LR_PATH
    str x9, [sp, #-16]!
    add x0, sp, #16+LR_PATH+256
    mov x1, #256
    CSTR x2, "minecraft:villager_trade#%s"
    bl _snprintf
    add sp, sp, #16
    mov w0, #TAGS_OTHER
    add x1, sp, #LR_PATH+256
    bl _tag_find
    bl Ltaglist
    mov w9, #MAXPOOL
    cmp w1, w9
    csel w24, w1, w9, lo            ; trades left
    cbz w24, 7f
    mov x1, x0
    add x0, sp, #LR_POT
    ubfiz x2, x24, #2, #32
    bl _memcpy
    mov x0, x22
    mov x1, x23
    CSTR x2, "amount"
    add x3, sp, #LR_JV
    bl _json_find
    cmp w0, #1
    b.ne 7f
    ldr x0, [x19, #RS_RNG]
    add x1, sp, #LR_JV
    bl Lint
    mov w25, w0                     ; offers wanted
    mov x0, x22
    mov x1, x23
    CSTR x2, "allow_duplicates"
    add x3, sp, #LR_JV
    bl _json_find
    cmp w0, #1
    ldr w9, [sp, #LR_JV+JV_TYPE]
    mov w10, #'t'
    ccmp w9, w10, #0, eq
    cset w26, eq
1:  cmp w28, w25
    b.ge 7f
    cbz w24, 7f
    ldr x0, [x19, #RS_RNG]
    mov w1, w24
    bl _xr_bound
    mov w27, w0
    add x9, sp, #LR_POT
    ldr w20, [x9, w27, uxtw #2]
    cbnz w26, 2f
    bl 5f
2:  mov x0, x19
    mov w1, w20
    bl Loffer
    cbz w0, 3f
    ldr x0, [x19, #RS_LIST]
    add x1, x19, #RS_OF
    bl _vil_list_add
    add w28, w28, #1
    b 1b
3:  add x0, x19, #RS_OF
    bl Loffer_clear
    cbz w26, 1b
    bl 5f
    b 1b
    ; takes trade w27 out of the list, the others keep their order
5:  sub w24, w24, #1
    add x9, sp, #LR_POT
    add x9, x9, w27, uxtw #2
    sub w10, w24, w27
51: cbz w10, 52f
    ldr w11, [x9, #4]
    str w11, [x9], #4
    sub w10, w10, #1
    b 51b
52: ret
6:  bl Lunknown                     ; a list of trades in place of a tag: vanilla has none
7:  mov w0, w28
    LEAVE
8:  mov w0, #-1
    LEAVE

; offer(RS*, w1 id of the trade) -> w0 1 when RS_OF is an offer. VillagerTrade.getOffer
.set LO_PATH, 0
.set LO_JV, 256
.set LO_EL, 288
.set LO_SIZE, 320
Loffer:
    ENTER LO_SIZE
    mov x19, x0
    CSTR x0, "minecraft:villager_trade"
    bl _reg_name
    cbz x0, 8f
    mov w1, #':'
    mov x20, x0
    bl _strchr
    add x9, x0, #1
    cmp x0, #0
    csel x20, x9, x20, ne
    str x20, [sp, #-16]!
    add x0, sp, #16+LO_PATH
    mov x1, #256
    CSTR x2, "villager_trade/%s"
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #LO_PATH
    add x1, sp, #LO_JV+JV_LEN
    bl _json_file
    cbz x0, 8f
    ldr x21, [sp, #LO_JV+JV_LEN]
    mov x20, x0
.macro FIELD path                   ; into LO_JV, Z set when it is there
    mov x0, x20
    mov x1, x21
    CSTR x2, "\path"
    add x3, sp, #LO_JV
    bl _json_find
    cmp w0, #1
.endm
    ; only for villagers of one type, or of several
    FIELD "merchant_predicate|predicate|minecraft:predicates|minecraft:villager/variant"
    b.ne 2f
    ldr w9, [sp, #LO_JV+JV_TYPE]
    cmp w9, #'a'
    b.eq 1f
    cmp w9, #'s'
    b.ne 2f
    add x0, sp, #LO_JV
    ldr x1, [x19, #RS_TYPE]
    bl Ljis
    cbz w0, 8f
    b 2f
1:  mov w22, #0
11: add x0, sp, #LO_JV
    mov w1, w22
    add x2, sp, #LO_EL
    bl Ljelem
    cbz w0, 8f
    add x0, sp, #LO_EL
    ldr x1, [x19, #RS_TYPE]
    bl Ljis
    add w22, w22, #1
    cbz w0, 11b
2:  ; what it gives
    FIELD "gives|id"
    b.ne 8f
    add x0, sp, #LO_JV
    add x1, sp, #LO_PATH
    bl Ljfull
    add x0, sp, #LO_PATH
    bl _item_find
    tbnz w0, #31, 8f
    mov w22, w0
    mov w23, #1
    FIELD "gives|count"
    b.ne 3f
    ldr x0, [x19, #RS_RNG]
    add x1, sp, #LO_JV
    bl Lint
    mov w23, w0
3:  add x0, x19, #RS_OF+OF_R
    mov w1, w22
    mov w2, w23
    bl _item_set
    mov w24, #0                     ; added to the first price
    FIELD "given_item_modifier"
    b.ne 5f
    ldr w9, [sp, #LO_JV+JV_TYPE]
    cmp w9, #'o'
    b.ne 4f
    mov x0, x19
    add x1, sp, #LO_JV
    bl Lmodify
    tbnz w0, #31, 8f
    mov w24, w0
    b 5f
4:  cmp w9, #'a'
    b.ne 5f
    mov w22, #0
41: add x0, sp, #LO_JV
    mov w1, w22
    add x2, sp, #LO_EL
    bl Ljelem
    cbz w0, 5f
    mov x0, x19
    add x1, sp, #LO_EL
    bl Lmodify
    tbnz w0, #31, 8f
    add w24, w24, w0
    add w22, w22, #1
    b 41b
5:  FIELD "double_trade_price_enchantments"
    b.ne 6f
    add x0, x19, #RS_OF+OF_R
    add x1, sp, #LO_JV
    bl Lstores_one_of
    lsl w24, w24, w0
6:  FIELD "wants"
    b.ne 8f
    mov x0, x19
    add x1, sp, #LO_JV
    mov w2, w24
    add x3, x19, #RS_OF+OF_A
    bl Lcost
    cbz w0, 9f
    FIELD "additional_wants"
    b.ne 7f
    mov x0, x19
    add x1, sp, #LO_JV
    mov w2, #0
    add x3, x19, #RS_OF+OF_B
    bl Lcost
    cbz w0, 9f
7:  mov w22, #4
    FIELD "max_uses"
    b.ne 71f
    ldr x0, [x19, #RS_RNG]
    add x1, sp, #LO_JV
    bl Lint
    mov w22, w0
71: cmp w22, #1
    csinc w22, w22, wzr, gt
    str w22, [x19, #RS_OF+OF_MAX]
    mov w22, #1
    FIELD "xp"
    b.ne 72f
    ldr x0, [x19, #RS_RNG]
    add x1, sp, #LO_JV
    bl Lint
    mov w22, w0
72: bic w22, w22, w22, asr #31
    str w22, [x19, #RS_OF+OF_XP]
    str wzr, [x19, #RS_OF+OF_MULT]
    FIELD "reputation_discount"
    b.ne 73f
    ldr x0, [x19, #RS_RNG]
    add x1, sp, #LO_JV
    bl Lfloat
    fmov s1, wzr
    fcmp s0, s1
    fcsel s0, s0, s1, gt
    str s0, [x19, #RS_OF+OF_MULT]
73: mov w9, #1
    str w9, [x19, #RS_OF+OF_REWARD]
    mov w0, #1
    LEAVE
8:  mov w0, #0
9:  LEAVE

; stores_one_of(const SK*, const JV *tag) -> w0 1 if an enchantment stored in the book is in the tag
Lstores_one_of:
    ENTER 384
    ; [sp] name, [sp,#256] NI, [sp,#288] NV, [sp,#336] NV
    mov x19, x0
    mov x0, x1
    mov x1, sp
    bl Ljfull
    mov w0, #TAGS_ENCH
    mov x1, sp
    bl _tag_find
    mov w20, w0
    mov x0, x19
    CSTR x1, "minecraft:stored_enchantments"
    add x2, sp, #288
    bl _item_comp_get
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    add x0, sp, #256
    add x1, sp, #288
    bl _nbtr_iter
1:  add x0, sp, #256
    add x1, sp, #336
    bl _nbtr_next
    cbz w0, 8f
    ldr w21, [sp, #336+NV_KEYLEN]
    cmp w21, #255
    b.hi 1b
    mov x0, sp
    ldr x1, [sp, #336+NV_KEY]
    mov x2, x21
    bl _memcpy
    mov x9, sp
    strb wzr, [x9, x21]
    mov x0, sp
    bl _ench_find
    tbnz w0, #31, 1b
    mov w1, w0
    mov w0, w20
    bl _tag_has
    cbz w0, 1b
    b 9f
8:  mov w0, #0
9:  LEAVE

; cost(RS*, const JV*, w2 added, SK *out) -> w0 1, or 0 when nothing would be paid. TradeCost.toItemCost
Lcost:
    ENTER 1104
    ; [sp] text, [sp,#1024] JV, [sp,#1056] NW
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov x22, x3
    JSUB x20, "id", 1024
    b.ne 8f
    add x0, sp, #1024
    mov x1, sp
    bl Ljfull
    mov x0, sp
    bl _item_find
    tbnz w0, #31, 8f
    mov w23, w0
    mov w24, #1
    JSUB x20, "count", 1024
    b.ne 1f
    ldr x0, [x19, #RS_RNG]
    add x1, sp, #1024
    bl Lint
    mov w24, w0
1:  mov w0, w23
    bl _item_rec
    ldrh w9, [x0, #IT_MAXSTACK]
    add w2, w24, w21
    cmp w2, w9
    csel w2, w2, w9, lt
    cmp w2, #1
    b.lt 8f
    mov x0, x22
    mov w1, w23
    bl _item_set
    JSUB x20, "components", 1024
    b.ne 7f
    add x9, sp, #1024
    ldp x1, x2, [x9]                ; JSON reads as SNBT too
    cmp x2, #1024
    b.hs 2f
    mov x9, sp
    strb wzr, [x9, x2]
    mov x0, sp
    bl _memcpy
    add x0, sp, #1056
    bl _nbtw_init
    mov x0, sp
    add x1, sp, #1056
    bl _snbt_compound
    mov w23, w0
    cbz w0, 3f
    mov x0, sp
    add x9, sp, #1056
    ldp x1, x2, [x9, #NW_BUF]
    bl _nbtr_root
    mov w23, w0
    cbz w0, 3f
    mov x0, x22
    mov x1, sp
    bl _item_comp_set
3:  add x0, sp, #1056
    bl _nbtw_free
    cbnz w23, 7f
2:  bl Lunknown
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; pool(const JV *options, u32 out[1+MAXPOOL]): the enchantments of a tag, or all of them
Lpool:
    ENTER 256
    mov x19, x0
    mov x20, x1
    ldr w9, [x19, #JV_TYPE]
    cbz w9, 3f
    mov x1, sp
    bl Ljfull
    cbz w0, 8f
    ldr x9, [x19, #JV_PTR]
    ldrb w9, [x9]
    cmp w9, #'#'
    b.ne 2f
    mov w0, #TAGS_ENCH
    mov x1, sp
    bl _tag_find
    bl Ltaglist
    mov w9, #MAXPOOL
    cmp w1, w9
    csel w1, w1, w9, lo
    str w1, [x20], #4
    ubfiz x2, x1, #2, #32
    mov x1, x0
    mov x0, x20
    cbz x2, 9f
    bl _memcpy
    b 9f
2:  mov x0, sp                      ; one by name
    bl _ench_find
    tbnz w0, #31, 8f
    mov w9, #1
    stp w9, w0, [x20]
    b 9f
3:  ID w9, V_NENCH
    str w9, [x20], #4
    mov w10, #0
4:  cmp w10, w9
    b.hs 9f
    str w10, [x20], #4
    add w10, w10, #1
    b 4b
8:  str wzr, [x20]
    bl Lunknown
9:  LEAVE

; maxlevel(w0 enchantment) -> w0
Lmaxlevel:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    mov w0, #SEC_ENCHANTS
    mov x1, #0
    bl _pack_sec
    ID w9, V_NENCH
    add x0, x0, w9, uxtw #2
    ldr w9, [sp, #16]
    add x0, x0, x9, lsl #6
    ldr w0, [x0, #EH_MAX]
    ldp x29, x30, [sp], #32
    ret

; flag(const JV*, cstr path) -> w0 1 for true, 0 for false, -1 when it is not there
Lflag:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    mov x2, x1
    ldp x0, x1, [x0, #JV_PTR]
    add x3, sp, #16
    bl _json_find
    cmp w0, #1
    mov w0, #-1
    b.ne 1f
    ldr w9, [sp, #16+JV_TYPE]
    cmp w9, #'t'
    cset w0, eq
1:  ldp x29, x30, [sp], #48
    ret

; modify(RS*, const JV*) -> w0 what it adds to the price, or -1: no offer. The loot functions trades use;
; merchant.rs apply_modifier
.set LM_A, 0
.set LM_B, 32
.set LM_NW, 64
.set LM_SUM, 96
.set LM_PICKS, 128
.set LM_NAME, LM_PICKS+512
.set LM_TAG, LM_NAME+256
.set LM_POOL, LM_TAG+288
.set LM_SIZE, LM_POOL+16+MAXPOOL*4
Lmodify:
    ENTER LM_SIZE
    mov x19, x0
    mov x20, x1
    add x21, x19, #RS_OF+OF_R
    ldr x22, [x19, #RS_RNG]
    JSUB x20, "type", LM_A
    b.eq 1f
    JSUB x20, "function", LM_A
    b.ne 90f
1:
.macro KIND name, to
    JIS LM_A, "\name"
    cbnz w0, \to
.endm
    KIND "enchant_with_levels", 10f
    KIND "enchant_randomly", 20f
    KIND "filtered", 30f
    KIND "set_potion", 40f
    KIND "set_random_potion", 45f
    KIND "set_random_dyes", 50f
    KIND "set_stew_effect", 60f
    KIND "exploration_map", 70f
    KIND "discard", 98f
90: bl Lunknown
    b 97f

10: ; enchanted as at a table of that level
    JSUB x20, "levels", LM_B
    b.ne 90b
    mov x0, x22
    add x1, sp, #LM_B
    bl Lint
    mov w23, w0
    bl Loptions
    add x0, sp, #LM_PICKS
    ldr w1, [x21, #SK_ITEM]
    mov w2, w23
    add x3, sp, #LM_POOL
    mov x4, x22
    bl _loot_ench_select
    mov w24, w0
    ldp w9, w2, [x21, #SK_ITEM]
    ID w10, V_BOOK
    cmp w9, w10
    b.ne 11f
    mov x0, x21
    ID w1, V_EBOOK
    bl _item_set
11: add x25, sp, #LM_PICKS
12: cbz w24, 13f
    ldp w1, w2, [x25], #8
    mov x0, x21
    bl Lenchant
    sub w24, w24, #1
    b 12b
13: mov x0, x20
    CSTR x1, "include_additional_cost_component"
    bl Lflag
    cmp w0, #1
    csel w0, w23, wzr, eq
    bic w0, w0, w0, asr #31
    b 99f

20: ; one enchantment, any level
    bl Loptions
    ldr w9, [x21, #SK_ITEM]
    ID w10, V_BOOK
    cmp w9, w10
    b.eq 21f
    mov x0, x20                     ; other items than books take only what fits them, unless it says not to
    CSTR x1, "only_compatible"
    bl Lflag
    cbnz w0, 90b
21: ldr w1, [sp, #LM_POOL]
    cbz w1, 97f
    mov x0, x22
    bl _xr_bound
    add x9, sp, #LM_POOL+4
    ldr w23, [x9, w0, uxtw #2]
    mov w0, w23
    bl Lmaxlevel
    mov w24, #1
    cmp w0, #1
    b.le 22f
    mov w1, w0
    mov x0, x22
    bl _xr_bound
    add w24, w0, #1
22: ldr w9, [x21, #SK_ITEM]
    ID w10, V_BOOK
    cmp w9, w10
    b.ne 23f
    mov x0, x21
    ID w1, V_EBOOK
    mov w2, #1
    bl _item_set
23: mov x0, x21
    mov w1, w23
    mov w2, w24
    bl Lenchant
    mov x0, x20
    CSTR x1, "include_additional_cost_component"
    bl Lflag
    cmp w0, #1
    b.ne 97f
    mov w9, #10
    mov w10, #5
    madd w1, w24, w9, w10
    mov x0, x22
    bl _xr_bound
    add w9, w24, w24, lsl #1
    add w0, w0, w9
    add w0, w0, #2
    b 99f

30: ; goes on only with an item like that
    JSUB x20, "item_filter|items", LM_B
    b.ne 31f
    ldr w9, [sp, #LM_B+JV_TYPE]
    cmp w9, #'s'
    b.ne 31f
    add x0, sp, #LM_B
    add x1, sp, #LM_NAME
    bl Ljfull
    add x0, sp, #LM_NAME
    bl _item_find
    ldr w9, [x21, #SK_ITEM]
    cmp w0, w9
    b.ne 35f
31:
.irp key, enchantments, stored_enchantments, dyed_color, map_id
    JSUB x20, "item_filter|predicates|minecraft:\key", LM_B
    b.ne 32f
    mov x0, x21
    CSTR x1, "minecraft:\key"
    add x2, sp, #LM_SUM
    bl _item_comp_get
    cbz w0, 35f
32:
.endr
    b 97f
35: JSUB x20, "on_fail|type", LM_B
    b.ne 97f
    JIS LM_B, "discard"
    cbnz w0, 98f
    b 97f

40: ; a potion
    JSUB x20, "id", LM_B
    b.ne 90b
    add x0, sp, #LM_B
    add x1, sp, #LM_NAME
    bl Ljfull
    add x1, sp, #LM_NAME
    b 47f
45: JSUB x20, "options", LM_B
    b.ne 97f
    add x0, sp, #LM_B
    add x1, sp, #LM_NAME
    bl Ljfull
    cbz w0, 90b
    ldr x9, [sp, #LM_B+JV_PTR]
    ldrb w9, [x9]
    add x1, sp, #LM_NAME
    cmp w9, #'#'
    b.ne 47f
    str x1, [sp, #-16]!
    add x0, sp, #16+LM_TAG
    mov x1, #288
    CSTR x2, "minecraft:potion#%s"
    bl _snprintf
    add sp, sp, #16
    mov w0, #TAGS_OTHER
    add x1, sp, #LM_TAG
    bl _tag_find
    bl Ltaglist
    cbz w1, 97f
    mov x23, x0
    mov x0, x22
    bl _xr_bound
    ldr w1, [x23, w0, uxtw #2]
    CSTR x0, "minecraft:potion"
    bl _reg_name
    cbz x0, 97f
    mov x1, x0
47: mov x0, x21
    bl Lset_potion
    b 97f

50: ; dyed with that many dyes. DyedItemColor.applyDyes
    JSUB x20, "number_of_dyes", LM_B
    b.ne 90b
    mov x0, x22
    add x1, sp, #LM_B
    bl Lint
    mov w23, w0
    cmp w23, #0
    b.le 97f
    stp xzr, xzr, [sp, #LM_SUM]
    str wzr, [sp, #LM_SUM+16]
51: mov x0, x22
    mov w1, #16
    bl _xr_bound
    ADR x9, _recipe_colours
    add x9, x9, w0, uxtw #4
    ldr w0, [x9, #8]
    add x1, sp, #LM_SUM
    bl _recipe_add_colour
    subs w23, w23, #1
    b.ne 51b
    mov x0, x21
    CSTR x1, "minecraft:dyed_color"
    add x2, sp, #LM_NAME
    bl _item_comp_get
    cbz w0, 52f
    add x0, sp, #LM_NAME
    bl _nbtr_int
    add x1, sp, #LM_SUM
    bl _recipe_add_colour
52: ldp w9, w10, [sp, #LM_SUM]
    ldp w11, w12, [sp, #LM_SUM+8]
    ldr w13, [sp, #LM_SUM+16]
    sdiv w9, w9, w13
    sdiv w10, w10, w13
    sdiv w11, w11, w13
    scvtf s0, w12
    scvtf s1, w13
    fdiv s0, s0, s1                 ; mean of the brightest parts
    cmp w10, w11
    csel w14, w10, w11, gt
    cmp w9, w14
    csel w14, w9, w14, gt
    scvtf s1, w14                   ; brightest part of the mean
    mov w23, #0
.irp r, w9, w10, w11
    scvtf s2, \r
    fmul s2, s2, s0
    fdiv s2, s2, s1
    fcvtzs w15, s2
    orr w23, w15, w23, lsl #8
.endr
    mov w9, #1
    str w9, [x21, #SK_COUNT]
    mov x0, x21
    CSTR x1, "minecraft:dyed_color"
    add x2, sp, #LM_NW
    bl Ledit
    add x0, sp, #LM_NW
    CSTR x1, "minecraft:dyed_color"
    mov w2, w23
    bl _nbtw_int
    b 65f

60: ; one of the effects for a suspicious stew
    ldr w9, [x21, #SK_ITEM]
    ID w10, V_STEW
    cmp w9, w10
    b.ne 97f
    JSUB x20, "effects", LM_B
    b.ne 97f
    mov w23, #0
61: add x0, sp, #LM_B
    mov w1, w23
    add x2, sp, #LM_A
    bl Ljelem
    cbz w0, 62f
    add w23, w23, #1
    b 61b
62: cbz w23, 97f
    mov x0, x22
    mov w1, w23
    bl _xr_bound
    mov w1, w0
    add x0, sp, #LM_B
    add x2, sp, #LM_A
    bl Ljelem
    add x25, sp, #LM_A
    JSUB x25, "type", LM_B
    b.ne 97f
    add x0, sp, #LM_B
    add x1, sp, #LM_NAME
    bl Ljfull
    mov w23, #1                     ; ticks for effects that act at once, else seconds
    JIS LM_B, "saturation"
    cbnz w0, 63f
    JIS LM_B, "instant_health"
    cbnz w0, 63f
    JIS LM_B, "instant_damage"
    cbnz w0, 63f
    mov w23, #20
63: mov w24, #0
    JSUB x25, "duration", LM_B
    b.ne 64f
    mov x0, x22
    add x1, sp, #LM_B
    bl Lint
    mul w24, w0, w23
64: mov x0, x21
    CSTR x1, "minecraft:suspicious_stew_effects"
    add x2, sp, #LM_NW
    bl Ledit
    add x0, sp, #LM_NW
    CSTR x1, "minecraft:suspicious_stew_effects"
    mov w2, #TAG_COMPOUND
    mov w3, #1
    bl _nbtw_list
    add x0, sp, #LM_NW
    mov x1, #0
    bl _nbtw_begin
    add x0, sp, #LM_NW
    CSTR x1, "id"
    add x2, sp, #LM_NAME
    bl _nbtw_string
    cmp w24, #160                   ; the default is not written
    b.eq 641f
    add x0, sp, #LM_NW
    CSTR x1, "duration"
    mov w2, w24
    bl _nbtw_int
641: add x0, sp, #LM_NW
    bl _nbtw_end
65: mov x0, x21
    add x1, sp, #LM_NW
    bl Ledited
    b 97f

70: ; a map of the nearest structure; without one the stack stays as it is
    ADR x9, _vil_env
    ldr x9, [x9, #VE_MAP]
    cbz x9, 97f
    mov x0, x21
    mov x1, x20
    ldr x2, [x19, #RS_POS]
    blr x9
97: mov w0, #0
    b 99f
98: mov w0, #-1
99: LEAVE

; options(): LM_POOL from the modifier's "options". Uses modify's registers and stack.
Loptions:
    mov x26, x30
    str wzr, [sp, #LM_B+JV_TYPE]
    JSUB x20, "options", LM_B
    b.eq 1f
    str wzr, [sp, #LM_B+JV_TYPE]
1:  add x0, sp, #LM_B
    add x1, sp, #LM_POOL
    bl Lpool
    ret x26

; ---------------------------------------------------------------- prices and payment (merchant/offer.rs)

; _vil_cost_a(const OF*) -> w0 the first payment's count now. trading.rs modified_cost_count
FN _vil_cost_a
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _item_max
    ldr x9, [sp, #16]
    ldr w10, [x9, #OF_A+SK_COUNT]
    ldp w11, w12, [x9, #OF_SPECIAL] ; special, demand
    mul w12, w10, w12
    scvtf s0, w12
    ldr s1, [x9, #OF_MULT]
    fmul s0, s0, s1
    fcvtms w12, s0
    bic w12, w12, w12, asr #31
    add w10, w10, w12
    add w10, w10, w11
    cmp w10, #1
    csinc w10, w10, wzr, gt
    cmp w10, w0
    csel w0, w10, w0, lt
    ldp x29, x30, [sp], #32
    ret

; _vil_out(const OF*) -> w0 1 when it is used up. Leaf.
FN _vil_out
    ldp w9, w10, [x0, #OF_USES]
    cmp w9, w10
    cset w0, ge
    ret

; pays(const SK *cost, const SK*) -> w0 1 if the stack is of that item and has the cost's components with
; the same values; others do not matter. ItemCost.test
Lpays:
    ENTER 448
    ; [sp] key, [sp,#256] NI, [sp,#288] NV root, [sp,#336] NV, [sp,#384] NV
    mov x19, x0
    mov x20, x1
    ldr w9, [x19, #SK_ITEM]
    ldr w10, [x20, #SK_ITEM]
    cmp w9, w10
    b.ne 8f
    ldr w9, [x19, #SK_DAMAGE]
    cbz w9, 1f
    ldr w10, [x20, #SK_DAMAGE]
    cmp w9, w10
    b.ne 8f
1:  ldr x9, [x19, #SK_COMP]
    cbz x9, 7f
    ldr x10, [x20, #SK_COMP]
    cbz x10, 8f
    cmp x9, x10
    b.eq 7f
    add x0, sp, #288
    add x1, x9, #CM_BYTES
    ldr w2, [x9, #CM_LEN]
    bl _nbtr_root
    cbz w0, 7f
    add x0, sp, #256
    add x1, sp, #288
    bl _nbtr_iter
2:  add x0, sp, #256
    add x1, sp, #336
    bl _nbtr_next
    cbz w0, 7f
    mov w21, w0
    ldr w22, [sp, #336+NV_KEYLEN]
    cmp w22, #255
    b.hi 8f
    mov x0, sp
    ldr x1, [sp, #336+NV_KEY]
    mov x2, x22
    bl _memcpy
    mov x9, sp
    strb wzr, [x9, x22]
    mov x0, x20
    mov x1, sp
    add x2, sp, #384
    bl _item_comp_get
    cmp w0, w21
    b.ne 8f
    ldr x0, [sp, #336+NV_PTR]
    ldr x2, [sp, #336+NV_END]
    ldr x1, [sp, #384+NV_PTR]
    ldr x9, [sp, #384+NV_END]
    sub x2, x2, x0
    sub x9, x9, x1
    cmp x2, x9
    b.ne 8f
    ldr w9, [sp, #336+NV_ELEM]
    ldr w10, [sp, #384+NV_ELEM]
    cmp w9, w10
    b.ne 8f
    bl _memcmp
    cbz w0, 2b
8:  mov w0, #0
    LEAVE
7:  mov w0, #1
    LEAVE

; fits(const OF*, const SK *a, const SK *b) -> w0 1 if they pay for it; 0 for a stack that is empty
Lfits:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    cbz x20, 8f
    add x0, x19, #OF_A
    mov x1, x20
    bl Lpays
    cbz w0, 9f
    mov x0, x19
    bl _vil_cost_a
    ldr w9, [x20, #SK_COUNT]
    cmp w9, w0
    b.lt 8f
    add x22, x19, #OF_B
    ISEMPTY x22
    b.ne 1f
    cmp x21, #0
    cset w0, eq
    b 9f
1:  cbz x21, 8f
    mov x0, x22
    mov x1, x21
    bl Lpays
    cbz w0, 9f
    ldr w9, [x21, #SK_COUNT]
    ldr w10, [x22, #SK_COUNT]
    cmp w9, w10
    cset w0, ge
    b 9f
8:  mov w0, #0
9:  LEAVE

; pay(const OF*, SK *a, SK *b) -> w0 1 when both were enough and are taken. MerchantOffer.take
Lpay:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    bl Lfits
    cbz w0, 9f
    mov x0, x19
    bl _vil_cost_a
    ldr w9, [x20, #SK_COUNT]
    sub w9, w9, w0
    str w9, [x20, #SK_COUNT]
    mov x0, x20
    bl _item_tidy
    cbz x21, 8f
    ldp w9, w10, [x19, #OF_B]
    cmp w9, #0
    csel w10, w10, wzr, ne
    ldr w9, [x21, #SK_COUNT]
    sub w9, w9, w10
    str w9, [x21, #SK_COUNT]
    mov x0, x21
    bl _item_tidy
8:  mov w0, #1
9:  LEAVE

; _vil_prices(OF*, w1 n, w2 reputation, w3 amplifier of Hero of the Village or -1): the discounts of the
; player who trades, from scratch. Villager.updateSpecialPrices. Leaf.
FN _vil_prices
    movi d3, #0
    tbnz w3, #31, 1f
    MOV32 w9, 0x3d800000            ; 0.0625f
    fmov s1, w9
    scvtf s2, w3
    fmul s1, s1, s2
    MOV32 w9, 0x3e99999a            ; 0.3f
    fmov s2, w9
    fadd s1, s2, s1
    fcvt d3, s1
1:  scvtf s0, w2
2:  cbz w1, 9f
    mov w9, #0
    cbz w2, 3f
    ldr s1, [x0, #OF_MULT]
    fmul s1, s0, s1
    fcvtms w10, s1
    sub w9, w9, w10
3:  fcmp d3, #0.0
    b.le 4f
    ldr w10, [x0, #OF_A+SK_COUNT]
    ucvtf d1, w10
    fmul d1, d3, d1
    fcvtms w10, d1
    cmp w10, #1
    csinc w10, w10, wzr, gt
    sub w9, w9, w10
4:  str w9, [x0, #OF_SPECIAL]
    add x0, x0, #OF_SIZE
    sub w1, w1, #1
    b 2b
9:  ret

; ---------------------------------------------------------------- restocking (merchant.rs Trader)

; demand(TD*, w1 clear): MerchantOffer.updateDemand for all offers; clear = and none is used. Leaf.
Ldemand:
    ldr x9, [x0, #TD_LIST+OL_PTR]
    ldr w10, [x0, #TD_LIST+OL_N]
1:  cbz w10, 2f
    ldp w11, w12, [x9, #OF_USES]
    ldr w13, [x9, #OF_DEMAND]
    add w13, w13, w11, lsl #1
    sub w13, w13, w12
    str w13, [x9, #OF_DEMAND]
    cmp w1, #0
    csel w11, w11, wzr, eq
    str w11, [x9, #OF_USES]
    add x9, x9, #OF_SIZE
    sub w10, w10, #1
    b 1b
2:  ret

; newday(const TD*, x1 game time, x2 day) -> w9 1 if another day began. Leaf.
Lnewday:
    ldr x10, [x0, #TD_LAST]
    mov x11, #12000
    add x10, x10, x11
    cmp x1, x10
    cset w9, gt
    ldr x10, [x0, #TD_CHECK]
    cmp x10, #0
    ccmp x2, x10, #4, gt
    csinc w9, w9, wzr, le
    ret
; allowed(const TD*, x1 game time) -> w9 1: Villager.allowedToRestock. Leaf.
Lallowed:
    ldr w10, [x0, #TD_TODAY]
    mov w9, #1
    cbz w10, 1f
    ldr x11, [x0, #TD_LAST]
    add x11, x11, #2400
    cmp x1, x11
    cset w9, gt
    cmp w10, #2
    csel w9, w9, wzr, lt
1:  ret

; _vil_restock_rolls(const TD*, x1 game time, x2 day) -> w0 1 if asking for a restock makes the offers
FN _vil_restock_rolls
    mov x12, x30
    bl Lnewday
    cbz w9, 1f
    mov w0, #1
    ret x12
1:  bl Lallowed
    mov w0, w9
    ret x12

; _vil_should_restock(TD*, x1 game time, x2 day) -> w0 1. Villager.shouldRestock: a new day clears the
; count and makes up for the restocks missed
FN _vil_should_restock
    ENTER
    mov x19, x0
    mov x20, x1
    bl Lnewday
    str x2, [x19, #TD_CHECK]
    cbz w9, 3f
    str x20, [x19, #TD_LAST]
    ldr w9, [x19, #TD_TODAY]
    mov w21, #2
    sub w21, w21, w9
    cmp w21, #0
    b.le 2f
    ldr x9, [x19, #TD_LIST+OL_PTR]
    ldr w10, [x19, #TD_LIST+OL_N]
4:  cbz w10, 1f
    str wzr, [x9, #OF_USES]
    add x9, x9, #OF_SIZE
    sub w10, w10, #1
    b 4b
1:  mov x0, x19
    mov w1, #0
    bl Ldemand
    subs w21, w21, #1
    b.gt 1b
2:  str wzr, [x19, #TD_TODAY]
3:  mov x0, x19
    mov x1, x20
    bl Lallowed
    mov w0, #0
    cbz w9, 9f
    ldr x9, [x19, #TD_LIST+OL_PTR]
    ldr w10, [x19, #TD_LIST+OL_N]
5:  cbz w10, 9f
    ldr w11, [x9, #OF_USES]
    cmp w11, #0
    b.gt 6f
    add x9, x9, #OF_SIZE
    sub w10, w10, #1
    b 5b
6:  mov w0, #1
9:  LEAVE

; _vil_restock(TD*, x1 game time): Villager.restock
FN _vil_restock
    str x1, [x0, #TD_LAST]
    ldr w9, [x0, #TD_TODAY]
    add w9, w9, #1
    str w9, [x0, #TD_TODAY]
    mov w1, #1
    b Ldemand

; _vil_restock_due(EN*, x1 game time, x2 day): the restock of WorkAtPoi.start (villager_brain/restock.rs). A
; villager nobody traded with makes its offers here, when it may restock
FN _vil_restock_due
    ENTER
    mov x19, x0
    mov x21, x1
    mov x22, x2
    bl _vil_data
    mov x20, x0
    ldr w9, [x20, #TD_FLAGS]
    tbnz w9, #2, 9f                 ; TDF_FOREIGN
    tbnz w9, #0, 1f                 ; TDF_OFFERS
    mov x1, x21
    mov x2, x22
    bl _vil_restock_rolls
    cbnz w0, 2f
    str x22, [x20, #TD_CHECK]
    b 9f
2:  mov x0, x19
    bl _vil_offers
1:  mov x0, x20
    mov x1, x21
    mov x2, x22
    bl _vil_should_restock
    cbz w0, 3f
    mov x0, x20
    mov x1, x21
    bl _vil_restock
3:  ADR x9, _vil_ts
    ldr w10, [x9, #TS_OPEN]
    cbz w10, 9f
    ldr w10, [x9, #TS_ENT]
    ldr w11, [x19, #EN_ID]
    cmp w10, w11
    b.ne 9f
    bl Lresync
9:  LEAVE

; _vil_set_profession(EN*, w1 P_VAR2): another trade forgets the offers, not the experience
FN _vil_set_profession
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    ldrb w9, [x0, #P_VAR2]
    cmp w9, w1
    b.eq 9f
    strb w1, [x0, #P_VAR2]
    mov x19, x0
    bl _vil_data
    ldr w9, [x0, #TD_FLAGS]
    bic w9, w9, #TDF_OFFERS
    str w9, [x0, #TD_FLAGS]
    mov x1, x0
    mov x0, x19
    bl Ldropoffers
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- the open trade

; resync() -> x0 the merchant's EN* or 0: the offers, level and experience as the villager has them now
Lresync:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    ADR x19, _vil_ts
    ldr w9, [x19, #TS_FLAGS]
    mov x0, #0
    tbnz w9, #1, 9f                 ; TSF_CLIENT
    ldr w0, [x19, #TS_ENT]
    bl _ent_by_id
    str xzr, [x19, #TS_OFFERS]
    str wzr, [x19, #TS_N]
    cbz x0, 9f
    ldr x9, [x0, #P_TD]
    cbz x9, 9f
    ldr x10, [x9, #TD_LIST+OL_PTR]
    ldr w11, [x9, #TD_LIST+OL_N]
    str x10, [x19, #TS_OFFERS]
    str w11, [x19, #TS_N]
    ldr w10, [x9, #TD_XP]
    str w10, [x19, #TS_XP]
    ldr w9, [x19, #TS_FLAGS]
    tbz w9, #0, 9f
    ldrb w9, [x0, #P_COLOR]
    cmp w9, #0
    csinc w9, w9, wzr, ne
    str w9, [x19, #TS_LEVEL]
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; payment(MN*) -> x1 first payment, x2 second, 0 for an empty one. Leaf, clobbers x9, x10.
Lpayment:
    add x1, x0, #MN_CRAFT+SK_SIZE
    add x2, x1, #SK_SIZE
    ISEMPTY x2
    csel x2, x2, xzr, ne
    ISEMPTY x1
    csel x1, x1, xzr, ne
    ret

; findoffer(const SK *a, const SK *b) -> w0 index or -1. MerchantOffers.getRecipeFor: a chosen offer after
; the first is the only one looked at
Lfindoffer:
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x21, _vil_ts
    ldr x22, [x21, #TS_OFFERS]
    ldr w23, [x21, #TS_N]
    ldr w24, [x21, #TS_HINT]
    cbz w24, 1f
    cmp w24, w23
    b.hs 1f
    add x0, x22, x24, lsl #7
    mov x1, x19
    mov x2, x20
    bl Lfits
    cmp w0, #0
    csinv w0, w24, wzr, ne
    LEAVE
1:  mov w24, #0
2:  cmp w24, w23
    b.hs 3f
    mov x0, x22
    mov x1, x19
    mov x2, x20
    bl Lfits
    cbnz w0, 4f
    add x22, x22, #OF_SIZE
    add w24, w24, #1
    b 2b
3:  mov w24, #-1
4:  mov w0, w24
    LEAVE

; _vil_update(MN*): MerchantContainer.updateSellItem: what the payment buys. Call it after the offers or
; prices of the open trade changed.
FN _vil_update
    ENTER
    mov x19, x0
    ADR x20, _vil_ts
    bl Lresync
    mov w9, #-1
    str w9, [x20, #TS_ACTIVE]
    str wzr, [x20, #TS_FUTURE]
    mov x0, x19
    bl Lpayment
    mov x21, x1
    mov x22, x2
    cbnz x21, 1f
    mov x21, x22
    mov x22, #0
    cbnz x21, 1f
    add x0, x19, #MN_CRAFT          ; nothing laid out: the merchant says nothing
    bl _item_clear
    b 9f
1:  ldr w9, [x20, #TS_N]
    cbz w9, 5f
    mov x0, x21
    mov x1, x22
    bl Lfindoffer
    mov w23, w0
    mov w24, w0
    tbnz w0, #31, 2f
    bl 7f
    cbz w0, 3f
2:  mov x0, x22                     ; none, or used up: the other way round
    mov x1, x21
    bl Lfindoffer
    mov w24, w0
    tbnz w0, #31, 4f
    bl 7f
    cbnz w0, 4f
3:  str w24, [x20, #TS_ACTIVE]
    ldr x9, [x20, #TS_OFFERS]
    add x9, x9, x24, lsl #7
    ldr w10, [x9, #OF_XP]
    str w10, [x20, #TS_FUTURE]
    add x0, x19, #MN_CRAFT
    add x1, x9, #OF_R
    bl _item_copy
    b 5f
4:  str w23, [x20, #TS_ACTIVE]
    add x0, x19, #MN_CRAFT
    bl _item_clear
5:  add x9, x19, #MN_CRAFT
    mov x11, x9
    ISEMPTY x11
    cset w0, ne
    bl Lanswer
9:  LEAVE
7:  ldr x9, [x20, #TS_OFFERS]       ; w0 = offer w24 is used up
    add x0, x9, x24, lsl #7
    b _vil_out

; pitch(EN*) -> s0: LivingEntity.getVoicePitch
Lpitch:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    add x0, x19, #EN_RNG
    bl _lr_float
    fmov w20, s0
    add x0, x19, #EN_RNG
    bl _lr_float
    fmov s1, w20
    fsub s0, s1, s0
    MOV32 w9, 0x3e4ccccd            ; 0.2f
    fmov s1, w9
    fmul s0, s0, s1
    fmov s1, #1.0
    fmov s2, #1.5
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    fcsel s1, s1, s2, eq
    fadd s0, s0, s1
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _vil_work_sound(EN*): Villager.playWorkSound
FN _vil_work_sound
    ENTER 64
    mov x19, x0
    bl Lprofname
    cbz x0, 9f
    mov x2, x0
    mov w1, #':'
    bl _strchr
    cbz x0, 9f
    add x9, x0, #1
    str x9, [sp, #-16]!
    add x0, sp, #16
    mov x1, #64
    CSTR x2, "minecraft:entity.villager.work_%s"
    bl _snprintf
    add sp, sp, #16
    mov x0, sp
    bl _snd_find
    mov w20, w0
    tbnz w0, #31, 9f                ; without a job there is none
    mov x0, x19
    bl Lpitch
    fmov s4, s0
    fmov s3, #1.0
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w20
    bl _lvl_sound
9:  LEAVE

; _vil_voice(EN*, x1 cstr sound): Mob.makeSound
FN _vil_voice
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x0, x1
    bl _snd_find
    mov w20, w0
    tbnz w0, #31, 1f
    mov x0, x19
    bl Lpitch
    fmov s4, s0
    fmov s3, #1.0
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w20
    bl _lvl_sound
1:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; say(EN*, w1 yes, s0 pitch): its voice
Lsay:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    str w1, [sp, #24]
    str s0, [sp, #28]
    bl _vil_trader
    ID w9, V_YES
    ID w10, V_NO
    ID w11, V_TYES
    ID w12, V_TNO
    cmp w0, #1
    csel w9, w9, w11, eq
    csel w10, w10, w12, eq
    ldr w11, [sp, #24]
    cmp w11, #0
    csel w1, w9, w10, ne
    tbnz w1, #31, 1f
    ldr x9, [sp, #16]
    ldp d0, d1, [x9, #EN_POS]
    ldr d2, [x9, #EN_POS+16]
    fmov s3, #1.0
    ldr s4, [sp, #28]
    ldr x0, [x9, #EN_LEVEL]
    bl _lvl_sound
1:  ldp x29, x30, [sp], #32
    ret

; answer(w0 there is a result): AbstractVillager.notifyTradeUpdated: yes or no, at most once a second.
; Vanilla calls it more often per click than menu.s does; only the first call of a tick can speak.
Lanswer:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    bl Lresync
    cbz x0, 9f
    ldr w9, [x0, #P_AMB]
    cmn w9, #AMB_EVERY-20
    b.le 9f
    mov w9, #-AMB_EVERY
    str w9, [x0, #P_AMB]
    str x0, [sp, #24]
    bl Lpitch
    ldr x0, [sp, #24]
    ldr w1, [sp, #16]
    bl Lsay
9:  ldp x29, x30, [sp], #32
    ret

; may_take(MN*) -> w0 1: Slot.mayPickup of the result
Lmay_take:
    ENTER
    mov x19, x0
    bl Lresync
    ADR x20, _vil_ts
    ldr w9, [x20, #TS_ACTIVE]
    ldr w10, [x20, #TS_N]
    cmp w9, w10
    b.hs 8f
    ldr x20, [x20, #TS_OFFERS]
    add x20, x20, x9, lsl #7
    mov x0, x19
    bl Lpayment
    mov x21, x1
    mov x22, x2
    mov x0, x20
    bl Lfits
    cbnz w0, 9f
    mov x0, x20
    mov x1, x22
    mov x2, x21
    bl Lfits
    b 9f
8:  mov w0, #0
9:  LEAVE

; taken(MN*): MerchantResultSlot.onTake: takes the payment and counts the trade
Ltaken:
    ENTER
    mov x19, x0
    bl Lresync
    mov x23, x0
    ADR x20, _vil_ts
    ldr w24, [x20, #TS_ACTIVE]
    ldr w10, [x20, #TS_N]
    cmp w24, w10
    b.hs 9f
    ldr x21, [x20, #TS_OFFERS]
    add x21, x21, x24, lsl #7
    mov x0, x19
    bl Lpayment
    mov x25, x1
    mov x26, x2
    mov x0, x21
    bl Lpay
    cbnz w0, 1f
    mov x0, x21
    mov x1, x26
    mov x2, x25
    bl Lpay
    cbz w0, 9f
1:  ldr w9, [x21, #OF_USES]
    add w9, w9, #1
    str w9, [x21, #OF_USES]
    ldr w9, [x20, #TS_FLAGS]
    tbz w9, #1, 2f
    ldr w9, [x20, #TS_XP]           ; the server says what comes of it
    ldr w10, [x21, #OF_XP]
    add w9, w9, w10
    str w9, [x20, #TS_XP]
    b 3f
2:  cbz x23, 3f
    mov x0, x23
    mov x1, x21
    bl Ltraded
3:  mov x0, x19
    bl _vil_update
9:  LEAVE

; traded(EN*, OF*): AbstractVillager.notifyTrade and rewardTradeXp. The offers may move.
Ltraded:
    ENTER 32
    ; [sp] SK: what it gave
    mov x19, x0
    mov x20, x1
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x0, sp
    add x1, x20, #OF_R
    bl _item_copy
    mov x0, x19
    mov x1, x20
    mov w9, #-AMB_EVERY
    str w9, [x19, #P_AMB]
    ldr w21, [x1, #OF_XP]
    ldr w22, [x1, #OF_REWARD]
    bl _vil_trader
    mov w23, w0
    mov x0, x19
    bl _vil_data
    mov x20, x0
    mov w24, #0                     ; points for the player
    cmp w23, #1
    b.eq 1f
    cbz w22, 3f
1:  add x0, x19, #EN_RNG
    mov w1, #4
    bl _lr_bound
    add w24, w0, #3
    cmp w23, #1
    b.ne 3f
    ldr w9, [x20, #TD_XP]
    add w9, w9, w21
    str w9, [x20, #TD_XP]
    mov w10, #1
    str w10, [x20, #TD_TRADED]
    ldrb w25, [x19, #P_COLOR]
    cmp w25, #0
    csinc w25, w25, wzr, ne
    cmp w25, #5
    b.hs 3f
    ADR x10, Llevelxp
    ldr w10, [x10, w25, uxtw #2]
    cmp w9, w10
    b.lt 3f
    add w25, w25, #1                ; a level up, with the next set's offers
    strb w25, [x19, #P_COLOR]
    mov x0, x19
    mov w1, w25
    bl Laddlevel
    ADR x9, _vil_ts
    ldp w2, w3, [x9, #TS_REP]
    ldr x0, [x20, #TD_LIST+OL_PTR]
    ldr w1, [x20, #TD_LIST+OL_N]
    bl _vil_prices
    mov x0, x19
    ID w1, V_REGEN
    mov w2, #0
    mov w3, #200
    mov w4, #0
    bl _ent_add_effect
    add w24, w24, #5
3:  cbz w22, 4f
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w24
    ldp d0, d1, [x19, #EN_POS]
    fmov d2, #0.5
    fadd d1, d1, d2
    ldr d2, [x19, #EN_POS+16]
    bl _xp_spawn
4:  mov w0, #TR_VILLAGER_TRADE
    mov x1, sp
    mov x2, x19
    bl _adv_item_entity
    mov x0, sp
    bl _item_clear
    mov w0, #STC_TRADED_WITH_VILLAGER
    mov w1, #1
    bl _stat_custom
    LEAVE

; shift_sound(MN*): MerchantMenu.playTradeSound
Lshift_sound:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lresync
    cbz x0, 1f
    mov w1, #1
    fmov s0, #1.0
    bl Lsay
1:  ldp x29, x30, [sp], #16
    ret

; _vil_resume(): another player's trade is in _vil_ts now: its offers as the villager has them, none when it is gone
FN _vil_resume
    ADR x9, _vil_ts
    ldr w9, [x9, #TS_OPEN]
    cbnz w9, Lresync
    ret

; _vil_held(const EN*) -> x0 the uuid (u64[2]) of the player who trades with it, 0 = nobody. Leaf
FN _vil_held
    ldr x9, [x0, #P_TD]
    mov x0, #0
    cbz x9, 1f
    ldp x10, x11, [x9, #TD_HOLD]
    orr x10, x10, x11
    cmp x10, #0
    add x9, x9, #TD_HOLD
    csel x0, x9, xzr, ne
1:  ret

; closed(MN*): Merchant.setTradingPlayer(null)
Lclosed:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    ADR x19, _vil_ts
    ldr w9, [x19, #TS_OPEN]
    cbz w9, 1f
    ldr w0, [x19, #TS_ENT]
    cbz w0, 2f                      ; a server's
    bl _ent_by_id
    cbz x0, 2f
    ldr x9, [x0, #P_TD]
    cbz x9, 2f
    stp xzr, xzr, [x9, #TD_HOLD]
2:  add x0, x19, #TS_OWN
    bl _vil_list_free
    mov x0, x19
    mov x1, #TS_SIZE
    bl _bzero
    mov w9, #-1
    str w9, [x19, #TS_ACTIVE]
1:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _vil_select(MN*, w1 index): a click on an offer: MerchantMenu.setSelectionHint and tryMoveItems: the old
; payment goes back to the inventory, then what the offer costs comes out of it
FN _vil_select
    ENTER
    mov x19, x0
    mov w20, w1
    ADR x21, _vil_ts
    str w20, [x21, #TS_HINT]
    bl _vil_update
    ldr w9, [x21, #TS_N]
    cmp w20, w9
    b.hs 9f
    mov w22, #0
1:  add x23, x19, #MN_CRAFT+SK_SIZE
    ubfiz x9, x22, #5, #32
    add x23, x23, x9
    ISEMPTY x23
    b.eq 2f
    mov x0, x19
    mov x1, x23
    mov w2, #3
    mov w3, #39
    mov w4, #1
    bl _menu_move_to
    cbz w0, 9f
    mov x0, x23
    bl _item_tidy
    mov x0, x19
    mov w1, w22
    bl _menu_touched
2:  add w22, w22, #1
    cmp w22, #2
    b.lo 1b
    mov x0, x19
    bl Lpayment
    orr x9, x1, x2
    cbnz x9, 9f
    mov w22, #0
3:  bl Lresync
    ldr w9, [x21, #TS_N]
    cmp w20, w9
    b.hs 9f
    ldr x9, [x21, #TS_OFFERS]
    add x9, x9, x20, lsl #7
    add x2, x9, x22, lsl #5         ; OF_A, then OF_B
    mov x23, x2
    ISEMPTY x23
    b.eq 4f
    mov x0, x19
    mov w1, w22
    bl Lfill
4:  add w22, w22, #1
    cmp w22, #2
    b.lo 3b
9:  LEAVE

; fill(MN*, w1 payment slot, const SK *cost): moveFromInventoryToPaymentSlot: a full stack if there is one
Lfill:
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    add x22, x19, #MN_CRAFT+SK_SIZE
    ubfiz x9, x20, #5, #32
    add x22, x22, x9
    mov w23, #3
1:  add x9, x19, w23, uxtw #4
    ldr x24, [x9, #MN_SLOTS+MS_STACK]
    ISEMPTY x24
    b.eq 5f
    mov x0, x21
    mov x1, x24
    bl Lpays
    cbz w0, 5f
    ISEMPTY x22
    mov w26, #0
    b.eq 2f
    mov w26, w10
    mov x0, x22
    mov x1, x24
    bl _item_same
    cbz w0, 5f
2:  mov x0, x24
    bl _item_max
    mov w25, w0
    ldr w9, [x24, #SK_COUNT]
    subs w10, w25, w26
    csel w10, w10, wzr, gt
    cmp w10, w9
    csel w27, w10, w9, lt           ; what moves
    cbz w27, 4f
    cbnz w26, 3f
    mov x0, x22
    mov x1, x24
    mov w2, w27
    bl _item_split
    b 4f
3:  sub w9, w9, w27
    str w9, [x24, #SK_COUNT]
    add w10, w26, w27
    str w10, [x22, #SK_COUNT]
    mov x0, x24
    bl _item_tidy
4:  mov x0, x19
    mov w1, w23
    bl _menu_touched
    mov x0, x19
    mov w1, w20
    bl _menu_touched
    ldr w9, [x22, #SK_COUNT]
    cmp w9, w25
    b.ge 9f
5:  add w23, w23, #1
    cmp w23, #39
    b.lo 1b
9:  LEAVE

; _vil_client_begin(w0 n) -> OF* n zeroed offers of a server's merchant, to be filled in. NULL for none.
FN _vil_client_begin
    ENTER
    mov w19, w0
    ADR x20, _vil_ts
    add x0, x20, #TS_OWN
    bl _vil_list_free
    str xzr, [x20, #TS_OFFERS]
    str wzr, [x20, #TS_N]
    cbz w19, 1f
    lsl x0, x19, #7
    bl _rt_alloc
    str x0, [x20, #TS_OWN+OL_PTR]
    stp w19, w19, [x20, #TS_OWN+OL_N]
    LEAVE
1:  mov x0, #0
    LEAVE

; _vil_client_end(w0 level, w1 xp, w2 TSF_PROGRESS | TSF_RESTOCK): the offers are filled in. A menu that is
; open is worked out again by its next click or by _vil_update.
FN _vil_client_end
    ADR x9, _vil_ts
    orr w2, w2, #TSF_CLIENT
    stp w0, w1, [x9, #TS_LEVEL]
    str w2, [x9, #TS_FLAGS]
    str wzr, [x9, #TS_ENT]
    ldr x10, [x9, #TS_OWN+OL_PTR]
    ldr w11, [x9, #TS_OWN+OL_N]
    str x10, [x9, #TS_OFFERS]
    str w11, [x9, #TS_N]
    mov w10, #1
    str w10, [x9, #TS_OPEN]
    ret

; ---------------------------------------------------------------- the villager's side

; _vil_hero() -> w0 the amplifier of the player's Hero of the Village, -1 without
FN _vil_hero
    ADR x9, _vil_env
    ldr x0, [x9, #VE_VIT]
    cbz x0, 1f
    ID w1, V_HERO
    b _vit_effect
1:  mov w0, #-1
    ret
; _vil_profname(const EN*): as profname
FN _vil_profname
    b Lprofname
; profname(const EN*) -> x0 "minecraft:armorer"; NULL when it is not one of vanilla's. Leaf.
Lprofname:
    ldrb w9, [x0, #P_VAR2]
    mov x0, #0
    cmp w9, #NPROFS
    b.hs 1f
    ADR x10, Lprofs
    ldr x0, [x10, w9, uxtw #3]
1:  ret

; typename(const EN*) -> x0 "minecraft:plains". Leaf.
Ltypename:
    ldrb w9, [x0, #P_VAR]
    mov w10, #NTYPES
    udiv w11, w9, w10
    msub w9, w11, w10, w9
    ADR x10, Ltypes
    ldr x0, [x10, w9, uxtw #3]
    ret

; addset(EN*, cstr set) -> w0 as _vil_roll: rolls a trade set behind the offers it has
Laddset:
    ENTER
    mov x19, x0
    mov x20, x1
    bl _vil_data
    mov x21, x0
    mov x0, x19
    bl Ltypename
    mov x3, x0
    ADR x9, _vil_env
    ldr x1, [x9, #VE_SEQS]
    mov x2, x20
    add x4, x19, #EN_POS
    add x0, x21, #TD_LIST
    cbz x1, 8f
    bl _vil_roll
    LEAVE
8:  mov w0, #-1
    LEAVE

; addlevel(EN*, w1 level) -> w0 as _vil_roll: the offers of its profession at that level
Laddlevel:
    ENTER 80
    mov x19, x0
    mov w20, w1
    bl Lprofname
    cbz x0, 8f
    add x9, x0, #10                 ; without "minecraft:"
    stp x9, x20, [sp]
    add x0, sp, #16
    mov x1, #64
    CSTR x2, "%s/level_%d"
    bl _snprintf
    mov x0, x19
    add x1, sp, #16
    bl Laddset
    LEAVE
8:  mov w0, #-1
    LEAVE

; _vil_offers(EN*) -> x0 TD*: AbstractVillager.getOffers: makes them when they are first asked for
FN _vil_offers
    ENTER
    mov x19, x0
    bl _vil_data
    mov x20, x0
    ldr w9, [x20, #TD_FLAGS]
    mov w10, #TDF_OFFERS | TDF_FOREIGN
    tst w9, w10
    b.ne 9f
    orr w9, w9, #TDF_OFFERS
    str w9, [x20, #TD_FLAGS]
    mov x0, x19
    bl _vil_trader
    cmp w0, #2
    b.eq 1f
    ldrb w1, [x19, #P_COLOR]
    cmp w1, #0
    csinc w1, w1, wzr, ne
    mov x0, x19
    bl Laddlevel
    b 9f
1:
.irp s, buying, uncommon, common
    mov x0, x19
    CSTR x1, "wandering_trader/\s"
    bl Laddset
.endr
9:  mov x0, x20
    LEAVE

; _vil_unhappy(EN*): Villager.setUnhappy: shakes its head for two seconds and says no
FN _vil_unhappy
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov w9, #40
    str w9, [x0, #P_SHAKE]
    bl Lpitch
    ldr x0, [sp, #16]
    mov w1, #0
    bl Lsay
    ldp x29, x30, [sp], #32
    ret

; _vil_interact(EN*, const SK *held or NULL, PL*) -> w0 1 when it took the right click, 0 to go on.
; Villager.mobInteract, WanderingTrader.mobInteract; a name tag with a name and a spawn egg come first
FN _vil_interact
    ENTER 64
    mov x19, x0
    mov x20, x1
    mov x21, x2
    bl _vil_trader
    cbz w0, 8f
    mov w22, w0
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 8f                  ; EF2_ALIVE
    tbnz w9, #15, 8f                ; EF2_REMOVED
    tbnz w9, #8, 8f                 ; EF2_REMOTE: the server opens the menu
    cbz x20, 1f
    ldr w9, [x20, #SK_ITEM]
    ID w10, V_EGG
    cmp w9, w10
    b.eq 8f
    ID w10, V_NAMETAG
    cmp w9, w10
    b.ne 1f
    mov x0, x20
    CSTR x1, "minecraft:custom_name"
    mov x2, sp
    bl _item_comp_get
    cbnz w0, 8f
1:  ADR x23, _vil_ts
    ldr w9, [x23, #TS_OPEN]
    cbnz w9, 8f
    mov x0, x19
    bl _vil_held                    ; AbstractVillager.isTrading: with another player
    cbz x0, 11f
    ldp x9, x10, [x0]
    ADR x11, _passive_player_uuid
    ldp x11, x12, [x11]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.ne 8f
11: mov x0, x19
    bl _vbr_asleep
    cbnz w0, 8f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.eq 2f
    cmp w22, #1
    b.ne 8f
    b 5f
2:  mov w0, #STC_TALKED_TO_VILLAGER
    mov w1, #1
    bl _stat_custom
    mov x0, x19
    bl _vil_offers
    mov x24, x0
    ldr w25, [x24, #TD_LIST+OL_N]
    cbnz w25, 3f
    cmp w22, #1
    b.ne 7f
5:  mov x0, x19
    bl _vil_unhappy
    b 7f
3:  mov x0, x23
    mov x1, #TS_SIZE
    bl _bzero
    mov w9, #-1
    str w9, [x23, #TS_ACTIVE]
    str w9, [x23, #TS_HERO]
    ldr w9, [x19, #EN_ID]
    str w9, [x23, #TS_ENT]
    str x21, [x23, #TS_PL]
    mov w9, #1
    str w9, [x23, #TS_LEVEL]
    CSTR x26, "wandering_trader"
    cmp w22, #1
    b.ne 4f
    mov w9, #TSF_PROGRESS | TSF_RESTOCK
    str w9, [x23, #TS_FLAGS]
    mov x0, x19
    bl Lprofname
    add x26, x0, #10
    mov x0, x19
    bl _vil_reputation
    str w0, [x23, #TS_REP]
    bl _vil_hero
    str w0, [x23, #TS_HERO]
  ldr x0, [x24, #TD_LIST+OL_PTR]
    ldr w1, [x24, #TD_LIST+OL_N]
    ldp w2, w3, [x23, #TS_REP]
    bl _vil_prices
4:  str x26, [x23, #TS_PROF]
    mov x0, x19
    mov x1, x26
    bl Ltitle
    mov x25, x0
    bl Lresync
    ADR x9, _vil_env
    ldr x9, [x9, #VE_OPEN]
    cbz x9, 7f
    mov x0, x25
    blr x9
    str w0, [x23, #TS_OPEN]
    cbz w0, 7f
    ADR x9, _passive_player_uuid
    ldp x9, x10, [x9]
    stp x9, x10, [x24, #TD_HOLD]
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; title(const EN*, cstr profession) -> x0 its CustomName, else the key of its profession's name; the screen
; puts the level behind it. trading.rs merchant_display_name
Ltitle:
    ENTER 64                        ; [sp,#48] the key's argument
    mov x20, x1
    bl _name_get                    ; entname.s keeps it
    cbz x0, 3f
    ldr x1, [x0]                    ; CT_TEXT of score.inc
    ADR x0, vil_title
    mov x2, #256
    bl _strlcpy
    ADR x9, vil_title
    ldrb w9, [x9]
    cbnz w9, 4f
3:  CSTR x0, "entity.minecraft.wandering_trader"
    ADR x9, _vil_ts
    ldr w9, [x9, #TS_FLAGS]
    tbz w9, #0, 5f
    str x20, [sp, #48]
    ADR x0, vil_title
    mov x1, #256
    CSTR x2, "entity.minecraft.villager.%s"
    ldr x9, [sp, #48]
    str x9, [sp, #-16]!
    bl _snprintf
    add sp, sp, #16
4:  ADR x0, vil_title
5:  LEAVE

; _vil_menu_valid(const PL*) -> w0 1: the merchant is alive and its box within the player's reach and 4 more
; blocks of the eyes (Merchant.stillValid), or it is a server's
FN _vil_menu_valid
    ENTER
    mov x19, x0
    ADR x9, _vil_ts
    ldr w10, [x9, #TS_FLAGS]
    mov w0, #1
    tbnz w10, #1, 9f
    ldr w0, [x9, #TS_ENT]
    bl _ent_by_id
    cbz x0, 9f
    mov x20, x0
    ldr w9, [x20, #EN_FLAGS]
    mov w0, #0
    tbz w9, #0, 9f                  ; EF2_ALIVE
    mov x0, x19
    bl _combat_reach
    fmov d1, #4.0
    fadd d8, d0, d1
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    ldr s3, [x19, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    ldp d4, d5, [x20, #EN_POS]
    ldr d6, [x20, #EN_POS+16]
    ldp s16, s17, [x20, #EN_WIDTH]
    fcvt d16, s16
    fcvt d17, s17
    fmov d18, #0.5
    fmul d16, d16, d18
    movi d7, #0
    fabd d0, d0, d4                 ; from the box, along each axis
    fsub d0, d0, d16
    fmax d0, d0, d7
    fabd d2, d2, d6
    fsub d2, d2, d16
    fmax d2, d2, d7
    fsub d18, d5, d1
    fadd d5, d5, d17
    fsub d1, d1, d5
    fmax d1, d1, d18
    fmax d1, d1, d7
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fmul d8, d8, d8
    fcmp d0, d8
    cset w0, mi
9:  LEAVE

; _vil_finalize(EN*, w1 biome id or -1): Villager.finalizeSpawn: its type by the biome
FN _vil_finalize
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov w0, w1
    bl _hostile_villager_type
    ldr x9, [sp, #16]
    strb w0, [x9, #P_VAR]
    ldp x29, x30, [sp], #32
    ret

; _vil_ai(EN*): once a tick for a living villager, after its goals and navigation: its brain. Without
; vilbrain.s it only stands still while it trades and looks at the player.
FN _vil_ai
    ENTER
    mov x19, x0
    ldr w9, [x19, #P_SHAKE]
    cmp w9, #0
    b.le 1f
    sub w9, w9, #1
    str w9, [x19, #P_SHAKE]
1:  mov x0, x19
    bl _vbr_tick
    mov w21, w0
    mov x0, x19
    bl _vf_tick
    cbnz w21, 9f
    ADR x20, _vil_ts
    ldr w9, [x20, #TS_OPEN]
    cbz w9, 9f
    ldr w9, [x20, #TS_ENT]
    ldr w10, [x19, #EN_ID]
    cmp w9, w10
    b.ne 9f
    ldr x21, [x20, #TS_PL]
    mov x0, x19
    bl _nav_stop
    cbz x21, 9f
    ldp d0, d1, [x21, #PL_POS]
    ldr d2, [x21, #PL_POS+16]
    ldr s3, [x21, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    mov x0, x19
    bl _ai_look_at
9:  LEAVE

; ---------------------------------------------------------------- saving (entity_nbt.rs)
; Written: VillagerData, VillagerDataFinalized, Xp, LastRestock, RestocksToday, Offers, Brain by vilbrain.s, and
; FoodLevel, Gossips, LastGossipDecay and Inventory by vilfolk.s. Everything else stays as it was loaded.

; _vil_nbt_write(EN*, NW*): into the open compound
FN _vil_nbt_write
    ENTER
    mov x19, x0
    mov x20, x1
    bl _passive_nbt_write
    mov x0, x19
    bl _vil_data
    mov x21, x0
    ldr w22, [x21, #TD_FLAGS]
.macro PUT fn, key                  ; x2 = value
    mov x0, x20
    CSTR x1, "\key"
    bl \fn
.endm
    tbnz w22, #2, 1f                ; TDF_FOREIGN
    PUT _nbtw_begin, "VillagerData"
    mov x0, x19
    bl Ltypename
    mov x2, x0
    PUT _nbtw_string, "type"
    mov x0, x19
    bl Lprofname
    mov x2, x0
    PUT _nbtw_string, "profession"
    ldrb w2, [x19, #P_COLOR]
    cmp w2, #0
    csinc w2, w2, wzr, ne
    PUT _nbtw_int, "level"
    mov x0, x20
    bl _nbtw_end
1:  ubfx x2, x22, #1, #1            ; TDF_FINAL
    PUT _nbtw_byte, "VillagerDataFinalized"
    ldr w2, [x21, #TD_XP]
    PUT _nbtw_int, "Xp"
    ldr x2, [x21, #TD_LAST]
    PUT _nbtw_long, "LastRestock"
    ldr w2, [x21, #TD_TODAY]
    PUT _nbtw_int, "RestocksToday"
    mov x0, x19
    mov x1, x20
    bl _vbr_nbt_write
    mov x0, x19
    mov x1, x20
    bl _vf_nbt_write
    mov x0, x19
    mov x1, x20
    bl _vil_trades_write
    LEAVE

; _vil_trades_write(EN*, NW*): the offers of a villager or a wandering trader into the open compound, when it has made them
FN _vil_trades_write
    ENTER
    mov x19, x0
    mov x20, x1
    bl _vil_data
    mov x21, x0
    ldr w22, [x21, #TD_FLAGS]
    tbz w22, #0, 9f                 ; TDF_OFFERS
    PUT _nbtw_begin, "Offers"
    ldr x23, [x21, #TD_LIST+OL_PTR]
    ldr w24, [x21, #TD_LIST+OL_N]
    cbz w24, 4f
    mov w2, #TAG_COMPOUND
    mov w3, w24
    PUT _nbtw_list, "Recipes"
2:  mov x0, x20
    mov x1, #0
    bl _nbtw_begin
    mov x2, x23
    PUT _item_nbt_write, "buy"
    add x2, x23, #OF_R
    PUT _item_nbt_write, "sell"
    add x25, x23, #OF_B
    ISEMPTY x25
    b.eq 3f
    mov x2, x25
    PUT _item_nbt_write, "buyB"
3:
.macro OPT field, default, key      ; an int that is left out at its default
    ldr w2, [x23, #\field]
    cmp w2, #\default
    b.eq 5f
    PUT _nbtw_int, "\key"
5:
.endm
    OPT OF_USES, 0, "uses"
    OPT OF_MAX, 4, "maxUses"
    ldr w9, [x23, #OF_REWARD]
    cbnz w9, 6f
    mov x2, #0
    PUT _nbtw_byte, "rewardExp"
6:  OPT OF_SPECIAL, 0, "specialPrice"
    OPT OF_DEMAND, 0, "demand"
    ldr s0, [x23, #OF_MULT]
    fcmp s0, #0.0
    b.eq 7f
    PUT _nbtw_float, "priceMultiplier"
7:  OPT OF_XP, 1, "xp"
    mov x0, x20
    bl _nbtw_end
    add x23, x23, #OF_SIZE
    subs w24, w24, #1
    b.ne 2b
4:  mov x0, x20
    bl _nbtw_end
9:  LEAVE

; num(const NV *compound, cstr key, x2 default) -> x0 the number, or the default when it is none
Lnum:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str x2, [sp, #16]
    mov x2, x1
    mov x1, x0
    add x0, sp, #32
    bl _nbtr_get
    sub w9, w0, #1
    cmp w9, #6
    b.hs 1f
    cmp w0, #5
    add x0, sp, #32
    b.hs 2f
    bl _nbtr_int
    b 3f
2:  bl _nbtr_num
    fcvtzs x0, d0
    b 3f
1:  ldr x0, [sp, #16]
3:  ldp x29, x30, [sp], #80
    ret

; nameidx(const NV *compound, cstr key, names, w3 count) -> w0 index, -1 for another name, -2 without one
Lnameidx:
    ENTER 448
    ; [sp] NV, [sp,#48] text, [sp,#176] full
    mov x19, x2
    mov w20, w3
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nbtr_get
    cmp w0, #8
    mov w0, #-2
    b.ne 9f
    mov x0, sp
    add x1, sp, #48
    mov x2, #128
    bl _nbtr_str
    cmp w0, #0
    mov w0, #-1
    b.le 9f
    add x0, sp, #48
    mov w1, #':'
    bl _strchr
    mov x21, #0
    mov x22, #10
    cmp x0, #0
    csel x22, x22, x21, eq          ; without a namespace: compare past the names' own
    mov w21, #0
1:  ldr x0, [x19, w21, uxtw #3]
    add x0, x0, x22
    add x1, sp, #48
    bl _strcmp
    cbz w0, 2f
    add w21, w21, #1
    cmp w21, w20
    b.lo 1b
    mov w21, #-1
2:  mov w0, w21
9:  LEAVE

; _vil_nbt_read(EN*, const NV *compound)
FN _vil_nbt_read
    ENTER 48
    ; [sp] NV
    mov x19, x0
    mov x20, x1
    bl _passive_nbt_read
    mov x0, x19
    bl _vil_data
    mov x21, x0
    mov w22, #0                     ; TDF_*
    mov x0, sp
    mov x1, x20
    CSTR x2, "VillagerData"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 2f
    mov x0, sp
    CSTR x1, "type"
    ADR x2, Ltypes
    mov w3, #NTYPES
    bl Lnameidx
    mov w23, w0
    mov x0, sp
    CSTR x1, "profession"
    ADR x2, Lprofs
    mov w3, #NPROFS
    bl Lnameidx
    mov w24, w0
    cmn w23, #1
    ccmn w24, #1, #4, ne
    b.ne 1f
    mov w22, #TDF_FOREIGN
1:  bic w23, w23, w23, asr #31
    bic w24, w24, w24, asr #31
    strb w23, [x19, #P_VAR]
    strb w24, [x19, #P_VAR2]
    mov x0, sp
    CSTR x1, "level"
    mov x2, #1
    bl Lnum
    cmp w0, #1
    csinc w0, w0, wzr, gt
    mov w9, #255
    cmp w0, w9
    csel w0, w0, w9, lt
    strb w0, [x19, #P_COLOR]
2:
.macro GETN key, default
    mov x0, x20
    CSTR x1, "\key"
    mov x2, #\default
    bl Lnum
.endm
    GETN "VillagerDataFinalized", 0
    tst w0, #0xff
    orr w9, w22, #TDF_FINAL
    csel w22, w9, w22, ne
    GETN "Xp", 0
    str w0, [x21, #TD_XP]
    GETN "LastRestock", 0
    str x0, [x21, #TD_LAST]
    GETN "RestocksToday", 0
    str w0, [x21, #TD_TODAY]
    str xzr, [x21, #TD_CHECK]
    str w22, [x21, #TD_FLAGS]
    mov x0, x19
    mov x1, x20
    bl _vil_trades_read
    mov x0, x19
    mov x1, x20
    bl _vbr_nbt_read
    mov x0, x19
    mov x1, x20
    bl _vf_nbt_read
    LEAVE

; _vil_trades_read(EN*, const NV *compound): what _vil_trades_write wrote. Without Offers it makes new ones when they are
; asked for
FN _vil_trades_read
    ENTER 160+OF_SIZE
    ; [sp] NV, [sp,#48] NV, [sp,#96] NI, [sp,#160] OF
    mov x19, x0
    mov x20, x1
    bl _vil_data
    mov x21, x0
    mov x1, x0
    mov x0, x19
    bl Ldropoffers
    ldr w22, [x21, #TD_FLAGS]
    bic w22, w22, #TDF_OFFERS
    mov x0, sp
    mov x1, x20
    CSTR x2, "Offers"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    orr w22, w22, #TDF_OFFERS
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "Recipes"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 8f
    add x0, sp, #96
    add x1, sp, #48
    bl _nbtr_iter
3:  add x0, sp, #96
    mov x1, sp                      ; one offer
    bl _nbtr_next
    cbz w0, 8f
    cmp w0, #TAG_COMPOUND
    b.ne 3b
    add x23, sp, #160
    mov x0, x23
    mov x1, #OF_SIZE
    bl _bzero
.macro STACK key, at
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "\key"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 5f
    add x0, x23, #\at
    add x1, sp, #48
    bl _item_nbt_read
5:
.endm
    STACK "buy", OF_A
    STACK "sell", OF_R
    STACK "buyB", OF_B
.macro GETO key, default, at
    mov x0, sp
    CSTR x1, "\key"
    mov x2, #\default
    bl Lnum
    str w0, [x23, #\at]
.endm
    GETO "uses", 0, OF_USES
    GETO "maxUses", 4, OF_MAX
    GETO "rewardExp", 1, OF_REWARD
    GETO "specialPrice", 0, OF_SPECIAL
    GETO "demand", 0, OF_DEMAND
    GETO "xp", 1, OF_XP
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "priceMultiplier"
    bl _nbtr_get
    cbz w0, 6f
    add x0, sp, #48
    bl _nbtr_num
    fcvt s0, d0
    str s0, [x23, #OF_MULT]
6:  mov x11, x23
    ISEMPTY x11
    b.eq 7f
    add x11, x23, #OF_R
    ISEMPTY x11
    b.eq 7f
    add x0, x21, #TD_LIST
    mov x1, x23
    bl _vil_list_add
    b 3b
7:  mov x0, x23
    bl Loffer_clear
    b 3b
8:  str w22, [x21, #TD_FLAGS]
    LEAVE

.include "statweak.inc"
.include "advweak.inc"
; Without vilbrain.s: no brain. Without vilfolk.s: nothing said, eaten or carried.
; Without vilfarm.s: farmers have no farm work
.section __TEXT,__fallback,regular,pure_instructions
.irp f, _vbr_init, _vbr_asleep, _vbr_tick, _vbr_free, _vbr_nbt_write, _vbr_nbt_read, _vf_init, _vf_tick, _vf_free, _vf_nbt_write, _vf_nbt_read, _vil_reputation, _vm_plot, _vm_harvest, _vm_meal, _vm_feed, _vm_compost
    .globl \f
    .weak_definition \f
\f:
    mov w0, #0
    ret
.endr
.text
.endif
