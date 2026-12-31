; Tests of src/stand.s through the real entsave.s and entity.s: a stand is summoned from a compound, looked at, written
; and summoned again.
;   ASFLAGS=-Wa,-defsym,REAL_ENTITY=1 tools/t.sh stand entname entsave entity item pack rng nbt json jmath score \
;     netbuf ../test/stub_level
; Tags, defaults and sizes are those of Horizon's entity_nbt.rs (armor_stand_from_nbt, armor_stand_to_nbt) and
; entities.rs (DEFAULT_POSE, probe_dimensions), written down here by hand. Nothing is written to disk.
.include "test.inc"
.include "parity.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.set STAND_DEFS_ONLY, 1
.include "../stand.s"
.include "../../test/save_path.inc"
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_SIZE, 48
.set T_BYTE, 1
.set T_FLOAT, 5
.set T_DOUBLE, 6
.set T_LIST, 9
.set T_COMPOUND, 10

.data
.p2align 3
Llvl:                               ; LVL
    .long -64, 384, 0, 1
    .long 1, 2
    .quad 0, 0
    .long 0, 0
    .quad 1234, 0
    .quad 0x5DEECE66D^42, 0, 0, 0
    .quad 0, 0
    .space LVL_SIZE-112
.zerofill __DATA,__bss,wr,64,4
.zerofill __DATA,__bss,wr2,64,4
.zerofill __DATA,__bss,root,NV_SIZE,3
.zerofill __DATA,__bss,comp,NV_SIZE,3
.zerofill __DATA,__bss,val,NV_SIZE,3
.section __TEXT,__const
.p2align 2
rest:   .float 0, 0, 0,  0, 0, 0,  -10, 0, -10,  -15, 0, 10,  -1, 0, -1,  1, 0, 1
posed:  .float 12.5, -30, 400,  0, 0, 0,  0, 0, 0,  -15, 0, 10,  -1, 0, -1,  7, 0, -2.5
.text
.p2align 2
.macro OPEN name
    mov x0, x19
    CSTR x1, "\name"
    bl _nbtw_begin
.endm
.macro CLOSE
    mov x0, x19
    bl _nbtw_end
.endm
.macro PUTN kind, name, v
    MOV64 x2, \v
    mov x0, x19
    CSTR x1, "\name"
    bl _nbtw_\kind
.endm
.macro LIST name, type, n
    mov x0, x19
    CSTR x1, "\name"
    mov w2, #\type
    mov w3, #\n
    bl _nbtw_list
.endm
.macro DB bits
    MOV64 x9, \bits
    fmov d0, x9
    mov x0, x19
    mov x1, #0
    bl _nbtw_double
.endm
.macro FL v
    MOV32 w9, \v
    fmov s0, w9
    mov x0, x19
    mov x1, #0
    bl _nbtw_float
.endm
.macro HEAD_                        ; id and Pos 8.5 64 8.5
    ADR x19, wr
    mov x0, x19
    bl _nbtw_init
    OPEN ""
    mov x0, x19
    CSTR x1, "id"
    CSTR x2, "minecraft:armor_stand"
    bl _nbtw_string
    LIST "Pos", T_DOUBLE, 3
    DB 0x4021000000000000
    DB 0x4050000000000000
    DB 0x4021000000000000
.endm
; born() -> x0 EN*: what wr holds, summoned
born:
    ENTER
    ADR x19, wr
    CLOSE
    ADR x0, root
    ldp x1, x2, [x19]
    bl _nbtr_root
    cbz w0, 9f
    ADR x0, Llvl
    ADR x1, root
    CKCALL _entsave_summon
9:  LEAVE
; saved(x0 EN*): its compound is in comp
saved:
    ENTER
    mov x20, x0
    ADR x19, wr2
    mov x0, x19
    bl _nbtw_init
    OPEN ""
    mov x0, x19
    CSTR x1, "e"
    mov x2, x20
    CKCALL _entsave_put
    CLOSE
    ADR x0, root
    ldp x1, x2, [x19]
    bl _nbtr_root
    ADR x0, comp
    ADR x1, root
    CSTR x2, "e"
    bl _nbtr_get
    LEAVE
; tagged(x0 key, w1 type or 0 none, x2 value of a number) -> w0 1
tagged:
    ENTER
    mov x21, x2
    mov w22, w1
    mov x2, x0
    ADR x0, val
    ADR x1, comp
    bl _nbtr_get
    cmp w0, w22
    cset w20, eq
    cbz w0, 9f
    ADR x0, val
    bl _nbtr_int
    cmp x0, x21
    csel w20, w20, wzr, eq
