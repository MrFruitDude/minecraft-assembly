; The brewing stand: its rules in work.s and its block entity in blockent.s, over the player's pack and one block of
; a level. Expected values worked by hand from reference/horizon: crates/horizon-client-render/src/brewing.rs and
; game/blocks/stations/brewing_tick_tests.rs.
; Run:  TN=brew tools/t.sh blockent work menu recipe item nbt json pack rng    (without pack: SKIP)
.include "test.inc"
.include "contract.inc"
.include "parity.inc"
.set TIME, 64
.set FUEL, 68
.set TOTAL, 72
.set TOTALFUEL, 76
.set SPEED, 80
.set NW_BUF, 0
.set NW_LEN, 8

.zerofill __DATA,__bss,level,LVL_SIZE,4
.zerofill __DATA,__bss,vt,VT_SIZE,4
.zerofill __DATA,__bss,cell,16,4        ; the state at the stand, 1 = asked elsewhere
.zerofill __DATA,__bss,be,16,4          ; the stand, the hopper under it
.zerofill __DATA,__bss,dropped,SK_SIZE,4
.zerofill __DATA,__bss,counts,32,4      ; drops, events, last event, changes
.zerofill __DATA,__bss,want,SK_SIZE,4
.zerofill __DATA,__bss,nw,32,4
.zerofill __DATA,__bss,nv,48,4
.zerofill __DATA,__bss,slots,64,4
.zerofill __DATA,__bss,mn,MN_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4

.section __DATA,__const
.p2align 3
.macro POTION label, name
    .section __TEXT,__const
9:  .byte 8, 0, 6
    .ascii "potion"
    .byte 0, 8f-7f
7:  .ascii "minecraft:\name"
8:  .byte 0
6:
    .section __DATA,__const
    .p2align 3
\label:
    .quad contents, 9b, 6b-9b
    .long 10, 0
.endm
    POTION water, water
    POTION awkward, awkward
    POTION swift, swiftness
    .section __TEXT,__cstring,cstring_literals
contents: .asciz "minecraft:potion_contents"
.text
.p2align 2

FN _lvl_get
    ADR x9, cell
    ldr w0, [x9]
    ret
FN _lvl_set
    ADR x9, cell
    str w4, [x9]
    ret
FN _lvl_be
    ADR x9, be
    ldp x0, x10, [x9]
    cmp w2, #64
    csel x0, x0, x10, eq
    ret
FN _ent_drop
    ADR x9, counts
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ADR x0, dropped
    b _item_copy
FN _lvl_event
    ADR x9, counts+4
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w1, [x9]
    ret
changed:
    ADR x9, counts+12
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
.irp f, _lvl_chunk, _vit_effect_add, _lvl_be_changed, _ent_in_box, _ent_remove, _xp_spawn, _lvl_sound, _vit_xp_levels
FN \f
    mov w0, #0
    ret
.endr
FN _vit_xpseed
    ADR x0, counts+16
    ret
FN _vit_random
    ADR x0, counts+16
    ret
.weak_definition _ent_find
FN _ent_find
    mov w0, #0
    ret

.macro IS what, reg, value
    cmp \reg, \value
    cset w0, eq
    CHECK "\what", xzr
.endm
; PUT slot, item, count, potion
.macro PUT slot, item, n, potion
    CSTR x0, "minecraft:\item"
    bl _item_find
    mov w1, w0
    mov w2, #\n
    add x0, x19, #BE_ITEMS+\slot*SK_SIZE
    bl _item_set
.ifnb \potion
    add x0, x19, #BE_ITEMS+\slot*SK_SIZE
    ADR x1, \potion
    mov w2, #1
    bl _work_edit
.endif
.endm
; HAS slot, item, count, potion
.macro HAS slot, item, n, potion
    CSTR x0, "minecraft:\item"
    bl _item_find
    mov w1, w0
    mov w2, #\n
    ADR x0, want
    bl _item_set
.ifnb \potion
    ADR x0, want
    ADR x1, \potion
    mov w2, #1
    bl _work_edit
