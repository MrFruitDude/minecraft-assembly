; mobench.s: what the enchantment providers put on mobs' items, against a reference that reads the player's jar.
;   tools/t.sh mobench loot work recipe menu item rng nbt json pack ../test/stub_level ../test/stub_beacon
; test/t_mobench_ref.py writes 1152 cases (item, seed, special multiplier, provider) with the enchantments, their levels
; and the state the random is left in. SKIP without the jar or build/pack. That mobs ask for it at the right moment is
; checked in test/t_hostile.s with REAL_ENCH, against Horizon's recorded spawns.
.include "test.inc"
.include "parity.inc"
.set RC_SIZE, 96
.set RC_COUNT, 16*60 + 6*16*2
.zerofill __DATA,__bss,recs,RC_SIZE*(RC_COUNT+1),4
.zerofill __DATA,__bss,sk,SK_SIZE,4
.zerofill __DATA,__bss,rand,LR_SIZE,4
.zerofill __DATA,__bss,menus,256,3
.data
.p2align 3
.globl _hostile_enchant
_hostile_enchant: .quad 0
.text
; What work.s wants for its stations and enchanting never asks for
.globl _be_brew_accepts_fn, _be_brew_fn
.zerofill __DATA,__bss,_be_brew_accepts_fn,8,3
.zerofill __DATA,__bss,_be_brew_fn,8,3
.irp n, _be_drop, _lvl_be_changed, _lvl_chunk, _vit_random, _vit_xp_levels, _vit_xpseed, _xp_spawn, _vit_effect_add
.globl \n
\n:
.endr
    brk #1

FN _main
    ENTER 176
    ; [sp] NV, [sp,#48] NI, [sp,#80] NV, [sp,#128] wrong enchantments, states; [sp,#136] enchanted, unenchanted
    stp xzr, xzr, [sp, #128]
    CSTR x0, "mkdir -p build/t_mobench; test -f build/pack/26.4.1.pack && python3 -I test/t_mobench_ref.py build/t_mobench/ref.bin"
    bl _system
    cbz w0, 1f
    CSTR x0, "SKIP mobench: needs build/pack and the player's jar"
    bl _puts
    b 99f
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    bl _recipe_init
    CKCALL _loot_init
    mov x0, #0
    ADR x1, menus
    bl _work_init
    CKCALL _mobench_init
    cmp w0, #0
    cset w0, eq
    CHECK "init", x0
    ADR x9, _hostile_enchant
    ldr x9, [x9]
    ADR x10, _mobench
    cmp x9, x10
    cset w0, eq
    CHECK "hostile.s has it", xzr
    CSTR x0, "build/t_mobench/ref.bin"
    CSTR x1, "rb"
    bl _fopen
    mov x20, x0
    ADR x0, recs
    mov x1, #RC_SIZE
    mov x2, #RC_COUNT+1
    mov x3, x20
    bl _fread
    mov x21, x0
    mov x0, x20
    bl _fclose
    cmp x21, #RC_COUNT
    cset w0, eq
    CHECK "cases", x21
    ADR x19, recs
    mov w20, #0

2:  ADR x0, sk
    ldr w1, [x19, #4]
    mov w2, #1
    bl _item_set
    ADR x0, rand
    ldr w1, [x19]
    bl _lr_seed
    ADR x0, sk
    ADR x1, rand
    ldr s0, [x19, #8]
    ldr w2, [x19, #12]
    CKCALL _mobench
    ADR x9, rand
    ldr x9, [x9, #LR_STATE]
    ldr x10, [x19, #88]
    cmp x9, x10
    cset w0, eq
    CHECK "the random's state", x20
    ; every one that belongs there, at its level
    ldr w22, [x19, #16]
    add x23, x19, #24
    cmp w22, #0
    add x9, sp, #136
    add x10, sp, #140
    csel x9, x9, x10, ne
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
3:  cbz w22, 4f
    mov w0, #SEC_ENCHANTS
    mov x1, #0
    bl _pack_sec
    ldr w9, [x23]
    ldr w0, [x0, w9, uxtw #2]
    bl _pack_str
    mov x1, x0
    ADR x0, sk
    bl _item_ench_level
    ldr w9, [x23, #4]
    cmp w0, w9
    cset w0, eq
    CHECK "an enchantment's level", x20
    add x23, x23, #8
    sub w22, w22, #1
    b 3b
    ; and no other
4:  mov w22, #0
    ADR x0, sk
    CSTR x1, "minecraft:enchantments"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #10                     ; a compound
    b.ne 6f
    add x0, sp, #48
    mov x1, sp
    bl _nbtr_iter
5:  add x0, sp, #48
    add x1, sp, #80
    bl _nbtr_next
    cbz w0, 6f
    add w22, w22, #1
    b 5b
6:  ldr w9, [x19, #16]
    cmp w22, w9
    cset w0, eq
    CHECK "how many", x20
    add x19, x19, #RC_SIZE
    add w20, w20, #1
    cmp w20, #RC_COUNT
    b.ne 2b
    ldp w9, w10, [sp, #136]
    stp x9, x10, [sp, #-16]!
    CSTR x0, "  %d items enchanted, %d left plain\n"
    bl _printf
    add sp, sp, #16
99: CSTR x0, "mobench"
    bl _t_done
    LEAVE
