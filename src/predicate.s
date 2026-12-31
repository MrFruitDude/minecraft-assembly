; Predicates of data packs and those typed into a command, evaluated on their data as it is: nothing is compiled.
;   _pred_if(x0 id, or SNBT that begins with "{", x1 const CS*) -> w0 1, 0: "execute if predicate"; -1 no predicate has that name
;   _pred_sel(x0 id, x1 handle) -> w0 the same: "predicate=" of a selector
;   _pred_nbt(x0 SNBT, x1 handle) -> w0 1 when the entity's data has all of that: "nbt=" of a selector
;   _pred_hand(const NV* an ItemPredicate, x1 handle) -> w0 1 when the main hand's stack fits: the lock of a container
;   _pred_check(x0 SNBT, x1 buffer, x2 its size) -> w0 1, or 0 and why it cannot be a predicate. Not once per tick
; Rules, below reference/horizon/crates: horizon-client/src/advancements.rs (conditions_with, condition_leaf, location, block,
; entity_on, item), horizon-world/src/loot/level_checks.rs, horizon-command/src/codec.rs (what is refused when it is typed),
; horizon-client/src/game/interface/{advancements,scoreboard}/mod.rs (which facts a command gives).
; Whatever cannot be answered here fails; docs/PARITY-predicate.md has the list. As in Horizon random_chance is drawn only in the
; predicate the command names, not in one that is named inside it, nor in a selector: there it fails.
; Facts come from the operations of gamecmd.s and from the entity's own data. Main thread, not to be called from itself.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "command.inc"
.include "score.inc"
.include "nbtree.inc"

.set TAG_BYTE, 1
.set TAG_LONG, 4
.set TAG_FLOAT, 5
.set TAG_DOUBLE, 6
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set NW_BUF, 0                  ; of nbt.s
.set NW_LEN, 8
.set NW_SIZE, 32
.set NAME, 256                  ; an id with its NUL
.set TESTS, 4096                ; as many as K_ITEMTEST takes
.set DEPTH, 512                 ; loot/nesting.rs, MAX_DEPTH
; numbers of the registries whose tags the pack has: TG_REG
.set R_BLOCK, 0
.set R_ITEM, 1
.set R_ENTITY, 2
.set R_FLUID, 3
.set R_BIOME, 4
; slots as SlotRanges counts them
.set S_MAINHAND, 98
.set S_OFFHAND, 99
.set S_FEET, 100
.set S_BODY, 105

; CT: what a condition is asked about. x28 is one everywhere below
.set CT_WHO, 0                  ; handle, 0 nobody
.set CT_AT, 8                   ; f64[3] origin
.set CT_NAMED, 32               ; u32 1 = no random_chance here
.set CT_SCORES, 36              ; u32 1 = scores can be asked for
.set CT_SIZE, 48

.zerofill __DATA,__bss,pd_scr,32,3      ; an arena of its own: a command may have data of its own in the other one
.zerofill __DATA,__bss,pd_nh,8,3        ; the handle whose data pd_nt is
.zerofill __DATA,__bss,pd_nt,8,3
.zerofill __DATA,__bss,pd_tests,TESTS,3
.zerofill __DATA,__bss,pd_depth,4,2
.zerofill __DATA,__bss,pd_in,4,2        ; 1 = the arena here is the one in use

.macro LD r, sym
    adrp x\r, \sym@PAGE
    ldr x\r, [x\r, \sym@PAGEOFF]
.endm
.macro ST r, sym                ; clobbers x17
    adrp x17, \sym@PAGE
    str x\r, [x17, \sym@PAGEOFF]
.endm
.macro F v, name                ; x0 = that entry of \v, or 0
    mov x0, \v
    CSTR x1, "\name"
    bl field
.endm
.text

; ---------------------------------------------------------------- values