9:  mov w0, w20
    LEAVE
.macro TAGGED text, key, type, v
    CSTR x0, "\key"
    mov w1, #\type
    MOV64 x2, \v
    bl tagged
    CHECK "\text", #0
.endm
; three(x0 key, x1 float[3]) -> w0 1: that part of comp's Pose is a list of these three floats
three:
    ENTER 128
    mov x21, x1
    mov x22, x0
    ADR x0, val
    ADR x1, comp
    CSTR x2, "Pose"
    bl _nbtr_get
    mov x0, sp
    ADR x1, val
    mov x2, x22
    str wzr, [sp, #NV_COUNT]
    bl _nbtr_get
    ldr w9, [sp, #NV_COUNT]
    cmp w0, #T_LIST
    ccmp w9, #3, #0, eq
    cset w20, eq
    b.ne 9f
    add x0, sp, #48
    mov x1, sp
    bl _nbtr_iter
    mov w23, #3
1:  add x0, sp, #48
    mov x1, sp
    bl _nbtr_next
    cmp w0, #T_FLOAT
    csel w20, w20, wzr, eq
    mov x0, sp
    bl _nbtr_num
    ldr s1, [x21], #4
    fcvt d1, s1
    fcmp d0, d1
    csel w20, w20, wzr, eq
    subs w23, w23, #1
    b.ne 1b
9:  mov w0, w20
    LEAVE
; entries(x0 key) -> w0 how many tags that compound of comp has, -1 when it is none
entries:
    ENTER 96
    mov x2, x0
    ADR x0, val
    ADR x1, comp
    bl _nbtr_get
    mov w20, #-1
    cmp w0, #T_COMPOUND
    b.ne 9f
    mov x0, sp
    ADR x1, val
    bl _nbtr_iter
1:  mov x0, sp
    add x1, sp, #32
    bl _nbtr_next
    add w20, w20, #1
    cbnz w0, 1b
9:  mov w0, w20
    LEAVE
; box(x0 EN*, w1 width, w2 height, w3 eye as bits) -> w0 1
box:
    ldp w9, w10, [x0, #EN_WIDTH]
    ldr w11, [x0, #E_EYE]
    cmp w9, w1
    ccmp w10, w2, #0, eq
    ccmp w11, w3, #0, eq
    cset w0, eq
    ret
.macro BOX text, w, h, e
    mov x0, x20
    MOV32 w1, \w
    MOV32 w2, \h
    MOV32 w3, \e
    bl box
    CHECK "\text", #0
.endm
.macro POSE text, want
    add x0, x20, #SD_POSE
    ADR x1, \want
    mov x2, #72
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "\text", #0
.endm
.macro BITS text, off, mask, want
    ldr w9, [x20, #\off]
    MOV32 w10, (\mask)
    and w9, w9, w10
    MOV32 w10, (\want)
    cmp w9, w10
    cset w0, eq
    CHECK "\text", #0
.endm
.set ALLBITS, 1<<SD_ARMS|1<<SD_NOPLATE|1<<SD_POSED

; entity.s takes its address; nothing moves here
FN _phys_collide
    brk #1
; what score.s and entname.s ask of others: attributes, the scoreboard's file, translations
FN _vit_attr
    movi d0, #0
    ret
FN _save_dat_read
    mov x0, #0
    ret
FN _save_dat_write
    mov w0, #0
    ret
FN _gui_trd
    ret
; how often crumbs were asked for
FN _pt_type
    mov w0, #3
    ret
FN _pt_po_block
    ret
FN _pt_add
    ADR x9, crumbs
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
.zerofill __DATA,__bss,crumbs,4,2
.zerofill __DATA,__bss,player,PL_SIZE,3

; dmg(x0 cstr) -> its id
dmg:
    mov x1, x0
    CSTR x0, "minecraft:damage_type"
    b _reg_find
; _ent_drop as itement.s has it: what falls is written down, with its height
.zerofill __DATA,__bss,fallen,64*48,4
.zerofill __DATA,__bss,nfallen,4,2
FN _ent_drop
    ENTER
    ADR x9, nfallen
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    ADR x9, fallen
    mov w11, #48
    umaddl x9, w10, w11, x9
    ldp q2, q3, [x1]
    stp q2, q3, [x9]
    str d1, [x9, #32]
    ldr x0, [x1, #SK_COMP]
    bl _item_comp_retain
    mov x0, #1
    LEAVE
; items() -> w0 how many fell
items:
    ADR x9, nfallen
    ldr w0, [x9]
    ret
; heights() -> w0 1: the stand itself fell in its own block, 64.125 to 64.625, all the rest one above
heights:
    ENTER
    CSTR x0, "minecraft:armor_stand"
    bl _item_find
    ADR x9, fallen
    ADR x10, nfallen
    ldr w10, [x10]
    mov w20, #1
    MOV64 x11, 0x4050080000000000               ; 64.125
    fmov d3, x11
    fmov d4, #1.0
    fmov d5, #0.5
1:  cbz w10, 2f
    ldr w11, [x9, #SK_ITEM]
    fadd d6, d3, d4
    cmp w11, w0
    fcsel d6, d3, d6, eq
    fadd d7, d6, d5
    ldr d0, [x9, #32]
    fcmp d0, d6
    csel w20, w20, wzr, ge
    fcmp d0, d7
    csel w20, w20, wzr, mi
    add x9, x9, #48
    sub w10, w10, #1
    b 1b
2:  mov w0, w20
    LEAVE
; hit(x20 stand, x0 cstr damage type, x1 attacker) -> w0
hit:
    ENTER
    mov x21, x1
    bl dmg
    mov w1, w0
    mov x0, x20
    fmov s0, #1.0
    mov x2, x21
    CKCALL _ent_hurt
    LEAVE
.macro HIT text, type, by, want
    CSTR x0, "\type"
    mov x1, #\by
    bl hit
    cmp w0, #\want
    cset w0, eq
    CHECK "\text", #0
.endm
.macro GONE text, want
    ldr w9, [x20, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    cset w9, ne
    cmp w9, #\want
    cset w0, eq
    CHECK "\text", #0
.endm
.macro ITEMS text, want
    bl items
    cmp w0, #\want
    cset w0, eq
    CHECK "\text", #0
.endm
.macro HEALTH text, bits
    ldr w9, [x20, #EN_HEALTH]
    MOV32 w10, \bits
    cmp w9, w10
    cset w0, eq
    CHECK "\text", #0
.endm
.macro MODE m
    ADR x9, player
    mov w10, #\m
    str w10, [x9, #PL_MODE]
.endm
; a stand with a helmet and boots
.macro FRESH extra
    HEAD_
    \extra
    bl born
    mov x20, x0
    add x0, x20, #EN_EQUIP+5*SK_SIZE
    CSTR x1, "minecraft:iron_helmet"
    bl wear
    add x0, x20, #EN_EQUIP+2*SK_SIZE
    CSTR x1, "minecraft:iron_boots"
    bl wear
    ADR x9, crumbs
    str wzr, [x9]
.endm
wear:
    ENTER
    mov x21, x0
    mov x0, x1
    bl _item_find
    mov w1, w0
    mov x0, x21
    mov w2, #1
    bl _item_set
    LEAVE
.macro INVISIBLE_
    PUTN byte, "Invisible", 1
.endm
.macro MARKER_
    PUTN byte, "Marker", 1
.endm
; a name with a colour and a second part: {text:"Bob",color:"red",extra:["by"]}
.macro BOB_
    OPEN "CustomName"
    PUTS "text", "Bob"
    PUTS "color", "red"
    LIST "extra", 8, 1
    mov x0, x19
    mov x1, #0
    CSTR x2, "by"
    bl _nbtw_string
    CLOSE
.endm
.macro PUTS name, v
    mov x0, x19
    CSTR x1, "\name"
    CSTR x2, "\v"
    bl _nbtw_string
.endm

; ArmorStand.hurtServer: what counts, what does not, and what falls out
blows:
    ENTER
    ADR x0, player
    mov x1, #0
    mov x2, #0
    ADR x3, Llvl
    bl _ent_set_player
    MODE 0
    FRESH
    ITEMS "no items yet", 0
    HIT "fall does nothing", "minecraft:fall", 0, 0
    HIT "suffocation does nothing", "minecraft:in_wall", 0, 0
    HEALTH "still 20", 0x41a00000
    HIT "first hit", "minecraft:player_attack", 1, 1
    BITS "it wobbles", SD_HIT, 0xffffffff, 1
    GONE "it still stands", 0
    HEALTH "a hit costs nothing", 0x41a00000
    mov w9, #6                                  ; five ticks later
    str w9, [x20, #SD_HIT]
    HIT "second hit in time", "minecraft:player_attack", 1, 1
    GONE "broken", 1
    ITEMS "stand, helmet, boots", 3
    ADR x9, crumbs
    ldr w9, [x9]
    cmp w9, #10
    cset w0, eq
    CHECK "ten crumbs", #0

    FRESH
    HIT "first hit again", "minecraft:player_attack", 1, 1
    str wzr, [x20, #SD_HIT]                     ; too late
    HIT "a late one is a first one", "minecraft:player_attack", 1, 1
    GONE "it stands", 0
    MODE 2
    HIT "adventure may not", "minecraft:player_attack", 1, 0
    MODE 1
    HIT "creative", "minecraft:player_attack", 1, 1
    GONE "creative: gone at once", 1
    ITEMS "creative: nothing falls", 3
    MODE 0

    FRESH
    HIT "blast", "minecraft:explosion", 0, 0
    GONE "blast: gone", 1
    ITEMS "blast: helmet and boots", 5

    FRESH
    HIT "in fire: lit", "minecraft:in_fire", 0, 0
    BITS "in fire: 100 ticks", EN_FIRE, 0xffffffff, 100
    HEALTH "in fire: unhurt", 0x41a00000
    HIT "in fire again", "minecraft:in_fire", 0, 0
    HEALTH "in fire: 0.15 less", 0x419ecccd
    HIT "burns", "minecraft:on_fire", 0, 0
    HEALTH "burns: 4 less", 0x417d999a
    MOV32 w9, 0x40900000                        ; 4.5
    str w9, [x20, #EN_HEALTH]
    HIT "burns up", "minecraft:on_fire", 0, 0
    GONE "burnt", 1
    ITEMS "burnt: helmet and boots", 7

    FRESH INVISIBLE_
    HIT "invisible: no", "minecraft:player_attack", 1, 0
    HIT "invisible: no blast", "minecraft:explosion", 0, 0
    GONE "invisible: there", 0
    HIT "kill", "minecraft:generic_kill", 0, 0
    GONE "killed", 1
    ITEMS "killed: nothing falls", 7
    FRESH MARKER_
    HIT "marker: no", "minecraft:player_attack", 1, 0
    GONE "marker: there", 0
    ldp x24, x25, [x20, #EN_POS]
    MOV64 x9, 0x3ff0000000000000                ; pushed: it does not move
    str x9, [x20, #EN_VEL]
    mov x0, x20
    CKCALL _stand_tick
    ldp x9, x10, [x20, #EN_POS]
    cmp x9, x24
    ccmp x10, x25, #0, eq
    cset w0, eq
    CHECK "marker: nothing moves it", #0
    ldr w9, [x20, #E_PF]
    ubfx w0, w9, #9, #1
    CHECK "marker: no physics", #0

    ; the name goes along as it is, colours and all; one without a name says nothing about it
    FRESH BOB_
    mov w9, #2
    str w9, [x20, #SD_HIT]
    HIT "named: broken", "minecraft:player_attack", 1, 1
    ITEMS "named: three", 10
    bl namedstands
    cmp w0, #1
    cset w0, eq
    CHECK "one stand called Bob, in red, with its second part", #0
    bl heights
    CHECK "where they fell", #0
    LEAVE
; namedstands() -> w0 how many armor stands fell with BOB_ as their name, or -1 when another has a name
namedstands:
    ENTER 2*NV_SIZE
    CSTR x0, "minecraft:armor_stand"
    bl _item_find
    mov w22, w0
    mov w20, #0
    ADR x19, fallen
    ADR x9, nfallen
    ldr w21, [x9]
1:  cbz w21, 2f
    ldr w9, [x19, #SK_ITEM]
    cmp w9, w22
    b.ne 3f
    mov x0, x19
    CSTR x1, "minecraft:custom_name"
    mov x2, sp
    bl _item_comp_get
    cbz w0, 3f
    mov w23, #1
.irp key, text, color
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "\key"
    bl _nbtr_get
    cbz w0, 4f
    add x0, sp, #NV_SIZE
    .ifc \key, text
    CSTR x1, "Bob"
    .else
    CSTR x1, "red"
    .endif
    bl _nbtr_is
    and w23, w23, w0
.endr
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "extra"
    bl _nbtr_get
    cmp w0, #T_LIST
    csel w23, w23, wzr, eq
    add w20, w20, w23
    b 3f
4:  mov w20, #-1
    b 2f
3:  add x19, x19, #48
    sub w21, w21, #1
    b 1b
2:  mov w0, w20
    LEAVE

; ---------------------------------------------------------------- the right button
; Rows from armor_stands.rs interact_armor_stand and swap_tests.rs, worked out by hand. The stand is at y = 64.
.section __TEXT,__const
.p2align 3
clickrows: ; f64 height over its feet; u32 arms 1 and small 2, DisabledSlots, worn, held, count, creative, want, swings, slot, there, hand, count
    .double 1.0                      ; a helmet goes on
    .long 0, 0, 0, 7, 1, 0, 1, 1, 5, 7, 0, 0
    .double 1.0                      ; and is swapped for the old one
    .long 0, 0, 32, 7, 1, 0, 1, 1, 5, 7, 6, 1
    .double 1.0                      ; boots
    .long 0, 0, 0, 8, 1, 0, 1, 1, 2, 8, 0, 0
    .double 1.0                      ; leggings
    .long 0, 0, 0, 9, 1, 0, 1, 1, 3, 9, 0, 0
    .double 1.0                      ; an elytra to the chest
    .long 0, 0, 16, 10, 1, 0, 1, 1, 4, 10, 5, 1
    .double 1.0                      ; a sword without arms is refused
    .long 0, 0, 0, 11, 1, 0, 1, 0, 0, 0, 11, 1
    .double 1.0                      ; a sword with arms
    .long 1, 0, 0, 11, 1, 0, 1, 1, 0, 11, 0, 0
    .double 1.0                      ; a shield without arms is refused
    .long 0, 0, 0, 2, 1, 0, 1, 0, 1, 0, 2, 1
    .double 1.0                      ; a shield with arms
    .long 1, 0, 0, 2, 1, 0, 1, 1, 1, 2, 0, 0
    .double 1.0                      ; one of a stack
    .long 1, 0, 0, 1, 5, 0, 1, 1, 0, 1, 1, 4
    .double 1.0                      ; a stack against something
    .long 1, 0, 1, 1, 5, 0, 1, 0, 0, 1, 1, 5
    .double 1.0                      ; creative keeps its piece
    .long 0, 0, 0, 7, 1, 1, 1, 1, 5, 7, 7, 1
    .double 1.0                      ; creative keeps its stack
    .long 1, 0, 0, 1, 5, 1, 1, 1, 0, 1, 1, 5
    .double 1.0                      ; creative swaps all the same
    .long 0, 0, 32, 7, 1, 1, 1, 1, 5, 7, 6, 1
    .double 1.7                      ; creative takes
    .long 0, 0, 32, 0, 0, 1, 1, 1, 5, 0, 6, 1
    .double 1.0                      ; a name tag without a name
    .long 1, 0, 0, 12, 1, 0, 0, 0, 0, 0, 12, 1
    .double 1.0                      ; head disabled, with arms: in the hand
    .long 1, 16, 0, 7, 1, 0, 1, 1, 0, 7, 0, 0
    .double 1.0                      ; head disabled, no arms: refused
    .long 0, 16, 0, 7, 1, 0, 1, 0, 5, 0, 7, 1
    .double 1.0                      ; putting on the head is locked
    .long 0, 1048576, 0, 7, 1, 0, 0, 0, 5, 0, 7, 1
    .double 1.0                      ; but not the swap
    .long 0, 1048576, 32, 7, 1, 0, 1, 1, 5, 7, 6, 1
    .double 1.0                      ; taking from the chest is locked
    .long 0, 2048, 16, 0, 0, 0, 0, 0, 4, 5, 0, 0
    .double 1.0                      ; putting off hand things is locked by bit 21
    .long 1, 2097152, 0, 2, 1, 0, 0, 0, 1, 0, 2, 1
    .double 0.125                      ; feet at 0.1
    .long 0, 0, 60, 0, 0, 0, 1, 1, 2, 0, 3, 1
    .double 0.0625                      ; below them the hand, which is empty
    .long 0, 0, 60, 0, 0, 0, 0, 0, 2, 3, 0, 0
    .double 0.5                      ; feet before legs at 0.5
    .long 0, 0, 60, 0, 0, 0, 1, 1, 2, 0, 3, 1
    .double 0.5                      ; legs at 0.5 when barefoot
    .long 0, 0, 56, 0, 0, 0, 1, 1, 3, 0, 4, 1
    .double 0.5625                      ; legs above the feet
    .long 0, 0, 60, 0, 0, 0, 1, 1, 3, 0, 4, 1
    .double 1.0                      ; chest at 1
    .long 0, 0, 60, 0, 0, 0, 1, 1, 4, 0, 5, 1
    .double 1.0                      ; legs at 1 without a chestplate
    .long 0, 0, 44, 0, 0, 0, 1, 1, 3, 0, 4, 1
    .double 1.3                      ; nothing at 1.3 without a chestplate
    .long 0, 0, 44, 0, 0, 0, 0, 0, 3, 4, 0, 0
    .double 1.625                      ; head at 1.6
    .long 0, 0, 60, 0, 0, 0, 1, 1, 5, 0, 6, 1
    .double 0.55                      ; small: chest at 0.55 is feet no more
    .long 2, 0, 60, 0, 0, 0, 1, 1, 3, 0, 4, 1
    .double 0.4375                      ; small: feet up to 0.45
    .long 2, 0, 60, 0, 0, 0, 1, 1, 2, 0, 3, 1
    .double 0.75                      ; small: chest at 0.75
    .long 2, 0, 60, 0, 0, 0, 1, 1, 4, 0, 5, 1
    .double 0.96875                      ; small: head at 0.96
    .long 2, 0, 60, 0, 0, 0, 1, 1, 5, 0, 6, 1
    .double 1.0                      ; the hand
    .long 1, 0, 3, 0, 0, 0, 1, 1, 0, 0, 1, 1
    .double 1.0                      ; the off hand when the other is empty
    .long 1, 0, 2, 0, 0, 0, 1, 1, 1, 0, 2, 1
    .double 1.0                      ; without arms the off hand stays
    .long 0, 0, 2, 0, 0, 0, 0, 0, 1, 2, 0, 0
    .double 1.0                      ; a disabled slot: from the hand instead
    .long 1, 8, 17, 0, 0, 0, 1, 1, 0, 0, 1, 1
clickend:
    .asciz ""
clicknames:
    .asciz "minecraft:none"
    .space 17
    .asciz "minecraft:stick"
    .space 16
    .asciz "minecraft:shield"
    .space 15
    .asciz "minecraft:iron_boots"
    .space 11
    .asciz "minecraft:iron_leggings"
    .space 8
    .asciz "minecraft:iron_chestplate"
    .space 6
    .asciz "minecraft:iron_helmet"
    .space 10
    .asciz "minecraft:diamond_helmet"
    .space 7
    .asciz "minecraft:golden_boots"
    .space 9
    .asciz "minecraft:diamond_leggings"
    .space 5
    .asciz "minecraft:elytra"
    .space 15
    .asciz "minecraft:diamond_sword"
    .space 8
    .asciz "minecraft:name_tag"
    .space 13
.zerofill __DATA,__bss,clickids,16*4,2
.zerofill __DATA,__bss,iv,64*SK_SIZE,4
.zerofill __DATA,__bss,pls,2048,4
.zerofill __DATA,__bss,swung,4,2
.zerofill __DATA,__bss,cold,4,2
.text
FN _sv_swing
    ADR x9, swung
    ldr w10, [x9]
    add w10, w10, #1
    add w10, w10, w0, lsl #8
    str w10, [x9]
    ret
FN _iu_cooldown
    ADR x9, cold
    ldr s0, [x9]
    ret
; item(x0 SK*, w1 number, w2 count)
item:
    ADR x9, clickids
    ldr w9, [x9, w1, uxtw #2]
    cmp w1, #0
    csel w9, w9, wzr, ne
    csel w2, w2, wzr, ne
    stp w9, w2, [x0]
    stp xzr, xzr, [x0, #8]
    str xzr, [x0, #24]
    ret
; holds(x0 SK*, w1 number, w2 count) -> w0 1
holds:
    ADR x9, clickids
    ldr w9, [x9, w1, uxtw #2]
    ldp w10, w11, [x0]
    cbnz w1, 1f
    cmp w11, #0
    cset w0, le
    ret
1:  cmp w9, w10
    ccmp w11, w2, #0, eq
    cset w0, eq
    ret
; row(x24 row, x25 = the hand's SK*): sets the stand x20 and the hand up and clicks -> w0
row:
    ENTER
    ldp w9, w10, [x24, #8]
    lsl w11, w9, #SD_ARMS
    and w11, w11, #1<<SD_ARMS
    str w11, [x20, #SD_BITS]
    str w10, [x20, #SD_SLOTS]
    tst w9, #2
    mov w10, #EF2_BABY
    csel w10, w10, wzr, ne
    str w10, [x20, #EN_FLAGS]
    MOV64 x9, 0x4050000000000000    ; 64
    str x9, [x20, #EN_POS+8]
    mov w26, #0
1:  ldr w9, [x24, #16]
    lsr w9, w9, w26
    ands w9, w9, #1
    add w1, w26, #1
    csel w1, w1, wzr, ne
    mov w2, #1
    add x0, x20, #EN_EQUIP
    add x0, x0, x26, lsl #5
    bl item
    add w26, w26, #1
    cmp w26, #6
    b.lo 1b
    mov x0, x25
    ldp w1, w2, [x24, #20]
    bl item
    ADR x2, pls
    ldr w9, [x24, #28]              ; GM_CREATIVE is 1
    str w9, [x2, #PL_MODE]
    ADR x9, swung
    str wzr, [x9]
    ldr d0, [x24]
    ldr d1, [x20, #EN_POS+8]
    fadd d0, d0, d1
    mov x0, x20
    ADR x1, iv
    CKCALL _stand_use
    LEAVE
; after(x24 row, x25 hand) -> w0 1: the slot and the hand hold what they should
after:
    ENTER
    ldr w9, [x24, #40]
    add x0, x20, #EN_EQUIP
    add x0, x0, x9, lsl #5
    ldr w1, [x24, #44]
    mov w2, #1
    bl holds
    mov w26, w0
    mov x0, x25
    ldp w1, w2, [x24, #48]
    bl holds
    and w0, w0, w26
    LEAVE
clicks:
    ENTER
    mov w21, #0
1:  ADR x0, clicknames
    add x0, x0, x21, lsl #5
    bl _item_find
    ADR x9, clickids
    str w0, [x9, x21, lsl #2]
    add w21, w21, #1
    cmp w21, #13
    b.lo 1b
    ADR x9, iv
    mov w10, #3
    str w10, [x9, #IV_SELECTED]
    add x25, x9, #3*SK_SIZE
    ADR x24, clickrows
    mov w21, #0
2:  bl row
    ldr w9, [x24, #32]
    cmp w0, w9
    cset w0, eq
    CHECK "click: the answer", x21
    ADR x9, swung
    ldp w10, w11, [x24, #32]
    ldr w9, [x9]
    cmp w9, w11
    cset w0, eq
    CHECK "click: the arm", x21
    bl after
    CHECK "click: what changed hands", x21
    add w21, w21, #1
    add x24, x24, #56
    ADR x9, clickend
    cmp x24, x9
    b.lo 2b

    ; the off hand has its turn when the main one is empty and finds nothing
    ADR x24, clickrows
    ADR x25, iv+40*SK_SIZE
    ADR x0, iv+3*SK_SIZE
    mov w1, #0
    bl item
    bl row
    cmp w0, #1
    cset w0, eq
    CHECK "off hand: puts it on", #0
    ADR x9, swung
    ldr w9, [x9]
    cmp w9, #0x101
    cset w0, eq
    CHECK "off hand: that arm swings", #0
    bl after
    CHECK "off hand: what changed hands", #0
    ADR x0, iv+3*SK_SIZE            ; a name tag without a name in the main one: not its turn
    mov w1, #12
    mov w2, #1
    bl item
    bl row
    cmp w0, #0
    cset w0, eq
    CHECK "off hand: not after a full main hand", #0
    ; what cools down does nothing
    ADR x25, iv+3*SK_SIZE
    ADR x9, cold
    mov w10, #0x3f000000
    str w10, [x9]
    bl row
    cmp w0, #0
    cset w0, eq
    CHECK "on cooldown", #0
    ADR x9, cold
    str wzr, [x9]
    ldr w22, [x20, #EN_TYPE]
    str wzr, [x20, #EN_TYPE]
    bl row
    str w22, [x20, #EN_TYPE]
    cmn w0, #1
    cset w0, eq
    CHECK "not a stand", #0
    LEAVE

FN _main
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP stand: no build/pack/26.4.1.pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  bl _ent_init
    bl _sb_init
    bl _entsave_init
    bl _name_init
    CKCALL _stand_init
    cmp w0, #0
    cset w0, eq
    CHECK "init", #0

    ; nothing given
    HEAD_
    bl born
    mov x20, x0
    cmp x0, #0
    cset w0, ne
    CHECK "plain: there", #0
    cbz x20, 99f
    BITS "plain: flags", EN_FLAGS, (EF2_BABY|EF2_INVISIBLE), 0
    BITS "plain: bits", SD_BITS, ALLBITS, 0
    BITS "plain: slots", SD_SLOTS, 0xffffffff, 0
    BITS "plain: marker", SD_MARK, 0xffffffff, 0
    POSE "plain: pose", rest
    BOX "plain: size", 0x3f000000, 0x3ffccccd, 0x3fe3851f       ; 0.5, 1.975, 1.7775
    mov x0, x20
    bl saved
    TAGGED "plain: Small 0", "Small", T_BYTE, 0
    TAGGED "plain: ShowArms 0", "ShowArms", T_BYTE, 0
    TAGGED "plain: NoBasePlate 0", "NoBasePlate", T_BYTE, 0
    TAGGED "plain: Invisible 0", "Invisible", T_BYTE, 0
    TAGGED "plain: no Marker", "Marker", 0, 0
    TAGGED "plain: DisabledSlots", "DisabledSlots", 3, 0
    CSTR x0, "Pose"
    bl entries
    cmp w0, #0
    cset w0, eq
    CHECK "plain: empty Pose", #0

    ; everything given
    HEAD_
    PUTN byte, "Small", 1
    PUTN byte, "ShowArms", 1
    PUTN int, "NoBasePlate", 3                  ; any number that is not 0
    PUTN byte, "Invisible", 1
    PUTN byte, "Marker", 1
    PUTN int, "DisabledSlots", 4144959
    OPEN "Pose"
    LIST "Head", T_FLOAT, 3
    FL 0x41480000                               ; 12.5 -30 400
    FL 0xc1f00000
    FL 0x43c80000
    LIST "LeftArm", T_FLOAT, 3
    FL 0
    FL 0
    FL 0
    LIST "RightArm", T_FLOAT, 2                 ; not three: stays as it was
    FL 0x42c80000
    FL 0x42c80000
    PUTN int, "LeftLeg", 5
    LIST "RightLeg", T_DOUBLE, 3                ; 7 0 -2.5
    DB 0x401c000000000000
    DB 0
    DB 0xc004000000000000
    CLOSE
    bl born
    mov x20, x0
    cmp x0, #0
    cset w0, ne
    CHECK "full: there", #0
    cbz x20, 99f
    mov w28, #0
2:  BITS "full: flags", EN_FLAGS, (EF2_BABY|EF2_INVISIBLE), (EF2_BABY|EF2_INVISIBLE)
    BITS "full: bits", SD_BITS, ALLBITS, ALLBITS
    BITS "full: slots", SD_SLOTS, 0xffffffff, 4144959
    BITS "full: marker", SD_MARK, 0xffffffff, 1
    POSE "full: pose", posed
    BOX "full: size", 0, 0, 0
    mov x0, x20
    bl saved
    TAGGED "full: Small", "Small", T_BYTE, 1
    TAGGED "full: ShowArms", "ShowArms", T_BYTE, 1
    TAGGED "full: NoBasePlate", "NoBasePlate", T_BYTE, 1
    TAGGED "full: Invisible", "Invisible", T_BYTE, 1
    TAGGED "full: Marker", "Marker", T_BYTE, 1
    TAGGED "full: DisabledSlots", "DisabledSlots", 3, 4144959
    CSTR x0, "Pose"
    bl entries
    cmp w0, #3
    cset w0, eq
    CHECK "full: three parts", #0
    ADR x21, posed
.irp p, 0, 24, 60
    .if \p == 0
    CSTR x0, "Head"
    .elseif \p == 24
    CSTR x0, "LeftArm"
    .else
    CSTR x0, "RightLeg"
    .endif
    add x1, x21, #\p
    bl three
    CHECK "full: part", #\p
.endr
    cbnz w28, 3f
    mov w28, #1
    mov w9, #EF2_REMOVED                        ; the same again from what was written, as another entity
    ldr w10, [x20, #EN_FLAGS]
    orr w10, w10, w9
    str w10, [x20, #EN_FLAGS]
    ADR x0, Llvl
    ADR x1, comp
    CKCALL _entsave_summon
    mov x20, x0
    cmp x0, #0
    cset w0, ne
    CHECK "again: there", #0
    cbnz x20, 2b
    b 99f

    ; changed while it stood there: what it was loaded with must not come back
3:  str wzr, [x20, #SD_MARK]
    ldr w9, [x20, #EN_FLAGS]
    and w9, w9, #~EF2_BABY
    str w9, [x20, #EN_FLAGS]
    str wzr, [x20, #SD_BITS]
    mov x0, x20
    CKCALL _stand_resize
    BOX "changed: size", 0x3f000000, 0x3ffccccd, 0x3fe3851f
    mov x0, x20
    bl saved
    TAGGED "changed: no Marker", "Marker", 0, 0
    TAGGED "changed: Small 0", "Small", T_BYTE, 0
    TAGGED "changed: ShowArms 0", "ShowArms", T_BYTE, 0
    TAGGED "changed: still invisible", "Invisible", T_BYTE, 1
    CSTR x0, "Pose"
    bl entries
    cmp w0, #0
    cset w0, eq
    CHECK "changed: empty Pose", #0

    ; small alone
    HEAD_
    PUTN byte, "Small", 1
    bl born
    mov x20, x0
    cbz x20, 99f
    BOX "small: size", 0x3e800000, 0x3f7ccccd, 0x3f7ccccd       ; 0.25, 0.9875, 0.9875
    bl blows
    bl clicks
    CSTR x0, "stand"
    bl _t_done
    LEAVE
99: mov w0, #0
    CHECK "a stand", #0
    CSTR x0, "stand"
    bl _t_done
    LEAVE
