; entname.s on the real entsave.s, entity.s, item.s and score.s. The names were made up here; what a type is called is
; compared with the language file of the player's own install.
;   tools/t.sh entname entsave entity item pack rng nbt json jmath score netbuf ../test/stub_level
; Without build/pack/26.4.1.pack it skips. Nothing is written to disk.
.include "test.inc"
.include "parity.inc"
.include "score.inc"
.include "../../test/save_path.inc"
.set NW_BUF, 0
.set NW_LEN, 8
.set NW_SIZE, 64
.set NV_SIZE, 48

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
.zerofill __DATA,__bss,Ltagw,NW_SIZE,3
.zerofill __DATA,__bss,Lout,NW_SIZE,3
.zerofill __DATA,__bss,Lroot,NV_SIZE,3
.zerofill __DATA,__bss,Lnv,NV_SIZE,3
.zerofill __DATA,__bss,Lsk,SK_SIZE,3
.zerofill __DATA,__bss,Lbuf,256,3
.zerofill __DATA,__bss,Lnfreed,4,2
.text
.p2align 2
FN _phys_collide
    brk #1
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
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _lang_get
    ldr x9, [sp, #16]
    cmp x0, #0
    csel x0, x9, x0, eq
    ldp x29, x30, [sp], #32
    ret
Lcountfree:                         ; entname.s's own way back, counted
    ADR x9, Lnfreed
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    b _sb_comp_free

.macro PUTS name, v
    mov x0, x19
    CSTR x1, "\name"
    CSTR x2, "\v"
    bl _nbtw_string
.endm
.macro OPEN name
    mov x0, x19
    CSTR x1, "\name"
    bl _nbtw_begin
.endm
.macro CLOSE
    mov x0, x19
    bl _nbtw_end
.endm
; SETN mob, "tag of the root": that component is its name
.macro SETN m, tag
    ADR x0, Lnv
    ADR x1, Lroot
    CSTR x2, "\tag"
    bl _nbtr_get
    mov x0, \m
    ADR x1, Lnv
    CKCALL _name_set
.endm
; TEXT mob, "with codes", "plain"
.macro TEXT m, styled, plain
    mov x0, \m
    CKCALL _name_get
    cbz x0, 77f
    ldr x0, [x0, #CT_TEXT]
    CSTR x1, "\styled"
    bl _strcmp
    cmp w0, #0
    cset w0, eq
77: CHECK "\styled: with its codes", #0
    PLAIN \m, 256, "\plain"
.endm
.macro PLAIN m, cap, want
    mov x0, \m
    ADR x1, Lbuf
    mov x2, #\cap
    CKCALL _name_plain
    mov x21, x0
    ADR x0, Lbuf
    CSTR x1, "\want"
    bl _strcmp
    mov w22, w0
    ADR x0, Lbuf
    bl _strlen
    cmp x0, x21
    ccmp w22, #0, #0, eq
    cset w0, eq
    CHECK "\want: plain, cap \cap", x21
.endm
; ITEMNAME cap, "plain", length: the custom name of the stack Lsk
.macro ITEMNAME cap, want, len
    ADR x0, Lsk
    ADR x1, Lbuf
    mov x2, #\cap
    CKCALL _name_item
    mov x21, x0
    ADR x0, Lbuf
    CSTR x1, "\want"
    bl _strcmp
    cmp w0, #0
    ccmp x21, #\len, #0, eq
    cset w0, eq
    CHECK "the stack's name: \want", x21
.endm
.macro FREED n, name
    ADR x9, Lnfreed
    ldr w9, [x9]
    cmp w9, #\n
    cset w0, eq
    CHECK "\name", x9
.endm

FN _main
    ENTER 16
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP entname: no build/pack/26.4.1.pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  bl _ent_init
    bl _entsave_init
    bl _sb_init
    CKCALL _name_init
    ADR x9, _entsave_name_free
    ldr x10, [x9]
    ADR x11, _sb_comp_free
    cmp x10, x11
    cset w0, eq
    adr x11, Lcountfree
    str x11, [x9]
    CHECK "names go back to score.s", #0
    ; the names
    ADR x19, Ltagw
    mov x0, x19
    bl _nbtw_init
    OPEN ""
    PUTS "str", "Bob"
    PUTS "uml", "Jürgen 🐷!"
    OPEN "red"
    PUTS "text", "Rex"
    PUTS "color", "red"
    CLOSE
    mov x0, x19
    CSTR x1, "list"
    mov w2, #10
    mov w3, #2
    bl _nbtw_list
    PUTS "text", "one"
    CLOSE
    PUTS "text", "two"
    PUTS "color", "blue"
    CLOSE
    mov x0, x19
    CSTR x1, "num"
    mov x2, #7
    bl _nbtw_int
    CLOSE
    ldp x1, x2, [x19, #NW_BUF]
    ADR x0, Lroot
    bl _nbtr_root
    ; two mobs
    CSTR x0, "minecraft:zombie"
    bl _ent_find
    mov w1, w0
    ADR x0, Llvl
    fmov d0, #20.0
    fmov d1, #5.0
    fmov d2, #20.0
    bl _ent_spawn
    mov x23, x0
    CSTR x0, "minecraft:cow"
    bl _ent_find
    mov w1, w0
    ADR x0, Llvl
    fmov d0, #22.0
    fmov d1, #5.0
    fmov d2, #20.0
    bl _ent_spawn
    mov x24, x0

    ; without a name
    mov x0, x23
    CKCALL _name_get
    cmp x0, #0
    cset w0, eq
    CHECK "no name", #0
    PLAIN x23, 256, ""
    mov x0, x23
    CKCALL _name_shown
    cmp w0, #0
    cset w0, eq
    CHECK "not shown", #0
    mov x0, x23
    ADR x1, Lbuf
    mov x2, #256
    CKCALL _name_display
    CSTR x0, "entity.minecraft.zombie"
    bl _lang_get
    ADR x1, Lbuf
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    CHECK "it is called what its type is", #0
    mov x0, x23
    mov x1, x24
    CKCALL _name_copy
    mov x0, x24
    bl _entsave_name_slot
    cmp x0, #0
    cset w0, eq
    CHECK "a copy of nothing costs nothing", #0

    ; a string, converted once
    SETN x23, "str"
    TEXT x23, "Bob", "Bob"
    mov x0, x23
    CKCALL _name_get
    mov x20, x0
    mov x0, x23
    CKCALL _name_get
    cmp x0, x20
    cset w0, eq
    CHECK "made once", #0
    FREED 0, "nothing given back so far"
    mov x0, x23
    ADR x1, Lbuf
    mov x2, #256
    CKCALL _name_display
    ADR x0, Lbuf
    CSTR x1, "Bob"
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    CHECK "display: its own name first", #0
    ; components
    SETN x23, "red"
    FREED 1, "the old text went back"
    TEXT x23, "§cRex§r", "Rex"
    SETN x23, "list"
    PLAIN x23, 256, "onetwo"
    SETN x23, "num"
    mov x0, x23
    CKCALL _name_get
    cmp x0, #0
    cset w0, eq
    CHECK "a number is no component", #0
    ; cut between two characters: J1 ü2 r1 g1 e1 n1 blank1 pig4 !1 = 13 bytes
    SETN x23, "uml"
    PLAIN x23, 14, "Jürgen 🐷!"
    PLAIN x23, 13, "Jürgen 🐷"
    PLAIN x23, 12, "Jürgen "
    PLAIN x23, 3, "J"
    PLAIN x23, 1, ""

    ; shown
    mov x0, x23
    mov w1, #1
    CKCALL _name_show
    mov x0, x23
    CKCALL _name_shown
    cmp w0, #1
    cset w0, eq
    CHECK "shown", #0
    TEXT x23, "Jürgen 🐷!", "Jürgen 🐷!"
    ADR x9, Lnfreed
    str wzr, [x9]
    mov x0, x23
    mov w1, #5
    CKCALL _name_show
    FREED 0, "shown already: nothing happens"

    ; what it is saved as, and the copy
    SETN x23, "red"
    mov x0, x23
    mov x1, x24
    CKCALL _name_copy
    TEXT x24, "§cRex§r", "Rex"
    mov x0, x24
    CKCALL _name_shown
    cmp w0, #1
    cset w0, eq
    CHECK "the copy is shown too", #0
    ADR x19, Lout
    mov x0, x19
    bl _nbtw_init
    OPEN ""
    mov x0, x19
    CSTR x1, "custom_name"
    mov x2, x24
    CKCALL _name_put
    PUTS "after", "x"
    CLOSE
    ldp x1, x2, [x19, #NW_BUF]
    sub sp, sp, #NV_SIZE*2
    mov x0, sp
    bl _nbtr_root
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "custom_name"
    bl _nbtr_get
    cmp w0, #10
    cset w0, eq
    CHECK "written as the component", #0
    ADR x0, Lnv
    add x1, sp, #NV_SIZE
    CSTR x2, "color"
    bl _nbtr_get
    ADR x0, Lnv
    CSTR x1, "red"
    bl _nbtr_is
    CHECK "with its color", #0
    ADR x0, Lnv
    mov x1, sp
    CSTR x2, "after"
    bl _nbtr_get
    cmp w0, #8
    cset w0, eq
    CHECK "and the writer goes on behind it", #0
    add sp, sp, #NV_SIZE*2

    ; away
    mov x0, x23
    mov w1, #0
    CKCALL _name_show
    mov x0, x23
    mov x1, #0
    CKCALL _name_set
    mov x0, x23
    CKCALL _name_get
    ldr w9, [x23, #EN_FLAGS]
    tst w9, #(3<<16)
    ccmp x0, #0, #0, eq
    cset w0, eq
    CHECK "neither name nor shown", #0
    TEXT x24, "§cRex§r", "Rex"

    ; an item
    CSTR x0, "minecraft:item"
    CSTR x1, "minecraft:name_tag"
    bl _reg_find
    ADR x9, Lsk
    mov w10, #1
    stp w0, w10, [x9]
    mov x0, x24
    ADR x1, Lsk
    CKCALL _name_from_item
    cmp w0, #0
    cset w0, eq
    CHECK "a plain name tag names nobody", #0
    TEXT x24, "§cRex§r", "Rex"
    ADR x19, Lout
    mov x0, x19
    bl _nbtw_free
    mov x0, x19
    bl _nbtw_init
    OPEN ""
    PUTS "minecraft:custom_name", "Tag"
    CLOSE
    ldp x1, x2, [x19, #NW_BUF]
    ADR x0, Lnv
    bl _nbtr_root
    ADR x0, Lsk
    ADR x1, Lnv
    bl _item_comp_set
    mov x0, x24
    ADR x1, Lsk
    CKCALL _name_from_item
    cmp w0, #1
    cset w0, eq
    CHECK "a named one does", #0
    TEXT x24, "Tag", "Tag"
    ; the name of a stack: plain, cut to fit
    ITEMNAME 256, "Tag", 3
    ITEMNAME 3, "Ta", 2
    ADR x9, Lsk
    str wzr, [x9, #SK_COUNT]
    ITEMNAME 256, "", 0
    mov w10, #1
    ADR x9, Lsk
    str w10, [x9, #SK_COUNT]
    mov x0, x19
    bl _nbtw_free
    mov x0, x19
    bl _nbtw_init
    OPEN ""
    OPEN "minecraft:custom_name"
    PUTS "text", "Rex"
    PUTS "color", "red"
    CLOSE
    CLOSE
    ldp x1, x2, [x19, #NW_BUF]
    ADR x0, Lnv
    bl _nbtr_root
    ADR x0, Lsk
    ADR x1, Lnv
    bl _item_comp_set
    ITEMNAME 256, "Rex", 3
    ; gone with the mob
    ADR x9, Lnfreed
    str wzr, [x9]
    ADR x0, Llvl
    bl _ent_clear
    bl _entsave_reset
    FREED 1, "the text goes with the world"
    CSTR x0, "entname"
    bl _t_done
    LEAVE
