; Bundles: how much goes in, what comes out, the clicks, the choice with the wheel, emptying with the right button,
; and what the screens draw of them. A bundle's contents are its component minecraft:bundle_contents; the chosen
; stack is SK_AUX of the bundle, its index + 1 (never saved or compared, as in the original). Main thread only.
; Ported from reference/horizon: horizon-items/src/bundle.rs, horizon-world/src/bundle_weight.rs,
; horizon-client/src/menu/bundle.rs, game/items/bundles.rs, game/blocks/block_breaking.rs drop_bundle_content.
;
; Exports
;   _bdl_init(): after _pack_open. _work_init calls it
;   _bdl_is(w0 item) -> 1 for a bundle of any colour
;   _bdl_click(MN*, w1 slot, w2 right) -> 1 when a bundle took the click: menu.s asks before a plain one
;   _bdl_bar(const SK*) -> w0 width of the bar 1..13 or 0 for none, w1 its colour ARGB, s0 how full 0..1
;   _bdl_item(const SK*) -> w0 the chosen stack's item or 0: IQ_SELITEM of model.s
;   _bdl_view(const SK*) -> const BV* (bundle.inc) or 0; good until the next call
;   _bdl_scroll(MN*, w1 slot, d0 x, d1 y) -> 1 when a bundle under the cursor took the wheel
;   _bdl_hover(MN*, w1 slot under the cursor or -1): every tick a menu is open, and with -1 before it closes
;   _bdl_unselect(MN*, w1 slot): before a shift click or a swap
;   _bdl_select(SK*, w1 index): BundleItem.toggleSelectedItem; for a guest's packet too
;   _bdl_tick(SK*, w1 ticks left of BDL_TICKS): one tick of the right button held
;   _bdl_spill(EN*): what a destroyed item entity held lies there instead
;   _bdl_open, _bdl_room, _bdl_put, _bdl_take, _bdl_store, _bdl_free: the contents themselves, see there
; Calls, when they are there: _rm_bundle(w0 slot, w1 index) tells a server the choice, _iu_who() -> x0 PL*, x1 LVL*
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "bundle.inc"

.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set NW_BUF, 0
.set NW_LEN, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set CM_LEN, 4
.set KINDS, 4096
.set BDL_TICKS, 200
.set BS_INSERT, 0
.set BS_FAIL, 1
.set BS_REMOVE, 2
.set BS_DROP, 3

; BC: contents being worked on. Weights are fractions, u64: numerator i32 | denominator << 32; all ones = too large
.set BC_ITEMS, 0                ; SK*, malloc
.set BC_N, 8                    ; u32
.set BC_SEL, 12                 ; i32
.set BC_W, 16
.set BC_SIZE, 32

.zerofill __DATA,__bss,bd_is,KINDS,4            ; u8 by item: a bundle
.zerofill __DATA,__bss,bd_snd,16,3              ; i32[4] by BS_*
.zerofill __DATA,__bss,bd_tag,4,2
.zerofill __DATA,__bss,bd_cache,64*32,4         ; weights by contents: {u64 hash, u64 length, u64 weight}
.zerofill __DATA,__bss,bd_view,BV_SIZE,4
.zerofill __DATA,__bss,bd_key,32,3              ; whose view it is: {hash, length, AUX, 1}
.zerofill __DATA,__bss,bd_wheel,16,3            ; ScrollWheelHandler: f64 x, y
.zerofill __DATA,__bss,bd_hov,8,2               ; slot + 1, MN_KIND

.macro ISEMPTY sk               ; Z set when the stack is empty. Clobbers w9, w10.
    ldp w9, w10, [\sk, #SK_ITEM]
    cmp w10, #0
    ccmp w9, #0, #4, gt
.endm
.macro ONE r
    mov \r, #1
    movk \r, #1, lsl #32
.endm

FN _bdl_init
    ENTER
    ADR x19, bd_is
    .irp n, "minecraft:bundle", "minecraft:white_bundle", "minecraft:orange_bundle", "minecraft:magenta_bundle", "minecraft:light_blue_bundle", "minecraft:yellow_bundle", "minecraft:lime_bundle", "minecraft:pink_bundle", "minecraft:gray_bundle", "minecraft:light_gray_bundle", "minecraft:cyan_bundle", "minecraft:purple_bundle", "minecraft:blue_bundle", "minecraft:brown_bundle", "minecraft:green_bundle", "minecraft:red_bundle", "minecraft:black_bundle"
    CSTR x0, "\n"
    bl Lknow
    .endr
    ADR x20, bd_snd
    CSTR x0, "minecraft:item.bundle.insert"
    bl _snd_find
    str w0, [x20], #4
    CSTR x0, "minecraft:item.bundle.insert_fail"
    bl _snd_find
    str w0, [x20], #4
    CSTR x0, "minecraft:item.bundle.remove_one"
    bl _snd_find
    str w0, [x20], #4
    CSTR x0, "minecraft:item.bundle.drop_contents"
    bl _snd_find
    str w0, [x20]
    mov w0, #1
    CSTR x1, "minecraft:bundles"
    bl _tag_find
    ADR x9, bd_tag
    str w0, [x9]
    LEAVE
Lknow:                          ; know(cstr): x19 bd_is
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _item_find
    cmp w0, #0
    b.le 1f
    cmp w0, #KINDS
    b.hs 1f
    mov w9, #1
    strb w9, [x19, w0, uxtw]
1:  ldp x29, x30, [sp], #16
    ret

FN _bdl_is
    cmp w0, #KINDS
    b.hs 1f
    ADR x9, bd_is
    ldrb w0, [x9, w0, uxtw]
    ret
1:  mov w0, #0
    ret

; ---------------------------------------------------------------- fractions: bundle_weight.rs, commons-lang3 3.22
; They keep x17 and everything from x19 on.

; gcd(x0, x1), none negative -> x0. Leaf, x9.
Lgcd:
    cbz x1, 2f
1:  udiv x9, x0, x1
    msub x9, x9, x1, x0
    mov x0, x1
    mov x1, x9
    cbnz x1, 1b
2:  ret

; reduce(x0) -> x0. x1, x9-x11, x15
Lreduce:
    cbz w0, 1f
    mov x15, x30
    sxtw x10, w0
    asr x11, x0, #32
    cmp x10, #0
    cneg x0, x10, mi
    mov x1, x11
    bl Lgcd
    sdiv x10, x10, x0
    sdiv x11, x11, x0
    mov w10, w10
    orr x0, x10, x11, lsl #32
    mov x30, x15
    ret
1:  mov x0, #1
    lsl x0, x0, #32
    ret

; sub(x0, x1), add(x0, x1) -> x0. x1-x16
Lsub:
    cmn x1, #1
    b.eq Lover
    neg w9, w1
    bfi x1, x9, #0, #32
Ladd:
    cmn x0, #1
    ccmn x1, #1, #4, ne
    b.eq Lover
    mov x14, x30
    cbnz w0, 1f
    mov x0, x1
    b 2f
1:  cbnz w1, 3f
2:  bl Lreduce
    mov x30, x14
    ret
3:  mov x8, x1
    bl Lreduce
    mov x7, x0
    mov x0, x8
    bl Lreduce
    sxtw x3, w7                 ; n1 / d1
    lsr x4, x7, #32
    sxtw x5, w0                 ; n2 / d2
    lsr x6, x0, #32
    mov x0, x4
    mov x1, x6
    bl Lgcd
    mov x12, x0
    udiv x10, x6, x12
    udiv x11, x4, x12
    mul x13, x3, x10
    madd x13, x5, x11, x13
    cmp x13, #0
    cneg x0, x13, mi
    mov x1, x12
    bl Lgcd
    sdiv x13, x13, x0
    udiv x9, x6, x0
    mul x9, x9, x11
    mov x30, x14
; pack(x13 numerator, x9 denominator) -> x0, or all ones when one does not fit an int
Lpack:
    cmp x13, w13, sxtw
    b.ne Lover
    lsr x10, x9, #31
    cbnz x10, Lover
    mov w13, w13
    orr x0, x13, x9, lsl #32
    ret
Lover:
    mov x0, #-1
    ret

; times(x0, w1 count), mul(x0, x1) -> x0. x1-x16
Ltimes:
    mov w1, w1
    orr x1, x1, #0x100000000
Lmul:
    cmn x0, #1
    ccmn x1, #1, #4, ne
    b.eq Lover
    cmp w0, #0
    ccmp w1, #0, #4, ne
    b.ne 1f
    mov x0, #1
    lsl x0, x0, #32
    ret
1:  mov x14, x30
    mov x8, x1
    bl Lreduce
    mov x7, x0
    mov x0, x8
    bl Lreduce
    sxtw x3, w7
    lsr x4, x7, #32
    sxtw x5, w0
    lsr x6, x0, #32
    cmp x3, #0
    cneg x0, x3, mi
    mov x1, x6
    bl Lgcd
    mov x12, x0
    cmp x5, #0
    cneg x0, x5, mi
    mov x1, x4
    bl Lgcd
    sdiv x3, x3, x12
    sdiv x5, x5, x0
    mul x13, x3, x5
    udiv x4, x4, x0
    udiv x6, x6, x12
    mul x9, x4, x6
    bl Lpack
    mov x30, x14
    cmn x0, #1
    b.ne Lreduce
    ret

; ---------------------------------------------------------------- weights

; carries(const SK*, NV *out) -> 1 if it has contents, own ones (then *out is their list) or none yet (NV_TYPE 0)
Lcarries:
    ENTER 48
    mov x19, x0
    mov x20, x1
    mov x2, x1
    CSTR x1, "minecraft:bundle_contents"
    bl _item_comp_get
    cmp w0, #TAG_LIST
    mov w0, #1
    b.eq 9f
    stp wzr, wzr, [x20, #NV_TYPE]
    mov x0, x19
    CSTR x1, "!minecraft:bundle_contents"
    mov x2, sp
    bl _item_comp_get
    mov w9, w0
    mov w0, #0
    cbnz w9, 9f
    ldr w0, [x19, #SK_ITEM]
    bl _bdl_is
9:  LEAVE

; weigh(const SK*) -> x0 the weight of one of it. BundleContents.getWeight
Lweigh:
    ENTER 48
    mov x19, x0
    mov x1, sp
    bl Lcarries
    cbz w0, 2f
    ldr w9, [sp, #NV_TYPE]
    mov x0, #0x100000000
    cbz w9, 1f
    mov x0, sp
    bl Llist
1:  mov x1, #1                  ; 1/16
    movk x1, #16, lsl #32
    bl Ladd
    LEAVE
2:  mov x0, x19
    CSTR x1, "minecraft:bees"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #TAG_LIST
    b.ne 3f
    ldr w9, [sp, #NV_COUNT]
    cbz w9, 3f
    ONE x0
    LEAVE
3:  mov x0, x19
    bl _item_max
    cmp w0, #1
    csinc w0, w0, wzr, gt
    mov x9, #1
    orr x0, x9, x0, lsl #32
    LEAVE

; list(const NV*) -> x0 the weight of all in it. computeContentWeight
Llist:
    ENTER 112
    ; [sp] NI, [sp,#32] NV, [sp,#80] SK
    mov x20, #0x100000000
    stp xzr, xzr, [sp, #80]
    stp xzr, xzr, [sp, #96]
    mov x1, x0
    mov x0, sp
    bl _nbtr_iter
1:  mov x0, sp
    add x1, sp, #32
    bl _nbtr_next
    cbz w0, 9f
    add x0, sp, #80
    add x1, sp, #32
    bl _item_nbt_read
    cbz w0, 1b
    add x0, sp, #80
    bl Lweigh
    ldr w1, [sp, #80+SK_COUNT]
    bl Ltimes
    mov x1, x0
    mov x0, x20
    bl Ladd
    mov x20, x0
    add x0, sp, #80
    bl _item_clear
    b 1b
9:  mov x0, x20
    LEAVE

; sum(const BC*, w1 index left out or -1, x2 start) -> x0
Lsum:
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov w22, #0
1:  ldr w9, [x19, #BC_N]
    cmp w22, w9
    b.hs 9f
    cmp w22, w20
    b.eq 2f
    ldr x23, [x19, #BC_ITEMS]
    add x23, x23, x22, lsl #5
    mov x0, x23
    bl Lweigh
    ldr w1, [x23, #SK_COUNT]
    bl Ltimes
    mov x1, x0
    mov x0, x21
    bl Ladd
    mov x21, x0
2:  add w22, w22, #1
    b 1b
9:  mov x0, x21
    LEAVE

; ---------------------------------------------------------------- the contents

; _bdl_open(BC *out, const SK*) -> 1, or 0: no bundle, or its contents weigh too much to count. Then _bdl_free
FN _bdl_open
    ENTER 128
    ; [sp] NV, [sp,#48] NI, [sp,#80] NV of one
    mov x19, x0
    mov x20, x1
    stp xzr, xzr, [x19]
    stp xzr, xzr, [x19, #16]
    ISEMPTY x20
    b.eq 8f
    ldr w0, [x20, #SK_ITEM]
    bl _bdl_is
    cbz w0, 8f
    mov x0, x20
    mov x1, sp
    bl Lcarries
    cbz w0, 8f
    ldr w9, [sp, #NV_COUNT]
    add w0, w9, #20             ; room for what _bdl_put adds at once
    mov x1, #SK_SIZE
    bl _calloc
    cbz x0, 8f
    str x0, [x19, #BC_ITEMS]
    ldr w9, [sp, #NV_TYPE]
    cbz w9, 3f
    add x0, sp, #48
    mov x1, sp
    bl _nbtr_iter
1:  add x0, sp, #48
    add x1, sp, #80
    bl _nbtr_next
    cbz w0, 3f
    ldr w21, [x19, #BC_N]
    ldr x0, [x19, #BC_ITEMS]
    add x0, x0, x21, lsl #5
    add x1, sp, #80
    bl _item_nbt_read
    add w21, w21, w0
    str w21, [x19, #BC_N]
    b 1b
3:  ldr w9, [x20, #SK_AUX]
    sub w9, w9, #1
    str w9, [x19, #BC_SEL]
    mov x0, x19
    mov w1, #-1
    mov x2, #0x100000000
    bl Lsum
    str x0, [x19, #BC_W]
    cmn x0, #1
    b.eq 7f
    mov w0, #1
    LEAVE
7:  mov x0, x19
    bl _bdl_free
8:  mov w0, #0
    LEAVE

; _bdl_free(BC*)
FN _bdl_free
    ENTER
    mov x19, x0
    ldr x20, [x19, #BC_ITEMS]
    ldr w21, [x19, #BC_N]
1:  cbz w21, 2f
    mov x0, x20
    bl _item_clear
    add x20, x20, #SK_SIZE
    sub w21, w21, #1
    b 1b
2:  ldr x0, [x19, #BC_ITEMS]
    stp xzr, xzr, [x19]
    bl _free
    LEAVE

; room(x0 contents' weight, x1 weight of one) -> w0 how many fit: getMaxAmountToAdd
Lroom:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    mov x1, x0
    ONE x0
    bl Lsub
    ldr x1, [sp, #16]
    cmn x1, #1
    b.eq 1f
    ror x1, x1, #32             ; divided by it
1:  bl Lmul
    cmn x0, #1
    b.eq 2f
    lsr x9, x0, #32
    sdiv w0, w0, w9
    bic w0, w0, w0, asr #31
    b 3f
2:  mov w0, #0
3:  ldp x29, x30, [sp], #32
    ret

; _bdl_room(const BC*, const SK*) -> w0 how many of that stack fit
FN _bdl_room
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x0, x1
    bl Lweigh
    mov x1, x0
    ldr x0, [sp, #16]
    ldr x0, [x0, #BC_W]
    bl Lroom
    ldp x29, x30, [sp], #32
    ret

; _bdl_put(BC*, SK*) -> w0 how many went in; they leave the stack, which may be empty then (count 0). tryInsert
FN _bdl_put
    ENTER
    mov x19, x0
    mov x20, x1
    ISEMPTY x20
    b.eq 8f
    mov x0, x20
    bl Lweigh
    mov x21, x0                 ; one of it
    mov x1, x0
    ldr x0, [x19, #BC_W]
    bl Lroom
    ldr w9, [x20, #SK_COUNT]
    cmp w0, w9
    csel w22, w0, w9, lo        ; how many
    cbz w22, 8f
    mov x0, x20
    bl _item_max
    cmp w0, #1
    csinc w23, w0, wzr, gt      ; the most in one stack
    mov w24, #-1                ; the stack it joins
    mov w25, #0                 ; and what is in that
    cmp w23, #1
    b.le 3f
    ldr w9, [x20, #SK_DAMAGE]
    cbnz w9, 3f
    mov w26, #0
1:  ldr w9, [x19, #BC_N]
    cmp w26, w9
    b.hs 3f
    ldr x27, [x19, #BC_ITEMS]
    add x27, x27, x26, lsl #5
    ldr w9, [x27, #SK_COUNT]
    cmp w9, w23
    b.ge 2f
    mov x0, x27
    mov x1, x20
    bl _item_same
    cbz w0, 2f
    mov w24, w26
    ldr w25, [x27, #SK_COUNT]
    b 3f
2:  add w26, w26, #1
    b 1b
3:  add w9, w22, w25            ; full stacks behind, the rest in front
    sub w9, w9, #1
    udiv w10, w9, w23
    msub w25, w10, w23, w9
    add w25, w25, #1            ; the front one
    add w26, w10, #1            ; how many stacks
    mov x28, #0x100000000
    mov w27, #0
4:  mov x0, x21
    cmp w27, #0
    csel w1, w25, w23, eq
    bl Ltimes
    mov x1, x0
    mov x0, x28
    bl Ladd
    mov x28, x0
    add w27, w27, #1
    cmp w27, w26
    b.lo 4b
    mov x0, x19
    mov w1, w24
    mov x2, x28
    bl Lsum
    cmn x0, #1
    b.eq 8f
    str x0, [x19, #BC_W]
    ldr x27, [x19, #BC_ITEMS]
    tbnz w24, #31, 5f
    mov x0, x19
    mov w1, w24
    bl Lgone
5:  ldr w2, [x19, #BC_N]
    add w9, w2, w26
    str w9, [x19, #BC_N]
    add x0, x27, x26, lsl #5
    mov x1, x27
    lsl x2, x2, #5
    bl _memmove
    mov x0, x27
    lsl w1, w26, #5
    bl _bzero
    mov w24, w25
6:  mov x0, x27
    mov x1, x20
    bl _item_copy
    str w24, [x27, #SK_COUNT]
    mov w24, w23
    add x27, x27, #SK_SIZE
    subs w26, w26, #1
    b.ne 6b
    ldr w9, [x20, #SK_COUNT]
    sub w9, w9, w22
    str w9, [x20, #SK_COUNT]
    mov w0, w22
    LEAVE
8:  mov w0, #0
    LEAVE

; gone(BC*, w1 index): that stack leaves the list
Lgone:
    ENTER
    mov x19, x0
    ldr x20, [x19, #BC_ITEMS]
    add x20, x20, x1, lsl #5
    ldr w21, [x19, #BC_N]
    sub w21, w21, #1
    str w21, [x19, #BC_N]
    sub w21, w21, w1
    mov x0, x20
    bl _item_clear
    mov x0, x20
    add x1, x20, #SK_SIZE
    lsl x2, x21, #5
    bl _memmove
    add x20, x20, x21, lsl #5
    stp xzr, xzr, [x20]
    stp xzr, xzr, [x20, #16]
    LEAVE

; _bdl_take(BC*, SK *out) -> 1 with the chosen stack, else the first; 0 when there is none. removeOne
FN _bdl_take
    ENTER
    mov x19, x0
    mov x20, x1
    ldp w9, w10, [x19, #BC_N]
    cbz w9, 8f
    cmp w10, w9
    csel w21, w10, wzr, lo
    mov w1, w21
    mov x2, #0x100000000
    bl Lsum
    cmn x0, #1
    b.eq 8f
    str x0, [x19, #BC_W]
    ldr x1, [x19, #BC_ITEMS]
    add x1, x1, x21, lsl #5
    mov x0, x20
    bl _item_move
    mov x0, x19
    mov w1, w21
    bl Lgone
    mov w9, #-1
    str w9, [x19, #BC_SEL]
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; _bdl_store(const BC*, SK *bundle): the contents become the bundle's
FN _bdl_store
    ENTER 64
    ; [sp] NW, [sp,#32] ED of work.s: key, bytes, length, type
    mov x19, x0
    mov x20, x1
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    mov x1, #0
    mov w2, #TAG_COMPOUND
    bl _nbtw_byte
    mov x0, sp
    mov x1, #0
    ldr w2, [x19, #BC_N]
    bl _nbtw_int
    mov w21, #0
1:  ldr w9, [x19, #BC_N]
    cmp w21, w9
    b.hs 2f
    mov x0, sp
    mov x1, #0
    ldr x2, [x19, #BC_ITEMS]
    add x2, x2, x21, lsl #5
    bl _item_nbt_write
    add w21, w21, #1
    b 1b
2:  CSTR x9, "minecraft:bundle_contents"
    ldp x10, x11, [sp, #NW_BUF]
    stp x9, x10, [sp, #32]
    cmp w21, #0
    mov w12, #TAG_LIST
    csel w12, w12, wzr, ne      ; none: the item's own, which is empty
    stp x11, x12, [sp, #48]
    mov x0, x20
    add x1, sp, #32
    mov w2, #1
    bl _work_edit
    ldr w9, [x19, #BC_SEL]
    add w9, w9, #1
    str x9, [x20, #SK_AUX]
    mov x0, sp
    bl _nbtw_free
    LEAVE

; ---------------------------------------------------------------- clicks: menu/bundle.rs

FN _bdl_click
    ENTER 64
    ; [sp] BC, [sp,#32] SK
    mov x19, x0
    mov w20, w1
    mov w21, w2
    add x22, x19, #MN_CARRIED
    add x23, x19, w20, uxtw #4
    ldr x23, [x23, #MN_SLOTS+MS_STACK]
    stp xzr, xzr, [sp, #32]
    stp xzr, xzr, [sp, #48]
    mov w24, #0                 ; how many moved
    ; ---- the bundle in the hand: BundleItem.overrideStackedOnOther
    mov x0, sp
    mov x1, x22
    bl _bdl_open
    cbz w0, 5f
    ISEMPTY x23
    b.eq 3f
    cbnz w21, 4f
    mov x0, x23
    bl _menu_shulker
    cbnz w0, 1f
    mov x0, sp
    mov x1, x23
    bl _bdl_room
    mov w3, w0
    mov x0, x19
    mov w1, w20
    ldr w2, [x23, #SK_COUNT]
    add x4, sp, #32
    bl _menu_safe_take
    cbz w0, 1f
    mov x0, sp
    add x1, sp, #32
    bl _bdl_put
    mov w24, w0
    add x0, sp, #32
    bl _item_clear
1:  cmp w24, #0
    cset w0, eq                 ; BS_INSERT or BS_FAIL
    bl Lsound
2:  mov x0, sp
    mov x1, x22
    bl _bdl_store
    mov x0, sp
    bl _bdl_free
    mov w0, #1
    LEAVE
3:  cbz w21, 4f                 ; an empty slot: the right button puts one stack down
    mov x0, sp
    add x1, sp, #32
    bl _bdl_take
    cbz w0, 2b
    mov x0, x19
    mov w1, w20
    add x2, sp, #32
    ldr w3, [sp, #32+SK_COUNT]
    bl _menu_safe_insert
    add x9, sp, #32
    ISEMPTY x9
    b.eq 31f
    mov x0, sp                  ; what the slot does not take goes back
    add x1, sp, #32
    bl _bdl_put
    add x0, sp, #32
    bl _item_clear
    b 2b
31: mov w0, #BS_REMOVE
    bl Lsound
    b 2b
4:  mov x0, sp
    bl _bdl_free
    ; ---- the bundle in the slot: overrideOtherStackedOnMe
5:  mov x0, sp
    mov x1, x23
    bl _bdl_open
    cbz w0, 9f
    mov x0, x19                 ; Slot.allowModification
    mov w1, w20
    bl _menu_may_pickup
    cbz w0, 51f
    mov x0, x19
    mov w1, w20
    mov x2, x23
    bl _menu_may_place
51: mov w25, w0
    ISEMPTY x22
    b.eq 6f
    cbnz w21, 7f
    cbz w25, 52f
    mov x0, x22
    bl _menu_shulker
    cbnz w0, 52f
    mov x0, sp
    mov x1, x22
    bl _bdl_put
    mov w24, w0
    mov x0, x22
    bl _item_tidy
52: cmp w24, #0
    cset w0, eq
    bl Lsound
    b 62f
6:  cbz w21, 7f
    cbz w25, 62f
    mov x0, sp
    mov x1, x22
    bl _bdl_take
    cbz w0, 62f
    mov w0, #BS_REMOVE
    bl Lsound
62: mov x0, sp
    mov x1, x23
    bl _bdl_store
    mov x0, sp
    bl _bdl_free
    mov x0, x19
    mov w1, w20
    bl _menu_touched
    mov w0, #1
    LEAVE
7:  mov x0, sp                  ; toggleSelectedItem(-1), and the click goes on
    bl _bdl_free
    mov x0, x23
    mov w1, #-1
    bl _bdl_select
9:  mov w0, #0
    LEAVE

; sound(w0 BS_*): Entity.playSound at the player; all but a failed insert draw their pitch. sound_volume_pitch
Lsound:
    ENTER
    mov w19, w0
    bl _iu_who
    cbz x0, 9f
    cbz x1, 9f
    mov x20, x0
    mov x21, x1
    fmov s8, #1.0
    fmov s9, #1.0
    cmp w19, #BS_FAIL
    b.eq 1f
    add x0, x21, #LVL_RNG
    bl _lr_float
    MOV32 w9, 0x3ecccccd        ; 0.4
    fmov s1, w9
    MOV32 w9, 0x3f4ccccd        ; 0.8
    fmov s8, w9
    fmul s0, s0, s1
    fadd s9, s8, s0
1:  ADR x9, bd_snd
    ldr w1, [x9, w19, uxtw #2]
    tbnz w1, #31, 9f
    ldp d0, d1, [x20, #PL_POS]
    ldr d2, [x20, #PL_POS+16]
    cmp w19, #BS_DROP
    b.ne 2f
    frintm d0, d0               ; the middle of the player's block
    frintm d1, d1
    frintm d2, d2
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
2:  mov x0, x21
    fmov s3, s8
    fmov s4, s9
    bl _lvl_sound
9:  LEAVE

; ---------------------------------------------------------------- the choice: game/items/bundles.rs

; _bdl_select(SK*, w1 index): that stack, or none when it is chosen already or not inside
FN _bdl_select
    ENTER 48
    mov x19, x0
    mov w20, w1
    ldr x9, [x19, #SK_COMP]
    cbz x9, 9f
    mov x1, sp
    bl Lcarries
    ldr w9, [sp, #NV_COUNT]
    cbz w0, 9f
    ldr w10, [x19, #SK_AUX]
    add w11, w20, #1
    cmp w20, w9
    csel w12, w11, wzr, lo
    cmp w10, w11
    csel w12, wzr, w12, eq
    str x12, [x19, #SK_AUX]
9:  LEAVE

; at(MN*, w1 slot) -> x0 the bundle there that may be chosen from, or 0: the player's inventory and off hand, and a
; container's own slots. bundle_slot, hovered_bundle
Lat:
    ENTER
    ldr w9, [x0, #MN_NSLOTS]
    cmp w1, w9
    b.hs 8f
    add x9, x0, w1, uxtw #4
    ldr x19, [x9, #MN_SLOTS+MS_STACK]
    ldrb w10, [x9, #MN_SLOTS+MS_KIND]
    ldr x11, [x0, #MN_INV]
    sub x11, x19, x11
    cmp x11, #36*SK_SIZE
    b.lo 1f
    cmp x11, #40*SK_SIZE
    b.eq 1f
    cmp x11, #41*SK_SIZE
    b.lo 8f                     ; armor
    cbnz w10, 8f                ; SLK_NORMAL
    sub x11, x19, x0
    cmp x11, #MN_SIZE
    b.lo 8f                     ; a crafting grid
1:  ISEMPTY x19
    b.eq 8f
    ADR x9, bd_tag
    ldr w0, [x9]
    ldr w1, [x19, #SK_ITEM]
    bl _tag_has
    cbz w0, 8f
    mov x0, x19
    LEAVE
8:  mov x0, #0
    LEAVE

; choose(SK*, w1 slot, w2 index): here and on a server
Lchoose:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    mov w1, w2
    bl _bdl_select
    ldp w0, w1, [sp, #16]
    bl _rm_bundle
    ldp x29, x30, [sp], #32
    ret

FN _bdl_unselect
    ENTER
    mov w19, w1
    bl Lat
    cbz x0, 9f
    mov w1, w19
    mov w2, #-1
    bl Lchoose
9:  LEAVE

FN _bdl_hover
    ENTER
    mov x19, x0
    ADR x20, bd_hov
    ldr w21, [x20]              ; before
    ldr w9, [x19, #MN_KIND]
    ldr w10, [x20, #4]
    cmp w9, w10
    csel w21, w21, wzr, eq      ; that was another menu
    add w10, w1, #1
    stp w10, w9, [x20]
    cbz w21, 9f
    cmp w21, w10
    b.eq 9f
    mov x0, x19
    sub w1, w21, #1
    bl _bdl_unselect
9:  LEAVE

FN _bdl_scroll
    ENTER 48
    mov w20, w1
    fmov d8, d0
    fmov d9, d1
    bl Lat
    cbz x0, 8f
    mov x19, x0
    mov x1, sp
    bl Lcarries
    ldr w9, [sp, #NV_COUNT]
    cmp w0, #0
    csel w0, w9, wzr, ne
    bl Lshown
    cbz w0, 8f
    mov w21, w0
    ADR x22, bd_wheel
    fmov d0, d8
    mov x0, x22
    bl Laccum
    mov w23, w0
    fmov d0, d9
    add x0, x22, #8
    bl Laccum
    cmp w0, #0
    csneg w0, w0, w23, ne       ; no whole step up or down: sideways
    cbz w0, 7f
    asr w9, w0, #31             ; getNextScrollWheelSelection: one step, around the ends
    orr w9, w9, #1
    ldr w10, [x19, #SK_AUX]
    sub w10, w10, #1            ; chosen now
    sub w11, w10, w9
    cmn w11, #1
    csinv w11, w11, wzr, gt     ; at least -1
    add w12, w11, w21
    cmp w11, #0
    csel w11, w12, w11, lt
1:  cmp w11, w21
    b.lt 2f
    sub w11, w11, w21
    b 1b
2:  cmp w11, w10
    b.eq 7f
    mov x0, x19
    mov w1, w20
    mov w2, w11
    bl Lchoose
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; accum(f64*, d0) -> w0 whole steps. ScrollWheelHandler.onMouseScroll, one axis. Leaf
Laccum:
    ldr d1, [x0]
    fcmp d1, #0.0
    b.eq 1f
    cset w9, gt
    csinv w9, w9, wzr, pl
    fcmp d0, #0.0
    cset w10, gt
    csinv w10, w10, wzr, pl
    cmp w9, w10
    b.eq 1f
    movi d1, #0
1:  fadd d1, d1, d0
    fcvtzs w9, d1
    scvtf d2, w9
    fsub d1, d1, d2
    str d1, [x0]
    mov w0, w9
    ret

; shown(w0 stacks inside) -> w0 how many the tooltip shows. Leaf
Lshown:
    mov w9, #12
    cmp w0, #12
    mov w10, #11
    csel w9, w10, w9, hi
    neg w10, w0
    and w10, w10, #3            ; empty cells of the last row
    sub w9, w9, w10
    cmp w0, w9
    csel w0, w0, w9, lo
    ret

; ---------------------------------------------------------------- the right button

; _bdl_tick(SK*, w1 ticks left): BundleItem.onUseTick: at once, then every second tick from the 11th on
FN _bdl_tick
    cmp w1, #BDL_TICKS
    b.eq _bdl_drop
    cmp w1, #BDL_TICKS-10
    b.ge 1f
    tbz w1, #0, _bdl_drop
1:  ret

; _bdl_drop(SK*): one stack out of it onto the ground. dropContent
FN _bdl_drop
    ENTER 64
    ; [sp] BC, [sp,#32] SK
    mov x19, x0
    mov x1, x0
    mov x0, sp
    bl _bdl_open
    cbz w0, 9f
    stp xzr, xzr, [sp, #32]
    stp xzr, xzr, [sp, #48]
    mov x0, sp
    add x1, sp, #32
    bl _bdl_take
    cbz w0, 8f
    mov x0, sp
    mov x1, x19
    bl _bdl_store
    mov w0, #BS_REMOVE
    bl Lsound
    add x0, sp, #32
    bl _sv_toss
    add x0, sp, #32
    bl _item_clear
    mov w0, #BS_DROP
    bl Lsound
    ldr w0, [x19, #SK_ITEM]
    bl _stat_used
8:  mov x0, sp
    bl _bdl_free
9:  LEAVE

; ---------------------------------------------------------------- pictures

; weight(const SK*) -> x0 of its contents: 0 of 1 when it is no bundle or empty
Lweight:
    ENTER 48
    mov x19, x0
    mov x0, #0x100000000
    cbz x19, 9f
    ISEMPTY x19
    b.eq 9f
    ldr x20, [x19, #SK_COMP]
    cbz x20, 9f
    ldr w0, [x19, #SK_ITEM]
    bl _bdl_is
    mov w9, w0
    mov x0, #0x100000000
    cbz w9, 9f
    ldr x21, [x20, #CM_HASH]
    ldr w22, [x20, #CM_LEN]
    ADR x23, bd_cache
    ubfiz x9, x21, #5, #6
    add x23, x23, x9
    ldp x9, x10, [x23]
    cmp x9, x21
    ccmp x10, x22, #0, eq
    ldr x0, [x23, #16]
    b.eq 9f
    mov x0, x19
    mov x1, sp
    bl Lcarries
    ldr w9, [sp, #NV_TYPE]
    mov x0, #0x100000000
    cbz w9, 1f
    mov x0, sp
    bl Llist
1:  stp x21, x22, [x23]
    str x0, [x23, #16]
9:  LEAVE

; _bdl_bar: isBarVisible, getBarWidth, getBarColor, getFullnessDisplay
FN _bdl_bar
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lweight
    ldp x29, x30, [sp], #16
    movi d0, #0
    cmp w0, #0
    b.le 8f                     ; empty, or too much to count
    lsr x9, x0, #32
    scvtf s0, w0
    scvtf s1, w9
    fdiv s0, s0, s1
    fmov s1, #1.0
    fminnm s0, s0, s1
    cmp w0, w9
    MOV32 w10, 0xff7087ff
    MOV32 w11, 0xffff5454
    csel w1, w11, w10, ge
    mov w10, #12
    mul w0, w0, w10
    sdiv w0, w0, w9
    add w0, w0, #1
    mov w9, #13
    cmp w0, w9
    csel w0, w0, w9, lt
    ret
8:  mov w0, #0
    mov w1, #0
    ret

FN _bdl_item
    ldr w9, [x0, #SK_AUX]
    cbz w9, 8f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _bdl_view
    ldp x29, x30, [sp], #16
    cbz x0, 8f
    ldp w9, w10, [x0, #BV_HIDDEN]
    ldr w11, [x0, #BV_SHOWN]
    cmp w10, w11
    b.hs 8f
    add x0, x0, x10, lsl #5
    ldr w0, [x0, #BV_ITEMS+SK_ITEM]
    ret
8:  mov w0, #0
    ret

FN _bdl_view
    ENTER 32
    cbz x0, 8f
    mov x19, x0
    ISEMPTY x19
    b.eq 8f
    ldr w0, [x19, #SK_ITEM]
    bl _bdl_is
    cbz w0, 8f
    ADR x20, bd_view
    ADR x21, bd_key
    ldr x9, [x19, #SK_COMP]
    mov x22, #0
    mov x23, #0
    cbz x9, 1f
    ldr x22, [x9, #CM_HASH]
    ldr w23, [x9, #CM_LEN]
1:  ldr x24, [x19, #SK_AUX]
    ldp x9, x10, [x21]
    ldp x11, x12, [x21, #16]
    cmp x9, x22
    ccmp x10, x23, #0, eq
    ccmp x11, x24, #0, eq
    ccmp x12, #1, #0, eq
    mov x0, x20
    b.eq 9f
    str xzr, [x21, #24]
    mov x0, sp
    mov x1, x19
    bl _bdl_open
    cbz w0, 8f
    mov w25, #0                 ; the old ones go
2:  add x0, x20, #BV_ITEMS
    add x0, x0, x25, lsl #5
    bl _item_clear
    add w25, w25, #1
    cmp w25, #12
    b.lo 2b
    ldp w26, w9, [sp, #BC_N]
    mov w0, w26
    bl Lshown
    stp w26, w0, [x20, #BV_N]
    mov w27, w0
    mov w28, #0
    mov w25, #0
    ldr x24, [sp, #BC_ITEMS]
3:  cmp w25, w26
    b.hs 5f
    cmp w25, w27
    b.lo 4f
    ldr w9, [x24, #SK_COUNT]
    add w28, w28, w9
    b 41f
4:  add x0, x20, #BV_ITEMS
    add x0, x0, x25, lsl #5
    mov x1, x24
    bl _item_copy
41: add x24, x24, #SK_SIZE
    add w25, w25, #1
    b 3b
5:  ldr w9, [sp, #BC_SEL]
    stp w28, w9, [x20, #BV_HIDDEN]
    ldp w9, w10, [sp, #BC_W]
    mov w11, #94
    mul w12, w9, w11
    sdiv w12, w12, w10
    bic w12, w12, w12, asr #31
    cmp w12, w11
    csel w12, w12, w11, lt
    cmp w9, w10
    cset w9, ge
    stp w12, w9, [x20, #BV_FILL]
    mov w9, #12
    cmp w26, w9
    csel w9, w26, w9, lo
    add w9, w9, #3
    lsr w9, w9, #2
    cmp w9, #1
    csinc w9, w9, wzr, hi
    str w9, [x20, #BV_ROWS]
    mov x0, sp
    bl _bdl_free
    ldr x24, [x19, #SK_AUX]
    mov x9, #1
    stp x22, x23, [x21]
    stp x24, x9, [x21, #16]
    mov x0, x20
    LEAVE
8:  mov x0, #0
9:  LEAVE

; ---------------------------------------------------------------- a destroyed one

; _bdl_spill(EN*): ItemStack.onDestroyed: what a bundle holds, then what a container item holds by its slots, lies where
; the entity was, to be taken at once
FN _bdl_spill
    ENTER 176
    ; [sp] NV, [sp,#48] NI, [sp,#80] NV, [sp,#128] NV of the item
    mov x19, x0
    add x20, x19, #EN_STACK
    ldr x9, [x20, #SK_COMP]
    cbz x9, 9f
    mov x0, x20
    CSTR x1, "minecraft:bundle_contents"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #TAG_LIST
    b.ne 3f
    add x0, sp, #48
    mov x1, sp
    bl _nbtr_iter
1:  add x0, sp, #48
    add x1, sp, #80
    bl _nbtr_next
    cbz w0, 3f
    add x0, sp, #80
    bl Lone
    b 1b
3:  mov x0, x20
    CSTR x1, "minecraft:container"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #TAG_LIST
    b.ne 9f
    mov w21, #0                 ; slot
4:  add x0, sp, #48
    mov x1, sp
    bl _nbtr_iter
5:  add x0, sp, #48
    add x1, sp, #80
    bl _nbtr_next
    cbz w0, 6f
    add x0, sp, #128
    add x1, sp, #80
    CSTR x2, "slot"
    bl _nbtr_get
    cbz w0, 5b
    add x0, sp, #128
    bl _nbtr_int
    cmp x0, w21, uxtw
    b.ne 5b
    add x0, sp, #128
    add x1, sp, #80
    CSTR x2, "item"
    bl _nbtr_get
    cbz w0, 5b
    add x0, sp, #128
    bl Lone
    b 5b
6:  add w21, w21, #1
    cmp w21, #256
    b.lo 4b
9:  LEAVE
; one(const NV*): x19 the entity it falls out of
Lone:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #32]
    mov x1, x0
    add x0, sp, #16
    bl _item_nbt_read
    cbz w0, 1f
    ldr x0, [x19, #EN_LEVEL]
    add x1, sp, #16
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _ent_drop
    cbz x0, 1f
    str wzr, [x0, #EN_PICKUP]
1:  add x0, sp, #16
    bl _item_clear
    ldp x29, x30, [sp], #48
    ret

; ---------------------------------------------------------------- without the rest of the game, in tests
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.irp f, _rm_bundle, _sv_toss, _menu_touched, _menu_safe_take, _menu_safe_insert, _menu_may_pickup, _menu_may_place, _menu_shulker, _ent_drop, _lvl_sound, _snd_find, _stat_used
    .globl \f
    .weak_definition \f
\f:
    mov x0, #0
    ret
.endr
    .globl _iu_who
    .weak_definition _iu_who
_iu_who:
    mov x0, #0
    mov x1, #0
    ret
.text
