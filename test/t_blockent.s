; blockent.s over the hand-made pack of stub_recpack.s and a small level of its own (a list of block
; entities and a 16x16x16 box of states; stub_level.s has room for only one block entity).
; Furnace numbers: the table of loaded_totals_survive_until_actual_completion and the fuel tests in
; reference/horizon/crates/horizon-client/src/furnace.rs, the rest worked by hand.
; Run:  tools/t.sh blockent recipe item nbt json rng
; With the player's pack (its block states and items, SKIP without it):
;       ASFLAGS="-Wa,-defsym,REALPACK=1" tools/t.sh blockent recipe item nbt json rng pack
.include "test.inc"
.include "parity.inc"
.ifndef REALPACK
.include "test/stub_recpack.s"
.endif
.set BEF_LIT, 64
.set BEF_LITTOT, 68
.set BEF_COOK, 72
.set BEF_COOKTOT, 76
.set BEF_SPEED, 84
.set BEH_COOLDOWN, 64
.set BEH_TICKED, 72
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NORTH, 0
.set SOUTH, 1
.set WEST, 2
.set EAST, 3
.set SINGLE, 0
.set LEFT, 1
.set RIGHT, 2
.ifndef REALPACK
; chest state in the stub
.set CHEST, S_chest
.endif

.zerofill __DATA,__bss,level,LVL_SIZE,4
.zerofill __DATA,__bss,cells,4*4096,4
.zerofill __DATA,__bss,bes,8*8,4
.zerofill __DATA,__bss,ents,8*8,4
.zerofill __DATA,__bss,ent,EN_SIZE*2,4
.zerofill __DATA,__bss,dropped,SK_SIZE,4
.zerofill __DATA,__bss,ndropped,8,3
.zerofill __DATA,__bss,removed,8,3
.zerofill __DATA,__bss,nchanged,8,3
.zerofill __DATA,__bss,hand,SK_SIZE,4
.zerofill __DATA,__bss,hand2,SK_SIZE,4
.zerofill __DATA,__bss,nw,32,4
.zerofill __DATA,__bss,nw2,32,4
.zerofill __DATA,__bss,nv,48,4
.zerofill __DATA,__bss,nv2,48,4
.zerofill __DATA,__bss,nv3,48,4
.zerofill __DATA,__bss,buf,512,4
.zerofill __DATA,__bss,rnd,32,4
.zerofill __DATA,__bss,halves,16,4

; ---- the level
.macro CELLAT
    and w9, w1, #15
    and w10, w2, #15
    and w11, w3, #15
    orr w9, w9, w10, lsl #4
    orr w9, w9, w11, lsl #8
    ADR x10, cells
