; The words of the enchanting table's runes: read from the class file in the player's jar and written to build/t_rune/words.txt for
; test/rune_ref.py, with the rows of 1000 seeds; then the reader with every shorter piece of that file and with 20000 damaged ones, each ending at a page
; that cannot be read.
;   TN=rune tools/t.sh screens gui text assets font json pack item menu recipe options nbt rng model gfx ../test/stub_gui
;   python3 -I test/rune_ref.py
.include "test.inc"
.set PG, 16384
.zerofill __DATA,__bss,size,8,3
.zerofill __DATA,__bss,rnd,64,3
.zerofill __DATA,__bss,row,200,3
.zerofill __DATA,__bss,old,PG,3
.text
.p2align 2
FN _main
    ENTER
    bl _assets_open
    cbz w0, 1f
    CSTR x0, "SKIP: no Minecraft install"
    bl _puts
    b 99f
1:  CSTR x0, "build/t_rune/words.txt"
    CSTR x1, "w"
    bl _fopen
    mov x20, x0
    mov w19, #0
2:  mov w0, w19
    bl _ui_rune
    mov x1, x20
    bl _fputs
    mov w0, #10
    mov x1, x20
    bl _fputc
    add w19, w19, #1
    cmp w19, #62
    b.lo 2b
    mov x0, x20
    bl _fclose
    ; three rows each for 1000 seeds, a table's seed goes in as a signed number
    CSTR x0, "build/t_rune/rows.txt"
    CSTR x1, "w"
    bl _fopen
    mov x20, x0
    mov w19, #-500
21: ADR x0, rnd
    sxtw x1, w19
    bl _lr_seed
    mov w22, #3
22: ADR x0, rnd
    ADR x1, row
    CKCALL _ui_rune_line
    ADR x0, row
    mov x1, x20
    bl _fputs
    mov w0, #10
    mov x1, x20
    bl _fputc
    subs w22, w22, #1
    b.ne 22b
    add w19, w19, #1
    cmp w19, #500
    b.lt 21b
    mov x0, x20
    bl _fclose
    CSTR x0, "net/minecraft/client/gui/screens/inventory/EnchantmentNames.class"
    ADR x1, size
    bl _assets_read_jar
    mov x19, x0
    cmp x0, #0
    cset w0, ne
    CHECK "the class is there", xzr
    cbz x19, 99f
    ADR x9, size
    ldr x20, [x9]
    mov x9, #PG
    cmp x20, x9
    cset w0, ls
    CHECK "and fits a page", xzr
    ; two pages, the second closed
    mov x0, #0
    mov x1, #2*PG
    mov w2, #3
    mov w3, #0x1002                 ; MAP_ANON | MAP_PRIVATE, sys/mman.h
    mov w4, #-1
    mov x5, #0
    bl _mmap
    add x21, x0, #PG
    mov x0, x21
    mov x1, #PG
    mov w2, #0
    bl _mprotect
    cmp w0, #0
    cset w0, eq
    CHECK "the page behind is closed", xzr
    sub x0, x21, x20
    mov x1, x19
    mov x2, x20
    bl _memcpy
    sub x0, x21, x20
    mov x1, x20
    bl _ui_rune_read
    CHECK "the whole file reads", xzr
    mov x22, #0                     ; how much of it
    mov w23, #0                     ; how many were taken
3:  sub x0, x21, x22
    mov x1, x19
    mov x2, x22
    bl _memcpy
    sub x0, x21, x22
    mov x1, x22
    bl _ui_rune_read
    add w23, w23, w0
    add x22, x22, #1
    cmp x22, x20
    b.lo 3b
    cmp x22, x20
    cset w0, eq
    CHECK "every shorter piece ends well", xzr
    mov w0, #1234
    bl _srandom
    MOV32 w24, 20000
4:  sub x0, x21, x20
    mov x1, x19
    mov x2, x20
    bl _memcpy
    bl _random
    and w25, w0, #7
    add w25, w25, #1
5:  bl _random
    udiv x9, x0, x20
    msub x26, x9, x20, x0
    bl _random
    sub x9, x21, x20
    strb w0, [x9, x26]
    subs w25, w25, #1
    b.ne 5b
    sub x0, x21, x20
    mov x1, x20
    bl _ui_rune_read
    subs w24, w24, #1
    b.ne 4b
    mov w0, #1
    CHECK "damaged ones too", xzr
99: CSTR x0, "rune"
    bl _t_done
    LEAVE
