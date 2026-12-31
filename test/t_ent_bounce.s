; Mobs and items on slime, beds and shelf mushrooms: the speed they leave with, bit for bit against test/fixtures/ent_bounce.bin
; (test/ent_bounce_oracle.rs, Horizon's own functions), and what a fall of ten blocks costs a cow. Needs the pack's row mcasm/bounce.
;   TN=ent_bounce tools/t.sh itement entity ../test/stub_piston player blocks jmath rng nbt ../test/stub_level ../test/stub_world \
;     pack ../test/stub_inv
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.include "test.inc"
DCONSTS

.section __DATA,__const
.p2align 3
Lkinds:   .quad K0, K1, K2, K3
Lleft:    .long 10, 8, 8, 3                ; a cow's health after ten blocks: block_landing.rs, damage is the fall less 3
.section __TEXT,__cstring,cstring_literals
K0: .asciz "minecraft:slime_block"
K1: .asciz "minecraft:red_bed[facing=north,occupied=false,part=foot]"
K2: .asciz "minecraft:shelf_mushroom[age=1,facing=south]"
K3: .asciz "minecraft:stone"
.zerofill __DATA,__bss,Lstack,SK_SIZE,4

.text
; Lplace(w0 kind): an empty level with that block at 0 0 0
Lplace:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    ADR x0, _stub_level
    CKCALL _ent_clear
    bl _stub_reset
    ldr w0, [sp, #16]
    ADR x9, Lkinds
    ldr x0, [x9, w0, uxtw #3]
    bl _st_find
    mov w4, w0
    ADR x0, _stub_level
    mov w1, #0
    mov w2, #0
    mov w3, #0
    mov w5, #0
    bl _lvl_set
    ldp x29, x30, [sp], #32
    ret
; Lcow(d0 y) -> x19
Lcow:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str d0, [sp, #16]
    CSTR x0, "minecraft:cow"
    bl _ent_find
    mov w1, w0
    ADR x0, _stub_level
    fmov d0, #0.5
    ldr d1, [sp, #16]
    fmov d2, d0
    CKCALL _ent_spawn
    mov x19, x0
    ldp x29, x30, [sp], #32
    ret

FN _main
    ENTER 32
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    cbz w0, 1f
    CSTR x0, "SKIP no pack\n"
    bl _printf
    b 9f
1:  bl _jm_init
    CKCALL _itement_init
    CSTR x0, "mcasm/bounce"
    mov x1, #0
    bl _json_file
    cbnz x0, 1f
    CSTR x0, "SKIP the pack has no mcasm/bounce\n"
    bl _printf
    b 9f
1:  CSTR x0, "test/fixtures/ent_bounce.bin"
    mov x1, #0
    bl _rt_read_file
    cbnz x0, 1f
    CSTR x0, "SKIP ent_bounce.bin\n"
    bl _printf
    b 9f
1:  ldr w22, [x0]
    add x21, x0, #8
    mov w23, #0                     ; row
2:  ldr w0, [x21]
    bl Lplace
    fmov d0, #2.0                   ; where the top is: a cow comes down on it
    bl Lcow
    fmov d0, #-3.0
    str d0, [x19, #EN_VEL+8]
    mov x0, x19
    CKCALL _ent_move
    ldr d9, [x19, #EN_POS+8]
    ldr w0, [x21]
    bl Lplace
    ldr d0, [x21, #8]
    fadd d10, d9, d0                ; the feet
    fmov d0, d10
    bl Lcow
    ldr d0, [x21, #16]
    stp xzr, xzr, [x19, #EN_VEL]
    str d0, [x19, #EN_VEL+8]
    str xzr, [x19, #EN_VEL+16]
    mov x0, x19
    CKCALL _ent_move
    ldr d0, [x19, #EN_VEL+8]
    ldr d1, [x21, #24]
    fcmp d0, d1
    cset w0, eq
    CHECK "a mob, row", x23
    ldr w0, [x21]
    bl Lplace
    CSTR x0, "minecraft:stone"
    bl _item_find
    ADR x1, Lstack
    mov w10, #1
    stp w0, w10, [x1]
    ADR x0, _stub_level
    fmov d0, #0.5
    fmov d1, d10
    fmov d2, d0
    CKCALL _ent_drop
    mov x19, x0
    ldr d0, [x21, #16]
    stp xzr, xzr, [x19, #EN_VEL]
    str d0, [x19, #EN_VEL+8]
    str xzr, [x19, #EN_VEL+16]
    str d10, [x19, #EN_POS+8]
    ADR x0, _stub_level
    CKCALL _ent_tick_all
    ldr d0, [x19, #EN_VEL+8]
    ldr d1, [x21, #32]
    fcmp d0, d1
    cset w0, eq
    CHECK "an item, row", x23
    add x21, x21, #40
    add w23, w23, #1
    cmp w23, w22
    b.ne 2b
    ; ten blocks down
    mov w23, #0
3:  mov w0, w23
    bl Lplace
    fmov d0, #1.0
    bl Lcow
    fmov d0, #9.0
    str d0, [x19, #EN_FALL]
    fmov d0, #-1.0
    str d0, [x19, #EN_VEL+8]
    fmov d0, #2.0
    str d0, [x19, #EN_POS+8]
    mov x0, x19
    CKCALL _ent_move                ; one block down, which only touches slime and stone
    fmov d0, #-1.0
    str d0, [x19, #EN_VEL+8]
    mov x0, x19
    CKCALL _ent_move                ; and here it lands
    ldr s0, [x19, #EN_HEALTH]
    ADR x9, Lleft
    ldr w9, [x9, w23, uxtw #2]
    scvtf s1, w9
    fcmp s0, s1
    cset w0, eq
    CHECK "ten blocks onto kind", x23
    add w23, w23, #1
    cmp w23, #4
    b.ne 3b
9:  CSTR x0, "ent_bounce"
    bl _t_done
    LEAVE
