; The beacon, the lectern's pages, and what the stonecutter counts as crafted: its rules in work.s and its block entity in blockent.s, over the player's pack and a small level of
; cells. Expected values worked by hand from reference/horizon: horizon-client/src/game/blocks/beacon.rs (tick_beacon,
; beacon_base, beacon_effects_on_player, effect_box_hits, confirm_beacon) and save.rs.
; Run:  TN=beacon tools/t.sh blockent work menu recipe item nbt json pack rng    (without pack: SKIP)
.include "test.inc"
.include "contract.inc"
.include "parity.inc"
.include "advance.inc"
.set LEVELS, 64
.set FIRST, 68
.set SECOND, 72
.set BEAM, 80
.set BX, 10                             ; where it stands
.set BY, 8
.set BZ, 12
.set TOP, 32                            ; the level goes from 0 to here

.zerofill __DATA,__bss,level,LVL_SIZE,4
.zerofill __DATA,__bss,vt,VT_SIZE,4
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,cells,32*32*32*4,4       ; states, y z x
.zerofill __DATA,__bss,chunk,4096,4
.zerofill __DATA,__bss,be,8,3
.zerofill __DATA,__bss,heard,32,4               ; how many sounds, the last one's id, changes
.zerofill __DATA,__bss,got,64,4                 ; how many effects, 8: their EI
.zerofill __DATA,__bss,ids,64,4                 ; sounds: ambient, activate, deactivate, power_select; speed, strength, regeneration
.zerofill __DATA,__bss,nw,32,4
.zerofill __DATA,__bss,nv,48,4
.zerofill __DATA,__bss,val,48,4
.zerofill __DATA,__bss,text,64,4
.zerofill __DATA,__bss,mn,MN_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,built,16,4                ; construct_beacon: how often, the layers
.text
.p2align 2

; cell(w1 x, w2 y, w3 z) -> x9 its place, or 0 outside. Leaf
cell:
    orr w9, w1, w2
    orr w9, w9, w3
    cmp w9, #32
    b.hs 1f
    lsl w9, w2, #10
    add w9, w9, w3, lsl #5
    add w9, w9, w1
    ADR x10, cells
    add x9, x10, w9, uxtw #2
    ret
1:  mov x9, #0
    ret
FN _lvl_get
    stp x29, x30, [sp, #-16]!
    bl cell
    mov w0, #0
    cbz x9, 1f
    ldr w0, [x9]
1:  ldp x29, x30, [sp], #16
    ret
FN _lvl_chunk
    ADR x0, chunk
    mov w9, #TOP
    str w9, [x0, #CH_MAXY]
    ret
FN _lvl_be
    ADR x9, be
    ldr x0, [x9]
    ret
FN _lvl_sound
    ADR x9, heard
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w1, [x9]
    ret
FN _lvl_be_changed
    ADR x9, heard+8
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
FN _vit_effect_add
    ADR x9, got
    ldr w10, [x9]
    ldr q0, [x1]
    add x11, x9, w10, uxtw #4
    str q0, [x11, #16]
    add w10, w10, #1
    str w10, [x9]
    ret
.irp f, _ent_in_box, _ent_remove, _xp_spawn, _lvl_event, _vit_xp_levels, _ent_drop, _lvl_set
FN \f
    mov w0, #0
    ret
.endr
FN _vit_xpseed
    ADR x0, val
    ret
FN _vit_random
    ADR x0, val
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
.macro AT what, field, value
    ldr w9, [x19, #\field]
    IS "\what", w9, #\value
.endm
.macro PUT x, y, z, block
    CSTR x0, "minecraft:\block"
    bl _st_find
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    mov w4, w0
    bl put
.endm
put:
    stp x29, x30, [sp, #-16]!
    bl cell
    str w4, [x9]
    ldp x29, x30, [sp], #16
    ret
; layer(w0 n): the n-th one of the pyramid in iron
layer:
    ENTER
    mov w19, w0
    CSTR x0, "minecraft:iron_block"
    bl _st_find
    mov w4, w0
    neg w20, w19
1:  neg w21, w19
2:  add w1, w20, #BX
    mov w9, #BY
    sub w2, w9, w19
    add w3, w21, #BZ
    bl put
    add w21, w21, #1
    cmp w21, w19
    b.le 2b
    add w20, w20, #1
    cmp w20, w19
    b.le 1b
    LEAVE
; go(w0 n): n ticks, the level's time goes with them
go:
    ENTER
    mov w20, w0
    ADR x19, level
    ADR x21, be
1:  ldr x9, [x19, #LVL_TIME]
    add x9, x9, #1
    str x9, [x19, #LVL_TIME]
    ldr x0, [x21]
    CKCALL _be_tick
    subs w20, w20, #1
    b.ne 1b
    LEAVE
; new(): nothing but a beacon with nothing under it, at tick 1 -> x19
new:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, be
    ldr x0, [x9]
    bl _be_free
    ADR x0, cells
    mov x1, #32*32*32*4
    bl _bzero
    PUT BX, BY, BZ, beacon
    CSTR x0, "minecraft:beacon"
    bl _st_find
    mov w4, w0
    ADR x0, level
    mov w1, #BX
    mov w2, #BY
    mov w3, #BZ
    CKCALL _be_create
    ADR x9, be
    str x0, [x9]
    mov x19, x0
    ADR x9, heard
    stp xzr, xzr, [x9]
    ADR x9, got
    str wzr, [x9]
    ADR x9, level
    mov x10, #1
    str x10, [x9, #LVL_TIME]
    ldp x29, x30, [sp], #16
    ret
; SECTION i, colour, height
.macro SECTION i, rgb, h
    ldr x9, [x19, #BEAM]
    ldp w10, w11, [x9, #8+\i*8]
    MOV32 w12, \rgb
    cmp w10, w12
    ccmp w11, #\h, #0, eq
    cset w0, eq
    CHECK "section \i is \rgb, \h high", xzr
.endm
.macro SECTIONS what, n
    ldr x9, [x19, #BEAM]
    mov w10, #0
    cbz x9, 9f
    ldr w10, [x9]
9:  IS "\what", w10, #\n
.endm
; HEARD what, count, which
.macro HEARD what, n, i
    ADR x9, heard
    ldp w9, w10, [x9]
    ADR x11, ids
    ldr w11, [x11, #\i*4]
    cmp w9, #\n
    ccmp w10, w11, #0, eq
    cset w0, eq
    CHECK "\what", xzr
.endm

test_beam:
    ENTER
    bl new
    AT "no slots", BE_NITEMS, 0
    mov w0, #1
    bl go
    SECTIONS "a beam at once under the sky", 1
    SECTION 0, 0xF9FFFE, 2              ; the beacon and the air above the highest block
    ; ten blocks a tick: glass at 10, 11, 20 and 21, stone nowhere
    PUT BX, 10, BZ, red_stained_glass
    PUT BX, 12, BZ, red_stained_glass
    PUT BX, 14, BZ, blue_stained_glass_pane
    PUT BX, 16, BZ, blue_stained_glass
    PUT BX, 20, BZ, bedrock
    PUT BX, 22, BZ, water
    mov w0, #1
    bl go
    SECTIONS "the old beam until the new one is seen", 1
    mov w0, #1
    bl go
    ; from the beacon: white 8-9; red pushed at 10 as the second one, 10-11; 12 the same red: higher, 12-13;
    ; then the average with blue at 14, 14-15; at 16 the average of that and blue; bedrock lets it through
    SECTIONS "white, red and two mixtures", 4
    SECTION 0, 0xF9FFFE, 2
    SECTION 1, 0xB02E26, 4
    SECTION 2, 0x763968, 2              ; (B0+3C)/2 (2E+44)/2 (26+AA)/2
    SECTION 3, 0x593E89, 8              ; 16 to 23: (76+3C)/2 (39+44)/2 (68+AA)/2
    PUT BX, 18, BZ, stone
    mov w0, #2
    bl go
    SECTIONS "stone stops it", 0
    PUT BX, 18, BZ, air
    mov w0, #2
    bl go
    SECTIONS "and air lets it go on", 4
    LEAVE

test_levels:
    ENTER
    bl new
    mov w0, #1
    bl layer
    mov w0, #78
    bl go                               ; tick 79
    AT "looked at every 80 ticks only", LEVELS, 0
    ADR x9, heard
    ldr w9, [x9]
    IS "silent", w9, #0
    mov w0, #1
    bl go
    AT "one layer", LEVELS, 1
    HEARD "it hums and starts", 2, 1
    mov w0, #2
    bl layer
    mov w0, #3
    bl layer
    mov w0, #4
    bl layer
    mov w0, #80
    bl go
    AT "four layers", LEVELS, 4
    HEARD "it only hums", 3, 0
    ADR x9, got
    ldr w9, [x9]
    IS "without powers no effect", w9, #0
    PUT BX-3, BY-3, BZ+3, dirt
    mov w0, #80
    bl go
    AT "a corner missing in the third", LEVELS, 2
    PUT BX, BY-1, BZ, air
    mov w0, #80
    bl go
    AT "nothing right under it", LEVELS, 0
    HEARD "it stops", 5, 2
    ; roofed over it does not look at its pyramid, and gives nothing
    PUT BX, BY-1, BZ, iron_block
    mov w0, #80
    bl go
    AT "two again", LEVELS, 2
    PUT BX, 20, BZ, stone
    mov w0, #160
    bl go
    AT "the layers stay as they were", LEVELS, 2
    HEARD "and nothing is heard", 7, 1
    LEAVE

; POWERS first, second: indexes into ids + 4
.macro POWERS a, b
    ADR x9, ids
    ldr w10, [x9, #16+\a*4]
    add w10, w10, #1
.ifb \b
    mov w11, #0
.else
    ldr w11, [x9, #16+\b*4]
    add w11, w11, #1
.endif
    stp w10, w11, [x19, #FIRST]
.endm
.macro AWAY x, y, z
    ldr d0, 1f
    ldr d1, 2f
    ldr d2, 3f
    ADR x9, pl
    stp d0, d1, [x9]
    str d2, [x9, #16]
    b 4f
    .p2align 3
1:  .double \x
2:  .double \y
3:  .double \z
4:
.endm
; EFFECTS what, n: that many since the last time
.macro EFFECTS what, n
    ADR x9, got
    str wzr, [x9]
    mov w0, #80
    bl go
    ADR x9, got
    ldr w9, [x9]
    IS "\what", w9, #\n
.endm
.macro EFFECT i, which, amp, ticks
    ADR x9, got+16+\i*16
    ldp w10, w11, [x9]
    ldp w12, w13, [x9, #8]
    ADR x9, ids
    ldr w9, [x9, #16+\which*4]
    cmp w9, w10
    ccmp w11, #\amp, #0, eq
    mov w14, #\ticks
    ccmp w12, w14, #0, eq
    ccmp w13, #7, #0, eq                ; ambient, particles, icon
    cset w0, eq
    CHECK "effect \i: number \which, amplifier \amp, \ticks ticks", xzr
.endm
FN _adv_num
    ADR x9, built
    ldr w10, [x9]
    cmp w0, #TR_CONSTRUCT_BEACON
    cinc w10, w10, eq
    stp w10, w1, [x9]
    ret
; BUILT: it goes on with two layers while the player is there; does it count as built by them
.macro BUILT what, x, y, z, n
    bl new
    mov w0, #1
    bl layer
    mov w0, #2
    bl layer
    AWAY \x, \y, \z
    ADR x9, built
    stp wzr, wzr, [x9]
    mov w0, #79
    bl go
    ADR x9, built
    ldr w9, [x9]
    IS "\what", w9, #\n
.endm
; beacon.rs beacon_constructed: the box from x - 10, y - 9, z - 10 to x + 10, y + 5, z + 10, here 0 to 20, -1 to 13, 2 to 22,
; against the player's, 0.3 to each side and 1.8 high
test_built:
    ENTER
    BUILT "built", 10.5, 9.0, 12.5, 1
    ADR x9, built
    ldr w9, [x9, #4]
    IS "with two layers", w9, #2
    mov w0, #160
    bl go
    ADR x9, built
    ldr w9, [x9]
    IS "once", w9, #1
    PUT BX, BY-1, BZ, air
    mov w0, #80
    bl go
    ADR x9, built
    ldr w9, [x9]
    IS "not when it stops", w9, #1
    BUILT "east in", 20.29, 9.0, 12.5, 1
    BUILT "east out", 20.31, 9.0, 12.5, 0
    BUILT "west in", -0.29, 9.0, 12.5, 1
    BUILT "west out", -0.31, 9.0, 12.5, 0
    BUILT "above in", 10.5, 12.9, 12.5, 1
    BUILT "above, at the edge", 10.5, 13.0, 12.5, 0
    BUILT "below in", 10.5, -2.79, 12.5, 1
    BUILT "below out", 10.5, -2.81, 12.5, 0
    BUILT "south in", 10.5, 9.0, 22.29, 1
    BUILT "south out", 10.5, 9.0, 22.31, 0
    BUILT "north in", 10.5, 9.0, 1.71, 1
    BUILT "north out", 10.5, 9.0, 1.69, 0
    ADR x9, level
    str wzr, [x9, #LVL_AUTH]
    BUILT "a server says it itself", 10.5, 9.0, 12.5, 0
    ADR x9, level
    mov w10, #1
    str w10, [x9, #LVL_AUTH]
    AWAY 10.5, 9.0, 12.5
    LEAVE
test_effects:
    ENTER
    bl new
    mov w0, #1
    bl layer
    AWAY 10.5, 9.0, 12.5
    mov w0, #79
    bl go
    POWERS 0
    EFFECTS "speed", 1
    EFFECT 0, 0, 0, 220                 ; (9 + 2) * 20
    ; the box: 20 around the block at one layer, his own 0.3 more
    AWAY 31.29, 9.0, 12.5
    EFFECTS "just inside", 1
    AWAY 31.31, 9.0, 12.5
    EFFECTS "just outside", 0
    AWAY -10.29, 9.0, 12.5
    EFFECTS "just inside, west", 1
    AWAY -10.31, 9.0, 12.5
    EFFECTS "just outside, west", 0
    AWAY 10.5, 60.9, 12.5               ; 8 + 1 + 20 + 32
    EFFECTS "as high as the level is tall", 1
    AWAY 10.5, 61.0, 12.5
    EFFECTS "not at the edge", 0
    AWAY 10.5, -13.7, 12.5              ; his head at -11.9
    EFFECTS "his head in it from below", 1
    AWAY 10.5, -13.81, 12.5
    EFFECTS "not deeper", 0
    AWAY 10.5, -13.7, 12.5
    ADR x9, pl
    mov w10, #PF_SNEAK
    str w10, [x9, #PL_FLAGS]
    EFFECTS "sneaking he is lower", 0
    ADR x9, pl
    str wzr, [x9, #PL_FLAGS]
    AWAY 10.5, 9.0, 12.5
    ; four layers: the second power
    mov w0, #2
    bl layer
    mov w0, #3
    bl layer
    POWERS 0, 2
    EFFECTS "three layers give one", 1
    EFFECT 0, 0, 0, 300
    mov w0, #4
    bl layer
    EFFECTS "four give both", 2
    EFFECT 0, 0, 0, 340
    EFFECT 1, 2, 0, 340
    POWERS 1, 1
    EFFECTS "the same twice is one", 1
    EFFECT 0, 1, 1, 340
    ADR x9, level
    str wzr, [x9, #LVL_AUTH]
    ADR x9, heard
    str wzr, [x9]
    EFFECTS "a server gives them itself", 0
    ADR x9, heard
    ldr w9, [x9]
    IS "and makes the sounds", w9, #0
    mov w10, #1
    ADR x9, level
    str w10, [x9, #LVL_AUTH]
    LEAVE

test_save:
    ENTER
    bl new
    mov w0, #1
    bl layer
    mov w0, #79
    bl go
    POWERS 1, 2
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
.irp k, primary_effect, secondary_effect
    ADR x0, val
    ADR x1, nv
    CSTR x2, "\k"
    bl _nbtr_get
    ADR x0, val
    ADR x1, text
    mov x2, #64
    bl _nbtr_str
    ADR x0, text
.ifc \k, primary_effect
    CSTR x1, "minecraft:strength"
.else
    CSTR x1, "minecraft:regeneration"
.endif
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    CHECK "\k", xzr
.endr
    ADR x0, val
    ADR x1, nv
    CSTR x2, "Levels"
    bl _nbtr_get
    ADR x0, val
    bl _nbtr_int
    IS "Levels", w0, #1
    ADR x0, val
    ADR x1, nv
    CSTR x2, "Items"
    bl _nbtr_get
    IS "no items", w0, #0
    ldp w21, w22, [x19, #FIRST]
    mov x0, x19
    ADR x1, nv
    CKCALL _be_load
    ldp w9, w10, [x19, #FIRST]
    cmp w9, w21
    ccmp w10, w22, #0, eq
    cset w0, eq
    CHECK "both powers are back", xzr
    AT "the layers are counted anew", LEVELS, 0
    SECTIONS "no beam yet", 0
    ADR x9, level
    mov x10, #1
    str x10, [x9, #LVL_TIME]
    mov w0, #1
    bl go
    SECTIONS "and there it is", 1
    mov x0, x20
    bl _nbtw_free
    LEAVE

test_menu:
    ENTER
    bl new
    mov w0, #1
    bl layer
    mov w0, #79
    bl go
    ADR x20, mn
    CSTR x0, "minecraft:emerald"
    bl _item_find
    mov w1, w0
    mov w2, #3
    ADR x0, iv
    bl _item_set
    mov x0, x20
    mov w1, #MK_BEACON
    ADR x2, iv
    mov x3, x19
    ADR x4, level
    CKCALL _menu_open
    CHECK "it opens", xzr
    ldr w9, [x20, #MN_NSLOTS]
    IS "with 37 slots", w9, #37
    mov x0, x20
    CKCALL _menu_changed
    ldp w9, w10, [x20, #MN_DATA]
    cmp w9, #1
    ccmp w10, #0, #0, eq
    cset w0, eq
    CHECK "one layer, no power", xzr
.macro ACT what, a, b, yes
    ADR x9, ids
    ldr w2, [x9, #16+\a*4]
    add w2, w2, #1
    mov w3, #0
.if \b >= 0
    ldr w3, [x9, #16+\b*4]
    add w3, w3, #1
.endif
    mov x0, x20
    mov w1, #33                         ; UA_BEACON
    CKCALL _work_action
    IS "\what", w0, #\yes
.endm
    ACT "not without payment", 0, -1, 0
    mov x0, x20                         ; one emerald: right click after picking all up
    mov w1, #28
    mov w2, #0
    mov w3, #0
    CKCALL _menu_click
    mov x0, x20
    mov w1, #0
    mov w2, #1
    mov w3, #0
    CKCALL _menu_click
    mov x0, x20
    mov w1, #28
    mov w2, #0
    mov w3, #0
    CKCALL _menu_click
    ldr x9, [x20, #MN_SLOTS+MS_STACK]
    ldr w9, [x9, #SK_COUNT]
    IS "one emerald is in", w9, #1
    ACT "strength needs three layers", 1, -1, 0
    ADR x9, heard
    stp wzr, wzr, [x9]
    str wzr, [x9, #8]
    ACT "speed is taken", 0, -1, 1
    HEARD "it answers", 1, 3
    ADR x9, heard
    ldr w9, [x9, #8]
    IS "and is saved", w9, #1
    ADR x9, ids
    ldr w9, [x9, #16]
    add w9, w9, #1
    ldp w10, w11, [x19, #FIRST]
    cmp w10, w9
    ccmp w11, #0, #0, eq
    cset w0, eq
    CHECK "the block has it", xzr
    ldr x9, [x20, #MN_SLOTS+MS_STACK]
    ldr w9, [x9, #SK_COUNT]
    IS "the emerald is gone", w9, #0
    ; what lies in it when it closes comes back
    mov x0, x20
    mov w1, #28
    mov w2, #1
    mov w3, #0
    CKCALL _menu_click                  ; half of two
    mov x0, x20
    mov w1, #0
    mov w2, #0
    mov w3, #0
    CKCALL _menu_click
    mov x0, x20
    CKCALL _menu_close
    ADR x9, iv
    ldr w9, [x9, #SK_COUNT]
    IS "two are left", w9, #2
    ADR x0, iv
    bl _inv_clear
    LEAVE

; the lectern: menu.rs lectern_button and set_data, books.rs lectern_menu_done
.section __TEXT,__const
.macro NAME t, k
    .byte \t, 0, 8f-7f
7:  .ascii "\k"
8:
.endm
.macro STR k, v
    NAME 8, "\k"
    .byte 0, 6f-5f
5:  .ascii "\v"
6:
.endm
; LECT label, page or nothing, pages of its book
.macro LECT label, page
\label:
    .byte 10, 0, 0
    STR id, "minecraft:lectern"
    NAME 10, "Book"
    STR id, "minecraft:written_book"
    NAME 3, "count"
    .byte 0, 0, 0, 1
    NAME 10, "components"
    NAME 10, "minecraft:written_book_content"
    NAME 9, "pages"
    .byte 8, 0, 0, 0, 3
    .irp t, a, b, c
    .byte 0, 1
    .ascii "\t"
    .endr
    .byte 0, 0, 0                       ; the content, the components, the book
.ifnb \page
    NAME 3, "Page"
    .byte 0, 0, 0, \page
.endif
    STR extra, "kept"
    .byte 0
\label\()_end:
.endm
    LECT lect_mid, 1
    LECT lect_none
.zerofill __DATA,__bss,pulses,16,4              ; pages turned, books put or taken, what about the last one
.zerofill __DATA,__bss,book,SK_SIZE,4
.text
.p2align 2
FN _blk_page
    ADR x9, pulses
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
FN _blk_book
    ADR x9, pulses
    ldr w10, [x9, #4]
    add w10, w10, #1
    stp w10, w4, [x9, #4]
    ret
.macro PRESS what, button, yes, page
    mov x0, x19
    mov w1, #\button
    mov w2, #0
    ADR x3, book
    CKCALL _work_lectern
    IS "\what", w0, #\yes
    mov x0, x19
    ADR x1, book
    CKCALL _work_lectern_book
    cmp w0, #\page
    ccmp w1, #3, #0, eq
    cset w20, eq
    ADR x0, book
    bl _item_clear
    mov w0, w20
    CHECK "\what: page \page of 3", xzr
.endm
.macro PULSES what, n
    ADR x9, pulses
    ldr w9, [x9]
    IS "\what", w9, #\n
.endm
lectern:                                ; x0 its NBT, x1 the end -> x19
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl new
    CSTR x0, "minecraft:lectern"
    bl _st_find
    mov w4, w0
    ADR x0, level
    mov w1, #BX
    mov w2, #BY
    mov w3, #BZ
    bl _be_create
    mov x19, x0
    ADR x0, nv
    ldp x1, x2, [sp, #16]
    sub x2, x2, x1
    bl _nbtr_root
    CHECK "the lectern is NBT", xzr
    mov x0, x19
    ADR x1, nv
    bl _be_load
    ADR x9, pulses
    stp xzr, xzr, [x9]
    ldp x29, x30, [sp], #32
    ret
test_lectern:
    ENTER
    ADR x0, lect_mid
    ADR x1, lect_mid_end
    bl lectern
    PRESS "forward", 2, 1, 2
    PRESS "not behind the last", 2, 1, 2
    PULSES "only a turned page is heard", 1
    PRESS "back", 1, 1, 1
    PRESS "to the first", 100, 1, 0
    PRESS "not before it", 1, 1, 0
    PRESS "far too far", 150, 1, 2
    PULSES "four pages turned", 4
    PRESS "no such button", 7, 0, 2
    PRESS "taking needs the right to build", 3, 0, 2
    mov x0, x19
    mov w1, #3
    mov w2, #1
    ADR x3, book
    CKCALL _work_lectern
    IS "the book comes out", w0, #1
    CSTR x0, "minecraft:written_book"
    bl _item_find
    ADR x9, book
    ldp w9, w10, [x9]
    cmp w0, w9
    ccmp w10, #1, #0, eq
    cset w0, eq
    CHECK "it is the book", xzr
    ADR x0, book
    CKCALL _item_clear
    ADR x9, pulses
    ldp w9, w10, [x9, #4]
    cmp w9, #1
    ccmp w10, #0, #0, eq
    cset w0, eq
    CHECK "the block is told", xzr
    mov x0, x19
    ADR x1, book
    CKCALL _work_lectern_book
    IS "no book any more", w0, #-1
    ; what else was saved with it is still there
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
    CHECK "it is NBT still", xzr
    ADR x0, val
    ADR x1, nv
    CSTR x2, "extra"
    bl _nbtr_get
    IS "extra is kept", w0, #8
    ADR x0, val
    ADR x1, nv
    CSTR x2, "Page"
    bl _nbtr_get
    IS "Page is gone", w0, #0
    mov x0, x20
    bl _nbtw_free
    mov x0, x19
    bl _be_free
    ADR x0, lect_none
    ADR x1, lect_none_end
    bl lectern
    PRESS "without a page it is the first", 1, 1, 0
    PRESS "and can be turned", 2, 1, 1
    PRESS "again", 2, 1, 2
    mov x0, x19
    bl _be_free
    LEAVE

; ItemStack.onCraftedBy (menu/moves.rs crafted_by): a taken result counts, one that shift-click put away does not
.zerofill __DATA,__bss,made,16,4                ; how often, the item, how many
FN _stat_crafted
    ADR x9, made
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w0, [x9]
    str w1, [x9, #8]
    ret
.macro CLICK slot, button, kind
    mov x0, x20
    mov w1, #\slot
    mov w2, #\button
    mov w3, #\kind
    CKCALL _menu_click
.endm
.macro MADE what, n
    ADR x9, made
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    cmp w10, #\n
    ccmp w11, w21, #0, eq
    ccmp w12, w22, #0, eq
    cset w0, eq
    CHECK "\what", xzr
.endm
test_crafted:
    ENTER
    ADR x20, mn
    CSTR x0, "minecraft:stone"
    bl _item_find
    mov w1, w0
    mov w2, #3
    ADR x0, iv
    bl _item_set
    mov x0, x20
    mov w1, #MK_STONECUTTER
    ADR x2, iv
    mov x3, #0
    ADR x4, level
    CKCALL _menu_open
    CHECK "the stonecutter opens", xzr
    CLICK 29, 0, 0
    CLICK 0, 0, 0
    mov x0, x20
    mov w1, #31                         ; UA_BUTTON
    mov w2, #0
    CKCALL _work_action
    ldr x9, [x20, #MN_SLOTS+16+MS_STACK]
    ldp w21, w22, [x9]
    cmp w22, #0
    cset w0, gt
    CHECK "it makes something", xzr
    CLICK 1, 0, 0
    MADE "taken with the mouse", 1
    CLICK 20, 0, 0
    CLICK 1, 5, 2                       ; key 6
    MADE "taken with a number key", 2
    CLICK 1, 0, 1
    MADE "shift-click counts nothing that fits", 2
    ldr x9, [x20, #MN_SLOTS+MS_STACK]
    ldr w9, [x9, #SK_COUNT]
    IS "all the stone is used", w9, #0
    mov x0, x20
    CKCALL _menu_close
    ADR x0, iv
    bl _inv_clear
    LEAVE

FN _main
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP beacon: no build/pack/26.4.1.pack"
    bl _puts
    b 9f
1:  bl _recipe_init
    bl _be_init
    ADR x0, vt
    mov x1, #0
    CKCALL _work_init
    cmp w0, #0
    cset w0, eq
    CHECK "work starts", xzr
    ADR x0, pl
    CKCALL _work_enter
    ADR x19, level
    mov w9, #TOP
    mov w10, #1
    str w9, [x19, #LVL_HEIGHT]
    str w9, [x19, #LVL_DHEIGHT]
    str w10, [x19, #LVL_AUTH]
    ADR x19, ids
.irp s, ambient, activate, deactivate, power_select
    CSTR x0, "minecraft:block.beacon.\s"
    bl _snd_find
    str w0, [x19], #4
.endr
.irp s, speed, strength, regeneration
    CSTR x0, "minecraft:\s"
    bl _eff_find
    str w0, [x19], #4
.endr
    bl test_beam
    bl test_levels
    bl test_effects
    bl test_built
    bl test_save
    bl test_menu
    bl test_lectern
    bl test_crafted
9:  CSTR x0, "beacon"
    bl _t_done
    LEAVE
