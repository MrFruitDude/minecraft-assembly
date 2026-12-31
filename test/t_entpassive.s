; The animals of passive.s, saved and loaded by entsave.s, with the real entities, goals and data pack:
;   R=-Wa,-defsym; ASFLAGS="$R,REAL_ENTITY=1 $R,REAL_AI=1" TN=entpassive tools/t.sh entsave passive entity \
;     itement item loot player blocks aicore path ray nbt rng jmath json pack ../test/stub_passive
; 14 species, 6 of each as finalizeSpawn makes them and then changed (young, in love, tame, sheared, ...),
; through three generations of files. What a file must bring back is the list in entity_nbt.rs, by field.
.set PASSIVE_DEFS_ONLY, 1
.include "test.inc"
.include "parity.inc"
.include "../passive.s"
.include "../../test/save_path.inc"

.set EACH, 6
.set KINDS, 14
.set ALL, EACH*KINDS
.set E_STRIDE, EN_SIZE              ; the part of the record compared here

.data
.p2align 3
Llvl:                               ; LVL
    .long -64, 384, 0, 1
    .long 1, 2
    .quad 0, 0
    .long 0, 0
    .quad 5000, 0
    .quad 0x5DEECE66D^42, 0, 0, 0
    .quad 0, 0
    .space LVL_SIZE-112
Lwanted: .quad 0
Lgot: .quad 0
Lgroup: .space 32
Lnames: .quad Ln0, Ln1, Ln2, Ln3, Ln4, Ln5, Ln6, Ln7, Ln8, Ln9, Ln10, Ln11, Ln12, Ln13
; offset, bytes: every animal
Lf_all:
    .long EN_TYPE, 4, EN_POS, 24, EN_UUID, 16, EN_FLAGS, 4, EN_HEALTH, 4, EN_MAXHP, 4, EN_WIDTH, 4, EN_HEIGHT, 4
    .long P_SPEC, 5, P_BITS, 4, P_AGE, 4, P_LOVE, 4, P_FORCED, 4, P_ANGER, 4, P_OWNER, 16, P_CAUSE, 16
    .long P_FOLLOW, 8, 0, 0
; and by species
Lf_none: .long 0, 0
Lf_egg: .long U_EGG, 4, 0, 0
Lf_rabbit: .long U_CARROT, 4, 0, 0
Lf_bat: .long U_HANGS, 4, 0, 0
Lf_horse: .long U_TEMPER, 4, U_SPEED, 8, U_JUMP, 8, 0, 0
.p2align 3
Lfields: .quad Lf_none, Lf_none, Lf_none, Lf_egg, Lf_none, Lf_none, Lf_rabbit, Lf_none, Lf_none, Lf_none, Lf_bat
    .quad Lf_horse, Lf_none, Lf_none
.section __TEXT,__cstring,cstring_literals
Ln0: .asciz "minecraft:pig"
Ln1: .asciz "minecraft:cow"
Ln2: .asciz "minecraft:sheep"
Ln3: .asciz "minecraft:chicken"
Ln4: .asciz "minecraft:wolf"
Ln5: .asciz "minecraft:cat"
Ln6: .asciz "minecraft:rabbit"
Ln7: .asciz "minecraft:squid"
Ln8: .asciz "minecraft:cod"
Ln9: .asciz "minecraft:salmon"
Ln10: .asciz "minecraft:bat"
Ln11: .asciz "minecraft:horse"
Ln12: .asciz "minecraft:villager"
Ln13: .asciz "minecraft:iron_golem"
.zerofill __DATA,__bss,Lranges,8*ALL,4
.zerofill __DATA,__bss,Lsnap,E_STRIDE*ALL,4
.text

; world.s has the same _lvl_get as test/stub_level.s, so what player.s and ray.s ask of it stands here.
; Nothing moves in this test.
FN _world_get_block
    mov w0, #0
    ret
FN _world_get_chunk
    mov x0, #0
    ret
.data
.p2align 3
.globl _lvl_main
_lvl_main: .space LVL_SIZE
.text

; bits(\v): sets PB_ bits of x19
.macro BITS v
    ldr w9, [x19, #P_BITS]
    MOV32 w10, (\v)
    orr w9, w9, w10
    str w9, [x19, #P_BITS]
.endm

FN _main
    ENTER 16
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP entpassive: no build/pack/26.4.1.pack"
    bl _puts
    mov w0, #0
    LEAVE
1:                                  ; (projectile.s is a stand-in here: only the squid turns with it)
    bl _ent_init
    bl _itement_init
    bl _ai_init
    bl _passive_init
    CKCALL _entsave_init
    CSTR x0, "pig cow sheep chicken wolf cat rabbit squid cod salmon bat horse villager iron_golem"
    GOT x1, _passive_nbt_read
    GOT x2, _passive_nbt_write
    mov w3, #2
    CKCALL _entsave_register_named
    cmp w0, #KINDS
    cset w0, eq
    CHECK "14 names", #0
    ADR x9, _entsave_follow_fn
    GOT x10, _nav_visits
    str x10, [x9]
    CSTR x0, "build/t_entpassive/world/entities/r.-1.0.mca"
    bl _unlink
    bl Lopen
    bl Lt_make
    mov w19, #0                     ; generation
2:  ADR x0, Llvl
    CKCALL _entsave_save_all
    ADR x0, Llvl
    bl _ent_clear
    CKCALL _entsave_reset
    cmp w0, #0
    cset w0, eq
    CHECK "all written, generation", x19
    bl Lopen
    cmp w19, #2
    b.ne 3f
    bl Lt_account
3:  ADR x0, Llvl
    mov w1, #-2
    mov w2, #1
    CKCALL _entsave_load
    cmp w0, #ALL
    cset w0, eq
    CHECK "84 animals are back, generation", x19
    bl Lt_compare
    add w19, w19, #1
    cmp w19, #3
    b.lo 2b
    CSTR x0, "entpassive"
    bl _t_done
    LEAVE

Lopen:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    CSTR x1, "build/t_entpassive/world"
    ADR x9, Lsp_root
    str x1, [x9]
    ADR x0, Llvl
    CKCALL _entsave_open
    cmp w0, #0
    cset w0, eq
    CHECK "folder", #0
    ldp x29, x30, [sp], #16
    ret

; account: before the last load the player signs in. The two tame wolves and two tame cats were the offline UUID's and
; are now the account's; nothing else of any animal changes.
.data
.p2align 3
Lids: .byte 0xa1,0xa2,0xa3,0xa4,0xa5,0xa6,0xa7,0xa8,0xb1,0xb2,0xb3,0xb4,0xb5,0xb6,0xb7,0xb8
    .byte 0x11,0x22,0x33,0x44,0x55,0x66,0x77,0x88,0x99,0xaa,0xbb,0xcc,0xdd,0xee,0xff,0x00
.text
Lt_account:
    ENTER
    ADR x0, Lids
    CKCALL _entsave_player
    MOV64 x9, 0x1122334455667788
    MOV64 x10, 0xa1a2a3a4a5a6a7a8
    MOV64 x11, 0xb1b2b3b4b5b6b7b8
    ADR x12, Lsnap
    mov w13, #ALL
    mov w14, #0
1:  ldr x15, [x12, #P_OWNER]
    cmp x15, x9
    b.ne 2f
    str x10, [x12, #P_OWNER]
    str x11, [x12, #P_OWNER+8]
    add w14, w14, #1
2:  add x12, x12, #E_STRIDE
    subs w13, w13, #1
    b.ne 1b
    cmp w14, #4
    cset w0, eq
    CHECK "four pets", x14
    LEAVE

; make: six of each. 0 as spawned; 1 young; 2 with a breeding pause, in love, age locked; 3 and 4 tame,
; sheared, built, from a bucket, bred...; 5 hurt, and the killer rabbit
Lt_make:
    ENTER 16
    mov w20, #0                     ; species
Lmk_kind:
    mov w21, #0                     ; which of them
    ADR x9, Lgroup
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
Lmk_one:
    ADR x9, Lnames
    ldr x0, [x9, w20, uxtw #3]
    bl _ent_find
    mov w1, w0
    ADR x0, Llvl
    fmov d0, #-20.0
    scvtf d1, w20
    fmov d2, #20.0
    bl _ent_spawn
    mov x19, x0
    ADR x1, Llvl
    mov w2, #0
    ADR x3, Lgroup
    CKCALL _passive_finalize_g
    ADR x9, Lspec_flags
    ldrb w22, [x9, w20, uxtw]
    cbz w21, 9f
    cmp w21, #5
    b.eq 5f
    cmp w21, #2
    b.hi 4f
    tbz w22, #0, 9f
    mov w1, #-1234
    mov w9, #600
    cmp w21, #1
    csel w1, w1, w9, eq
    mov x0, x19
    bl _passive_set_age
    cmp w21, #1
    b.eq 9f
    mov w9, #77
    str w9, [x19, #P_FORCED]
    BITS PB_LOCKED
    tbz w22, #1, 9f
    mov w9, #55
    str w9, [x19, #P_LOVE]
    BITS PB_CAUSE
    MOV64 x9, 0x0123456789abcdef
    MOV64 x10, 0x8877665544332211
    str x9, [x19, #P_CAUSE]
    str x10, [x19, #P_CAUSE+8]
    b 9f
4:  tbz w22, #2, 6f                 ; wolf, cat
    BITS PB_OWNED
    MOV64 x9, 0x1122334455667788
    MOV64 x10, 0x99aabbccddeeff00
    str x9, [x19, #P_OWNER]
    str x10, [x19, #P_OWNER+8]
    mov x0, x19
    mov w1, #1
    bl _passive_set_tame
    mov w9, #5
    strb w9, [x19, #P_COLOR]
    cmp w21, #4
    b.ne 9f
    BITS PB_SIT|PB_SITPOSE
    b 9f
6:  cmp w20, #SP_SHEEP
    b.ne 1f
    mov w9, #12
    strb w9, [x19, #P_COLOR]
    BITS PB_SHEARED
1:  cmp w20, #SP_CHICKEN
    b.ne 1f
    mov w9, #321
    str w9, [x19, #U_EGG]
1:  cmp w20, #SP_COD
    b.eq 3f
    cmp w20, #SP_SALMON
    b.ne 1f
3:  BITS PB_BUCKET
1:  cmp w20, #SP_BAT
    b.ne 1f
    mov w9, #1
    str w9, [x19, #U_HANGS]
1:  cmp w20, #SP_RABBIT
    b.ne 1f
    mov w9, #9
    str w9, [x19, #U_CARROT]
1:  cmp w20, #SP_HORSE
    b.ne 1f
    mov w9, #33
    str w9, [x19, #U_TEMPER]
    BITS PB_TAME|PB_BRED
1:  cmp w20, #SP_GOLEM
    b.ne 9f
    BITS PB_BUILT
    b 9f
5:  ldr s0, [x19, #EN_HEALTH]
    fmov s1, #0.5
    fsub s0, s0, s1
    str s0, [x19, #EN_HEALTH]
    cmp w20, #SP_WOLF
    b.ne 1f
    mov w9, #300
    str w9, [x19, #P_ANGER]
1:  cmp w20, #SP_RABBIT
    b.ne 9f
    mov x0, x19
    mov w1, #EVIL
    bl _passive_rabbit_kind
9:  mov w9, #EACH
    madd w9, w20, w9, w21
    mov w10, #E_STRIDE
    ADR x0, Lsnap
    umaddl x0, w9, w10, x0
    mov x1, x19
    mov x2, #E_STRIDE
    bl _memcpy
    mov w9, #EACH                   ; and how far its goals look
    madd w9, w20, w9, w21
    ldr x10, [x19, #EN_AI]
    movi d0, #0
    cbz x10, 1f
    ldr d0, [x10, #AI_FOLLOW]
1:  ADR x10, Lranges
    str d0, [x10, w9, uxtw #3]
    add w21, w21, #1
    cmp w21, #EACH
    b.lo Lmk_one
    add w20, w20, #1
    cmp w20, #KINDS
    b.lo Lmk_kind
    LEAVE
.section __TEXT,__const
; 1 grows up, 2 breeds, 4 has an owner (the species of farm.rs, tame.rs, rabbit.rs, equine.rs; a squid's
; young exist too, but not here)
Lspec_flags: .byte 3, 3, 3, 3, 7, 7, 3, 0, 0, 0, 0, 3, 1, 0
.text
.p2align 2

; compare: each animal's fields with the copy made before the first save
Lt_compare:
    ENTER
    mov w19, #0
Lcm_one:
    ADR x20, Lsnap
    mov w10, #E_STRIDE
    umaddl x20, w19, w10, x20
    ADR x9, Lwanted
    ldr x10, [x20, #EN_UUID]
    stp x10, xzr, [x9]
    ADR x0, Llvl
    adr x1, 8f
    mov x2, #0
    bl _ent_each
    ADR x9, Lgot
    ldr x21, [x9]
    cmp x21, #0
    cset w0, ne
    CHECK "the animal is there", x19
    cbz x21, 7f
    ADR x22, Lf_all
    mov w23, #2
2:  ldp w24, w25, [x22], #8
    cbz w25, 5f
    add x0, x20, x24
    add x1, x21, x24
    mov x2, x25
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    mov w26, w0
    mov w9, #1000
    madd w27, w19, w9, w24
    CHECK "animal * 1000 + offset of a field that differs", x27
    cbnz w26, 2b
    ldr w9, [x20, x24]
    ldr w10, [x21, x24]
    stp x9, x10, [sp, #-16]!
    CSTR x0, "    was %x, is %x\n"
    bl _printf
    add sp, sp, #16
    b 2b
5:  subs w23, w23, #1
    b.eq 7f
    mov w9, #EACH
    udiv w9, w19, w9
    ADR x10, Lfields
    ldr x22, [x10, w9, uxtw #3]
    b 2b
7:  cbz x21, 1f
    ldr x10, [x21, #EN_AI]
    movi d0, #0
    cbz x10, 1f
    ldr d0, [x10, #AI_FOLLOW]
1:  ADR x10, Lranges
    ldr d1, [x10, w19, uxtw #3]
    fsub d0, d0, d1                 ; the same up to the rounding of the last bit
    fabs d0, d0
    MOV64 x9, 0x3d10000000000000    ; 2^-46
    fmov d1, x9
    fcmp d0, d1
    cset w0, mi
    CHECK "its goals look as far", x19
    cbz x21, 1f
    ldr x10, [x21, #EN_AI]
    cbz x10, 1f
    ldr d0, [x10, #AI_FOLLOW]       ; updatePathfinderMaxVisitedNodes: floor(max(range, path length) * 16)
    fcvt s0, d0
    ldr s1, [x10, #AI_NPATHLEN]
    fmaxnm s0, s0, s1
    fmov s1, #16.0
    fmul s0, s0, s1
    fcvtms w9, s0
    ldr w10, [x10, #AI_NVISIT]
    cmp w9, w10
    cset w0, eq
    CHECK "its paths search as far", x19
1:
    add w19, w19, #1
    cmp w19, #ALL
    b.lo Lcm_one
    LEAVE
8:  ADR x9, Lwanted
    ldr x10, [x9]
    ldr x11, [x0, #EN_UUID]
    cmp x10, x11
    b.ne 9f
    str x0, [x9, #8]
9:  ret
