; Entities of two dimensions in one queue (entsave.s): the same chunk in both, records and files that wait, a batch written while a third
; dimension is in place, and one level closed while the disk refuses what another still has to write. With every module but main:
;   sh test/lvljobs.sh OBJECTS       the folder with the .o files of a test build. Writes to build/t_lvljobs/w. Without build/pack: SKIP
.include "test.inc"
.include "parity.inc"
.zerofill __DATA,__bss,len,8,3
.zerofill __DATA,__bss,pig,4,2
.text
.macro IS v, name, idx=#0
    cmp w0, #\v
    cset x0, eq
    CHECK "\name", \idx
.endm
.macro PLACE d                              ; which level is in place; what _dim_enter will do besides is not needed here
    ADR x9, _dim_place
    mov w10, #\d
    str w10, [x9]
.endm

; put(w0 region x, x1 cstr): a side file of the level in place
put:
    ENTER
    mov w19, w0
    mov x20, x1
    mov x0, x1
    bl _strdup
    mov x21, x0
    mov x0, x20
    bl _strlen
    mov x4, x0
    mov x3, x21
    ADR x0, _lvl_main
    mov w1, w19
    mov w2, #0
    CKCALL _entsave_put_side
    IS 0, "a file is queued", x19
    LEAVE
; has(w0 region x, x1 cstr or 0) -> w0 1 when that is what the file of the level in place holds
has:
    ENTER
    mov x20, x1
    mov w1, w0
    ADR x0, _lvl_main
    mov w2, #0
    ADR x3, len
    CKCALL _entsave_get_side
    mov x21, x0
    cbz x20, 1f
    mov w19, #0
    cbz x21, 2f
    mov x0, x20
    bl _strlen
    ADR x9, len
    ldr x9, [x9]
    cmp x0, x9
    b.ne 2f
    mov x2, x0
    mov x0, x21
    mov x1, x20
    bl _memcmp
    cmp w0, #0
    cset w19, eq
    b 2f
1:  ADR x9, len
    ldr x9, [x9]
    orr x9, x9, x21
    cmp x9, #0
    cset w19, eq
2:  mov x0, x21
    bl _free
    mov w0, w19
    LEAVE
.macro HAS rx, text, name
    mov w0, #\rx
    CSTR x1, "\text"
    bl has
    IS 1, "\name", #\rx
.endm
.macro NONE rx, name
    mov w0, #\rx
    mov x1, #0
    bl has
    IS 1, "\name", #\rx
.endm
load:                                       ; -> w0 how many come with chunk 0, 0 of the level in place
    ENTER
    ADR x0, _lvl_main
    mov w1, #0
    mov w2, #0
    CKCALL _entsave_load
    LEAVE
unload:
    ENTER
    ADR x0, _lvl_main
    mov w1, #0
    mov w2, #0
    CKCALL _entsave_unload
    IS 0, "a chunk goes"
    LEAVE

FN _main
    ENTER
    mov w0, #60
    bl _alarm
    CSTR x0, "build/pack/26.4.1.pack"
    mov w1, #4
    bl _access
    cbz w0, 1f
    CSTR x0, "lvljobs: SKIP, no build/pack\n"
    bl _printf
    mov w0, #0
    b 9f
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    IS 0, "pack"
    bl _jm_init
    bl _dm_init
    bl _sv_init
    IS 0, "survive"
    bl _al_init
    IS 0, "alive"
    CSTR x0, "minecraft:pig"
    bl _ent_find
    ADR x9, pig
    str w0, [x9]
    CSTR x0, "chmod -R u+w build/t_lvljobs/w 2>/dev/null; rm -rf build/t_lvljobs/w"
    bl _system
    CSTR x0, "build/t_lvljobs/w"
    bl _save_init
    IS 0, "the world opens"
    mov w19, #2