; field(x0 NT* or 0, x1 cstr) -> x0 NT* of that entry when the first is a compound, or 0
field:
    cbz x0, 1f
    ldr w9, [x0, #NT_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 2f
    b _nt_get
2:  mov x0, #0
1:  ret
; idof(x0 bytes, w1 how many, x2 out[NAME]) -> w0 1: that id with its namespace; 0 it is too long. Leaf
idof:
    cmp w1, #NAME-16
    b.hs 8f
    mov w9, #0
1:  cmp w9, w1
    b.hs 2f
    ldrb w10, [x0, w9, uxtw]
    add w9, w9, #1
    cmp w10, #':'
    b.ne 1b
    b 4f
2:  ADR x9, pd_mc
3:  ldrb w10, [x9], #1
    cbz w10, 4f
    strb w10, [x2], #1
    b 3b
4:  cbz w1, 5f
    sub w1, w1, #1
    ldrb w10, [x0], #1
    strb w10, [x2], #1
    b 4b
5:  strb wzr, [x2]
    mov w0, #1
    ret
8:  strb wzr, [x2]
    mov w0, #0
    ret
.section __TEXT,__cstring,cstring_literals
pd_mc: .asciz "minecraft:"
.text
; textof(x0 NT*, x1 out[NAME]) -> w0 1 when it is a string that fits, NUL-terminated there. Leaf
textof:
    strb wzr, [x1]
    cbz x0, 8f
    ldp w9, w10, [x0, #NT_TYPE]
    cmp w9, #TAG_STRING
    b.ne 8f
    cmp w10, #NAME
    b.hs 8f
    ldr x11, [x0, #NT_V]
1:  cbz w10, 2f
    sub w10, w10, #1
    ldrb w9, [x11], #1
    strb w9, [x1], #1
    b 1b
2:  strb wzr, [x1]
    mov w0, #1
    ret
8:  mov w0, #0
    ret
; number(x0 NT* or 0) -> w0 1 when it is a number, d0. Leaf
number:
    cbz x0, 8f
    ldr w9, [x0, #NT_TYPE]
    ldr x10, [x0, #NT_V]
    cbz w9, 8f
    cmp w9, #TAG_DOUBLE
    b.hi 8f
    b.eq 1f
    cmp w9, #TAG_FLOAT
    b.eq 2f
    scvtf d0, x10
    mov w0, #1
    ret
1:  fmov d0, x10
    mov w0, #1
    ret
2:  fmov s0, w10
    fcvt d0, s0
    mov w0, #1
    ret
8:  mov w0, #0
    ret
; whole(x0 NT* or 0) -> w0 1 when it is a whole number, x1. Leaf
whole:
    cbz x0, 8f
    ldr w9, [x0, #NT_TYPE]
    ldr x1, [x0, #NT_V]
    sub w9, w9, #TAG_BYTE
    cmp w9, #TAG_LONG-TAG_BYTE
    cset w0, ls
    ret
8:  mov w0, #0
    ret
; wants(x0 NT* or 0, w1 0 or 1) -> w0 1 when it is no truth value or that one. Leaf
wants:
    cbz x0, 1f
    ldr w9, [x0, #NT_TYPE]
    cmp w9, #TAG_BYTE
    b.ne 1f
    ldr x9, [x0, #NT_V]
    cmp x9, #0
    cset w9, ne
    cmp w9, w1
    cset w0, eq
    ret
1:  mov w0, #1
    ret
; range(x0 NT* or 0, d0) -> w0 1 when d0 is that number, or in its "min" and "max". range_f; range_i is the same
range:
    cbnz x0, 1f
    mov w0, #1
    ret
1:  ENTER
    mov x19, x0
    fmov d8, d0
    bl number
    cbz w0, 2f
    fabd d0, d0, d8
    ldr d1, tiny
    fcmp d0, d1
    cset w0, mi
    LEAVE
2:  mov w20, #0
    ldr w9, [x19, #NT_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 9f
    F x19, min
    bl number
    cbz w0, 3f
    fcmp d8, d0
    b.lt 9f
3:  F x19, max
    bl number
    cbz w0, 4f
    fcmp d8, d0
    b.gt 9f
4:  mov w20, #1
9:  mov w0, w20
    LEAVE
.p2align 3
tiny: .double 1e-9
; bounds(x0 NT* or 0, d0, w1 1 = they are squared first) -> w0. movement_range: exact, and a bound that is no number fails
bounds:
    cbnz x0, 1f
    mov w0, #1
    ret
1:  ENTER
    mov x19, x0
    mov w21, w1
    fmov d8, d0
    mov w20, #0
    bl number
    cbz w0, 2f
    fmul d1, d0, d0
    cmp w21, #0
    fcsel d0, d1, d0, ne
    fcmp d0, d8
    cset w0, eq
    LEAVE
2:  ldr w9, [x19, #NT_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 9f
.irp k, min, max
    F x19, \k
    cbz x0, 3f
    bl number
    cbz w0, 9f
    fmul d1, d0, d0
    cmp w21, #0
    fcsel d0, d1, d0, ne
    fcmp d8, d0
    .ifc \k, min
    b.lt 9f
    .else
    b.gt 9f
    .endif
3:
.endr
    mov w20, #1
9:  mov w0, w20
    LEAVE
; idin(x0 NT* or 0, w1 R_*, w2 id, x3 its name) -> w0 1 when it is that id, a #tag that has it, or a list with one of these.
; id_matches
idin:
    ENTER NAME+16
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov x22, x3
    mov w23, #1
    cbz x19, 9f
    ldp w9, w24, [x19, #NT_TYPE]
    ldr x25, [x19, #NT_V]
    cmp w9, #TAG_STRING
    b.eq 2f
    mov w23, #0
    cmp w9, #TAG_LIST
    b.ne 9f
1:  cbz w24, 9f
    sub w24, w24, #1
    ldr x0, [x25], #8
    mov w1, w20
    mov w2, w21
    mov x3, x22
    bl idin
    cbz w0, 1b
    mov w23, #1
    b 9f
2:  mov w23, #0
    cbz w24, 9f
    ldrb w9, [x25]
    mov x0, x25
    mov w1, w24
    mov x2, sp
    cmp w9, #'#'
    b.eq 3f
    bl idof
    mov x0, sp
    mov x1, x22
    bl _strcmp
    cmp w0, #0
    cset w23, eq
    b 9f
3:  add x0, x0, #1
    sub w1, w1, #1
    bl idof
    mov w0, w20
    mov x1, sp
    bl _tag_find
    mov w1, w21
    bl _tag_has
    mov w23, w0
9:  mov w0, w23
    LEAVE
; op(w0 K_*, x1 handle, x2 QA*) -> x0
op:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x1, x2, [sp, #16]
    add x9, x0, #KC_OP/8
    lsl x9, x9, #3
    bl _gc_kc                           ; a leaf that uses x0 only
    ldr x9, [x0, x9]
    mov x0, #0
    ldp x1, x2, [sp, #16]
    cbz x9, 1f
    blr x9
1:  ldp x29, x30, [sp], #32
    ret
; clear(x0 QA*). Leaf
clear:
    mov w9, #QA_SIZE
1:  stp xzr, xzr, [x0], #16
    subs w9, w9, #16
    b.ne 1b
    ret
; full(): the arena is full. A gigabyte: not from what a level holds
full:
    CSTR x0, "predicate: out of memory"
    bl _rt_panic

; ---------------------------------------------------------------- blocks and places

; member(w0 state, x1 property, x2 value) -> w0 its place among the values of that property, -1 when it is none of them
member:
    ENTER
    mov x19, x1
    mov x20, x2
    bl _st_with
    mov w21, w0
    mov x1, x19
    bl _st_get_str
    cbz x0, 8f
    mov x1, x20
    bl _strcmp
    cbnz w0, 8f
    mov w0, w21
    mov x1, x19
    bl _st_get
    LEAVE
8:  mov w0, #-1
    LEAVE
; rank(w0 state, x1 property, x2 value) -> w0 1 and w1 by which it is compared (state_ranges.rs): numbers as numbers, false
; before true, directions in the order of their enum, the others as the property lists them. w0 0: no such value
rank:
    ENTER
    mov x20, x2
    bl member
    tbnz w0, #31, 8f
    mov w21, w0
    ldrb w9, [x20]
    sub w9, w9, #'0'
    cmp w9, #10
    b.hs 1f
    mov x0, x20
    bl _atoi
    mov w1, w0
    b 7f
1:  ADR x22, ranks
    mov w23, #0
2:  ldr x1, [x22], #8
    cbz x1, 6f
    mov x0, x20
    bl _strcmp
    cbz w0, 5f
    add w23, w23, #1
    b 2b
5:  mov w21, w23
6:  mov w1, w21
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
.section __DATA,__const
.p2align 3
ranks:
.irp w, false, true, down, up, north, south, west, east
    .section __TEXT,__cstring,cstring_literals
7:  .asciz "\w"
    .section __DATA,__const
    .quad 7b
.endr
    .quad 0
.text
; java(x0 text) -> w0 1 when it is a number, w1: Integer.parseInt for the short ones a state has. Leaf
java:
    mov w1, #0
    mov w9, #0
    ldrb w10, [x0]
    mov w12, #0
    cmp w10, #'-'
    cset w12, eq
    cinc x0, x0, eq
    cmp w10, #'+'
    cinc x0, x0, eq
1:  ldrb w10, [x0], #1
    cbz w10, 2f
    sub w10, w10, #'0'
    cmp w10, #10
    b.hs 8f
    mov w11, #10
    madd w1, w1, w11, w10
    add w9, w9, #1
    b 1b
2:  cmp w9, #0
    cset w0, ne
    cmp w12, #0
    cneg w1, w1, ne
    ret
8:  mov w0, #0
    ret
; stated(x0 NT* or 0, w1 state) -> w0 1 when each property is as asked. state_properties
.set SD_KEY, 0
.set SD_VAL, NAME
.set SD_SIZE, NAME*2
stated:
    ENTER SD_SIZE
    mov w19, w1
    mov w20, #1
    cbz x0, 9f
    ldp w9, w21, [x0, #NT_TYPE]
    ldr x22, [x0, #NT_V]
    cmp w9, #TAG_COMPOUND
    b.ne 9f
1:  mov w20, #1
    cbz w21, 9f
    sub w21, w21, #1
    mov w20, #0
    ldr x23, [x22], #8
    ldr w24, [x23, #NT_KL]
    cmp w24, #NAME
    b.hs 9f
    add x0, sp, #SD_KEY
    ldr x1, [x23, #NT_KEY]
    mov x2, x24
    bl _memcpy
    strb wzr, [sp, x24]
    mov w0, w19
    add x1, sp, #SD_KEY
    bl _st_get_str
    cbz x0, 9f
    mov x24, x0                         ; what it is
    ldr w9, [x23, #NT_TYPE]
    cmp w9, #TAG_STRING
    b.eq 3f
    cmp w9, #TAG_COMPOUND
    b.eq 5f
    cmp w9, #TAG_BYTE
    b.eq 2f
    mov x0, x23
    bl whole
    cbz w0, 9b
    mov x25, x1
    mov x0, x24
    bl java
    cbz w0, 9f
    cmp x25, w1, sxtw
    b.eq 1b
    b 9f
2:  ldr x9, [x23, #NT_V]
    CSTR x1, "true"
    CSTR x10, "false"
    cmp x9, #0
    csel x1, x1, x10, ne
    mov x0, x24
    bl _strcmp
    cbz w0, 1b
    b 9f
3:  mov x0, x23
    add x1, sp, #SD_VAL
    bl textof
    cbz w0, 9f
    mov x0, x24
    add x1, sp, #SD_VAL
    bl _strcmp
    cbz w0, 1b
    mov x0, x24
    bl java
    cbz w0, 9f
    mov w25, w1
    add x0, sp, #SD_VAL
    bl java
    cbz w0, 9f
    cmp w1, w25
    b.eq 1b
    b 9f
5:  mov w0, w19
    add x1, sp, #SD_KEY
    mov x2, x24
    bl rank
    cbz w0, 9f
    mov w25, w1
.irp k, min, max
    F x23, \k
    cbz x0, 6f
    add x1, sp, #SD_VAL
    bl textof
    cbz w0, 9f
    mov w0, w19
    add x1, sp, #SD_KEY
    add x2, sp, #SD_VAL
    bl rank
    cbz w0, 9f
    cmp w25, w1
    .ifc \k, min
    b.lt 9f
    .else
    b.gt 9f
    .endif
6:
.endr
    b 1b
9:  mov w0, w20
    LEAVE
; placed(x0 QA*, x1 i32[3]): that block becomes the place of an operation. Leaves x19-x28
placed:
.irp i, 0, 1, 2
    ldr w9, [x1, #4*\i]
    scvtf d0, w9
    str d0, [x0, #QA_P+8*\i]
.endr
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl here
    ldr x9, [sp, #16]
    str x0, [x9, #QA_D]
    ldp x29, x30, [sp], #32
    ret
; here() -> x0 the dimension there is: the level of the player
here:
    ADR x9, _lvl_main
    ldr w9, [x9, #LVL_DIM]
    CSTR x0, "minecraft:overworld"
    CSTR x10, "minecraft:the_nether"
    CSTR x11, "minecraft:the_end"
    cmp w9, #1
    csel x0, x10, x0, eq
    csel x0, x11, x0, hi
    ret
; block(x0 NT* or 0, x1 i32[3]) -> w0. BlockPredicate
block:
    ENTER QA_SIZE
    mov w20, #1
    cbz x0, 9f
    mov w20, #0
    mov x19, x0
    mov x21, x1
    ldp w0, w1, [x21]
    ldr w2, [x21, #8]
    bl _world_get_block
    mov w22, w0
    bl _st_rec
    ldrh w23, [x0, #ST_BLOCK]
    CSTR x0, "minecraft:block"
    mov w1, w23
    bl _reg_name
    mov x24, x0
    F x19, blocks
    mov w1, #R_BLOCK
    mov w2, w23
    mov x3, x24
    bl idin
    cbz w0, 9f
    F x19, state
    mov w1, w22
    bl stated
    cbz w0, 9f
    F x19, nbt
    cbz x0, 8f
    ldr w9, [x0, #NT_TYPE]
    cmp w9, #TAG_STRING
    b.ne 8f
    bl asnbt
    cbz x0, 9f
    mov w1, #0
    mov x2, #0
    bl _nt_text
    mov x25, x0
    mov x0, sp
    bl clear
    str x25, [sp, #QA_S]
    mov x0, sp
    mov x1, x21
    bl placed
    mov w0, #K_BLOCKNBT
    mov x1, #0
    mov x2, sp
    bl op
    cmp w0, #1
    b.ne 9f
8:  mov w20, #1
9:  mov w0, w20
    LEAVE
; asnbt(x0 NT* string) -> x0 NT* of the SNBT in it, or 0
asnbt:
    ENTER
    mov x19, x0
    ldr w20, [x0, #NT_N]
    add x0, x20, #1
    bl _malloc
    mov x21, x0
    ldr x1, [x19, #NT_V]
    mov x2, x20
    bl _memcpy
    strb wzr, [x21, x20]
    mov x0, x21
    bl _nt_snbt
    mov x19, x0
    mov x0, x21
    bl _free
    mov x0, x19
    LEAVE
; fluid(x0 NT*, x1 i32[3]) -> w0. FluidPredicate; the level of a source is 8, as in a legacy level it is 0
fluid:
    ENTER
    mov x19, x0
    ldr w2, [x1, #8]
    ldp w0, w1, [x1]
    bl _world_get_block
    bl _st_rec
    ldrb w20, [x0, #ST_FLUID]
    ldrb w21, [x0, #ST_FLEVEL]
    CSTR x1, "minecraft:empty"
    cbz w20, 1f
    CSTR x1, "minecraft:water"
    CSTR x9, "minecraft:flowing_water"
    CSTR x10, "minecraft:lava"
    CSTR x11, "minecraft:flowing_lava"
    cmp w20, #2
    csel x1, x10, x1, eq
    csel x9, x11, x9, eq
    cmp w21, #8                         ; flowing: less than full, or falling
    csel x1, x9, x1, ne
1:  mov x23, x1
    CSTR x0, "minecraft:fluid"
    bl _reg_find
    mov w24, w0
    F x19, fluids
    mov w1, #R_FLUID
    mov w2, w24
    mov x3, x23
    bl idin
    cbz w0, 9f
    F x19, state                        ; its properties are not asked for here
    cmp x0, #0
    cset w0, eq
9:  LEAVE
; place(x0 NT* or 0, d0-d2) -> w0. LocationPredicate
.set PL_Q, 0
.set PL_B, QA_SIZE
.set PL_T, QA_SIZE+16
place:
    cbnz x0, 1f
    mov w0, #1
    ret
1:  ENTER PL_T+NAME
    mov x19, x0
    mov w20, #0
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    add x21, sp, #PL_B
    stp w9, w10, [x21]
    str w11, [x21, #8]
    F x19, position
    mov x22, x0
.irp k, x, y, z
    F x22, \k
    .ifc \k, x
    fmov d0, d8
    .endif
    .ifc \k, y
    fmov d0, d9
    .endif
    .ifc \k, z
    fmov d0, d10
    .endif
    bl range
    cbz w0, 9f
.endr
    F x19, dimension
    cbz x0, 2f
    ldr w9, [x0, #NT_TYPE]
    cmp w9, #TAG_STRING
    b.ne 2f
    ldr w1, [x0, #NT_N]
    ldr x0, [x0, #NT_V]
    add x2, sp, #PL_T
    bl idof
    bl here
    add x1, sp, #PL_T
    bl _strcmp
    cbnz w0, 9f
2:  F x19, biomes
    cbz x0, 3f
    mov x22, x0
    mov x0, sp
    bl clear
    mov x0, sp
    mov x1, x21
    bl placed
    mov w0, #K_BIOME
    mov x1, #0
    mov x2, sp
    bl op
    mov w23, w0
    CSTR x0, "minecraft:worldgen/biome"
    mov w1, w23
    bl _reg_name
    cbz x0, 9f
    mov x3, x0
    mov x0, x22
    mov w1, #R_BIOME
    mov w2, w23
    bl idin
    cbz w0, 9f
3:  F x19, structures                   ; nothing here knows them
    cbnz x0, 9f
    F x19, smokey
    cbnz x0, 9f
    ldp w0, w1, [x21]
    ldr w2, [x21, #8]
    bl _world_get_light
    mov w22, w0
    F x19, can_see_sky                  ; all the light of the sky comes there
    lsr w9, w22, #4
    cmp w9, #15
    cset w1, eq
    bl wants
    cbz w0, 9f
    F x19, light
    CSTR x1, "light"
    bl field
    lsr w9, w22, #4
    and w10, w22, #15
    cmp w9, w10
    csel w9, w9, w10, hi
    scvtf d0, w9
    bl range
    cbz w0, 9f
    F x19, block
    mov x1, x21
    bl block
    cbz w0, 9f
    mov w20, #1
    F x19, fluid
    cbz x0, 9f
    mov x1, x21
    bl fluid
    mov w20, w0
9:  mov w0, w20
    LEAVE

; ---------------------------------------------------------------- entities

; view(x0 handle, x1 KE*) -> w0 1, 0 it is gone
view:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl _gc_kc
    ldr x9, [x0, #KC_VIEW]
    mov x0, #0
    ldp x1, x2, [sp, #16]
    blr x9
    ldp x29, x30, [sp], #32
    ret
; mob(x0 handle) -> x0 EN*, 0 for a player or one that is gone
mob:
    tbnz x0, #32, 1f
    b _ent_by_id                        ; w0: the lower half of a handle
1:  mov x0, #0
    ret
; data(x0 handle) -> x0 NT* of all that is saved of it, 0 there is none. The last one is kept
data:
    ENTER NW_SIZE
    mov x19, x0
    LD 9, pd_nh
    cmp x9, x19
    b.eq 8f
    ST 19, pd_nh
    ST zr, pd_nt
    mov x0, sp
    bl _nbtw_init
    mov x0, x19
    mov x1, sp
    bl _gc_ent_put
    cbz w0, 1f
    ldr x0, [sp, #NW_LEN]               ; keys and texts stay in the bytes: those must live as long as the tree
    bl _nt_alloc
    mov x20, x0
    ldp x1, x2, [sp, #NW_BUF]
    bl _memcpy
    mov x0, x20
    ldr x1, [sp, #NW_LEN]
    bl _nt_parse
    ST 0, pd_nt
1:  mov x0, sp
    bl _nbtw_free
8:  LD 0, pd_nt
    LEAVE
; filter(x0 handle, w1 O_*, x2 cstr) -> w0 what a selector says to that
filter:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    sub sp, sp, #SF_SIZE
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #32]
    stp xzr, xzr, [sp, #48]
    str w1, [sp, #SF_KIND]
    str x2, [sp, #SF_STR]
    mov x1, x0
    mov x2, sp
    bl _gc_kc
    ldr x9, [x0, #KC_TEST]
    mov x0, #0
    blr x9
    mov sp, x29
    ldp x29, x30, [sp], #16
    ret
; tagged(x0 NT* of a list or 0, x1 handle) -> w0 how many of these tags it has, w1 how many there are; w0 -1: it is no list of
; texts
tagged:
    ENTER NAME
    mov x20, x1
    mov w21, #0
    mov w22, #0
    cbz x0, 9f
    ldp w9, w22, [x0, #NT_TYPE]
    ldr x23, [x0, #NT_V]
    cmp w9, #TAG_LIST
    b.ne 8f
    mov w24, w22
1:  cbz w24, 9f
    sub w24, w24, #1
    ldr x0, [x23], #8
    mov x1, sp
    bl textof
    cbz w0, 8f
    ldrb w9, [sp]                       ; a selector would ask for "no tag at all"
    cbz w9, 1b
    mov x0, x20
    mov w1, #O_TAG
    mov x2, sp
    bl filter
    add w21, w21, w0
    b 1b
8:  mov w21, #-1
9:  mov w0, w21
    mov w1, w22
    LEAVE
; add(x25 where, x26 the end, x0 cstr) -> x25 behind it, x26 stays. The text is cut at the end
add:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x1, x0
    mov x0, x25
    sub x2, x26, x25
    bl _strlcpy
    add x25, x25, x0
    sub x9, x26, #1
    cmp x25, x9
    csel x25, x25, x9, lo
    ldp x29, x30, [sp], #16
    ret
; stack(x0 NT* or 0, x1 handle, w2 slot) -> w0. ItemPredicate on what is in that slot. Its
; components and predicates are asked as a command would write them
.set SK_Q, 0
.set SK_T, QA_SIZE
stack:
    ENTER SK_T+NAME
    mov w20, #0
    mov x19, x0
    mov x21, x1
    mov w22, w2
    mov x0, sp
    bl clear
    str x22, [sp, #QA_A]
    mov w0, #K_ITEMGET                  ; C item, E count, S components
    mov x1, x21
    mov x2, sp
    bl op
    cmp w0, #1
    b.ne 9f
    mov w20, #1
    cbz x19, 9f
    mov w20, #0
    ldr w23, [sp, #QA_C]
    CSTR x0, "minecraft:item"
    mov w1, w23
    bl _reg_name
    cbz x0, 9f
    mov x3, x0
    str x0, [sp, #SK_T]
    F x19, items
    mov w1, #R_ITEM
    mov w2, w23
    ldr x3, [sp, #SK_T]
    bl idin
    cbz w0, 9f
    F x19, count
    ldr w9, [sp, #QA_E]
    scvtf d0, w9
    bl range
    cbz w0, 9f
    ADR x25, pd_tests
    mov x26, #TESTS
    add x26, x25, x26
    mov w9, #'['
    strb w9, [x25], #1
.irp k, components, predicates
    F x19, \k
    cbz x0, 4f
    ldp w9, w23, [x0, #NT_TYPE]
    ldr x24, [x0, #NT_V]
    cmp w9, #TAG_COMPOUND
    b.ne 9f
3:  cbz w23, 4f
    sub w23, w23, #1
    ldr x27, [x24], #8
    ldurb w9, [x25, #-1]
    cmp w9, #'['
    b.eq 31f
    CSTR x0, ","
    bl add
31: ldr x0, [x27, #NT_KEY]
    ldr w1, [x27, #NT_KL]
    add x2, sp, #SK_T
    bl idof
    cbz w0, 9f
    add x0, sp, #SK_T
    bl add
    .ifc \k, components
    CSTR x0, "="
    .else
    CSTR x0, "~"
    .endif
    bl add
    mov x0, x27
    mov w1, #0
    mov x2, #TESTS
    bl _nt_text
    bl add
    b 3b
4:
.endr
    ldurb w9, [x25, #-1]
    cmp w9, #'['
    b.eq 8f
    CSTR x0, "]"
    bl add
    sub x9, x26, #1                     ; it did not fit
    cmp x25, x9
    b.hs 9f
    ldr x9, [sp, #QA_S]                 ; K_ITEMTEST wants them in T
    ADR x10, pd_tests
    stp x10, x9, [sp, #QA_S]
    mov w0, #K_ITEMTEST
    mov x1, x21
    mov x2, sp
    bl op
    cbz w0, 9f
8:  mov w20, #1
9:  mov w0, w20
    LEAVE
; rel(w0 relation, x1 handle, w2 which) -> x0 handle or 0
rel:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    sub sp, sp, #QA_SIZE
    mov x10, x1
    mov w11, w0
    mov x0, sp
    bl clear
    str x11, [sp, #QA_A]
    str w2, [sp, #QA_B]
    mov w0, #K_RELATION
    mov x1, x10
    mov x2, sp
    bl op
    mov sp, x29
    ldp x29, x30, [sp], #16
    ret
; below(x0 handle, s0 how far, x1 i32 out[3]) -> w0 1 it stands on the ground: Entity.getOnPos. For a player it is the block under
; the feet, also when only an edge carries them
below:
    ENTER KE_SIZE
    mov x19, x0
    mov x20, x1
    fmov s8, s0
    bl mob
    cbz x0, 1f
    ldr w9, [x0, #EN_FLAGS]
    ubfx w21, w9, #1, #1                ; EF2_GROUND
    fmov s0, s8
    mov x1, x20
    bl _ent_on_pos
    mov w0, w21
    LEAVE
1:  mov x0, x19
    mov x1, sp
    bl view
    ldp d0, d1, [sp, #KE_X]
    ldr d2, [sp, #KE_Z]
    fcvt d3, s8
    fsub d1, d1, d3
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    stp w9, w10, [x20]
    str w11, [x20, #8]
    bl me
    ldr w9, [x0, #PL_FLAGS]
    and w0, w9, #PF_GROUND
    LEAVE
; me() -> x0 PL* of the player. A leaf of gamecmd.s
me: b _gc_player

; entity(x0 NT* or 0, x1 handle) -> w0. EntityPredicate: every entry must hold; the origin for "distance" is that of x28
.set EY_KEY, 0
.set EY_KE, NAME
.set EY_B, EY_KE+KE_SIZE
.set EY_LOC, EY_B+16
.set EY_SIZE, EY_LOC+NAME
entity:
    cbnz x0, 1f
    mov w0, #1
    ret
1:  ENTER EY_SIZE
    ldp w9, w22, [x0, #NT_TYPE]
    ldr x21, [x0, #NT_V]
    mov x20, x1
    mov w27, #0
    cmp w9, #TAG_COMPOUND
    b.ne 9f
    mov x0, x20
    add x1, sp, #EY_KE
    bl view
    cbz w0, 9f
2:  mov w27, #1
    cbz w22, 9f
    sub w22, w22, #1
    mov w27, #0
    ldr x19, [x21], #8                  ; the entry: its value is x19
    ldr x0, [x19, #NT_KEY]
    ldr w1, [x19, #NT_KL]
    mov x2, sp
    bl idof
    cbz w0, 9f
    ADR x23, kinds
3:  ldp x1, x24, [x23], #16
    cbz x1, 9f                          ; not known here
    add x0, sp, #EY_KEY+10              ; behind "minecraft:"
    bl _strcmp
    cbnz w0, 3b
    mov x0, sp
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    cbnz w0, 9f
    blr x24                             ; e_*: x19 its value, x20 the entity, [sp] as above -> w0
    cbnz w0, 2b
9:  mov w0, w27
    LEAVE
.macro ESAVE                            ; an e_* that calls others: x25 is the frame of entity
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x25, [sp, #16]
    add x25, sp, #32
.endm
.macro ERET
    ldr x25, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
.endm
.section __DATA,__const
.p2align 3
kinds:
.macro KIND name, fn
    .section __TEXT,__cstring,cstring_literals
Lek\@: .asciz "\name"
    .section __DATA,__const
    .quad Lek\@, \fn
.endm
    KIND "entity_type", e_type
    KIND "location", e_loc
    KIND "stepping_on", e_step
    KIND "movement_affected_by", e_affect
    KIND "distance", e_dist
    KIND "movement", e_move
    KIND "flags", e_flags
    KIND "equipment", e_equip
    KIND "slots", e_slots
    KIND "vehicle", e_veh
    KIND "passenger", e_pass
    KIND "targeted_entity", e_target
    KIND "effects", e_eff
    KIND "nbt", e_nbt
    KIND "type_specific/player", e_player
    KIND "type_specific/sheep", e_sheep
    KIND "type_specific/cube_mob", e_cube
    KIND "periodic_tick", e_tick
    KIND "components", e_comp
    KIND "predicates", e_pred
    KIND "team", e_team
    KIND "entity_tags", e_tags
    .quad 0, 0
.text
; typename(x25 frame) -> x0 the entity's type
typename:
    ldr w1, [x25, #EY_KE+KE_TYPE]
    CSTR x0, "minecraft:entity_type"
    b _reg_name
e_type:
    ESAVE
    bl typename
    mov x3, x0
    mov x0, x19
    mov w1, #R_ENTITY
    ldr w2, [x25, #EY_KE+KE_TYPE]
    bl idin
    ERET
e_loc:
    ESAVE
    ldp d0, d1, [x25, #EY_KE+KE_X]
    ldr d2, [x25, #EY_KE+KE_Z]
    mov x0, x19
    bl place
    ERET
e_step:
    ESAVE
    ldr s0, near
    mov x0, x20
    add x1, x25, #EY_B
    bl below
    cbz w0, 1f
    bl centre
1:  ERET
e_affect:
    ESAVE
    ldr s0, half
    mov x0, x20
    add x1, x25, #EY_B
    bl below
    bl centre
    ERET
.p2align 2
near: .float 1.0e-5
half: .float 0.500001
; centre(x25 frame) -> w0 whether the middle of the block in EY_B is a place like x19
centre:
    add x11, x25, #EY_B
    ldp w9, w10, [x11]
    ldr w11, [x11, #8]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    mov x0, x19
    b place
; DistancePredicate: the differences and their squares are floats
e_dist:
    ESAVE
    stp d8, d9, [sp, #-32]!
    str d10, [sp, #16]
    ldp d0, d1, [x25, #EY_KE+KE_X]
    ldr d2, [x25, #EY_KE+KE_Z]
    ldp d3, d4, [x28, #CT_AT]
    ldr d5, [x28, #CT_AT+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fcvt s8, d0
    fcvt s9, d1
    fcvt s10, d2
    fabs s8, s8
    fabs s9, s9
    fabs s10, s10
.irp k, x, y, z
    F x19, \k
    .ifc \k, x
    fcvt d0, s8
    .endif
    .ifc \k, y
    fcvt d0, s9
    .endif
    .ifc \k, z
    fcvt d0, s10
    .endif
    mov w1, #0
    bl bounds
    cbz w0, 9f
.endr
    F x19, horizontal
    fmul s0, s8, s8
    fmul s1, s10, s10
    fadd s0, s0, s1
    fcvt d0, s0
    mov w1, #1
    bl bounds
    cbz w0, 9f
    F x19, absolute
    fmul s0, s8, s8
    fmul s1, s9, s9
    fadd s0, s0, s1
    fmul s1, s10, s10
    fadd s0, s0, s1
    fcvt d0, s0
    mov w1, #1
    bl bounds
9:  ldr d10, [sp, #16]
    ldp d8, d9, [sp], #32
    ERET
; MovementPredicate: blocks per second. A mob that rides has none here (mob_entity)
e_move:
    ESAVE
    stp d8, d9, [sp, #-32]!
    stp d10, d11, [sp, #16]
    ldr w9, [x19, #NT_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 8f
    mov x0, x20
    bl mob
    cbz x0, 1f
    ldp d8, d9, [x0, #EN_VEL]
    ldr d10, [x0, #EN_VEL+16]
    ldr d11, [x0, #EN_FALL]
    mov w0, #4
    mov x1, x20
    mov w2, #0
    bl rel
    cbnz x0, 8f
    b 2f
1:  bl me                               ; what the player moved in this tick
    ldp d8, d9, [x0, #PL_POS]
    ldr d10, [x0, #PL_POS+16]
    ldp d0, d1, [x0, #PL_PREV]
    ldr d2, [x0, #PL_PREV+16]
    fsub d8, d8, d0
    fsub d9, d9, d1
    fsub d10, d10, d2
    ldr s11, [x0, #PL_FALL]
    fcvt d11, s11
2:  fmov d0, #20.0
    fmul d8, d8, d0
    fmul d9, d9, d0
    fmul d10, d10, d0
.macro MOVED key, sq
    mov w1, #\sq
    str d0, [sp, #-16]!
    F x19, \key
    ldr d0, [sp], #16
    mov w1, #\sq
    bl bounds
    cbz w0, 9f
.endm
    fmov d0, d8
    MOVED x, 0
    fmov d0, d9
    MOVED y, 0
    fmov d0, d10
    MOVED z, 0
    fmul d0, d8, d8
    fmul d1, d9, d9
    fadd d0, d0, d1
    fmul d1, d10, d10
    fadd d0, d0, d1
    MOVED speed, 1
    fmul d0, d8, d8
    fmul d1, d10, d10
    fadd d0, d0, d1
    MOVED horizontal_speed, 1
    fabs d0, d9
    MOVED vertical_speed, 0
    fmov d0, d11
    MOVED fall_distance, 0
    b 9f
8:  mov w0, #0
9:  ldp d10, d11, [sp, #16]
    ldp d8, d9, [sp], #32
    ERET
; EntityFlagsPredicate. w26 a bit for each of the names below
e_flags:
    ESAVE
    str x26, [sp, #24]
    mov x0, x20
    bl mob
    cbz x0, 1f
    ldr w9, [x0, #EN_FLAGS]
    ldr w10, [x0, #EN_FIRE]
    cmp w10, #0
    cset w26, gt
    ubfx w10, w9, #11, #1               ; EF2_SNEAK
    orr w26, w26, w10, lsl #1
    ubfx w10, w9, #7, #1                ; EF2_BABY
    orr w26, w26, w10, lsl #5
    ubfx w10, w9, #1, #1                ; EF2_GROUND
    orr w26, w26, w10, lsl #6
    ubfx w10, w9, #4, #1                ; EF2_INWATER
    orr w26, w26, w10, lsl #7
    b 2f
1:  bl me
    ldr w9, [x0, #PL_FLAGS]
    ldrb w11, [x0, #PL_POSE]
    ADR x12, _sv_vit
    ldr w10, [x12, #VT_FIRE]
    cmp w10, #0
    cset w26, gt
    cmp w11, #5                         ; Pose: crouching
    cset w10, eq
    orr w26, w26, w10, lsl #1
    ubfx w10, w9, #2, #1                ; PF_SPRINT
    orr w26, w26, w10, lsl #2
    cmp w11, #3                         ; swimming
    cset w10, eq
    orr w26, w26, w10, lsl #3
    ubfx w10, w9, #27, #1               ; PF_GLIDE
    ubfx w11, w9, #1, #1                ; PF_FLY
    orr w11, w11, w10
    orr w26, w26, w11, lsl #4
    orr w26, w26, w10, lsl #8
    and w10, w9, #PF_GROUND
    orr w26, w26, w10, lsl #6
    ubfx w10, w9, #4, #1                ; PF_INWATER
    orr w26, w26, w10, lsl #7
2:
.irp k, is_on_fire, is_sneaking, is_sprinting, is_swimming, is_flying, is_baby, is_on_ground, is_in_water, is_fall_flying
    F x19, \k
    and w1, w26, #1
    bl wants
    cbz w0, 9f
    lsr w26, w26, #1
.endr
9:  ldr x26, [sp, #24]
    ERET
.section __DATA,__const
.p2align 3
worn:
.macro WORN name, slot
    .section __TEXT,__cstring,cstring_literals
Lwn\@: .asciz "\name"
    .section __DATA,__const
    .quad Lwn\@, \slot
.endm
    WORN "mainhand", S_MAINHAND
    WORN "offhand", S_OFFHAND
    WORN "head", S_FEET+3
    WORN "chest", S_FEET+2
    WORN "legs", S_FEET+1
    WORN "feet", S_FEET
    WORN "body", S_BODY
    .quad 0, 0
.text
e_equip:
    ESAVE
    str x26, [sp, #24]
    ADR x26, worn
1:  ldr x1, [x26]
    mov w0, #1
    cbz x1, 9f
    mov x0, x19
    bl field
    add x26, x26, #16
    cbz x0, 1b
    mov x1, x20
    ldur w2, [x26, #-8]
    bl stack
    cbnz w0, 1b
9:  ldr x26, [sp, #24]
    ERET
; SlotsPredicate: {range: item}: one slot of each range has it
e_slots:
    ENTER NAME
    ldp w9, w21, [x19, #NT_TYPE]
    ldr x22, [x19, #NT_V]
    mov w0, #0
    cmp w9, #TAG_COMPOUND
    b.ne 9f
1:  mov w0, #1
    cbz w21, 9f
    sub w21, w21, #1
    ldr x23, [x22], #8
    ldr w24, [x23, #NT_KL]
    mov w0, #0
    cmp w24, #NAME
    b.hs 9f
    mov x0, sp
    ldr x1, [x23, #NT_KEY]
    mov x2, x24
    bl _memcpy
    strb wzr, [sp, x24]
    mov x0, sp
    bl _cmd_slots
    mov w24, w0
    mov w25, w1
    tbnz w24, #31, 8f
2:  cbz w25, 8f
    sub w25, w25, #1
    mov x0, x23
    mov x1, x20
    mov w2, w24
    cmp w24, #S_FEET+4                  ; armor.* are 100 to 103, and 105
    cinc w2, w24, eq
    bl stack
    add w24, w24, #1
    cbz w0, 2b
    b 1b
8:  mov w0, #0
9:  LEAVE
e_veh:
    ESAVE
    mov w0, #4
    mov x1, x20
    mov w2, #0
    bl rel
    b other
e_target:
    ESAVE
    mov w0, #2
    mov x1, x20
    mov w2, #0
    bl rel
other:
    cbz x0, 9f
    mov x1, x0
    mov x0, x19
    bl entity
9:  ERET
e_pass:
    ESAVE
    str x26, [sp, #24]
    mov w26, #0
1:  mov w0, #7
    mov x1, x20
    mov w2, w26
    bl rel
    cbz x0, 9f
    add w26, w26, #1
    mov x1, x0
    mov x0, x19
    bl entity
    cbz w0, 1b
9:  ldr x26, [sp, #24]
    ERET
; MobEffectsPredicate: {effect: {amplifier, duration, ambient, visible}}, from the effects that are saved with it
e_eff:
    ENTER 2*NAME
    ldp w9, w21, [x19, #NT_TYPE]
    ldr x22, [x19, #NT_V]
    mov w0, #0
    cmp w9, #TAG_COMPOUND
    b.ne 9f
    mov x0, x20
    bl data
    CSTR x1, "active_effects"
    bl field
    mov x23, x0
1:  mov w0, #1
    cbz w21, 9f
    sub w21, w21, #1
    ldr x24, [x22], #8
    ldr x0, [x24, #NT_KEY]
    ldr w1, [x24, #NT_KL]
    mov x2, sp
    bl idof
    cbz x23, 8f
    ldr w25, [x23, #NT_N]
    ldr x26, [x23, #NT_V]
2:  cbz w25, 8f
    sub w25, w25, #1
    ldr x27, [x26], #8
    F x27, id
    cbz x0, 2b
    ldr w1, [x0, #NT_N]
    ldr x0, [x0, #NT_V]
    add x2, sp, #NAME
    bl idof
    mov x0, sp
    add x1, sp, #NAME
    bl _strcmp
    cbnz w0, 2b
.irp k, amplifier, duration
    F x27, \k
    movi d0, #0
    bl number
    fmov d8, d0
    F x24, \k
    fmov d0, d8
    bl range
    cbz w0, 2b
.endr
    F x27, ambient
    bl whole
    cmp w0, #0
    csel x1, x1, xzr, ne
    cmp x1, #0
    cset w28, ne
    F x24, ambient
    mov w1, w28
    bl wants
    cbz w0, 2b
    F x27, show_particles
    mov w28, #1
    bl whole
    cbz w0, 3f
    cmp x1, #0
    cset w28, ne
3:  F x24, visible
    mov w1, w28
    bl wants
    cbz w0, 2b
    b 1b
8:  mov w0, #0
9:  LEAVE
; has(x0 NT* string of SNBT, x1 NT* or 0) -> w0 1 when the second has all of it. compare_nbt
has:
    ENTER
    mov x19, x1
    cbz x0, 9f
    cbz x1, 8f
    ldr w9, [x0, #NT_TYPE]
    cmp w9, #TAG_STRING
    b.ne 8f
    bl asnbt
    cbz x0, 9f
    mov x1, x19
    bl _nt_match
    b 9f
8:  mov w0, #0
9:  LEAVE
e_nbt:
    ESAVE
    mov x0, x20
    bl data
    mov x1, x0
    mov x0, x19
    bl has
    ERET
; typed(x25 frame, x1 cstr) -> flags eq when the entity is of that type
typed:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    bl typename
    ldr x1, [sp, #16]
    bl _strcmp
    cmp w0, #0
    ldp x29, x30, [sp], #32
    ret
e_sheep:
    ESAVE
    CSTR x1, "minecraft:sheep"
    bl typed
    mov w0, #0
    b.ne 9f
    mov x0, x20
    bl data
    CSTR x1, "Sheared"
    bl field
    bl whole
    cmp w0, #0
    csel x1, x1, xzr, ne
    cmp x1, #0
    cset w9, ne
    str x9, [sp, #24]
    F x19, sheared
    ldr x1, [sp, #24]
    bl wants
9:  ERET
; CubeMobPredicate: "Size" is one less than getSize
e_cube:
    ESAVE
.irp t, slime, magma_cube, sulfur_cube
    CSTR x1, "minecraft:\t"
    bl typed
    b.eq 1f
.endr
    mov w0, #0
    ERET
1:  mov x0, x20
    bl data
    CSTR x1, "Size"
    bl field
    bl whole
    cbz w0, 9f
    add x1, x1, #1
    str x1, [sp, #24]
    F x19, size
    ldr d0, [sp, #24]
    scvtf d0, d0
    bl range
9:  ERET
e_tick:
    ESAVE
    mov x0, x19
    bl whole
    cbz w0, 9f
    str x1, [sp, #24]
    mov x0, x20
    bl mob
    cbz x0, 9f                          ; the ticks of a player are not counted
    ldrsw x9, [x0, #EN_AGE]
    mov w0, #0
    ldr x10, [sp, #24]
    cmp x10, #0
    b.le 9f
    sdiv x11, x9, x10
    msub x9, x11, x10, x9
    cmp x9, #0
    cset w0, eq
9:  ERET
; DataComponentExactPredicate: an entity's name is all there is here
e_comp:
    ESAVE
    ldp w9, w10, [x19, #NT_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 8f
    mov w0, #1
    cbz w10, 9f
    cmp w10, #1
    b.ne 8f
    mov x0, x19
    CSTR x1, "custom_name"
    bl keyed
    cbz x0, 9f
    str x0, [sp, #24]
    mov x0, x20
    bl data
    CSTR x1, "CustomName"
    bl field
    cbz x0, 9f
    mov x1, x0
    ldr x0, [sp, #24]
    bl _nt_eq
    ERET
8:  mov w0, #0
9:  ERET
; keyed(x0 NT* compound, x1 name without namespace) -> x0 the entry, however its key is written, or 0
keyed:
    ENTER NAME
    mov x19, x0
    mov x20, x1
    bl _nt_get
    cbnz x0, 9f
    mov x0, sp
    CSTR x1, "minecraft:"
    mov x2, #NAME
    bl _strlcpy
    mov x0, sp
    mov x1, x20
    mov x2, #NAME
    bl _strlcat
    mov x0, x19
    mov x1, sp
    bl _nt_get
9:  LEAVE
; EntityPartialComponentsPredicate: custom_name is there, custom_data has that, a villager is of that kind. Others fail
e_pred:
    ENTER NAME
    ldp w9, w21, [x19, #NT_TYPE]
    mov w0, #0
    cmp w9, #TAG_COMPOUND
    b.ne 9f
    mov w22, #0                         ; entries that hold
    mov x0, x20
    bl data
    mov x23, x0
    mov x0, x19
    CSTR x1, "custom_name"
    bl keyed
    cbz x0, 1f
    ldr w9, [x0, #NT_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 8f
    F x23, CustomName
    cbz x0, 9f
    add w22, w22, #1
1:  mov x0, x19
    CSTR x1, "custom_data"
    bl keyed
    cbz x0, 2f
    mov x24, x0
    F x23, data
    mov x1, x0
    mov x0, x24
    bl has
    cbz w0, 9f
    add w22, w22, #1
2:  mov x0, x19
    CSTR x1, "villager/variant"
    bl keyed
    cbz x0, 3f
    mov x24, x0
    F x23, VillagerData
    CSTR x1, "type"
    bl field
    cbz x0, 9f
    ldr w1, [x0, #NT_N]
    ldr x0, [x0, #NT_V]
    mov x2, sp
    bl idof
    mov x0, x24
    mov w1, #-1                         ; no tags of these
    mov w2, #0
    mov x3, sp
    bl idin
    cbz w0, 9f
    add w22, w22, #1
3:  cmp w22, w21
    cset w0, eq
    b 9f
8:  mov w0, #0
9:  LEAVE
e_team:
    ESAVE
    mov x0, x19
    mov x1, x25                         ; the key is not needed any more
    bl textof
    cbz w0, 9f
    ldrb w9, [x25]                      ; a selector would ask for "no team"
    mov w0, #0
    cbz w9, 9f
    mov x0, x20
    mov w1, #O_TEAM
    mov x2, x25
    bl filter
9:  ERET
e_tags:
    ESAVE
    ldr w9, [x19, #NT_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 8f
    F x19, any_of
    cbz x0, 1f
    mov x1, x20
    bl tagged
    cmp w0, #0
    b.le 8f
1:  F x19, none_of
    mov x1, x20
    bl tagged
    cbnz w0, 8f
    F x19, all_of
    mov x1, x20
    bl tagged
    cmp w0, w1
    b.ne 8f
    mov w0, #1
    ERET
8:  mov w0, #0
    ERET
; PlayerPredicate
.set PY_T, 0
.set PY_SIZE, NAME*2
e_player:
    ENTER PY_SIZE
    mov w27, #0
    tbz x20, #32, 9f
    bl me
    mov x23, x0
    ADR x24, _sv_vit
    F x19, gamemode
    cbz x0, 2f
    ldp w9, w21, [x0, #NT_TYPE]
    ldr x22, [x0, #NT_V]
    cmp w9, #TAG_LIST
    b.ne 2f
1:  cbz w21, 9f
    sub w21, w21, #1
    ldr x0, [x22], #8
    mov x1, sp
    bl textof
    cbz w0, 1b
    ldr w9, [x23, #PL_MODE]
    ADR x10, modes
    ldr x1, [x10, w9, uxtw #3]
    mov x0, sp
    bl _strcmp
    cbnz w0, 1b
2:  F x19, level
    ldr w9, [x24, #VT_XPLEVEL]
    scvtf d0, w9
    bl range
    cbz w0, 9f
    F x19, food
    cbz x0, 3f
    mov x21, x0
    F x21, level
    ldr w9, [x24, #VT_FOOD]
    scvtf d0, w9
    bl range
    cbz w0, 9f
    F x21, saturation
    ldr s0, [x24, #VT_SAT]
    fcvt d0, s0
    bl range
    cbz w0, 9f
3:  F x19, looking_at                   ; these ask for more than is known here
    cbnz x0, 9f
    F x19, input
    cbnz x0, 9f
    F x19, stats
    cbz x0, 4f
    ldp w9, w10, [x0, #NT_TYPE]
    cmp w9, #TAG_LIST
    ccmp w10, #0, #0, eq
    b.ne 9f
4:  F x19, recipes
    cbz x0, 6f
    ldp w9, w21, [x0, #NT_TYPE]
    ldr x22, [x0, #NT_V]
    cmp w9, #TAG_COMPOUND
    b.ne 9f
5:  cbz w21, 6f
    sub w21, w21, #1
    ldr x25, [x22], #8
    ldr w9, [x25, #NT_TYPE]
    cmp w9, #TAG_BYTE
    b.ne 9f
    ldr x0, [x25, #NT_KEY]
    ldr w1, [x25, #NT_KL]
    mov x2, sp
    bl idof
    mov x0, sp
    bl _recipe_find
    mov w1, #0
    tbnz w0, #31, 51f
    ADR x9, _book_known
    ldrb w1, [x9, w0, uxtw]
    and w1, w1, #1
51: mov x0, x25
    bl wants
    cbnz w0, 5b
    b 9f
6:  mov w27, #1
    F x19, advancements
    cbz x0, 9f
    mov w27, #0
    ldp w9, w21, [x0, #NT_TYPE]
    ldr x22, [x0, #NT_V]
    cmp w9, #TAG_COMPOUND
    b.ne 9f
7:  mov w27, #1
    cbz w21, 9f
    mov w27, #0
    sub w21, w21, #1
    ldr x25, [x22], #8
    ldr x0, [x25, #NT_KEY]
    ldr w1, [x25, #NT_KL]
    mov x2, sp
    bl idof
    mov x0, sp
    bl _adv_find
    tbnz w0, #31, 9f
    mov w26, w0
    ldr w9, [x25, #NT_TYPE]
    cmp w9, #TAG_COMPOUND
    b.eq 71f
    cmp w9, #TAG_BYTE
    b.ne 9f
    bl _adv_done
    mov w1, w0
    mov x0, x25
    bl wants
    cbnz w0, 7b
    b 9f
71: ldr w24, [x25, #NT_N]
    ldr x25, [x25, #NT_V]
72: cbz w24, 7b
    sub w24, w24, #1
    ldr x23, [x25], #8
    ldr w9, [x23, #NT_TYPE]
    cmp w9, #TAG_BYTE
    b.ne 9f
    ldr w2, [x23, #NT_KL]
    cmp w2, #NAME
    b.hs 9f
    strb wzr, [sp, w2, uxtw]
    mov x0, sp
    ldr x1, [x23, #NT_KEY]
    bl _memcpy
    mov w0, w26
    mov x1, sp
    bl _adv_criterion
    tbnz w0, #31, 9f
    bl _adv_has
    cmp x0, #0
    cset w1, ne
    mov x0, x23
    bl wants
    cbnz w0, 72b
9:  mov w0, w27
    LEAVE
.section __DATA,__const
.p2align 3
modes:
.irp w, survival, creative, adventure, spectator
    .section __TEXT,__cstring,cstring_literals
7:  .asciz "\w"
    .section __DATA,__const
    .quad 7b
.endr
.text

; ---------------------------------------------------------------- conditions

; kindof(x0 NT* compound, x1 out[NAME]) -> w0 1 when it has a "condition" or a "type", its id there
kindof:
    ENTER
    mov x19, x0
    mov x20, x1
    strb wzr, [x20]
    CSTR x1, "condition"
    bl _nt_get
    cbnz x0, 1f
    F x19, type
    cbz x0, 9f
1:  ldr w9, [x0, #NT_TYPE]
    cmp w9, #TAG_STRING
    b.ne 2f
    ldr w1, [x0, #NT_N]
    ldr x0, [x0, #NT_V]
    mov x2, x20
    bl idof
2:  mov w0, #1
9:  LEAVE
; terms(x0 NT* compound) -> x0 NT*[], w1 how many. A single one counts as a list; a #tag is not looked into
terms:
    ENTER 16
    CSTR x1, "terms"
    bl _nt_get
    mov w1, #0
    cbz x0, 9f
    ldp w9, w1, [x0, #NT_TYPE]
    cmp w9, #TAG_LIST
    b.ne 1f
    ldr x0, [x0, #NT_V]
    LEAVE
1:  mov x19, x0
    cmp w9, #TAG_STRING
    b.ne 2f
    cbz w1, 2f
    ldr x9, [x0, #NT_V]
    ldrb w9, [x9]
    cmp w9, #'#'
    mov w1, #0
    b.eq 9f
2:  mov w0, #0                          ; one pointer in the arena: a list of one
    mov x1, #0
    bl _nt_num
    str x19, [x0, #NT_V]
    add x0, x0, #NT_V
    mov w1, #1
9:  LEAVE
; IS_KIND name, label: jumps when the id at sp is that
.macro IS_KIND name, to
    mov x0, sp
    CSTR x1, "minecraft:\name"
    bl _strcmp
    cbz w0, \to
.endm
; known(x0 NT* or 0, x1 the chain of names it was reached by: {next, FNTREE*}*) -> w0 1 when every predicate named in it is there
; and none names itself. predicate_references
known:
    ENTER NAME+16
    mov x19, x0
    mov x20, x1
    mov w21, #1
    cbz x19, 9f
    ADR x22, pd_depth
    ldr w9, [x22]
    add w10, w9, #1
    str w10, [x22]
    mov w21, #0
    cmp w9, #DEPTH
    b.hs 8f
    ldp w9, w23, [x19, #NT_TYPE]
    ldr x24, [x19, #NT_V]
    cmp w9, #TAG_STRING
    b.eq 4f
    cmp w9, #TAG_LIST
    b.eq 2f
    mov w21, #1
    cmp w9, #TAG_COMPOUND
    b.ne 8f
    mov x0, x19
    mov x1, sp
    bl kindof
    cbz w0, 8f
    IS_KIND "inverted", 3f
    IS_KIND "all_of", 1f
    IS_KIND "any_of", 1f
    b 8f
1:  mov x0, x19
    bl terms
    mov x24, x0
    mov w23, w1
2:  mov w21, #1
    cbz w23, 8f
    sub w23, w23, #1
    ldr x0, [x24], #8
    mov x1, x20
    bl known
    mov w21, w0
    cbnz w0, 2b
    b 8f
3:  F x19, term
    mov x1, x20
    bl known
    mov w21, w0
    b 8f
4:  mov x0, x19
    bl named
    cbz x0, 8f
    mov x9, x20
5:  cbz x9, 6f
    ldp x9, x10, [x9]
    cmp x10, x0
    b.ne 5b
    b 8f
6:  add x1, sp, #NAME
    stp x20, x0, [x1]
    bl known
    mov w21, w0
8:  ldr w9, [x22]
    sub w9, w9, #1
    str w9, [x22]
9:  mov w0, w21
    LEAVE
; named(x0 NT* string) -> x0 NT* of the predicate with that id or 0
named:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    sub sp, sp, #NAME
    ldr w1, [x0, #NT_N]
    ldr x0, [x0, #NT_V]
    mov x2, sp
    bl idof
    mov x0, sp
    bl _fn_pred
    mov sp, x29
    ldp x29, x30, [sp], #16
    ret
; holds(x0 NT* or 0, x28 CT*) -> w0: a condition, a list of them that must all hold, or the name of one. conditions_with
holds:
    ENTER NAME
    mov x19, x0
    mov w0, #1
    cbz x19, 9f
    ldp w9, w23, [x19, #NT_TYPE]
    ldr x24, [x19, #NT_V]
    cmp w9, #TAG_LIST
    b.eq 2f
    cmp w9, #TAG_STRING
    b.eq 6f
    mov w0, #0
    cmp w9, #TAG_COMPOUND
    b.ne 9f
    mov x0, x19
    mov x1, sp
    bl kindof
    cbz w0, 7f
    IS_KIND "inverted", 3f
    IS_KIND "all_of", 1f
    IS_KIND "any_of", 4f
.irp k, random_chance, entity_scores, entity_properties, location_check, weather_check, time_check
    IS_KIND "\k", l_\k
.endr
    mov w0, #0                          ; the others need a block, a tool or a kill, which no command has
    b 9f
1:  mov x0, x19
    bl terms
    mov x24, x0
    mov w23, w1
2:  mov w0, #1
    cbz w23, 9f
    sub w23, w23, #1
    ldr x0, [x24], #8
    bl holds
    cbnz w0, 2b
    b 9f
3:  F x19, term
    bl holds
    eor w0, w0, #1
    b 9f
4:  mov x0, x19
    bl terms
    mov x24, x0
    mov w23, w1
5:  mov w0, #0
    cbz w23, 9f
    sub w23, w23, #1
    ldr x0, [x24], #8
    bl holds
    cbz w0, 5b
    b 9f
6:  mov x0, x19
    bl named
    cbz x0, 9f
    ldr w20, [x28, #CT_NAMED]
    mov w9, #1
    str w9, [x28, #CT_NAMED]
    bl holds
    str w20, [x28, #CT_NAMED]
    b 9f
7:  mov x0, x19                         ; an entity predicate by itself
    b 71f
l_entity_properties:
    F x19, predicate
71: ldr x1, [x28, #CT_WHO]
    mov x9, x0
    mov w0, #0
    cbz x1, 9f
    mov x0, x9
    bl entity
    b 9f
; literal_random_chance: one draw of the level, also when the chance is 0 or 1
l_random_chance:
    mov w0, #0
    ldr w9, [x28, #CT_NAMED]
    cbnz w9, 9f
1:  cbz w23, 2f                         ; no other entry than these
    sub w23, w23, #1
    ldr x20, [x24], #8
    ldr w21, [x20, #NT_KL]
    ldr x20, [x20, #NT_KEY]
.irp k, chance, type, condition
    CSTR x1, "\k"
    mov x0, x1
    bl _strlen
    cmp x0, x21
    b.ne 11f
    mov x2, x0
    CSTR x1, "\k"
    mov x0, x20
    bl _memcmp
    cbz w0, 1b
11:
.endr
    mov w0, #0
    b 9f
2:  F x19, chance
    bl number
    cbz w0, 9f
    fcvt s8, d0
    ADR x0, _lvl_main+LVL_RNG
    bl _lr_float
    fcmp s0, s8
    cset w0, mi
    b 9f
; EntityHasScoreCondition, for "this" and whole numbers
l_entity_scores:
    F x19, entity
    mov x1, sp
    bl textof
    cbz w0, 9f
    mov x0, sp
    CSTR x1, "this"
    bl _strcmp
    cbnz w0, 8f
    ldr w9, [x28, #CT_SCORES]
    ldr x20, [x28, #CT_WHO]
    cbz w9, 8f
    cbz x20, 8f
    F x19, scores
    cbz x0, 9f
    ldp w9, w23, [x0, #NT_TYPE]
    ldr x24, [x0, #NT_V]
    cmp w9, #TAG_COMPOUND
    b.ne 8f
    ADR x21, _sb_me                     ; its name on the board
    tbnz x20, #32, 1f
    mov x0, x20
    bl mob
    cbz x0, 9f
    bl _sb_who
    mov x21, x0
1:  mov w0, #1
    cbz w23, 9f
    sub w23, w23, #1
    ldr x25, [x24], #8
    ldr w2, [x25, #NT_KL]
    cmp w2, #NAME
    b.hs 8f
    strb wzr, [sp, w2, uxtw]
    mov x0, sp
    ldr x1, [x25, #NT_KEY]
    bl _memcpy
    mov x0, x25
    bl whole
    cbnz w0, 3f
    ldr w9, [x25, #NT_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 8f
    ldr w26, [x25, #NT_N]
.irp k, min, max
    F x25, \k
    cbz x0, 2f
    bl whole
    cbz w0, 9f
    sub w26, w26, #1
2:
.endr
    cbnz w26, 8f
3:  mov x0, sp
    bl _sb_objective
    cbz x0, 9f
    mov x1, x0
    mov x0, x21
    bl _sb_score
    cbz x0, 9f
    ldr w9, [x0, #SC_VALUE]
    scvtf d0, w9
    mov x0, x25
    bl range
    cbnz w0, 1b
    b 9f
l_location_check:
.irp k, X, Y, Z
    F x19, offset\k
    movi d0, #0
    bl number
    .ifc \k, X
    ldr d8, [x28, #CT_AT]
    fadd d8, d8, d0
    .endif
    .ifc \k, Y
    ldr d9, [x28, #CT_AT+8]
    fadd d9, d9, d0
    .endif
    .ifc \k, Z
    ldr d10, [x28, #CT_AT+16]
    fadd d10, d10, d0
    .endif
.endr
    F x19, predicate
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl place
    b 9f
l_weather_check:
    ADR x20, _lvl_main                  ; Level.isRaining, isThundering
    F x19, raining
    ldr s0, [x20, #LVL_RAIN]
    fcvt d0, s0
    ldr d1, wet
    fcmp d0, d1
    cset w1, gt
    bl wants
    cbz w0, 9f
    F x19, thundering
    ldp s0, s1, [x20, #LVL_RAIN]
    fmul s0, s0, s1
    fcvt d0, s0
    ldr d1, loud
    fcmp d0, d1
    cset w1, gt
    bl wants
    b 9f
l_time_check:
    sub sp, sp, #QA_SIZE+NAME
    F x19, clock
    cbz x0, 88f
    ldr w9, [x0, #NT_TYPE]
    cmp w9, #TAG_STRING
    b.ne 88f
    ldr w1, [x0, #NT_N]
    ldr x0, [x0, #NT_V]
    add x2, sp, #QA_SIZE
    bl idof
    mov x0, sp
    bl clear
    add x9, sp, #QA_SIZE
    str x9, [sp, #QA_S]
    mov w9, #CLK_GET
    str x9, [sp, #QA_A]
    mov w0, #K_CLOCK
    mov x1, #0
    mov x2, sp
    bl op
    mov x20, x0
    F x19, period
    bl whole
    cbz w0, 1f
    cbz x1, 88f
    sdiv x9, x20, x1
    msub x20, x9, x1, x20
1:  F x19, value
    cbz x0, 88f
    mov x21, x0
    ldr w9, [x21, #NT_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 2f
    F x21, type
    cbz x0, 3f
2:  mov x0, x21
    bl constant
    cbz w0, 88f
    cmp w1, w20
    cset w0, eq
    b 9f
3:  F x21, min
    cbz x0, 4f
    bl constant
    cbz w0, 88f
    cmp w20, w1
    b.lt 88f
4:  F x21, max
    cbz x0, 5f
    bl constant
    cbz w0, 88f
    cmp w20, w1
    b.gt 88f
5:  mov w0, #1
    b 9f
88:
8:  mov w0, #0
9:  LEAVE
.p2align 3
wet:  .double 0.2
loud: .double 0.9
; constant(x0 NT*) -> w0 1, w1: a whole number of 32 bits, or {type: constant, value: one}. constant_int; no provider has a name
constant:
    ENTER NAME
    mov x19, x0
    ldr w9, [x0, #NT_TYPE]
    cmp w9, #TAG_COMPOUND
    b.ne 1f
    mov x1, sp
    bl kindof
    cbz w0, 9f
    mov x0, sp
    CSTR x1, "minecraft:constant"
    bl _strcmp
    cbnz w0, 8f
    F x19, value
    mov x19, x0
1:  mov x0, x19
    bl whole
    cbz w0, 9f
    cmp x1, w1, sxtw
    cset w0, eq
    LEAVE
8:  mov w0, #0
9:  LEAVE

; ---------------------------------------------------------------- from outside

; begin(): the arena of this module, empty. end(): the other one again. It keeps x0
begin:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, pd_in                       ; still, when an error ended the command in the middle of one
    ldr w10, [x9]
    cbnz w10, 1f
    mov w10, #1
    str w10, [x9]
    ADR x0, pd_scr
    bl _nt_swap
1:
    ST zr, pd_nh
    ST zr, pd_nt
    adrp x9, pd_depth@PAGE
    str wzr, [x9, pd_depth@PAGEOFF]
    ADR x0, full
    bl _nt_begin
    ldp x29, x30, [sp], #16
    ret
end:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    adrp x9, pd_in@PAGE
    str wzr, [x9, pd_in@PAGEOFF]
    ADR x0, pd_scr
    bl _nt_swap
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
FN _pred_if
    ENTER CT_SIZE
    mov x19, x0
    mov x20, x1
    bl begin
    mov x28, sp
    ldr x9, [x20, #CS_ENT]
    str x9, [x28, #CT_WHO]
    ldp x9, x10, [x20, #CS_X]
    ldr x11, [x20, #CS_Z]
    stp x9, x10, [x28, #CT_AT]
    str x11, [x28, #CT_AT+16]
    mov w9, #1
    stp wzr, w9, [x28, #CT_NAMED]
    ldrb w9, [x19]
    cmp w9, #'{'
    mov x0, x19
    b.eq 1f
    bl _fn_pred
    b 2f
1:  bl _nt_snbt
2:  mov x19, x0
    mov w0, #-1
    cbz x19, 9f
    mov x0, x19
    mov x1, #0
    bl known
    cbz w0, 9f
    mov x0, x19
    bl holds
9:  bl end
    LEAVE
FN _pred_sel
    ENTER CT_SIZE+KE_SIZE
    mov x19, x1
    bl _fn_pred
    mov x20, x0
    mov w0, #-1
    cbz x20, 9f
    bl begin
    mov x28, sp
    str x19, [x28, #CT_WHO]
    mov w9, #1
    stp w9, wzr, [x28, #CT_NAMED]       ; and no scores: the view a selector makes has none
    mov x0, x19
    add x1, sp, #CT_SIZE
    bl view
    cbz w0, 8f
    add x9, sp, #CT_SIZE
    ldp x10, x11, [x9, #KE_X]
    ldr x12, [x9, #KE_Z]
    stp x10, x11, [x28, #CT_AT]
    str x12, [x28, #CT_AT+16]
    mov x0, x20
    mov x1, #0
    bl known
    cbz w0, 8f
    mov x0, x20
    bl holds
8:  bl end
9:  LEAVE
FN _pred_nbt
    ENTER
    mov x19, x0
    mov x20, x1
    bl begin
    mov x0, x19
    bl _nt_snbt
    cbz x0, 9f
    mov x19, x0
    mov x0, x20
    bl data
    cbz x0, 9f
    mov x1, x0
    mov x0, x19
    bl _nt_match
9:  bl end
    LEAVE

FN _pred_hand
    ENTER CT_SIZE
    mov x19, x0
    mov x20, x1
    bl begin
    mov x28, sp
    stp x20, xzr, [x28]
    stp xzr, xzr, [x28, #16]
    stp xzr, xzr, [x28, #32]
    mov x0, x19
    bl _nt_read
    cbz x0, 9f
    mov x1, x20
    mov w2, #S_MAINHAND
    bl stack
9:  bl end
    LEAVE

; ---------------------------------------------------------------- what can be typed (codec.rs)

FN _pred_check
    ENTER
    mov x25, x1
    add x26, x1, x2
    mov x19, x0
    strb wzr, [x1]
    bl begin
    mov x0, x19
    bl _nt_snbt
    mov x9, x0
    mov w0, #1                          ; SNBT that cannot be read has been refused before
    cbz x9, 9f
    mov x0, x9
    bl decode
9:  bl end
    LEAVE
; why(x0 cstr before, x1 NT* or cstr, w2 1 = NT*, x3 cstr behind): the message, into x25
why:
    ENTER
    mov x19, x1
    mov w20, w2
    mov x21, x3
    bl add
    mov x0, x19
    cbz w20, 1f
    mov w1, #0
    mov x2, #0
    bl _nt_text
1:  bl add
    mov x0, x21
    bl add
    mov x20, x25
    LEAVE
.macro WHY before, r, tree, behind=""
    CSTR x0, "\before"
    mov x1, \r
    mov w2, #\tree
    CSTR x3, "\behind"
    bl why
.endm
; decode(x0 NT*, x25 text, x26 its end) -> w0 1, 0 with the message there. The first thing that is wrong ends it
decode:
    ENTER NAME
    mov x19, x0
    ldr w9, [x0, #NT_TYPE]
    cmp w9, #TAG_COMPOUND
    b.eq 1f
    WHY "Not a map: ", x19, 1
    b 8f
1:  F x19, type
    cbnz x0, 2f
    WHY "No key type in MapLike[", x19, 1, "]"
    b 8f
2:  ldr w9, [x0, #NT_TYPE]
    cmp w9, #TAG_STRING
    b.eq 3f
    CSTR x0, "Not a string"
    bl add
    b 8f
3:  mov x20, x0
    ldr w1, [x0, #NT_N]
    ldr x0, [x0, #NT_V]
    mov x2, sp
    bl idof
    cbz w0, 31f
    bl isid
    cbnz w0, 4f
31: mov x0, x20
    mov x1, sp
    bl textof
    mov x9, sp
    WHY "Not a valid resource location: ", x9, 0
    b 8f
4:  CSTR x0, "minecraft:loot_condition_type"
    mov x1, sp
    bl _reg_find
    tbz w0, #31, 5f
    mov x9, sp
    WHY "Unknown registry key in ResourceKey[minecraft:root / minecraft:loot_condition_type]: ", x9, 0
    b 8f
5:  IS_KIND "all_of", 6f
    IS_KIND "any_of", 6f
    mov x0, sp
    CSTR x1, "minecraft:inverted"
    bl _strcmp
    cbnz w0, 7f
    F x19, term
    cbnz x0, 55f
    WHY "No key term in MapLike[", x19, 1, "]"
    b 8f
55: bl decode
    LEAVE
6:  F x19, terms
    cbnz x0, 61f
    WHY "No key terms in MapLike[", x19, 1, "]"
    b 8f
61: ldp w9, w21, [x0, #NT_TYPE]
    ldr x22, [x0, #NT_V]
    mov x20, x0
    cmp w9, #TAG_LIST
    b.eq 62f
    WHY "Not a list: ", x20, 1
    b 8f
62: cbz w21, 7f
    sub w21, w21, #1
    ldr x0, [x22], #8
    bl decode
    cbnz w0, 62b
    b 8f
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; isid(x2 behind the id; it is at the caller's sp, x29 of this frame + 16) -> w0 1 when only letters an id may have are in it
isid:
    mov x9, sp
    mov w11, #0                         ; behind the colon
1:  ldrb w10, [x9], #1
    cbz w10, 7f
    sub w12, w10, #'a'
    cmp w12, #26
    b.lo 1b
    sub w12, w10, #'0'
    cmp w12, #10
    b.lo 1b
.irp c, '_', '-', '.'
    cmp w10, #\c
    b.eq 1b
.endr
    cbnz w11, 2f
    cmp w10, #':'
    b.ne 8f
    mov w11, #1
    b 1b
2:  cmp w10, #'/'
    b.eq 1b
8:  mov w0, #0
    ret
7:  mov w0, #1
    ret
