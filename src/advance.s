; Advancements (PlayerAdvancements and the criteria triggers): what the player has of them, players/advancements/<uuid>.json,
; and the tests behind every trigger. Follows crates/horizon-client/src/advancements.rs and game/interface/advancements/mod.rs.
; The definitions are the row mcasm/advancements of the pack (tools/pack/advance.py, layout in advance.inc).
; Whoever sees an event calls the _adv_* function for it: docs/PARITY-advance.md has the list. An entity argument is an EN*,
; 1 for the player or 0 for nobody. Main thread only. On a server nothing here runs: it keeps the progress there.
; Not here: files of older versions are not upgraded; data packs of a world cannot bring their own.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "ui.inc"
.include "advance.inc"

.set DATA_VERSION, 5141         ; crates/horizon-core/src/version.rs
.set NW_SIZE, 32
.set NW_BUF, 0
.set NW_LEN, 8
.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_SIZE, 48
.set NV_ELEM, 24
.set NI_SIZE, 32
.set TAG_DOUBLE, 6
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10

; AX: what a trigger hands to the programs of its criteria
.set AX_WHO, 0                  ; u64[5]: player, entity, other, child, direct
.set AX_THIS, 40                ; the entity a node asks about
.set AX_ITEM, 48                ; SK*
.set AX_AT, 56                  ; f64[3]: the place a node asks about
.set AX_START, 80               ; f64[3]: where the fall, ride or flight began
.set AX_NUM, 104                ; f64: level, count, strength, damage dealt
.set AX_LIST, 112               ; EN*[]: victims, bystanders
.set AX_ITEMS, 120              ; SK[]: ingredients
.set AX_NLIST, 128
.set AX_NITEMS, 132
.set AX_POS, 136                ; i32[3]: the block
.set AX_STATE, 148              ; its state when the caller knows it, -1 = look
.set AX_DMG, 152                ; damage type, -1 none
.set AX_BLOCKED, 156
.set AX_RECIPE, 160
.set AX_LOOT, 164
.set AX_DIM, 168
.set AX_SIZE, 176

; AE: a line of the file, for writing it and for what nobody here knows
.set AE_ID, 0                   ; text between the quotes, length
.set AE_IDLEN, 8
.set AE_KEY, 16
.set AE_KEYLEN, 24
.set AE_DATE, 32                ; at its first character; it ends at a quote. 0 = ""
.set AE_ADV, 40                 ; i32 index or -1
.set AE_SIZE, 48

.set QUEUE, ADV_QUEUE           ; events for the toasts
.set PLAYER_ID, 0x7fffffff      ; the player for vehicle.s
.set MAX_NEW, 64                ; the most recipes one advancement gives is far below: test/t_advance.s looks

.zerofill __DATA,__bss,av_row,8,3               ; the row, 0 = a pack without it
.zerofill __DATA,__bss,av_when,8,3              ; u32[] by criterion: 0 not obtained, else where its date is + 1; bit 31 = in av_dates
.zerofill __DATA,__bss,av_bits,8,3              ; a bit by criterion: those an event grants
.zerofill __DATA,__bss,av_done,8,3              ; u8[] by advancement
.zerofill __DATA,__bss,av_text,8,3              ; the file: dates and unknown lines point into it
.zerofill __DATA,__bss,av_dates,8,3             ; dates of this session, each with a quote behind it
.zerofill __DATA,__bss,av_ndates,4,2
.zerofill __DATA,__bss,av_cdates,4,2
.zerofill __DATA,__bss,av_unk,8,3               ; AE[]
.zerofill __DATA,__bss,av_nunk,4,2
.zerofill __DATA,__bss,av_cunk,4,2
.zerofill __DATA,__bss,av_on,4,2                ; 1 = a world of our own is open
.zerofill __DATA,__bss,av_nosave,4,2            ; its file could not be read or set aside: it stays as it is
.zerofill __DATA,__bss,av_pl,8,3                ; PL*, LVL*, IV*, VT*
.zerofill __DATA,__bss,av_lvl,8,3
.zerofill __DATA,__bss,av_iv,8,3
.zerofill __DATA,__bss,av_vt,8,3
.zerofill __DATA,__bss,av_player,4,2            ; the entity type of the player
.zerofill __DATA,__bss,av_levit,4,2             ; the effect
.zerofill __DATA,__bss,av_seen,16*(IV_N+1),3    ; what each slot had: {u32 item, u16 count, u16 damage.., u64 components}
.zerofill __DATA,__bss,av_open,4,2              ; the menu that was open then
.zerofill __DATA,__bss,av_ticks,4,2             ; the player's own ticks
.zerofill __DATA,__bss,av_marks,4,2             ; MA_*
.section __DATA,__data
.p2align 3
av_was: .long 0, 0, 0, -1                       ; i32[3] a block and the state it had, -1 = nobody asks about the past
.text
.zerofill __DATA,__bss,av_fall,24,3
.zerofill __DATA,__bss,av_lava,24,3
.zerofill __DATA,__bss,av_nether,24,3
.zerofill __DATA,__bss,av_lift,24,3
.zerofill __DATA,__bss,av_since,4,2
.zerofill __DATA,__bss,av_blast,24,3
.zerofill __DATA,__bss,av_cause,EN_SIZE,4       ; the type and place of what made the blast
.zerofill __DATA,__bss,av_effects,8*16,3        ; {id, amplifier} of the effects seen last, and their durations' owner
.zerofill __DATA,__bss,av_neff,4,2
.zerofill __DATA,__bss,av_where,16,3            ; biome, dimension of the last location test, the grants until then, 1
.zerofill __DATA,__bss,av_grants,4,2
; MA_*
.set MA_FALL, 1
.set MA_LAVA, 2
.set MA_NETHER, 4
.set MA_LIFT, 8
.set MA_BLAST, 16
.set MA_CAUSE, 32
; what the toasts take: {u32 kind 0 advancement 1 recipe, u32 index}
.zerofill __DATA,__common,_adv_queue,8*QUEUE,3
.zerofill __DATA,__common,_adv_queued,4,2       ; how many ever; the reader keeps its own count
.zerofill __DATA,__common,_adv_quiet,4,2        ; 1 = no toasts: while a command grants everything
.zerofill __DATA,__common,_adv_world,4,2        ; counts the worlds opened and closed: the toasts go with them
.globl _adv_queue, _adv_queued, _adv_quiet, _adv_world
; fn(LVL*, i32 pos[3], const u32 set[]) -> w0 1 when that block is inside a piece of a structure of the set {n, ids...}
.zerofill __DATA,__common,_adv_structure_fn,8,3
.globl _adv_structure_fn

.text
.p2align 2
; r = the value of the variable v
.macro LDV r, v
    adrp x16, \v@PAGE
    ldr \r, [x16, \v@PAGEOFF]
.endm
.macro STV r, v
    adrp x16, \v@PAGE
    str \r, [x16, \v@PAGEOFF]
