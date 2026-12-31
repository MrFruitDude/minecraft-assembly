; entname.s: the custom names of entities. Entity.getCustomName, setCustomName, isCustomNameVisible
; Horizon: mobs/living.rs custom_name_tag, entity_nbt/names.rs, game/interface/names.rs name_mob
;
; The name itself is the tag CustomName in the compound entsave.s keeps for each entity: the whole text component, saved
; as it came. Here are the ways to it. EF2_NAMED in EN_FLAGS says that there is one, so an entity without a name costs
; one test. The text as the font wants it is made once and stays beside the compound.
;   _name_init()                                    once, before a world is opened
;   _name_get(const EN*) -> CT* or 0                score.inc: CT_TEXT with section-sign codes, CT_DATA the component.
;                                                   Valid until the name changes
;   _name_comp(const NV*) -> CT* or 0               any component, for the font. The caller frees it: _sb_comp_free
;   _name_plain(const EN*, out, x2 cap) -> x0       its name without colours; length, 0 without a name
;   _name_display(const EN*, out, x2 cap) -> x0     the same, or the name of its type
;   _name_item(const SK*, out, x2 cap) -> x0        a stack's custom name without colours; length, 0 without one
;   _name_shown(const EN*) -> w0                    CustomNameVisible
;   _name_set(EN*, const NV* or 0)                  a component as NBT; 0 takes the name away
;   _name_show(EN*, w1)                             CustomNameVisible
;   _name_from_item(EN*, const SK*) -> w0           1 when the stack has a custom name: the entity has it now
;   _name_put(NW*, cstr key, const EN*)             the component under that key; nothing without a name
;   _name_copy(const EN *from, EN *to)              name and visibility, for a mob that becomes another
; Main thread. A server's names are remote.s's.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "score.inc"

.set TAG_BYTE, 1
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set NV_PTR, 0              ; nbt.s
.set NV_END, 8
.set NV_TYPE, 16
.set NV_SIZE, 48

.section __TEXT,__cstring,cstring_literals
Lk_name: .asciz "CustomName"
Lk_shown: .asciz "CustomNameVisible"
.section __TEXT,__const
Lone: .byte 1
.text
.p2align 2

FN _name_init
    ADR x9, _sb_comp_free
    ADR x10, _entsave_name_free
    str x9, [x10]
    ret