.endm
FN _lvl_get
    CELLAT
    ldr w0, [x10, w9, uxtw #2]
    ret
FN _lvl_set
    CELLAT
    ldr w0, [x10, w9, uxtw #2]
    str w4, [x10, w9, uxtw #2]
    ret
FN _lvl_be
    ADR x9, bes
    mov w10, #8
1:  ldr x0, [x9], #8
    sub w10, w10, #1
    cbz x0, 2f
    ldp w11, w12, [x0, #BE_POS]
    ldr w13, [x0, #BE_POS+8]
    cmp w11, w1
    ccmp w12, w2, #0, eq
    ccmp w13, w3, #0, eq
    b.eq 3f
2:  cbnz w10, 1b
    mov x0, #0
3:  ret
FN _ent_drop
    ADR x9, ndropped
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ADR x0, dropped
    str x30, [sp, #-16]!
    bl _item_copy
    mov x0, #0                          ; none that could fly
    ldr x30, [sp], #16
    ret
FN _ent_in_box                      ; whatever a test put there
    ADR x9, ents
    mov w0, #0
1:  ldr x10, [x9], #8
    cbz x10, 2f
    str x10, [x2, w0, uxtw #3]
    add w0, w0, #1
    b 1b
2:  ret
FN _ent_remove
    ADR x9, removed
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
.ifndef REALPACK
FN _lang_get
    mov x0, #0
    ret
.endif
changed:
    ADR x9, nchanged
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret

; frees all block entities, air everywhere
wipe:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    ADR x19, bes
    mov w20, #8
1:  ldr x0, [x19]
    str xzr, [x19], #8
    bl _be_free
    subs w20, w20, #1
    b.ne 1b
    ADR x0, cells
    mov w1, #0
    mov x2, #4*4096
    bl _memset
    ADR x9, ents
    str xzr, [x9]
    ADR x9, removed
    str wzr, [x9]
    ADR x9, ndropped
    str wzr, [x9]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; place(w0 n, w1 x, w2 y, w3 z, w4 state) -> its BE*, also in bes[n]
place:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    stp w3, w4, [sp, #24]
    str w0, [sp, #32]
    ADR x0, level
    bl _lvl_set
    ADR x0, level
    ldp w1, w2, [sp, #16]
    ldp w3, w4, [sp, #24]
    bl _be_create
    ldr w9, [sp, #32]
    ADR x10, bes
    str x0, [x10, w9, uxtw #3]
    ldp x29, x30, [sp], #48
    ret
.macro PLACE n, x, y, z, state
    mov w0, #\n
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    mov w4, #(\state)
    bl place
.endm
.macro BLOCKAT x, y, z, state
    ADR x0, level
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    mov w4, #(\state)
    bl _lvl_set
.endm
; set(be, slot, item, count) through _be_set_item
.macro SET be, slot, item, count
    ADR x2, hand
    mov w9, #\item
    mov w10, #\count
    stp w9, w10, [x2]
    mov x0, \be
    mov w1, #\slot
    CKCALL _be_set_item
.endm
; raw write, without the furnace noticing
.macro PUT be, slot, item, count
    mov w9, #\item
    mov w10, #\count
    str w9, [\be, #BE_ITEMS+(\slot)*SK_SIZE]
    str w10, [\be, #BE_ITEMS+(\slot)*SK_SIZE+4]
.endm
.macro IS name, be, slot, item, count
    ldr w9, [\be, #BE_ITEMS+(\slot)*SK_SIZE]
    ldr w10, [\be, #BE_ITEMS+(\slot)*SK_SIZE+4]
    mov w11, #\count
    cmp w9, #\item
    ccmp w10, w11, #0, eq
    cset x0, eq
    bfi x9, x10, #16, #16
    mov x28, x9
    CHECK "\name", x28
.endm
.macro EQ name, reg, value
    MOV32 w9, (\value)
    cmp \reg, w9
    cset x0, eq
    sxtw x28, \reg
    CHECK "\name", x28
.endm
.macro FIELD name, be, at, value
    ldr w28, [\be, #\at]
    EQ "\name", w28, \value
.endm
.macro TICKS be, n
    mov w27, #\n
77: mov x0, \be
    bl _be_tick
    subs w27, w27, #1
    b.ne 77b
.endm
.macro NEXTTIME
    ADR x9, level
    ldr x10, [x9, #LVL_TIME]
    add x10, x10, #1
    str x10, [x9, #LVL_TIME]
.endm

FN _main
    ENTER
.ifdef REALPACK
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP blockent: no build/pack/26.4.1.pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:
.endif
    CKCALL _recipe_init
    CKCALL _be_init
    ADR x9, _be_changed_fn
    ADR x10, changed
    str x10, [x9]
.ifndef REALPACK
    bl creating
    bl furnace_table
    bl furnace_world
    bl furnace_rules
    bl xp
    bl chests
    bl hoppers
    bl nbt
    bl signs
.else
    bl realpack
.endif
    bl wipe
    CSTR x0, "blockent"
    bl _t_done
    LEAVE

.ifndef REALPACK
creating:
    ENTER
    bl wipe
    PLACE 0, 1, 2, 3, S_stone
    cmp x0, #0
    cset x0, eq
    CHECK "stone has no block entity", x0
    PLACE 0, 1, 2, 3, S_barrel
    mov x19, x0
    FIELD "barrel slots", x19, BE_NITEMS, 27
    FIELD "barrel x", x19, BE_POS, 1
    FIELD "barrel z", x19, BE_POS+8, 3
    FIELD "barrel state", x19, BE_STATE, S_barrel
    PLACE 1, 1, 2, 4, S_dropper
    mov x19, x0
    FIELD "dropper slots", x19, BE_NITEMS, 9
    ADR x1, hand
    SET x19, 3, I_dirt, 5
    SET x19, 8, I_stone, 1
    IS "dropper slot", x19, 3, I_dirt, 5
    SET x19, 9, I_stone, 1          ; no such slot: nothing happens
    mov x0, x19
    CKCALL _be_spill
    ADR x9, ndropped
    ldr w28, [x9]
    EQ "two stacks drop", w28, 2
    IS "and are gone", x19, 3, 0, 0
    ADR x0, hand
    bl _item_clear
    LEAVE

; ---------------------------------------------------------------- furnaces

; Horizon's table: input 3 raw iron, lit 20 of 20, no fuel, loaded totals
furnace_table:
    ENTER
    adr x20, ft
1:  ldp w21, w22, [x20]             ; loaded total and timer
    ldr w23, [x20, #8]              ; tick it completes in
    tbnz w23, #31, 9f
    bl wipe
    PLACE 0, 0, 0, 0, S_furnace+1
    mov x19, x0
    PUT x19, 0, I_raw_iron, 3
    mov w9, #20
    stp w9, w9, [x19, #BEF_LIT]
    stp w22, w21, [x19, #BEF_COOK]
    mov w24, #1
2:  mov x0, x19
    ADR x1, dropped
    CKCALL _be_furnace_tick
    mov w28, w0
    EQ "still lit: no change to report", w28, -1
    ldr w9, [x19, #BEF_LIT]
    mov w10, #20
    sub w10, w10, w24
    cmp w9, w10
    cset x0, eq
    CHECK "fire", x24
    cmp w24, w23
    b.hs 3f
    ldp w9, w10, [x19, #BEF_COOK]   ; before: timer + elapsed, the loaded total
    add w11, w22, w24
    cmp w9, w11
    ccmp w10, w21, #0, eq
    ldr w9, [x19, #BE_ITEMS+SK_COUNT]
    ccmp w9, #3, #0, eq
    ldr w9, [x19, #BE_ITEMS+2*SK_SIZE+SK_COUNT]
    ccmp w9, #0, #0, eq
    cset x0, eq
    CHECK "before it is done", x24
    b 4f
3:  ldp w9, w10, [x19, #BEF_COOK]   ; from then on 200 and counting from 0
    sub w11, w24, w23
    cmp w9, w11
    mov w12, #200
    ccmp w10, w12, #0, eq
    ldr w9, [x19, #BE_ITEMS+SK_COUNT]
    ccmp w9, #2, #0, eq
    ldr w9, [x19, #BE_ITEMS+2*SK_SIZE+SK_COUNT]
    ccmp w9, #1, #0, eq
    cset x0, eq
    CHECK "after it is done", x24
4:  add w24, w24, #1
    cmp w24, #6
    b.ls 2b
    add x20, x20, #12
    b 1b
9:  LEAVE
ft: .long 0, 0, 1,  5, 0, 5,  200, 0, 200,  5, 1, 4,  0, 0, -1

; a whole coal through the world, tick by tick
furnace_world:
    ENTER
    bl wipe
    PLACE 0, 0, 0, 0, S_furnace+1
    mov x19, x0
    SET x19, 0, I_raw_iron, 9
    SET x19, 1, I_coal, 1
    FIELD "new input: total", x19, BEF_COOKTOT, 200
    TICKS x19, 1
    FIELD "tick 1: fire", x19, BEF_LIT, 1600
    FIELD "tick 1: progress", x19, BEF_COOK, 1
    IS "tick 1: the coal is used", x19, 1, 0, 0
    FIELD "tick 1: state", x19, BE_STATE, S_furnace
    ADR x9, cells
    ldr w28, [x9]
    EQ "tick 1: the block is lit", w28, S_furnace
    TICKS x19, 198
    IS "tick 199: nothing yet", x19, 2, 0, 0
    FIELD "tick 199: progress", x19, BEF_COOK, 199
    TICKS x19, 1
    IS "tick 200: one ingot", x19, 2, I_iron_ingot, 1
    IS "tick 200: 8 left", x19, 0, I_raw_iron, 8
    FIELD "tick 200: progress", x19, BEF_COOK, 0
    TICKS x19, 1400
    IS "tick 1600: 8 ingots", x19, 2, I_iron_ingot, 8
    FIELD "tick 1600: fire", x19, BEF_LIT, 1
    TICKS x19, 1
    FIELD "tick 1601: out", x19, BEF_LIT, 0
    ADR x9, cells
    ldr w28, [x9]
    EQ "tick 1601: the block is out", w28, S_furnace+1
    FIELD "tick 1601: progress", x19, BEF_COOK, 0
    ; without fire progress is lost two at a time, down to 0
    mov w9, #101
    str w9, [x19, #BEF_COOK]
    TICKS x19, 1
    FIELD "cooling", x19, BEF_COOK, 99
    TICKS x19, 60
    FIELD "cold", x19, BEF_COOK, 0

    ; blast furnace: coal burns 800 ticks, an ingot takes 100
    bl wipe
    PLACE 0, 0, 0, 0, S_blast_furnace+1
    mov x19, x0
    SET x19, 0, I_raw_iron, 9
    SET x19, 1, I_coal, 1
    TICKS x19, 1
    FIELD "blast: fire", x19, BEF_LIT, 800
    FIELD "blast: total", x19, BEF_COOKTOT, 100
    TICKS x19, 98
    IS "blast, tick 99", x19, 2, 0, 0
    TICKS x19, 1
    IS "blast, tick 100", x19, 2, I_iron_ingot, 1
    TICKS x19, 700
    IS "blast, tick 800", x19, 2, I_iron_ingot, 8
    ; a quarter done stays a quarter done when the total changes: 50/200 -> 25/100, then this tick
    PUT x19, 1, I_coal, 1
    str wzr, [x19, #BEF_LIT]
    mov w9, #50
    mov w10, #200
    stp w9, w10, [x19, #BEF_COOK]
    TICKS x19, 1
    FIELD "blast: progress kept in proportion", x19, BEF_COOK, 26
    FIELD "blast: new total", x19, BEF_COOKTOT, 100
    ; a smoker does not take iron
    bl wipe
    PLACE 0, 0, 0, 0, S_smoker+1
    mov x19, x0
    SET x19, 0, I_raw_iron, 9
    SET x19, 1, I_coal, 1
    TICKS x19, 5
    IS "smoker: the coal stays", x19, 1, I_coal, 1
    LEAVE

furnace_rules:
    ENTER
    ; the last fuel leaves its remainder in the slot (Horizon: a stick)
    bl wipe
    PLACE 0, 0, 0, 0, S_furnace+1
    mov x19, x0
    SET x19, 0, I_raw_iron, 5
    SET x19, 1, I_test_fuel, 1
    TICKS x19, 1
    IS "last fuel: remainder in the slot", x19, 1, I_stick, 1
    ADR x9, ndropped
    ldr w28, [x9]
    EQ "last fuel: nothing drops", w28, 0
    ; one of three: two stay and the remainder drops
    str wzr, [x19, #BEF_LIT]
    SET x19, 1, I_test_fuel, 3
    TICKS x19, 1
    IS "fuel left: two stay", x19, 1, I_test_fuel, 2
    ADR x9, ndropped
    ldr w28, [x9]
    EQ "fuel left: one drop", w28, 1
    ADR x9, dropped
    ldr w28, [x9]
    EQ "fuel left: a stick", w28, I_stick
    ; a lava bucket leaves its bucket
    str wzr, [x19, #BEF_LIT]
    SET x19, 1, I_lava_bucket, 1
    TICKS x19, 1
    IS "lava: the bucket stays", x19, 1, I_bucket, 1
    FIELD "lava: fire", x19, BEF_LITTOT, 20000
    ; drying a sponge fills it
    SET x19, 0, I_wet_sponge, 1
    TICKS x19, 200
    IS "sponge: water bucket", x19, 1, I_water_bucket, 1
    IS "sponge: dry", x19, 2, I_sponge, 1
    IS "sponge: used", x19, 0, 0, 0
    ; an output of something else, or a full one, stops it: progress goes to 0
    SET x19, 0, I_raw_iron, 5
    mov w9, #50
    str w9, [x19, #BEF_COOK]
    TICKS x19, 1
    FIELD "wrong output", x19, BEF_COOK, 0
    SET x19, 2, I_iron_ingot, 64
    mov w9, #50
    str w9, [x19, #BEF_COOK]
    TICKS x19, 1
    FIELD "full output", x19, BEF_COOK, 0
    PUT x19, 2, I_iron_ingot, 63
    TICKS x19, 200
    IS "room for one", x19, 2, I_iron_ingot, 64
    ; something that does not cook leaves the progress alone while the fire burns
    PUT x19, 0, I_dirt, 1
    mov w9, #50
    str w9, [x19, #BEF_COOK]
    TICKS x19, 3
    FIELD "dirt: progress stays", x19, BEF_COOK, 50
    PUT x19, 0, 0, 0
    TICKS x19, 1
    FIELD "no input: progress 0", x19, BEF_COOK, 0
    ; the input slot: more of the same goes on, another item starts again
    SET x19, 0, I_raw_iron, 5
    mov w9, #50
    str w9, [x19, #BEF_COOK]
    SET x19, 0, I_raw_iron, 7
    FIELD "more of the same", x19, BEF_COOK, 50
    SET x19, 0, I_cobblestone, 7
    FIELD "another item", x19, BEF_COOK, 0
    FIELD "another item: total", x19, BEF_COOKTOT, 200
    SET x19, 0, I_iron_axe, 5
    IS "the slot holds one stack", x19, 0, I_iron_axe, 1
    ; what may go in
.macro ACCEPT name, be, slot, item, want
    ADR x2, hand
    mov w9, #\item
    mov w10, #1
    stp w9, w10, [x2]
    mov x0, \be
    mov w1, #\slot
    CKCALL _be_accepts
    mov w28, w0
    EQ "\name", w28, \want
.endm
    PUT x19, 1, 0, 0
    ACCEPT "input takes dirt", x19, 0, I_dirt, 1
    ACCEPT "fuel takes coal", x19, 1, I_coal, 1
    ACCEPT "fuel takes no dirt", x19, 1, I_dirt, 0
    ACCEPT "fuel takes a bucket", x19, 1, I_bucket, 1
    PUT x19, 1, I_bucket, 1
    ACCEPT "but not two", x19, 1, I_bucket, 0
    ACCEPT "coal on a bucket is the merge's to refuse", x19, 1, I_coal, 1
    ACCEPT "output takes nothing", x19, 2, I_iron_ingot, 0
    ADR x9, hand
    stp xzr, xzr, [x9]
    LEAVE

xp:
    ENTER 32
    bl wipe
    PLACE 0, 0, 0, 0, S_furnace+1
    mov x19, x0
    ; 5 ingots of 0.7 and one sponge of 0.15: 3 + chance of 0.5, 0 + chance of 0.15
    SET x19, 0, I_raw_iron, 5
    SET x19, 1, I_coal, 1
    TICKS x19, 1000
    SET x19, 2, 0, 0
    SET x19, 0, I_wet_sponge, 1
    TICKS x19, 200
    mov w23, #0                     ; how often each came out one higher over 40 seeds
    mov w24, #0
    mov w25, #0
1:  MOV64 x26, 0x9E3779B97F4A7C15 ; near seeds give near first draws: spread them
    mul x26, x26, x25
    ADR x0, rnd
    mov x1, x26
    bl _lr_seed
    ; the draws it must make, from a second generator
    ADR x0, nv3
    mov x1, x26
    bl _lr_seed
    ADR x0, nv3
    bl _lr_float
    fmov s1, #5.0
    MOV32 w9, 0x3f333333            ; 0.7
    fmov s2, w9
    fmul s1, s1, s2
    fmov s2, #3.0
    fsub s1, s1, s2
    fcmp s0, s1
    cset w20, mi
    ADR x0, nv3
    bl _lr_float
    MOV32 w9, 0x3e19999a            ; 0.15
    fmov s1, w9
    fcmp s0, s1
    cset w21, mi
    mov x0, x19
    ADR x1, rnd
    mov x2, sp
    mov w3, #4
    CKCALL _be_furnace_xp
    ldp w9, w10, [sp]
    add w11, w20, #3
    cmp w9, w11
    ccmp w10, w21, #0, eq
    ccmp w1, #2, #0, eq
    add w12, w11, w21
    ccmp w0, w12, #0, eq
    cset x0, eq
    CHECK "experience by the random it gets", x25
    add w23, w23, w20
    add w24, w24, w21
    ; taken: nothing is left
    mov x0, x19
    ADR x1, rnd
    mov x2, #0
    mov w3, #0
    bl _be_furnace_xp
    mov w28, w0
    EQ "experience only once", w28, 0
    ; load the counts again for the next seed
    CSTR x1, "minecraft:iron_smelting"
    mov w2, #5
    bl usedagain
    add w25, w25, #1
    cmp w25, #40
    b.lo 1b
    cmp w23, #0
    ccmp w24, #0, #4, ne
    cset x0, ne
    CHECK "both chances were seen", x23
    LEAVE
; loads x19 with RecipesUsed {iron_smelting: 5, "sponge": 1}, the second without a namespace
usedagain:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl wopen
    ADR x0, nw
    CSTR x1, "RecipesUsed"
    bl _nbtw_begin
    ADR x0, nw
    CSTR x1, "minecraft:iron_smelting"
    mov w2, #5
    bl _nbtw_int
    ADR x0, nw
    CSTR x1, "sponge"
    mov w2, #1
    bl _nbtw_int
    ADR x0, nw
    bl _nbtw_end
    bl wclose
    mov x0, x19
    ADR x1, nv
    bl _be_load
    ldp x29, x30, [sp], #16
    ret

; NBT builder: wopen ... wclose -> nv = the compound
wopen:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, nw
    bl _nbtw_free
    ADR x0, nw
    bl _nbtw_init
    ADR x0, nw
    CSTR x1, ""
    bl _nbtw_begin
    ldp x29, x30, [sp], #16
    ret
wclose:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, nw
    bl _nbtw_end
    ADR x9, nw
    ldp x1, x2, [x9]
    ADR x0, nv
    bl _nbtr_root
    ldp x29, x30, [sp], #16
    ret
.macro WINT name, value, fn=_nbtw_int
    ADR x0, nw
    CSTR x1, "\name"
    MOV64 x2, \value
    bl \fn
.endm
.macro WSTR name, value
    ADR x0, nw
    CSTR x1, "\name"
    CSTR x2, "\value"
    bl _nbtw_string
.endm
.macro WBEGIN name
    ADR x0, nw
    CSTR x1, "\name"
    bl _nbtw_begin
.endm
.macro WEND
    ADR x0, nw
    bl _nbtw_end
.endm

; ---------------------------------------------------------------- chests and signals

.macro SIGNAL name, be, want
    mov x0, \be
    CKCALL _be_signal
    mov w28, w0
    EQ "\name", w28, \want
.endm
chests:
    ENTER
    bl wipe
    PLACE 0, 5, 5, 5, CHEST
    mov x19, x0
    SIGNAL "empty chest", x19, 0
    SET x19, 26, I_dirt, 1
    SIGNAL "one dirt", x19, 1
    SET x19, 26, I_iron_axe, 1      ; a whole slot of 27: 14/27 -> 0, + 1
    SIGNAL "one axe", x19, 1
    mov w20, #0
1:  mov w9, #I_dirt
    mov w10, #64
    add x11, x19, #BE_ITEMS
    add x11, x11, x20, lsl #5
    stp w9, w10, [x11]
    add w20, w20, #1
    cmp w20, #27
    b.lo 1b
    SIGNAL "full chest", x19, 15
    PUT x19, 0, I_dirt, 63
    SIGNAL "one short of full", x19, 14
    PUT x19, 0, I_dirt, 64

    ; double chests: facing, half, where the other is
    adr x21, dc
2:  ldp w22, w23, [x21]             ; my state, its state
    ldrsw x24, [x21, #8]            ; dx
    ldrsw x25, [x21, #12]           ; dz
    ldr w26, [x21, #16]             ; 1 if I come first, 0 if it does, -1 if they do not pair
    cbz w22, 5f
    bl wipe
    mov w0, #0
    mov w1, #5
    mov w2, #5
    mov w3, #5
    mov w4, w22
    bl place
    mov x19, x0
    mov w0, #1
    add w1, w24, #5
    mov w2, #5
    add w3, w25, #5
    mov w4, w23
    bl place
    mov x20, x0
    mov x0, x19
    ADR x1, halves
    CKCALL _be_halves
    ADR x9, halves
    ldp x10, x11, [x9]
    tbnz w26, #31, 3f
    cmp w26, #0
    csel x12, x19, x20, ne
    csel x13, x20, x19, ne
    cmp x10, x12
    ccmp x11, x13, #0, eq
    ccmp w0, #2, #0, eq
    b 4f
3:  cmp x10, x19
    ccmp x11, #0, #0, eq
    ccmp w0, #1, #0, eq
4:  cset x0, eq
    sub x28, x21, x21
    mov w28, w22
    CHECK "double chest", x28
    add x21, x21, #20
    b 2b
5:  ; the signal of both: 27 of 54 slots full
    bl wipe
    PLACE 0, 5, 5, 5, CHEST+NORTH*3+LEFT
    mov x19, x0
    PLACE 1, 6, 5, 5, CHEST+NORTH*3+RIGHT
    mov x20, x0
    mov w21, #0
6:  mov w9, #I_dirt
    mov w10, #64
    add x11, x19, #BE_ITEMS
    add x11, x11, x21, lsl #5
    stp w9, w10, [x11]
    add w21, w21, #1
    cmp w21, #27
    b.lo 6b
    SIGNAL "half full double chest", x19, 8
    SIGNAL "the same from the other half", x20, 8
    ; items go to the right half first
    ADR x9, hand
    mov w10, #I_stone
    mov w11, #5
    stp w10, w11, [x9]
    mov x0, x19
    ADR x1, hand
    mov w2, #1
    CKCALL _be_insert
    mov w28, w0
    EQ "insert: all in", w28, 1
    IS "insert: into the right half", x20, 0, I_stone, 5
    ; blocked by a full block above either half
    mov x0, x19
    CKCALL _be_blocked
    mov w28, w0
    EQ "free above", w28, 0
    BLOCKAT 6, 6, 5, S_stone
    mov x0, x19
    CKCALL _be_blocked
    mov w28, w0
    EQ "stone above the other half", w28, 1
    LEAVE
.p2align 2
dc: ; facing north: a left half's partner is to the east, and so on round
    .long CHEST+NORTH*3+LEFT, CHEST+NORTH*3+RIGHT, 1, 0, 0
    .long CHEST+NORTH*3+RIGHT, CHEST+NORTH*3+LEFT, -1, 0, 1
    .long CHEST+SOUTH*3+LEFT, CHEST+SOUTH*3+RIGHT, -1, 0, 0
    .long CHEST+SOUTH*3+RIGHT, CHEST+SOUTH*3+LEFT, 1, 0, 1
    .long CHEST+WEST*3+LEFT, CHEST+WEST*3+RIGHT, 0, -1, 0
    .long CHEST+WEST*3+RIGHT, CHEST+WEST*3+LEFT, 0, 1, 1
    .long CHEST+EAST*3+LEFT, CHEST+EAST*3+RIGHT, 0, 1, 0
    .long CHEST+EAST*3+RIGHT, CHEST+EAST*3+LEFT, 0, -1, 1
    .long CHEST+NORTH*3+LEFT, CHEST+NORTH*3+RIGHT, -1, 0, -1    ; wrong side
    .long CHEST+NORTH*3+LEFT, CHEST+SOUTH*3+RIGHT, 1, 0, -1     ; other facing
    .long CHEST+NORTH*3+LEFT, CHEST+NORTH*3+LEFT, 1, 0, -1      ; same half
    .long CHEST+NORTH*3+LEFT, CHEST+NORTH*3+SINGLE, 1, 0, -1
    .long CHEST+NORTH*3+LEFT, S_trapped_chest+NORTH*3+RIGHT, 1, 0, -1
    .long CHEST+NORTH*3+LEFT, S_barrel, 1, 0, -1
    .long CHEST+NORTH*3+SINGLE, CHEST+NORTH*3+RIGHT, 1, 0, -1
    .long 0, 0, 0, 0, 0

; ---------------------------------------------------------------- hoppers

.set HOPPER, S_hopper               ; enabled, facing down north south west east
.set HOFF, S_hopper+5
.macro HTICK be
    NEXTTIME
    mov x0, \be
    CKCALL _be_tick
.endm
hoppers:
    ENTER
    ; into a chest below: one at once, then one every 8 ticks
    bl wipe
    PLACE 0, 5, 5, 5, HOPPER
    mov x19, x0
    PLACE 1, 5, 4, 5, CHEST
    mov x20, x0
    SET x19, 2, I_dirt, 3
    FIELD "new hopper: cooldown", x19, BEH_COOLDOWN, -1
    HTICK x19
    IS "tick 1: one moved", x20, 0, I_dirt, 1
    IS "tick 1: two left", x19, 2, I_dirt, 2
    FIELD "tick 1: cooldown", x19, BEH_COOLDOWN, 8
    mov w21, #7
1:  HTICK x19
    subs w21, w21, #1
    b.ne 1b
    IS "tick 8: still two", x19, 2, I_dirt, 2
    HTICK x19
    IS "tick 9: another", x20, 0, I_dirt, 2
    ; switched off
    BLOCKAT 5, 5, 5, HOFF
    str wzr, [x19, #BEH_COOLDOWN]
    HTICK x19
    IS "off: nothing moves", x19, 2, I_dirt, 1
    BLOCKAT 5, 5, 5, HOPPER
    ; no room below: another item goes on, one that does not fit stays
    mov w21, #0
2:  mov w9, #I_stone
    mov w10, #64
    add x11, x20, #BE_ITEMS
    add x11, x11, x21, lsl #5
    stp w9, w10, [x11]
    add w21, w21, #1
    cmp w21, #27
    b.lo 2b
    PUT x20, 5, I_stone, 63
    SET x19, 3, I_stone, 1
    str wzr, [x19, #BEH_COOLDOWN]
    HTICK x19
    IS "dirt does not fit", x19, 2, I_dirt, 1
    IS "the stone does", x19, 3, 0, 0
    IS "into the gap", x20, 5, I_stone, 64
    str wzr, [x19, #BEH_COOLDOWN]
    HTICK x19
    FIELD "full chest: no cooldown", x19, BEH_COOLDOWN, 0

    ; hopper into hopper: the one that ticked already this tick waits 7, the other 8
    bl wipe
    PLACE 0, 5, 5, 5, HOPPER+4      ; facing east
    mov x19, x0
    PLACE 1, 6, 5, 5, HOPPER+4
    mov x20, x0
    SET x19, 0, I_dirt, 5
    HTICK x20                       ; same game time as the next call
    mov x0, x19
    bl _be_tick
    IS "hopper to hopper", x20, 0, I_dirt, 1
    FIELD "it ticked before the source: 7", x20, BEH_COOLDOWN, 7
    PUT x20, 0, 0, 0
    str wzr, [x20, #BEH_COOLDOWN]
    str wzr, [x19, #BEH_COOLDOWN]
    HTICK x19
    FIELD "it ticks after the source: 8", x20, BEH_COOLDOWN, 8

    ; from a chest above, first slot with something
    bl wipe
    PLACE 0, 5, 5, 5, HOPPER
    mov x19, x0
    PLACE 1, 5, 6, 5, CHEST
    mov x20, x0
    SET x20, 4, I_stone, 2
    SET x20, 9, I_dirt, 2
    HTICK x19
    IS "sucked one stone", x19, 0, I_stone, 1
    IS "one stone left", x20, 4, I_stone, 1
    FIELD "sucking: cooldown", x19, BEH_COOLDOWN, 8
    ; from a furnace: the output, and buckets from the fuel slot, never the fuel or the input
    bl wipe
    PLACE 0, 5, 5, 5, HOPPER
    mov x19, x0
    PLACE 1, 5, 6, 5, S_furnace+1
    mov x20, x0
    SET x20, 0, I_dirt, 1
    SET x20, 1, I_coal, 1
    HTICK x19
    IS "furnace above: nothing to take", x19, 0, 0, 0
    SET x20, 2, I_iron_ingot, 1
    HTICK x19
    IS "furnace above: the output", x19, 0, I_iron_ingot, 1
    SET x20, 1, I_bucket, 1
    str wzr, [x19, #BEH_COOLDOWN]
    HTICK x19
    IS "furnace above: the bucket", x19, 1, I_bucket, 1
    ; into a furnace: from above the input, from the side the fuel
    bl wipe
    PLACE 0, 5, 5, 5, HOPPER
    mov x19, x0
    PLACE 1, 5, 4, 5, S_furnace+1
    mov x20, x0
    SET x19, 0, I_coal, 2
    mov w9, #77
    str w9, [x20, #BEF_COOK]
    str wzr, [x20, #BEF_COOKTOT]
    HTICK x19
    IS "furnace below: coal to the input", x20, 0, I_coal, 1
    FIELD "furnace below: cooking starts over", x20, BEF_COOK, 0
    FIELD "furnace below: total", x20, BEF_COOKTOT, 200
    mov w9, #30
    str w9, [x20, #BEF_COOK]
    str wzr, [x19, #BEH_COOLDOWN]
    HTICK x19
    IS "furnace below: one more", x20, 0, I_coal, 2
    FIELD "furnace below: that goes on", x20, BEF_COOK, 30
    bl wipe
    PLACE 0, 5, 5, 5, HOPPER+3      ; facing west
    mov x19, x0
    PLACE 1, 4, 5, 5, S_furnace+1
    mov x20, x0
    SET x19, 0, I_dirt, 1
    SET x19, 1, I_coal, 1
    HTICK x19
    IS "furnace beside: coal is fuel", x20, 1, I_coal, 1
    IS "furnace beside: dirt stays", x19, 0, I_dirt, 1

    ; item entities, unless a full block is in the way
    bl wipe
    PLACE 0, 5, 5, 5, HOPPER
    mov x19, x0
    ADR x20, ent
    mov x0, x20
    mov w1, #0
    mov x2, #EN_SIZE
    bl _memset
    mov w9, #-1                     ; the stub's _ent_find knows no items
    str w9, [x20, #EN_TYPE]
    mov w9, #I_stone
    mov w10, #7
    stp w9, w10, [x20, #EN_STACK]
    ADR x9, ents
    str x20, [x9]
    str xzr, [x9, #8]
    BLOCKAT 5, 6, 5, S_stone
    HTICK x19
    IS "stone above: no item", x19, 0, 0, 0
    BLOCKAT 5, 6, 5, 0
    HTICK x19
    IS "took all seven", x19, 0, I_stone, 7
    ADR x9, removed
    ldr w28, [x9]
    EQ "the entity is gone", w28, 1
    ; only part of it fits: the rest stays and there is no cooldown
    mov w21, #0
3:  mov w9, #I_dirt
    mov w10, #64
    add x11, x19, #BE_ITEMS
    add x11, x11, x21, lsl #5
    stp w9, w10, [x11]
    add w21, w21, #1
    cmp w21, #5
    b.lo 3b
    PUT x19, 4, I_stone, 60
    mov w9, #I_stone
    mov w10, #7
    stp w9, w10, [x20, #EN_STACK]
    str wzr, [x19, #BEH_COOLDOWN]
    HTICK x19
    IS "four fit", x19, 4, I_stone, 64
    ldr w28, [x20, #EN_STACK+4]
    EQ "three stay", w28, 3
    FIELD "a part is no move", x19, BEH_COOLDOWN, 0
    ; the item's own way in: only where the boxes meet
    PUT x19, 4, 0, 0
    ADR x9, dpos
    ldp q0, q1, [x9]
    str q0, [x20, #EN_POS]
    str d1, [x20, #EN_POS+16]
    fmov s0, #0.25
    str s0, [x20, #EN_WIDTH]
    str s0, [x20, #EN_HEIGHT]
    mov x0, x19
    mov x1, x20
    CKCALL _be_hopper_item
    mov w28, w0
    EQ "beside the bowl", w28, 0
    ADR x9, dpos+48
    ldp q0, q1, [x9]
    str q0, [x20, #EN_POS]
    str d1, [x20, #EN_POS+16]
    mov x0, x19
    mov x1, x20
    CKCALL _be_hopper_item
    mov w28, w0
    EQ "under the bowl", w28, 0
    ADR x9, dpos+24
    ldp q0, q1, [x9]
    str q0, [x20, #EN_POS]
    str d1, [x20, #EN_POS+16]
    mov x0, x19
    mov x1, x20
    CKCALL _be_hopper_item
    mov w28, w0
    EQ "in the bowl", w28, 1
    IS "in the bowl: taken", x19, 4, I_stone, 3
    FIELD "in the bowl: cooldown", x19, BEH_COOLDOWN, 8
    LEAVE
.section __DATA,__const
.p2align 4
dpos: .double 6.13, 6.0, 5.5
      .double 6.12, 5.7, 5.5
      .double 5.5, 5.43, 5.5           ; 0.25 high: ends at 5.68, the bowl begins at 5.6875
      .double 0.0
.text

; ---------------------------------------------------------------- NBT

; save(x19 BE*) -> nv2 = what _be_write makes, in nw2
save:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, nw2
    bl _nbtw_free
    ADR x0, nw2
    bl _nbtw_init
    mov x0, x19
    ADR x1, nw2
    CSTR x2, ""
    CKCALL _be_write
    ADR x9, nw2
    ldp x1, x2, [x9]
    ADR x0, nv2
    bl _nbtr_root
    CHECK "what it writes can be read", x0
    ldp x29, x30, [sp], #16
    ret
; again(x19 BE*): loads what save made into a new BE, writes that and compares the bytes
again:
    ENTER 32
    bl save
    ADR x9, nw2                     ; keep the first
    ldp x20, x21, [x9]
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    ADR x0, level
    ADR x1, nv2
    CKCALL _be_read
    mov x22, x0
    cmp x22, #0
    cset x0, ne
    CHECK "it can be loaded", x22
    cbz x22, 9f
    mov x19, x22
    bl save
    ADR x9, nw2
    ldp x1, x2, [x9]
    cmp x2, x21
    cset x0, eq
    b.ne 1f
    mov x0, x20
    bl _memcmp
    cmp w0, #0
    cset x0, eq
1:  CHECK "saving, loading and saving again gives the same bytes", x21
    mov x0, x22
    bl _be_free
9:  mov x0, x20
    bl _free
    LEAVE
; get(x1 key) -> w0 type of nv2[key], in nv3
get:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x2, x1
    ADR x0, nv3
    ADR x1, nv2
    bl _nbtr_get
    ldp x29, x30, [sp], #16
    ret
.macro HASINT name, key, type, value
    CSTR x1, "\key"
    bl get
    mov w26, w0
    ADR x0, nv3
    bl _nbtr_int
    MOV64 x9, (\value)
    cmp x0, x9
    ccmp w26, #\type, #0, eq
    mov x28, x0
    cset x0, eq
    CHECK "\name", x28
.endm
.macro HASSTR name, key, value
    CSTR x1, "\key"
    bl get
    ADR x0, nv3
    CSTR x1, "\value"
    bl _nbtr_is
    CHECK "\name", x0
.endm
.macro HASNO name, key
    CSTR x1, "\key"
    bl get
    mov w28, w0
    EQ "\name", w28, 0
.endm
.macro HASLIST name, key, n
    CSTR x1, "\key"
    bl get
    cmp w0, #9
    ADR x9, nv3
    ldr w28, [x9, #NV_COUNT]
    ccmp w28, #\n, #0, eq
    cset x0, eq
    CHECK "\name", x28
.endm

nbt:
    ENTER
    ; furnace
    bl wipe
    PLACE 0, 3, 4, 5, S_furnace+1
    mov x19, x0
    SET x19, 0, I_raw_iron, 5
    SET x19, 1, I_coal, 2
    TICKS x19, 450
    bl again
    ADR x9, bes
    ldr x19, [x9]
    bl save
    HASSTR "furnace: id", "id", "minecraft:furnace"
    HASINT "furnace: x", "x", 3, 3
    HASINT "furnace: y", "y", 3, 4
    HASINT "furnace: z", "z", 3, 5
    HASINT "furnace: keepPacked", "keepPacked", 1, 0
    HASINT "furnace: fire", "lit_time_remaining", 3, 1151
    HASINT "furnace: fuel", "lit_total_time", 3, 1600
    HASINT "furnace: progress", "cooking_time_spent", 3, 50
    HASINT "furnace: total", "cooking_total_time", 3, 200
    HASLIST "furnace: three stacks", "Items", 3
    CSTR x1, "speed_multiplier"
    bl get
    mov w26, w0
    ADR x0, nv3
    bl _nbtr_num
    fmov d1, #1.0
    fcmp d0, d1
    ccmp w26, #5, #0, eq
    cset x0, eq
    CHECK "furnace: speed", x26
    CSTR x1, "RecipesUsed"
    bl get
    ADR x0, nv2
    ADR x1, nv3
    CSTR x2, "minecraft:iron_smelting"
    bl _nbtr_get
    ADR x0, nv2
    bl _nbtr_int
    mov w28, w0
    EQ "furnace: recipes used", w28, 2
    ; a furnace that is nothing but its id: defaults
    bl wopen
    WSTR "id", "furnace"            ; without a namespace
    WINT "x", 3
    WINT "y", 4
    WINT "z", 5
    bl wclose
    ADR x0, level
    ADR x1, nv
    CKCALL _be_read
    mov x19, x0
    ADR x9, bes
    str x19, [x9, #8]
    FIELD "bare furnace: speed", x19, BEF_SPEED, 0x3f800000
    FIELD "bare furnace: state from the level", x19, BE_STATE, S_furnace
    bl save
    HASLIST "bare furnace: empty item list", "Items", 0
    CSTR x1, "RecipesUsed"
    bl get
    mov w28, w0
    EQ "bare furnace: RecipesUsed is there", w28, 10
    CSTR x1, "components"
    bl get
    mov w28, w0
    EQ "bare furnace: components is there", w28, 10
    ; recipes this pack does not know, floats for ints, negative counts
    bl wopen
    WBEGIN "RecipesUsed"
    WINT "other:thing", 4
    WINT "minecraft:iron_smelting", -3
    WSTR "bad", "x"
    WEND
    ADR x0, nw
    CSTR x1, "cooking_time_spent"
    MOV32 w9, 0x40e66666            ; 7.2
    fmov s0, w9
    bl _nbtw_float
    bl wclose
    mov x0, x19
    ADR x1, nv
    CKCALL _be_load
    FIELD "a float is rounded down", x19, BEF_COOK, 7
    bl save
    CSTR x1, "RecipesUsed"
    bl get
    ADR x0, nv2
    ADR x1, nv3
    CSTR x2, "other:thing"
    bl _nbtr_get
    ADR x0, nv2
    bl _nbtr_int
    mov w28, w0
    EQ "an unknown recipe is kept", w28, 4
    bl save
    CSTR x1, "RecipesUsed"
    bl get
    ADR x0, nv2
    ADR x1, nv3
    CSTR x2, "minecraft:iron_smelting"
    bl _nbtr_get
    ADR x0, nv2
    bl _nbtr_int
    mov w28, w0
    EQ "a negative count is 0", w28, 0

    ; a chest with a styled name, a lock and an entry of its own
    bl wipe
    PLACE 0, 3, 4, 5, CHEST
    bl wopen
    WSTR "id", "minecraft:chest"
    WINT "x", 3
    WINT "y", 4
    WINT "z", 5
    WBEGIN "CustomName"
    WSTR "text", "Lo"
    ADR x0, nw
    CSTR x1, "extra"
    mov w2, #8
    mov w3, #1
    bl _nbtw_list
    ADR x0, nw
    mov x1, #0
    CSTR x2, "ot"
    bl _nbtw_string
    WSTR "color", "red"
    WEND
    WBEGIN "lock"
    WSTR "items", "minecraft:stick"
    WEND
    WINT "mod:number", 0x123456789a, _nbtw_long
    WBEGIN "components"
    WINT "minecraft:repair_cost", 3
    WEND
    ADR x0, nw
    CSTR x1, "Items"
    mov w2, #10
    mov w3, #1
    bl _nbtw_list
    WINT "Slot", 13, _nbtw_byte
    WSTR "id", "minecraft:dirt"
    WINT "count", 9
    WEND
    bl wclose
    ADR x0, level
    ADR x1, nv
    CKCALL _be_read
    mov x19, x0
    ADR x9, bes
    str x19, [x9, #8]
    IS "chest: slot 13", x19, 13, I_dirt, 9
    ldr x0, [x19, #BE_NAME]
    CSTR x1, "Loot"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "chest: its name", x0
    bl again
    ADR x9, bes
    ldr x19, [x9, #8]
    bl save
    HASINT "chest: unknown entry", "mod:number", 4, 0x123456789a
    CSTR x1, "CustomName"
    bl get
    mov w28, w0
    EQ "chest: the styled name stays", w28, 10
    CSTR x1, "lock"
    bl get
    mov w28, w0
    EQ "chest: the lock stays", w28, 10
    CSTR x1, "components"
    bl get
    ADR x9, nv3
    ldr w28, [x9, #NV_TYPE]
    ADR x0, nv2
    ADR x1, nv3
    CSTR x2, "minecraft:repair_cost"
    bl _nbtr_get
    mov w28, w0
    EQ "chest: components stay", w28, 3
    mov x0, x19
    CSTR x1, "New"
    CKCALL _be_set_name
    bl save
    HASSTR "chest: a new name", "CustomName", "New"

    ; loot not rolled yet
    bl wopen
    WSTR "LootTable", "minecraft:chests/simple_dungeon"
    WINT "LootTableSeed", -77, _nbtw_long
    bl wclose
    mov x0, x19
    ADR x1, nv
    CKCALL _be_load
    str xzr, [sp, #-16]!
    mov x0, x19
    mov x1, sp
    ADR x2, buf
    mov x3, #512
    CKCALL _be_loot
    ldr x27, [sp], #16
    mov w28, w0
    EQ "loot: waiting", w28, 1
    cmn x27, #77
    cset x0, eq
    CHECK "loot: seed", x27
    ADR x0, buf
    CSTR x1, "minecraft:chests/simple_dungeon"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "loot: table", x0
    bl save
    HASNO "loot: no items", "Items"
    HASSTR "loot: the table stays", "LootTable", "minecraft:chests/simple_dungeon"
    HASINT "loot: the seed stays", "LootTableSeed", 4, -77
    ; a comparator looks inside: the loot is rolled
    ADR x9, _be_unpack_fn
    ADR x10, roll
    str x10, [x9]
    SIGNAL "loot: rolled for a comparator", x19, 1
    IS "loot: rolled", x19, 1, I_stone, 3
    bl save
    HASNO "loot: the table is gone", "LootTable"
    HASNO "loot: the seed is gone", "LootTableSeed"
    HASLIST "loot: items instead", "Items", 1
    ADR x9, _be_unpack_fn
    str xzr, [x9]

    ; hopper
    bl wipe
    PLACE 0, 3, 4, 5, HOPPER
    mov x19, x0
    bl save
    HASINT "hopper: no cooldown yet", "TransferCooldown", 3, -1
    HASLIST "hopper: empty list", "Items", 0
    SET x19, 4, I_dirt, 2
    mov w9, #6
    str w9, [x19, #BEH_COOLDOWN]
    bl again
    LEAVE
; rolls the loot: three stones into slot 1
roll:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    PUT x19, 1, I_stone, 3
    mov x0, x19
    bl _be_loot_clear
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- signs

.macro LINE name, side, line, want
    mov x0, x19
    mov w1, #\side
    mov w2, #\line
    CKCALL _be_sign_line
    CSTR x1, "\want"
    bl _strcmp
    cmp w0, #0
    cset x0, eq
    CHECK "\name", x0
.endm
.macro STYLE name, side, colour, glow, waxed
    mov x0, x19
    mov w1, #\side
    CKCALL _be_sign_style
    orr w28, w0, w1, lsl #8
    orr w28, w28, w2, lsl #16
    EQ "\name", w28, (\colour | \glow << 8 | \waxed << 16)
.endm
; a list of n strings "a", "b", ... named messages
.macro MESSAGES n
    ADR x0, nw
    CSTR x1, "messages"
    mov w2, #8
    mov w3, #\n
    bl _nbtw_list
.irp t, a, b, c, d, e
    .if n_\t < \n
    ADR x0, nw
    mov x1, #0
    CSTR x2, "\t"
    bl _nbtw_string
    .endif
.endr
.endm
.set n_a, 0
.set n_b, 1
.set n_c, 2
.set n_d, 3
.set n_e, 4
signs:
    ENTER
    bl wipe
    PLACE 0, 3, 4, 5, S_oak_sign
    mov x19, x0
    STYLE "new sign", 0, 15, 0, 0
    LINE "new sign: empty", 0, 0, ""
    bl again
    ADR x9, bes
    ldr x19, [x9]
    mov x0, x19
    mov w1, #1
    mov w2, #2
    CSTR x3, "Hello"
    CKCALL _be_sign_set
    mov x0, x19
    mov w1, #1
    mov w2, #14
    mov w3, #1
    CKCALL _be_sign_paint
    mov x0, x19
    mov w1, #1
    CKCALL _be_sign_wax
    LINE "written", 1, 2, "Hello"
    LINE "the front stays empty", 0, 2, ""
    STYLE "painted", 1, 14, 1, 1
    bl again
    ADR x9, bes
    ldr x19, [x9]
    bl save
    HASINT "sign: waxed", "is_waxed", 1, 1
    HASNO "sign: no op features", "allow_op_features"
    CSTR x1, "back_text"
    bl get
    ADR x0, nv2
    ADR x1, nv3
    CSTR x2, "color"
    bl _nbtr_get
    ADR x0, nv2
    CSTR x1, "red"
    bl _nbtr_is
    CHECK "sign: colour", x0

    ; Horizon's sign_side_needs_exactly_four_messages: five are cut to four, two are no sign text
    bl wopen
    WBEGIN "front_text"
    MESSAGES 5
    WSTR "color", "red"
    WINT "has_glowing_text", 1, _nbtw_byte
    WEND
    WBEGIN "back_text"
    MESSAGES 2
    WSTR "color", "red"
    WINT "has_glowing_text", 1, _nbtw_byte
    WEND
    WINT "allow_op_features", 1, _nbtw_byte
    bl wclose
    mov x0, x19
    ADR x1, nv
    CKCALL _be_load
    LINE "five messages: the first", 0, 0, "a"
    LINE "five messages: the fourth", 0, 3, "d"
    STYLE "five messages: style", 0, 14, 1, 0
    LINE "two messages: empty", 1, 0, ""
    STYLE "two messages: default style", 1, 15, 0, 0
    bl save
    HASINT "sign: op features stay", "allow_op_features", 1, 1
    ; a glow that is no number spoils the side; 256 is a glow although its low byte is 0
    bl wopen
    WBEGIN "front_text"
    MESSAGES 4
    WSTR "has_glowing_text", "yes"
    WEND
    WBEGIN "back_text"
    MESSAGES 4
    WINT "has_glowing_text", 256
    WEND
    WINT "is_waxed", 256
    bl wclose
    mov x0, x19
    ADR x1, nv
    CKCALL _be_load
    LINE "bad glow: empty", 0, 0, ""
    STYLE "glow 256, waxed 256", 1, 15, 1, 0
    ; a styled line among plain ones: a list of mixed types, whose plain lines are wrapped
    bl wopen
    WBEGIN "front_text"
    ADR x0, nw
    CSTR x1, "messages"
    mov w2, #10
    mov w3, #4
    bl _nbtw_list
    WSTR "text", "bold"
    WINT "bold", 1, _nbtw_byte
    WEND
    WSTR "", "plain"
    WEND
    WSTR "text", "same as plain"
    WEND
    ADR x0, nw                      ; a list component
    CSTR x1, ""
    mov w2, #8
    mov w3, #2
    bl _nbtw_list
    ADR x0, nw
    mov x1, #0
    CSTR x2, "x"
    bl _nbtw_string
    ADR x0, nw
    mov x1, #0
    CSTR x2, "y"
    bl _nbtw_string
    WEND
    ADR x0, nw
    CSTR x1, "filtered_messages"
    mov w2, #8
    mov w3, #4
    bl _nbtw_list
.irp n, 0, 1, 2, 3
    ADR x0, nw
    mov x1, #0
    CSTR x2, "#"
    bl _nbtw_string
.endr
    WEND
    bl wclose
    mov x0, x19
    ADR x1, nv
    CKCALL _be_load
    LINE "styled line", 0, 0, "bold"
    LINE "wrapped line", 0, 1, "plain"
    LINE "bare text line", 0, 2, "same as plain"
    LINE "list line", 0, 3, "xy"
    bl again
    ADR x9, bes
    ldr x19, [x9]
    bl save
    CSTR x1, "front_text"
    bl get
    ADR x0, nv2
    ADR x1, nv3
    CSTR x2, "filtered_messages"
    bl _nbtr_get
    mov w28, w0
    EQ "filtered text stays", w28, 9
    ADR x0, nv2
    ADR x1, nv3
    CSTR x2, "messages"
    bl _nbtr_get
    ADR x0, buf
    ADR x1, nv2
    bl _nbtr_iter
    ADR x0, buf
    ADR x1, nv3
    bl _nbtr_next
    ADR x0, nv2
    ADR x1, nv3
    CSTR x2, "bold"
    bl _nbtr_get
    mov w28, w0
    EQ "the bold line stays bold", w28, 1
    ADR x0, buf
    ADR x1, nv3
    bl _nbtr_next
    ADR x0, nv3
    CSTR x1, "plain"
    bl _nbtr_is
    CHECK "the plain line is a string", x0
    ADR x0, nw
    bl _nbtw_free
    ADR x0, nw2
    bl _nbtw_free
    LEAVE
.else
; ---------------------------------------------------------------- the player's pack

; put(w0 n, w1 x, w2 y, w3 z, x4 state text) -> its BE*
put:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    stp w2, w3, [sp, #24]
    mov x0, x4
    CKCALL _st_find
    str w0, [sp, #32]
    cmp w0, #0
    cset x0, gt
    ldr w28, [sp, #16]
    CHECK "the state exists", x28
    ldp w0, w1, [sp, #16]
    ldp w2, w3, [sp, #24]
    ldr w4, [sp, #32]
    bl place
    ldp x29, x30, [sp], #48
    ret
.macro BLOCK n, x, y, z, text
    mov w0, #\n
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    CSTR x4, "minecraft:\text"
    bl put
.endm
; fill(x0 BE*, w1 slot, x2 item name, w3 count)
fill:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    str x3, [sp, #32]
    mov x0, x2
    bl _item_find
    ldr x3, [sp, #32]
    ADR x2, hand
    stp w0, w3, [x2]
    ldp x0, x1, [sp, #16]
    CKCALL _be_set_item
    ldp x29, x30, [sp], #48
    ret
.macro FILL be, slot, item, count
    mov x0, \be
    mov w1, #\slot
    CSTR x2, "minecraft:\item"
    mov w3, #\count
    bl fill
.endm
.macro HOLDS name, be, slot, item, count
    CSTR x0, "minecraft:\item"
    bl _item_find
    ldr w9, [\be, #BE_ITEMS+(\slot)*SK_SIZE]
    ldr w28, [\be, #BE_ITEMS+(\slot)*SK_SIZE+4]
    cmp w9, w0
    ccmp w28, #\count, #0, eq
    cset x0, eq
    CHECK "\name", x28
.endm
.macro STATEAT name, x, y, z, text
    CSTR x0, "minecraft:\text"
    bl _st_find
    mov w28, w0
    ADR x0, level
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    bl _lvl_get
    cmp w0, w28
    cset x0, eq
    CHECK "\name", x28
.endm
.macro KIND text, slots
    bl wipe
    BLOCK 0, 1, 2, 3, "\text"
    mov x19, x0
    cmp x0, #0
    cset x0, ne
    CHECK "\text has one", x19
    cbz x19, 78f
    FIELD "\text slots", x19, BE_NITEMS, \slots
78:
.endm
; two chests of these types at 5,5,5 and 5+dx,5,5+dz, both facing \face: \n halves
.macro PAIR face, dx, dz, n
    bl wipe
    BLOCK 0, 5, 5, 5, "chest[facing=\face,type=left,waterlogged=false]"
    mov x19, x0
    BLOCK 1, 5+(\dx), 5, 5+(\dz), "chest[facing=\face,type=right,waterlogged=false]"
    mov x20, x0
    mov x0, x19
    ADR x1, halves
    CKCALL _be_halves
    mov w28, w0
    EQ "\face \dx \dz", w28, \n
.if \n == 2
    ADR x9, halves
    ldp x10, x11, [x9]
    cmp x10, x20
    ccmp x11, x19, #0, eq
    cset x0, eq
    CHECK "\face: right half first", x10
.endif
.endm

realpack:
    ENTER
    KIND "chest", 27
    KIND "trapped_chest", 27
    KIND "barrel", 27
    KIND "dispenser", 9
    KIND "dropper", 9
    KIND "furnace", 3
    KIND "blast_furnace", 3
    KIND "smoker", 3
    KIND "hopper", 5
    KIND "shulker_box", 27
    KIND "red_shulker_box", 27
    KIND "oak_sign", 0
    KIND "oak_wall_sign", 0
    KIND "oak_hanging_sign", 0
    bl wipe
    BLOCK 0, 1, 2, 3, "stone"
    cmp x0, #0
    cset x0, eq
    CHECK "stone has none", x0
    ; ChestBlock.getConnectedDirection: a left half has its other half clockwise of its front
    PAIR north, 1, 0, 2
    PAIR north, -1, 0, 1
    PAIR east, 0, 1, 2
    PAIR east, 0, -1, 1
    PAIR south, -1, 0, 2
    PAIR south, 1, 0, 1
    PAIR west, 0, -1, 2
    PAIR west, 0, 1, 1
    ; a furnace: 200 ticks an ingot, coal for 1600
    bl wipe
    BLOCK 0, 1, 2, 3, "furnace[facing=east,lit=false]"
    mov x19, x0
    FILL x19, 0, raw_iron, 9
    FILL x19, 1, coal, 1
    TICKS x19, 1
    STATEAT "furnace: lit", 1, 2, 3, "furnace[facing=east,lit=true]"
    FIELD "furnace: coal", x19, BEF_LITTOT, 1600
    TICKS x19, 198
    HOLDS "furnace: 199 ticks", x19, 0, raw_iron, 9
    TICKS x19, 1
    HOLDS "furnace: 200 ticks", x19, 2, iron_ingot, 1
    TICKS x19, 1400
    HOLDS "furnace: eight for one coal", x19, 2, iron_ingot, 8
    TICKS x19, 1
    STATEAT "furnace: out", 1, 2, 3, "furnace[facing=east,lit=false]"
    mov x0, x19
    ADR x1, rnd
    mov x2, #0
    mov w3, #0
    CKCALL _be_furnace_xp
    sub w9, w0, #5                  ; 8 of 0.7 = 5.6: 5 or 6
    cmp w9, #1
    cset x0, ls
    CHECK "furnace: experience", x9
    ; blast furnace and smoker: 100
    bl wipe
    BLOCK 0, 1, 2, 3, "blast_furnace"
    mov x19, x0
    FILL x19, 0, raw_gold, 1
    FILL x19, 1, coal, 1
    TICKS x19, 100
    HOLDS "blast furnace: 100 ticks", x19, 2, gold_ingot, 1
    bl wipe
    BLOCK 0, 1, 2, 3, "smoker"
    mov x19, x0
    FILL x19, 0, beef, 1
    FILL x19, 1, lava_bucket, 1
    TICKS x19, 100
    HOLDS "smoker: 100 ticks", x19, 2, cooked_beef, 1
    HOLDS "smoker: the bucket stays", x19, 1, bucket, 1
    ; a hopper below a chest and above a barrel moves one each way, then waits 8 ticks
    bl wipe
    BLOCK 0, 1, 4, 3, "chest"
    mov x20, x0
    BLOCK 1, 1, 3, 3, "hopper[enabled=true,facing=down]"
    mov x19, x0
    BLOCK 2, 1, 2, 3, "barrel"
    mov x21, x0
    FILL x20, 0, cobblestone, 3
    FILL x19, 0, dirt, 2
    mov w22, #9
1:  NEXTTIME
    mov x0, x19
    bl _be_tick
    subs w22, w22, #1
    b.eq 2f
    cmp w22, #8
    b.ne 1b
    HOLDS "hopper: gave one", x21, 0, dirt, 1
    HOLDS "hopper: took one", x20, 0, cobblestone, 2
    b 1b
2:  HOLDS "hopper: again after 8", x20, 0, cobblestone, 1
    ; switched off
    bl wipe
    BLOCK 0, 1, 4, 3, "chest"
    mov x20, x0
    BLOCK 1, 1, 3, 3, "hopper[enabled=false,facing=down]"
    mov x19, x0
    FILL x20, 0, cobblestone, 3
    NEXTTIME
    mov x0, x19
    bl _be_tick
    HOLDS "hopper: switched off", x20, 0, cobblestone, 3
    ; the names _be_init looks up. From a furnace's fuel slot: buckets, not coal
    bl wipe
    BLOCK 0, 1, 4, 3, "furnace"
    mov x20, x0
    BLOCK 1, 1, 3, 3, "hopper[enabled=true,facing=down]"
    mov x19, x0
    FILL x20, 1, coal, 1
    NEXTTIME
    mov x0, x19
    bl _be_tick
    HOLDS "fuel slot: coal stays", x20, 1, coal, 1
    FILL x20, 1, bucket, 1
    str wzr, [x19, #BEH_COOLDOWN]
    NEXTTIME
    mov x0, x19
    bl _be_tick
    HOLDS "fuel slot: the bucket goes", x19, 0, bucket, 1
    ; shulker boxes do not go into shulker boxes
    bl wipe
    BLOCK 0, 1, 2, 3, "shulker_box"
    mov x19, x0
    BLOCK 1, 3, 2, 3, "chest"
    mov x20, x0
    CSTR x0, "minecraft:red_shulker_box"
    bl _item_find
    ADR x2, hand
    mov w9, #1
    stp w0, w9, [x2]
    mov x0, x19
    mov w1, #0
    CKCALL _be_accepts
    mov w28, w0
    EQ "box into box", w28, 0
    ADR x2, hand
    mov x0, x20
    mov w1, #0
    CKCALL _be_accepts
    mov w28, w0
    EQ "box into chest", w28, 1
    ADR x9, hand
    stp xzr, xzr, [x9]
    ; an item entity: not through stone, but through a beehive (does_not_block_hoppers)
    bl wipe
    BLOCK 0, 1, 3, 3, "hopper[enabled=true,facing=down]"
    mov x19, x0
    BLOCK 1, 1, 4, 3, "stone"
    ADR x20, ent
    CSTR x0, "minecraft:item"
    bl _ent_find
    str w0, [x20, #EN_TYPE]
    cmp w0, #0
    cset x0, ge
    CHECK "the item entity type", x20
    CSTR x0, "minecraft:dirt"
    bl _item_find
    mov w9, #2
    stp w0, w9, [x20, #EN_STACK]
    ADR x9, ents
    stp x20, xzr, [x9]
    NEXTTIME
    mov x0, x19
    bl _be_tick
    ldr w28, [x20, #EN_STACK+4]
    EQ "stone keeps the item out", w28, 2
    BLOCK 1, 1, 4, 3, "beehive"
    str wzr, [x19, #BEH_COOLDOWN]
    NEXTTIME
    mov x0, x19
    bl _be_tick
    HOLDS "a beehive lets it in", x19, 0, dirt, 2
    LEAVE
.endif
