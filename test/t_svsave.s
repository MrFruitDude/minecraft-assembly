; The player through save.s with the real _sv_nbt_write and _sv_nbt_read of survive.s as hooks 5 and 6. Links
; every module of the game but main (MODS in the Makefile):
;   ASFLAGS=-Ibuild/gen TN=svsave tools/t.sh <MODS without main>
; Needs build/pack, prints SKIP without it. The world goes to build/t_svsave/world, which is emptied first.
; What must hold: the items come back, a world from before there were items has its hotbar turned into stacks
; (the head of _sv_nbt_read), and that happens once only.
.include "test.inc"
.include "parity.inc"

.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,ld,LD_SIZE,4
.zerofill __DATA,__bss,stone,8,3
.zerofill __DATA,__bss,diamond,8,3
.text

.macro IS v, name, idx=#0
    cmp w0, #\v
    cset x0, eq
    CHECK "\name", \idx
.endm
; w0 = a word of inventory slot \slot, such as SK_ITEM
.macro SLOT slot, what
    ADR x9, _sv_inv
    add x9, x9, #\slot*SK_SIZE
    ldr w0, [x9, #\what]
.endm

; level.dat written from ld, everything emptied as when the game starts again, then read into ld
again:
    ENTER
    ADR x0, ld
    CKCALL _save_level
    IS 0, "saved"
    ADR x0, pl
    ADR x1, _lvl_main
    bl _sv_enter
    SLOT 0, SK_ITEM
    IS 0, "a new world starts empty"
    ADR x0, ld
    mov x1, #LD_SIZE
    bl _bzero
    ADR x0, ld
    CKCALL _save_load_level
    IS 1, "loaded"
    LEAVE

.macro NAMED name, var
    CSTR x0, "minecraft:\name"
    bl _item_find
    ADR x9, \var
    str w0, [x9]
.endm
.macro ITEM_IS slot, var, n, name
    SLOT \slot, SK_ITEM
    ADR x9, \var
    ldr w9, [x9]
    cmp w0, w9
    cset x0, eq
    CHECK "\name", #\slot
    ADR x9, _sv_inv
    ldr w0, [x9, #\slot*SK_SIZE+SK_COUNT]
    IS \n, "\name: count", #\slot
.endm

FN _main
    ENTER
    mov w0, #60
    bl _alarm
    CSTR x0, "build/pack/26.4.1.pack"
    mov w1, #4
    bl _access
    cbz w0, 1f
    CSTR x0, "svsave: SKIP, no build/pack\n"
    bl _printf
    mov w0, #0
    b 9f
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    IS 0, "pack"
    bl _jm_init
    bl _sv_init
    IS 0, "survive"
    bl _book_init                       ; _sv_enter starts the recipe book too
    NAMED stone, stone
    NAMED diamond, diamond
    CSTR x0, "rm -rf build/t_svsave/world"
    bl _system
    CSTR x0, "build/t_svsave/world"
    bl _save_init
    ADR x0, pl
    ADR x1, _lvl_main
    bl _sv_enter

    ; A world from before there were items: no hooks, a hotbar of blocks
    ADR x9, _save_hooks                 ; _sv_init has set them
    stp xzr, xzr, [x9, #5*8]
    CSTR x0, "minecraft:stone"
    bl _st_find
    ADR x9, ld
    strh w0, [x9, #LD_PLAYER+PL_HOTBAR]
    strh w0, [x9, #LD_PLAYER+PL_HOTBAR+16]
    ADR x0, ld
    CKCALL _save_level
    IS 0, "saved without hooks"
    ADR x9, _save_hooks
    ADR x10, _sv_nbt_write
    ADR x11, _sv_nbt_read
    stp x10, x11, [x9, #5*8]
    ADR x0, ld
    mov x1, #LD_SIZE
    bl _bzero
    ADR x0, ld
    CKCALL _save_load_level
    IS 1, "old world loaded"
    ITEM_IS 0, stone, 64, "the old hotbar became a stack"
    ITEM_IS 8, stone, 64, "the old hotbar became a stack"
    SLOT 1, SK_ITEM
    IS 0, "an empty slot stays empty"

    ; Items of this version
    ADR x0, _sv_inv
    ADR x9, diamond
    ldr w1, [x9]
    mov w2, #5
    bl _item_set
    bl again
    ITEM_IS 0, diamond, 5, "the item came back"
    ITEM_IS 8, stone, 64, "the converted stack came back"

    ; Everything thrown away: the blocks in horizon_asm:hotbar must not come back as items
    ADR x0, _sv_inv
    bl _inv_clear
    ADR x9, ld
    ldrh w0, [x9, #LD_PLAYER+PL_HOTBAR]
    cmp w0, #0
    cset x0, ne
    CHECK "the file still has the old hotbar", #0
    bl again
    SLOT 0, SK_ITEM
    IS 0, "an emptied inventory stays empty"
    SLOT 8, SK_ITEM
    IS 0, "an emptied inventory stays empty", #8
    CSTR x0, "svsave"
    bl _t_done
9:  LEAVE