2:  mov w0, w19                             ; ends with the overworld in place
    bl _save_dim
    IS 0, "its folder", x19
    ADR x0, _lvl_main
    CKCALL _entsave_open
    IS 0, "opened beside the others", x19
    subs w19, w19, #1
    b.pl 2b

    ; The same chunk in two dimensions, one record waiting
    bl load
    IS 0, "nobody yet"
    ADR x0, _lvl_main
    ADR x9, pig
    ldr w1, [x9]
    fmov d0, #6.5
    mov x9, #80
    scvtf d1, x9
    fmov d2, #6.5
    bl _ent_spawn
    cmp x0, #0
    cset x0, ne
    CHECK "a pig", #0
    bl unload                               ; its record waits in the queue now
    PLACE 1
    bl load
    IS 0, "not in the Nether, while it waits"
    bl unload
    PLACE 0
    bl load
    IS 1, "but at home"
    bl unload
    PLACE 1
    CKCALL _entsave_flush
    IS 0, "written from the Nether"
    bl load
    IS 0, "not in the Nether, from the disk"
    bl unload
    PLACE 0
    bl load
    IS 1, "at home, from the disk"
    bl unload

    ; Files of the same name, in one batch, written while a third dimension is in place
    mov w0, #1
    CSTR x1, "overworld one"
    bl put
    PLACE 1
    mov w0, #1
    CSTR x1, "nether one"
    bl put
    mov w0, #2
    CSTR x1, "nether two"
    bl put
    PLACE 0
    mov w0, #3
    CSTR x1, "overworld three"
    bl put
    CKCALL _entsave_flush                   ; one batch for all
    IS 0, "the batch of both"
    CSTR x0, "test $(ls build/t_lvljobs/w/dimensions/minecraft/overworld/asm_chunks | wc -l) = 2"
    bl _system
    IS 0, "both of its files are on the disk"
    CSTR x0, "test $(ls build/t_lvljobs/w/dimensions/minecraft/the_nether/asm_chunks | wc -l) = 2"
    bl _system
    IS 0, "and the Nether's with them"
    CSTR x0, "test ! -e build/t_lvljobs/w/data/horizon_asm_journal.bin"
    bl _system
    IS 0, "no journal is left"
    PLACE 1
    CKCALL _entsave_seal
    PLACE 2
    CKCALL _entsave_write
    IS 0, "written from the End"
    NONE 1, "nothing in the End"
    NONE 2, "nothing in the End"
    NONE 3, "nothing in the End"
    PLACE 0
    HAS 1, "overworld one", "the overworld's"
    NONE 2, "not the overworld's"
    HAS 3, "overworld three", "the overworld's"
    PLACE 1
    HAS 1, "nether one", "the Nether's"
    HAS 2, "nether two", "the Nether's"
    NONE 3, "not the Nether's"

    ; The overworld's folder refuses; the Nether closes meanwhile
    PLACE 0
    mov w0, #4
    CSTR x1, "overworld four"
    bl put
    CKCALL _entsave_seal
    CSTR x0, "chmod a-w build/t_lvljobs/w/dimensions/minecraft/overworld/asm_chunks"
    bl _system
    PLACE 1
    mov w0, #4
    CSTR x1, "nether four"
    bl put
    CKCALL _entsave_reset
    IS -1, "the Nether closes, and says that something is not written"
    ADR x0, _lvl_main
    mov w1, #0
    mov w2, #0
    ADR x3, len
    CKCALL _entsave_get_side
    cmp x0, #0
    cset x0, eq
    CHECK "it is closed", #0
    PLACE 0
    NONE 4, "refused so far"
    CSTR x0, "chmod u+w build/t_lvljobs/w/dimensions/minecraft/overworld/asm_chunks"
    bl _system
    CKCALL _entsave_flush
    IS 0, "now it goes"
    HAS 4, "overworld four", "what waited for the overworld is not lost"

    ; The same with one batch of both: the Nether's part stays with it when the Nether closes, as the world's journal may have it already
    PLACE 1
    ADR x0, _lvl_main
    CKCALL _entsave_open
    IS 0, "the Nether opens again"
    mov w0, #5
    CSTR x1, "nether five"
    bl put
    PLACE 0
    mov w0, #5
    CSTR x1, "overworld five"
    bl put
    CKCALL _entsave_seal
    CSTR x0, "chmod a-w build/t_lvljobs/w/dimensions/minecraft/overworld/asm_chunks"
    bl _system
    PLACE 1
    CKCALL _entsave_reset
    IS -1, "the Nether closes, and it is not written"
    CSTR x0, "chmod u+w build/t_lvljobs/w/dimensions/minecraft/overworld/asm_chunks"
    bl _system
    PLACE 0
    CKCALL _entsave_write
    IS 0, "now it is"
    HAS 5, "overworld five", "the overworld's part"
    CSTR x0, "grep -q 'nether five' build/t_lvljobs/w/dimensions/minecraft/the_nether/asm_chunks/c.5.*"
    bl _system
    IS 0, "and the one of the Nether, which is closed"
    CSTR x0, "test ! -e build/t_lvljobs/w/data/horizon_asm_journal.bin"
    bl _system
    IS 0, "and the journal is gone"
    CKCALL _entsave_reset
    IS 0, "the overworld closes"
    PLACE 2
    CKCALL _entsave_reset
    IS 0, "and the End"
    CSTR x0, "lvljobs"
    bl _t_done
9:  LEAVE
