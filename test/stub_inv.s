; Stand-ins for item.s in unit tests: _inv_add with a limit a test can set, and plain stack rules
; (same item, damage and components pointer; the limit comes from the item record).
.include "macros.inc"
.include "parity.inc"

; _inv_add(IV*, SK *stack) -> 1 if all of it went in, as item.s. Takes at most _stub_inv_room items, lowers
; SK_COUNT by what it took and counts calls and items.
FN _inv_add
    ADR x9, _stub_inv_room
    ldr w10, [x9]
    ldr w11, [x1, #SK_COUNT]
    cmp w10, w11
    csel w12, w10, w11, lt
    sub w10, w10, w12
    str w10, [x9]
    sub w11, w11, w12
    str w11, [x1, #SK_COUNT]
    ADR x9, _stub_inv_calls
    ldp w10, w13, [x9]
    add w10, w10, #1
    add w13, w13, w12
    stp w10, w13, [x9]
    cmp w11, #0
    cset w0, eq
    ret

; _item_empty(SK*) -> 1 or 0
FN _item_empty
    ldp w9, w10, [x0]
    cmp w9, #0
    ccmp w10, #0, #4, ne
    cset w0, le
    ret

; _item_copy(SK *to, const SK *from): takes a reference on the components
FN _item_copy
    ldp x9, x10, [x1]
    ldp x11, x12, [x1, #16]
    stp x9, x10, [x0]
    stp x11, x12, [x0, #16]
    mov x0, x11
    b _item_comp_retain

; _item_same(SK*, SK*) -> 1 or 0
FN _item_same
    ldr w9, [x0, #SK_ITEM]
    ldr w10, [x1, #SK_ITEM]
    ldr w11, [x0, #SK_DAMAGE]
    ldr w12, [x1, #SK_DAMAGE]
    ldr x13, [x0, #SK_COMP]
    ldr x14, [x1, #SK_COMP]
    cmp w9, w10
    ccmp w11, w12, #0, eq
    ccmp x13, x14, #0, eq
    cset w0, eq
    ret

; _item_max(SK*) -> stack limit
FN _item_max
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w0, [x0, #SK_ITEM]
    bl _item_rec
    ldrh w0, [x0, #IT_MAXSTACK]
    ldp x29, x30, [sp], #16
    ret

; References are counted in CM_REFS and nothing is freed, so a test can check the balance.
FN _item_comp_retain
    cbz x0, 1f
    ldr w9, [x0, #CM_REFS]
    add w9, w9, #1
    str w9, [x0, #CM_REFS]
1:  ret
FN _item_comp_release
    cbz x0, 1f
    ldr w9, [x0, #CM_REFS]
    sub w9, w9, #1
    str w9, [x0, #CM_REFS]
1:  ret

; vitals.s, for tests that link neither it nor its stub. Weak: the real ones win.
.globl _vit_xp_add, _vit_hurt
.weak_definition _vit_xp_add
.weak_definition _vit_hurt
; _vit_xp_add(VT*, w1 points)
.p2align 2
_vit_xp_add:
    ADR x9, _stub_vit
    ldp w10, w11, [x9]
    add w10, w10, w1
    add w11, w11, #1
    stp w10, w11, [x9]
    ret
; _vit_hurt(VT*, w1 damage type, s0 amount, x2 attacker) -> 1
_vit_hurt:
    ADR x9, _stub_vit
    str w1, [x9, #8]
    str s0, [x9, #12]
    mov w0, #1
    ret


; _item_clear(SK*): empty again, its components given back. Weak: other stubs have it too
.globl _item_clear
.weak_definition _item_clear
.p2align 2
_item_clear:
    ldr x9, [x0, #SK_COMP]
    stp xzr, xzr, [x0]
    stp xzr, xzr, [x0, #16]
    mov x0, x9
    b _item_comp_release

.data
.p2align 2
.globl _stub_vit
_stub_vit: .long 0, 0, 0, 0             ; points, _vit_xp_add calls, last damage type, f32 amount
.globl _stub_inv_room, _stub_inv_calls
_stub_inv_room: .long 0x7fffffff
_stub_inv_calls: .long 0, 0             ; calls, items taken
