; Item stacks (SK), their component blobs (CM) and the player inventory (IV). Layouts in parity.inc.
; Main-thread data, except that blobs may be retained, released and read from any thread.
;
; Ownership: an SK owns one reference to its SK_COMP. Copy with _item_copy, hand over with _item_move,
; drop with _item_clear. The destination of all of these must hold a valid stack (zeroed = empty).
; A blob never changes after it is made. Its bytes are a complete NBT root compound, so
; _nbtr_root(CM_BYTES, CM_LEN) reads it. Keys carry their namespace and compounds are sorted at every
; depth, so equal components have equal bytes. Damage is never in the blob: it is SK_DAMAGE.
.include "macros.inc"
.include "parity.inc"

; nbt.s layouts
.set TAG_INT, 3
.set TAG_FLOAT, 5
.set TAG_DOUBLE, 6
.set TAG_BYTES, 7
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set TAG_INTS, 11
.set NW_BUF, 0
.set NW_LEN, 8
.set NW_SIZE, 32
.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_KEYLEN, 28
.set NV_KEY, 32
.set NV_SIZE, 48
.set NI_SIZE, 32
.set TAG_REG_ENTITY, 2      ; TG_REG

; INVSLOT d, base, wi: d = &((SK *)base)[wi]. Clobbers x16.
.macro INVSLOT d, iv, i
    lsl w16, \i, #5
    add \d, \iv, x16
.endm

; ---------------------------------------------------------------- component blobs

; _item_comp_retain(CM* or NULL) -> the same pointer
FN _item_comp_retain
    cbz x0, 1f
    mov w9, #1
    ldadd w9, w9, [x0]
1:  ret

; _item_comp_release(CM* or NULL): frees it with the last reference
FN _item_comp_release
    cbz x0, 1f
    mov w9, #-1
    ldaddal w9, w9, [x0]
    cmp w9, #1
    b.ne 1f
    b _rt_free
1:  ret

; raw(NW*, ptr, n): appends bytes as they are
Lraw:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov x20, x1
    mov x21, x2
1:  cmp x21, #8
    b.lo 2f
    ldr x2, [x20], #8
    rev x2, x2
    mov x0, x19
    mov x1, #0
    bl _nbtw_long
    sub x21, x21, #8
    b 1b
2:  cbz x21, 3f
    ldrb w2, [x20], #1
    mov x0, x19
    mov x1, #0
    bl _nbtw_byte
    sub x21, x21, #1
    b 2b
3:  ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; keycmp(a, w1 alen, b, w3 blen) -> <0, 0, >0, bytewise and shorter first
Lkeycmp:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w3, [sp, #16]
    cmp w1, w3
    csel w9, w1, w3, lo
    mov x1, x2
    mov x2, x9
    bl _memcmp
    ldp w1, w3, [sp, #16]
    cbnz w0, 1f
    sub w0, w1, w3
1:  ldp x29, x30, [sp], #32
    ret

; compound(NW*, const NV*): the entries sorted by key and the end tag. The last of equal keys wins,
; as in _nbtr_get.
Lcompound:
    ENTER 128
    ; [sp] NI, [sp,#32] NV of this entry, [sp,#80] NV of the smallest key so far
    mov x19, x0
    mov x20, x1
    mov x21, #0                     ; the key written last
    mov w22, #0
1:  mov x0, sp
    mov x1, x20
    bl _nbtr_iter
    mov w23, #0
2:  mov x0, sp
    add x1, sp, #32
    bl _nbtr_next
    cbz w0, 4f
    ldr x0, [sp, #32+NV_KEY]
    ldr w1, [sp, #32+NV_KEYLEN]
    cbz x21, 3f
    mov x2, x21
    mov w3, w22
    bl Lkeycmp
    cmp w0, #0
    b.le 2b
3:  cbz w23, 5f
    ldr x0, [sp, #32+NV_KEY]
    ldr w1, [sp, #32+NV_KEYLEN]
    ldr x2, [sp, #80+NV_KEY]
    ldr w3, [sp, #80+NV_KEYLEN]
    bl Lkeycmp
    cmp w0, #0
    b.gt 2b
5:  ldp q0, q1, [sp, #32]
    ldr q2, [sp, #64]
    stp q0, q1, [sp, #80]
    str q2, [sp, #112]
    mov w23, #1
    b 2b
4:  cbz w23, 9f
    ldr x21, [sp, #80+NV_KEY]
    ldr w22, [sp, #80+NV_KEYLEN]
    mov x0, x19
    mov x1, #0
    ldr w2, [sp, #80+NV_TYPE]
    bl _nbtw_byte
    mov x0, x19
    mov x1, #0
    mov w2, w22
    bl _nbtw_short
    mov x0, x19
    mov x1, x21
    mov w2, w22
    bl Lraw
    mov x0, x19
    add x1, sp, #80
    bl Lvalue
    b 1b
9:  mov x0, x19
    bl _nbtw_end
    LEAVE

; wrapper(const NV *compound) -> 1 if its only entry has an empty key. Lists of mixed types wrap
; their elements that way (nbt.s _nbtr_next), so a real one needs another wrapper around it.
Lwrapper:
    stp x29, x30, [sp, #-112]!
    mov x29, sp
    str x19, [sp, #16]
    mov x1, x0
    add x0, sp, #32
    bl _nbtr_iter
    mov w19, #0
    add x0, sp, #32
    add x1, sp, #64
    bl _nbtr_next
    cbz w0, 1f
    ldr w9, [sp, #64+NV_KEYLEN]
    cbnz w9, 1f
    add x0, sp, #32
    add x1, sp, #64
    bl _nbtr_next
    cmp w0, #0
    cset w19, eq
1:  mov w0, w19
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #112
    ret

; value(NW*, const NV*): the payload, with every compound inside it sorted
Lvalue:
    ENTER 80
    ; [sp] NI, [sp,#32] NV
    mov x19, x0
    mov x20, x1
    ldr w21, [x20, #NV_TYPE]
    cmp w21, #TAG_COMPOUND
    b.ne 1f
    bl Lcompound
    b 9f
1:  cmp w21, #TAG_LIST
    b.eq 4f
    cmp w21, #TAG_STRING
    b.ne 2f
    mov x1, #0
    ldr w2, [x20, #NV_COUNT]
    bl _nbtw_short
    b 3f
2:  cmp w21, #TAG_BYTES
    b.lo 3f
    mov x1, #0
    ldr w2, [x20, #NV_COUNT]
    bl _nbtw_int
3:  ldp x1, x2, [x20, #NV_PTR]
    sub x2, x2, x1
    mov x0, x19
    bl Lraw
    b 9f
    ; List: one common element type, or compounds with wrappers
4:  mov w22, #0
    mov x0, sp
    mov x1, x20
    bl _nbtr_iter
5:  mov x0, sp
    add x1, sp, #32
    bl _nbtr_next
    cbz w0, 6f
    cmp w22, #0
    ccmp w22, w0, #4, ne
    mov w9, #TAG_COMPOUND
    csel w22, w0, w9, eq
    b 5b
6:  mov x0, x19
    mov x1, #0
    mov w2, w22
    bl _nbtw_byte
    mov x0, x19
    mov x1, #0
    ldr w2, [x20, #NV_COUNT]
    bl _nbtw_int
    mov x0, sp
    mov x1, x20
    bl _nbtr_iter
7:  mov x0, sp
    add x1, sp, #32
    bl _nbtr_next
    cbz w0, 9f
    mov w23, w0
    mov w24, #0                     ; wrap it?
    cmp w22, #TAG_COMPOUND
    b.ne 8f
    mov w24, #1
    cmp w23, #TAG_COMPOUND
    b.ne 8f
    add x0, sp, #32
    bl Lwrapper
    mov w24, w0
8:  cbz w24, 10f
    mov x0, x19
    mov x1, #0
    mov w2, w23
    bl _nbtw_byte
    mov x0, x19
    mov x1, #0
    mov w2, #0
    bl _nbtw_short
10: mov x0, x19
    add x1, sp, #32
    bl Lvalue
    cbz w24, 7b
    mov x0, x19
    bl _nbtw_end
    b 7b
9:  LEAVE

; bare(const NV*) -> x0 key without "!" and "minecraft:", w1 its length, w2 1 if it had "!",
; w3 1 if it names a namespace. Leaf.
Lbare:
    ldr x4, [x0, #NV_KEY]
    ldr w1, [x0, #NV_KEYLEN]
    mov x0, x4
    mov w2, #0
    mov w3, #0
    cbz w1, 9f
    ldrb w9, [x0]
    cmp w9, #'!'
    b.ne 1f
    mov w2, #1
    add x0, x0, #1
    sub w1, w1, #1
1:  mov w9, #0
2:  cmp w9, w1
    b.hs 9f
    ldrb w10, [x0, w9, uxtw]
    add w9, w9, #1
    cmp w10, #':'
    b.ne 2b
    mov w3, #1
    cmp w9, #10
    b.ne 9f
    adr x11, Lminecraft
3:  ldrb w12, [x11], #1
    cbz w12, 4f
    sub w10, w9, #10
    ldrb w13, [x0, w10, uxtw]
    add w9, w9, #1
    cmp w12, w13
    b.eq 3b
    b 9f
4:  add x0, x0, #10
    sub w1, w1, #10
9:  ret
Lminecraft: .asciz "minecraft:"
    .p2align 2

; textis(ptr, w1 len, cstr) -> 1 if equal
Ltextis:
    mov w9, #0
1:  ldrb w10, [x2, w9, uxtw]
    cmp w9, w1
    b.hs 2f
    ldrb w11, [x0, w9, uxtw]
    add w9, w9, #1
    cbz w10, 3f
    cmp w10, w11
    b.eq 1b
3:  mov w0, #0
    ret
2:  cmp w10, #0
    cset w0, eq
    ret

; number(const NV*) -> x0, w1 = 1 if it is a number. Floats lose their fraction.
; crates/horizon-client-core/src/nbt_value.rs number
Lnumber:
    ldr w9, [x0, #NV_TYPE]
    sub w10, w9, #1
    cmp w10, #TAG_DOUBLE
    b.hs 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cmp w9, #TAG_FLOAT
    b.lo 2f
    bl _nbtr_num
    fcvtzs x0, d0
    b 3f
2:  bl _nbtr_int
3:  mov w1, #1
    ldp x29, x30, [sp], #16
    ret
1:  mov x0, #0
    mov w1, #0
    ret

; _item_comp_set(SK*, const NV *components): replaces the stack's damage and components with a
; saved patch. SK_ITEM must be set: values equal to the item's own are left out, as far as the
; pack knows them (stack size and durability).
; crates/horizon-items/src/item_nbt.rs decode_item, item_data.rs prototype_patch_for_item
FN _item_comp_set
    ENTER 144
    ; [sp] NW, [sp,#32] NW, [sp,#64] NI, [sp,#96] NV
    mov x19, x0
    mov x20, x1
    ldr x0, [x19, #SK_COMP]
    str xzr, [x19, #SK_COMP]
    str wzr, [x19, #SK_DAMAGE]
    bl _item_comp_release
    ldr w9, [x20, #NV_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 9f
    ldr w0, [x19, #SK_ITEM]
    bl _item_rec
    mov x21, x0
    mov w28, #0                     ; entries kept
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    add x0, sp, #64
    mov x1, x20
    bl _nbtr_iter
1:  add x0, sp, #64
    add x1, sp, #96
    bl _nbtr_next
    cbz w0, 6f
    mov w22, w0
    add x0, sp, #96
    bl Lbare
    mov x23, x0
    mov w24, w1
    mov w25, w2
    mov w26, w3
    CSTR x2, "net"                  ; a server's own bytes do not fit changed components
    bl Ltextis
    cbnz w0, 1b
    mov x0, x23
    mov w1, w24
    CSTR x2, "damage"
    bl Ltextis
    cbz w0, 2f
    cbnz w25, 3f
    add x0, sp, #96
    bl Lnumber
    bic x0, x0, x0, asr #63         ; not negative
    mov w9, #0x7fffffff
    cmp x0, x9
    csel x0, x0, x9, lo
    str w0, [x19, #SK_DAMAGE]
    b 1b
3:  ldr w9, [x21, #IT_MAXDMG]       ; "!damage" of an item without durability changes nothing
    cbz w9, 1b
    b 5f
2:  mov x0, x23
    mov w1, w24
    CSTR x2, "max_damage"
    bl Ltextis
    ldr w27, [x21, #IT_MAXDMG]
    cbnz w0, 4f
    mov x0, x23
    mov w1, w24
    CSTR x2, "max_stack_size"
    bl Ltextis
    cbz w0, 5f
    ldrh w27, [x21, #IT_MAXSTACK]
4:  cbz w25, 7f
    cbz w27, 1b
    b 5f
7:  cmp w22, #TAG_INT
    b.ne 5f
    add x0, sp, #96
    bl _nbtr_int
    cmp w0, w27
    b.eq 1b
5:  add w28, w28, #1                ; type, key with its namespace, value
    mov x0, sp
    mov x1, #0
    mov w2, w22
    bl _nbtw_byte
    mov x0, sp
    mov x1, #0
    ldr w2, [sp, #96+NV_KEYLEN]
    add w9, w2, #10
    cmp w26, #0
    csel w2, w9, w2, eq
    bl _nbtw_short
    cbz w25, 8f
    mov x0, sp
    mov x1, #0
    mov w2, #'!'
    bl _nbtw_byte
8:  cbnz w26, 10f
    mov x0, sp
    adr x1, Lminecraft
    mov x2, #10
    bl Lraw
10: mov x0, sp
    ldr x1, [sp, #96+NV_KEY]
    add x1, x1, w25, uxtw
    ldr w2, [sp, #96+NV_KEYLEN]
    sub w2, w2, w25
    bl Lraw
    mov x0, sp
    add x1, sp, #96
    bl Lvalue
    b 1b
6:  mov x0, sp
    bl _nbtw_end
    cbz w28, 11f
    add x0, sp, #96                 ; once more, now sorted by the full keys
    ldp x1, x2, [sp, #NW_BUF]
    bl _nbtr_root
    cbz w0, 11f
    add x0, sp, #32
    bl _nbtw_init
    add x0, sp, #32
    CSTR x1, ""
    bl _nbtw_begin
    add x0, sp, #32
    add x1, sp, #96
    bl Lcompound
    ldr x22, [sp, #32+NW_LEN]
    add x0, x22, #CM_BYTES
    bl _rt_alloc
    mov x23, x0
    mov w9, #1
    stp w9, w22, [x23, #CM_REFS]
    add x0, x23, #CM_BYTES
    ldr x1, [sp, #32+NW_BUF]
    mov x2, x22
    bl _memcpy
    add x0, x23, #CM_BYTES
    mov x1, x22
    bl _rt_hash64
    str x0, [x23, #CM_HASH]
    str x23, [x19, #SK_COMP]
    add x0, sp, #32
    bl _nbtw_free
11: mov x0, sp
    bl _nbtw_free
9:  LEAVE

; _item_comp_get(const SK*, cstr key, NV *out) -> the component's NBT type or 0. The key is the
; full one, "minecraft:custom_name" or "!minecraft:max_damage". Damage is SK_DAMAGE, not here.
FN _item_comp_get
    ldr x9, [x0, #SK_COMP]
    cbnz x9, 1f
    mov w0, #0
    ret
1:  stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x1, x2, [sp, #16]
    add x0, sp, #32
    add x1, x9, #CM_BYTES
    ldr w2, [x9, #CM_LEN]
    bl _nbtr_root
    cbz w0, 2f
    ldp x2, x0, [sp, #16]
    add x1, sp, #32
    bl _nbtr_get
2:  ldp x29, x30, [sp], #80
    ret

; has(const SK*, cstr key) -> 1 if the patch has that key
Lhas:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    add x2, sp, #16
    bl _item_comp_get
    cmp w0, #0
    cset w0, ne
    ldp x29, x30, [sp], #64
    ret

; ---------------------------------------------------------------- stacks

; _item_empty(const SK*) -> 1 or 0
FN _item_empty
    ldp w9, w10, [x0, #SK_ITEM]
    cmp w10, #0
    ccmp w9, #0, #4, gt
    cset w0, eq
    ret

; _item_clear(SK*): releases its components and makes it empty
FN _item_clear
    ldr x9, [x0, #SK_COMP]
    stp xzr, xzr, [x0]
    stp xzr, xzr, [x0, #16]
    mov x0, x9
    b _item_comp_release

; _item_tidy(SK*): a stack with nothing in it becomes the empty stack
FN _item_tidy
    ldp w9, w10, [x0, #SK_ITEM]
    cmp w10, #0
    ccmp w9, #0, #4, gt
    b.ne 1f
    b _item_clear
1:  ret

; _item_set(SK*, w1 item, w2 count): a plain stack
FN _item_set
    ldr x9, [x0, #SK_COMP]
    cmp w2, #0
    csel w1, w1, wzr, gt
    cmp w1, #0
    csel w2, w2, wzr, ne
    stp w1, w2, [x0]
    str xzr, [x0, #SK_DAMAGE]
    stp xzr, xzr, [x0, #16]
    mov x0, x9
    b _item_comp_release

; _item_copy(SK *dst, const SK *src)
FN _item_copy
    ldp q0, q1, [x1]
    ldr x9, [x1, #SK_COMP]
    cbz x9, 1f
    mov w10, #1
    ldadd w10, w10, [x9]
1:  ldr x9, [x0, #SK_COMP]
    stp q0, q1, [x0]
    mov x0, x9
    b _item_comp_release

; _item_move(SK *dst, SK *src): src becomes empty
FN _item_move
    cmp x0, x1
    b.eq 1f
    ldp q0, q1, [x1]
    ldr x9, [x0, #SK_COMP]
    stp q0, q1, [x0]
    stp xzr, xzr, [x1]
    stp xzr, xzr, [x1, #16]
    mov x0, x9
    b _item_comp_release
1:  ret

; _item_swap(SK*, SK*)
FN _item_swap
    ldp q0, q1, [x0]
    ldp q2, q3, [x1]
    stp q2, q3, [x0]
    stp q0, q1, [x1]
    ret

; _item_split(SK *dst, SK *src, w2 n): moves up to n items from src into dst, whose old stack goes
FN _item_split
    ldr w9, [x1, #SK_COUNT]
    cmp w2, w9
    b.lt 1f
    b _item_move
1:  cmp w2, #0
    b.gt 2f
    b _item_clear
2:  sub w9, w9, w2
    str w9, [x1, #SK_COUNT]
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    str w2, [sp, #24]
    bl _item_copy
    ldr x0, [sp, #16]
    ldr w2, [sp, #24]
    str w2, [x0, #SK_COUNT]
    ldp x29, x30, [sp], #32
    ret

; _item_same(const SK*, const SK*) -> 1 if same item, damage and components. Counts don't matter,
; but an empty stack only equals another empty one.
FN _item_same
    ldp w9, w10, [x0, #SK_ITEM]
    ldp w11, w12, [x1, #SK_ITEM]
    cmp w10, #0
    csel w9, w9, wzr, gt
    cmp w12, #0
    csel w11, w11, wzr, gt
    cmp w9, w11
    b.ne 8f
    cbz w9, 7f
    ldr w9, [x0, #SK_DAMAGE]
    ldr w11, [x1, #SK_DAMAGE]
    cmp w9, w11
    b.ne 8f
    ldr x0, [x0, #SK_COMP]
    ldr x1, [x1, #SK_COMP]
    cmp x0, x1
    b.eq 7f
    cbz x0, 8f
    cbz x1, 8f
    ldr w2, [x0, #CM_LEN]
    ldr w9, [x1, #CM_LEN]
    ldr x10, [x0, #CM_HASH]
    ldr x11, [x1, #CM_HASH]
    cmp w2, w9
    ccmp x10, x11, #0, eq
    b.ne 8f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x0, #CM_BYTES
    add x1, x1, #CM_BYTES
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret
7:  mov w0, #1
    ret
8:  mov w0, #0
    ret

; _item_max(const SK*) -> stack limit. crates/horizon-client/src/menu.rs stack_limit
FN _item_max
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr x9, [x19, #SK_COMP]
    cbz x9, 1f
    CSTR x1, "!minecraft:max_stack_size"
    bl Lhas
    cbnz w0, 2f
    mov x0, x19
    CSTR x1, "minecraft:max_stack_size"
    add x2, sp, #32
    bl _item_comp_get
    cmp w0, #TAG_INT
    b.ne 1f
    add x0, sp, #32
    bl _nbtr_int
    sub w9, w0, #1
    cmp w9, #99
    b.lo 3f
1:  ldr w0, [x19, #SK_ITEM]
    bl _item_rec
    ldrh w0, [x0, #IT_MAXSTACK]
    b 3f
2:  mov w0, #1
3:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #80
    ret

; _item_maxdmg(const SK*) -> durability, 0 = none. crates/horizon-items/src/item_data.rs max_damage
FN _item_maxdmg
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr x9, [x19, #SK_COMP]
    cbz x9, 1f
    CSTR x1, "!minecraft:max_damage"
    bl Lhas
    cbnz w0, 2f
    mov x0, x19
    CSTR x1, "minecraft:max_damage"
    add x2, sp, #32
    bl _item_comp_get
    cbz w0, 1f
    add x0, sp, #32
    bl _nbtr_int
    b 3f
1:  ldr w0, [x19, #SK_ITEM]
    bl _item_rec
    ldr w0, [x0, #IT_MAXDMG]
    b 3f
2:  mov w0, #0
3:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #80
    ret

; _item_damageable(const SK*) -> 1 if it has durability, damage and is not unbreakable.
; crates/horizon-client/src/stations.rs is_damageable
FN _item_damageable
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl _item_maxdmg
    cmp w0, #0
    b.le 8f
    ldr x9, [x19, #SK_COMP]
    cbz x9, 7f
    mov x0, x19
    CSTR x1, "minecraft:unbreakable"
    bl Lhas
    cbnz w0, 8f
    mov x0, x19
    CSTR x1, "!minecraft:damage"
    bl Lhas
    cbnz w0, 8f
    ldr w9, [x19, #SK_DAMAGE]       ; an item without durability needs a damage of its own
    cbnz w9, 7f
    ldr w0, [x19, #SK_ITEM]
    bl _item_rec
    ldr w9, [x0, #IT_MAXDMG]
    cbz w9, 8f
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _item_damaged(const SK*) -> 1 or 0. crates/horizon-client/src/stations.rs is_damaged
FN _item_damaged
    ldr w9, [x0, #SK_DAMAGE]
    cmp w9, #0
    b.le 1f
    b _item_damageable
1:  mov w0, #0
    ret

; _item_stackable(const SK*) -> 1 if it can share a slot with more of its kind
FN _item_stackable
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl _item_max
    cmp w0, #1
    b.le 1f
    mov x0, x19
    bl _item_damaged
    eor w0, w0, #1
    b 2f
1:  mov w0, #0
2:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _item_merge(SK *dst, SK *src, w2 limit) -> items moved. Fills dst up to limit from src when dst is
; empty or the same item and components.
FN _item_merge
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, #0
    mov x0, x20
    bl _item_empty
    cbnz w0, 9f
    mov x0, x19
    bl _item_empty
    cbnz w0, 2f
    mov x0, x19
    mov x1, x20
    bl _item_same
    cbz w0, 9f
    ldr w9, [x19, #SK_COUNT]
    ldr w10, [x20, #SK_COUNT]
    subs w22, w21, w9
    csel w22, w22, wzr, gt
    cmp w22, w10
    csel w22, w22, w10, lt
    add w9, w9, w22
    sub w10, w10, w22
    str w9, [x19, #SK_COUNT]
    str w10, [x20, #SK_COUNT]
    mov x0, x20
    bl _item_tidy
    b 9f
2:  ldr w10, [x20, #SK_COUNT]
    cmp w21, w10
    csel w22, w21, w10, lt
    cmp w22, #0
    csel w22, w22, wzr, gt
    mov x0, x19
    mov x1, x20
    mov w2, w22
    bl _item_split
9:  mov w0, w22
    LEAVE

; _item_consume(SK*, w1 n, w2 creative): uses up n items, none for a creative player
FN _item_consume
    cbnz w2, 1f
    ldr w9, [x0, #SK_COUNT]
    sub w9, w9, w1
    str w9, [x0, #SK_COUNT]
    b _item_tidy
1:  ret

; _item_hurt(SK*, w1 amount, w2 flags: 1 creative, 2 never break) -> 0 unchanged, 1 damaged,
; 2 broke (one item is gone). The amount is what is left after enchantments.
; crates/horizon-world/src/item_durability.rs
FN _item_hurt
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, #0
    tbnz w21, #0, 9f
    cbz w20, 9f
    bl _item_empty
    cbnz w0, 9f
    mov x0, x19
    bl _item_damageable
    cbz w0, 9f
    mov x0, x19
    bl _item_maxdmg
    mov w23, w0
    sub w9, w23, #1
    tst w21, #2
    csel w9, w9, w23, ne            ; the most it may reach
    ldr w24, [x19, #SK_DAMAGE]
    cmp w24, w23
    csel w24, w24, w23, lt
    add x10, x20, w24, sxtw
    sxtw x10, w10
    cmp w10, w9
    csel w10, w10, w9, lt
    cmp w10, #0
    csel w10, w10, wzr, gt
    str w10, [x19, #SK_DAMAGE]
    cmp w10, w24
    cset w22, ne
    cmp w10, w23
    b.lt 9f
    mov w22, #2
    ldr w9, [x19, #SK_COUNT]
    sub w9, w9, #1
    str w9, [x19, #SK_COUNT]
    mov x0, x19
    bl _item_tidy
9:  mov w0, w22
    LEAVE

; _item_ench_level(const SK*, cstr id) -> level of an enchantment on it, 0 = none
FN _item_ench_level
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str x1, [sp, #16]
    CSTR x1, "minecraft:enchantments"
    add x2, sp, #32
    bl _item_comp_get
    cbz w0, 1f
    add x0, sp, #32
    mov x1, x0
    ldr x2, [sp, #16]
    bl _nbtr_get
    cbz w0, 1f
    add x0, sp, #32
    bl _nbtr_int
1:  ldp x29, x30, [sp], #80
    ret

; _item_enchanted(const SK*) -> 1 if it has any enchantment
FN _item_enchanted
    stp x29, x30, [sp, #-96]!
    mov x29, sp
    CSTR x1, "minecraft:enchantments"
    add x2, sp, #48
    bl _item_comp_get
    cbz w0, 1f
    add x0, sp, #16
    add x1, sp, #48
    bl _nbtr_iter
    add x0, sp, #16
    add x1, sp, #48
    bl _nbtr_next
    cmp w0, #0
    cset w0, ne
1:  ldp x29, x30, [sp], #96
    ret

; _item_fuel(const SK*) -> burn ticks, 0 = not a fuel. crates/horizon-client/src/providers.rs
FN _item_fuel
    stp x29, x30, [sp, #-128]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr x9, [x19, #SK_COMP]
    cbz x9, 1f
    CSTR x1, "!minecraft:cooking_fuel"
    bl Lhas
    cbnz w0, 2f
    mov x0, x19
    CSTR x1, "minecraft:cooking_fuel"
    add x2, sp, #32
    bl _item_comp_get
    cbz w0, 1f
    add x0, sp, #80
    add x1, sp, #32
    CSTR x2, "speed_multiplier"
    bl _nbtr_get
    cbz w0, 2f
    add x0, sp, #80
    add x1, sp, #32
    CSTR x2, "burn_time"
    bl _nbtr_get
    cbz w0, 2f
    add x0, sp, #80
    bl Lnumber
    b 3f
1:  ldr w0, [x19, #SK_ITEM]
    bl _item_rec
    ldr w0, [x0, #IT_BURN]
    b 3f
2:  mov w0, #0
3:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #128
    ret

; holds(const NV *string) -> 1 if an entity holder ("id" or "#tag") covers the player
Lholds:
    ENTER 272
    add x1, sp, #16                 ; room for "minecraft:" in front
    mov x2, #240
    bl _nbtr_str
    cmp x0, #0
    b.le 8f
    add x19, sp, #16
    ldrb w20, [x19]
    cmp w20, #'#'
    cinc x19, x19, eq
    mov x0, x19
    mov w1, #':'
    bl _strchr
    cbnz x0, 1f
    sub x19, x19, #10
    mov x0, x19
    adr x1, Lminecraft
    mov x2, #10
    bl _memcpy
1:  cmp w20, #'#'
    b.ne 2f
    mov w0, #TAG_REG_ENTITY
    mov x1, x19
    bl _tag_find
    tbnz w0, #31, 8f
    mov w19, w0
    CSTR x0, "minecraft:player"
    bl _ent_find
    mov w1, w0
    mov w0, w19
    bl _tag_has
    b 9f
2:  mov x0, x19
    CSTR x1, "minecraft:player"
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    b 9f
8:  mov w0, #0
9:  LEAVE

; _item_eqslot(const SK*) -> w0 the slot it is worn in (IT_EQSLOT's numbers, 8 = main hand, 0 = none),
; w1 1 if a player may wear it. crates/horizon-client/src/mobs/equip.rs equippable
FN _item_eqslot
    ENTER 128
    ; [sp] NV, [sp,#48] NV, [sp,#96] NI
    mov x19, x0
    ldr x9, [x19, #SK_COMP]
    cbz x9, 7f
    CSTR x1, "!minecraft:equippable"
    bl Lhas
    cbnz w0, 8f
    mov x0, x19
    CSTR x1, "minecraft:equippable"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 7f
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "slot"
    bl _nbtr_get
    cbz w0, 8f
    adr x20, Lslotnames
    mov w21, #1
1:  add x0, sp, #48
    mov x1, x20
    bl _nbtr_is
    cbnz w0, 2f
    add x20, x20, #9
    add w21, w21, #1
    cmp w21, #8
    b.ls 1b
    b 8f
2:  mov w22, #1
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "allowed_entities"
    bl _nbtr_get
    cbz w0, 9f
    cmp w0, #TAG_LIST
    b.eq 3f
    add x0, sp, #48
    bl Lholds
    mov w22, w0
    b 9f
3:  mov w22, #0
    add x0, sp, #96
    add x1, sp, #48
    bl _nbtr_iter
4:  add x0, sp, #96
    add x1, sp, #48
    bl _nbtr_next
    cbz w0, 9f
    add x0, sp, #48
    bl Lholds
    cbz w0, 4b
    mov w22, #1
    b 9f
7:  ldr w0, [x19, #SK_ITEM]
    bl _item_rec
    ldrb w21, [x0, #IT_EQSLOT]
    mov w22, #1
    b 9f
8:  mov w21, #0
    mov w22, #0
9:  mov w0, w21
    mov w1, w22
    LEAVE
; IT_EQSLOT order, 9 bytes each
Lslotnames:
    .ascii "feet\0\0\0\0\0", "legs\0\0\0\0\0", "chest\0\0\0\0", "head\0\0\0\0\0"
    .ascii "body\0\0\0\0\0", "offhand\0\0", "saddle\0\0\0", "mainhand\0"
    .p2align 2

; ---------------------------------------------------------------- player inventory


Lchanged:                           ; (x0 IV*). Leaf, clobbers w9
    ldr w9, [x0, #IV_CHANGED]
    add w9, w9, #1
    str w9, [x0, #IV_CHANGED]
    ret

; _inv_free(const IV*) -> first empty slot 0..35, or -1
FN _inv_free
    mov w9, #0
1:  INVSLOT x10, x0, w9
    ldp w11, w12, [x10, #SK_ITEM]
    cmp w12, #0
    ccmp w11, #0, #4, gt
    b.eq 2f
    add w9, w9, #1
    cmp w9, #36
    b.lo 1b
    mov w9, #-1
2:  mov w0, w9
    ret

; space(IV*, const SK*) -> slot with room for more of it, or -1. The selected slot first, then the
; offhand, then 0..35. menu.rs slot_with_space (Inventory.getSlotWithRemainingSpace)
Lspace:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, #-2
1:  add w22, w21, #0
    cmn w21, #2
    b.ne 2f
    ldr w22, [x19, #IV_SELECTED]
    b 3f
2:  cmn w21, #1
    b.ne 3f
    mov w22, #40
3:  INVSLOT x23, x19, w22
    mov x0, x23
    mov x1, x20
    bl _item_same
    cbz w0, 4f
    mov x0, x23
    bl _item_stackable
    cbz w0, 4f
    mov x0, x23
    bl _item_max
    ldr w9, [x23, #SK_COUNT]
    cmp w9, w0
    b.ge 4f
    mov w0, w22
    b 9f
4:  add w21, w21, #1
    cmp w21, #36
    b.lt 1b
    mov w0, #-1
9:  LEAVE

; _inv_add(IV*, SK*) -> 1 if all of it went in. What does not fit stays in the stack, so 0 can also mean
; that part of it went in: compare SK_COUNT. menu.rs inventory_add (Inventory.add)
FN _inv_add
    mov w2, #0
; _inv_give(IV*, SK*, w2 creative): the same, but a creative player loses what does not fit and gets 1
FN _inv_give
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    ldr w24, [x20, #SK_COUNT]
    mov x0, x20
    bl _item_empty
    cbnz w0, 8f
    mov x0, x20
    bl _item_damaged
    cbz w0, 1f
    mov x0, x19                     ; damaged: whole, into an empty slot
    bl _inv_free
    tbnz w0, #31, 5f
    INVSLOT x0, x19, w0
    mov x1, x20
    bl _item_move
    b 6f
1:  ldr w22, [x20, #SK_COUNT]
    mov x0, x19
    mov x1, x20
    bl Lspace
    tbz w0, #31, 2f
    mov x0, x19
    bl _inv_free
    tbnz w0, #31, 4f
2:  INVSLOT x23, x19, w0
    mov x0, x20
    bl _item_max
    mov w2, w0
    mov x0, x23
    mov x1, x20
    bl _item_merge
4:  ldr w9, [x20, #SK_COUNT]
    cbz w9, 6f
    cmp w9, w22
    b.lt 1b
5:  cbz w21, 8f                     ; nothing went in this round
    mov x0, x20
    bl _item_clear
6:  mov x0, x19
    bl Lchanged
    mov w0, #1
    b 9f
8:  ldr w9, [x20, #SK_COUNT]        ; part of it may have gone in before
    cmp w9, w24
    b.eq 7f
    mov x0, x19
    bl Lchanged
7:  mov w0, #0
9:  LEAVE

; _inv_find(const IV*, const SK*) -> slot 0..35 with the same item and components, or -1
FN _inv_find
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, #0
    mov x0, x1
    bl _item_empty
    cbnz w0, 8f
1:  INVSLOT x0, x19, w21
    mov x1, x20
    bl _item_same
    cbnz w0, 9f
    add w21, w21, #1
    cmp w21, #36
    b.lo 1b
8:  mov w21, #-1
9:  mov w0, w21
    LEAVE

; _inv_count(const IV*, w1 item) -> how many of an item it holds, armour and offhand included
FN _inv_count
    mov w9, #0
    mov w10, #0
1:  INVSLOT x11, x0, w9
    ldp w12, w13, [x11, #SK_ITEM]
    cmp w12, w1
    ccmp w13, #0, #4, eq
    csel w13, w13, wzr, gt
    add w10, w10, w13
    add w9, w9, #1
    cmp w9, #IV_N
    b.lo 1b
    mov w0, w10
    ret

; _inv_swap(IV*, w1 a, w2 b): exchanges two slots, e.g. the selected one and 40 for the F key
FN _inv_swap
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    INVSLOT x1, x0, w1
    INVSLOT x9, x0, w2
    mov x0, x9
    bl _item_swap
    ldr x0, [sp, #16]
    bl Lchanged
    ldp x29, x30, [sp], #32
    ret

; _inv_hotbar(const IV*) -> the hotbar slot a picked item goes to: from the selected one on, the first
; empty, else the first not enchanted, else the selected. crates/horizon-world/src/player_inventory.rs
FN _inv_hotbar
    ENTER
    mov x19, x0
    ldr w20, [x19, #IV_SELECTED]
    mov w21, #0
1:  add w22, w20, w21
    cmp w21, #9
    b.lo 2f
    sub w22, w22, #9
2:  cmp w22, #9
    b.lo 3f
    sub w22, w22, #9
3:  INVSLOT x0, x19, w22
    cmp w21, #9
    b.hs 4f
    bl _item_empty
    cbnz w0, 9f
    b 5f
4:  bl _item_enchanted
    cbz w0, 9f
5:  add w21, w21, #1
    cmp w21, #18
    b.lo 1b
    mov w22, w20
9:  mov w0, w22
    LEAVE

; _inv_pick(IV*, w1 slot 0..35): selects a hotbar slot and exchanges it with that one
FN _inv_pick
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl _inv_hotbar
    mov w2, w0
    ldp x0, x1, [sp, #16]
    str w2, [x0, #IV_SELECTED]
    cmp w1, #36
    b.hs 1f
    bl _inv_swap
1:  ldp x29, x30, [sp], #32
    ret

; _inv_add_pick(IV*, SK*): puts a stack into the hotbar slot it selects. The stack that was there
; moves to the first empty slot, or is lost when there is none, as in vanilla (creative pick block).
FN _inv_add_pick
    ENTER
    mov x19, x0
    mov x20, x1
    bl _inv_hotbar
    str w0, [x19, #IV_SELECTED]
    INVSLOT x21, x19, w0
    mov x0, x21
    bl _item_empty
    cbnz w0, 1f
    mov x0, x19
    bl _inv_free
    tbnz w0, #31, 1f
    INVSLOT x0, x19, w0
    mov x1, x21
    bl _item_move
1:  mov x0, x21
    mov x1, x20
    bl _item_move
    mov x0, x19
    bl Lchanged
    LEAVE

; _inv_remove(IV*, w1 slot, w2 n, SK *out): takes up to n items out of a slot
FN _inv_remove
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    INVSLOT x1, x0, w1
    mov x0, x3
    bl _item_split
    ldr x0, [sp, #16]
    bl Lchanged
    ldp x29, x30, [sp], #32
    ret

; _inv_consume(IV*, w1 slot, w2 creative): uses up one item
FN _inv_consume
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    INVSLOT x0, x0, w1
    mov w1, #1
    bl _item_consume
    ldr x0, [sp, #16]
    bl Lchanged
    ldp x29, x30, [sp], #32
    ret

; _inv_clear(IV*): empties every slot
FN _inv_clear
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov w20, #0
1:  INVSLOT x0, x19, w20
    bl _item_clear
    add w20, w20, #1
    cmp w20, #IV_N
    b.lo 1b
    mov x0, x19
    bl Lchanged
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- NBT
; crates/horizon-items/src/item_nbt.rs (ItemStack.CODEC): {id, count, components}

; fields(NW*, const SK*): the entries of a stack's compound
Lfields:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w0, [x20, #SK_ITEM]
    bl _item_rec
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    mov x2, x0
    mov x0, x19
    CSTR x1, "id"
    bl _nbtw_string
    mov x0, x19
    CSTR x1, "count"
    ldr w2, [x20, #SK_COUNT]
    bl _nbtw_int
    ldr x21, [x20, #SK_COMP]
    ldr w22, [x20, #SK_DAMAGE]
    orr x9, x21, x22
    cbz x9, 9f
    mov x0, x19
    CSTR x1, "components"
    bl _nbtw_begin
    cbz x21, 1f
    mov x0, x19                     ; the blob without its root header and end tag
    add x1, x21, #CM_BYTES+3
    ldr w2, [x21, #CM_LEN]
    sub w2, w2, #4
    bl Lraw
1:  cbz w22, 2f
    mov x0, x19
    CSTR x1, "minecraft:damage"
    mov w2, w22
    bl _nbtw_int
2:  mov x0, x19
    bl _nbtw_end
9:  LEAVE

; _item_nbt_write(NW*, name or NULL in a list, const SK*): a stack's compound. Not for empty stacks.
FN _item_nbt_write
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x2, [sp, #16]
    bl _nbtw_begin
    ldp x0, x1, [sp, #16]
    bl Lfields
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    b _nbtw_end

; _item_nbt_read(SK *out, const NV*) -> 1, or 0 and an empty stack when it is none
FN _item_nbt_read
    ENTER 320
    ; [sp] NV, [sp,#64] id with room for a namespace in front
    mov x19, x0
    mov x20, x1
    bl _item_clear
    ldr w9, [x20, #NV_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 8f
    mov x0, sp
    mov x1, x20
    CSTR x2, "id"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 8f
    mov x0, sp
    add x1, sp, #80
    mov x2, #240
    bl _nbtr_str
    cmp x0, #0
    b.le 8f
    add x21, sp, #80
    mov x0, x21
    mov w1, #':'
    bl _strchr
    cbz x0, 1f
    cmp x0, x21                     ; ":stone" is minecraft's too
    b.ne 2f
    add x21, x21, #1
1:  sub x21, x21, #10
    mov x0, x21
    adr x1, Lminecraft
    mov x2, #10
    bl _memcpy
2:  mov x0, x21
    bl _item_find
    cmp w0, #0
    b.le 8f                         ; unknown, or air
    str w0, [x19, #SK_ITEM]
    mov x0, sp
    mov x1, x20
    CSTR x2, "count"
    bl _nbtr_get
    cbz w0, 3f
    mov x0, sp
    bl Lnumber
    cbnz w1, 4f
3:  mov x0, sp
    mov x1, x20
    CSTR x2, "Count"
    bl _nbtr_get
    cbz w0, 5f
    mov x0, sp
    bl Lnumber
4:  sub x9, x0, #1                  ; out of 1..99 counts as 1
    cmp x9, #99
    b.lo 6f
5:  mov w0, #1
6:  str w0, [x19, #SK_COUNT]
    mov x0, sp
    mov x1, x20
    CSTR x2, "components"
    bl _nbtr_get
    cbz w0, 7f
    mov x0, sp                      ; what a command or a file has may leave minecraft: out in the values as well
    add x1, sp, #48
    bl _comp_full
    mov x1, sp
    mov w22, w0
    cbz w22, 61f
    ldp x1, x2, [sp, #48+NW_BUF]
    add x0, sp, #80
    bl _nbtr_root
    add x1, sp, #80
61: mov x0, x19
    bl _item_comp_set
    cbz w22, 7f
    add x0, sp, #48
    bl _nbtw_free
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; _comp_full of snbt.s. Without that module components stay as they are. In a section of its own: from the same one the
; assembler ties the call above to this, and the linker never gets to put the real one in its place
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                         ; the linker takes the first label of a section as a strong one, weak or not
.globl _comp_full
.weak_definition _comp_full
_comp_full:
    mov w0, #0
    ret
.text

; _items_nbt_write(NW*, name, const SK*, w3 n): the list of a container's filled slots, each with
; its Slot. encode_items
FN _items_nbt_write
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    mov w23, #0
    mov w24, #0
1:  cmp w23, w22
    b.hs 2f
    INVSLOT x0, x21, w23
    bl _item_empty
    eor w0, w0, #1
    add w24, w24, w0
    add w23, w23, #1
    b 1b
2:  mov x0, x19
    mov x1, x20
    cmp w24, #0
    mov w9, #TAG_COMPOUND
    csel w2, w9, wzr, ne
    mov w3, w24
    bl _nbtw_list
    mov w23, #0
3:  cmp w23, w22
    b.hs 9f
    INVSLOT x24, x21, w23
    mov x0, x24
    bl _item_empty
    cbnz w0, 4f
    mov x0, x19
    CSTR x1, "Slot"
    mov w2, w23
    bl _nbtw_byte
    mov x0, x19
    mov x1, x24
    bl Lfields
    mov x0, x19
    bl _nbtw_end
4:  add w23, w23, #1
    b 3b
9:  LEAVE

; _items_nbt_read(SK*, w1 n, const NV *list or NULL): empties the slots, then fills them. decode_items
FN _items_nbt_read
    ENTER 128
    ; [sp] NI, [sp,#32] NV, [sp,#80] NV
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov w22, #0
1:  cmp w22, w20
    b.hs 2f
    INVSLOT x0, x19, w22
    bl _item_clear
    add w22, w22, #1
    b 1b
2:  cbz x21, 9f
    ldr w9, [x21, #NV_TYPE]
    cmp w9, #TAG_LIST
    b.ne 9f
    mov x0, sp
    mov x1, x21
    bl _nbtr_iter
3:  mov x0, sp
    add x1, sp, #32
    bl _nbtr_next
    cbz w0, 9f
    cmp w0, #TAG_COMPOUND
    mov w22, #0
    b.ne 4f
    add x0, sp, #80
    add x1, sp, #32
    CSTR x2, "Slot"
    bl _nbtr_get
    cbz w0, 4f
    add x0, sp, #80
    bl Lnumber
    and w22, w0, #0xff
4:  cmp w22, w20
    b.hs 3b
    INVSLOT x0, x19, w22
    add x1, sp, #32
    bl _item_nbt_read
    b 3b
9:  LEAVE

; _inv_nbt_write(NW*, const IV*): the player's Inventory list and, when anything is worn or held in
; the offhand, the equipment compound. crates/horizon-items/src/equipment.rs
FN _inv_nbt_write
    ENTER
    mov x19, x0
    mov x20, x1
    CSTR x1, "Inventory"
    mov x2, x20
    mov w3, #36
    bl _items_nbt_write
    mov w21, #0
    mov w22, #0                     ; equipment opened
    adr x23, Lequipment
1:  add w9, w21, #36
    INVSLOT x24, x20, w9
    mov x0, x24
    bl _item_empty
    cbnz w0, 3f
    cbnz w22, 2f
    mov w22, #1
    mov x0, x19
    CSTR x1, "equipment"
    bl _nbtw_begin
2:  mov x0, x19
    mov x1, x23
    mov x2, x24
    bl _item_nbt_write
3:  add x23, x23, #8
    add w21, w21, #1
    cmp w21, #5
    b.lo 1b
    cbz w22, 9f
    mov x0, x19
    bl _nbtw_end
9:  LEAVE
; IV slots 36..40, 8 bytes each
Lequipment:
    .ascii "feet\0\0\0\0", "legs\0\0\0\0", "chest\0\0\0", "head\0\0\0\0", "offhand\0"
    .p2align 2

; _inv_nbt_read(IV*, const NV *player): both of them. What is not there becomes empty.
FN _inv_nbt_read
    ENTER 96
    ; [sp] NV equipment, [sp,#48] NV
    mov x19, x0
    mov x20, x1
    add x0, sp, #48
    CSTR x2, "Inventory"
    bl _nbtr_get
    cmp w0, #0
    add x9, sp, #48
    csel x2, x9, xzr, ne
    mov x0, x19
    mov w1, #36
    bl _items_nbt_read
    mov x0, sp
    mov x1, x20
    CSTR x2, "equipment"
    bl _nbtr_get
    mov w22, w0
    mov w21, #0
    adr x23, Lequipment
1:  add w9, w21, #36
    INVSLOT x24, x19, w9
    cbz w22, 2f
    add x0, sp, #48
    mov x1, sp
    mov x2, x23
    bl _nbtr_get
    cbz w0, 2f
    mov x0, x24
    add x1, sp, #48
    bl _item_nbt_read
    b 3f
2:  mov x0, x24
    bl _item_clear
3:  add x23, x23, #8
    add w21, w21, #1
    cmp w21, #5
    b.lo 1b
    mov x0, x19
    bl Lchanged
    LEAVE