FN _name_shown
    ldr w9, [x0, #EN_FLAGS]
    ubfx w0, w9, #17, #1             ; EF2_NAMESHOWN
    ret

FN _name_get
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_NAMED
    b.ne 1f
    mov x0, #0
    ret
1:  ENTER NV_SIZE
    mov x19, x0
    bl _entsave_name_slot
    cbz x0, 9f
    ldr x0, [x0]
    cbnz x0, 9f
    mov x0, x19
    ADR x1, Lk_name
    mov x2, sp
    bl _entsave_nbt
    mov x0, sp
    bl _name_comp
    cbz x0, 9f
    mov x24, x0
    mov x0, x19
    bl _entsave_name_slot
    str x24, [x0]
    mov x0, x24
9:  LEAVE

; _name_comp(const NV*) -> CT*, the caller's: a component as it was read, for the font. 0 when it is none
FN _name_comp
    ENTER
    ; as in a packet: the type, then the payload with what stands before the first element
    ldr w20, [x0, #NV_TYPE]
    mov x10, #2                     ; the length of a string
    cmp w20, #TAG_STRING
    b.eq 1f
    mov x10, #5                     ; type and length of a list
    cmp w20, #TAG_LIST
    b.eq 1f
    mov x10, #0
    cmp w20, #TAG_COMPOUND
    b.ne 8f
1:  ldp x21, x22, [x0, #NV_PTR]
    sub x21, x21, x10
    sub x22, x22, x21
    add x0, x22, #1
    bl _rt_alloc
    mov x23, x0
    strb w20, [x0], #1
    mov x1, x21
    mov x2, x22
    bl _memcpy
    mov x0, x23
    add x1, x22, #1
    mov w2, #CTK_TEXT
    bl _sb_comp
    mov x24, x0
    mov x0, x23
    bl _rt_free
    mov x0, x24
    LEAVE
8:  mov x0, #0
    LEAVE

FN _name_plain
    ENTER
    mov x19, x1
    mov x20, x2
    bl _name_get
    cbz x0, 1f
    ldr x0, [x0, #CT_TEXT]
1:  mov x1, x19
    mov x2, x20
    bl Lplain
    LEAVE

FN _name_item
    ENTER NV_SIZE
    mov x19, x1
    mov x20, x2
    mov x21, #0
    ldr w9, [x0, #SK_COUNT]
    cmp w9, #0
    b.le 1f
    CSTR x1, "minecraft:custom_name"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 1f
    mov x0, sp
    bl _name_comp
    mov x21, x0
1:  mov x0, #0
    cbz x21, 2f
    ldr x0, [x21, #CT_TEXT]
2:  mov x1, x19
    mov x2, x20
    bl Lplain
    mov x22, x0
    cbz x21, 3f
    mov x0, x21
    bl _sb_comp_free
3:  mov x0, x22
    LEAVE

; Lplain(x0 cstr or 0, x1 out, x2 cap) -> x0 length: without section signs and their codes, cut between two characters.
; Leaf.
Lplain:
    mov x9, x1
    cbz x2, 8f
    add x10, x1, x2
    sub x10, x10, #1                ; the end stays free for the NUL
    cbz x0, 7f
1:  ldrb w11, [x0]
    cbz w11, 7f
    cmp w11, #0xc2
    b.ne 2f
    ldrb w12, [x0, #1]
    cmp w12, #0xa7
    b.ne 2f
    add x0, x0, #2
    ldrb w12, [x0]
    cbz w12, 7f
    add x0, x0, #1
    b 1b
2:  mov w13, #1                     ; bytes of this character
    cmp w11, #0xc0
    cinc w13, w13, hs
    cmp w11, #0xe0
    cinc w13, w13, hs
    cmp w11, #0xf0
    cinc w13, w13, hs
    add x14, x9, x13
    cmp x14, x10
    b.hi 7f
3:  ldrb w11, [x0]
    cbz w11, 7f
    add x0, x0, #1
    strb w11, [x9], #1
    subs w13, w13, #1
    b.ne 3b
    b 1b
7:  strb wzr, [x9]
8:  sub x0, x9, x1
    ret

FN _name_display
    ENTER 128
    mov x19, x0
    mov x20, x1
    mov x21, x2
    bl _name_plain
    cbnz x0, 9f
    CSTR x0, "minecraft:entity_type"
    ldr w1, [x19, #EN_TYPE]
    bl _reg_name
    CSTR x9, "minecraft:generic"
    cmp x0, #0
    csel x0, x0, x9, ne
    str x0, [sp]
    add x0, sp, #16
    mov x1, #112
    CSTR x2, "entity.%s"
    bl _snprintf
    add x9, sp, #16
1:  ldrb w10, [x9], #1
    cbz w10, 2f
    cmp w10, #':'
    b.ne 1b
    mov w10, #'.'
    strb w10, [x9, #-1]
    b 1b
2:  add x0, sp, #16
    bl _gui_trd
    mov x1, x20
    mov x2, x21
    bl Lplain
9:  LEAVE

FN _name_set
    mov x2, x1
    ADR x1, Lk_name
    b _entsave_tag

FN _name_show
    ldr w9, [x0, #EN_FLAGS]
    ubfx w9, w9, #17, #1             ; EF2_NAMESHOWN
    cmp w1, #0
    cset w10, ne
    cmp w9, w10
    b.ne 1f
    ret
1:  ENTER NV_SIZE
    ADR x9, Lone
    add x10, x9, #1
    stp x9, x10, [sp, #NV_PTR]
    mov w9, #TAG_BYTE
    str w9, [sp, #NV_TYPE]
    mov x9, sp
    cmp w1, #0
    csel x2, x9, xzr, ne            ; only a visible one is written
    ADR x1, Lk_shown
    bl _entsave_tag
    LEAVE

FN _name_from_item
    ENTER NV_SIZE
    mov x19, x0
    mov x0, x1
    CSTR x1, "minecraft:custom_name"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 9f
    mov x0, x19
    mov x1, sp
    bl _name_set
    mov w0, #1
9:  LEAVE

FN _name_put
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov x0, x2
    bl _name_get
    cbz x0, 9f
    mov x21, x0
    mov x0, x20
    bl _strlen
    mov x22, x0
    ldrb w9, [x21, #CT_DATA]
    strb w9, [sp]
    lsr w9, w22, #8
    strb w9, [sp, #1]
    strb w22, [sp, #2]
    mov x0, x19
    mov x1, sp
    mov x2, #3
    bl _nbtw_raw
    mov x0, x19
    mov x1, x20
    mov x2, x22
    bl _nbtw_raw
    mov x0, x19
    add x1, x21, #CT_DATA + 1
    ldr w2, [x21, #CT_LEN]
    sub w2, w2, #1
    bl _nbtw_raw
9:  LEAVE

FN _name_copy
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #(EF2_NAMED | EF2_NAMESHOWN)
    b.ne 1f
    ret
1:  ENTER NV_SIZE
    mov x19, x0
    mov x20, x1
    ADR x1, Lk_name
    mov x2, sp
    bl _entsave_nbt
    cbz w0, 2f
    mov x0, x20
    mov x1, sp
    bl _name_set
2:  mov x0, x19
    bl _name_shown
    mov w1, w0
    mov x0, x20
    bl _name_show
    LEAVE