.endif
    ADR x0, want
    add x1, x19, #BE_ITEMS+\slot*SK_SIZE
    bl _item_same
    ldr w9, [x19, #BE_ITEMS+\slot*SK_SIZE+SK_COUNT]
    cmp w9, #\n
    csel w0, w0, wzr, eq
    CHECK "slot \slot has \n \item \potion", xzr
.endm
.macro EMPTY slot
    add x0, x19, #BE_ITEMS+\slot*SK_SIZE
    bl _item_empty
    CHECK "slot \slot is empty", xzr
.endm
.macro AT what, field, value
    ldr w9, [x19, #\field]
    IS "\what", w9, #\value
.endm

; ticks(w0 n) of the stand
ticks:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x20, [sp, #16]
    mov w20, w0
1:  mov x0, x19
    CKCALL _be_tick
    subs w20, w20, #1
    b.ne 1b
    ldr x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; a new empty stand -> x19
new:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, be
    ldr x0, [x9]
    bl _be_free
    CSTR x0, "minecraft:brewing_stand"
    bl _st_find
    ADR x9, cell
    str w0, [x9]
    mov w4, w0
    ADR x0, level
    mov w1, #5
    mov w2, #64
    mov w3, #5
    CKCALL _be_create
    ADR x9, be
    str x0, [x9]
    mov x19, x0
    ADR x9, counts
    stp xzr, xzr, [x9]
    ldp x29, x30, [sp], #16
    ret
; shows(cstr property) -> 1 when the block says true
shows:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x1, x0
    ADR x9, cell
    ldr w0, [x9]
    bl _st_get_str
    CSTR x1, "true"
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret

; two water bottles and nether wart, from the powder to the potions
test_brew:
    ENTER
    bl new
    ldr w9, [x19, #BE_NITEMS]
    IS "five slots", w9, #5
    PUT 0, potion, 1, water
    PUT 2, potion, 1, water
    PUT 3, nether_wart, 3
    PUT 4, blaze_powder, 2
    mov w0, #1
    bl ticks
    AT "the powder gave 20, one is used", FUEL, 19
    AT "of 20", TOTALFUEL, 20
    AT "400 ticks to go", TIME, 400
    AT "of 400", TOTAL, 400
    HAS 4, blaze_powder, 1
    CSTR x0, "has_bottle_0"
    bl shows
    CHECK "bottle 0 is seen", xzr
    CSTR x0, "has_bottle_1"
    bl shows
    eor w0, w0, #1
    CHECK "bottle 1 is not", xzr
    CSTR x0, "has_bottle_2"
    bl shows
    CHECK "bottle 2 is seen", xzr
    mov w0, #399
    bl ticks
    AT "one tick to go", TIME, 1
    HAS 0, potion, 1, water
    HAS 3, nether_wart, 3
    ADR x9, counts
    ldr w9, [x9, #4]
    IS "nothing heard yet", w9, #0
    mov w0, #1
    bl ticks
    HAS 0, potion, 1, awkward
    EMPTY 1
    HAS 2, potion, 1, awkward
    HAS 3, nether_wart, 2
    ADR x9, counts
    ldp w20, w21, [x9, #4]
    IS "one level event", w20, #1
    MOV32 w9, 1035
    IS "the brewing sound", w21, w9
    mov w0, #5
    bl ticks
    AT "wart does nothing to them", TIME, 0
    AT "and takes no fuel", FUEL, 19
    ; sugar makes swiftness
    PUT 3, sugar, 1
    mov w0, #401
    bl ticks
    HAS 0, potion, 1, swift
    HAS 2, potion, 1, swift
    EMPTY 3
    AT "another use", FUEL, 18
    ADR x9, counts
    ldr w9, [x9]
    IS "nothing fell", w9, #0
    ; an idle stand does not keep its chunk busy
    ADR x9, counts+12
    str wzr, [x9]
    mov w0, #10
    bl ticks
    ADR x9, counts+12
    ldr w9, [x9]
    IS "it rests", w9, #0
    LEAVE

; what stops a brew
test_stop:
    ENTER
    bl new
    PUT 0, potion, 1, water
    PUT 3, nether_wart, 1
    PUT 4, blaze_powder, 1
    mov w0, #10
    bl ticks
    AT "running", TIME, 391
    EMPTY 4
    PUT 3, redstone, 1                  ; also a recipe: mundane
    mov w0, #1
    bl ticks
    AT "another ingredient stops it", TIME, 0
    mov w0, #1
    bl ticks
    AT "and it begins again", TIME, 400
    AT "for another use", FUEL, 18
    add x0, x19, #BE_ITEMS
    bl _item_clear
    mov w0, #1
    bl ticks
    AT "no bottle, no brew", TIME, 0
    CSTR x0, "has_bottle_0"
    bl shows
    eor w0, w0, #1
    CHECK "and the block shows none", xzr
    ; the speed of the fuel
    PUT 0, potion, 1, water
    fmov s0, #3.0
    str s0, [x19, #SPEED]
    mov w0, #1
    bl ticks
    AT "400 / 3 upwards", TIME, 134
    ; without fuel nothing begins
    bl new
    PUT 0, potion, 1, water
    PUT 3, nether_wart, 1
    mov w0, #3
    bl ticks
    AT "no fuel", TIME, 0
    HAS 3, nether_wart, 1
    LEAVE

; dragon's breath leaves its bottle
test_rest:
    ENTER
    bl new
    PUT 0, splash_potion, 1, awkward
    PUT 3, dragon_breath, 2
    mov w9, #5
    mov w10, #1
    str w9, [x19, #FUEL]
    str w10, [x19, #TIME]
    mov w0, #1
    bl ticks
    HAS 0, lingering_potion, 1, awkward
    HAS 3, dragon_breath, 1
    ADR x9, counts
    ldr w9, [x9]
    IS "a bottle fell", w9, #1
    CSTR x0, "minecraft:glass_bottle"
    bl _item_find
    ADR x9, dropped
    ldp w9, w10, [x9]
    cmp w9, w0
    ccmp w10, #1, #0, eq
    cset w0, eq
    CHECK "one of glass", xzr
    PUT 0, splash_potion, 1, awkward
    mov w10, #1
    str w10, [x19, #TIME]
    mov w0, #1
    bl ticks
    HAS 3, glass_bottle, 1
    ADR x9, counts
    ldr w9, [x9]
    IS "the last one's stays", w9, #1
    LEAVE

; hoppers
test_slots:
    ENTER
    bl new
.macro FACE what, face, n, list:vararg
    mov x0, x19
    mov w1, #\face
    ADR x2, slots
    CKCALL _be_face_slots
    cmp w0, #\n
    ADR x9, slots
    ldr w9, [x9]
.if \n == 1
    and w9, w9, #0xff
.endif
    MOV32 w10, \list
    ccmp w9, w10, #0, eq
    cset w0, eq
    CHECK "\what", xzr
.endm
    FACE "from above the ingredient", 1, 1, 3
    FACE "below all but the fuel", 0, 4, 0x03020100
    FACE "north the bottles and fuel", 2, 4, 0x04020100
    FACE "east too", 5, 4, 0x04020100
.macro TAKES what, slot, item, yes, potion
    CSTR x0, "minecraft:\item"
    bl _item_find
    mov w1, w0
    mov w2, #1
    ADR x0, want
    bl _item_set
    mov x0, x19
    mov w1, #\slot
    ADR x2, want
    CKCALL _be_accepts
    cmp w0, #\yes
    cset w0, eq
    CHECK "\what", xzr
.endm
    TAKES "a bottle", 0, glass_bottle, 1
    TAKES "a potion", 1, potion, 1
    TAKES "no dirt", 2, dirt, 0
    TAKES "wart on top", 3, nether_wart, 1
    TAKES "no dirt on top", 3, dirt, 0
    TAKES "powder on top", 3, blaze_powder, 1
    TAKES "powder as fuel", 4, blaze_powder, 1
    TAKES "wart is no fuel", 4, nether_wart, 0
    PUT 0, potion, 1, water
    TAKES "one bottle a slot", 0, glass_bottle, 0
    ; a hopper below: the wart stays, bottles go one by one
    CSTR x0, "minecraft:hopper"
    bl _st_find
    mov w4, w0
    ADR x0, level
    mov w1, #5
    mov w2, #63
    mov w3, #5
    CKCALL _be_create
    mov x21, x0
    ADR x9, be
    str x0, [x9, #8]
    PUT 3, nether_wart, 2
    CSTR x0, "minecraft:hopper"         ; its state is asked of the level
    bl _st_find
    ADR x9, cell
    ldr w22, [x9]
    str w0, [x9]
    mov w23, #20
1:  mov x0, x21
    CKCALL _be_tick
    subs w23, w23, #1
    b.ne 1b
    ADR x9, cell
    str w22, [x9]
    EMPTY 0
    HAS 3, nether_wart, 2
    PUT 3, glass_bottle, 1
    CSTR x0, "minecraft:hopper"
    bl _st_find
    ADR x9, cell
    str w0, [x9]
    mov w23, #20
2:  mov x0, x21
    CKCALL _be_tick
    subs w23, w23, #1
    b.ne 2b
    EMPTY 3
    ADR x9, be
    ldr x0, [x9, #8]
    str xzr, [x9, #8]
    bl _be_free
    LEAVE

; saved in the middle of a brew, and read back
test_save:
    ENTER
    bl new
    PUT 1, potion, 1, water
    PUT 3, nether_wart, 1
    PUT 4, blaze_powder, 3
    mov w0, #100
    bl ticks
    ADR x20, nw
    mov x0, x20
    bl _nbtw_init
    mov x0, x19
    mov x1, x20
    CSTR x2, ""
    CKCALL _be_write
    ADR x0, nv
    ldp x1, x2, [x20]
    bl _nbtr_root
    CHECK "it is NBT", xzr
.irp k, BrewTime, total_brew_time, Fuel, total_fuel
    ADR x0, slots
    ADR x1, nv
    CSTR x2, "\k"
    bl _nbtr_get
    mov w21, w0
    ADR x0, slots
    bl _nbtr_int
    cmp w21, #3
    csinv w0, w0, wzr, eq
.ifc \k, BrewTime
    IS "BrewTime", w0, #301
.endif
.ifc \k, total_brew_time
    IS "total_brew_time", w0, #400
.endif
.ifc \k, Fuel
    IS "Fuel", w0, #19
.endif
.ifc \k, total_fuel
    IS "total_fuel", w0, #20
.endif
.endr
    bl new
    mov x0, x19
    ADR x1, nv
    CKCALL _be_load
    AT "the time is back", TIME, 301
    AT "the fuel is back", FUEL, 19
    ldr s0, [x19, #SPEED]
    fmov s1, #1.0
    fcmp s0, s1
    cset w0, eq
    CHECK "the speed is back", xzr
    HAS 1, potion, 1, water
    mov w0, #301
    bl ticks
    HAS 1, potion, 1, awkward
    HAS 4, blaze_powder, 2
    ; written again after loading: nothing twice
    mov x0, x20
    bl _nbtw_free
    mov x0, x20
    bl _nbtw_init
    mov x0, x19
    mov x1, x20
    CSTR x2, ""
    CKCALL _be_write
    ADR x0, nv
    ldp x1, x2, [x20]
    bl _nbtr_root
    ADR x21, slots
    mov w22, #0
    mov x0, x21
    ADR x1, nv
    bl _nbtr_iter
1:  mov x0, x21
    ADR x1, dropped-0
    ADR x1, want
    sub sp, sp, #64
    mov x1, sp
    bl _nbtr_next
    add sp, sp, #64
    cbz w0, 2f
    add w22, w22, #1
    b 1b
2:  ; id x y z keepPacked Items, five of its own, components
    IS "twelve entries", w22, #12
    mov x0, x20
    bl _nbtw_free
    LEAVE

; the menu over the block
test_menu:
    ENTER
    bl new
    PUT 0, potion, 1, water
    PUT 3, nether_wart, 1
    PUT 4, blaze_powder, 1
    mov w0, #1
    bl ticks
    ADR x20, mn
    mov x0, x20
    mov w1, #MK_BREWING
    ADR x2, iv
    mov x3, x19
    ADR x4, level
    CKCALL _menu_open
    CHECK "the menu opens", xzr
    mov x0, x20
    CKCALL _menu_changed
    ldp w9, w10, [x20, #MN_DATA]
    cmp w9, #400
    mov w11, #19
    ccmp w10, w11, #0, eq
    cset w0, eq
    CHECK "it shows time and fuel", xzr
    mov x0, x20
    mov w1, #0
    mov w2, #0
    mov w3, #1                          ; shift click on the bottle
    CKCALL _menu_click
    EMPTY 0
    mov x0, x20
    CKCALL _menu_close
    HAS 3, nether_wart, 1
    ADR x0, iv
    bl _inv_clear
    LEAVE

FN _main
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP brew: no build/pack/26.4.1.pack"
    bl _puts
    b 9f
1:  bl _recipe_init
    bl _be_init
    ADR x9, _be_changed_fn
    ADR x10, changed
    str x10, [x9]
    ADR x0, vt
    mov x1, #0
    CKCALL _work_init
    cmp w0, #0
    cset w0, eq
    CHECK "work starts", xzr
    bl test_brew
    bl test_stop
    bl test_rest
    bl test_slots
    bl test_save
    bl test_menu
9:  CSTR x0, "brew"
    bl _t_done
    LEAVE