.endm
; r = the table at the word offset in header field h
.macro TABLE r, h
    LDV \r, av_row
    ldr w16, [\r, #\h]
    add \r, \r, w16, uxtw #2
.endm

; ---------------------------------------------------------------- start

; _adv_init(): once, after _pack_open
FN _adv_init
    ENTER 16
    CSTR x0, "mcasm/advancements"
    mov x1, sp
    bl _json_file
    cbz x0, 9f
    ldr w9, [x0, #AH_MAGIC]
    MOV32 w10, 0x31564441
    cmp w9, w10
    b.ne 9f
    mov x19, x0
    ldr w0, [x19, #AH_NCRIT]
    ubfiz x0, x0, #2, #32
    bl _rt_alloc
    STV x0, av_when
    ldr w0, [x19, #AH_NADV]
    bl _rt_alloc
    STV x0, av_done
    ldr w0, [x19, #AH_NCRIT]
    lsr w0, w0, #3
    add w0, w0, #8
    bl _rt_alloc
    STV x0, av_bits
    STV x19, av_row
    CSTR x0, "minecraft:entity_type"
    CSTR x1, "minecraft:player"
    bl _reg_find
    STV w0, av_player
    CSTR x0, "minecraft:mob_effect"
    CSTR x1, "minecraft:levitation"
    bl _reg_find
    STV w0, av_levit
9:  LEAVE

; _adv_count() -> w0 how many advancements there are, 0 with a pack without them. _adv_rec(w0 index) -> AD*. Leaves
FN _adv_count
    LDV x9, av_row
    mov w0, #0
    cbz x9, 1f
    ldr w0, [x9, #AH_NADV]
1:  ret
FN _adv_rec
    TABLE x9, AH_ADV
    ubfiz x0, x0, #6, #32
    add x0, x9, x0
    ret
; _adv_kids(w0 advancement) -> x0 u32 list of its children in the tree's order, w1 how many. Leaves
FN _adv_kids
    LDV x9, av_row
    TABLE x10, AH_ADV
    ubfiz x0, x0, #6, #32
    add x0, x10, x0
    ldr w0, [x0, #AD_KIDS]
    add x0, x9, x0, lsl #2
    ldr w1, [x0], #4
    ret
; crit(w9 criterion) -> x10 CR*. Clobbers x16
crit:
    TABLE x10, AH_CRIT
    add x10, x10, w9, uxtw #4
    ret

; _adv_find(cstr id) -> w0 index or -1. minecraft: may be left out
FN _adv_find
    ENTER 256
    mov x19, x0
    mov w1, #':'
    bl _strchr
    cbnz x0, 1f
    stp x19, xzr, [sp, #-16]!
    add x0, sp, #16
    mov x1, #256
    CSTR x2, "minecraft:%s"
    bl _snprintf
    add sp, sp, #16
    cmp w0, #256
    b.hs 8f
    mov x19, sp
1:  mov x0, x19
    bl _strlen
    mov x1, x0
    mov x0, x19
    bl find
    LEAVE
8:  mov w0, #-1
    LEAVE
; find(x0 text, x1 length) -> w0 index or -1
find:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, #0
    bl _adv_count
    mov w22, w0
1:  cmp w21, w22
    b.hs 8f
    add w23, w21, w22
    lsr w23, w23, #1
    mov w0, w23
    bl _adv_rec
    ldr w0, [x0, #AD_NAME]
    bl _pack_str
    mov x24, x0
    mov x1, x19
    mov x2, x20
    bl _strncmp
    cbnz w0, 2f
    ldrb w0, [x24, x20]             ; the pack's goes on: it is the greater one
2:  cbz w0, 7f
    tbnz w0, #31, 3f
    mov w22, w23
    b 1b
3:  add w21, w23, #1
    b 1b
7:  mov w0, w23
    LEAVE
8:  mov w0, #-1
    LEAVE

; _adv_criterion(w0 advancement, cstr name) -> w0 criterion or -1
FN _adv_criterion
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    mov x0, x1
    bl _strlen
    mov x2, x0
    ldp x0, x1, [sp, #16]
    ldp x29, x30, [sp], #32
; criterion(w0 advancement, x1 text, x2 length) -> w0 or -1
criterion:
    ENTER
    mov x19, x1
    mov x20, x2
    bl _adv_rec
    ldp w21, w22, [x0, #AD_CRIT]
1:  cbz w22, 8f
    sub w22, w22, #1
    mov w9, w21
    bl crit
    ldr w0, [x10, #CR_NAME]
    bl _pack_str
    mov x24, x0
    mov x1, x19
    mov x2, x20
    bl _strncmp
    cbnz w0, 2f
    ldrb w0, [x24, x20]
    cbz w0, 7f
2:  add w21, w21, #1
    b 1b
7:  mov w0, w21
    LEAVE
8:  mov w0, #-1
    LEAVE

; ---------------------------------------------------------------- progress

; _adv_done(w0 advancement) -> w0 1 or 0. _adv_has(w0 criterion) -> x0 its date up to a quote, or 0. Leaves
FN _adv_done
    LDV x9, av_done
    ldrb w0, [x9, w0, uxtw]
    ret
FN _adv_has
    LDV x9, av_when
    ldr w9, [x9, w0, uxtw #2]
    mov x0, #0
    cbz w9, 2f
    LDV x0, av_text
    tbz w9, #31, 1f
    and w9, w9, #0x7fffffff
    LDV x0, av_dates
1:  add x0, x0, w9, uxtw
    sub x0, x0, #1
2:  ret

; _adv_progress(w0 advancement) -> w0 requirements met, w1 how many there are: AdvancementProgress. Leaf
FN _adv_progress
    LDV x12, av_row
    LDV x13, av_when
    ldr w9, [x12, #AH_ADV]
    add x9, x12, w9, uxtw #2
    ubfiz x10, x0, #6, #32
    add x9, x9, x10
    ldr w9, [x9, #AD_REQ]
    add x9, x12, w9, uxtw #2
    ldr w1, [x9], #4
    mov w0, #0
    mov w10, w1
1:  cbz w10, 5f
    sub w10, w10, #1
    ldr w11, [x9], #4
    mov w14, #0
2:  cbz w11, 3f
    sub w11, w11, #1
    ldr w15, [x9], #4
    ldr w15, [x13, w15, uxtw #2]
    cmp w15, #0
    csinc w14, w14, wzr, eq
    b 2b
3:  add w0, w0, w14
    b 1b
5:  ret
; settle(w0 advancement) -> w0 1 when it is done: writes av_done
settle:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    bl _adv_progress
    cmp w1, #0
    ccmp w0, w1, #0, ne
    cset w0, eq
    ldr w9, [sp, #16]
    LDV x10, av_done
    strb w0, [x10, w9, uxtw]
    ldp x29, x30, [sp], #32
    ret

; today() -> w0 the value for av_when of a criterion obtained now
today:
    ENTER 128
    ; [sp] time_t, [sp,#16] struct tm (56), [sp,#80] text
    mov x0, #0
    bl _time
    str x0, [sp]
    mov x0, sp
    add x1, sp, #16
    bl _gmtime_r
    add x0, sp, #80
    mov x1, #40
    CSTR x2, "%Y-%m-%d %H:%M:%S +0000\""
    add x3, sp, #16
    bl _strftime
    mov x20, x0
    LDV w21, av_ndates
    LDV x19, av_dates
    cmp w21, w20
    b.lo 1f
    sub w22, w21, w20               ; the last one is often the same
    add x0, x19, w22, uxtw
    add x1, sp, #80
    mov x2, x20
    bl _memcmp
    cbz w0, 3f
1:  LDV w9, av_cdates
    add w10, w21, w20
    cmp w10, w9
    b.ls 2f
    add w9, w9, w9
    add w9, w9, #512
    STV w9, av_cdates
    mov x0, x19
    mov w1, w9
    bl _realloc
    cbz x0, oom
    STV x0, av_dates
    mov x19, x0
2:  mov w22, w21
    add x0, x19, w22, uxtw
    add x1, sp, #80
    mov x2, x20
    bl _memcpy
    add w9, w22, w20
    STV w9, av_ndates
3:  add w0, w22, #1
    orr w0, w0, #0x80000000
    LEAVE
oom:
    bl _abort

; grant(w0 criterion, w1 date for av_when) -> w0 1 when it is new. The one that completes its advancement pays the rewards
grant:
    LDV x9, av_when
    add x9, x9, w0, uxtw #2
    ldr w10, [x9]
    cbz w10, 1f
    mov w0, #0
    ret
1:  ENTER
    str w1, [x9]
    LDV w9, av_grants
    add w9, w9, #1
    STV w9, av_grants
    mov w9, w0
    bl crit
    ldr w19, [x10, #CR_ADV]
    mov w0, w19
    bl _adv_done
    cbnz w0, 2f
    mov w0, w19
    bl settle
    cbz w0, 2f
    mov w0, w19
    bl award
2:  mov w0, #1
    LEAVE

; _adv_grant(w0 advancement, w1 criterion or -1 for all) -> w0 how many were new. PlayerAdvancements.award
FN _adv_grant
    ENTER
    mov w19, w0
    mov w20, w1
    mov w22, #0
    LDV w9, av_on
    cbz w9, 9f
    bl today
    mov w21, w0
    tbnz w20, #31, 1f
    mov w0, w20
    mov w1, w21
    bl grant
    LEAVE
1:  mov w0, w19
    bl _adv_rec
    ldp w20, w23, [x0, #AD_CRIT]
2:  cbz w23, 9f
    mov w0, w20
    mov w1, w21
    bl grant
    add w22, w22, w0
    add w20, w20, #1
    sub w23, w23, #1
    b 2b
9:  mov w0, w22
    LEAVE

; _adv_revoke(w0 advancement, w1 criterion or -1 for all) -> w0 how many it had. PlayerAdvancements.revoke
FN _adv_revoke
    ENTER
    mov w19, w0
    mov w22, #0
    LDV w9, av_on
    cbz w9, 9f
    mov w20, w1
    mov w23, #1
    tbz w20, #31, 1f
    bl _adv_rec
    ldp w20, w23, [x0, #AD_CRIT]
1:  LDV x9, av_when
2:  cbz w23, 3f
    ldr w10, [x9, w20, uxtw #2]
    str wzr, [x9, w20, uxtw #2]
    cmp w10, #0
    cinc w22, w22, ne
    add w20, w20, #1
    sub w23, w23, #1
    b 2b
3:  cbz w22, 9f
    LDV w9, av_grants
    add w9, w9, #1
    STV w9, av_grants
    mov w0, w19
    bl settle
9:  mov w0, w22
    LEAVE

; award(w0 advancement): AdvancementRewards.grant, the toast, the line in the chat, then recipe_unlocked
award:
    ENTER MAX_NEW*4
    mov w19, w0
    bl _adv_rec
    mov x20, x0
    LDV x0, av_vt
    cbz x0, 1f
    ldr w1, [x20, #AD_XP]
    cbz w1, 1f
    bl _vit_xp_add
1:  mov w21, #0                     ; recipes that are new
    ldr w9, [x20, #AD_RECIPES]
    cbz w9, 3f
    LDV x22, av_row
    add x22, x22, w9, uxtw #2
    ldr w23, [x22], #4
2:  cbz w23, 3f
    sub w23, w23, #1
    ldr w24, [x22], #4
    mov w0, w24
    bl _book_learn
    cbz w0, 2b
    cmp w21, #MAX_NEW
    b.hs 2b
    str w24, [sp, w21, uxtw #2]
    add w21, w21, #1
    b 2b
3:  ldr w22, [x20, #AD_FLAGS]
    tst w22, #ADF_DISPLAY
    b.eq 5f
    LDV w9, _adv_quiet
    tst w22, #ADF_TOAST
    ccmp w9, #0, #0, ne
    b.ne 4f
    mov w0, #0
    mov w1, w19
    bl enqueue
4:  tst w22, #ADF_ANNOUNCE
    b.eq 5f
    mov w0, w19
    bl _adv_announce
5:  mov x0, sp
    mov w1, w21
    bl unlocked
    LEAVE

; enqueue(w0 kind, w1 index). Leaf
enqueue:
    LDV w9, _adv_queued
    and w10, w9, #QUEUE-1
    ADR x11, _adv_queue
    add x11, x11, w10, uxtw #3
    stp w0, w1, [x11]
    add w9, w9, #1
    STV w9, _adv_queued
    ret

; _adv_teach(const u32 recipes[], w1 n) -> how many were new: ServerPlayer.awardRecipes, for what was crafted, cut, smithed or smelted.
; At most MAX_NEW of them. Nothing on a server: it says itself what is learned
FN _adv_teach
    ENTER MAX_NEW*4
    mov x19, x0
    mov w20, w1
    mov w21, #0
    LDV w9, av_on
    cbz w9, 2f
1:  cbz w20, 2f
    cmp w21, #MAX_NEW
    b.hs 2f
    sub w20, w20, #1
    ldr w22, [x19], #4
    mov w0, w22
    bl _book_learn
    cbz w0, 1b
    str w22, [sp, w21, uxtw #2]
    add w21, w21, #1
    b 1b
2:  cbz w21, 3f
    mov x0, sp
    mov w1, w21
    bl unlocked
3:  mov w0, w21
    LEAVE

; _adv_made(w0 recipe, const SK ingredients[], w2 n): the player took what a recipe makes: recipe_crafted, then it is learned.
; RecipeCraftingHolder.awardUsedRecipes. The ingredients as they were before they were used up
FN _adv_made
    ENTER 16
    tbnz w0, #31, 9f
    str w0, [sp]
    mov w3, w2
    mov x2, x1
    mov w1, w0
    mov w0, #TR_RECIPE_CRAFTED
    bl _adv_crafted
    mov x0, sp
    mov w1, #1
    bl _adv_teach
9:  LEAVE

; _adv_station(const SK inputs[], w1 n, w2 chosen): the same for a smithing table (n = 3) or a stonecutter (n = 1, chosen = which
; of its recipes, in the order it shows them)
.set MAXCUTS, 256                   ; as in work.s
FN _adv_station
    ENTER MAXCUTS*4
    mov x19, x0
    mov w20, w1
    mov w21, w2
    LDV w9, av_on
    cbz w9, 9f
    cmp w20, #3
    b.ne 1f
    add x1, x0, #SK_SIZE
    add x2, x0, #2*SK_SIZE
    mov x3, sp
    bl _recipe_smith
    mov w22, w0
    mov x0, sp
    bl _item_clear
    b 2f
1:  mov x1, sp
    mov w2, #MAXCUTS
    bl _recipe_stonecut
    mov w9, #MAXCUTS
    cmp w0, w9
    csel w0, w0, w9, lo
    cmp w21, w0
    b.hs 9f
    ldr w22, [sp, w21, uxtw #2]
2:  mov w0, w22
    mov x1, x19
    mov w2, w20
    bl _adv_made
9:  LEAVE

; _adv_recipes(const u32 recipes[], w1 n): these were just learned by other means (/recipe give, a knowledge book)
FN _adv_recipes
; unlocked(x0 recipes, w1 n): their toasts, then the recipe_unlocked criteria of each
unlocked:
    ENTER
    LDV w9, av_on
    cbz w9, 9f
    mov x19, x0
    mov w20, w1
    mov w21, #0
1:  cmp w21, w20
    b.hs 2f
    ldr w0, [x19, w21, uxtw #2]
    bl recipe_shown
    LDV w9, _adv_quiet
    cmp w0, #0
    ccmp w9, #0, #0, ne
    b.ne 11f
    mov w0, #1
    ldr w1, [x19, w21, uxtw #2]
    bl enqueue
11: add w21, w21, #1
    b 1b
2:  mov w21, #0
3:  cmp w21, w20
    b.hs 9f
    ldr w22, [x19, w21, uxtw #2]
    add w21, w21, #1
    LDV x9, av_row
    ldr w10, [x9, #AH_NREC]
    cmp w22, w10
    b.hs 3b
    ldp w10, w11, [x9, #AH_REC]
    add x10, x9, w10, uxtw #2
    add x10, x10, w22, uxtw #2
    add x11, x9, w11, uxtw #2
    ldp w23, w24, [x10]
    add x25, x11, w23, uxtw #2
    sub w24, w24, w23
    cbz w24, 3b
    bl today
    mov w26, w0
4:  cbz w24, 3b
    sub w24, w24, #1
    ldr w23, [x25], #4
    mov w0, w23
    bl open
    cbz w0, 4b
    mov w0, w23
    mov w1, w26
    bl grant
    b 4b
9:  LEAVE

; open(w0 criterion) -> w0 1 when neither it nor its advancement is done
open:
    LDV x9, av_when
    ldr w9, [x9, w0, uxtw #2]
    cbnz w9, 1f
    mov w9, w0
    TABLE x10, AH_CRIT
    add x10, x10, w9, uxtw #4
    ldr w9, [x10, #CR_ADV]
    LDV x10, av_done
    ldrb w9, [x10, w9, uxtw]
    cmp w9, #0
    cset w0, eq
    ret
1:  mov w0, #0
    ret


; recipe_shown(w0 recipe) -> w0 1 when learning it gives a toast (show_notification)
recipe_shown:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, w0
    LDV x9, av_row
    ldr w0, [x9, #AH_QUIET]
    bl inset
    eor w0, w0, #1
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- the programs

; inset(w0 word offset of a set {n, ids ascending}, w1 id) -> w0 1 or 0. Leaf: x9-x15
inset:
    LDV x9, av_row
    add x9, x9, w0, uxtw #2
    ldr w10, [x9], #4
    mov w11, #0
1:  cmp w11, w10
    b.hs 8f
    add w12, w11, w10
    lsr w12, w12, #1
    ldr w13, [x9, w12, uxtw #2]
    cmp w13, w1
    b.eq 7f
    b.lo 2f
    mov w10, w12
    b 1b
2:  add w11, w12, #1
    b 1b
7:  mov w0, #1
    ret
8:  mov w0, #0
    ret
; inrange(w0 word offset of {n, {first, last}...}, w1 state) -> w0 1 or 0. Leaf: x9-x15
inrange:
    LDV x9, av_row
    add x9, x9, w0, uxtw #2
    ldr w10, [x9], #4
    mov w11, #0
1:  cmp w11, w10
    b.hs 8f
    add w12, w11, w10
    lsr w12, w12, #1
    add x13, x9, w12, uxtw #3
    ldp w14, w15, [x13]
    cmp w1, w14
    b.lo 2f
    cmp w1, w15
    b.ls 7f
    add w11, w12, #1
    b 1b
2:  mov w10, w12
    b 1b
7:  mov w0, #1
    ret
8:  mov w0, #0
    ret

.section __TEXT,__const
.p2align 2
; by OP_*: the code, from Lops
Lops:
.irp o, end, all, any, not, on, this, vehicle, passenger, looking_at, type, baby, dist, equip, location, stepping, variant, bolt
    .long o_\o - Lops
.endr
.irp o, y, dim, biome, structure, smokey, state, offset, item, damage_is, component, has_component, ench, num, span, dtag, blocked, start
    .long o_\o - Lops
.endr
.irp o, to, recipe, ingredients, loot, effects, victims, each, items, pair
    .long o_\o - Lops
.endr
.text
.p2align 2

; eval(x0 nodes, x1 their end, x28 AX*) -> w0 1 when all of them hold. Top level: x1 = -1, a 0 ends them.
; x19 is the node, x20 the end, w21 its words, x22 its arguments
eval:
    ENTER 64
    mov x19, x0
    mov x20, x1
1:  cmp x19, x20
    b.hs 8f
    ldr w9, [x19]
    lsr w21, w9, #16
    and w9, w9, #0xffff
    cbz w9, 8f
    cmp w9, #OP_COUNT
    b.hs 9f
    add x22, x19, #4
    ADR x10, Lops
    ldrsw x11, [x10, w9, uxtw #2]
    add x10, x10, x11
    br x10
o_end:
yes:
    add x19, x19, w21, uxtw #2
    b 1b
8:  mov w0, #1
    LEAVE
9:
no: mov w0, #0
    LEAVE
; w0 decides
test:
    cbnz w0, yes
    b no
; the nodes from x22 to the end of this one
.macro BODY
    mov x0, x22
    add x1, x19, w21, uxtw #2
    bl eval
.endm

o_all:
    BODY
    b test
o_any:
    add x23, x19, w21, uxtw #2
1:  cmp x22, x23
    b.hs no
    ldr w9, [x22]
    lsr w9, w9, #16
    mov x0, x22
    add x22, x22, w9, uxtw #2
    mov x1, x22
    bl eval
    cbz w0, 1b
    b yes
o_not:
    BODY
    eor w0, w0, #1
    b test
o_this:
    ldr x9, [x28, #AX_THIS]
    cbz x9, no
    BODY
    b test
o_on:
    ldr w9, [x22], #4
    ldr x0, [x28, w9, uxtw #3]
; as(x0 an entity): the rest of the node asks about it
as:
    cbz x0, no
    ldr x23, [x28, #AX_THIS]
    str x0, [x28, #AX_THIS]
    BODY
    str x23, [x28, #AX_THIS]
    b test
o_vehicle:
    ldr x0, [x28, #AX_THIS]
    bl vehicle
    b as
o_looking_at:
    ldr x0, [x28, #AX_THIS]
    cmp x0, #1
    b.ne no
    bl looking
    b as
o_passenger:                        ; anyone who rides it
    ldr x24, [x28, #AX_THIS]
    cmp x24, #1
    b.ls no
    mov x0, x24
    mov x1, sp
    mov w2, #7
    bl _veh_riders
    mov w23, w0
    MOV32 w0, PLAYER_ID
    bl _veh_of
    ldr w9, [x24, #EN_ID]
    cmp w0, w9
    b.ne 1f
    mov x9, #1
    str x9, [sp, w23, uxtw #3]
    add w23, w23, #1
1:  cbz w23, 2f
    sub w23, w23, #1
    ldr x9, [sp, w23, uxtw #3]
    str x9, [x28, #AX_THIS]
    BODY
    cbz w0, 1b
2:  str x24, [x28, #AX_THIS]
    b test
o_type:
    ldr x9, [x28, #AX_THIS]
    LDV w1, av_player
    cmp x9, #1
    b.eq 1f
    ldr w1, [x9, #EN_TYPE]
1:  ldr w0, [x22]
    bl inset
    b test
o_baby:
    ldr x9, [x28, #AX_THIS]
    mov w0, #0
    cmp x9, #1
    b.eq 1f
    ldr w0, [x9, #EN_FLAGS]
    tst w0, #EF2_BABY
    cset w0, ne
1:  ldr w9, [x22]
    cmp w0, w9
    cset w0, eq
    b test
o_dist:                             ; from the player to it
    ldr x0, [x28, #AX_THIS]
    bl whereis
    LDV x9, av_pl
    ldp d3, d4, [x9, #PL_POS]
    ldr d5, [x9, #PL_POS+16]
    b 1f
o_span:                             ; from the start to the player
    LDV x9, av_pl
    ldp d3, d4, [x9, #PL_POS]
    ldr d5, [x9, #PL_POS+16]
    ldp d0, d1, [x28, #AX_START]
    ldr d2, [x28, #AX_START+16]
1:  fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fcvt s0, d0                     ; DistancePredicate: floats, and the bounds squared
    fcvt s1, d1
    fcvt s2, d2
    ldr w9, [x22], #4
    cmp w9, #1
    b.ne 2f
    fabs s0, s1
    b 3f
2:  fmul s0, s0, s0
    fmul s2, s2, s2
    cmp w9, #5
    b.ne 21f
    fmul s1, s1, s1
    fadd s0, s0, s1
21: fadd s0, s0, s2
3:  fcvt d0, s0
; between(d0): the two bounds at x22
between:
    ldp s1, s2, [x22]
    fcvt d1, s1
    fcvt d2, s2
    fcmp d0, d1
    b.lt no
    fcmp d0, d2
    b.gt no
    b yes
o_num:
    ldr d0, [x28, #AX_NUM]
    b between
o_bolt:                             ; how many blocks the lightning set on fire
    ldr d0, [x28, #AX_NUM]
    b between
o_y:
    ldr d0, [x28, #AX_AT+8]
    b between

o_equip:
    ldr w1, [x22], #4
    ldr x0, [x28, #AX_THIS]
    mov x2, sp
    bl worn
    ldr x23, [x28, #AX_ITEM]
    str x0, [x28, #AX_ITEM]
    mov x24, x0
    BODY
    str x23, [x28, #AX_ITEM]
    mov w23, w0
    mov x9, sp
    cmp x24, x9                     ; a copy, read from the entity's compound
    b.ne 1f
    mov x0, x24
    bl _item_clear
1:  mov w0, w23
    b test

; ---- places. AX_AT for the time of the node
o_stepping:
    ldr x0, [x28, #AX_THIS]
    add x1, sp, #48
    bl standing
    cbz w0, no
    ldp w9, w10, [sp, #48]
    ldr w11, [sp, #56]
    b 1f
o_offset:
    ldp w9, w10, [x22], #8
    ldr w11, [x22], #4
    ldp w12, w13, [x28, #AX_POS]
    ldr w14, [x28, #AX_POS+8]
    add w9, w9, w12
    add w10, w10, w13
    add w11, w11, w14
1:  scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    b at
o_start:
    ldp d0, d1, [x28, #AX_START]
    ldr d2, [x28, #AX_START+16]
    b at
o_location:
    ldr x0, [x28, #AX_THIS]
    bl whereis
; at(d0-d2): the rest of the node asks about that place
at: ldp x23, x24, [x28, #AX_AT]
    ldr x25, [x28, #AX_AT+16]
    ldp w26, w27, [x28, #AX_POS]
    ldr w9, [x28, #AX_POS+8]
    ldr w10, [x28, #AX_STATE]
    stp w9, w10, [sp, #32]
    stp d0, d1, [x28, #AX_AT]
    str d2, [x28, #AX_AT+16]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    stp w9, w10, [x28, #AX_POS]
    mov w12, #-1
    stp w11, w12, [x28, #AX_POS+8]
    BODY
    stp x23, x24, [x28, #AX_AT]
    str x25, [x28, #AX_AT+16]
    stp w26, w27, [x28, #AX_POS]
    ldp w9, w10, [sp, #32]
    stp w9, w10, [x28, #AX_POS+8]
    b test
o_dim:
    LDV x9, av_lvl
    ldr w9, [x9, #LVL_DIM]
    b same
o_to:
    ldr w9, [x28, #AX_DIM]
same:
    ldr w10, [x22]
    cmp w9, w10
    b.eq yes
    b no
o_blocked:
    ldr w9, [x28, #AX_BLOCKED]
    b same
o_biome:
    ldp w1, w2, [x28, #AX_POS]
    ldr w3, [x28, #AX_POS+8]
    bl biome
    mov w1, w0
    b 1f
o_recipe:
    ldr w1, [x28, #AX_RECIPE]
    b 1f
o_loot:
    ldr w1, [x28, #AX_LOOT]
1:  ldr w0, [x22]
    bl inset
    b test
o_structure:
    LDV x9, _adv_structure_fn
    cbz x9, no
    LDV x0, av_lvl
    add x1, x28, #AX_POS
    LDV x2, av_row
    ldr w10, [x22]
    add x2, x2, w10, uxtw #2
    blr x9
    b test
o_smokey:
    ldp w0, w1, [x28, #AX_POS]
    ldr w2, [x28, #AX_POS+8]
    bl smokey
    ldr w9, [x22]
    cmp w0, w9
    cset w0, eq
    b test
o_state:
    ldr w0, [x28, #AX_STATE]
    tbz w0, #31, 1f
    ldp w0, w1, [x28, #AX_POS]
    ldr w2, [x28, #AX_POS+8]
    ADR x9, av_was
    ldp w10, w11, [x9]
    ldp w12, w13, [x9, #8]
    tbnz w13, #31, 2f
    cmp w0, w10
    ccmp w1, w11, #0, eq
    ccmp w2, w12, #0, eq
    b.ne 2f
    mov w0, w13
    b 1f
2:  bl _world_get_block
1:  mov w1, w0
    ldr w0, [x22]
    bl inrange
    b test

; ---- stacks
o_item:
    ldr x9, [x28, #AX_ITEM]
    cbz x9, no
    ldp w1, w10, [x9, #SK_ITEM]
    cmp w10, #0
    csel w1, w1, wzr, gt
    ldr w0, [x22]
    bl inset
    b test
o_damage_is:                        ; only what can take damage has the component
    ldr x0, [x28, #AX_ITEM]
    cbz x0, no
    ldr w9, [x0, #SK_DAMAGE]
    ldr w10, [x22]
    cmp w9, w10
    b.ne no
    bl _item_maxdmg
    b test
o_has_component:
    ldr x0, [x28, #AX_ITEM]
    cbz x0, no
    mov x23, x0
    ldr w0, [x22]
    bl _pack_str
    mov x1, x0
    mov x0, x23
    ldr w2, [x22, #4]
    bl component
    b test
o_component:                        ; {name, type, bytes, word offset}: the same value, its keys in the same order
    ldr x23, [x28, #AX_ITEM]
    cbz x23, no
    ldr w0, [x22]
    bl _pack_str
    mov x1, x0
    mov x0, x23
    mov x2, sp
    bl _item_comp_get
    ldp w9, w10, [x22, #4]
    cmp w0, w9
    b.ne no
    ldp x0, x1, [sp, #NV_PTR]
    cmp w9, #9                      ; NV_PTR stands behind the kind and number of a list, and behind a string's length
    b.ne 1f
    sub x0, x0, #5
1:  cmp w9, #TAG_STRING
    b.ne 2f
    sub x0, x0, #2
2:  sub x2, x1, x0
    cmp x2, w10, uxtw
    b.ne no
    ldr w9, [x22, #12]
    LDV x1, av_row
    add x1, x1, w9, uxtw #2
    bl _memcmp
    cbz w0, yes
    b no
o_ench:                             ; {set, low, high}
    ldr x0, [x28, #AX_ITEM]
    cbz x0, no
    ldr w23, [x22], #4
    LDV x24, av_row
    add x24, x24, w23, uxtw #2
    ldr w23, [x24], #4
    mov x25, x0
1:  cbz w23, no
    sub w23, w23, #1
    CSTR x0, "minecraft:enchantment"
    ldr w1, [x24], #4
    bl _reg_name
    cbz x0, 1b
    mov x1, x0
    mov x0, x25
    bl _item_ench_level
    cbz w0, 1b
    scvtf d0, w0
    ldp s1, s2, [x22]
    fcvt d1, s1
    fcvt d2, s2
    fcmp d0, d1
    b.lt 1b
    fcmp d0, d2
    b.gt 1b
    b yes
o_items:                            ; {n, items...}: one is asked of the slot that changed, several of everything there is
    ldr w9, [x22], #4
    cmp w9, #1
    b.ne 1f
    BODY
    b test
1:  add x23, x19, w21, uxtw #2
    ldr x24, [x28, #AX_ITEM]
    LDV x27, av_iv
2:  cmp x22, x23
    b.hs 5f
    mov w25, #0
3:  cmp w25, #IV_N
    b.hs 6f
    add x9, x27, x25, lsl #5
    add w25, w25, #1
    str x9, [x28, #AX_ITEM]
    ldr w9, [x22]
    lsr w9, w9, #16
    mov x0, x22
    add x1, x22, w9, uxtw #2
    bl eval
    cbz w0, 3b
    ldr w9, [x22]
    lsr w9, w9, #16
    add x22, x22, w9, uxtw #2
    b 2b
5:  str x24, [x28, #AX_ITEM]
    b yes
6:  str x24, [x28, #AX_ITEM]
    b no
o_ingredients:                      ; each takes a stack of its own, the first that fits
    ldr x24, [x28, #AX_ITEM]
    ldr x25, [x28, #AX_ITEMS]
    ldr w26, [x28, #AX_NITEMS]
    mov w27, #SK_SIZE
    mov w23, #AX_ITEM
    b 1f
o_victims:                          ; {1 = one may answer for several, conditions...}
    ldr w9, [x22], #4
    str w9, [sp, #40]
    ldr x24, [x28, #AX_THIS]
    ldr x25, [x28, #AX_LIST]
    ldr w26, [x28, #AX_NLIST]
    mov w27, #8
    mov w23, #AX_THIS
    b 2f
1:  str wzr, [sp, #40]
2:  str xzr, [sp, #48]              ; a bit for each that is taken
    cmp w26, #64
    mov w9, #64
    csel w26, w26, w9, lo
3:  add x9, x19, w21, uxtw #2
    cmp x22, x9
    b.hs 7f
    str wzr, [sp, #44]
4:  ldr w10, [sp, #44]
    cmp w10, w26
    b.hs 8f
    add w9, w10, #1
    str w9, [sp, #44]
    ldr x9, [sp, #48]
    lsr x9, x9, x10
    tbnz w9, #0, 4b
    umaddl x9, w10, w27, x25
    cmp w27, #8
    b.ne 5f
    ldr x9, [x9]
5:  str x9, [x28, w23, uxtw]
    ldr w9, [x22]
    lsr w9, w9, #16
    mov x0, x22
    add x1, x22, w9, uxtw #2
    bl eval
    cbz w0, 4b
    ldr w9, [sp, #40]
    cbnz w9, 6f
    ldr w10, [sp, #44]
    sub w10, w10, #1
    mov x9, #1
    lsl x9, x9, x10
    ldr x10, [sp, #48]
    orr x10, x10, x9
    str x10, [sp, #48]
6:  ldr w9, [x22]
    lsr w9, w9, #16
    add x22, x22, w9, uxtw #2
    b 3b
7:  str x24, [x28, w23, uxtw]
    b yes
8:  str x24, [x28, w23, uxtw]
    b no
o_each:                             ; any of the list
    ldr x24, [x28, #AX_THIS]
    ldr x25, [x28, #AX_LIST]
    ldr w26, [x28, #AX_NLIST]
    mov w0, #0
1:  cbz w26, 2f
    sub w26, w26, #1
    ldr x9, [x25], #8
    str x9, [x28, #AX_THIS]
    BODY
    cbz w0, 1b
2:  str x24, [x28, #AX_THIS]
    b test
o_pair:                             ; two conditions for the entity and the other one, in either order
    ldr x24, [x28, #AX_THIS]
    ldr w9, [x22]
    lsr w9, w9, #16
    add x23, x22, w9, uxtw #2
    add x25, x19, w21, uxtw #2
    mov w26, #8                     ; the entity first
1:  ldr x9, [x28, w26, uxtw]
    str x9, [x28, #AX_THIS]
    mov x0, x22
    mov x1, x23
    bl eval
    cbz w0, 2f
    mov w9, #24
    sub w9, w9, w26
    ldr x9, [x28, w9, uxtw]
    str x9, [x28, #AX_THIS]
    mov x0, x23
    mov x1, x25
    bl eval
    cbnz w0, 3f
2:  add w26, w26, #8
    cmp w26, #16
    b.ls 1b
    mov w0, #0
3:  str x24, [x28, #AX_THIS]
    b test

; ---- the rest
o_dtag:                             ; {set of damage types, 1 in it or 0 not}
    ldr w1, [x28, #AX_DMG]
    tbnz w1, #31, no
    ldr w0, [x22]
    bl inset
    ldr w9, [x22, #4]
    cmp w0, w9
    cset w0, eq
    b test
o_effects:                          ; {bits of the effects the player must have}
    LDV x9, av_vt
    ldr w10, [x9, #VT_NEFF]
    add x9, x9, #VT_EFF
    mov x11, #0
    mov x12, #1
1:  cbz w10, 2f
    sub w10, w10, #1
    ldr w13, [x9], #EI_SIZE
    lsl x13, x12, x13
    orr x11, x11, x13
    b 1b
2:  ldr x9, [x22]
    bics xzr, x9, x11
    cset w0, eq
    b test
o_variant:                          ; {entity type, id, name}: what its compound calls its variant
    ldr x0, [x28, #AX_THIS]
    cmp x0, #1
    b.eq no
    ldr w9, [x0, #EN_TYPE]
    ldr w10, [x22]
    cmp w9, w10
    b.ne no
    mov x23, x0
    ldr w0, [x22, #8]
    bl _pack_str
    mov x1, x0
    mov x0, x23
    bl variant
    b test

; ---------------------------------------------------------------- what the nodes ask of the world

; vehicle(x0 entity) -> x0 what it rides, or 0
vehicle:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cmp x0, #1
    b.lo 9f
    MOV32 w9, PLAYER_ID
    b.eq 1f
    ldr w9, [x0, #EN_ID]
1:  mov w0, w9
    bl _veh_of
    cbz w0, 9f
    bl _ent_by_id
    b 10f
9:  mov x0, #0
10: ldp x29, x30, [sp], #16
    ret

; whereis(x0 entity) -> d0-d2 its feet. Leaf
whereis:
    add x9, x0, #EN_POS
    cmp x0, #1
    b.ne 1f
    LDV x9, av_pl
1:  ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    ret

; looking() -> x0 the entity a ray of 100 blocks from the player's eyes meets first, 0 when blocks hide its eyes
looking:
    ENTER 96
    ; [sp] eye, [sp,#24] direction, [sp,#48] EN*, [sp,#56] its eyes
    LDV x19, av_pl
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    ldr s3, [x19, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    stp d0, d1, [sp]
    str d2, [sp, #16]
    add x0, sp, #24
    ldr s0, [x19, #PL_PITCH]
    ldr s1, [x19, #PL_YAW]
    bl _jm_look
    LDV x0, av_lvl
    mov x1, sp
    add x2, sp, #24
    add x3, sp, #48
    mov w9, #100
    scvtf d0, w9
    bl _combat_pick
    cbz w0, 9f
    ldr x20, [sp, #48]
    mov x0, x20
    bl _ent_eye_y
    ldr d1, [x20, #EN_POS]
    ldr d2, [x20, #EN_POS+16]
    stp d1, d0, [sp, #56]
    str d2, [sp, #72]
    ldp d3, d4, [sp]
    ldr d5, [sp, #16]
    fsub d3, d1, d3
    fsub d4, d0, d4
    fsub d5, d2, d5
    fmul d3, d3, d3
    fmadd d3, d4, d4, d3
    fmadd d3, d5, d5, d3
    mov w9, #128*128
    scvtf d4, w9
    fcmp d3, d4
    b.gt 9f
    LDV x0, av_lvl
    mov x1, sp
    add x2, sp, #56
    mov w3, #0
    bl _ai_clear
    cbz w0, 9f
    mov x0, x20
    LEAVE
9:  mov x0, #0
    LEAVE

; standing(x0 entity, i32 out[3]) -> w0 1 when it is on the ground, and the block that carries it: getOnPos
standing:
    ENTER BOX_MAX*48+16
    mov x20, x1
    cmp x0, #1
    b.eq 1f
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.eq 9f
    ldr s0, below
    bl _ent_on_pos
    mov w0, #1
    LEAVE
1:  LDV x19, av_pl
    ldr w9, [x19, #PL_FLAGS]
    tst w9, #PF_GROUND
    b.eq 9f
    ; the player's own is private to player.s: the nearest block whose top is where the feet are. Powder snow has no box
    ; without the boots that carry one over it
    ldp d8, d9, [x19, #PL_POS]
    ldr d10, [x19, #PL_POS+16]
    ldr d11, below_d
    ldr d12, half
    fsub d0, d9, d11
    fcvtms w22, d0
    fcvtms w9, d8
    fcvtms w10, d10
    stp w9, w22, [x20]
    str w10, [x20, #8]
    fsub d0, d8, d12
    fcvtms w21, d0
    fadd d0, d8, d12
    fcvtms w23, d0
    fsub d0, d10, d12
    fcvtms w24, d0
    fadd d0, d10, d12
    fcvtms w25, d0
    fmov d13, #31.0                 ; the distance of the best one
    mov w26, #-2                    ; a fence reaches out of the block under
2:  mov w28, w24
3:  mov w27, w21
4:  add w1, w22, w26
    add w1, w1, #1
    mov w0, w27
    mov w2, w28
    bl carries
    cbz w0, 5f
    add w1, w22, w26
    add w1, w1, #1
    fmov d3, #0.5
    scvtf d0, w27
    scvtf d1, w1
    scvtf d2, w28
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    fsub d0, d0, d8
    fsub d1, d1, d9
    fsub d2, d2, d10
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fmadd d0, d2, d2, d0
    fcmp d0, d13
    b.gt 5f                         ; the last of equal ones wins: BlockPos.compareTo looks at y, z, x
    fmov d13, d0
    stp w27, w1, [x20]
    str w28, [x20, #8]
5:  add w27, w27, #1
    cmp w27, w23
    b.le 4b
    add w28, w28, #1
    cmp w28, w25
    b.le 3b
    add w26, w26, #1
    tbnz w26, #31, 2b
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE
; carries(w0-w2 a block, d8-d10 feet, d11 tolerance, d12 half the width; [sp] room for boxes of the caller) -> w0 1 or 0
carries:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    str w2, [sp, #24]
    bl _world_get_block
    mov w1, w0
    str w0, [sp, #28]
    LDV x9, av_row
    ldr w0, [x9, #AH_SNOW]
    bl inrange
    cbz w0, 1f
    ldp w9, w10, [sp, #16]
    add w10, w10, #1
    scvtf d0, w10
    fsub d0, d9, d0
    fabs d0, d0
    fcmp d0, d11
    b.mi 7f
1:  add x0, sp, #48
    ldr w1, [sp, #28]
    ldp w2, w3, [sp, #16]
    ldr w4, [sp, #24]
    bl _block_boxes
    add x9, sp, #48
2:  cbz w0, 9f
    sub w0, w0, #1
    ldp d0, d1, [x9]
    ldp d2, d3, [x9, #16]
    ldp d4, d5, [x9, #32]
    add x9, x9, #48
    fsub d4, d4, d9
    fabs d4, d4
    fcmp d4, d11
    b.pl 2b
    fsub d6, d8, d12
    fadd d7, d8, d12
    fcmp d0, d7
    b.pl 2b
    fcmp d3, d6
    b.ls 2b
    fsub d6, d10, d12
    fadd d7, d10, d12
    fcmp d2, d7
    b.pl 2b
    fcmp d5, d6
    b.ls 2b
7:  mov w0, #1
    b 10f
9:  mov w0, #0
10: ldp x29, x30, [sp], #48
    ret
    .p2align 3
below_d: .double 0.00001
half:   .double 0.3
post:   .double 0.375, 0.625
below:  .float 0.00001
    .p2align 2

; worn(x0 entity, w1 slot, SK *room) -> x0 the stack there; an entity's body armour is read into the room
worn:
    ENTER NW_SIZE+3*NV_SIZE
    cmp x0, #1
    b.ne 2f
    LDV x9, av_iv
    ldr w10, [x9, #IV_SELECTED]
    cbz w1, 1f
    mov w10, #40
    cmp w1, #1
    b.eq 1f
    cmp w1, #6
    b.eq 8f                         ; a player has no body slot
    add w10, w1, #34
1:  add x0, x9, x10, lsl #5
    LEAVE
2:  cmp w1, #6
    b.eq 3f
    add x9, x0, #EN_EQUIP
    ubfiz x1, x1, #5, #32
    add x0, x9, x1
    LEAVE
3:  mov x19, x2
    stp xzr, xzr, [x19]
    stp xzr, xzr, [x19, #16]
    mov x20, x0
    CSTR x21, "equipment"
    CSTR x22, "body"
    mov x0, sp
    mov x1, x20
    bl compound
    cbz w0, 4f
    add x0, sp, #NW_SIZE+NV_SIZE
    add x1, sp, #NW_SIZE
    mov x2, x21
    bl _nbtr_get
    cbz w0, 4f
    add x0, sp, #NW_SIZE+2*NV_SIZE
    add x1, sp, #NW_SIZE+NV_SIZE
    mov x2, x22
    bl _nbtr_get
    cbz w0, 4f
    mov x0, x19
    add x1, sp, #NW_SIZE+2*NV_SIZE
    bl _item_nbt_read
4:  mov x0, sp
    bl _nbtw_free
    mov x0, x19
    LEAVE
8:  ADR x0, nothing
    LEAVE
.zerofill __DATA,__bss,nothing,SK_SIZE,3
; compound(NW*, x1 entity) -> w0 its NBT type or 0; the NV of the entity's compound stands behind the NW. The caller frees the NW
compound:
    stp x29, x30, [sp, #-96]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl _nbtw_init
    ldr x0, [sp, #16]
    CSTR x1, ""
    bl _nbtw_begin
    ldp x0, x2, [sp, #16]
    CSTR x1, "e"
    bl _entsave_put
    ldr x0, [sp, #16]
    bl _nbtw_end
    ldr x9, [sp, #16]
    ldp x1, x2, [x9, #NW_BUF]
    add x0, sp, #32
    bl _nbtr_root
    cbz w0, 1f
    ldr x0, [sp, #16]
    add x0, x0, #NW_SIZE
    add x1, sp, #32
    CSTR x2, "e"
    bl _nbtr_get
1:  ldp x29, x30, [sp], #96
    ret

; variant(EN*, cstr id) -> w0 1 when "variant" of its compound is that
variant:
    ENTER NW_SIZE+2*NV_SIZE
    mov x19, x1
    mov x1, x0
    mov x0, sp
    bl compound
    mov w20, #0
    cbz w0, 1f
    add x0, sp, #NW_SIZE+NV_SIZE
    add x1, sp, #NW_SIZE
    CSTR x2, "variant"
    bl _nbtr_get
    cbz w0, 1f
    add x0, sp, #NW_SIZE+NV_SIZE
    mov x1, x19
    bl _nbtr_is
    mov w20, w0
1:  mov x0, sp
    bl _nbtw_free
    mov w0, w20
    LEAVE

; component(SK*, cstr key, w2 set of the items that have it by themselves) -> w0 1 when the stack has it
component:
    ENTER NV_SIZE+128
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov x2, sp
    bl _item_comp_get
    cbnz w0, 7f
    add x0, sp, #NV_SIZE
    mov w9, #'!'
    strb w9, [x0], #1
    mov x1, x20
    mov x2, #126
    bl _strlcpy
    mov x0, x19
    add x1, sp, #NV_SIZE
    mov x2, sp
    bl _item_comp_get
    cbnz w0, 8f
    ldp w1, w9, [x19, #SK_ITEM]
    cmp w9, #0
    b.le 8f
    mov w0, w21
    bl inset
    LEAVE
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; biome(w1-w3 block) -> w0 its id
biome:
    LDV x9, _spawn_biome_fn
    LDV x0, av_lvl
    br x9

; smokey(w0-w2 block) -> w0 1 when the smoke of a lit campfire at most 5 below reaches it: beehive.rs smokey_with_source
smokey:
    ENTER BOX_MAX*48
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, #5
1:  sub w20, w20, #1
    bl lit
    cbnz w0, 9f
    mov w1, w23
    mov x0, sp
    mov w2, w19
    mov w3, w20
    mov w4, w21
    bl _block_boxes
    mov x9, sp
    scvtf d16, w19
    scvtf d17, w21
    ldr d0, post
    ldr d1, post+8
    fadd d18, d16, d1
    fadd d16, d16, d0
    fadd d19, d17, d1
    fadd d17, d17, d0
2:  cbz w0, 3f
    sub w0, w0, #1
    ldp d0, d1, [x9]
    ldp d2, d3, [x9, #16]
    ldr d5, [x9, #40]
    add x9, x9, #48
    fcmp d0, d18
    b.pl 2b
    fcmp d3, d16
    b.ls 2b
    fcmp d2, d19
    b.pl 2b
    fcmp d5, d17
    b.ls 2b
    sub w20, w20, #1                ; the post is closed: only one right under it counts
    bl lit
    LEAVE
3:  sub w22, w22, #1
    cbnz w22, 1b
    mov w0, #0
9:  LEAVE
; lit() -> w0 1 when w19, w20, w21 is a lit campfire, w23 its state
lit:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, w19
    mov w1, w20
    mov w2, w21
    bl _world_get_block
    mov w23, w0
    mov w1, w0
    LDV x9, av_row
    ldr w0, [x9, #AH_LIT]
    bl inrange
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- the line in the chat

; _adv_announce(w0 advancement): chat.type.advancement.*, unless the game rule forbids it
FN _adv_announce
    ENTER 1040
    ; [sp] arguments, [sp,#16] the title in its brackets, [sp,#528] the line
    mov w19, w0
    CSTR x0, "show_advancement_messages"
    bl _rule_find
    tbnz w0, #31, 1f
    ADR x9, _sv_rules
    ldr w9, [x9, w0, uxtw #2]
    cbz w9, 9f
1:  mov w0, w19
    add x1, sp, #16
    mov x2, #512
    bl _adv_title
    ADR x9, _ui
    ldr x9, [x9, #UI_NAME]
    CSTR x10, ""
    cmp x9, #0
    csel x9, x9, x10, ne
    add x10, sp, #16
    stp x9, x10, [sp]
    mov w0, w19
    bl _adv_rec
    ldr w9, [x0, #AD_FLAGS]
    ubfx w9, w9, #ADF_FRAME, #2
    CSTR x0, "chat.type.advancement.task"
    CSTR x10, "chat.type.advancement.challenge"
    CSTR x11, "chat.type.advancement.goal"
    cmp w9, #1
    csel x0, x10, x0, eq
    csel x0, x11, x0, hi
    bl _gui_tr
    mov x2, x0
    add x0, sp, #528
    mov x1, #512
    mov x3, sp
    mov w4, #2
    bl _gui_fmt
    add x0, sp, #528
    mov w1, #1
    bl _ui_chat
9:  LEAVE

; _adv_icon(w0 advancement, SK *out): its picture, for a toast or a screen. out is an empty stack before
.set IC_MAX, 1024
.set IC_TEXT, NV_SIZE
FN _adv_icon
    ENTER NV_SIZE+IC_MAX
    mov x19, x1
    bl _adv_rec
    mov x20, x0
    mov x0, x19
    ldr w1, [x20, #AD_ICON]
    mov w2, #1
    bl _item_set
    ldr w9, [x20, #AD_ICONCOMP]
    cbz w9, 9f
    LDV x10, av_row
    add x9, x10, x9, lsl #2
    ldp w11, w21, [x9]
    ldr w12, [x9, #8]
    cmp w11, #TAG_COMPOUND
    b.ne 9f
    cmp w21, #IC_MAX-3
    b.hi 9f
    strb w11, [sp, #IC_TEXT]        ; as a file has it: the type, an empty name
    sturh wzr, [sp, #IC_TEXT+1]
    add x1, x10, x12, lsl #2
    add x0, sp, #IC_TEXT+3
    mov w2, w21
    bl _memcpy
    mov x0, sp
    add x1, sp, #IC_TEXT
    add w2, w21, #3
    bl _nbtr_root
    cbz w0, 9f
    mov x0, x19
    mov x1, sp
    bl _item_comp_set
9:  LEAVE

; _adv_title(w0 advancement, x1 out, x2 cap): its title in brackets and in its colour, as chat and commands show it; the id
; for one without a display. Advancement.name
FN _adv_title
    ENTER 272
    mov x19, x1
    mov x20, x2
    bl _adv_rec
    mov x21, x0
    ldr w9, [x21, #AD_FLAGS]
    tst w9, #ADF_DISPLAY
    b.ne 1f
    ldr w0, [x21, #AD_NAME]
    bl _pack_str
    mov x1, x0
    mov x0, x19
    mov x2, x20
    bl _strlcpy
    LEAVE
1:  ubfx w22, w9, #ADF_FRAME, #2
    ldr w0, [x21, #AD_TITLE]
    bl _pack_str
    bl _gui_tr
    str x0, [sp]
    CSTR x0, "chat.square_brackets"
    bl _gui_tr
    mov x2, x0
    add x0, sp, #16
    mov x1, #256
    mov x3, sp
    mov w4, #1
    bl _gui_fmt
    add x9, sp, #16
    str x9, [sp, #-16]!
    mov x0, x19
    mov x1, x20
    CSTR x2, "\302\247a%s\302\247r"
    CSTR x9, "\302\2475%s\302\247r"
    cmp w22, #1
    csel x2, x9, x2, eq
    bl _snprintf
    add sp, sp, #16
    LEAVE

; ---------------------------------------------------------------- triggers

; ax(x28 AX*): the arguments of an event that has none. Keeps x0-x7 and d0-d7
ax: movi v31.2d, #0
.set I, 0
.rept AX_SIZE/16
    str q31, [x28, #I*16]
    .set I, I+1
.endr
    mov w9, #1
    str x9, [x28, #AX_WHO]
    str x9, [x28, #AX_THIS]
    mov w9, #-1
    str w9, [x28, #AX_STATE]
    str w9, [x28, #AX_DMG]
    ret
; The start of every hook: nothing without a player in a world of our own; x28 = an empty AX
.macro HOOK
    LDV x9, av_pl
    cbz x9, nobody
    ENTER AX_SIZE
    mov x28, sp
    bl ax
.endm
.macro FIRE t
    mov w0, #\t
    bl fire
    LEAVE
.endm
nobody:
    mov w0, #0
    ret

; mark(w0 criterion): a bit for grantall. Leaf
mark:
    LDV x9, av_bits
    lsr w10, w0, #5
    ldr w11, [x9, x10, lsl #2]
    mov w12, #1
    lsl w12, w12, w0
    orr w11, w11, w12
    str w11, [x9, x10, lsl #2]
    ret

; fire(w0 trigger, x28 AX*): grants its criteria whose programs hold. First all are asked, then all are granted, in the order of
; the tree. fire_some(w0, w1 1 = without those that ask for nothing but the biome or dimension)
fire:
    mov w1, #0
fire_some:
    ENTER
    mov w26, w1
    LDV x19, av_row
    ldp w9, w10, [x19, #AH_TRIG]
    add x9, x19, w9, uxtw #2
    add x9, x9, w0, uxtw #2
    ldp w20, w21, [x9]
    add x22, x19, w10, uxtw #2      ; members
    mov w23, #0
1:  cmp w20, w21
    b.hs 3f
    ldr w24, [x22, w20, uxtw #2]
    add w20, w20, #1
    mov w0, w24
    bl open
    cbz w0, 1b
    mov w9, w24
    bl crit
    ldrb w9, [x10, #CR_TRIG+1]
    tst w9, w26
    b.ne 1b
    ldr w9, [x10, #CR_ARG]
    cbz w9, 2f
    add x0, x19, w9, uxtw #2
    mov x1, #-1
    bl eval
    cbz w0, 1b
2:  mov w0, w24
    bl mark
    add w23, w23, #1
    b 1b
3:  mov w0, w23
    cbz w23, 9f
    bl grantall
9:  LEAVE

; grantall(): grants every criterion with a bit, in ascending order, and clears the bits
grantall:
    ENTER
    LDV x19, av_bits
    bl _adv_words
    mov w20, w0
    mov w21, #0
    bl today
    mov w22, w0
1:  cmp w21, w20
    b.hs 9f
    ldr w23, [x19, w21, uxtw #2]
    str wzr, [x19, w21, uxtw #2]
2:  cbz w23, 3f
    rbit w9, w23
    clz w9, w9
    sub w10, w23, #1
    and w23, w23, w10
    add w0, w9, w21, lsl #5
    mov w1, w22
    bl grant
    b 2b
3:  add w21, w21, #1
    b 1b
9:  LEAVE
; _adv_words() -> w0 words of a bit for each criterion. Leaf
_adv_words:
    LDV x9, av_row
    ldr w0, [x9, #AH_NCRIT]
    add w0, w0, #31
    lsr w0, w0, #5
    ret

; _adv_hold(w0 1 = no hook does anything, 0 = again): around the turn of somebody else in this world (serve.s). In pairs, never
; one within another. Changes x9 to x11 and x16 only
.zerofill __DATA,__bss,av_held,16,3
FN _adv_hold
    ADR x9, av_held
    cbz w0, 1f
    LDV x10, av_pl
    LDV w11, av_on
    orr x11, x11, #1<<32            ; av_held+12: somebody else's turn
    stp x10, x11, [x9]
    STV xzr, av_pl
    STV wzr, av_on
    ret
1:  ldp x10, x11, [x9]
    STV x10, av_pl
    STV w11, av_on
    stp xzr, xzr, [x9]
    ret

; _adv_player(w0 TR_*): what asks for nothing but the player: slept_in_bed, started_riding, hero_of_the_village, avoid_vibration
FN _adv_player
    HOOK
    bl fire
    LEAVE
; _adv_item(w0 TR_*, SK*): consume_item, used_totem, shot_crossbow, using_item, filled_bucket, enchanted_item, brewed_potion, and
; fishing_rod_hooked for each item that was caught. The stack as it was before the event took from it
FN _adv_item
    HOOK
    str x1, [x28, #AX_ITEM]
    bl fire
    LEAVE
; _adv_durability(SK*, w1 the damage it is about to get): item_durability_changed. num = what is left
FN _adv_durability
    HOOK
    str x0, [x28, #AX_ITEM]
    mov w19, w1
    bl _item_maxdmg
    sub w0, w0, w19
    scvtf d0, w0
    str d0, [x28, #AX_NUM]
    FIRE TR_ITEM_DURABILITY_CHANGED
; _adv_entity(w0 TR_*, EN*): tame_animal, summoned_entity, cured_zombie_villager (the villager)
FN _adv_entity
    HOOK
    str x1, [x28, #AX_WHO+8]
    bl fire
    LEAVE
; _adv_item_entity(w0 TR_*, SK*, EN* or 1): villager_trade, player_interacted_with_entity, thrown_item_picked_up_by_*,
; player_sheared_equipment, fishing_rod_hooked with an entity on the hook
FN _adv_item_entity
    HOOK
    str x1, [x28, #AX_ITEM]
    str x2, [x28, #AX_WHO+8]
    bl fire
    LEAVE
; _adv_num(w0 TR_*, w1 n): construct_beacon (levels), spear_mobs (how many)
FN _adv_num
    HOOK
    scvtf d0, w1
    str d0, [x28, #AX_NUM]
    bl fire
    LEAVE
; _adv_target(EN* projectile, w1 strength): target_hit
FN _adv_target
    HOOK
    str x0, [x28, #AX_WHO+8]
    scvtf d0, w1
    str d0, [x28, #AX_NUM]
    FIRE TR_TARGET_HIT
; _adv_block(w0 TR_*, w1 x, w2 y, w3 z, SK*): placed_block, item_used_on_block, allay_drop_item_on_block. The block as it is then
FN _adv_block
    HOOK
    stp w1, w2, [x28, #AX_POS]
    str w3, [x28, #AX_POS+8]
    str x4, [x28, #AX_ITEM]
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    stp d0, d1, [x28, #AX_AT]
    str d2, [x28, #AX_AT+16]
    bl fire
    LEAVE
; _adv_block_was(w0 TR_*, w1 x, w2 y, w3 z, SK*, w5 the state there before): the same, for a click that changed the block. Vanilla's
; axes and honeycombs tell of it first and every click tells of it afterwards, so both states are asked about
FN _adv_block_was
    LDV x9, av_pl
    cbz x9, nobody
    ENTER 32
    stp w0, w1, [sp]
    stp w2, w3, [sp, #8]
    str x4, [sp, #16]
    ADR x19, av_was
    stp w1, w2, [x19]
    stp w3, w5, [x19, #8]
    bl _adv_block
    mov w9, #-1
    str w9, [x19, #12]
    ldp w0, w1, [sp]
    ldp w2, w3, [sp, #8]
    ldr x4, [sp, #16]
    bl _adv_block
    LEAVE
; _adv_state(w0 TR_*, w1 state): enter_block; slide_down_block, that one only while the game time is a multiple of 20
FN _adv_state
    HOOK
    str w1, [x28, #AX_STATE]
    bl fire
    LEAVE
; _adv_bees(w0 state of the nest, SK* tool, w2 bees inside): bee_nest_destroyed
FN _adv_bees
    HOOK
    str w0, [x28, #AX_STATE]
    str x1, [x28, #AX_ITEM]
    scvtf d0, w2
    str d0, [x28, #AX_NUM]
    FIRE TR_BEE_NEST_DESTROYED
; _adv_shot(EN* or 0): this projectile deals the damage until it is called with 0. Entities are told only who shot, so _adv_hurt and
; _adv_killed ask here what it was that hit. Changes no register but x9
.zerofill __DATA,__bss,av_shot,8,3
FN _adv_shot
    ADR x9, av_shot
    str x0, [x9]
    ret
; _adv_killed(w0 TR_*, EN* who, w2 damage type or -1, EN* direct): player_killed_entity, kill_mob_near_sculk_catalyst (the victim),
; entity_killed_player (the killer). direct = the arrow, 1 = the player's own hand, 0 nothing
FN _adv_killed
    HOOK
    LDV x9, av_shot
    cmp x3, #1
    ccmp x9, #0, #4, eq
    csel x3, x9, x3, ne
    str x1, [x28, #AX_WHO+8]
    str w2, [x28, #AX_DMG]
    str x3, [x28, #AX_WHO+32]
    bl fire
    LEAVE
; _adv_hurt(EN* victim, w1 damage type, EN* direct, s0 amount): player_hurt_entity. The amount before armour. direct = 1, or
; something without a life of its own that belongs to the player (an arrow, not a wolf); anything else was not the player
FN _adv_hurt
    LDV x9, av_shot
    cmp x2, #1
    ccmp x9, #0, #4, eq
    csel x2, x9, x2, ne
    cmp x2, #1
    b.lo nobody
    b.eq 1f
    ldr w9, [x2, #EN_OWNER]
    MOV32 w10, PLAYER_ID
    cmp w9, w10
    b.ne nobody
    ldr s1, [x2, #EN_MAXHP]
    fcmp s1, #0.0
    b.gt nobody
1:  HOOK
    str x0, [x28, #AX_WHO+8]
    str w1, [x28, #AX_DMG]
    str x2, [x28, #AX_WHO+32]
    fcvt d0, s0
    str d0, [x28, #AX_NUM]
    FIRE TR_PLAYER_HURT_ENTITY
; _adv_hurt_me(w0 damage type, EN* direct, s0 amount, w2 1 = a shield blocked it): entity_hurt_player
FN _adv_hurt_me
    HOOK
    str w0, [x28, #AX_DMG]
    str x1, [x28, #AX_WHO+32]
    str x1, [x28, #AX_WHO+8]
    str w2, [x28, #AX_BLOCKED]
    fcvt d0, s0
    str d0, [x28, #AX_NUM]
    FIRE TR_ENTITY_HURT_PLAYER
; _adv_arrow(EN *victims[], w1 n, SK* weapon): killed_by_arrow. num = how many types they are of
FN _adv_arrow
    HOOK
    str x0, [x28, #AX_LIST]
    str w1, [x28, #AX_NLIST]
    str x2, [x28, #AX_ITEM]
    mov w9, #0                      ; those with none of their type before them
    mov w10, #0
1:  cmp w10, w1
    b.hs 4f
    ldr x11, [x0, w10, uxtw #3]
    ldr w11, [x11, #EN_TYPE]
    mov w12, #0
2:  cmp w12, w10
    b.hs 3f
    ldr x13, [x0, w12, uxtw #3]
    ldr w13, [x13, #EN_TYPE]
    add w12, w12, #1
    cmp w13, w11
    b.ne 2b
    sub w9, w9, #1
3:  add w9, w9, #1
    add w10, w10, #1
    b 1b
4:  scvtf d0, w9
    str d0, [x28, #AX_NUM]
    FIRE TR_KILLED_BY_ARROW
; _adv_bolt(EN* bolt, w1 blocks it set on fire, EN *bystanders[], w3 n): lightning_strike
FN _adv_bolt
    HOOK
    str x0, [x28, #AX_WHO+8]
    scvtf d0, w1
    str d0, [x28, #AX_NUM]
    str x2, [x28, #AX_LIST]
    str w3, [x28, #AX_NLIST]
    FIRE TR_LIGHTNING_STRIKE
; _adv_channeled(EN *victims[], w1 n): channeled_lightning
FN _adv_channeled
    HOOK
    str x0, [x28, #AX_LIST]
    str w1, [x28, #AX_NLIST]
    FIRE TR_CHANNELED_LIGHTNING
; _adv_bred(EN* parent, EN* partner, EN* child or 0): bred_animals
FN _adv_bred
    HOOK
    stp x0, x1, [x28, #AX_WHO+8]
    str x2, [x28, #AX_WHO+24]
    FIRE TR_BRED_ANIMALS
; _adv_crafted(w0 TR_*, w1 recipe, SK ingredients[], w3 n): recipe_crafted, crafter_recipe_crafted
FN _adv_crafted
    HOOK
    str w1, [x28, #AX_RECIPE]
    str x2, [x28, #AX_ITEMS]
    str w3, [x28, #AX_NITEMS]
    bl fire
    LEAVE
; _adv_loot(w0 loot table): player_generates_container_loot
FN _adv_loot
    HOOK
    str w0, [x28, #AX_LOOT]
    FIRE TR_PLAYER_GENERATES_CONTAINER_LOOT
; _adv_dimension(w0 from, w1 to, const f64 pos[3]): changed_dimension, LVL_DIM numbers. pos = where the player left. A respawn
; from the End passes 0 for it: that leaves the place where the Nether was entered
FN _adv_dimension
    HOOK
    mov w19, w0
    mov w20, w1
    mov x21, x2
    str w1, [x28, #AX_DIM]
    mov w0, #TR_CHANGED_DIMENSION
    bl fire
    cbz x21, 9f
    LDV w9, av_marks
    cmp w19, #0
    ccmp w20, #1, #0, eq
    b.eq 1f
    cmp w19, #1
    ccmp w20, #0, #0, eq
    b.eq 9f
    and w9, w9, #~MA_NETHER
    b 2f
1:  ldp q0, q1, [x21]
    ADR x10, av_nether
    str q0, [x10]
    str d1, [x10, #16]
    orr w9, w9, #MA_NETHER
2:  STV w9, av_marks
9:  LEAVE
; _adv_effects_by(EN* or 0): the player's effects just changed, and this entity gave them: effects_changed. Without this call the tick
; sees the change, with nobody behind it
FN _adv_effects_by
    HOOK
    str x0, [x28, #AX_WHO+8]
    bl effects
    FIRE TR_EFFECTS_CHANGED
; _adv_blast(const f64 impact[3], EN* cause or 0): an explosion pushed the player
FN _adv_blast
    LDV w9, av_held+12
    cbnz w9, nobody                 ; it pushed a guest
    ADR x9, av_blast
    ldp d0, d1, [x0]
    ldr d2, [x0, #16]
    stp d0, d1, [x9]
    str d2, [x9, #16]
    LDV w10, av_marks
    orr w10, w10, #MA_BLAST
    and w10, w10, #~MA_CAUSE
    cbz x1, 1f
    orr w10, w10, #MA_CAUSE
    ADR x9, av_cause                ; it is gone before the fall
    ldp q0, q1, [x1]
    stp q0, q1, [x9]
    ldp q0, q1, [x1, #EN_POS]
    stp q0, q1, [x9, #EN_POS]
    ldr x11, [x1, #EN_LEVEL]
    str x11, [x9, #EN_LEVEL]
1:  STV w10, av_marks
    ret

; effects() -> w0 1 when the player's effects are not what they were, but for the time that passed; keeps them
effects:
    LDV x9, av_vt
    ldr w10, [x9, #VT_NEFF]
    add x9, x9, #VT_EFF
    LDV w11, av_neff
    STV w10, av_neff
    cmp w10, w11
    cset w0, ne
    ADR x11, av_effects
1:  cbz w10, 2f
    sub w10, w10, #1
    ldp w12, w13, [x9]
    ldp w14, w15, [x9, #8]
    add x9, x9, #EI_SIZE
    ldp w3, w4, [x11]
    ldp w5, w6, [x11, #8]
    cmp w5, #0
    csinc w7, w5, wzr, lt           ; an endless one stays
    sub w16, w5, #1
    csel w7, w5, w16, lt
    cmp w12, w3
    ccmp w13, w4, #0, eq
    ccmp w15, w6, #0, eq
    ccmp w14, w7, #0, eq
    csinc w0, w0, wzr, eq
    stp w12, w13, [x11]
    stp w14, w15, [x11, #8]
    add x11, x11, #EI_SIZE
    b 1b
2:  ret

; ---------------------------------------------------------------- each tick

; _adv_tick(PL*, LVL*, IV*, VT*) -> w0 1, or 0 when there are no advancements to teach the recipes: after the player's tick
FN _adv_tick
    LDV x9, av_row
    LDV w10, av_on
    cmp x9, #0
    ccmp w10, #0, #4, ne
    b.eq nobody
    STV x0, av_pl
    STV x1, av_lvl
    STV x2, av_iv
    STV x3, av_vt
    ENTER AX_SIZE
    mov x28, sp
    mov x19, x0
    mov x20, x1
    mov x21, x3
    LDV w22, av_ticks
    add w9, w22, #1
    STV w9, av_ticks
    bl inventory
    bl ax
    mov w0, #TR_TICK
    bl fire
    ldr w9, [x19, #PL_FLAGS]
    tst w9, #PF_INWATER
    b.eq 1f
    bl inside
1:  bl levitation
    bl marks
    mov w9, #20
    udiv w10, w22, w9
    msub w10, w10, w9, w22
    cbnz w10, 9f
    ; location. Most of its criteria name a biome: those wait until that is another one
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    bl biome
    ldr w1, [x20, #LVL_DIM]
    LDV w2, av_grants
    ADR x9, av_where
    ldp w3, w4, [x9]
    ldp w5, w6, [x9, #8]
    mov w7, #1                      ; asked before
    stp w0, w1, [x9]
    stp w2, w7, [x9, #8]
    cmp w0, w3
    ccmp w1, w4, #0, eq
    ccmp w2, w5, #0, eq
    ccmp w7, w6, #0, eq
    cset w1, eq
    bl ax
    mov w0, #TR_LOCATION
    bl fire_some
9:  mov w0, #1
    LEAVE

; inside(x19 PL*, x28 AX*): enter_block for the blocks the player's box, less 1e-5, reaches into. Only asked in water: nothing
; else has criteria but the End gateway, and whoever sends the player through one tells of it
inside:
    ENTER 16
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    MOV64 x9, 0x3fd3330941c8216c        ; 0.3 less 1e-5
    fmov d3, x9
    MOV64 x9, 0x3ee4f8b588e368f1        ; 1e-5
    fmov d4, x9
    ldr w9, [x19, #PL_FLAGS]
    MOV64 x10, 0x3ffcccccc0000000       ; 1.8f
    MOV64 x11, 0x3fe3333340000000       ; 0.6f, swimming, crawling or gliding
    tst w9, #PF_SNEAK
    MOV64 x12, 0x3ff8000000000000       ; 1.5
    csel x10, x12, x10, ne
    tst w9, #PF_LOW
    csel x10, x11, x10, ne
    fmov d5, x10
    fsub d6, d0, d3
    fadd d7, d0, d3
    fcvtms w20, d6
    fcvtms w21, d7
    fsub d6, d2, d3
    fadd d7, d2, d3
    fcvtms w22, d6
    fcvtms w23, d7
    fadd d6, d1, d4
    fadd d7, d1, d5
    fsub d7, d7, d4
    fcvtms w24, d6
    fcvtms w25, d7
    mov w27, #-1                        ; the last one told of
1:  mov w26, w22
2:  str w20, [sp]
3:  mov w0, w20
    mov w1, w24
    mov w2, w26
    bl _world_get_block
    cbz w0, 4f
    cmp w0, w27
    b.eq 4f
    mov w27, w0
    str w0, [x28, #AX_STATE]
    mov w0, #TR_ENTER_BLOCK
    bl fire
4:  add w20, w20, #1
    cmp w20, w21
    b.le 3b
    ldr w20, [sp]
    add w26, w26, #1
    cmp w26, w23
    b.le 2b
    add w24, w24, #1
    cmp w24, w25
    b.le 1b
    bl ax
    LEAVE

; levitation(x19 PL*, x21 VT*, w22 ticks, x28 AX*): each tick while the effect lasts, from where it began
levitation:
    ENTER
    ldr w9, [x21, #VT_NEFF]
    add x10, x21, #VT_EFF
    LDV w11, av_levit
1:  cbz w9, 5f
    sub w9, w9, #1
    ldr w12, [x10], #EI_SIZE
    cmp w12, w11
    b.ne 1b
    LDV w9, av_marks
    ADR x10, av_lift
    tst w9, #MA_LIFT
    b.ne 2f
    orr w9, w9, #MA_LIFT
    STV w9, av_marks
    ldp q0, q1, [x19, #PL_POS]
    str q0, [x10]
    str d1, [x10, #16]
    STV w22, av_since
2:  bl ax
    ldp q0, q1, [x10]
    str q0, [x28, #AX_START]
    str d1, [x28, #AX_START+16]
    LDV w9, av_since
    sub w9, w22, w9
    scvtf d0, w9
    str d0, [x28, #AX_NUM]
    mov w0, #TR_LEVITATION
    bl fire
    LEAVE
5:  LDV w9, av_marks
    and w9, w9, #~MA_LIFT
    STV w9, av_marks
    LEAVE

; since(w0 TR_*, const f64 start[3], x28 AX*): DistanceTrigger
since:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl ax
    ldp d0, d1, [x1]
    ldr d2, [x1, #16]
    stp d0, d1, [x28, #AX_START]
    str d2, [x28, #AX_START+16]
    ldp x29, x30, [sp], #16
    b fire

; marks(x19 PL*, x20 LVL*, x21 VT*, x28 AX*): Game.tick_marks
marks:
    ENTER
    LDV w23, av_marks
    bl _vit_fall
    fcmp d0, #0.0
    b.le 3f
    tbnz w23, #0, 4f
    orr w23, w23, #MA_FALL
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    ADR x9, av_fall
    stp d0, d1, [x9]
    str d2, [x9, #16]
    ; the last blast is spent by the fall, and counts only from above where it hit
    tst w23, #MA_BLAST
    b.eq 4f
    and w24, w23, #MA_CAUSE
    and w23, w23, #~(MA_BLAST | MA_CAUSE)
    STV w23, av_marks
    ADR x1, av_blast
    ldr d3, [x1, #8]
    fcmp d3, d1
    b.gt 4f
    bl ax
    ldp d0, d1, [x1]
    ldr d2, [x1, #16]
    stp d0, d1, [x28, #AX_START]
    str d2, [x28, #AX_START+16]
    ADR x9, av_cause
    cmp w24, #0
    csel x9, x9, xzr, ne
    str x9, [x28, #AX_WHO+8]
    mov w0, #TR_FALL_AFTER_EXPLOSION
    bl fire
    b 4f
3:  tbz w23, #0, 4f                 ; landed, climbing or in water
    and w23, w23, #~MA_FALL
    ldr s0, [x21, #VT_HEALTH]
    fcmp s0, #0.0
    b.le 4f
    mov w0, #TR_FALL_FROM_HEIGHT
    ADR x1, av_fall
    bl since
4:  mov x0, #1
    bl vehicle
    mov w9, #0
    cbz x0, 5f
    ldr w9, [x0, #EN_FLAGS]
5:  tst w9, #EF2_INLAVA
    b.ne 6f
    and w23, w23, #~MA_LAVA
    b 8f
6:  ADR x1, av_lava
    tst w23, #MA_LAVA
    b.ne 7f
    orr w23, w23, #MA_LAVA
    ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    stp d0, d1, [x1]
    str d2, [x1, #16]
    b 8f
7:  mov w0, #TR_RIDE_ENTITY_IN_LAVA
    bl since
8:  tst w23, #MA_NETHER
    b.eq 9f
    ldr w9, [x20, #LVL_DIM]
    cbnz w9, 9f
    and w23, w23, #~MA_NETHER
    mov w0, #TR_NETHER_TRAVEL
    ADR x1, av_nether
    bl since
9:  STV w23, av_marks
    bl effects
    cbz w0, 10f
    bl ax
    mov w0, #TR_EFFECTS_CHANGED
    bl fire
10: LEAVE

; inventory(x28 AX*): inventory_changed for the slots that are not what they were: Game.check_inventory_trigger
inventory:
    ENTER IV_N+7
    ; [sp] u8[IV_N] the slots that changed
    LDV x19, av_iv
    LDV w9, _sv_open
    ADR x10, _sv_menu
    ldr w11, [x10, #MN_KIND]
    ldr w20, [x10, #MN_ID]          ; the menu that is open, 0 = none: 1 to 100. The player's own is always there
    cmp w9, #0
    ccmp w11, #MK_INVENTORY, #4, ne
    csel w20, w20, wzr, ne
    LDV w21, av_open
    STV w20, av_open
    cmp w20, w21
    cset w23, ne                    ; a new one: everything in the main slots counts
    cmp w20, #0
    csel w23, w23, wzr, ne
    ADR x24, av_seen
    mov w25, #0
    mov w26, #0
1:  add x9, x19, x25, lsl #5
    cbz w20, 11f
    cmp w25, #36
    b.hs 3f                         ; armour and the other hand only without a menu
11:
    ldp w0, w1, [x9, #SK_ITEM]
    ldr w2, [x9, #SK_DAMAGE]
    ldr x3, [x9, #SK_COMP]
    cbz x3, 2f
    ldr x3, [x3, #CM_HASH]
2:  cmp w1, #0
    csel w0, w0, wzr, gt
    cmp w0, #0
    csel w1, w1, wzr, ne
    csel w2, w2, wzr, ne
    csel x3, x3, xzr, ne
    orr x1, x1, x2, lsl #8          ; a count is at most 99
    orr x0, x0, x1, lsl #32
    ldp x4, x5, [x24]
    stp x0, x3, [x24]
    cmp x0, x4
    ccmp x3, x5, #0, eq
    b.ne 4f
    cbz w23, 3f
    cmp w25, #36
    ccmp w0, #0, #4, lo
    b.ne 4f
3:  strb wzr, [sp, x25]
    b 5f
4:  mov w9, #1
    strb w9, [sp, x25]
    add w26, w26, #1
5:  add x24, x24, #16
    add w25, w25, #1
    cmp w25, #IV_N
    b.lo 1b
    cbz w26, 9f
    ; the criteria the items could pass, then those that take any item
    bl ax
    LDV x20, av_row
    ldr w21, [x20, #AH_NITEM]
    ldp w22, w23, [x20, #AH_ITEM]
    add x22, x20, w22, uxtw #2
    add x23, x20, w23, uxtw #2
    mov w25, #0
    mov w26, #0                     ; slots in use
6:  cmp w25, #IV_N
    b.hi 69f
    mov w0, w21
    b.eq 61f
    add x9, x19, x25, lsl #5
    ldp w0, w10, [x9, #SK_ITEM]
    cmp w10, #0
    ccmp w0, #0, #4, gt
    b.eq 68f
    add w26, w26, #1
    cmp w0, w21
    b.hs 68f
61: add x9, x22, w0, uxtw #2
    ldp w24, w27, [x9]
62: cmp w24, w27
    b.hs 68f
    ldr w0, [x23, w24, uxtw #2]
    bl mark
    add w24, w24, #1
    b 62b
68: add w25, w25, #1
    b 6b
69: scvtf d0, w26
    str d0, [x28, #AX_NUM]
    bl _adv_words
    mov w21, w0
    LDV x22, av_bits
    mov w23, #0                     ; word
    mov w27, #0                     ; hits
7:  cmp w23, w21
    b.hs 8f
    ldr w24, [x22, w23, uxtw #2]
71: cbz w24, 78f
    rbit w9, w24
    clz w25, w9
    sub w9, w24, #1
    and w24, w24, w9
    add w0, w25, w23, lsl #5
    mov w26, w0
    bl open
    cbz w0, 74f
    mov w9, w26
    bl crit
    ldr w26, [x10, #CR_ARG]
    cbz w26, 73f
    add x26, x20, w26, uxtw #2
    mov x20, #0
72: ldrb w9, [sp, x20]
    cbz w9, 721f
    add x9, x19, x20, lsl #5
    str x9, [x28, #AX_ITEM]
    mov x0, x26
    mov x1, #-1
    bl eval
    cbnz w0, 73f
721:
    add x20, x20, #1
    cmp x20, #IV_N
    b.lo 72b
    LDV x20, av_row
74: mov w9, #1
    lsl w9, w9, w25
    ldr w10, [x22, w23, uxtw #2]
    bic w10, w10, w9
    str w10, [x22, w23, uxtw #2]
    b 71b
73: LDV x20, av_row
    add w27, w27, #1
    b 71b
78: add w23, w23, #1
    b 7b
8:  cbz w27, 9f
    bl grantall
9:  LEAVE

; ---------------------------------------------------------------- the file

; path(out[1024], w1 0 = the player's file, 1 = the folder) -> w0 length or -1
path:
    ENTER 128
    mov x19, x0
    CSTR x3, "players/advancements"
    cbnz w1, 3f
    bl _save_owner_ids
    mov x20, x0
    add x21, sp, #64
    CSTR x1, "players/advancements/"
    mov x0, x21
    bl _strcpy
    add x9, x21, #21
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

; kind(path, w1 1 = follow a link) -> w0 1 a file, 0 nothing there, -1 something else or an error. fs::symlink_metadata
kind:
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


; _adv_open(cstr the player's name) -> w0 1 when a file was read: the progress in a world of our own, after _adv_nbt_read or
; before it. As _stat_open; a file that cannot be read stays as it is, and nothing is saved then
FN _adv_open
    ENTER F_SIZE
    mov x26, x0
    LDV w9, av_on                       ; marks read from the player's data since the last world was left stay
    LDV w27, av_marks
    cmp w9, #0
    csel w27, w27, wzr, eq
    bl _adv_close
    STV w27, av_marks
    LDV x9, av_row
    cbz x9, 9f
    mov w10, #1
    STV w10, av_on
    STV w10, av_nosave                  ; until it is known that nothing gets lost
    add x0, sp, #F_P
    mov w1, #0
    bl path
    tbnz w0, #31, 9f
    add x0, sp, #F_P
    mov w1, #0
    bl kind
    cbnz w0, 1f
    add x0, sp, #F_P                    ; an older version named the file after the player
    add x1, sp, #F_Q
    mov x2, x26
    bl old
    tbnz w0, #31, 9f
    cbz w0, 8f
1:  tbnz w0, #31, 9f
    add x0, sp, #F_P
    add x1, sp, #F_T+8
    bl _rt_read_file
    cbz x0, 9f
    STV x0, av_text
    mov x19, x0
    ldr x20, [sp, #F_T+8]
    mov x1, x20
    bl _json_valid
    cbz w0, 3f
    CSTR x2, ""
    mov x0, x19
    mov x1, x20
    add x3, sp, #F_T+16
    bl _json_find
    ldr w9, [sp, #F_T+16+JV_TYPE]
    cmp w9, #'o'
    ccmp w0, #1, #0, eq
    b.ne 3f
    ldr x0, [sp, #F_T+16+JV_PTR]
    bl read
    STV wzr, av_nosave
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
8:  STV wzr, av_nosave
9:  mov w0, #0
    LEAVE

; old(path of the player's file, char q[1024], cstr name) -> w0 1 when advancements/<name>.json was moved there, 0 without one, -1 when it
; could not be moved. Only a name of [-._a-z0-9] was ever a file (FileUtil.isValidPathSegment)
old:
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
    CSTR x2, "players/advancements/%s.json"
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
    bl kind
    cmp w0, #1
    b.ne 2b
    mov x0, x20
    mov x1, x19
    bl _fs_rename
    cmp w0, #0
    csetm w0, ne
    csinc w0, w0, wzr, ne
    LEAVE


; _adv_close(): the world is left. Nothing is obtained, and no hook does anything until the next _adv_open
FN _adv_close
    ENTER
    STV wzr, _adv_queued
    STV xzr, av_shot
    LDV w9, _adv_world
    add w9, w9, #1
    STV w9, _adv_world
    STV wzr, av_on
    STV wzr, av_nosave
    STV wzr, av_nunk
    STV wzr, av_ndates
    STV wzr, av_marks
    STV wzr, av_ticks
    STV wzr, av_open
    STV wzr, av_neff
    STV xzr, av_pl
    STV xzr, av_lvl
    STV xzr, av_iv
    STV xzr, av_vt
    ADR x9, av_where
    stp xzr, xzr, [x9]
    ADR x0, av_seen
    mov x1, #16*IV_N
    bl _bzero
    LDV x0, av_text
    bl _rt_free
    STV xzr, av_text
    LDV x19, av_row
    cbz x19, 9f
    ldr w1, [x19, #AH_NCRIT]
    ubfiz x1, x1, #2, #32
    LDV x0, av_when
    bl _bzero
    ldr w1, [x19, #AH_NADV]
    LDV x0, av_done
    bl _bzero
9:  LEAVE

; ---- reading. The text is valid JSON, so a value always ends before it does. x19 = where it is

; ws: past white space. Leaf, clobbers w9
ws:
1:  ldrb w9, [x19]
    cmp w9, #' '
    b.hi 2f
    add x19, x19, #1
    b 1b
2:  ret
; string: x19 at a quote -> x0 text, x1 length, x19 behind the other quote. Leaf
string:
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
; value: past the value at x19
value:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov w10, #0                         ; open brackets
    str w10, [sp, #16]
1:  ldrb w9, [x19]
    cmp w9, #'"'
    b.ne 2f
    bl string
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


; same(x0 text, x1 length, x2 cstr) -> w0 1. Leaf
same_text:
1:  ldrb w9, [x2], #1
    cbz x1, 2f
    sub x1, x1, #1
    ldrb w10, [x0], #1
    cmp w9, w10
    b.eq 1b
    mov w0, #0
    ret
2:  cmp w9, #0
    cset w0, eq
    ret

; read(x0 at the { of the file): Progress::from_json
read:
    ENTER
    add x19, x0, #1
1:  bl ws                               ; an advancement
    cmp w9, #'}'
    b.eq 9f
    cmp w9, #','
    b.ne 2f
    add x19, x19, #1
    b 1b
2:  bl string
    mov x21, x0
    mov x22, x1
    bl ws
    add x19, x19, #1                    ; the colon
    bl ws
    cmp w9, #'{'
    b.eq 3f
    bl value                            ; DataVersion, or what is no object
    b 1b
3:  mov x0, x21
    mov x1, x22
    bl find
    mov w23, w0
    add x19, x19, #1
4:  bl ws                               ; "criteria", "done"
    cmp w9, #'}'
    b.ne 41f
    add x19, x19, #1
    b 1b
41: cmp w9, #','
    b.ne 42f
    add x19, x19, #1
    b 4b
42: bl string
    CSTR x2, "criteria"
    bl same_text
    mov w27, w0
    bl ws
    add x19, x19, #1
    bl ws
    cmp w9, #'{'
    ccmp w27, #1, #0, eq
    b.eq 43f
    bl value
    b 4b
43: add x19, x19, #1
5:  bl ws                               ; a criterion and its date
    cmp w9, #'}'
    b.ne 51f
    add x19, x19, #1
    b 4b
51: cmp w9, #','
    b.ne 52f
    add x19, x19, #1
    b 5b
52: bl string
    mov x24, x0
    mov x25, x1
    bl ws
    add x19, x19, #1
    bl ws
    cmp w9, #'"'
    b.ne 53f
    bl string
    mov x26, x0
    b 54f
53: bl value                            ; no text counts as an empty one: the quote behind the name ends it
    add x26, x24, x25
54: tbnz w23, #31, 6f
    mov w0, w23
    mov x1, x24
    mov x2, x25
    bl criterion
    tbnz w0, #31, 6f
    LDV x9, av_text
    sub x9, x26, x9
    add w9, w9, #1
    LDV x10, av_when
    str w9, [x10, w0, uxtw #2]
    b 5b
6:  bl unknown
    b 5b
9:  bl _adv_count
    mov w20, w0
1:  cbz w20, 2f
    sub w20, w20, #1
    mov w0, w20
    bl settle
    b 1b
2:  LEAVE

; unknown(x21/x22 id, x24/x25 criterion, x26 date, w23 advancement or -1): of another version, a data pack or a mod. It is written
; back. The last of two counts
unknown:
    ENTER
    LDV x19, av_unk
    LDV w20, av_nunk
1:  cbz w20, 2f
    sub w20, w20, #1
    ldp x0, x9, [x19, #AE_ID]
    ldp x27, x10, [x19, #AE_KEY]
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
11: add x19, x19, #AE_SIZE
    b 1b
2:  LDV w20, av_nunk
    LDV w9, av_cunk
    cmp w20, w9
    b.lo 3f
    add w9, w9, w9
    add w9, w9, #16
    STV w9, av_cunk
    mov w10, #AE_SIZE
    umull x1, w9, w10
    LDV x0, av_unk
    bl _realloc
    cbz x0, oom
    STV x0, av_unk
3:  LDV x19, av_unk
    mov w10, #AE_SIZE
    umaddl x19, w20, w10, x19
    stp x21, x22, [x19, #AE_ID]
    stp x24, x25, [x19, #AE_KEY]
    sxtw x9, w23
    str x9, [x19, #AE_ADV]
    add w20, w20, #1
    STV w20, av_nunk
4:  str x26, [x19, #AE_DATE]
    LEAVE

; ---- writing

; order(const AE*, const AE*): by id, then by criterion, byte by byte: serde_json's map
order:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    ldp x0, x2, [x0, #AE_ID]
    ldp x1, x3, [x1, #AE_ID]
    bl 1f
    cbnz w0, 9f
    ldp x0, x1, [sp, #16]
    ldp x0, x2, [x0, #AE_KEY]
    ldp x1, x3, [x1, #AE_KEY]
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

; put(x19 where, x0 text, x1 length), puts(x19, cstr)
puts:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _strlen
    mov x1, x0
    ldr x0, [sp, #16]
    b 1f
put:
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
    bl puts
.endm


; _adv_json(u64 *length) -> malloc'd text: Progress::to_json as to_string_pretty writes it
FN _adv_json
    ENTER 32
    mov x28, x0
    LDV x20, av_row
    LDV w9, av_nunk
    ldr w10, [x20, #AH_NCRIT]
    add w0, w9, w10
    add w0, w0, #1
    mov w9, #AE_SIZE
    umull x0, w0, w9
    bl _rt_alloc                        ; pages nobody writes to cost nothing
    mov x21, x0
    CSTR x9, "DataVersion"              ; among the ids, where its name belongs
    mov x10, #11
    stp x9, x10, [x21, #AE_ID]
    stp x9, xzr, [x21, #AE_KEY]
    stp x9, xzr, [x21, #AE_DATE]
    mov w22, #1                         ; entries
    mov w25, #0
    LDV x26, av_when
1:  ldr w9, [x20, #AH_NCRIT]
    cmp w25, w9
    b.hs 4f
    ldr w9, [x26, w25, uxtw #2]
    cbz w9, 3f
    mov w10, #AE_SIZE
    umaddl x27, w22, w10, x21
    add w22, w22, #1
    mov w0, w25
    bl _adv_has
    str x0, [x27, #AE_DATE]
    mov w9, w25
    bl crit
    mov x23, x10
    ldr w0, [x23, #CR_NAME]
    bl _pack_str
    str x0, [x27, #AE_KEY]
    bl _strlen
    str x0, [x27, #AE_KEYLEN]
    ldrsw x0, [x23, #CR_ADV]
    str x0, [x27, #AE_ADV]
    bl _adv_rec
    ldr w0, [x0, #AD_NAME]
    bl _pack_str
    str x0, [x27, #AE_ID]
    bl _strlen
    str x0, [x27, #AE_IDLEN]
3:  add w25, w25, #1
    b 1b
4:  LDV w2, av_nunk
    mov w10, #AE_SIZE
    umaddl x0, w22, w10, x21
    add w22, w22, w2
    umull x2, w2, w10
    LDV x1, av_unk
    cbz x2, 5f
    bl _memcpy
5:  mov x0, x21
    mov w1, w22
    mov x2, #AE_SIZE
    adr x3, order
    bl _qsort
    mov x23, #64                        ; bytes the text needs at most
    mov w25, w22
    mov x26, x21
6:  cbz w25, 7f
    sub w25, w25, #1
    ldr x0, [x26, #AE_DATE]
    bl date
    ldr x9, [x26, #AE_IDLEN]
    ldr x10, [x26, #AE_KEYLEN]
    add x23, x23, x0
    add x23, x23, x9
    add x23, x23, x10
    add x23, x23, #128                  ; quotes, colons, brackets, spaces, "criteria" and "done"
    add x26, x26, #AE_SIZE
    b 6b
7:  mov x0, x23
    bl _rt_alloc
    mov x24, x0
    mov x19, x0
    PUTS "{"
    mov x20, #0                         ; the entry before
    mov x25, x21
8:  cbz w22, 87f
    cbz x20, 82f
    ldp x0, x2, [x25, #AE_ID]
    ldp x1, x3, [x20, #AE_ID]
    cmp x2, x3
    b.ne 81f
    bl _memcmp
    cbnz w0, 81f
    PUTS ","
    b 83f
81: mov x26, x20
    bl finish
    PUTS ","
82: PUTS "\n  \""
    ldp x0, x1, [x25, #AE_ID]
    bl put
    ldr x9, [x25, #AE_KEYLEN]
    cbnz x9, 821f
    ldr x9, [x25, #AE_KEY]
    ldr x10, [x25, #AE_ID]
    cmp x9, x10
    b.ne 821f
    mov w9, #DATA_VERSION
    str x9, [sp]
    mov x0, x19
    mov x1, #32
    CSTR x2, "\": %d"
    bl _snprintf
    add x19, x19, w0, uxtw
    b 84f
821:
    PUTS "\": {\n    \"criteria\": {"
83: PUTS "\n      \""
    ldp x0, x1, [x25, #AE_KEY]
    bl put
    PUTS "\": \""
    ldr x0, [x25, #AE_DATE]
    bl date
    mov x1, x0
    ldr x0, [x25, #AE_DATE]
    bl put
    PUTS "\""
84: mov x20, x25
    add x25, x25, #AE_SIZE
    sub w22, w22, #1
    b 8b
87: mov x26, x20
    bl finish
    PUTS "\n}"
    mov x0, x21
    bl _rt_free
    sub x9, x19, x24
    str x9, [x28]
    mov x0, x24
    LEAVE
; finish(x26 the last entry of an advancement, x19 where): what stands behind its criteria
finish:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldp x9, x10, [x26, #AE_KEY]
    ldr x11, [x26, #AE_ID]
    cmp x10, #0
    ccmp x9, x11, #0, eq
    b.eq 9f                             ; DataVersion
    PUTS "\n    },\n    \"done\": "
    ldr w0, [x26, #AE_ADV]
    tbnz w0, #31, 1f
    bl _adv_done
    cbz w0, 1f
    PUTS "true"
    b 2f
1:  PUTS "false"
2:  PUTS "\n  }"
9:  ldp x29, x30, [sp], #16
    ret
; date(x0) -> x0 its length: up to a quote that is none of its own. Leaf
date:
    mov x9, x0
1:  ldrb w10, [x9]
    cmp w10, #'"'
    b.eq 3f
    cbz w10, 3f
    cmp w10, #'\\'
    cinc x9, x9, eq
    add x9, x9, #1
    b 1b
3:  sub x0, x9, x0
    ret

; _adv_save() -> w0 0, or -1 when it could not be written: beside _stat_save. Also 0 when there is nothing to save, and for a file that
; could not be read when the world was opened
FN _adv_save
    LDV w9, av_on
    LDV w10, av_nosave
    cmp w9, #0
    ccmp w10, #0, #0, ne
    b.eq 1f
    mov w0, #0
    ret
1:  ENTER 1040
    add x0, sp, #16
    mov w1, #1
    bl path
    tbnz w0, #31, 9f
    add x0, sp, #16
    bl _rt_mkdirs
    add x0, sp, #16
    mov w1, #0
    bl path
    tbnz w0, #31, 9f
    mov x0, sp
    bl _adv_json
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

; ---------------------------------------------------------------- the player's compound

; _adv_nbt_write(NW*): entered_nether_pos and last_explosion_impact_pos into the open player compound, when there are such places
FN _adv_nbt_write
    LDV w9, av_held+12
    cbnz w9, nobody                 ; a guest's compound: these places are the host's
    ENTER
    mov x19, x0
    LDV w20, av_marks
    tst w20, #MA_NETHER
    b.eq 1f
    CSTR x1, "entered_nether_pos"
    ADR x2, av_nether
    bl place
1:  tst w20, #MA_BLAST
    b.eq 2f
    mov x0, x19
    CSTR x1, "last_explosion_impact_pos"
    ADR x2, av_blast
    bl place
2:  LEAVE
; place(NW*, cstr key, const f64[3])
place:
    ENTER 32
    mov x19, x0
    ldp d0, d1, [x2]
    ldr d2, [x2, #16]
    movi d3, #0
    fadd d0, d0, d3                     ; -0 is written as 0
    fadd d1, d1, d3
    fadd d2, d2, d3
    fmov x9, d0
    fmov x10, d1
    fmov x11, d2
    rev x9, x9
    rev x10, x10
    rev x11, x11
    stp x9, x10, [sp]
    str x11, [sp, #16]
    mov w2, #TAG_DOUBLE
    mov w3, #3
    bl _nbtw_list
    mov x0, x19
    mov x1, sp
    mov x2, #24
    bl _nbtw_raw
    LEAVE

; _adv_nbt_read(const NV *player compound), after _adv_open: Marks::restore
FN _adv_nbt_read
    LDV w9, av_held+12
    cbnz w9, nobody
    ENTER
    mov x19, x0
    LDV w20, av_marks
    mov w9, #MA_NETHER | MA_BLAST | MA_CAUSE
    bic w20, w20, w9
    CSTR x1, "entered_nether_pos"
    ADR x2, av_nether
    bl places
    mov w9, #MA_NETHER
    cmp w0, #0
    csel w9, w9, wzr, ne
    orr w20, w20, w9
    mov x0, x19
    CSTR x1, "last_explosion_impact_pos"
    ADR x2, av_blast
    bl places
    mov w9, #MA_BLAST
    cmp w0, #0
    csel w9, w9, wzr, ne
    orr w20, w20, w9
    STV w20, av_marks
    LEAVE
; places(const NV*, cstr key, f64 out[3]) -> w0 1 when the entry is a list of three numbers
places:
    ENTER 2*NV_SIZE+NI_SIZE
    mov x19, x2
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 9f
    ldr w9, [sp, #NV_COUNT]
    cmp w9, #3
    b.ne 9f
    add x0, sp, #2*NV_SIZE
    mov x1, sp
    bl _nbtr_iter
    mov w20, #3
1:  add x0, sp, #2*NV_SIZE
    add x1, sp, #NV_SIZE
    bl _nbtr_next
    sub w9, w0, #1
    cmp w9, #TAG_DOUBLE
    b.hs 9f
    add x0, sp, #NV_SIZE
    bl _nbtr_num
    str d0, [x19], #8
    sub w20, w20, #1
    cbnz w20, 1b
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE
