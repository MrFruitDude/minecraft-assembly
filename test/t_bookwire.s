; Test of bookwire.s with book.s and play.s: the recipe book packets of the recorded server sessions, packets
; made here with every kind of slot display, damaged ones, and the bytes of our two answers.
;   TN=bookwire tools/t.sh bookwire book screens gui text assets font json pack item menu recipe options nbt rng model gfx play netbuf entity ../test/stub_piston chunkwire jmath ../test/stub_gui ../test/stub_level
; needs the player's install, build/pack/26.4.1.pack and build/fixtures2 (SKIP without).
.include "test.inc"
.include "parity.inc"
.include "../../test/stub_net.s"
.set UI_MENU, 16
.set WB_SIZE, 32
.zerofill __DATA,__bss,fields,128*8,4
.zerofill __DATA,__bss,w,WB_SIZE,4
.zerofill __DATA,__bss,mn,MN_SIZE,4
.zerofill __DATA,__bss,sk,SK_SIZE,4
.zerofill __DATA,__bss,seen,8192,4
.zerofill __DATA,__bss,npk,4,2
.zerofill __DATA,__bss,pcb,1024,4          ; room for play.s's PCB, all empty
.zerofill __DATA,__bss,ent,4*5,2            ; item, then its category's number

.macro EQ name, r, v
    mov w10, \r
    mov w9, #\v
    cmp w10, w9
    cset x0, eq
    CHECK "\name", x10
.endm
.macro W fn, v
    ADR x0, w
    MOV32 w1, \v
    bl _nw_\fn
.endm
.macro WR fn, r
    mov w1, \r
    ADR x0, w
    bl _nw_\fn
.endm
.macro BEGIN n
    ADR x0, w
    bl _nw_reset
    W varint, \n
.endm
; HEAD id: display number and a shapeless recipe without ingredients: the result comes next
.macro HEAD id
    W varint, \id
    W varint, 0
    W varint, 0
.endm
; TAIL flags: station, group, category of the oak planks, no requirements
.macro TAIL flags, cat=1
    W varint, 0
    W varint, 0
    ADR x9, ent
    ldr w9, [x9, #4*\cat]
    WR varint, w9
    W bool, 0
    W u8, \flags
.endm
.macro FEED id, name
    mov w0, #\id
    bl feed
    CHECK "\name", x0
.endm

.zerofill __DATA,__bss,toasts,4,2           ; how often recipes were told
.zerofill __DATA,__bss,toast_n,4,2          ; how many the last time
.zerofill __DATA,__bss,toast_r,64*4,2       ; the first of them
.macro TOLD name, times, n
    ADR x9, toasts
    ldr w9, [x9]
    ADR x10, toast_n
    ldr w10, [x10]
    cmp w9, #\times
    ccmp w10, #\n, #0, eq
    cset x0, eq
    orr x9, x10, x9, lsl #32
    CHECK "\name", x9
.endm

.text
.p2align 2
; itemwire.s is for the packets with items, none of ours has one
.globl _iw_item, _iw_net
_iw_item:
_iw_net:
    brk #1
; instead of toast.s
.globl _toast_recipes
_toast_recipes: ; (const u32 recipes[], w1 n)
    ADR x9, toasts
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ADR x9, toast_n
    str w1, [x9]
    ADR x9, toast_r
1:  cbz w1, 2f
    sub w1, w1, #1
    ldr w10, [x0], #4
    str w10, [x9], #4
    ADR x11, toast_r+63*4
    cmp x9, x11
    b.lo 1b
2:  ret
; feed(w0 packet id) -> x0 1 when the packet in w was read: play.s's decoder, then the listener
feed:
    ADR x9, w
    ldp x1, x2, [x9]
feed_at: ; (w0 id, x1 bytes, x2 length)
    ENTER
    mov w19, w0
    ADR x3, fields
    bl _play_decode
    tbnz x0, #63, 9f
    ADR x1, fields
    mov x0, #0
    mov w2, w19
    cmp w19, #65
    b.eq 1f
    cmp w19, #76
    b.eq 2f
    cmp w19, #77
    b.eq 3f
    CKCALL _bw_on_settings
    b 8f
1:  CKCALL _bw_on_ghost
    b 8f
2:  CKCALL _bw_on_add
    b 8f
3:  CKCALL _bw_on_remove
8:  mov x0, #1
    LEAVE
9:  mov x0, #0
    LEAVE

; the packets of one session: every number is our own number
session: ; (x0 name)
    ENTER 48
    mov x19, x0
    CKCALL _book_reset
    ADR x0, npk
    str wzr, [x0]
    str x19, [sp]
    sub sp, sp, #16
    str x19, [sp]
    ADR x0, path
    mov x1, #256
    CSTR x2, "build/fixtures2/session_%s.bin"
    bl _snprintf
    add sp, sp, #16
    ADR x0, path
    add x1, sp, #16
    bl _rt_read_file
    cbnz x0, 1f
    CSTR x0, "SKIP: no recorded session"
    bl _rt_log
    b 9f
1:  mov x20, x0
    mov x22, x0
    ldr x9, [sp, #16]
    add x21, x20, x9
2:  cmp x22, x21
    b.hs 3f
    ldp w9, w0, [x22]
    ldr w2, [x22, #8]
    add x1, x22, #12
    add x22, x1, x2
    cmp w9, #4
    b.ne 2b
    cmp w0, #76
    b.eq 21f
    cmp w0, #78
    b.ne 2b
21: ADR x9, npk
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    bl feed_at
    CHECK "a session's packet", x22
    b 2b
3:  mov w23, #0                     ; numbers known
    mov w24, #0
4:  mov w0, w24
    CKCALL _book_srv_entry
    tbnz w0, #31, 5f
    add w23, w23, #1
    cmp w0, w24
    cset x0, eq
    CHECK "a server's number is ours", x24
5:  add w24, w24, #1
    cmp w24, #2, lsl #12
    b.lo 4b
    CKCALL _book_srv_count
    cmp w0, w23
    ccmp w1, w23, #0, eq
    ccmp w0, #0, #4, eq
    cset x0, ne
    CHECK "all of them shown", x23
    ADR x9, npk
    ldr w9, [x9]
    sub sp, sp, #32
    stp x19, x9, [sp]
    str x23, [sp, #16]
    CSTR x0, "bookwire: session %s: %ld packets, %ld recipes\n"
    bl _printf
    add sp, sp, #32
    mov x0, x20
    bl _rt_free
9:  LEAVE
.zerofill __DATA,__bss,path,256,4

; known(w0 number, w1 1 = with one of ours) -> x0 ok
known:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    bl _book_srv_entry
    ldr w1, [sp, #16]
    mov w9, #0xffff
    cmp w0, w9
    cset w10, lo
    cset w11, eq
    cmp w1, #0
    csel w0, w10, w11, ne
    ldp x29, x30, [sp], #32
    ret
.macro SHOWN id, name
    mov w0, #\id
    mov w1, #1
    bl known
    CHECK "\name", x0
.endm
.macro HIDDEN id, name
    mov w0, #\id
    mov w1, #0
    bl known
    CHECK "\name", x0
.endm
.macro GONE id, name
    mov w0, #\id
    CKCALL _book_srv_entry
    EQ "\name", w0, -1
.endm
.macro COUNTS name, all, shown
    CKCALL _book_srv_count
    cmp w0, #\all
    ccmp w1, #\shown, #0, eq
    cset w9, eq
    lsl x10, x1, #32
    orr x10, x10, x0
    mov x0, x9
    CHECK "\name", x10
.endm

made:
    ENTER
    CKCALL _book_reset
    CSTR x0, "minecraft:oak_planks"
    bl _item_find
    ADR x19, ent
    str w0, [x19]
    CSTR x0, "minecraft:recipe_book_category"
    CSTR x1, "minecraft:crafting_building_blocks"
    bl _reg_find
    str w0, [x19, #4]
    CSTR x0, "minecraft:recipe_book_category"
    CSTR x1, "minecraft:stonecutter"
    bl _reg_find
    str w0, [x19, #8]
    CSTR x0, "minecraft:stick"
    bl _item_find
    str w0, [x19, #12]
    ldr w20, [x19]

    ; numbers of a server with other recipes: found by what they make
    BEGIN 9
    HEAD 7001                       ; item
    W varint, 4
    WR varint, w20
    TAIL 2
    HEAD 7002                       ; the same again: the one recipe is taken
    W varint, 4
    WR varint, w20
    TAIL 0
    HEAD 7003                       ; a stick is no building block
    W varint, 4
    ldr w9, [x19, #12]
    WR varint, w9
    TAIL 0
    HEAD 7004                       ; a category without a tab
    W varint, 4
    WR varint, w20
    TAIL 0, 2
    W varint, 7005                  ; shaped 2x1: [any fuel, only with component(with any potion(item))]
    W varint, 1
    W varint, 2
    W varint, 1
    W varint, 2
    W varint, 1
    W varint, 3
    W varint, 2
    W varint, 4
    W varint, 1
    W varint, 5
    W varint, 9                     ; with remainder(empty, item)
    W varint, 0
    W varint, 4
    W varint, 3
    TAIL 0
    W varint, 7006                  ; furnace: tag by name, list of items, result, station; time, experience
    W varint, 2
    W varint, 6
    W varint, 0
    ADR x0, w
    CSTR x1, "minecraft:logs"
    bl _nw_str
    W varint, 6
    W varint, 3
    W varint, 1
    W varint, 2
    W varint, 7                     ; dyed(item, item)
    W varint, 4
    W varint, 1
    W varint, 4
    W varint, 2
    W varint, 0
    W varint, 200
    W i32, 0x3f800000
    W varint, 0
    ldr w9, [x19, #4]
    WR varint, w9
    W bool, 1                       ; requirements: an item, a tag
    W varint, 2
    W varint, 2
    W varint, 5
    W varint, 0
    ADR x0, w
    CSTR x1, "minecraft:logs"
    bl _nw_str
    W u8, 0
    W varint, 7007                  ; smithing with a trim
    W varint, 4
    W varint, 0
    W varint, 0
    W varint, 0
    W varint, 8
    W varint, 0
    W varint, 0
    W varint, 3
    TAIL 0, 2
    HEAD 7008                       ; a list of displays, the first counts
    W varint, 10
    W varint, 2
    W varint, 4
    CSTR x0, "minecraft:birch_planks"
    bl _item_find
    WR varint, w0
    W varint, 4
    WR varint, w20
    TAIL 0
    HEAD 7009                       ; a stack
    W varint, 5
    CSTR x0, "minecraft:spruce_planks"
    bl _item_find
    WR varint, w0
    W varint, 4
    W varint, 0
    W varint, 0
    TAIL 0
    W bool, 1
    FEED 76, "nine made entries"
    SHOWN 7001, "oak planks found"
    HIDDEN 7002, "only once"
    HIDDEN 7003, "wrong category"
    HIDDEN 7004, "no tab"
    HIDDEN 7005, "no such result"
    HIDDEN 7006, "a furnace recipe"
    HIDDEN 7007, "a trim"
    SHOWN 7008, "first of a list"
    SHOWN 7009, "a stack"
    COUNTS "nine known, three shown", 9, 3
    mov w0, #7001                   ; it is new
    CKCALL _book_srv_entry
    CKCALL _book_entry_recipe
    ADR x9, _book_known
    ldrb w21, [x9, w0, uxtw]
    EQ "marked as new", w21, 7
    mov w0, #7009
    CKCALL _book_srv_entry
    CKCALL _book_entry_recipe
    ADR x9, _book_known
    ldrb w21, [x9, w0, uxtw]
    EQ "not new", w21, 5

    ; an entry under its own number takes it back from the other one
    mov w0, #7001
    CKCALL _book_srv_entry
    mov w22, w0
    BEGIN 1
    WR varint, w22
    W varint, 0
    W varint, 0
    W varint, 4
    WR varint, w20
    TAIL 0
    W bool, 0
    FEED 76, "one more"
    mov w0, w22
    CKCALL _book_srv_entry
    cmp w0, w22
    cset x0, eq
    CHECK "its own number", x22
    HIDDEN 7001, "the other lost it"
    COUNTS "ten known, three shown", 10, 3

    ; removing
    BEGIN 3
    W varint, 7008
    W varint, 7003
    W varint, 8191
    FEED 77, "removed"
    GONE 7008, "7008 gone"
    GONE 7003, "7003 gone"
    COUNTS "eight known, two shown", 8, 2
    BEGIN 0
    W bool, 1
    FEED 76, "an empty book"
    COUNTS "nothing known", 0, 0

    ; numbers and results that cannot be
    BEGIN 3
    W varint, -1
    W varint, 0
    W varint, 0
    W varint, 4
    WR varint, w20
    TAIL 0
    W varint, 0x7fffffff
    W varint, 0
    W varint, 0
    W varint, 4
    WR varint, w20
    TAIL 0
    HEAD 7010
    W varint, 4
    W varint, -1
    TAIL 0
    W bool, 0
    FEED 76, "strange numbers"
    COUNTS "one known, none shown", 1, 0

    bl notes
    ; settings
    ADR x0, w
    bl _nw_reset
    W bool, 1
    W bool, 0
    W bool, 0
    W bool, 1
    W bool, 1
    W bool, 1
    W bool, 0
    W bool, 0
    FEED 78, "settings"
    ADR x9, _book_open
    ldr w21, [x9]
    ADR x9, _book_filter
    ldr w22, [x9]
    MOV32 w9, 0x00010001
    cmp w21, w9
    MOV32 w9, 0x00010100
    ccmp w22, w9, #0, eq
    cset x0, eq
    CHECK "open and filter", x21

    ; damaged packets: nothing crashes, whatever is cut or changed
    mov w23, #0
5:  bl big
    ADR x9, w
    ldp x0, x1, [x9]
    cmp x23, x1
    b.hs 6f
    str x23, [x9, #8]
    mov w0, #76
    bl feed
    bl big
    ADR x9, w
    ldr x0, [x9]
    ldrb w10, [x0, x23]
    eor w10, w10, #0xc
    strb w10, [x0, x23]
    mov w0, #76
    bl feed
    ADR x9, w                       ; the display alone, past the decoder
    ldp x0, x1, [x9]
    ADR x10, fields
    mov x11, #1
    stp x11, x0, [x10]
    stp x1, xzr, [x10, #16]
    mov x1, x10
    CKCALL _bw_on_add
    add x23, x23, #1
    b 5b
6:  mov w0, #1
    CHECK "damaged packets", x23
    LEAVE
; notes(w20 oak planks): which entries make a toast. Flags: 1 tell it, 2 it is new
notes:
    ENTER SK_SIZE
    TOLD "none of the entries above asked for one", 0, 0
    CSTR x0, "minecraft:stone_slab_from_stone_stonecutting"
    CKCALL _recipe_find
    mov w21, w0
    mov w22, #0                     ; its number: the entry with that recipe
1:  mov w0, w22
    CKCALL _book_entry_recipe
    cmp w0, w21
    b.eq 2f
    add w22, w22, #1
    cmp w22, #3000
    b.lo 1b
2:  cmp w22, #3000
    cset x0, lo
    CHECK "a stonecutter's recipe has a number", x22
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov w0, w21
    mov x1, sp
    CKCALL _recipe_result
    ldr w23, [sp, #SK_ITEM]
    BEGIN 6
    HEAD 7020                       ; told
    W varint, 4
    WR varint, w20
    TAIL 3
    HEAD 7020                       ; the same once more
    W varint, 4
    WR varint, w20
    TAIL 1
    HEAD 7021                       ; only new
    W varint, 5
    CSTR x0, "minecraft:spruce_planks"
    bl _item_find
    WR varint, w0
    W varint, 4
    W varint, 0
    W varint, 0
    TAIL 2
    HEAD 7022                       ; makes what nobody makes
    W varint, 4
    W varint, -1
    TAIL 1
    WR varint, w22                  ; no tab shows it
    W varint, 0
    W varint, 0
    W varint, 4
    WR varint, w23
    W varint, 0
    W varint, 0
    W varint, 99
    W bool, 0
    W u8, 1
    WR varint, w22                  ; its number with another result
    W varint, 0
    W varint, 0
    W varint, 4
    WR varint, w20
    W varint, 0
    W varint, 0
    W varint, 99
    W bool, 0
    W u8, 1
    W bool, 0
    FEED 76, "entries that ask for a toast"
    TOLD "one toast for two recipes", 1, 2
    CSTR x0, "minecraft:oak_planks"
    CKCALL _recipe_find
    ADR x9, toast_r
    ldp w10, w11, [x9]
    cmp w10, w0
    ccmp w11, w21, #0, eq
    cset x0, eq
    CHECK "the planks, then the slab", x10
    BEGIN 1
    HEAD 7020
    W varint, 4
    WR varint, w20
    TAIL 1
    W bool, 0
    FEED 76, "again"
    TOLD "the next packet tells it again", 2, 1
    LEAVE
; big(): a packet with one shaped recipe of stacks and lists nested 40 deep
big:
    ENTER
    BEGIN 2
    HEAD 1
    mov w19, #40
1:  W varint, 10
    W varint, 1
    subs w19, w19, #1
    b.ne 1b
    W varint, 0
    TAIL 0
    HEAD 2
    W varint, 5
    W varint, 3
    W varint, 1
    W varint, 0
    W varint, 0
    TAIL 0
    W bool, 0
    LEAVE
; what goes out
sent: ; (w0 id, x1 bytes, w2 length) -> x0 1 when that is the one packet sent
    ENTER
    mov w19, w0
    mov x20, x1
    mov w21, w2
    ADR x9, _stub_nout
    ldr x9, [x9]
    cmp x9, #1
    b.ne 9f
    ADR x22, _stub_out
    ldp w9, w10, [x22]
    cmp w9, w19
    ccmp w10, w21, #0, eq
    b.ne 9f
    add x0, x22, #8
    mov x1, x20
    mov w2, w21
    bl _memcmp
    cmp w0, #0
    cset x0, eq
    LEAVE
9:  mov x0, #0
    LEAVE
.section __TEXT,__const
out1: .byte 5, 0xac, 0x02, 1        ; container 5, display 300, all
out2: .byte 0, 7, 0
out3: .byte 2, 1, 0
.text
.p2align 2
answers:
    ENTER
    ADR x19, mn
    ADR x9, _ui
    str x19, [x9, #UI_MENU]
    mov w9, #MK_CRAFTING
    mov w10, #5
    str w9, [x19, #MN_KIND]
    str w10, [x19, #MN_ID]
    bl _stub_clear
    mov w0, #300
    mov w1, #1
    CKCALL _bw_place
    mov w0, #39
    ADR x1, out1
    mov w2, #4
    bl sent
    CHECK "place_recipe", x0
    str wzr, [x19, #MN_KIND]        ; the inventory is number 0
    bl _stub_clear
    mov w0, #7
    mov w1, #0
    CKCALL _bw_place
    mov w0, #39
    ADR x1, out2
    mov w2, #3
    bl sent
    CHECK "place_recipe in the inventory", x0
    bl _stub_clear
    mov w0, #2
    mov w1, #1
    mov w2, #0
    CKCALL _bw_changed
    mov w0, #47
    ADR x1, out3
    mov w2, #3
    bl sent
    CHECK "recipe_book_change_settings", x0
    ADR x0, w                       ; ghost of another container, then of this one: nothing was asked for
    bl _nw_reset
    W varint, 9
    W varint, 0
    W varint, 0
    W varint, 0
    W varint, 0
    FEED 65, "ghost"
    ADR x9, _ui
    str xzr, [x9, #UI_MENU]
    LEAVE

FN _phys_collide                    ; nothing moves here
    ret
FN _proj_atan2
    ret
FN _main
    ENTER
    mov w0, #60
    bl _alarm
    bl _assets_open
    cbnz w0, 8f
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbnz w0, 8f
    bl _recipe_init
    bl _model_init
    CKCALL _gui_open
    CKCALL _text_open
    CKCALL _ui_open
    CKCALL _book_init
    ADR x0, pcb                     ; play.s learns how to read layouts
    bl _play_init
    ADR x0, w
    bl _nw_init
    CSTR x0, "chest"
    bl session
    CSTR x0, "other_player_by_other"
    bl session
    TOLD "the recorded servers ask for toasts", 2, 12
    ADR x9, toasts
    str wzr, [x9]
    ADR x9, toast_n
    str wzr, [x9]
    bl made
    bl answers
    b 9f
8:  CSTR x0, "SKIP: no Minecraft install or no pack"
    bl _rt_log
9:  CSTR x0, "bookwire"
    bl _t_done
    LEAVE
