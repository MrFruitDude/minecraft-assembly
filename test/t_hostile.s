; Tests of src/hostile.s on stand-ins: test/stub_level.s, test/stub_hostile.s and the real pack.s.
;   tools/t.sh hostile rng nbt pack jmath ray blocks ../test/stub_level ../test/stub_hostile
; and the scenes at the end with the real modules around it:
;   R=-Wa,-defsym; ASFLAGS="$R,REAL_ENTITY=1 $R,REAL_AI=1 $R,REAL_VITALS=1 $R,REAL_EXPLODE=1 $R,REAL_ITEM=1 $R,REAL_PROJ=1" \
;   tools/t.sh hostile entity ../test/stub_piston aicore path projectile explode vitals combat item player ray blocks rng nbt \
;     json pack jmath ../test/stub_level ../test/stub_hostile
; With the enchanter behind it, so that the recorded mobs with enchanted items count too:
;   R=-Wa,-defsym; ASFLAGS="$R,REAL_ITEM=1 $R,REAL_ENCH=1" tools/t.sh hostile mobench loot work recipe menu item rng nbt json \
;     pack jmath ray blocks ../test/stub_level ../test/stub_hostile ../test/stub_beacon
; The pack is build/pack/26.4.1.pack, made from the player's own install; without it the test skips.
; Expected numbers come from an independent transcription of Horizon's finalize.rs and spawning.rs in
; Python, or are worked out next to the check.
.include "test.inc"
.include "parity.inc"
.set AI_DEFS_ONLY, 1
.include "../aicore.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.include "ge.inc"
.set HD_A, 280
.set HD_B, 284
.set HD_FLAGS, 288
.set HD_C, 292
.set HD_D, 296
.set HD_E, 300
.set HX_FOLLOW, 560
.set HX_KBRES, 568
.set HX_REINF, 576
.set HX_ATTACK, 584
.set HX_DIR, 588
.set HX_EFFECT, 600

.zerofill __DATA,__bss,Lact,64*22*4*48,4
.zerofill __DATA,__bss,Lnw,256,4
.zerofill __DATA,__bss,Lboom,8,3

.section __DATA,__const
.p2align 3
Lnames: .quad Ln0, Ln1, Ln2, Ln3, Ln4, Ln5, Ln6, Ln7, Ln8, Ln9, Ln10, Ln11
    .quad Ln12, Ln13, Ln14, Ln15, Ln16, Ln17, Ln18, Ln19, Ln20, Ln21, Ln22, Ln23, Ln24, Ln25, Ln26, Ln27, Ln28, Ln29
.section __TEXT,__cstring,cstring_literals
Ln0: .asciz "minecraft:zombie"
Ln1: .asciz "minecraft:skeleton"
Ln2: .asciz "minecraft:creeper"
Ln3: .asciz "minecraft:spider"
Ln4: .asciz "minecraft:husk"
Ln5: .asciz "minecraft:drowned"
Ln6: .asciz "minecraft:stray"
Ln7: .asciz "minecraft:bogged"
Ln8: .asciz "minecraft:parched"
Ln9: .asciz "minecraft:slime"
Ln10: .asciz "minecraft:magma_cube"
Ln11: .asciz "minecraft:enderman"
Ln12: .asciz "minecraft:witch"
Ln13: .asciz "minecraft:silverfish"
Ln14: .asciz "minecraft:phantom"
Ln15: .asciz "minecraft:blaze"
Ln16: .asciz "minecraft:ghast"
Ln17: .asciz "minecraft:guardian"
Ln18: .asciz "minecraft:zombie_villager"
Ln19: .asciz "minecraft:pillager"
Ln20: .asciz "minecraft:vindicator"
Ln21: .asciz "minecraft:zombified_piglin"
Ln22: .asciz "minecraft:piglin"
Ln23: .asciz "minecraft:hoglin"
Ln24: .asciz "minecraft:wither_skeleton"
Ln25: .asciz "minecraft:zoglin"
Ln26: .asciz "minecraft:breeze"
Ln27: .asciz "minecraft:shulker"
Ln28: .asciz "minecraft:endermite"
Ln29: .asciz "minecraft:frostbite"
.section __TEXT,__const
.p2align 3
; difficulty, day time, inhabited ticks, effective difficulty bits
Lcfg:
    .quad 1, 0, 0, 0x3f400000
    .quad 2, 1512000, 3600000, 0x40780000
    .quad 3, 0, 0, 0x40100000
    .quad 3, 1512000, 3600000, 0x40d20000
; per species and config: seeds left out (an item gets enchanted or a rider spawns, which draw more),
; then a hash of the other seeds' results
Lfin:
    .quad 0x0000000000000000, 0x680ee6cf56eec838   ; zombie (1, 0, 0)
    .quad 0x0810000802028810, 0xe9b2edcb198d1f5b   ; zombie (2, 1512000, 3600000)
    .quad 0x0000000000000000, 0x56274f2b092cf330   ; zombie (3, 0, 0)
    .quad 0x0810480812028810, 0xf81691c4c3e6c0f4   ; zombie (3, 1512000, 3600000)
    .quad 0x0000000000000000, 0x42ea54eb21275816   ; skeleton (1, 0, 0)
    .quad 0x0a91aa4426119942, 0x02939b509538b033   ; skeleton (2, 1512000, 3600000)
    .quad 0x0000000400000800, 0xbcf560ff82b0a8e6   ; skeleton (3, 0, 0)
    .quad 0x2a91aa4426119d42, 0x40d75564628b3e65   ; skeleton (3, 1512000, 3600000)
    .quad 0x0000000000000000, 0x6845dc6dbbed58d3   ; creeper (1, 0, 0)
    .quad 0x0000000000000000, 0x6845dc6dbbed58d3   ; creeper (2, 1512000, 3600000)
    .quad 0x0000000000000000, 0x6845dc6dbbed58d3   ; creeper (3, 0, 0)
    .quad 0x0000000000000000, 0x6845dc6dbbed58d3   ; creeper (3, 1512000, 3600000)
    .quad 0x0000000010000000, 0xc93ba9633d4a2aff   ; spider (1, 0, 0)
    .quad 0x0000000010000000, 0xc93ba9633d4a2aff   ; spider (2, 1512000, 3600000)
    .quad 0x0000000010000000, 0x28199c56c3a0232b   ; spider (3, 0, 0)
    .quad 0x0000000010000000, 0xb2373adb933af6cd   ; spider (3, 1512000, 3600000)
    .quad 0x0400400501041040, 0x3ee84640113fb49a   ; husk (1, 0, 0)
    .quad 0x0c10400d03068850, 0x96e22413925ebdd3   ; husk (2, 1512000, 3600000)
    .quad 0x0400400501041040, 0x607e628a3f9befa0   ; husk (3, 0, 0)
    .quad 0x0c10480d13068850, 0xe4eca36c98dc754b   ; husk (3, 1512000, 3600000)
    .quad 0x0000001000000000, 0x36f93da1db8ecb45   ; drowned (1, 0, 0)
    .quad 0x1000001000040002, 0xb550cbdd2b1a9db6   ; drowned (2, 1512000, 3600000)
    .quad 0x0000001000000002, 0x024df08a92186eb3   ; drowned (3, 0, 0)
    .quad 0x1000001000040002, 0x9b3c6b5903a2c9fc   ; drowned (3, 1512000, 3600000)
    .quad 0x0000000000000000, 0x42ea54eb21275816   ; stray (1, 0, 0)
    .quad 0x0a91aa4426119942, 0x02939b509538b033   ; stray (2, 1512000, 3600000)
    .quad 0x0000000400000800, 0xbcf560ff82b0a8e6   ; stray (3, 0, 0)
    .quad 0x2a91aa4426119d42, 0x40d75564628b3e65   ; stray (3, 1512000, 3600000)
    .quad 0x0000000000000000, 0x161422b855675816   ; bogged (1, 0, 0)
    .quad 0x0a91aa4426119942, 0xc36ed017ce78b033   ; bogged (2, 1512000, 3600000)
    .quad 0x0000000400000800, 0x1761e9e17f70a8e6   ; bogged (3, 0, 0)
    .quad 0x2a91aa4426119d42, 0xb6bd15591d0b3e65   ; bogged (3, 1512000, 3600000)
    .quad 0x0000000000000000, 0x161422b855675816   ; parched (1, 0, 0)
    .quad 0x0a91aa4426119942, 0xc36ed017ce78b033   ; parched (2, 1512000, 3600000)
    .quad 0x0000000400000800, 0x1761e9e17f70a8e6   ; parched (3, 0, 0)
    .quad 0x2a91aa4426119d42, 0xb6bd15591d0b3e65   ; parched (3, 1512000, 3600000)
    .quad 0x0000000000000000, 0xe3b30136e55dc6be   ; slime (1, 0, 0)
    .quad 0x0000000000000000, 0x32515c05cb5dc6be   ; slime (2, 1512000, 3600000)
    .quad 0x0000000000000000, 0x479e2aa9a4ddc6be   ; slime (3, 0, 0)
    .quad 0x0000000000000000, 0x940017d5935dc6be   ; slime (3, 1512000, 3600000)
    .quad 0x0000000000000000, 0xe3b30136e55dc6be   ; magma_cube (1, 0, 0)
    .quad 0x0000000000000000, 0x32515c05cb5dc6be   ; magma_cube (2, 1512000, 3600000)
    .quad 0x0000000000000000, 0x479e2aa9a4ddc6be   ; magma_cube (3, 0, 0)
    .quad 0x0000000000000000, 0x940017d5935dc6be   ; magma_cube (3, 1512000, 3600000)
    .quad 0x0000000000000000, 0xfc302e06008d99cd   ; frostbite (1, 0, 0)
    .quad 0x0200001000040200, 0x160959402f00279c   ; frostbite (2, 1512000, 3600000)
    .quad 0x0200000000000000, 0xe4d130577d4f506a   ; frostbite (3, 0, 0)
    .quad 0x0200001000040200, 0x566b7bd51eba1d1b   ; frostbite (3, 1512000, 3600000)
.text

; Lspawn(w0 species 0..3, d0 x, d1 y, d2 z) -> EN*
Lspawn:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp d0, d1, [sp, #16]
    str d2, [sp, #32]
    ADR x9, Lnames
    ldr x0, [x9, w0, uxtw #3]
    bl _ent_find
    mov w1, w0
    ldp d0, d1, [sp, #16]
    ldr d2, [sp, #32]
    ADR x0, _stub_level
    bl _ent_spawn
    ldp x29, x30, [sp], #48
    ret
; Lplayer(d0 x, d1 y, d2 z): a survival player there, 0.6 x 1.8, eyes at 1.62
Lplayer:
    ADR x9, _ai_player
    mov w10, #TIF_ALIVE | TIF_PLAYER | TIF_PRESENT
    mov w11, #20
    scvtf s3, w11
    str w10, [x9, #PV_FLAGS]
    str s3, [x9, #PV_HEALTH]
    str d0, [x9, #PV_POS]
    str d1, [x9, #PV_POS + 8]
    str d2, [x9, #PV_POS + 16]
    ldr d4, L03
    fsub d5, d0, d4
    str d5, [x9, #PV_BOX]
    str d1, [x9, #PV_BOX + 8]
    fsub d5, d2, d4
    str d5, [x9, #PV_BOX + 16]
    fadd d5, d0, d4
    str d5, [x9, #PV_BOX + 24]
    ldr d6, L18
    fadd d5, d1, d6
    str d5, [x9, #PV_BOX + 32]
    fadd d5, d2, d4
    str d5, [x9, #PV_BOX + 40]
    ldr d6, L162
    fadd d5, d1, d6
    str d5, [x9, #PV_EYEY]
    ADR x10, _stub_level
    str x10, [x9, #PV_LEVEL]
    ret
.p2align 3
L03: .double 0.3
L18: .double 1.8
L162: .double 1.62
; Lnhash(EN*, x1 slot offset) -> w0 hash of the item's name, 0 = empty
Lnhash:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x9, x0, x1
    ldp w0, w10, [x9]
    cmp w10, #0
    b.gt 1f
    mov w0, #0
    b 9f
1:  bl _item_rec
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    mov w1, #0
    mov w3, #31
2:  ldrb w2, [x0], #1
    cbz w2, 3f
    madd w1, w1, w3, w2
    b 2b
3:  mov w0, w1
9:  ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- spawn finalisation, recorded
; build/fixtures2/host_final.bin: Horizon's own finalize on 26 species, 64 seeds, 3 difficulties, 2 reasons, and
; host_final2.bin: the same for zoglin, breeze and shulker. Records
; whose items got enchanted are left out without REAL_ENCH: there is no enchanter behind _hostile_enchant then. They
; hold how many enchantments the mob's items have and the state both randoms are left in.
.ifdef REAL_ENCH
; What work.s wants for its stations and enchanting never asks for
.globl _be_brew_accepts_fn, _be_brew_fn
.zerofill __DATA,__bss,_be_brew_accepts_fn,8,3
.zerofill __DATA,__bss,_be_brew_fn,8,3
.irp n, _be_drop, _lvl_be_changed, _lvl_chunk, _vit_random, _vit_xp_levels, _vit_xpseed, _xp_spawn
.globl \n
\n:
.endr
    brk #1
.zerofill __DATA,__bss,Lnomenus,256,3
; Lcount(EN*) -> w0 enchantments on its six items
Lcount:
    ENTER 128
    ; [sp] NV, [sp,#48] NI, [sp,#80] NV
    add x19, x0, #EN_EQUIP
    mov w20, #6
    mov w21, #0
1:  ldr w9, [x19, #SK_COUNT]
    cmp w9, #0
    b.le 3f
    mov x0, x19
    CSTR x1, "minecraft:enchantments"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #10                     ; a compound
    b.ne 3f
    add x0, sp, #48
    mov x1, sp
    bl _nbtr_iter
2:  add x0, sp, #48
    add x1, sp, #80
    bl _nbtr_next
    cbz w0, 3f
    add w21, w21, #1
    b 2b
3:  add x19, x19, #SK_SIZE
    subs w20, w20, #1
    b.ne 1b
    mov w0, w21
    LEAVE
.endif
.set RF_SIZE, 120
.zerofill __DATA,__bss,Lrf,26*64*3*2*RF_SIZE + 16,4
.section __DATA,__const
.p2align 3
.macro RFNAME names:vararg
    .irp n, \names
    .section __TEXT,__cstring,cstring_literals
Lrn_\n: .asciz "minecraft:\n"
    .section __DATA,__const
    .quad Lrn_\n
    .endr
.endm
Lrfnames:
    RFNAME zombie, husk, drowned, zombie_villager, zombified_piglin, skeleton, stray, bogged, parched
    RFNAME wither_skeleton, creeper, spider, cave_spider, enderman, witch, silverfish, phantom, slime
    RFNAME magma_cube, pillager, vindicator, piglin, hoglin, blaze, ghast, guardian
    RFNAME zoglin, breeze, shulker          ; 26: host_final2.bin
Lrfeffects: .quad 0, Lrx1, Lrx2, Lrx3, Lrx4
.section __TEXT,__cstring,cstring_literals
Lrx1: .asciz "minecraft:speed"
Lrx2: .asciz "minecraft:strength"
Lrx3: .asciz "minecraft:regeneration"
Lrx4: .asciz "minecraft:invisibility"
.section __TEXT,__const
.p2align 3
Lrfcfg: .quad 2, 0, 0, 3, 0, 0, 3, 1512000, 3600000
.text
; Lcrc(x0 cstr) -> w0 its crc32
Lcrc:
    mov w1, #-1
    MOV32 w4, 0xedb88320
1:  ldrb w2, [x0], #1
    cbz w2, 3f
    eor w1, w1, w2
    mov w3, #8
2:  tst w1, #1
    lsr w1, w1, #1
    eor w2, w1, w4
    csel w1, w2, w1, ne
    subs w3, w3, #1
    b.ne 2b
    b 1b
3:  mvn w0, w1
    ret
; Lt_record(x0 file, w1 its first species, w2 the one after its last)
Lt_record:
    ENTER 64
    str x0, [sp, #40]
    stp w1, w2, [sp, #48]
    CSTR x1, "rb"
    bl _fopen
    cbnz x0, 1f
    ldr x9, [sp, #40]
    str x9, [sp]
    CSTR x0, "  SKIP %s: not there\n"
    bl _printf
    b 99f
1:  mov x19, x0
    ADR x0, Lrf
    mov x1, #RF_SIZE
    mov x2, #26*64*3*2 + 1
    mov x3, x19
    bl _fread
    mov x20, x0
    mov x0, x19
    bl _fclose
    ldp w9, w10, [sp, #48]
    sub w9, w10, w9
    mov w10, #64*3*2
    mul w9, w9, w10
    cmp x20, x9
    cset w0, eq
    CHECK "recorded finalisation: 384 records of each species", x20
    ADR x19, Lrf
    ADR x28, _stub_level
    mov w26, #0                     ; records left out
    ldr w20, [sp, #48]              ; species
2:  mov w21, #384
    mov w27, #0                     ; wrong ones of this species
3:  ldr w9, [x19, #84]
    cbz w9, 31f
    add w26, w26, #1
.ifndef REAL_ENCH
    b 9f
.endif
31: bl _stub_ents_reset
    ldr w9, [x19, #8]
    ADR x10, Lrfcfg
    mov w11, #24
    umaddl x10, w9, w11, x10
    ldp x11, x12, [x10]
    ldr x13, [x10, #16]
    str w11, [x28, #LVL_DIFFICULTY]
    str x12, [x28, #LVL_DAYTIME]
    ADR x9, _hostile_inhabited
    str x13, [x9]
    ADR x9, Lrfnames
    ldr x0, [x9, w20, uxtw #3]
    bl _ent_find
    mov w1, w0
    mov x0, x28
    movi d0, #0
    movi d1, #0
    movi d2, #0
    bl _ent_spawn
    mov x22, x0
    mov x0, x22                     ; the constructor's own draws come before the seed
    mov w1, #0
    movi d0, #0
    mov x2, #0
    bl _hostile_hurt
    ldr s0, [x22, #EN_MAXHP]
    str s0, [x22, #EN_HEALTH]
    ldr w23, [x19, #4]
    add x0, x28, #LVL_RNG
    mov w1, w23
    bl _lr_seed
    add x0, x22, #EN_RNG
    add w1, w23, #1000
    bl _lr_seed
    mov x0, x22
    mov x1, x28
    ldr w2, [x19, #12]
    cmp w2, #0
    mov w9, #9                      ; SpawnItemUse
    csel w2, wzr, w9, eq
    CKCALL _hostile_finalize
    mov w24, #0                     ; bit set of what differs
    ldr w9, [x22, #EN_FLAGS]
    ldr w10, [x22, #HD_FLAGS]
    ubfx w11, w9, #7, #1
    ubfx w12, w10, #2, #1
    orr w11, w11, w12, lsl #1
    ubfx w12, w10, #3, #1
    orr w11, w11, w12, lsl #2
    ubfx w12, w10, #4, #1
    orr w11, w11, w12, lsl #3
    ubfx w12, w10, #6, #1
    orr w11, w11, w12, lsl #4
    ldr w12, [x19, #16]
    cmp w11, w12
    cset w13, ne
    orr w24, w24, w13
    cmp w20, #17                    ; the size of cubes
    b.lo 4f
    cmp w20, #18
    b.hi 4f
    ldr w11, [x22, #HD_A]
    ldr w12, [x19, #20]
    cmp w11, w12
    cset w13, ne
    orr w24, w24, w13, lsl #1
4:  mov w25, #0                     ; items
41: add x9, x22, #EN_EQUIP
    add x9, x9, x25, lsl #5
    ldp w0, w10, [x9]
    mov w11, #0
    cmp w10, #0
    b.le 42f
    bl _item_rec
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    bl Lcrc
    mov w11, w0
42: add x9, x19, #24
    ldr w12, [x9, w25, uxtw #2]
    cmp w11, w12
    cset w13, ne
    orr w24, w24, w13, lsl #2
    add w25, w25, #1
    cmp w25, #6
    b.ne 41b
    ldr x9, [x22, #HX_FOLLOW]
    ldr x10, [x22, #HX_KBRES]
    ldp x11, x12, [x19, #48]
    cmp x9, x11
    cset w13, ne
    orr w24, w24, w13, lsl #3
    cmp x10, x12
    cset w13, ne
    orr w24, w24, w13, lsl #4
    ldr x9, [x22, #HX_REINF]
    ldr x11, [x19, #64]
    cmp x9, x11
    cset w13, ne
    orr w24, w24, w13, lsl #5
    ldr s0, [x22, #EN_MAXHP]        ; f64 there
    ldr d1, [x19, #72]
    fcvt s1, d1
    fcmp s0, s1
    cset w13, ne
    orr w24, w24, w13, lsl #6
    ldr w9, [x22, #EN_HEALTH]
    ldr w11, [x19, #80]
    cmp w9, w11
    cset w13, ne
    orr w24, w24, w13, lsl #7
    ldr x9, [x28, #LVL_RNG]
    ldur x11, [x19, #88]
    cmp x9, x11
    cset w13, ne
    orr w24, w24, w13, lsl #8
    ldr x9, [x22, #EN_RNG]
    ldur x11, [x19, #96]
    cmp x9, x11
    cset w13, ne
    orr w24, w24, w13, lsl #9
    ldr w9, [x22, #HX_EFFECT]
    ADR x10, Lrfeffects
    ldr x0, [x10, w9, uxtw #3]
    mov w9, #0
    cbz x0, 5f
    bl Lcrc
    mov w9, w0
5:  ldr w11, [x19, #104]
    cmp w9, w11
    cset w13, ne
    orr w24, w24, w13, lsl #10
.ifdef REAL_ENCH
    mov x0, x22
    bl Lcount
    ldr w11, [x19, #84]
    cmp w0, w11
    cset w13, ne
    orr w24, w24, w13, lsl #11
.endif
    cbz w24, 9f
    add w27, w27, #1
    cmp w27, #1
    b.ne 9f
    ADR x9, Lrfnames
    ldr x9, [x9, w20, uxtw #3]
    ldp w10, w11, [x19, #8]
    sxtw x23, w23
    stp x9, x23, [sp]
    stp x10, x11, [sp, #16]
    str x24, [sp, #32]
    CSTR x0, "  %s seed %d difficulty %d reason %d: fields %x differ\n"
    bl _printf
9:  add x19, x19, #RF_SIZE
    subs w21, w21, #1
    b.ne 3b
    cmp w27, #0
    cset w0, eq
    CHECK "recorded finalisation: species, wrong records", x27
    add w20, w20, #1
    ldr w9, [sp, #52]
    cmp w20, w9
    b.ne 2b
    ldr x9, [sp, #40]
    stp x9, x26, [sp]
.ifdef REAL_ENCH
    CSTR x0, "  %s: %d enchanted records compared too\n"
.else
    CSTR x0, "  %s: %d enchanted records left out\n"
.endif
    bl _printf
    ADR x9, _hostile_inhabited
    str xzr, [x9]
99: LEAVE

; ---------------------------------------------------------------- the pillager's crossbow
.zerofill __DATA,__bss,Lpcalls,16,3     ; {u32 calls with provider 0, 1; 2 and up; wrong slot}
; the enchanter: counts
Lpc_hook:
    ADR x9, Lpcalls
    cmp w2, #2
    csinc w10, w2, wzr, lo
    mov w11, #2
    csel w10, w10, w11, lo
    ldr w11, [x9, w10, uxtw #2]
    add w11, w11, #1
    str w11, [x9, w10, uxtw #2]
    ldr w10, [x0, #SK_ITEM]
    ADR x11, Lpc_item
    ldr w11, [x11]
    cmp w10, w11
    b.eq 1f
    ldr w10, [x9, #12]
    add w10, w10, #1
    str w10, [x9, #12]
1:  ret
.zerofill __DATA,__bss,Lpc_item,4,2
; One crossbow in 300 goes through pillager_spawn_crossbow as well (Pillager.enchantSpawnedWeapon): 6000 pillagers,
; 20 expected, on easy, where the local difficulty leaves the usual enchanter at nothing
Lt_crossbow:
    ENTER
    ADR x28, _stub_level
    ADR x9, _hostile_enchant
    ldr x27, [x9]
    ADR x10, Lpc_hook
    str x10, [x9]
    ADR x9, Lpcalls
    stp xzr, xzr, [x9]
    CSTR x0, "minecraft:crossbow"
    bl _item_find
    ADR x9, Lpc_item
    str w0, [x9]
    mov w9, #1
    str w9, [x28, #LVL_DIFFICULTY]
    str xzr, [x28, #LVL_DAYTIME]
    mov w20, #6000
1:  bl _stub_ents_reset
    CSTR x0, "minecraft:pillager"
    bl _ent_find
    mov w1, w0
    mov x0, x28
    movi d0, #0
    movi d1, #0
    movi d2, #0
    bl _ent_spawn
    mov x22, x0
    add x0, x28, #LVL_RNG
    MOV64 x9, 0x5deece66d
    mul x1, x20, x9
    bl _lr_seed
    mov x0, x22
    mov x1, x28
    mov w2, #0
    CKCALL _hostile_finalize
    subs w20, w20, #1
    b.ne 1b
    ADR x19, Lpcalls
    ldp w20, w21, [x19]
    cmp w20, #0
    cset w0, eq
    CHECK "easy: the usual enchanter is never asked", x20
    sub w9, w21, #8
    cmp w9, #27                     ; 20 +- 13, three times the spread
    cset w0, lo
    CHECK "pillager_spawn_crossbow about once in 300", x21
    ldr x9, [x19, #8]
    cmp x9, #0
    cset w0, eq
    CHECK "with the crossbow and no other provider", x9
    ADR x9, _hostile_enchant
    str x27, [x9]
    LEAVE

; ---------------------------------------------------------------- finalisation
Lt_fin:
    ENTER 16
    ADR x28, Lact
    ADR x27, Lfin
    mov w19, #0                     ; species
1:  mov w20, #0                     ; config
2:  ADR x9, Lcfg
    add x9, x9, x20, lsl #5
    ldp x10, x11, [x9]
    ldp x12, x23, [x9, #16]
    ADR x22, _stub_level
    str w10, [x22, #LVL_DIFFICULTY]
    str x11, [x22, #LVL_DAYTIME]
    ADR x9, _hostile_inhabited
    str x12, [x9]
    mov x0, x22
    CKCALL _hostile_effective
    fmov w9, s0
    cmp w9, w23
    cset w0, eq
    CHECK "effective difficulty", x20
    ldp x25, x26, [x27], #16
    MOV64 x24, 0xcbf29ce484222325
    mov w21, #0                     ; seed
3:  bl _stub_ents_reset
    mov w0, w19
    movi d0, #0
    movi d1, #0
    movi d2, #0
    bl Lspawn
    mov x23, x0
    ADR x22, _stub_level
    add x0, x22, #LVL_RNG
    mov w1, w21
    bl _lr_seed
    add x0, x23, #EN_RNG
    add w1, w21, #1000
    bl _lr_seed
    mov x0, x23
    mov x1, x22
    mov w2, #0
    CKCALL _hostile_finalize
    ldr w9, [x23, #EN_FLAGS]
    ubfx w9, w9, #7, #1
    ldr w10, [x23, #HD_FLAGS]
    stp w9, w10, [x28]
    ldr w9, [x23, #HX_EFFECT]
    str w9, [x28, #8]
    ldr d0, [x23, #HX_FOLLOW]
    fmov x9, d0
    str w9, [x28, #12]
    lsr x9, x9, #32
    str w9, [x28, #16]
    ldr x9, [x23, #HX_KBRES]
    str w9, [x28, #20]
    lsr x9, x9, #32
    str w9, [x28, #24]
    ldr x9, [x23, #HX_REINF]
    str w9, [x28, #28]
    lsr x9, x9, #32
    str w9, [x28, #32]
    ldr w9, [x23, #HX_ATTACK]
    str w9, [x28, #36]
    ldr w9, [x23, #EN_MAXHP]
    str w9, [x28, #40]
    ldr w9, [x23, #EN_HEALTH]
    str w9, [x28, #44]
    str wzr, [sp]
4:  ldr w9, [sp]
    mov x0, x23
    lsl w1, w9, #5
    add w1, w1, #EN_EQUIP
    bl Lnhash
    ldr w9, [sp]
    add x10, x28, #48
    str w0, [x10, w9, uxtw #2]
    add w9, w9, #1
    str w9, [sp]
    cmp w9, #6
    b.ne 4b
    ldr x9, [x22, #LVL_RNG]
    str w9, [x28, #72]
    lsr x9, x9, #32
    str w9, [x28, #76]
    ldr x9, [x23, #EN_RNG]
    str w9, [x28, #80]
    lsr x9, x9, #32
    str w9, [x28, #84]
    lsr x9, x25, x21
    tbnz x9, #0, 6f
    MOV64 x11, 0x100000001b3
    mov w9, #0
5:  ldr w10, [x28, w9, uxtw #2]
    eor x24, x24, x10
    mul x24, x24, x11
    add w9, w9, #1
    cmp w9, #22
    b.ne 5b
6:  mov x0, x23
    bl _ai_free
    add x28, x28, #88
    add w21, w21, #1
    cmp w21, #64
    b.ne 3b
    cmp x24, x26
    cset w0, eq
    add w9, w20, w19, lsl #2
    CHECK "finalize", x9
    add w20, w20, #1
    cmp w20, #4
    b.ne 2b
    add w19, w19, #1
    cmp w19, #11
    mov w9, #29                     ; after the cubes the frostbite
    csel w19, w9, w19, eq
    cmp w19, #30
    b.ne 1b
    CSTR x0, "build/t_hostile/act.bin"
    CSTR x1, "wb"
    bl _fopen
    mov x19, x0
    cbz x0, 7f
    ADR x0, Lact
    mov x1, #1
    MOV32 w2, 64*88*48
    mov x3, x19
    bl _fwrite
    mov x0, x19
    bl _fclose
7:  ADR x9, _hostile_inhabited
    str xzr, [x9]
    ADR x22, _stub_level
    mov w9, #2
    str w9, [x22, #LVL_DIFFICULTY]
    str xzr, [x22, #LVL_DAYTIME]
    LEAVE

; ---------------------------------------------------------------- creeper
; the goal engine's part: SwellGoal, asked and ticked every tick
Lswell_ai:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ldr x20, [x0, #EN_AI]
    ADR x9, Lswell_on
    ldr w9, [x9]
    cbnz w9, 1f
    mov x1, x20
    add x2, x20, #AI_USER
    ADR x9, _gl_swell
    ldr x9, [x9, #GL_USE]
    blr x9
    cbz w0, 9f
    ADR x9, Lswell_on
    mov w10, #1
    str w10, [x9]
    mov x0, x19
    mov x1, x20
    add x2, x20, #AI_USER
    ADR x9, _gl_swell
    ldr x9, [x9, #GL_START]
    blr x9
1:  mov x0, x19
    mov x1, x20
    add x2, x20, #AI_USER
    ADR x9, _gl_swell
    ldr x9, [x9, #GL_TICK]
    blr x9
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
.zerofill __DATA,__bss,Lswell_on,4,2

; Lcreep(w0 ticks at most, w1 charged, w2 tick on which it loses sight or 0) -> w0 the tick it blew up
; on or 0, w1 highest swell, w2 last swell
Lcreep:
    ENTER
    mov w20, w0
    mov w21, w1
    mov w22, w2
    bl _stub_reset
    bl _stub_ents_reset
    ADR x9, Lswell_on
    str wzr, [x9]
    ADR x9, _stub_see
    mov w10, #1
    str w10, [x9]
    ADR x9, _stub_blast
    str wzr, [x9]
    ADR x9, _stub_living
    ADR x10, Lswell_ai
    str x10, [x9]
    movi d0, #0
    movi d1, #0
    fmov d2, #2.0
    bl Lplayer
    mov w0, #2
    movi d0, #0
    movi d1, #0
    movi d2, #0
    bl Lspawn
    mov x19, x0
    str w21, [x19, #HD_FLAGS]
    mov x9, #1
    str x9, [x19, #EN_TARGET]
    mov w23, #0
    mov w24, #0
1:  add w23, w23, #1
    cmp w23, w22
    b.ne 2f
    ADR x9, _stub_see
    str wzr, [x9]
2:  mov x0, x19
    CKCALL _hostile_tick
    ldr w9, [x19, #HD_A]
    cmp w9, w24
    csel w24, w9, w24, gt
    ADR x9, _stub_blast
    ldr w9, [x9]
    cbnz w9, 3f
    cmp w23, w20
    b.ne 1b
    mov w23, #0
3:  mov w0, w23
    mov w1, w24
    ldr w2, [x19, #HD_A]
    ADR x9, _stub_living
    str xzr, [x9]
    LEAVE

.zerofill __DATA,__bss,Lgeseen,8,3       ; how many game events, the last one
FN _ge_post
    ADR x9, Lgeseen
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w1, [x9]
    ret
Lt_creeper:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, Lgeseen
    str xzr, [x9]
    ; Tick 1: the goal starts and turns the fuse on, after that tick's swelling. Ticks 2..31 add one
    ; each; 30 is reached on tick 31.
    mov w0, #60
    mov w1, #0
    mov w2, #0
    bl Lcreep
    mov w19, w0
    cmp w0, #31
    cset w0, eq
    CHECK "creeper explodes on tick 31", x19
    ADR x9, _stub_blast
    ldp w10, w11, [x9]
    ldr s0, [x9, #8]
    fmov s1, #3.0
    fcmp s0, s1
    ccmp w10, #1, #0, eq
    ccmp w11, #1, #0, eq
    cset w0, eq
    CHECK "creeper blast power 3", x11
    ADR x9, _stub_calls
    ldr w19, [x9, #4]               ; the fuse sound once, at swell 0; the ambient sound is silent
    cmp w19, #1
    cset w0, eq
    CHECK "creeper primed sound", x19
    ADR x9, Lgeseen
    ldp w10, w19, [x9]
    cmp w10, #1
    mov w11, #GE_prime_fuse
    ccmp w19, w11, #0, eq
    cset w0, eq
    CHECK "creeper's fuse is an event, once", x19
    mov w0, #60
    mov w1, #1
    mov w2, #0
    bl Lcreep
    ADR x9, _stub_blast
    ldr w11, [x9, #4]
    ldr s0, [x9, #8]
    fmov s1, #6.0
    fcmp s0, s1
    ccmp w11, #2, #0, eq
    cset w0, eq
    CHECK "charged creeper blast power 6", x11
    ; sight lost on tick 11: the swell of tick 11 is 10, then it goes down 1 a tick: 0 at tick 21
    mov w0, #21
    mov w1, #0
    mov w2, #11
    bl Lcreep
    mov w19, w0
    mov w20, w1
    mov w21, w2
    cmp w0, #0
    cset w0, eq
    CHECK "creeper calms down", x19
    cmp w20, #10
    cset w0, eq
    CHECK "creeper swell peak", x20
    cmp w21, #0
    cset w0, eq
    CHECK "creeper swell gone", x21
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- what spawn.s asks before a mob despawns
; Lkeep(w0 species, w1 HD_A, w2 want, w3 number)
Lkeep:
    ENTER
    mov w20, w1
    mov w21, w2
    mov w22, w3
    movi d0, #0
    movi d1, #0
    movi d2, #0
    bl Lspawn
    mov x19, x0
    str w20, [x0, #HD_A]
    mov w1, #0x1111
    mov w2, #0x2222
    mov w11, #0x3333
    mov w12, #0x4444
    mov w14, #0x5555
    mov w15, #0x6666
    fmov d3, #7.0
    bl _hostile_keeps
    cmp w9, w21
    ccmp x0, x19, #0, eq
    mov w10, #0x1111
    ccmp w1, w10, #0, eq
    mov w10, #0x2222
    ccmp w2, w10, #0, eq
    mov w10, #0x3333
    ccmp w11, w10, #0, eq
    mov w10, #0x4444
    ccmp w12, w10, #0, eq
    mov w10, #0x5555
    ccmp w14, w10, #0, eq
    mov w10, #0x6666
    ccmp w15, w10, #0, eq
    fmov d4, #7.0
    fccmp d3, d4, #0, eq
    cset w0, eq
    CHECK "whom despawning leaves alone", x22
    LEAVE
Lt_despawn:
    ENTER
    bl _stub_ents_reset
    mov w0, #0                      ; a zombie: its HD_A is something else
    mov w1, #5
    mov w2, #0
    mov w3, #1
    bl Lkeep
    mov w0, #11                     ; an enderman without and with a block: requiresCustomPersistence
    mov w1, #0
    mov w2, #0
    mov w3, #2
    bl Lkeep
    mov w0, #11
    mov w1, #9
    mov w2, #1
    mov w3, #3
    bl Lkeep
    mov w0, #18                     ; a zombie villager, being cured: removeWhenFarAway
    mov w1, #0
    mov w2, #0
    mov w3, #4
    bl Lkeep
    mov w0, #18
    mov w1, #3000
    mov w2, #2
    mov w3, #5
    bl Lkeep
    ; the tick itself removes nobody: far away and idle, in peaceful too
    bl _stub_ents_reset
    mov w0, #0
    mov w9, #500
    scvtf d0, w9
    movi d1, #0
    movi d2, #0
    bl Lspawn
    mov x19, x0
    mov w9, #5000
    str w9, [x0, #EN_NOACTION]
    ADR x9, _stub_level
    ldr w20, [x9, #LVL_DIFFICULTY]
    str wzr, [x9, #LVL_DIFFICULTY]
    bl _hostile_tick
    ADR x9, _stub_level
    str w20, [x9, #LVL_DIFFICULTY]
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    cset w0, eq
    CHECK "the tick leaves despawning to spawn.s", x9
    LEAVE

; ---------------------------------------------------------------- the idle sound's place in the tick
.zerofill __DATA,__bss,Lbase_rng,8,3
; the base tick's draw: only in the stand, where the living tick is ours
Lt_idle:
.ifndef REAL_ENTITY
    ENTER
    bl _stub_ents_reset
    mov w0, #0
    movi d0, #0
    movi d1, #0
    movi d2, #0
    bl Lspawn
    mov x19, x0
    add x0, x19, #EN_RNG
    mov w1, #99
    bl _lr_seed
    ldr x20, [x19, #EN_RNG]
    ADR x9, _stub_base
    adr x10, 5f
    str x10, [x9]
    mov x0, x19
    bl _hostile_tick
    ADR x9, _stub_base
    str xzr, [x9]
    ADR x9, Lbase_rng
    ldr x9, [x9]
    cmp x9, x20
    cset w0, eq
    CHECK "no draw before the base tick", x9
    ldr x9, [x19, #EN_RNG]
    cmp x9, x20
    cset w0, ne
    CHECK "the idle sound is rolled after it", x9
    ; dead after the base tick: no roll
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_ALIVE
    str w9, [x19, #EN_FLAGS]
    ldr x20, [x19, #EN_RNG]
    ADR x9, _stub_base
    adr x10, 6f
    str x10, [x9]
    mov x0, x19
    bl _hostile_tick
    ADR x9, _stub_base
    str xzr, [x9]
    ldr x9, [x19, #EN_RNG]
    cmp x9, x20
    cset w0, eq
    CHECK "one that died in it rolls nothing", x9
    ; Monster.updateNoActionTime: two more in bright light
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_ALIVE
    str w9, [x19, #EN_FLAGS]
    ADR x9, _stub_light
    ldr w20, [x9]
.irp l, 0, 15
    ADR x9, _stub_light
    mov w10, #\l
    str w10, [x9]
    mov w10, #7
    str w10, [x19, #EN_NOACTION]
    mov x0, x19
    bl _hostile_tick
    ldr w9, [x19, #EN_NOACTION]
    mov w10, #7 + 2 * (\l / 15)
    cmp w9, w10
    cset w0, eq
    CHECK "bright light counts as idle", #\l
.endr
    ADR x9, _stub_light
    str w20, [x9]
    LEAVE
5:  ldr x10, [x0, #EN_RNG]
    ADR x9, Lbase_rng
    str x10, [x9]
    ret
6:  ldr w9, [x0, #EN_FLAGS]
    and w9, w9, #~EF2_ALIVE
    str w9, [x0, #EN_FLAGS]
.endif
    ret

; ---------------------------------------------------------------- burning
; Lburn_run(w0 seed, x1 day time, w2 light) -> w0 the tick EN_FIRE is set on, 0 = not within 400
Lburn_run:
    ENTER
    mov w20, w0
    ADR x9, _stub_level
    str x1, [x9, #LVL_DAYTIME]
    ADR x9, _stub_light
    str w2, [x9]
    bl _stub_ents_reset
    mov w0, #0
    movi d0, #0
    movi d1, #0
    movi d2, #0
    bl Lspawn
    mov x19, x0
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x19, #EN_FLAGS]
    add x0, x19, #EN_RNG
    mov w1, w20
    bl _lr_seed
    mov w21, #0
1:  add w21, w21, #1
    mov x0, x19
    CKCALL _hostile_tick
    ldr w9, [x19, #EN_FIRE]
    cbnz w9, 2f
    cmp w21, #400
    b.ne 1b
    mov w21, #0
2:  mov w0, w21
    ldr w1, [x19, #EN_FIRE]
    LEAVE
Lt_burn:
    ENTER
    mov w0, #5
    mov x1, #6000
    mov w2, #0xF0
    bl Lburn_run
    mov w19, w0
    mov w20, w1
    cmp w0, #13
    cset w0, eq
    CHECK "burns on tick", x19
    cmp w20, #160
    cset w0, eq
    CHECK "burns for 160 ticks", x20
    mov w0, #5
    mov x1, #13000                  ; night
    mov w2, #0xF0
    bl Lburn_run
    mov w19, w0
    cmp w0, #0
    cset w0, eq
    CHECK "night does not burn", x19
    mov w0, #5
    mov x1, #6000
    mov w2, #0xE0                   ; not under the open sky
    bl Lburn_run
    mov w19, w0
    cmp w0, #0
    cset w0, eq
    CHECK "shade does not burn", x19
    ADR x9, _stub_light
    mov w10, #0xF0
    str w10, [x9]
    ADR x9, _stub_level
    str xzr, [x9, #LVL_DAYTIME]
    LEAVE

; ---------------------------------------------------------------- experience
Lt_xp:
    ENTER
.ifndef REAL_ENTITY
    ADR x19, gc_heads
    CSTR x0, "minecraft:carved_pumpkin"
    bl _item_find
    str w0, [x19]
    CSTR x0, "minecraft:jack_o_lantern"
    bl _item_find
    str w0, [x19, #4]
.endif
    bl _stub_ents_reset
    mov w0, #0
    movi d0, #0
    movi d1, #0
    movi d2, #0
    bl Lspawn
    mov x19, x0
    CKCALL _hostile_xp
    mov w20, w0
    cmp w0, #5
    cset w0, eq
    CHECK "zombie xp", x20
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_BABY
    str w9, [x19, #EN_FLAGS]
    mov x0, x19
    CKCALL _hostile_xp
    mov w20, w0
    cmp w0, #12                     ; (int)(5 * 2.5)
    cset w0, eq
    CHECK "baby zombie xp", x20
    mov w9, #1                      ; one item in hand: + 1 + nextInt(3) of Java seed 11
    str w9, [x19, #EN_EQUIP]
    str w9, [x19, #EN_EQUIP + 4]
    add x0, x19, #EN_RNG
    mov w1, #11
    bl _lr_seed
    mov x0, x19
    CKCALL _hostile_xp
    mov w20, w0
    cmp w0, #13
    cset w0, eq
    CHECK "xp with an item", x20
.ifndef REAL_ENTITY
    ADR x9, gc_sure                 ; the main hand drops for certain: it does not count
    mov w10, #1
    str w10, [x9]
    mov x0, x19
    CKCALL _hostile_xp
    mov w20, w0
    cmp w0, #12
    cset w0, eq
    CHECK "nor one that drops for certain", x20
    mov w10, #1                     ; another in the off hand does: seed 11 again
    str w10, [x19, #EN_EQUIP + SK_SIZE]
    str w10, [x19, #EN_EQUIP + SK_SIZE + 4]
    add x0, x19, #EN_RNG
    mov w1, #11
    bl _lr_seed
    mov x0, x19
    CKCALL _hostile_xp
    mov w20, w0
    cmp w0, #13
    cset w0, eq
    CHECK "the off hand beside it does", x20
    ADR x9, gc_sure
    str wzr, [x9]
    ; a shell in a drowned's off hand always drops, a pumpkin of 31 October never. 600 of them, 3 and 25 in 100
.irp who, 5, 1
    mov w21, #600
    mov w22, #0                     ; that wear it
    ADR x9, _hostile_halloween
    mov w10, #(1 - \who / 5)
    str w10, [x9]
    ADR x0, _stub_level + LVL_RNG
    mov w1, #77
    bl _lr_seed
61: bl _stub_ents_reset
    mov w0, #\who
    movi d0, #0
    movi d1, #0
    movi d2, #0
    bl Lspawn
    mov x19, x0
    ADR x9, gc_n
    stp wzr, wzr, [x9]
    str wzr, [x9, #8]
    mov x0, x19
    ADR x1, _stub_level
    mov w2, #0
    CKCALL _hostile_finalize
  .if \who == 5
    ldr w9, [x19, #EN_EQUIP + SK_SIZE + SK_COUNT]
    cmp w9, #0
    cset w23, gt
    mov w24, #1                     ; slot
    fmov s8, #2.0
  .else
    ldr w9, [x19, #EN_EQUIP + 5*SK_SIZE + SK_ITEM]
    ldr w10, [x19, #EN_EQUIP + 5*SK_SIZE + SK_COUNT]
    ADR x11, gc_heads
    ldp w12, w13, [x11]
    cmp w9, w12
    ccmp w9, w13, #4, ne
    ccmp w10, #0, #4, eq
    cset w23, gt
    mov w24, #5
    movi d8, #0
  .endif
    add w22, w22, w23
    ADR x9, gc_n
    ldp w10, w11, [x9]
    ldr s0, [x9, #8]
    cmp w10, w23
    cset w0, eq
    CHECK "a chance of its own for just that", x21
    cbz w23, 62f
    cmp w11, w24
    fccmp s0, s8, #0, eq
    cset w0, eq
    CHECK "the right one", x21
62: subs w21, w21, #1
    b.ne 61b
    sub w9, w22, #(\who == 5) * 6 + (\who == 1) * 100
    cmp w9, #(\who == 5) * 26 + (\who == 1) * 100
    cset w0, ls
    CHECK "about as many as expected", x22
.endr
    ADR x9, _hostile_halloween
    str wzr, [x9]
.endif
    LEAVE
.ifndef REAL_ENTITY
; mobgear.s here: what it was told last, and one hand that drops for certain when gc_sure says so
.zerofill __DATA,__bss,gc_n,12,2            ; calls, slot, f32
.zerofill __DATA,__bss,gc_sure,4,2
.zerofill __DATA,__bss,gc_heads,8,2         ; carved pumpkin, jack o'lantern
FN _gear_chance
    ADR x9, gc_sure
    ldr w9, [x9]
    fmov s0, #1.0                   ; the most that still counts
    cbz w9, 1f
    cbnz w1, 1f
    fmov s0, #2.0
1:  ret
FN _gear_set_chance
    ADR x9, gc_n
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w1, [x9]
    str s0, [x9, #8]
    ret
.endif

; ---------------------------------------------------------------- NBT
; species, input bytes and length, the bytes _hostile_nbt_write must give after _hostile_nbt_read of the input
.section __DATA,__const
.p2align 3
Lnbt:
    .quad 2, Lna0, 54, Lnb0, 54
    .quad 2, Lna1, 4, Lnb1, 54
    .quad 2, Lna2, 37, Lnb2, 54
    .quad 0, Lna3, 126, Lnb3, 126
    .quad 0, Lna4, 32, Lnb4, 126
    .quad 1, Lna5, 49, Lnb5, 49
    .quad 3, Lna6, 4, Lnb6, 4
    .quad 9, Lna7, 30, Lna7, 30
    .quad 10, Lna6, 4, Lnb8, 30
    .quad 11, Lna9, 65, Lna9, 65
    .quad 11, Lna10, 46, Lnb10, 65
    .quad 14, Lnx0a, 44, Lnx0b, 44
    .quad 14, Lnx1a, 15, Lnx1b, 15
    .quad 16, Lnx2a, 25, Lnx2b, 22
    .quad 16, Lnx3a, 4, Lnx3b, 22
    .quad 18, Lnc0, 143, Lnd0, 134
    .quad 21, Lnc1, 56, Lnd1, 56
    .quad 20, Lnc2, 14, Lnd2, 14
    .quad 20, Lnc3, 14, Lnd3, 4
    .quad 22, Lnc4, 77, Lnd4, 77
    .quad 23, Lnc5, 92, Lnd5, 92
    .quad 24, Lnc6, 4, Lnd6, 4
    .quad 25, Lnc7, 14, Lnc7, 14
    .quad 25, Lnc6, 4, Lnd7, 14
    .quad 28, Lnf0a, 19, Lnf0b, 19
    .quad 28, Lnf1a, 4, Lnf1b, 19
    .quad 29, Lnf2a, 126, Lnf2b, 77
    .quad 29, Lnf3a, 4, Lnf3b, 77
    .quad -1
Lna9: .byte 10, 0, 0, 4, 0, 14, 97, 110, 103, 101, 114, 95, 101, 110, 100, 95, 116, 105, 109, 101, 0, 0, 0, 0, 0, 0, 1, 244, 8, 0, 17, 99, 97, 114, 114, 105, 101, 100, 66, 108, 111, 99, 107, 83, 116, 97, 116, 101, 0, 14, 109, 105, 110, 101, 99, 114, 97, 102, 116, 58, 100, 105, 114, 116, 0
Lna10: .byte 10, 0, 0, 10, 0, 17, 99, 97, 114, 114, 105, 101, 100, 66, 108, 111, 99, 107, 83, 116, 97, 116, 101, 8, 0, 2, 105, 100, 0, 14, 109, 105, 110, 101, 99, 114, 97, 102, 116, 58, 115, 97, 110, 100, 0, 0
Lnb10: .byte 10, 0, 0, 4, 0, 14, 97, 110, 103, 101, 114, 95, 101, 110, 100, 95, 116, 105, 109, 101, 0, 0, 0, 0, 0, 0, 0, 0, 8, 0, 17, 99, 97, 114, 114, 105, 101, 100, 66, 108, 111, 99, 107, 83, 116, 97, 116, 101, 0, 14, 109, 105, 110, 101, 99, 114, 97, 102, 116, 58, 115, 97, 110, 100, 0
Lna0: .byte 10, 0, 0, 2, 0, 4, 70, 117, 115, 101, 0, 15, 1, 0, 15, 69, 120, 112, 108, 111, 115, 105, 111, 110, 82, 97, 100, 105, 117, 115, 5, 1, 0, 7, 112, 111, 119, 101, 114, 101, 100, 1, 1, 0, 7, 105, 103, 110, 105, 116, 101, 100, 1, 0
Lnb0: .byte 10, 0, 0, 2, 0, 4, 70, 117, 115, 101, 0, 15, 1, 0, 15, 69, 120, 112, 108, 111, 115, 105, 111, 110, 82, 97, 100, 105, 117, 115, 5, 1, 0, 7, 112, 111, 119, 101, 114, 101, 100, 1, 1, 0, 7, 105, 103, 110, 105, 116, 101, 100, 1, 0
Lna1: .byte 10, 0, 0, 0
Lnb1: .byte 10, 0, 0, 2, 0, 4, 70, 117, 115, 101, 0, 30, 1, 0, 15, 69, 120, 112, 108, 111, 115, 105, 111, 110, 82, 97, 100, 105, 117, 115, 3, 1, 0, 7, 112, 111, 119, 101, 114, 101, 100, 0, 1, 0, 7, 105, 103, 110, 105, 116, 101, 100, 0, 0
Lna2: .byte 10, 0, 0, 3, 0, 15, 69, 120, 112, 108, 111, 115, 105, 111, 110, 82, 97, 100, 105, 117, 115, 0, 0, 1, 4, 3, 0, 4, 70, 117, 115, 101, 0, 1, 17, 112, 0
Lnb2: .byte 10, 0, 0, 2, 0, 4, 70, 117, 115, 101, 17, 112, 1, 0, 15, 69, 120, 112, 108, 111, 115, 105, 111, 110, 82, 97, 100, 105, 117, 115, 4, 1, 0, 7, 112, 111, 119, 101, 114, 101, 100, 0, 1, 0, 7, 105, 103, 110, 105, 116, 101, 100, 0, 0
Lna3: .byte 10, 0, 0, 3, 0, 21, 68, 114, 111, 119, 110, 101, 100, 67, 111, 110, 118, 101, 114, 115, 105, 111, 110, 84, 105, 109, 101, 0, 0, 0, 250, 3, 0, 11, 73, 110, 87, 97, 116, 101, 114, 84, 105, 109, 101, 0, 0, 0, 77, 3, 0, 23, 70, 114, 111, 115, 116, 98, 105, 116, 101, 67, 111, 110, 118, 101, 114, 115, 105, 111, 110, 84, 105, 109, 101, 255, 255, 255, 255, 3, 0, 12, 70, 114, 101, 101, 122, 105, 110, 103, 84, 105, 109, 101, 0, 0, 0, 12, 1, 0, 13, 67, 97, 110, 66, 114, 101, 97, 107, 68, 111, 111, 114, 115, 1, 1, 0, 6, 73, 115, 66, 97, 98, 121, 1, 0
Lnb3: .byte 10, 0, 0, 3, 0, 21, 68, 114, 111, 119, 110, 101, 100, 67, 111, 110, 118, 101, 114, 115, 105, 111, 110, 84, 105, 109, 101, 0, 0, 0, 250, 3, 0, 11, 73, 110, 87, 97, 116, 101, 114, 84, 105, 109, 101, 255, 255, 255, 255, 3, 0, 23, 70, 114, 111, 115, 116, 98, 105, 116, 101, 67, 111, 110, 118, 101, 114, 115, 105, 111, 110, 84, 105, 109, 101, 255, 255, 255, 255, 3, 0, 12, 70, 114, 101, 101, 122, 105, 110, 103, 84, 105, 109, 101, 255, 255, 255, 255, 1, 0, 13, 67, 97, 110, 66, 114, 101, 97, 107, 68, 111, 111, 114, 115, 1, 1, 0, 6, 73, 115, 66, 97, 98, 121, 1, 0
Lna4: .byte 10, 0, 0, 3, 0, 21, 68, 114, 111, 119, 110, 101, 100, 67, 111, 110, 118, 101, 114, 115, 105, 111, 110, 84, 105, 109, 101, 255, 255, 255, 251, 0
Lnb4: .byte 10, 0, 0, 3, 0, 21, 68, 114, 111, 119, 110, 101, 100, 67, 111, 110, 118, 101, 114, 115, 105, 111, 110, 84, 105, 109, 101, 0, 0, 0, 0, 3, 0, 11, 73, 110, 87, 97, 116, 101, 114, 84, 105, 109, 101, 255, 255, 255, 255, 3, 0, 23, 70, 114, 111, 115, 116, 98, 105, 116, 101, 67, 111, 110, 118, 101, 114, 115, 105, 111, 110, 84, 105, 109, 101, 255, 255, 255, 255, 3, 0, 12, 70, 114, 101, 101, 122, 105, 110, 103, 84, 105, 109, 101, 255, 255, 255, 255, 1, 0, 13, 67, 97, 110, 66, 114, 101, 97, 107, 68, 111, 111, 114, 115, 0, 1, 0, 6, 73, 115, 66, 97, 98, 121, 0, 0
Lna5: .byte 10, 0, 0, 3, 0, 19, 83, 116, 114, 97, 121, 67, 111, 110, 118, 101, 114, 115, 105, 111, 110, 84, 105, 109, 101, 0, 0, 0, 100, 3, 0, 12, 70, 114, 101, 101, 122, 105, 110, 103, 84, 105, 109, 101, 0, 0, 0, 9, 0
Lnb5: .byte 10, 0, 0, 3, 0, 19, 83, 116, 114, 97, 121, 67, 111, 110, 118, 101, 114, 115, 105, 111, 110, 84, 105, 109, 101, 0, 0, 0, 100, 3, 0, 12, 70, 114, 101, 101, 122, 105, 110, 103, 84, 105, 109, 101, 255, 255, 255, 255, 0
Lna6: .byte 10, 0, 0, 0
Lnb6: .byte 10, 0, 0, 0
Lna7: .byte 10, 0, 0, 3, 0, 4, 83, 105, 122, 101, 0, 0, 0, 3, 1, 0, 11, 119, 97, 115, 79, 110, 71, 114, 111, 117, 110, 100, 1, 0
Lnx0a: .byte 10, 0, 0, 3, 0, 4, 115, 105, 122, 101, 0, 0, 0, 3, 11, 0, 10, 97, 110, 99, 104, 111, 114, 95, 112, 111, 115, 0, 0, 0, 3, 0, 0, 0, 100, 0, 0, 0, 64, 255, 255, 255, 216, 0
Lnx0b: .byte 10, 0, 0, 3, 0, 4, 115, 105, 122, 101, 0, 0, 0, 3, 11, 0, 10, 97, 110, 99, 104, 111, 114, 95, 112, 111, 115, 0, 0, 0, 3, 0, 0, 0, 100, 0, 0, 0, 64, 255, 255, 255, 216, 0
Lnx1a: .byte 10, 0, 0, 3, 0, 4, 115, 105, 122, 101, 0, 0, 0, 70, 0
Lnx1b: .byte 10, 0, 0, 3, 0, 4, 115, 105, 122, 101, 0, 0, 0, 64, 0
Lnx2a: .byte 10, 0, 0, 3, 0, 14, 69, 120, 112, 108, 111, 115, 105, 111, 110, 80, 111, 119, 101, 114, 0, 0, 1, 5, 0
Lnx2b: .byte 10, 0, 0, 1, 0, 14, 69, 120, 112, 108, 111, 115, 105, 111, 110, 80, 111, 119, 101, 114, 5, 0
Lnx3a: .byte 10, 0, 0, 0
Lnx3b: .byte 10, 0, 0, 1, 0, 14, 69, 120, 112, 108, 111, 115, 105, 111, 110, 80, 111, 119, 101, 114, 1, 0
Lnc0: .byte 10, 0, 0, 10, 0, 12, 86, 105, 108, 108, 97, 103, 101, 114, 68, 97, 116, 97, 8, 0, 4, 116, 121, 112, 101, 0, 15, 109, 105, 110, 101, 99, 114, 97, 102, 116, 58, 115, 119, 97, 109, 112, 8, 0, 10, 112, 114, 111, 102, 101, 115, 115, 105, 111, 110, 0, 15, 109, 105, 110, 101, 99, 114, 97, 102, 116, 58, 109, 97, 115, 111, 110, 3, 0, 5, 108, 101, 118, 101, 108, 0, 0, 0, 3, 0, 3, 0, 2, 88, 112, 0, 0, 0, 0, 3, 0, 14, 67, 111, 110, 118, 101, 114, 115, 105, 111, 110, 84, 105, 109, 101, 0, 0, 4, 210, 1, 0, 13, 67, 97, 110, 66, 114, 101, 97, 107, 68, 111, 111, 114, 115, 1, 1, 0, 6, 73, 115, 66, 97, 98, 121, 1, 0
Lnd0: .byte 10, 0, 0, 10, 0, 12, 86, 105, 108, 108, 97, 103, 101, 114, 68, 97, 116, 97, 8, 0, 4, 116, 121, 112, 101, 0, 15, 109, 105, 110, 101, 99, 114, 97, 102, 116, 58, 115, 119, 97, 109, 112, 8, 0, 10, 112, 114, 111, 102, 101, 115, 115, 105, 111, 110, 0, 15, 109, 105, 110, 101, 99, 114, 97, 102, 116, 58, 109, 97, 115, 111, 110, 3, 0, 5, 108, 101, 118, 101, 108, 0, 0, 0, 3, 0, 3, 0, 14, 67, 111, 110, 118, 101, 114, 115, 105, 111, 110, 84, 105, 109, 101, 0, 0, 4, 210, 1, 0, 13, 67, 97, 110, 66, 114, 101, 97, 107, 68, 111, 111, 114, 115, 1, 1, 0, 6, 73, 115, 66, 97, 98, 121, 1, 0   ; Xp is kept by vilfolk.s
Lnc1: .byte 10, 0, 0, 4, 0, 14, 97, 110, 103, 101, 114, 95, 101, 110, 100, 95, 116, 105, 109, 101, 255, 255, 255, 255, 255, 255, 255, 255, 1, 0, 13, 67, 97, 110, 66, 114, 101, 97, 107, 68, 111, 111, 114, 115, 0, 1, 0, 6, 73, 115, 66, 97, 98, 121, 1, 0
Lnd1: .byte 10, 0, 0, 4, 0, 14, 97, 110, 103, 101, 114, 95, 101, 110, 100, 95, 116, 105, 109, 101, 255, 255, 255, 255, 255, 255, 255, 255, 1, 0, 13, 67, 97, 110, 66, 114, 101, 97, 107, 68, 111, 111, 114, 115, 0, 1, 0, 6, 73, 115, 66, 97, 98, 121, 1, 0
Lnc2: .byte 10, 0, 0, 1, 0, 6, 74, 111, 104, 110, 110, 121, 1, 0
Lnd2: .byte 10, 0, 0, 1, 0, 6, 74, 111, 104, 110, 110, 121, 1, 0
Lnc3: .byte 10, 0, 0, 1, 0, 6, 74, 111, 104, 110, 110, 121, 0, 0
Lnd3: .byte 10, 0, 0, 0
Lnc4: .byte 10, 0, 0, 1, 0, 10, 67, 97, 110, 110, 111, 116, 72, 117, 110, 116, 1, 1, 0, 23, 73, 115, 73, 109, 109, 117, 110, 101, 84, 111, 90, 111, 109, 98, 105, 102, 105, 99, 97, 116, 105, 111, 110, 1, 3, 0, 15, 84, 105, 109, 101, 73, 110, 79, 118, 101, 114, 119, 111, 114, 108, 100, 0, 0, 0, 77, 1, 0, 6, 73, 115, 66, 97, 98, 121, 1, 0
Lnd4: .byte 10, 0, 0, 1, 0, 10, 67, 97, 110, 110, 111, 116, 72, 117, 110, 116, 1, 1, 0, 23, 73, 115, 73, 109, 109, 117, 110, 101, 84, 111, 90, 111, 109, 98, 105, 102, 105, 99, 97, 116, 105, 111, 110, 1, 3, 0, 15, 84, 105, 109, 101, 73, 110, 79, 118, 101, 114, 119, 111, 114, 108, 100, 0, 0, 0, 77, 1, 0, 6, 73, 115, 66, 97, 98, 121, 1, 0
Lnc5: .byte 10, 0, 0, 3, 0, 3, 65, 103, 101, 255, 255, 254, 12, 3, 0, 9, 70, 111, 114, 99, 101, 100, 65, 103, 101, 0, 0, 0, 0, 1, 0, 9, 65, 103, 101, 76, 111, 99, 107, 101, 100, 0, 1, 0, 23, 73, 115, 73, 109, 109, 117, 110, 101, 84, 111, 90, 111, 109, 98, 105, 102, 105, 99, 97, 116, 105, 111, 110, 0, 3, 0, 15, 84, 105, 109, 101, 73, 110, 79, 118, 101, 114, 119, 111, 114, 108, 100, 0, 0, 0, 5, 0
Lnd5: .byte 10, 0, 0, 3, 0, 3, 65, 103, 101, 255, 255, 254, 12, 3, 0, 9, 70, 111, 114, 99, 101, 100, 65, 103, 101, 0, 0, 0, 0, 1, 0, 9, 65, 103, 101, 76, 111, 99, 107, 101, 100, 0, 1, 0, 23, 73, 115, 73, 109, 109, 117, 110, 101, 84, 111, 90, 111, 109, 98, 105, 102, 105, 99, 97, 116, 105, 111, 110, 0, 3, 0, 15, 84, 105, 109, 101, 73, 110, 79, 118, 101, 114, 119, 111, 114, 108, 100, 0, 0, 0, 5, 0
Lnc6: .byte 10, 0, 0, 0
Lnc7: .byte 10, 0, 0, 1, 0, 6, 73, 115, 66, 97, 98, 121, 1, 0
Lnd7: .byte 10, 0, 0, 1, 0, 6, 73, 115, 66, 97, 98, 121, 0, 0
Lnd6: .byte 10, 0, 0, 0
Lnf0a: .byte 10, 0, 0, 3, 0, 8, 76, 105, 102, 101, 116, 105, 109, 101, 0, 0, 4, 210, 0
Lnf0b: .byte 10, 0, 0, 3, 0, 8, 76, 105, 102, 101, 116, 105, 109, 101, 0, 0, 4, 210, 0
Lnf1a: .byte 10, 0, 0, 0
Lnf1b: .byte 10, 0, 0, 3, 0, 8, 76, 105, 102, 101, 116, 105, 109, 101, 0, 0, 0, 0, 0
Lnf2a: .byte 10, 0, 0, 3, 0, 21, 68, 114, 111, 119, 110, 101, 100, 67, 111, 110, 118, 101, 114, 115, 105, 111, 110, 84, 105, 109, 101, 0, 0, 0, 250, 3, 0, 11, 73, 110, 87, 97, 116, 101, 114, 84, 105, 109, 101, 0, 0, 0, 77, 3, 0, 23, 70, 114, 111, 115, 116, 98, 105, 116, 101, 67, 111, 110, 118, 101, 114, 115, 105, 111, 110, 84, 105, 109, 101, 0, 0, 0, 9, 3, 0, 12, 70, 114, 101, 101, 122, 105, 110, 103, 84, 105, 109, 101, 0, 0, 0, 12, 1, 0, 13, 67, 97, 110, 66, 114, 101, 97, 107, 68, 111, 111, 114, 115, 1, 1, 0, 6, 73, 115, 66, 97, 98, 121, 1, 0
Lnf2b: .byte 10, 0, 0, 3, 0, 21, 68, 114, 111, 119, 110, 101, 100, 67, 111, 110, 118, 101, 114, 115, 105, 111, 110, 84, 105, 109, 101, 0, 0, 0, 250, 3, 0, 11, 73, 110, 87, 97, 116, 101, 114, 84, 105, 109, 101, 255, 255, 255, 255, 1, 0, 13, 67, 97, 110, 66, 114, 101, 97, 107, 68, 111, 111, 114, 115, 1, 1, 0, 6, 73, 115, 66, 97, 98, 121, 1, 0
Lnf3a: .byte 10, 0, 0, 0
Lnf3b: .byte 10, 0, 0, 3, 0, 21, 68, 114, 111, 119, 110, 101, 100, 67, 111, 110, 118, 101, 114, 115, 105, 111, 110, 84, 105, 109, 101, 255, 255, 255, 255, 3, 0, 11, 73, 110, 87, 97, 116, 101, 114, 84, 105, 109, 101, 255, 255, 255, 255, 1, 0, 13, 67, 97, 110, 66, 114, 101, 97, 107, 68, 111, 111, 114, 115, 0, 1, 0, 6, 73, 115, 66, 97, 98, 121, 0, 0
Lnb8: .byte 10, 0, 0, 3, 0, 4, 83, 105, 122, 101, 0, 0, 0, 0, 1, 0, 11, 119, 97, 115, 79, 110, 71, 114, 111, 117, 110, 100, 0, 0
.text
Lt_nbt:
    ENTER 64
    ADR x20, Lnbt
    mov w21, #0
1:  ldr x9, [x20]
    tbnz x9, #63, 9f
    bl _stub_ents_reset
    ldr x0, [x20]
    movi d0, #0
    movi d1, #0
    movi d2, #0
    bl Lspawn
    mov x19, x0
    mov x0, sp
    ldp x1, x2, [x20, #8]
    bl _nbtr_root
    mov x0, x19
    mov x1, sp
    CKCALL _hostile_nbt_read
    ADR x0, Lnw
    bl _nbtw_init
    ADR x0, Lnw
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x19
    ADR x1, Lnw
    CKCALL _hostile_nbt_write
    ADR x0, Lnw
    bl _nbtw_end
    ADR x9, Lnw
    ldp x0, x22, [x9]
    ldp x1, x2, [x20, #24]
    cmp x22, x2
    mov w23, #0
    b.ne 2f
    bl _memcmp
    cmp w0, #0
    cset w23, eq
2:  mov w0, w23
    CHECK "nbt load and save", x21
    ADR x0, Lnw
    bl _nbtw_free
    add x20, x20, #40
    add w21, w21, #1
    b 1b
9:  LEAVE

; ---------------------------------------------------------------- enderman
; Expected positions and random states: build/t_hostile/gend.py's transcription of enderman.rs.
.section __DATA,__const
.p2align 3
Ldodge: .quad 5, 0xc034328d2e967e5c, 0xbfcae4d870b12200, 0xf1e9dbca1886
    .quad 6, 0xc03c20a0075310ac, 0x4039c5dd820154e6, 0x20154e70a4bb
; yaw of the player's look, stared at or not: 8 blocks away the limit is acos(1 - 0.025 / 8) = 4.53 degrees
Lyaws: .long 0x00000000, 1, 0x40800000, 1, 0xc0800000, 1, 0x40a00000, 0, 0x43340000, 0
.text
; Lender(w1 seed) -> EN* at 0.5, 1, 0.5 on a stone floor
Lender:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    bl _stub_ents_reset
    mov w0, #11
    fmov d0, #0.5
    fmov d1, #1.0
    fmov d2, #0.5
    bl Lspawn
    str x0, [sp, #24]
    add x0, x0, #EN_RNG
    ldr x1, [sp, #16]
    bl _lr_seed
    ldr x0, [sp, #24]
    ldp x29, x30, [sp], #32
    ret
; Lputb(w0 x, w1 y, w2 z, x3 block name)
Lputb:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    str w2, [sp, #24]
    mov x0, x3
    bl Lstate
    mov w4, w0
    ldp w1, w2, [sp, #16]
    ldr w3, [sp, #24]
    ADR x0, _stub_level
    mov w5, #3
    bl _lvl_set
    ldp x29, x30, [sp], #32
    ret
; Lgoal(x0 EN*, x1 GL*, w2 offset of the function) -> w0, with Lgstate as its state
.zerofill __DATA,__bss,Lgstate,128,3
Lgoal:
    ldr x16, [x1, w2, uxtw]
    ldr x1, [x0, #EN_AI]
    ADR x2, Lgstate
    mov x3, #0
    b _ck_call
Lt_ender:
    ENTER 32
    bl _stub_reset
    ADR x9, _ai_player
    str wzr, [x9]
    ADR x9, _stub_light
    str wzr, [x9]
    mov w23, #-32                   ; the floor
1:  mov w24, #-32
2:  mov w0, w23
    mov w1, #0
    mov w2, w24
    CSTR x3, "minecraft:stone"
    bl Lputb
    add w24, w24, #1
    cmp w24, #32
    b.ne 2b
    add w23, w23, #1
    cmp w23, #32
    b.ne 1b
    ADR x20, Ldodge                 ; an arrow does nothing, and it is elsewhere in its next tick
    mov w21, #2
3:  ldr w1, [x20]
    bl Lender
    mov x19, x0
    ADR x9, _stub_calls
    stp wzr, wzr, [x9, #4]
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:arrow"
    bl _reg_find
    mov w1, w0
    mov x0, x19
    fmov s0, #2.0
    mov x2, #1
    CKCALL _hostile_hurt
    ldr s0, [x19, #EN_HEALTH]
    ldr s1, [x19, #EN_MAXHP]
    fcmp s0, s1
    ccmp w0, #0, #0, eq
    cset w0, eq
    CHECK "a projectile misses an enderman", x21
    mov x0, x19
    CKCALL _hostile_tick
    ldp x9, x10, [x19, #EN_POS]
    ldr x11, [x19, #EN_POS + 16]
    ldr x12, [x19, #EN_RNG]
    ldp x13, x14, [x20, #8]
    ldr x15, [x20, #24]
    mov x16, #0x3ff0000000000000
    cmp x9, x13
    ccmp x10, x16, #0, eq
    ccmp x11, x14, #0, eq
    ccmp x12, x15, #0, eq
    cset w0, eq
    CHECK "enderman teleport", x9
    ADR x9, _stub_calls
    ldp w9, w10, [x9, #4]
    cmp w9, #2
    ccmp w10, #1, #0, eq
    cset w0, eq
    CHECK "two sounds and the trail", x9
    add x20, x20, #32
    subs w21, w21, #1
    b.ne 3b
    ; the stare
    mov w1, #1
    bl Lender
    mov x19, x0
    CKCALL _hostile_tick
    fmov d0, #0.5
    ldr d1, L193
    ldr d2, Lm75
    bl Lplayer
    ADR x9, _stub_see
    mov w10, #1
    str w10, [x9]
    ADR x20, Lyaws
    mov w21, #5
4:  ldp w9, w22, [x20], #8
    ADR x10, _ai_player
    stp w9, wzr, [x10, #PV_YAW]
    mov x0, x19
    ADR x1, _gl_ender_look
    mov w2, #GL_USE
    bl Lgoal
    cmp w0, w22
    cset w0, eq
    CHECK "stared at", x21
    subs w21, w21, #1
    b.ne 4b
    ADR x9, _ai_player
    str wzr, [x9, #PV_YAW]
    ADR x9, _hostile_gaze
    mov w10, #1
    str w10, [x9]
    mov x0, x19
    ADR x1, _gl_ender_look
    mov w2, #GL_USE
    bl Lgoal
    ADR x9, _hostile_gaze
    str wzr, [x9]
    cmp w0, #0
    cset w0, eq
    CHECK "a pumpkin on the head", x9
    mov x0, x19
    ADR x1, _gl_ender_look
    mov w2, #GL_USE
    bl Lgoal
    mov x0, x19
    ADR x1, _gl_ender_look
    mov w2, #GL_START
    bl Lgoal
    mov w21, #0                     ; reducedTickDelay(5) = 3 ticks
5:  add w21, w21, #1
    mov x0, x19
    ADR x1, _gl_ender_look
    mov w2, #GL_TICK
    bl Lgoal
    ldr x9, [x19, #EN_TARGET]
    cbnz x9, 6f
    cmp w21, #20
    b.ne 5b
6:  cmp w21, #3
    cset w0, eq
    CHECK "ticks to anger", x21
    ADR x9, _stub_calls
    str wzr, [x9, #4]
    mov x0, x19
    bl Lcustom
    ldr x9, [x19, #EN_AI]
    ldr x9, [x9, #AI_SPEEDATTR]
    ldr x10, L45
    cmp x9, x10
    cset w0, eq
    CHECK "angry speed", x9
    ADR x9, _stub_calls
    ldr w9, [x9, #4]
    cmp w9, #1
    cset w0, eq
    CHECK "stare sound", x9
    ; takes a block it can see and puts it down
    ADR x9, _ai_player
    str wzr, [x9]
    mov w22, #0
7:  mov w0, #1                      ; seed 9 picks 1, 3, 1
    mov w1, #3
    mov w2, #1
    CSTR x3, "minecraft:dirt"
    bl Lputb
    cbz w22, 8f
    mov w0, #0                      ; glass in its own column hides it
    mov w1, #3
    mov w2, #0
    CSTR x3, "minecraft:glass"
    bl Lputb
8:  mov w1, #9
    bl Lender
    mov x19, x0
    CKCALL _hostile_tick
    add x0, x19, #EN_RNG
    mov w1, #9
    bl _lr_seed
    mov x0, x19
    ADR x1, _gl_ender_take
    mov w2, #GL_TICK
    bl Lgoal
    CSTR x0, "minecraft:dirt"
    bl Lstate
    mov w23, w0
    ADR x0, _stub_level
    mov w1, #1
    mov w2, #3
    mov w3, #1
    bl _lvl_get
    ldr w9, [x19, #HD_A]
    cmp w22, #0
    csel w10, w23, wzr, eq          ; in its hands, or still there
    csel w11, wzr, w23, eq
    cmp w9, w10
    ccmp w0, w11, #0, eq
    cset w0, eq
    CHECK "takes a block", x22
    cbnz w22, 10f
    mov x26, x19
    add x0, x19, #EN_RNG
    mov w1, #1
    bl _lr_seed
    mov x0, x19
    ADR x1, _gl_ender_leave
    mov w2, #GL_TICK
    bl Lgoal
    ADR x0, _stub_level
    mov w1, #0
    mov w2, #1
    mov w3, #-1
    bl _lvl_get
    ldr w9, [x19, #HD_A]
    cmp w0, w23
    ccmp w9, #0, #0, eq
    cset w0, eq
    CHECK "puts it down", x9
10: add w22, w22, #1
    cmp w22, #2
    b.ne 7b
    LEAVE
.p2align 3
L193: .double 1.93
Lm75: .double -7.5
L45: .quad 0x3fdccccce0000000

; ---------------------------------------------------------------- the skeleton's shot
.section __TEXT,__const
.p2align 3
Lwant_arrow:                        ; start, direction, speed and uncertainty, damage terms
    .quad 0x3fe0000000000000, 0x3ffa3d70a6000000, 0x3fe0000000000000, 0x400a000000000000, 0x3ff27166ee81d0e8, 0xc014000000000000, 0x40c000003fcccccd, 0x3ff99999a0000000, 0x3fcc28f5c28f5c29
.text
.zerofill __DATA,__bss,Lgot_arrow,96,3
Lcatch:
    ADR x9, Lgot_arrow
    mov w10, #12
1:  ldr x11, [x1], #8
    str x11, [x9], #8
    subs w10, w10, #1
    b.ne 1b
    ret
Lt_arrow:
    ENTER
    bl _stub_ents_reset
    ADR x9, _stub_level
    mov w10, #2
    str w10, [x9, #LVL_DIFFICULTY]
    ldr d0, 7f
    fmov d1, #1.0
    fmov d2, #-4.5
    bl Lplayer
    mov w0, #1
    fmov d0, #0.5
    movi d1, #0
    fmov d2, #0.5
    bl Lspawn
    mov x19, x0
    mov x1, sp
    mov x0, x19
    ADR x1, _stub_level
    mov w2, #0
    bl _hostile_finalize
    ADR x9, _hostile_arrow
    ADR x10, Lcatch
    str x10, [x9]
    ldr x9, [x19, #EN_AI]           ; GBO_SHOOT of its bow goal, the last of the list
    ldr x9, [x9, #AI_SPEC]
    ldr x9, [x9, #SP_GOALS]
1:  ldr x10, [x9, #GE_GOAL]
    ADR x11, _gl_bow_or_melee
    cmp x10, x11
    b.eq 2f
    add x9, x9, #GE_SIZE
    cbnz x10, 1b
2:  ldr x20, [x9, #GE_PARAMS]
    ldp w9, w10, [x20, #GBO_INTERVAL]
    add w21, w9, w10, lsl #8
    mov w9, #(40 + (20 << 8))
    cmp w21, w9
    cset w0, eq
    CHECK "bow intervals", x21
    ldr x9, [x20, #GBO_SHOOT]
    mov x0, x19
    mov x1, #1
    ldr s0, 8f
    blr x9
    mov w21, #0
3:  ADR x9, Lwant_arrow
    ldr x10, [x9, w21, uxtw #3]
    ADR x9, Lgot_arrow
    ldr x11, [x9, w21, uxtw #3]
    cmp x10, x11
    cset w0, eq
    CHECK "arrow", x21
    add w21, w21, #1
    cmp w21, #9
    b.ne 3b
    ADR x9, Lgot_arrow
    ldr x21, [x9, #72]
    cmp x21, #0
    cset w0, eq
    CHECK "a plain skeleton's arrow has no effect", x21
    ADR x9, _hostile_arrow
    str xzr, [x9]
    LEAVE
.p2align 3
7:  .double 3.75
8:  .float 0.8

; ---------------------------------------------------------------- conversions
; the engine's part: SP_CUSTOM once a tick
Lcustom:
    ldr x1, [x0, #EN_AI]
    ldr x9, [x1, #AI_SPEC]
    ldr x9, [x9, #SP_CUSTOM]
    cbz x9, 1f
    br x9
1:  ret
; Lstate(cstr block) -> w0 its default state
Lstate:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    bl _blk_find
    str w0, [sp, #16]
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    ldr w9, [sp, #16]
    add x0, x0, x9, lsl #6
    ldr w0, [x0, #BK_DEFAULT]
    ldp x29, x30, [sp], #32
    ret
; Lconv(w0 species, x1 block it stands in) -> w0 the tick the type changes on, w1 the new type
Lconv:
    ENTER
    mov w20, w0
    mov x21, x1
    bl _stub_reset
    bl _stub_ents_reset
    ADR x9, _ai_player              ; nobody near or far
    str wzr, [x9]
    ADR x9, _stub_light             ; no burning
    str wzr, [x9]
    ADR x9, _stub_living
    ADR x10, Lcustom
    str x10, [x9]
    mov x0, x21
    bl Lstate
    mov w22, w0
    mov w23, #0
1:  ADR x0, _stub_level
    mov w1, #0
    mov w2, w23
    mov w3, #0
    mov w4, w22
    mov w5, #3
    bl _lvl_set
    add w23, w23, #1
    cmp w23, #3
    b.ne 1b
    mov w0, w20
    fmov d0, #0.5
    movi d1, #0
    fmov d2, #0.5
    bl Lspawn
    mov x19, x0
    ldr w24, [x19, #EN_TYPE]
    mov w23, #0
2:  add w23, w23, #1
    mov x0, x19
    CKCALL _hostile_tick
    ldr w9, [x19, #EN_TYPE]
    cmp w9, w24
    b.ne 3f
    cmp w23, #1000
    b.ne 2b
    mov w23, #0
3:  mov w0, w23
    ldr w1, [x19, #EN_TYPE]
    ADR x9, _stub_living
    str xzr, [x9]
    LEAVE

; ---------------------------------------------------------------- reinforcements
; A hard zombie with reinforcements 1.0 on a stone floor in the dark, hurt by the player. Its own
; random is Java seed 3, the level's 42.
Lt_reinforce:
    ENTER
    bl _stub_reset
    bl _stub_ents_reset
    ADR x9, _stub_light
    str wzr, [x9]
    CSTR x0, "minecraft:stone"
    bl Lstate
    mov w20, w0
    mov w21, #-64                   ; every second layer is stone: any even height will do
1:  mov w22, #-32
2:  mov w23, #-32
3:  ADR x0, _stub_level
    mov w1, w22
    mov w2, w21
    mov w3, w23
    mov w4, w20
    mov w5, #3
    bl _lvl_set
    add w23, w23, #1
    cmp w23, #32
    b.ne 3b
    add w22, w22, #1
    cmp w22, #32
    b.ne 2b
    add w21, w21, #3
    cmp w21, #60
    b.lt 1b
    ADR x9, _stub_level
    mov w10, #3
    str w10, [x9, #LVL_DIFFICULTY]
    mov w10, #200                   ; the player is far away
    scvtf d0, w10
    movi d1, #0
    movi d2, #0
    bl Lplayer
    mov w0, #0
    movi d0, #0
    movi d1, #0
    movi d2, #0
    bl Lspawn
    mov x19, x0
    mov x0, x19
    mov w1, #0
    movi d0, #0
    mov x2, #1
    bl _hostile_hurt                ; sets it up; reinforcements 0: nobody comes
    ADR x9, _stub_lastspawn
    ldr x9, [x9]
    cmp x9, x19
    cset w0, eq
    CHECK "no reinforcement at 0", #0
    fmov d0, #1.0
    str d0, [x19, #HX_REINF]
    add x0, x19, #EN_RNG
    mov w1, #3
    bl _lr_seed
    mov x0, x19
    mov w1, #0
    movi d0, #0
    mov x2, #1
    CKCALL _hostile_hurt
    ADR x9, _stub_lastspawn
    ldr x20, [x9]
    cmp x20, x19
    cset w0, ne
    CHECK "a zombie came", #0
    cmp x20, x19
    b.eq 9f
    ldr x21, [x20, #EN_TARGET]
    cmp x21, #1
    cset w0, eq
    CHECK "it hunts the attacker", x21
    mov w22, #0                     ; each offset is 0 or 7..40
4:  add x9, x20, #EN_POS
    ldr d0, [x9, w22, uxtw #3]
    fcvtzs w9, d0
    cmp w9, #0
    cneg w9, w9, mi
    cmp w9, #0
    ccmp w9, #7, #0, ne
    cset w0, eq
    cmp w9, #7
    csinc w0, w0, wzr, lt
    CHECK "reinforcement offset", x22
    add w22, w22, #1
    cmp w22, #3
    b.ne 4b
    ldr d0, [x19, #HX_REINF]
    ldr d1, 8f
    fcmp d0, d1
    cset w0, eq
    CHECK "the caller's chance falls by 0.05", #0
    ADR x9, _stub_level             ; on normal nobody comes
    mov w10, #2
    str w10, [x9, #LVL_DIFFICULTY]
    fmov d0, #1.0
    str d0, [x19, #HX_REINF]
    mov x0, x19
    mov w1, #0
    movi d0, #0
    mov x2, #1
    CKCALL _hostile_hurt
    ADR x9, _stub_lastspawn
    ldr x9, [x9]
    cmp x9, x20
    cset w0, eq
    CHECK "reinforcements on hard only", #0
9:  ADR x9, _stub_level
    mov w10, #2
    str w10, [x9, #LVL_DIFFICULTY]
    LEAVE
.p2align 3
8:  .double 0.95

Lt_convert:
    ENTER
    mov w0, #0                      ; 600 ticks under water, then 301
    CSTR x1, "minecraft:water"
    bl Lconv
    mov w19, w0
    mov w20, w1
    mov w9, #901
    cmp w0, w9
    cset w0, eq
    CHECK "zombie drowns on tick 901", x19
    CSTR x0, "minecraft:drowned"
    bl _ent_find
    cmp w0, w20
    cset w0, eq
    CHECK "into a drowned", x20
    mov w0, #1                      ; 140 ticks in powder snow, then 301
    CSTR x1, "minecraft:powder_snow"
    bl Lconv
    mov w19, w0
    mov w20, w1
    cmp w0, #441
    cset w0, eq
    CHECK "skeleton freezes on tick 441", x19
    CSTR x0, "minecraft:stray"
    bl _ent_find
    cmp w0, w20
    cset w0, eq
    CHECK "into a stray", x20
    mov w0, #5                      ; a drowned thaws into a zombie, on the same clock
    CSTR x1, "minecraft:powder_snow"
    bl Lconv
    mov w19, w0
    cmp w0, #441
    cset w0, eq
    CHECK "drowned freezes on tick 441", x19
    mov w0, #0                      ; a zombie freezes into a frostbite, on the same clock
    CSTR x1, "minecraft:powder_snow"
    bl Lconv
    mov w19, w0
    mov w20, w1
    cmp w0, #441
    cset w0, eq
    CHECK "zombie freezes on tick 441", x19
    CSTR x0, "minecraft:frostbite"
    bl _ent_find
    cmp w0, w20
    cset w0, eq
    CHECK "into a frostbite", x20
    CSTR x0, "minecraft:frostbite"
    bl _ent_find
    CKCALL _hostile_has_young
    mov w9, w0
    CHECK "a frostbite can be a baby", x9
    mov w0, #29
    CSTR x1, "minecraft:powder_snow"
    bl Lconv
    cmp w0, #0
    mov w19, w0
    cset w0, eq
    CHECK "a frostbite stays one in powder snow", x19
    mov w0, #29                     ; 600 ticks under water, then 301
    CSTR x1, "minecraft:water"
    bl Lconv
    mov w19, w0
    mov w20, w1
    mov w9, #901
    cmp w0, w9
    cset w0, eq
    CHECK "frostbite drowns on tick 901", x19
    CSTR x0, "minecraft:zombie"
    bl _ent_find
    cmp w0, w20
    cset w0, eq
    CHECK "into a zombie", x20
    LEAVE

; ---------------------------------------------------------------- endermite
; Endermite.aiStep: gone on its 2400th tick, never while it is persistent; 3 experience
Lt_mite:
    ENTER
    mov w20, #0                     ; 1 = persistent
1:  bl _stub_reset
    bl _stub_ents_reset
    ADR x9, _stub_removed
    str wzr, [x9]
    mov w0, #28
    movi d0, #0
    movi d1, #0
    movi d2, #0
    bl Lspawn
    mov x19, x0
    cbnz w20, 11f
    CKCALL _hostile_xp
    mov w21, w0
    cmp w0, #3
    cset w0, eq
    CHECK "endermite xp", x21
11: ldr w9, [x19, #EN_FLAGS]
    mov w10, #EF2_PERSIST
    orr w10, w9, w10
    cmp w20, #0
    csel w9, w9, w10, eq
    str w9, [x19, #EN_FLAGS]
    mov w21, #0
2:  add w21, w21, #1
    mov x0, x19
    CKCALL _hostile_tick
    ADR x9, _stub_removed
    ldr w9, [x9]
    cbnz w9, 3f
    mov w9, #2600
    cmp w21, w9
    b.ne 2b
    mov w21, #0
3:  mov w9, #2400
    cmp w20, #0
    csel w9, w9, wzr, eq
    cmp w21, w9
    cset w0, eq
    CHECK "endermite's life", x21
    add w20, w20, #1
    cmp w20, #2
    b.ne 1b
    bl _stub_ents_reset
    LEAVE

; ---------------------------------------------------------------- cubes
; magma, size, aggressive; the hops in 400 ticks and the sum of their ticks (random seed 7)
.section __DATA,__const
.p2align 2
Lhops:
    .long 9, 1, 0, 20, 3843
    .long 9, 4, 1, 58, 11822
    .long 10, 1, 0, 5, 839
    .long 10, 4, 1, 16, 3099
; species, size, damage of a touch as f32, touches
Ltouch:
    .long 9, 1, 0, 0
    .long 9, 2, 0x40000000, 1
    .long 10, 1, 0x40400000, 1
    .long 10, 4, 0x40c00000, 1
.text
; Lcube(w0 species, w1 size) -> EN* at (10, 64, 20), set up through its NBT
Lcube:
    stp x29, x30, [sp, #-112]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    ADR x9, Lcubetag
    sub w1, w1, #1
    strb w1, [x9, #13]
    fmov d0, #10.0
    mov w9, #64
    scvtf d1, w9
    fmov d2, #20.0
    bl Lspawn
    mov x19, x0
    add x0, sp, #32
    ADR x1, Lcubetag
    mov x2, #15
    bl _nbtr_root
    mov x0, x19
    add x1, sp, #32
    bl _hostile_nbt_read
    mov x0, x19
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #112
    ret
.data
Lcubetag: .byte 10, 0, 0, 3, 0, 4, 83, 105, 122, 101, 0, 0, 0, 0, 0
.text
; the end of a dead body: what entity.s does on its 20th tick
Lgone:
    mov w9, #20
    str w9, [x0, #EN_DEATHTIME]
    b _ent_remove
Lt_cube:
    ENTER 32
    bl _stub_reset
    bl _stub_ents_reset
    ADR x20, Lhops
    mov w21, #0
1:  ldp w0, w1, [x20]
    bl Lcube
    mov x19, x0
    ldr x22, [x0, #EN_AI]
    ldr w9, [x20, #8]
    str w9, [x22, #AI_USER + 4]
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_GROUND
    str w9, [x19, #EN_FLAGS]
    add x0, x19, #EN_RNG
    mov w1, #7
    bl _lr_seed
    mov w23, #0                     ; tick, hops, sum
    mov w24, #0
    mov w25, #0
2:  add w23, w23, #1
    mov w9, #MOP_MOVE
    str w9, [x22, #AI_MOP]
    fmov d0, #1.0
    str d0, [x22, #AI_MSPD]
    str wzr, [x22, #AI_FLAGS]
    ldr x9, [x22, #AI_SPEC]
    ldr x16, [x9, #SP_MOVEFN]
    mov x0, x19
    mov x1, x22
    bl _ck_call
    ldr w9, [x22, #AI_FLAGS]
    ldr s0, [x19, #EN_SPEED]        ; it only pushes on the tick of a hop
    fcmp s0, #0.0
    cset w10, gt
    and w9, w9, #1
    cmp w9, w10
    b.eq 3f
    add w25, w25, #1000
3:  cbz w9, 4f
    add w24, w24, #1
    add w25, w25, w23
4:  cmp w23, #400
    b.ne 2b
    ldp w9, w10, [x20, #12]
    cmp w9, w24
    ccmp w10, w25, #0, eq
    cset w0, eq
    CHECK "cube hops", x24
    add x20, x20, #20
    add w21, w21, #1
    cmp w21, #4
    b.ne 1b
    ldr d0, [x22, #AI_SPEEDATTR]    ; size 4: 0.2F + 0.1F * 4 = 0.6F
    fcvt s0, d0
    fmov w9, s0
    MOV32 w10, 0x3f19999a
    cmp w9, w10
    cset w0, eq
    CHECK "cube speed", x9
    ldr w9, [x19, #E_ARMOR]         ; 12
    MOV32 w10, 0x41400000
    cmp w9, w10
    cset w0, eq
    CHECK "magma cube armour", x9
    ; Horizon's split_uses_parent_random_and_width_for_both_cube_types: random seed 0, size 4
    mov w26, #9
5:  bl _stub_ents_reset
    mov w0, w26
    mov w1, #4
    bl Lcube
    mov x19, x0
    add x0, x19, #EN_RNG
    mov w1, #0
    bl _lr_seed
    ldr w9, [x19, #EN_FLAGS]
    and w9, w9, #~EF2_ALIVE
    str w9, [x19, #EN_FLAGS]
    ADR x9, _stub_living
    ADR x10, Lgone
    str x10, [x9]
    mov x0, x19
    CKCALL _hostile_tick
    ADR x9, _stub_living
    str xzr, [x9]
    ldr x9, [x19, #EN_RNG]
    MOV64 x10, 67704983304270
    cmp x9, x10
    cset w0, eq
    CHECK "split draws", x9
    ADR x9, _stub_lastspawn
    ldr x22, [x9]
    ldr w9, [x22, #EN_ID]           ; the parent is 1, the children 2 and 3
    cmp w9, #3
    cset w0, eq
    CHECK "split into two", x9
    sub x21, x22, #E_STRIDE
    fmov d8, #10.0
    fmov d9, #20.0
    MOV32 w9, 0x3f051eb8            ; 0.52F
    fmov s1, w9
    fcvt d10, s1
    ldp d0, d1, [x21, #EN_POS]
    ldr d2, [x21, #EN_POS + 16]
    fsub d3, d8, d10
    fsub d4, d9, d10
    fcmp d0, d3
    cset w0, eq
    fcmp d2, d4
    cset w9, eq
    and w0, w0, w9
    ldr d5, L645
    fcmp d1, d5
    cset w9, eq
    and w0, w0, w9
    CHECK "first half's place", x26
    ldr d0, [x22, #EN_POS]
    fadd d3, d8, d10
    fcmp d0, d3
    cset w0, eq
    CHECK "second half's place", x26
    MOV32 w9, 13949265
    ldr s0, [x21, #EN_YAW]
    bl Lyaw
    CHECK "first half's yaw", x26
    MOV32 w9, 4035531
    ldr s0, [x22, #EN_YAW]
    bl Lyaw
    CHECK "second half's yaw", x26
    ldr w9, [x22, #HD_A]
    ldr s0, [x22, #EN_HEALTH]
    fmov s1, #4.0
    fcmp s0, s1
    ccmp w9, #2, #0, eq
    cset w0, eq
    CHECK "half the size, health 4", x9
    ldr w9, [x22, #EN_WIDTH]        ; 0.52F * 2
    MOV32 w10, 0x3f851eb8
    cmp w9, w10
    cset w0, eq
    CHECK "half's width", x9
    add w26, w26, #1
    cmp w26, #11
    b.ne 5b
    ; touching the player
    ADR x9, _stub_see
    mov w10, #1
    str w10, [x9]
    ADR x20, Ltouch
    mov w21, #0
6:  bl _stub_ents_reset
    ADR x9, _stub_hit
    str xzr, [x9]
    str wzr, [x9, #8]
    ADR x9, _hostile_vt
    ADR x10, Lfakevt
    str x10, [x9]
    ldp w0, w1, [x20]
    bl Lcube
    mov x19, x0
    fmov d0, #10.0
    mov w9, #64
    scvtf d1, w9
    fmov d2, #21.0
    bl Lplayer
    mov x0, x19
    CKCALL _hostile_tick
    ADR x9, _stub_hit
    ldr w10, [x9]
    ldr w11, [x9, #8]
    ldp w12, w13, [x20, #8]
    cmp w10, w13
    ccmp w11, w12, #0, eq
    cset w0, eq
    CHECK "cube touches the player", x21
    add x20, x20, #16
    add w21, w21, #1
    cmp w21, #4
    b.ne 6b
    LEAVE
.p2align 3
L645: .double 64.5
; Lyaw(s0, w9 24 bits) -> w0 1 when s0 = w9 / 2^24 * 360
Lyaw:
    ucvtf s1, w9
    mov w9, #0x4b800000
    fmov s2, w9
    fdiv s1, s1, s2
    mov w9, #360
    scvtf s2, w9
    fmul s1, s1, s2
    fcmp s0, s1
    cset w0, eq
    ret

; ---------------------------------------------------------------- what a hit leaves behind
; species, difficulty, day time and inhabited as in Lcfg row, effect name, ticks (0 = no effect)
.section __DATA,__const
.p2align 3
Lhits:
    .quad 4, 3, Lpois, 0            ; husk, hard: effective 6.5625 -> 6 * 140
    .quad 4, 2, Lhung, 280          ; hard at time 0: 2.25 -> 2 * 140
    .quad 4, 3, Lhung, 840
    .quad 0, 3, Lhung, 0            ; a zombie has none
    .quad 29, 0, Lfrz, 60           ; frostbite: three seconds whatever the difficulty
    .quad 29, 3, Lfrz, 60
    .quad -1
.section __TEXT,__cstring,cstring_literals
Lpois: .asciz "minecraft:poison"
Lhung: .asciz "minecraft:hunger"
Lfrz: .asciz "minecraft:freezing"
.text
Lt_hits:
    ENTER
    ADR x9, _hostile_vt
    ADR x10, Lfakevt
    str x10, [x9]
    ADR x20, Lhits
    mov w21, #0
1:  ldr x9, [x20]
    tbnz x9, #63, 9f
    ldr x9, [x20, #8]
    ADR x10, Lcfg
    add x10, x10, x9, lsl #5
    ldp x11, x12, [x10]
    ldr x13, [x10, #16]
    ADR x9, _stub_level
    str w11, [x9, #LVL_DIFFICULTY]
    str x12, [x9, #LVL_DAYTIME]
    ADR x9, _hostile_inhabited
    str x13, [x9]
    ADR x9, _stub_effect
    stp xzr, xzr, [x9]
    bl _stub_ents_reset
    ldr x0, [x20]
    movi d0, #0
    movi d1, #0
    movi d2, #0
    bl Lspawn
    mov x19, x0
    mov w1, #0
    movi d0, #0
    mov x2, #0
    bl _hostile_hurt                ; sets it up
    ldr x9, [x19, #EN_AI]
    ldr x9, [x9, #AI_SPEC]
    ldr x16, [x9, #SP_HURT]
    mov x0, x19
    mov x1, #1
    bl _ck_call
    ldr x0, [x20, #16]
    bl _eff_find
    ADR x9, _stub_effect
    ldp w10, w11, [x9]
    ldr w12, [x9, #EI_DUR]
    cmp w10, w0
    csel w12, w12, wzr, eq
    ldr x13, [x20, #24]
    cmp w12, w13
    cset w0, eq
    CHECK "hit effect", x21
    add x20, x20, #32
    add w21, w21, #1
    b 1b
9:  ADR x9, _stub_level
    mov w10, #2
    str w10, [x9, #LVL_DIFFICULTY]
    str xzr, [x9, #LVL_DAYTIME]
    ADR x9, _hostile_inhabited
    str xzr, [x9]
    LEAVE
.zerofill __DATA,__bss,Lfakevt,VT_SIZE,4

; ---------------------------------------------------------------- witch, silverfish, phantom, blaze, ghast, guardian
; Expected bits: build/t_hostile/gent.py's transcription of phantom.rs, guardian.rs and witch.rs.
.section __DATA,__const
.p2align 3
Lphx: .quad 0x3fee3ded1e3b0299, 0x40504b8df76f3e91, 0x3fe03f9d57e5f012, 0xbfa53c1f70649fbe, 0x3f91166b1a620e9e, 0xbfb6004163045e0b
    .long 0xc3340000, 0x4183351a, 0x3e4ccccd
.p2align 3
Lgux: .quad 0x3f555206eae2db32, 0xbf71d318e685e2f2, 0xbf7e3a80de631216
    .long 0x438c0000, 0x3e300000
.p2align 3
Lphto: .double 20.25, 70.5, -9.75
Lguto: .double 8.0, 60.5, -3.25
.text
.set HDX_CHARGED, 1
.set HDX_DRINK, 16384
.set HDX_SWOOP, 131072
.set HDX_MOVING, 262144
; Lnew(w0 species, w1 seed) -> EN* at (0.5, 64, 0.5), set up, that seed, kept for good; nothing shot or hurt yet
Lnew:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    bl _stub_ents_reset
    ADR x9, _stub_shot
    str xzr, [x9]
    ADR x9, _stub_hit
    str xzr, [x9]
    ADR x9, _stub_see
    mov w10, #1
    str w10, [x9]
    ADR x9, _stub_calls
    str xzr, [x9]
    str wzr, [x9, #8]
    ADR x9, Lgstate
    mov w10, #16
1:  str xzr, [x9], #8
    subs w10, w10, #1
    b.ne 1b
    ldr w0, [sp, #16]
    fmov d0, #0.5
    mov w9, #64
    scvtf d1, w9
    fmov d2, #0.5
    bl Lspawn
    str x0, [sp, #24]
    mov w1, #0
    movi d0, #0
    mov x2, #0
    bl _hostile_hurt                ; sets it up
    ldr x0, [sp, #24]
    ldr w9, [x0, #EN_FLAGS]
    mov w10, #EF2_PERSIST
    orr w9, w9, w10
    str w9, [x0, #EN_FLAGS]
    ldr s0, [x0, #EN_MAXHP]
    str s0, [x0, #EN_HEALTH]
    mov x9, #1
    str x9, [x0, #EN_TARGET]
    ldr w1, [sp, #20]
    add x0, x0, #EN_RNG
    bl _lr_seed
    ADR x9, _stub_hit
    str xzr, [x9]
    ldr x0, [sp, #24]
    ldp x29, x30, [sp], #32
    ret
; Lcallsp(x0 EN*, w1 offset of a function in SP) with its AI as the second argument
Lcallsp:
    mov w9, w1
    ldr x1, [x0, #EN_AI]
    ldr x10, [x1, #AI_SPEC]
    ldr x16, [x10, w9, uxtw]
    b _ck_call
; Lshoots(x0 EN*, x1 GL*, w2 ticks) -> w0 shots, w1 the sum of their ticks, w2 the sum of the hits' ticks, w3 hits
Lshoots:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, #0                     ; tick, sums, counts
    mov w23, #0
    mov w24, #0
    mov w25, #0
    mov w26, #0
1:  add w22, w22, #1
    mov x0, x19
    mov x1, x20
    mov w2, #GL_TICK
    bl Lgoal
    ADR x9, _stub_shot
    ldr w10, [x9]
    cmp w10, w25
    csel w11, w22, wzr, ne
    add w23, w23, w11
    mov w25, w10
    ADR x9, _stub_hit
    ldr w10, [x9]
    cmp w10, w26
    csel w11, w22, wzr, ne
    add w24, w24, w11
    mov w26, w10
    cmp w22, w21
    b.ne 1b
    mov w0, w25
    mov w1, w23
    mov w2, w24
    mov w3, w26
    LEAVE
Lt_more:
    ENTER 32
    bl _stub_reset
    ADR x9, _hostile_vt
    ADR x10, Lfakevt
    str x10, [x9]
    ADR x9, _stub_level
    mov w10, #2
    str w10, [x9, #LVL_DIFFICULTY]
    ; witch: on fire with seed 9 it draws its potion on tick 6 and has drunk 33 ticks later
    mov w0, #12
    mov w1, #9
    bl Lnew
    mov x19, x0
    str xzr, [x19, #EN_TARGET]
    mov w9, #1000
    str w9, [x19, #EN_FIRE]
    mov w20, #0
1:  add w20, w20, #1
    mov x0, x19
    CKCALL _hostile_tick
    ldr w9, [x19, #HD_FLAGS]
    tbnz w9, #14, 2f
    cmp w20, #100
    b.ne 1b
2:  cmp w20, #6
    cset w0, eq
    CHECK "witch takes a potion", x20
    ldr x9, [x19, #EN_RNG]
    MOV64 x10, 115278354954641
    cmp x9, x10
    cset w0, eq
    CHECK "witch draws", x9
    ldr x9, [x19, #EN_AI]           ; 0.25 slower while it drinks: 0 left
    ldr d0, [x9, #AI_SPEEDATTR]
    fcmp d0, #0.0
    cset w0, eq
    CHECK "witch stands still to drink", #0
    CSTR x0, "minecraft:potion"
    bl _item_find
    ldr w9, [x19, #EN_EQUIP]
    cmp w0, w9
    cset w0, eq
    CHECK "witch holds a potion", x9
3:  add w20, w20, #1
    mov x0, x19
    CKCALL _hostile_tick
    ldr w9, [x19, #HD_FLAGS]
    tbz w9, #14, 4f
    cmp w20, #100
    b.ne 3b
4:  cmp w20, #39
    cset w0, eq
    CHECK "witch has drunk", x20
    CSTR x0, "minecraft:fire_resistance"
    bl _eff_find
    ADR x9, _stub_effect
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    mov w13, #3600
    cmp w10, w0
    ccmp w11, #0, #0, eq
    ccmp w12, w13, #0, eq
    cset w0, eq
    CHECK "witch resists fire", x12
    ldr s0, [x19, #EN_MAXHP]        ; 15% of magic
    str s0, [x19, #EN_HEALTH]
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:magic"
    bl _reg_find
    mov w1, w0
    mov x0, x19
    mov w9, #20
    scvtf s0, w9
    mov x2, #1
    CKCALL _hostile_hurt
    ldp s0, s1, [x19, #EN_HEALTH]
    fsub s0, s1, s0                 ; 20 * 0.15F
    fmov s1, #3.0
    fabd s0, s0, s1
    MOV32 w9, 0x37800000
    fmov s1, w9
    fcmp s0, s1
    cset w0, mi
    CHECK "witch resists magic", #0
    ; silverfish: the infested stone next to it breaks on the 10th tick after a hit, not before
    mov w0, #13
    mov w1, #1
    bl Lnew
    mov x19, x0
    mov w0, #2
    mov w1, #63
    mov w2, #0
    CSTR x3, "minecraft:infested_stone"
    bl Lputb
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:player_attack"
    bl _reg_find
    mov w1, w0
    mov x0, x19
    fmov s0, #1.0
    mov x2, #1
    CKCALL _hostile_hurt
    mov w20, #0
5:  add w20, w20, #1
    mov x0, x19
    ADR x1, _gl_silver_wake
    mov w2, #GL_USE
    bl Lgoal
    cbz w0, 6f
    mov x0, x19
    ADR x1, _gl_silver_wake
    mov w2, #GL_TICK
    bl Lgoal
    ADR x0, _stub_level
    mov w1, #2
    mov w2, #63
    mov w3, #0
    bl _lvl_get
    cbz w0, 6f
    cmp w20, #50
    b.ne 5b
6:  cmp w20, #10
    cset w0, eq
    CHECK "silverfish calls its friends", x20
    ; phantom: 60 ticks of its move control, bumping into something on the 31st
    mov w0, #14
    mov w1, #1
    bl Lnew
    mov x19, x0
    ldr x20, [x19, #EN_AI]
    ADR x9, Lphto
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    add x9, x20, #AI_USER
    stp d0, d1, [x9, #16]
    str d2, [x9, #32]
    mov w21, #0
7:  ldr w9, [x19, #EN_FLAGS]
    and w9, w9, #~EF2_HCOLLIDE
    orr w10, w9, #EF2_HCOLLIDE
    cmp w21, #30
    csel w9, w10, w9, eq
    str w9, [x19, #EN_FLAGS]
    mov x0, x19
    mov w1, #SP_MOVEFN
    bl Lcallsp
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS + 16]
    ldp d3, d4, [x19, #EN_VEL]
    ldr d5, [x19, #EN_VEL + 16]
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    stp d0, d1, [x19, #EN_POS]
    str d2, [x19, #EN_POS + 16]
    add w21, w21, #1
    cmp w21, #60
    b.ne 7b
    ADR x22, Lphx
    ldp x9, x10, [x22]
    ldp x11, x12, [x19, #EN_POS]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    ldr x9, [x22, #16]
    ldr x11, [x19, #EN_POS + 16]
    ccmp x9, x11, #0, eq
    cset w0, eq
    CHECK "phantom's place", x11
    ldp x9, x10, [x22, #24]
    ldp x11, x12, [x19, #EN_VEL]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    cset w0, eq
    CHECK "phantom's velocity", x11
    ldp w9, w10, [x22, #48]
    ldr w11, [x19, #EN_YAW]
    ldr w12, [x19, #EN_PITCH]
    cmp w9, w11
    ccmp w10, w12, #0, eq
    ldr w9, [x22, #56]
    ldr w13, [x20, #AI_USER + 12]
    ccmp w9, w13, #0, eq
    cset w0, eq
    CHECK "phantom's yaw, pitch and speed", x11
    ; it dives on the 5th tick, bites once, and rises
    mov w0, #14
    mov w1, #2
    bl Lnew
    mov x19, x0
    ldr x20, [x19, #EN_AI]
    fmov d0, #0.5
    mov w9, #50
    scvtf d1, w9
    fmov d2, #0.5
    bl Lplayer
    mov x0, x19
    ADR x1, _gl_phantom_strategy
    mov w2, #GL_START
    bl Lgoal
    add x11, x20, #AI_USER
    ldp w9, w10, [x11]              ; anchor: 70 to 89 over (0, 0)
    ldr w11, [x20, #AI_USER + 8]
    sub w10, w10, #70
    orr w9, w9, w11
    cmp w10, #20
    ccmp w9, #0, #0, lo
    cset w0, eq
    CHECK "phantom's anchor", x10
    mov w21, #0
8:  add w21, w21, #1
    mov x0, x19
    ADR x1, _gl_phantom_strategy
    mov w2, #GL_TICK
    bl Lgoal
    ldr w9, [x19, #HD_FLAGS]
    tbnz w9, #17, 9f
    cmp w21, #50
    b.ne 8b
9:  cmp w21, #5
    cset w0, eq
    CHECK "phantom dives", x21
    ADR x9, Lgstate                 ; the next dive is 8 to 11 seconds away, in half ticks
    ldr w9, [x9]
    sub w10, w9, #80
    cmp w10, #31
    cset w0, lo
    CHECK "phantom's next dive", x9
    ldp d0, d1, [x19, #EN_POS]
    fmov d2, #1.0
    bl Lplayer
    mov x0, x19
    ADR x1, _gl_phantom_sweep
    mov w2, #GL_TICK
    bl Lgoal
    ADR x9, _stub_hit
    ldr w10, [x9]
    ldr w11, [x9, #8]
    ldr w12, [x19, #HD_FLAGS]
    and w12, w12, #HDX_SWOOP
    MOV32 w13, 0x40000000           ; the type's 2: setPhantomSize(0) changes nothing, so 6 + size never comes
    cmp w10, #1
    ccmp w12, #0, #0, eq
    ccmp w11, w13, #0, eq
    cset w0, eq
    CHECK "phantom bites", x11
    ; blaze: lit on tick 1, shots at 61, 67, 73, then 100 and 60 ticks to the next at 239 and 245
    mov w0, #15
    mov w1, #1
    bl Lnew
    mov x19, x0
    fmov d0, #6.5
    mov w9, #64
    scvtf d1, w9
    fmov d2, #0.5
    bl Lplayer
    mov x0, x19
    ADR x1, _gl_blaze_attack
    mov w2, #245
    bl Lshoots
    cmp w0, #5
    mov w10, #440 + 245
    ccmp w1, w10, #0, eq
    mov w20, w1
    cset w0, eq
    CHECK "blaze's shots", x20
    ADR x9, _stub_shot
    ldr w10, [x9, #4]
    mov w21, w10
    CSTR x0, "minecraft:small_fireball"
    bl _ent_find
    cmp w0, w21
    cset w0, eq
    CHECK "a small fireball", x21
    ldr w9, [x19, #HD_FLAGS]
    tst w9, #HDX_CHARGED
    cset w0, ne
    CHECK "blaze burns", x9
    mov w0, #15                     ; close up it strikes on ticks 1, 21 and 41
    mov w1, #1
    bl Lnew
    mov x19, x0
    fmov d0, #1.5
    mov w9, #64
    scvtf d1, w9
    fmov d2, #0.5
    bl Lplayer
    mov x0, x19
    ADR x1, _gl_blaze_attack
    mov w2, #60
    bl Lshoots
    mov w20, w2
    cmp w3, #3
    mov w9, #63
    ccmp w2, w9, #0, eq
    ccmp w0, #0, #0, eq
    cset w0, eq
    CHECK "blaze strikes", x20
    ; ghast: a fireball on tick 20, the next 60 ticks later
    mov w0, #16
    mov w1, #1
    bl Lnew
    mov x19, x0
    fmov d0, #0.5
    mov w9, #64
    scvtf d1, w9
    fmov d2, #20.0
    bl Lplayer
    mov x0, x19
    ADR x1, _gl_ghast_shoot
    mov w2, #100
    bl Lshoots
    mov w20, w1
    mov w9, #100
    cmp w0, #2
    ccmp w1, w9, #0, eq
    cset w0, eq
    CHECK "ghast's shots", x20
    ADR x9, _stub_shot
    ldp d0, d1, [x9, #16]           ; 15.5 blocks from its mouth, which is 4 before it
    ldr d2, [x9, #32]
    ldr x10, [x9, #40]
    ldr d3, [x10, #EN_EXTRA + 16]   ; blast power 1
    fmov d4, #1.0
    fmov d5, #15.5
    fcmp d3, d4
    cset w0, eq
    fcmp d2, d5
    cset w9, eq
    and w0, w0, w9
    movi d6, #0
    fcmp d1, d6                     ; its middle is 2 up, the player's 0.9, and it aims 0.5 above its own
    cset w9, mi
    and w0, w0, w9
    CHECK "ghast's aim", #0
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:fireball"
    bl _reg_find
    mov w1, w0
    mov x0, x19
    fmov s0, #6.0
    mov x2, #1
    CKCALL _hostile_hurt
    ldp s0, s1, [x19, #EN_HEALTH]
    fsub s0, s1, s0
    fcvtzs w9, s0
    cmp w9, #1000
    cset w0, eq
    CHECK "ghast and its own fireball", x9
    ; guardian: the beam on tick 10, the strike on tick 90
    mov w0, #17
    mov w1, #1
    bl Lnew
    mov x19, x0
    fmov d0, #6.5
    mov w9, #64
    scvtf d1, w9
    fmov d2, #0.5
    bl Lplayer
    mov x0, x19
    ADR x1, _gl_guardian_attack
    mov w2, #GL_START
    bl Lgoal
    mov w20, #0
10: add w20, w20, #1
    mov x0, x19
    ADR x1, _gl_guardian_attack
    mov w2, #GL_TICK
    bl Lgoal
    ldr w9, [x19, #HD_FLAGS]
    tbnz w9, #0, 11f
    cmp w20, #50
    b.ne 10b
11: cmp w20, #10
    cset w0, eq
    CHECK "guardian's beam", x20
12: add w20, w20, #1
    mov x0, x19
    ADR x1, _gl_guardian_attack
    mov w2, #GL_TICK
    bl Lgoal
    ADR x9, _stub_hit
    ldr w9, [x9]
    cbnz w9, 13f
    cmp w20, #200
    b.ne 12b
13: ldr x10, [x19, #EN_TARGET]
    cmp w20, #90
    ccmp w9, #2, #0, eq
    ccmp x10, #0, #0, eq
    cset w0, eq
    CHECK "guardian strikes twice and lets go", x20
    ADR x9, _stub_hit
    str xzr, [x9]
    CSTR x0, "minecraft:damage_type" ; the spikes
    CSTR x1, "minecraft:thorns"
    bl _reg_find
    mov w21, w0
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:player_attack"
    bl _reg_find
    mov w1, w0
    mov x0, x19
    fmov s0, #1.0
    mov x2, #1
    CKCALL _hostile_hurt
    ADR x9, _stub_hit
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    MOV32 w13, 0x40000000
    cmp w10, #1
    ccmp w11, w21, #0, eq
    ccmp w12, w13, #0, eq
    cset w0, eq
    CHECK "guardian's spikes", x11
    CSTR x0, "minecraft:damage_type" ; not for an arrow
    CSTR x1, "minecraft:arrow"
    bl _reg_find
    mov w1, w0
    mov x0, x19
    fmov s0, #1.0
    mov x2, #1
    CKCALL _hostile_hurt
    ADR x9, _stub_hit
    ldr w10, [x9]
    cmp w10, #1
    cset w0, eq
    CHECK "no spikes for an arrow", x10
    ; its move control, once: age 37, id 1, yaw 10, speed 0.125 towards 0.5
    ldr x20, [x19, #EN_AI]
    ADR x9, _stub_idle
    str wzr, [x9]
    ADR x9, Lguto
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    fmov d3, #1.0
    mov x0, x19
    bl _ai_want
    mov w9, #37
    str w9, [x19, #EN_AGE]
    mov w9, #1
    str w9, [x19, #EN_ID]
    fmov s0, #10.0
    str s0, [x19, #EN_YAW]
    fmov s0, #0.125
    str s0, [x19, #EN_SPEED]
    fmov d0, #0.5
    str d0, [x20, #AI_SPEEDATTR]
    stp xzr, xzr, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL + 16]
    mov x0, x19
    mov w1, #SP_MOVEFN
    bl Lcallsp
    ADR x9, _stub_idle
    mov w10, #1
    str w10, [x9]
    ADR x22, Lgux
    ldp x9, x10, [x22]
    ldp x11, x12, [x19, #EN_VEL]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    ldr x9, [x22, #16]
    ldr x11, [x19, #EN_VEL + 16]
    ccmp x9, x11, #0, eq
    cset w0, eq
    CHECK "guardian's push", x11
    ldp w9, w10, [x22, #24]
    ldr w11, [x19, #EN_YAW]
    ldr w12, [x19, #EN_SPEED]
    cmp w9, w11
    ccmp w10, w12, #0, eq
    cset w0, eq
    CHECK "guardian's yaw and speed", x11
    LEAVE

; ---------------------------------------------------------------- zombie villager, pillager, piglins, hoglin, wither skeleton
; Expected numbers: build/t_hostile/gseven.py's transcription of illager.rs, undead.rs, zombie_villager.rs and
; piglin.rs.
.section __DATA,__const
.p2align 3
; species, own seed, level seed, player x, y, z, then shots, the sum of their ticks, paths, sounds, own and level random
Lcx:
    .quad 19, 7, 99
    .double 5.5, 66.0, 3.5
    .quad 5, 791, 1, 23, 252561059826467, 110227850857212
    .quad 22, 8, 98
    .double 8.0, 64.0, 0.5
    .quad 5, 881, 10, 20, 175930976354706, 69066937201746
    .quad -1
Lzpx: .quad 6, 761, 77952491525348                    ; sound tick, anger after 200 ticks, random
Lcux: .quad 1, 296, 226114461695097                  ; seed, tick it is cured, random
Lhgx: .quad 0x41000000, 0x3fcebdc1625d5337, 0x3fd3940380000000, 0x3fa66e6a86bc4c99, 0x9ca01ce0b1ec                   ; amount, push, random
Lcxdy: .quad 0x4001ab65db368b82
.zerofill __DATA,__bss,Lhook,64,3
.text
; Lcatch2(EN*, HA*): Lcatch and a count
Lcatch2:
    ADR x9, Lhook
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    b Lcatch
; Lpushed(d0, d1, d2): _hostile_push
Lpushed:
    ADR x9, Lhook
    stp d0, d1, [x9]
    str d2, [x9, #16]
    ret
; Ldiff(LVL*, w1, w2, w3) -> s0 6.75: _hostile_difficulty
Ldiff:
    ADR x9, Lhook
    stp w1, w2, [x9]
    str w3, [x9, #8]
    fmov s0, #6.75
    ret
; Lbiome(LVL*, w1, w2, w3) -> w0: the swamp everywhere
Lbiome:
    ADR x9, Lhook
    ldr w0, [x9, #32]
    ret
; Lcured(EN*) -> w0 1
Lcured:
    ADR x9, Lhook
    ldr w10, [x9, #40]
    add w10, w10, #1
    str w10, [x9, #40]
    mov w0, #1
    ret
; Lparams(EN*, GL*) -> x0 the parameters of that goal in its own list
Lparams:
    ldr x9, [x0, #EN_AI]
    ldr x9, [x9, #AI_SPEC]
    ldr x9, [x9, #SP_GOALS]
1:  ldr x10, [x9, #GE_GOAL]
    ldr x0, [x9, #GE_PARAMS]
    add x9, x9, #GE_SIZE
    cmp x10, x1
    b.eq 2f
    cbnz x10, 1b
    mov x0, #0
2:  ret
; Lspd(x19 EN*, d0) -> w0 1 when its speed attribute is d0
Lspd:
    ldr x9, [x19, #EN_AI]
    ldr d1, [x9, #AI_SPEEDATTR]
    fcmp d0, d1
    cset w0, eq
    ret
Lt_seven:
    ENTER 64
    bl _stub_reset
    ADR x9, _stub_level
    mov w10, #2
    str w10, [x9, #LVL_DIFFICULTY]
    str wzr, [x9, #LVL_DIM]
    ADR x9, _hostile_vt
    ADR x10, Lfakevt
    str x10, [x9]
    ; crossbows: 300 ticks of the goal alone, the target always seen
    ADR x9, _hostile_arrow
    ADR x10, Lcatch2
    str x10, [x9]
    ADR x20, Lcx
1:  ldr x9, [x20]
    tbnz x9, #63, 4f
    ldp d0, d1, [x20, #24]
    ldr d2, [x20, #40]
    bl Lplayer
    ldp x0, x1, [x20]
    bl Lnew
    mov x19, x0
    CSTR x0, "minecraft:crossbow"
    bl _item_find
    mov w1, #1
    str w0, [x19, #EN_EQUIP]
    str w1, [x19, #EN_EQUIP + 4]
    ADR x0, _stub_level + LVL_RNG
    ldr x1, [x20, #16]
    bl _lr_seed
    ADR x9, Lhook
    str xzr, [x9]
    ADR x9, _stub_walk
    str wzr, [x9, #8]
    ADR x9, _stub_calls
    str wzr, [x9, #4]
    mov x0, x19
    ADR x1, _gl_crossbow
    bl Lparams
    mov x23, x0
    mov w21, #0                     ; tick, the sum of the shots' ticks, shots
    mov w22, #0
    mov w24, #0
2:  add w21, w21, #1
    mov x0, x19
    ldr x1, [x19, #EN_AI]
    ADR x2, Lgstate
    mov x3, x23
    ADR x9, _gl_crossbow
    ldr x16, [x9, #GL_TICK]
    bl _ck_call
    ADR x9, Lhook
    ldr w10, [x9]
    cmp w10, w24
    csel w11, w21, wzr, ne
    add w22, w22, w11
    mov w24, w10
    cmp w21, #300
    b.ne 2b
    ldp x9, x10, [x20, #48]
    cmp x9, x24
    ccmp x10, x22, #0, eq
    cset w0, eq
    CHECK "crossbow shots", x22
    ldp x9, x10, [x20, #64]
    ADR x11, _stub_walk
    ldr w11, [x11, #8]
    cmp x9, x11
    cset w0, eq
    CHECK "crossbow paths", x11
    ADR x11, _stub_calls
    ldr w11, [x11, #4]
    ldr x10, [x20, #72]
    cmp x10, x11
    cset w0, eq
    CHECK "crossbow sounds", x11
    ldp x9, x10, [x20, #80]
    ldr x11, [x19, #EN_RNG]
    ADR x12, _stub_level
    ldr x12, [x12, #LVL_RNG]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    cset w0, eq
    CHECK "crossbow draws", x11
    ldr x9, [x20]
    cmp x9, #19
    b.ne 3f
    ADR x9, Lgot_arrow              ; the pillager's arrow: way up, speed 1.6 and 6, base 2.0
    ldr x10, [x9, #32]
    ADR x11, Lcxdy
    ldr x11, [x11]
    cmp x10, x11
    cset w0, eq
    CHECK "pillager's aim", x10
    ADR x9, Lgot_arrow
    ldp x10, x11, [x9, #48]
    MOV64 x12, 0x40c000003fcccccd
    mov x13, #0x4000000000000000
    cmp x10, x12
    ccmp x11, x13, #0, eq
    cset w0, eq
    CHECK "pillager's arrow", x10
3:  add x20, x20, #96
    b 1b
4:  ADR x9, _hostile_arrow
    str xzr, [x9]
    ; zombified piglin: 200 ticks with a target in sight
    mov w0, #21
    mov w1, #3
    bl Lnew
    mov x19, x0
    ADR x9, _stub_calls
    str wzr, [x9, #4]
    mov w20, #0
    mov w21, #0
5:  add w20, w20, #1
    mov x0, x19
    bl Lcustom
    ADR x9, _stub_calls
    ldr w10, [x9, #4]
    str wzr, [x9, #4]
    cmp w10, #0
    csel w10, w20, wzr, ne
    add w21, w21, w10
    cmp w20, #200
    b.ne 5b
    ADR x22, Lzpx
    ldp x9, x10, [x22]
    cmp x9, x21
    cset w0, eq
    CHECK "zombified piglin's angry sound", x21
    ldr x9, [x19, #EN_AI]
    ldr w21, [x9, #AI_USER + 12]
    ldr x10, [x22, #8]
    cmp x10, x21
    cset w0, eq
    CHECK "zombified piglin's anger", x21
    ldr x9, [x22, #16]
    ldr x10, [x19, #EN_RNG]
    cmp x9, x10
    cset w0, eq
    CHECK "zombified piglin's draws", x10
    ldr d0, Lfast
    bl Lspd
    CHECK "angry it is 0.05 faster", #0
    str xzr, [x19, #EN_TARGET]      ; without a target the anger runs out, and the speed a tick later
    mov w20, #0
6:  add w20, w20, #1
    mov x0, x19
    bl Lcustom
    ldr w9, [x19, #HD_FLAGS]
    tbz w9, #5, 7f
    cmp w20, #1000
    b.ne 6b
7:  add w9, w21, #1
    cmp w20, w9
    cset w0, eq
    CHECK "its anger ends", x20
    ldr d0, Lslow
    bl Lspd
    CHECK "calm it is slow again", #0
    ; piglin: tick 301 outside the nether, never inside
    mov w0, #22
    CSTR x1, "minecraft:air"
    bl Lconv
    mov w20, w0
    mov w21, w1
    CSTR x0, "minecraft:zombified_piglin"
    bl _ent_find
    cmp w0, w21
    mov w9, #301
    ccmp w20, w9, #0, eq
    cset w0, eq
    CHECK "piglin turns on tick 301", x20
    CSTR x0, "minecraft:nausea"
    bl _eff_find
    ADR x9, _stub_effect
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    cmp w10, w0
    ccmp w11, #0, #0, eq
    mov w13, #200
    ccmp w12, w13, #0, eq
    cset w0, eq
    CHECK "and is sick for 200 ticks", x12
    ADR x9, _stub_level
    mov w10, #1
    str w10, [x9, #LVL_DIM]
    mov w0, #22
    CSTR x1, "minecraft:air"
    bl Lconv
    mov w20, w0
    ADR x9, _stub_level
    str wzr, [x9, #LVL_DIM]
    cmp w20, #0
    cset w0, eq
    CHECK "piglin stays in the nether", x20
    ; zombie villager: a cure of 300 ticks next to three iron bars
    bl _stub_reset
    ADR x9, _stub_light
    str wzr, [x9]
    mov w20, #0
8:  mov w0, w20
    mov w1, #62
    mov w2, #1
    CSTR x3, "minecraft:iron_bars"
    bl Lputb
    add w20, w20, #1
    cmp w20, #3
    b.ne 8b
    ADR x22, Lcux
    mov w0, #18
    ldr w1, [x22]
    bl Lnew
    mov x19, x0
    str xzr, [x19, #EN_TARGET]
    ADR x9, _hostile_cured
    ADR x10, Lcured
    str x10, [x9]
    ADR x9, Lhook
    str xzr, [x9, #40]
    mov x0, x19
    mov w1, #300
    CKCALL _hostile_cure
    CHECK "the cure starts", x0
    CSTR x0, "minecraft:strength"
    bl _eff_find
    ADR x9, _stub_effect
    ldr w10, [x9]
    ldr w12, [x9, #8]
    cmp w10, w0
    mov w13, #300
    ccmp w12, w13, #0, eq
    cset w0, eq
    CHECK "with strength", x12
    mov w20, #0
81: add w20, w20, #1
    mov x0, x19
    CKCALL _hostile_tick
    ADR x9, Lhook
    ldr w9, [x9, #40]
    cbnz w9, 82f
    cmp w20, #400
    b.ne 81b
82: ldp x9, x10, [x22, #8]
    ldr x11, [x19, #EN_RNG]
    cmp x9, x20
    ccmp x10, x11, #0, eq
    cset w0, eq
    CHECK "the cure ends", x20
    ADR x9, _hostile_cured
    str xzr, [x9]
    ; its type by the biome, the same as the one a save names
    ADR x9, _hostile_biome
    ADR x10, Lbiome
    str x10, [x9]
    CSTR x0, "minecraft:swamp"
    bl _biome_find
    ADR x9, Lhook
    str w0, [x9, #32]
    tbnz w0, #31, 83f
    mov w0, #18
    mov w1, #1
    bl Lnew
    mov x19, x0
    ADR x1, _stub_level
    mov w2, #0
    CKCALL _hostile_finalize
    ldr w21, [x19, #HD_D]
    mov x0, sp
    ADR x1, Lnc0
    mov x2, #143
    bl _nbtr_root
    mov w0, #18
    mov w1, #1
    bl Lnew
    mov x19, x0
    mov x1, sp
    CKCALL _hostile_nbt_read
    ldr w9, [x19, #HD_D]
    cmp w21, #0
    ccmp w21, w9, #0, ne
    cset w0, eq
    CHECK "zombie villager of the swamp", x21
83: ADR x9, _hostile_biome
    str xzr, [x9]
    ; hoglin: hits a zombie, then the player, both 3 and 1.5 blocks away
    mov w0, #23
    mov w1, #5
    bl Lnew
    mov x19, x0
    fmov d0, #3.5
    mov w9, #64
    scvtf d1, w9
    fmov d2, #2.0
    mov w0, #0
    bl Lspawn
    mov x20, x0
    bl Lhog
    ldp x9, x10, [x20, #EN_VEL]
    ldr x11, [x20, #EN_VEL + 16]
    ADR x12, Lhook
    stp x9, x10, [x12]
    str x11, [x12, #16]
    bl Lhogck
    mov w0, #23
    mov w1, #5
    bl Lnew
    mov x19, x0
    fmov d0, #3.5
    mov w9, #64
    scvtf d1, w9
    fmov d2, #2.0
    bl Lplayer
    ADR x9, Lhook
    stp xzr, xzr, [x9]
    str xzr, [x9, #16]
    ADR x9, _hostile_push
    ADR x10, Lpushed
    str x10, [x9]
    mov x20, #1
    bl Lhog
    bl Lhogck
    ldr w9, [x19, #HD_C]            ; piglin.rs hoglin_hurt_target: anim_ticks 10
    cmp w9, #10
    cset w0, eq
    CHECK "hoglin's headbutt shows", x9
    ADR x9, _hostile_push
    str xzr, [x9]
    ; a hoglin of -3 ticks is grown after three
    mov w0, #23
    mov w1, #5
    bl Lnew
    mov x19, x0
    str xzr, [x19, #EN_TARGET]
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_BABY
    str w9, [x19, #EN_FLAGS]
    ldr x9, [x19, #EN_AI]
    mov w10, #-3
    str w10, [x9, #AI_GROWTH]
    mov w10, #2                     ; and a headbutt of 2 ticks is over after two, not below 0
    str w10, [x19, #HD_C]
    mov w20, #0
84: add w20, w20, #1
    mov x0, x19
    CKCALL _hostile_tick
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #7, 85f
    cmp w20, #10
    b.ne 84b
85: ldr s0, [x19, #HX_ATTACK]
    fmov s1, #6.0
    fcmp s0, s1
    ccmp w20, #3, #0, eq
    cset w0, eq
    CHECK "hoglin grows up", x20
    ldr w9, [x19, #HD_C]
    cmp w9, #0
    cset w0, eq
    CHECK "hoglin's headbutt ends", x9
    ; wither skeleton: 4 with its bare hands, and 200 ticks of wither
    mov w0, #24
    mov w1, #5
    bl Lnew
    mov x19, x0
    ADR x9, _stub_effect
    stp xzr, xzr, [x9]
    ldr x9, [x19, #EN_AI]
    ldr x9, [x9, #AI_SPEC]
    ldr x16, [x9, #SP_HURT]
    mov x0, x19
    mov x1, #1
    bl _ck_call
    CSTR x0, "minecraft:wither"
    bl _eff_find
    ADR x9, _stub_effect
    ldr w10, [x9]
    ldr w12, [x9, #8]
    cmp w10, w0
    mov w13, #200
    ccmp w12, w13, #0, eq
    cset w0, eq
    CHECK "wither skeleton's wither", x12
    ADR x9, _stub_hit
    ldr s0, [x9, #8]
    fmov s1, #4.0
    fcmp s0, s1
    cset w0, eq
    CHECK "wither skeleton's hit", #0
    ; spider: a player is prey below light 12, and in brighter light it gives up on a draw of one in 100
    mov w0, #3
    mov w1, #5
    bl Lnew
    mov x19, x0
    ldr x9, [x19, #EN_AI]
    ldr x9, [x9, #AI_SPEC]
    ldr x9, [x9, #SP_TARGETS]
86: ldr x10, [x9, #GE_GOAL]
    ldr x20, [x9, #GE_PARAMS]
    add x9, x9, #GE_SIZE
    ADR x11, _gl_nearest
    cmp x10, x11
    b.ne 86b
    ldr x20, [x20, #GNT_GATE]
    ADR x9, _stub_light
    mov w10, #0xB0
    str w10, [x9]
    mov x0, x19
    blr x20
    mov w21, w0
    ADR x9, _stub_light
    mov w10, #0xC0
    str w10, [x9]
    mov x0, x19
    blr x20
    add w21, w21, w0, lsl #1
    cmp w21, #1
    cset w0, eq
    CHECK "spider hunts in the dark only", x21
    mov w20, #0
87: add w20, w20, #1
    mov x0, x19
    ADR x1, _gl_spider_attack
    mov w2, #GL_CONT
    bl Lgoal
    ldr x9, [x19, #EN_TARGET]
    cbz x9, 88f
    cmp w20, #2000
    b.ne 87b
88: ldr x9, [x19, #EN_RNG]
    MOV64 x10, 166110809417754
    cmp x9, x10
    mov w11, #58
    ccmp w20, w11, #0, eq
    cset w0, eq
    CHECK "spider gives up in the light", x20
    ; the regional difficulty of the block it stands in, and the path finder's visits
    ADR x9, _hostile_difficulty
    ADR x10, Ldiff
    str x10, [x9]
    ADR x9, _stub_visits
    str wzr, [x9]
    mov w0, #0
    fmov d0, #-7.5
    mov w9, #40
    scvtf d1, w9
    fmov d2, #12.5
    bl Lspawn
    mov x19, x0
    ADR x1, _stub_level
    mov w2, #0
    CKCALL _hostile_finalize
    ADR x9, _hostile_difficulty
    str xzr, [x9]
    ADR x9, Lhook
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    mov w13, #40
    cmn w10, #8
    ccmp w11, w13, #0, eq
    ccmp w12, #12, #0, eq
    cset w0, eq
    CHECK "difficulty of its own block", x10
    ADR x9, _stub_visits
    ldr w10, [x9]
    ldr x11, [x9, #8]
    cmp x11, x19
    ccmp w10, #0, #4, eq
    cset w0, ne
    CHECK "path finder told its range", x10
    LEAVE
; Lsounds_of() -> w0 the sounds since the last call
Lsounds_of:
    ADR x9, _stub_calls
    ldr w0, [x9, #4]
    str wzr, [x9, #4]
    ret
; zoglin. Rules: piglin.rs register_zoglin, zoglin_step, hoglin_hurt_target and tick_conversion; finalize.rs S::Zoglin.
; Stand-ins for entname.s: everyone with EF2_NAMED is called Lcalled; copying a name copies the flag.
.zerofill __DATA,__bss,Lcalled,8,3
FN _name_plain
    mov x9, #0
    ldr w10, [x0, #EN_FLAGS]
    tst w10, #EF2_NAMED
    b.eq 2f
    ADR x10, Lcalled
    ldr x10, [x10]
    sub x2, x2, #1
1:  cmp x9, x2
    b.eq 2f
    ldrb w11, [x10, x9]
    cbz w11, 2f
    strb w11, [x1, x9]
    add x9, x9, #1
    b 1b
2:  strb wzr, [x1, x9]
    mov x0, x9
    ret
FN _name_copy
    ldr w9, [x0, #EN_FLAGS]
    ldr w10, [x1, #EN_FLAGS]
    and w9, w9, #EF2_NAMED
    orr w10, w10, w9
    str w10, [x1, #EN_FLAGS]
    ret
; Lt_names(): a split cube's halves take its name, a nameless one's have none (conversion.rs convert_common); a vindicator
; once named Johnny stays one, no other name does it (illager.rs vindicator_server_ai_step)
Lt_names:
    ENTER
    mov w26, #0
1:  bl _stub_ents_reset
    mov w0, #9
    mov w1, #4
    bl Lcube
    mov x19, x0
    ldr w9, [x19, #EN_FLAGS]
    and w9, w9, #~EF2_ALIVE
    cbz w26, 2f
    orr w9, w9, #EF2_NAMED
    ldr w10, [x19, #E_PF]
    mov w11, #PF_NOAI | PF_INVULN | PF_SILENT
    orr w10, w10, w11
    str w10, [x19, #E_PF]
2:  str w9, [x19, #EN_FLAGS]
    ADR x9, _stub_living
    ADR x10, Lgone
    str x10, [x9]
    mov x0, x19
    CKCALL _hostile_tick
    ADR x9, _stub_living
    str xzr, [x9]
    ADR x9, _stub_lastspawn
    ldr x22, [x9]
    cmp x22, x19
    cset w0, ne
    CHECK "a named cube splits", x26
    ldr w9, [x22, #EN_FLAGS]
    ubfx w9, w9, #16, #1            ; EF2_NAMED
    cmp w9, w26
    cset w0, eq
    CHECK "its halves are named as it was", x26
    ldr w9, [x22, #E_PF]
    mov w10, #PF_NOAI | PF_INVULN | PF_SILENT
    and w9, w9, w10
    cmp w26, #0
    csel w10, w10, wzr, ne
    cmp w9, w10
    cset w0, eq
    CHECK "and as silent, unhurt and mindless", x9
    add w26, w26, #1
    cmp w26, #2
    b.ne 1b

    ADR x20, Lcalls
3:  ldr x9, [x20]
    cbz x9, 9f
    ADR x10, Lcalled
    str x9, [x10]
    bl _stub_ents_reset
    movi d0, #0
    fmov d1, #1.0
    movi d2, #0
    mov w0, #20
    bl Lspawn
    mov x19, x0
    mov x0, x19
    CKCALL _hostile_tick
    ldr w9, [x19, #HD_FLAGS]
    ubfx w9, w9, #22, #1
    cmp w9, #0
    cset w0, eq
    CHECK "a nameless vindicator is no Johnny", x9
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_NAMED
    str w9, [x19, #EN_FLAGS]
    mov x0, x19
    bl Lcustom
    ldr w9, [x19, #HD_FLAGS]
    ubfx w9, w9, #22, #1
    ldr x10, [x20, #8]
    cmp w9, w10
    cset w0, eq
    CHECK "is it Johnny", x20
    CSTR x9, "Bob"                  ; a later name changes nothing
    ADR x10, Lcalled
    str x9, [x10]
    mov x0, x19
    bl Lcustom
    ldr w9, [x19, #HD_FLAGS]
    ubfx w9, w9, #22, #1
    ldr x10, [x20, #8]
    cmp w9, w10
    cset w0, eq
    CHECK "and stays so", x20
    add x20, x20, #16
    b 3b
9:  LEAVE
.section __TEXT,__cstring,cstring_literals
Lj0: .asciz "Johnny"
Lj1: .asciz "johnny"
Lj2: .asciz "Johnn"
Lj3: .asciz "Johnny2"
Lj4: .asciz "Johnny\303\251"
Lj5: .asciz "Johnny is a very long name"
.section __DATA,__const
.p2align 3
Lcalls: .quad Lj0, 1, Lj1, 0, Lj2, 0, Lj3, 0, Lj4, 0, Lj5, 0, 0
.text
Lt_zog:
    ENTER 64
    ADR x9, _stub_level
    mov w10, #2
    str w10, [x9, #LVL_DIFFICULTY]
    str wzr, [x9, #LVL_DIM]
    CSTR x0, "minecraft:zoglin"
    bl _ent_find
    mov w25, w0
    ; a hoglin turns into one on tick 301 outside the nether, and is sick for 200 ticks
    ADR x9, _stub_effect
    stp xzr, xzr, [x9]
    mov w0, #23
    CSTR x1, "minecraft:air"
    bl Lconv
    mov w20, w0
    mov w9, #301
    cmp w1, w25
    ccmp w20, w9, #0, eq
    cset w0, eq
    CHECK "hoglin turns on tick 301", x20
    CSTR x0, "minecraft:nausea"
    bl _eff_find
    ADR x9, _stub_effect
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    cmp w10, w0
    ccmp w11, #0, #0, eq
    mov w13, #200
    ccmp w12, w13, #0, eq
    cset w0, eq
    CHECK "the zoglin is sick for 200 ticks", x12
    ADR x9, _stub_level
    mov w10, #1
    str w10, [x9, #LVL_DIM]
    mov w0, #23
    CSTR x1, "minecraft:air"
    bl Lconv
    mov w20, w0
    ADR x9, _stub_level
    str wzr, [x9, #LVL_DIM]
    cmp w20, #0
    cset w0, eq
    CHECK "hoglin stays in the nether", x20
    ; the hit: the hoglin's amount, throw and draws, and one sound
    mov w0, #25
    mov w1, #5
    bl Lnew
    mov x19, x0
    fmov d0, #3.5
    mov w9, #64
    scvtf d1, w9
    fmov d2, #2.0
    mov w0, #0
    bl Lspawn
    mov x20, x0
    bl Lsounds_of
    bl Lhog
    ldp x9, x10, [x20, #EN_VEL]
    ldr x11, [x20, #EN_VEL + 16]
    ADR x12, Lhook
    stp x9, x10, [x12]
    str x11, [x12, #16]
    bl Lhogck
    bl Lsounds_of
    mov w20, w0
    cmp w0, #1
    cset w0, eq
    CHECK "zoglin's hit is heard", x20
    ; a baby hits for 0.5 and throws nobody: no draw
    mov w0, #25
    mov w1, #5
    bl Lnew
    mov x19, x0
    mov x1, x0
    CKCALL _hostile_egg_baby
    ldr x21, [x19, #EN_RNG]
    ADR x9, Lhook
    stp xzr, xzr, [x9]
    str xzr, [x9, #16]
    ADR x9, _hostile_push
    ADR x10, Lpushed
    str x10, [x9]
    mov x20, #1
    bl Lhog
    ADR x9, _hostile_push
    str xzr, [x9]
    ADR x9, _stub_hit
    ldr s0, [x9, #8]
    fmov s1, #0.5
    fcmp s0, s1
    cset w0, eq
    CHECK "a baby zoglin hits for a half", #0
    ldr x9, [x19, #EN_RNG]
    ADR x10, Lhook
    ldr x11, [x10]
    ldr x12, [x10, #8]
    orr x11, x11, x12
    cmp x11, #0
    ccmp x9, x21, #0, eq
    cset w0, eq
    CHECK "and throws nobody", x9
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #7, #1             ; EF2_BABY
    mov w0, w9
    CHECK "and is a baby", x9
    ; what it hunts: a zombie, no creeper, no zoglin
    ldr x9, [x19, #EN_AI]
    ldr x9, [x9, #AI_SPEC]
    ldr x9, [x9, #SP_TARGETS]
    mov x22, #0
1:  ldr x10, [x9, #GE_GOAL]
    cbz x10, 3f
    ldr x11, [x9, #GE_PARAMS]
    add x9, x9, #GE_SIZE
    ADR x12, _gl_nearest
    cmp x10, x12
    b.ne 1b
    ldr w12, [x11, #GNT_FLAGS]
    tst w12, #GNTF_MOBS
    b.eq 1b
    ldr x22, [x11, #GNT_FILTER]
3:  cmp x22, #0
    cset w0, ne
    CHECK "zoglin looks for mobs", x22
    cbz x22, 5f
    mov w23, #0                     ; bit per species index that it hunts
    mov w24, #0
4:  mov w0, w24
    fmov d0, #1.0
    fmov d1, #1.0
    fmov d2, #1.0
    bl Lspawn
    mov x1, x0
    mov x0, x19
    mov x16, x22
    bl _ck_call
    lsl w0, w0, w24
    orr w23, w23, w0
    add w24, w24, #1
    cmp w24, #26
    b.ne 4b
    MOV32 w9, 0x1fffffb             ; all of 0..25 but 2 and 25
    cmp w23, w9
    cset w0, eq
    CHECK "all but creepers and zoglins", x23
5:  ; the angry grunt: once when a fight begins, and again when the next one does
    mov w0, #25
    mov w1, #5
    bl Lnew
    mov x19, x0
    bl Lsounds_of
    mov w24, #0
    ADR x23, Lzgt
6:  ldrb w9, [x23], #1
    cmp w9, #9
    b.eq 7f
    str x9, [x19, #EN_TARGET]
    mov x0, x19
    mov w1, #SP_CUSTOM
    bl Lcallsp
    bl Lsounds_of
    orr w24, w0, w24, lsl #1
    b 6b
7:  cmp w24, #0b10010
    cset w0, eq
    CHECK "angry when a fight begins", x24
    ; one in five is born small: the first float of the level's random below 0.2. The seeds are far
    ; apart: close ones begin with nearly the same float
    mov w21, #0                     ; seed, babies wrong, attack wrong
    mov w22, #0
    mov w23, #0
    mov w24, #0                     ; babies
8:  bl _stub_ents_reset
    mov w0, #25
    movi d0, #0
    movi d1, #0
    movi d2, #0
    bl Lspawn
    mov x19, x0
    ADR x0, _stub_level + LVL_RNG
    MOV32 w9, 0x5deece6d
    mul w1, w21, w9
    bl _lr_seed
    ADR x0, _stub_level + LVL_RNG
    bl _lr_float
    fmov s8, s0
    ADR x0, _stub_level + LVL_RNG
    MOV32 w9, 0x5deece6d
    mul w1, w21, w9
    bl _lr_seed
    mov x0, x19
    ADR x1, _stub_level
    mov w2, #0
    CKCALL _hostile_finalize
    MOV32 w9, 0x3e4ccccd            ; 0.2f
    fmov s1, w9
    fcmp s8, s1
    cset w9, mi
    fmov s0, #6.0                   ; the attack of a grown one (attributes.rs), a baby's 0.5
    fmov s1, #0.5
    fcsel s0, s1, s0, mi
    ldr w10, [x19, #EN_FLAGS]
    ubfx w10, w10, #7, #1
    add w24, w24, w10
    cmp w9, w10
    cinc w22, w22, ne
    ldr s1, [x19, #HX_ATTACK]
    fcmp s0, s1
    cinc w23, w23, ne
    add w21, w21, #1
    cmp w21, #100
    b.ne 8b
    cmp w22, #0
    cset w0, eq
    CHECK "zoglin babies", x22
    sub w9, w24, #8                 ; 20 expected of 100, give or take three deviations of 4
    cmp w9, #24
    cset w0, ls
    CHECK "a fifth of them", x24
    cmp w23, #0
    cset w0, eq
    CHECK "zoglins' attack", x23
    LEAVE
.section __TEXT,__const
Lzgt: .byte 1, 1, 0, 1, 1, 9          ; its target, tick by tick: the grunt comes on the first and the fourth
.text
; Lhog(x19 EN*, x20 who): one hit
Lhog:
    ldr x9, [x19, #EN_AI]
    ldr x9, [x9, #AI_SPEC]
    ldr x16, [x9, #SP_HURT]
    mov x0, x19
    mov x1, x20
    b _ck_call
; Lhogck(x19 EN*): the amount, the push in Lhook and the draws
Lhogck:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, Lhgx
    ldp x10, x11, [x9]
    ldp x12, x13, [x9, #16]
    ldr x14, [x9, #32]
    ADR x9, _stub_hit
    ldr w15, [x9, #8]
    cmp x10, x15
    cset w0, eq
    CHECK "hoglin's hit", x15
    ADR x9, Lhgx
    ldp x10, x11, [x9]
    ldp x12, x13, [x9, #16]
    ADR x9, Lhook
    ldp x14, x15, [x9]
    ldr x16, [x9, #16]
    cmp x11, x14
    ccmp x12, x15, #0, eq
    ccmp x13, x16, #0, eq
    cset w0, eq
    CHECK "hoglin's throw", x14
    ADR x9, Lhgx
    ldr x10, [x9, #32]
    ldr x11, [x19, #EN_RNG]
    cmp x10, x11
    cset w0, eq
    CHECK "hoglin's draws", x11
    ldp x29, x30, [sp], #16
    ret
.p2align 3
Lfast: .quad 0x3fd1eb8523333333
Lslow: .quad 0x3fcd70a3e0000000

; the words the renderer and entsave.s read: cubes 292 squish, 296 a tick ago, 300 target; and a zombie villager's
; level, profession, type and cure stay as they are in water and in powder snow, which only zombies' own words count
.p2align 2
Lfsq:
    .long 0x3f000000, 0x3e800000, 0x3ee66667    ; 0.25 + (0.75 - 0.25) / 2, 0.25, 0.75 * 0.6 (cube.rs)
    .long 0x3f000000, 0x3e800000, 0x3f2ccccc    ; and a magma cube's 0.75 * 0.9
Lt_fields:
    ENTER 64
    bl _stub_reset
    bl _stub_ents_reset
    ADR x9, _ai_player
    str wzr, [x9]
    ADR x20, Lfsq
    mov w21, #9
1:  mov w0, w21
    mov w1, #1
    bl Lcube
    mov x19, x0
    fmov s0, #0.25
    fmov s1, #0.75
    str s0, [x19, #HD_C]
    str wzr, [x19, #HD_D]
    str s1, [x19, #HD_E]
    ldr w9, [x19, #EN_FLAGS]        ; in the air, and a tick ago
    and w9, w9, #~EF2_GROUND
    str w9, [x19, #EN_FLAGS]
    ldr w9, [x19, #HD_FLAGS]
    and w9, w9, #~1024
    str w9, [x19, #HD_FLAGS]
    mov x0, x19
    CKCALL _hostile_tick
    ldr w9, [x19, #HD_C]
    ldr w10, [x19, #HD_D]
    ldr w11, [x19, #HD_E]
    ldp w12, w13, [x20], #8
    ldr w14, [x20], #4
    cmp w9, w12
    ccmp w10, w13, #0, eq
    ccmp w11, w14, #0, eq
    cset w0, eq
    CHECK "a cube's squish at 292, 296 and 300", x21
    add w21, w21, #1
    cmp w21, #10
    b.eq 1b
    mov w21, #0
2:  CSTR x1, "minecraft:water"
    CSTR x9, "minecraft:powder_snow"
    cmp w21, #0
    csel x1, x1, x9, eq
    mov w0, #18
    bl Lconv                        ; also leaves the column of that block behind
    cmp w0, #0
    cset w0, eq
    CHECK "a zombie villager never drowns or freezes over", x21
    ADR x9, _stub_living
    ADR x10, Lcustom
    str x10, [x9]
    mov w0, #18
    fmov d0, #0.5
    movi d1, #0
    fmov d2, #0.5
    bl Lspawn
    mov x19, x0
    str wzr, [x19, #HD_A]           ; no cure
    mov w9, #3
    mov w10, #5
    mov w11, #4
    str w9, [x19, #HD_B]
    str w10, [x19, #HD_C]
    str w11, [x19, #HD_D]
    str wzr, [x19, #HD_E]
    mov w23, #0
3:  mov x0, x19
    CKCALL _hostile_tick
    add w23, w23, #1
    cmp w23, #1000
    b.ne 3b
    ldr w9, [x19, #HD_A]
    ldr w10, [x19, #HD_B]
    ldr w11, [x19, #HD_C]
    ldr w12, [x19, #HD_D]
    ldr w13, [x19, #HD_E]
    cmp w9, #0
    ccmp w10, #3, #0, eq
    ccmp w11, #5, #0, eq
    ccmp w12, #4, #0, eq
    ccmp w13, #0, #0, eq
    cset w0, eq
    CHECK "its level, profession and type stay", x21
    add w21, w21, #1
    cmp w21, #2
    b.ne 2b
    ADR x9, _stub_living
    str xzr, [x9]
    bl _stub_reset
    bl _stub_ents_reset
    LEAVE

; ================================================================ the real modules
; With REAL_ENTITY, REAL_AI, REAL_VITALS, REAL_EXPLODE and REAL_ITEM the program runs these scenes
; instead: a stone floor at y 0, everything ticked by _ent_tick_all, the player a body that never moves.
; Bounds are worked out next to each check; the numbers themselves are printed.
.ifdef REAL_ENTITY
.zerofill __DATA,__bss,Lpl,PL_SIZE,4
.zerofill __DATA,__bss,Lvt,VT_SIZE,4
.zerofill __DATA,__bss,Lshots,4*64,3            ; ticks of the shots
.zerofill __DATA,__bss,Lnshots,4,2
.zerofill __DATA,__bss,Lclock,4,2
.zerofill __DATA,__bss,Lstone,4,2

; Lsay(x0 format, w1, w2, w3, w4)
Lsay:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    sxtw x1, w1
    sxtw x2, w2
    sxtw x3, w3
    sxtw x4, w4
    stp x1, x2, [sp, #-32]!
    stp x3, x4, [sp, #16]
    bl _printf
    add sp, sp, #32
    ldp x29, x30, [sp], #48
    ret
; Lw_fill(w0-w2 low corner, w3-w5 high corner, w6 state)
Lw_fill:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    mov w25, w6
1:  mov w26, w20
2:  mov w27, w21
3:  ADR x0, _stub_level
    mov w1, w19
    mov w2, w26
    mov w3, w27
    mov w4, w25
    mov w5, #0
    bl _lvl_set
    add w27, w27, #1
    cmp w27, w24
    b.le 3b
    add w26, w26, #1
    cmp w26, w23
    b.le 2b
    add w19, w19, #1
    cmp w19, w22
    b.le 1b
    LEAVE
.macro WFILL x0, y0, z0, x1, y1, z1
    mov w0, #\x0
    mov w1, #\y0
    mov w2, #\z0
    mov w3, #\x1
    mov w4, #\y1
    mov w5, #\z1
    bl Lw_fill
.endm
; Lw_reset(w0 difficulty, w1 day time, w2 light, w3 AWF_*): a new scene
Lw_reset:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    bl _stub_ents_reset
    bl _stub_reset
    ADR x9, _stub_light
    str w21, [x9]
    ADR x9, _stub_level
    str w19, [x9, #LVL_DIFFICULTY]
    str x20, [x9, #LVL_DAYTIME]
    str x20, [x9, #LVL_TIME]
    add x0, x9, #LVL_RNG
    mov w1, #42
    bl _lr_seed
    ADR x9, _ai_world
    str w22, [x9]
    mov w10, #63
    str w10, [x9, #AW_SEA]
    ADR x9, _ent_g
    mov w10, #1000
    str w10, [x9, #G_NEXTID]
    ADR x9, Lstone
    ldr w6, [x9]
    WFILL -32, 0, -32, 31, 0, 31
    ADR x9, Lclock
    str wzr, [x9]
    ADR x9, Lnshots
    str wzr, [x9]
    ADR x0, Lvt
    bl _vit_init
    LEAVE
.zerofill __DATA,__bss,Lxc,96,3
.zerofill __DATA,__bss,Lxp,96,3
; from explode.s
.set XC_PLAYER, 32
.set XP_POS, 0
.set XP_WIDTH, 24
.set XP_EYE, 32
.set XP_VT, 40
; Lw_player(d0, d1, d2): the player for everybody: PL, the AI's view, and what blasts and arrows look at
Lw_player:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, Lpl
    stp d0, d1, [x9, #PL_POS]
    str d2, [x9, #PL_POS + 16]
    stp d0, d1, [x9, #PL_PREV]
    str d2, [x9, #PL_PREV + 16]
    MOV32 w10, 0x3fcf5c29           ; 1.62
    str w10, [x9, #PL_EYE]
    ADR x9, Lxc
    ADR x11, Lxp
    str x11, [x9, #XC_PLAYER]
    ADR x12, _xpl_cb
    str x9, [x12]
    ADR x12, Lvt
    str x12, [x11, #XP_VT]
    stp d0, d1, [x11, #XP_POS]
    str d2, [x11, #XP_POS + 16]
    str w10, [x11, #XP_EYE]
    MOV32 w9, 0x3f19999a            ; 0.6 and 1.8
    MOV32 w12, 0x3fe66666
    stp w9, w12, [x11, #XP_WIDTH]
    bl Lplayer
    ldp x29, x30, [sp], #16
    ret
; Lw_mob(w0 species, d0, d1, d2) -> EN*, its random seeded with 1
Lw_mob:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    bl Lspawn
    str x0, [sp, #16]
    ldr w9, [x0, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x0, #EN_FLAGS]
    add x0, x0, #EN_RNG
    mov w1, #1
    bl _lr_seed
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; Lw_tick(): one tick of the level. The player's hurt cooldown runs, nothing else of the player.
Lw_tick:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, Lclock
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ADR x9, _stub_level
    ldr x10, [x9, #LVL_TIME]
    add x10, x10, #1
    str x10, [x9, #LVL_TIME]
    ADR x9, Lvt
    ldp w10, w11, [x9, #VT_INVUL]
    cmp w10, #0
    cset w12, gt
    sub w10, w10, w12
    cmp w11, #0
    cset w12, gt
    sub w11, w11, w12
    stp w10, w11, [x9, #VT_INVUL]
    ldr w10, [x9, #VT_HEALTH]
    ADR x9, _ai_player
    str w10, [x9, #PV_HEALTH]
    ADR x0, _stub_level
    ADR x1, _stub_near
    mov x2, #0
    bl _ent_each
    ADR x0, _stub_level
    CKCALL _ent_tick_all
    ldp x29, x30, [sp], #16
    ret
; the bow's hook: notes the tick, then projectile.s
Lw_shot:
    ADR x9, Lnshots
    ldr w10, [x9]
    cmp w10, #64
    b.hs 1f
    add w11, w10, #1
    str w11, [x9]
    ADR x9, Lclock
    ldr w11, [x9]
    ADR x9, Lshots
    str w11, [x9, w10, uxtw #2]
1:  b _proj_mob_arrow
; Lw_health() -> s0 the player's
Lw_health:
    ADR x9, Lvt
    ldr s0, [x9, #VT_HEALTH]
    ret
; Lw_dist(EN*) -> d0 flat distance to the player
Lw_dist:
    ADR x9, Lpl
    ldr d0, [x9, #PL_POS]
    ldr d1, [x9, #PL_POS + 16]
    ldr d2, [x0, #EN_POS]
    ldr d3, [x0, #EN_POS + 16]
    fsub d0, d0, d2
    fsub d1, d1, d3
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fsqrt d0, d0
    ret
.macro AT x, y, z
    ldr d0, 7780f
    ldr d1, 7780f + 8
    ldr d2, 7780f + 16
    b 7781f
    .p2align 3
7780: .double \x, \y, \z
7781:
.endm

; A pit 4 to 7, 7 wide, as deep as the level lies between the two. The way round its corners is
; 4.9 + 3 + 4.9 blocks, less a reach of 1.43: 11.4 at the most direct; at the zombie's top speed,
; 0.23 * 0.23 * 0.98 / (1 - 0.546) = 0.1142 a tick, that is 100 ticks. Then a hit every 20.
Lr_zombie:
    ENTER
    mov w0, #2
    mov w1, #18000
    mov w2, #0
    mov w3, #AWF_GRIEF
    bl Lw_reset
    mov w6, #0
    WFILL 4, 0, -3, 6, 0, 3
    AT 10.5, 1.0, 0.5
    bl Lw_player
    AT 0.5, 1.0, 0.5
    mov w0, #0
    bl Lw_mob
    mov x19, x0
    mov w20, #0                     ; tick of the first and second hit, the last health
    mov w21, #0
    mov w23, #0                     ; the first tick with a target
    bl Lw_health
    fmov s8, s0
    mov w22, #0
1:  bl Lw_tick
    add w22, w22, #1
    ldr x9, [x19, #EN_TARGET]
    cmp x9, #1
    ccmp w23, #0, #0, eq
    csel w23, w22, w23, eq
    bl Lw_health
    fcmp s0, s8
    b.eq 2f
    fmov s8, s0
    cmp w20, #0
    csel w21, w22, w21, ne
    csel w20, w22, w20, eq
    cbnz w21, 3f
2:  cmp w22, #600
    b.ne 1b
3:  CSTR x0, "  zombie: target on tick %d, first hit %d, second %d\n"
    mov w1, w23
    mov w2, w20
    mov w3, w21
    bl Lsay
    sub w9, w20, w23
    cmp w9, #100
    mov w10, #190
    ccmp w9, w10, #2, hs
    cset w0, ls
    CHECK "zombie walks round the pit and hits", x9
    sub w9, w21, w20
    cmp w9, #20
    cset w0, eq
    CHECK "zombie hits every 20 ticks", x9
    bl Lw_health                    ; normal: 3 a hit
    fmov s1, #14.0
    fcmp s0, s1
    cset w0, eq
    fcvtzs w9, s0
    CHECK "zombie damage", x9
    LEAVE

; Lr_shots(w0 difficulty) -> w0 shots in 600 ticks, w1 the greatest and w2 the smallest wait between two
Lr_shots:
    ENTER
    mov w1, #18000
    mov w2, #0
    mov w3, #AWF_GRIEF
    bl Lw_reset
    AT 12.5, 1.0, 0.5
    bl Lw_player
    AT 0.5, 1.0, 0.5
    mov w0, #1
    bl Lw_mob
    mov x19, x0
    CSTR x0, "minecraft:bow"
    bl _item_find
    mov w9, #1
    add x10, x19, #EN_EQUIP
    stp w0, w9, [x10]
    fmov d8, #31.0                  ; nearest and farthest
    movi d9, #0
    mov w22, #0
1:  bl Lw_tick
    ADR x9, Lvt                     ; the player lives on
    MOV32 w10, 0x41a00000
    str w10, [x9, #VT_HEALTH]
    mov x0, x19
    bl Lw_dist
    fminnm d8, d8, d0
    fmaxnm d9, d9, d0
    add w22, w22, #1
    cmp w22, #600
    b.ne 1b
    ADR x9, Lnshots
    ldr w20, [x9]
    ADR x10, Lshots
    mov w23, #0
    mov w24, #1000
    mov w11, #1
2:  cmp w11, w20
    b.hs 3f
    ldr w12, [x10, w11, uxtw #2]
    sub w13, w11, #1
    ldr w13, [x10, w13, uxtw #2]
    sub w12, w12, w13
    cmp w12, w23
    csel w23, w12, w23, gt
    cmp w12, w24
    csel w24, w12, w24, lt
    add w11, w11, #1
    b 2b
3:  fcvtzs w3, d8
    fcvtzs w4, d9
    ldr w1, [x10]
    mov w2, w20
    CSTR x0, "  skeleton: first shot on tick %d, %d shots, %d to %d blocks away\n"
    bl Lsay
    mov w1, w23
    mov w2, w24
    CSTR x0, "  skeleton: longest wait %d, shortest %d\n"
    bl Lsay
    fmov d0, #4.0                   ; it backs off below 7.5 blocks (a quarter of 15 squared)
    fcmp d8, d0
    cset w0, ge
    fcvtzs w9, d8
    CHECK "skeleton keeps away", x9
    fmov d0, #15.0
    fcmp d9, d0
    cset w0, ls
    fcvtzs w9, d9
    CHECK "skeleton stays in range", x9
    mov w0, w20
    mov w1, w23
    mov w2, w24
    LEAVE
; undead.rs BowAttack: 20 ticks of drawing, then the wait: 40 on normal, 20 on hard
Lr_skeleton:
    ENTER
    mov w0, #2
    bl Lr_shots
    mov w19, w2
    cmp w0, #7
    cset w9, hs
    cmp w2, #60
    cset w10, hs
    and w0, w9, w10
    CHECK "skeleton shoots every 60 ticks at most", x19
    mov w0, #3
    bl Lr_shots
    mov w19, w2
    cmp w0, #11
    cset w9, hs
    cmp w2, #40
    cset w10, hs
    and w0, w9, w10
    CHECK "skeleton shoots every 40 ticks on hard", x19
    LEAVE

; It walks up, swells for 30 ticks and blows up: power 3 leaves a hole and hurts the player.
Lr_creeper:
    ENTER
    mov w0, #2
    mov w1, #18000
    mov w2, #0
    mov w3, #AWF_GRIEF
    bl Lw_reset
    AT 8.5, 1.0, 0.5
    bl Lw_player
    AT 0.5, 1.0, 0.5
    mov w0, #2
    bl Lw_mob
    ldr w19, [x0, #EN_ID]           ; its record is used again once it is gone
    mov w22, #0
    mov w20, #0                     ; the last tick at swell 0, and the blast's
    mov w23, #0
1:  bl Lw_tick
    add w22, w22, #1
    mov w0, w19
    bl _ent_by_id
    cbz x0, 2f
    ldp d8, d9, [x0, #EN_POS]
    ldr d10, [x0, #EN_POS + 16]
    ldr w9, [x0, #HD_A]
    cmp w9, #0
    csel w20, w22, w20, eq
    cmp w22, #600
    b.ne 1b
    b 3f
2:  mov w23, w22
3:  CSTR x0, "  creeper: swells from tick %d, blast on tick %d, health left %d\n"
    bl Lw_health
    fcvtzs w3, s0
    mov w24, w3
    mov w1, w20
    mov w2, w23
    bl Lsay
    sub w9, w23, w20
    cmp w9, #30
    cset w0, eq
    CHECK "creeper blows up 30 ticks after it starts", x9
    cmp w24, #20
    cset w0, lt
    CHECK "creeper hurts the player", x24
    ADR x0, _stub_level             ; the floor under it is gone
    fcvtms w1, d8
    mov w2, #0
    fcvtms w3, d10
    bl _lvl_get
    mov w9, w0
    cmp w9, #0
    cset w0, eq
    CHECK "creeper leaves a hole", x9
    LEAVE

; The player stands on a plateau 4 blocks up, 5 blocks away. The only way is up the wall: 0.2 a tick.
Lr_spider:
    ENTER
    mov w0, #2
    mov w1, #18000
    mov w2, #0
    mov w3, #AWF_GRIEF
    bl Lw_reset
    ADR x9, Lstone
    ldr w6, [x9]
    WFILL 5, 1, -31, 31, 4, 31
    AT 6.5, 5.0, 0.5
    bl Lw_player
    AT 0.5, 1.0, 0.5
    mov w0, #3
    bl Lw_mob
    mov x19, x0
    mov w22, #0
    mov w20, #0                     ; the tick it is on top, and of the first hit
    mov w21, #0
    mov w23, #0                     ; and the last one below 1.5
1:  bl Lw_tick
    add w22, w22, #1
    ldr d0, [x19, #EN_POS + 8]
    fmov d1, #5.0
    fcmp d0, d1
    ccmp w20, #0, #0, ge
    csel w20, w22, w20, eq
    fmov d1, #1.5
    fcmp d0, d1
    ccmp w20, #0, #0, ls
    csel w23, w22, w23, eq
    bl Lw_health
    mov w9, #20
    scvtf s1, w9
    fcmp s0, s1
    b.ne 2f
    cmp w22, #600
    b.ne 1b
    b 3f
2:  mov w21, w22
3:  CSTR x0, "  spider: leaves the ground on tick %d, on top on %d, first hit on %d\n"
    mov w1, w23
    mov w2, w20
    mov w3, w21
    bl Lsay
    cmp w20, #0
    cset w0, ne
    CHECK "spider climbs the wall", x20
    cmp w21, #0
    cset w0, ne
    CHECK "spider hits on the plateau", x21
    LEAVE

; Noon under the open sky: a bare zombie catches fire and dies of it, one with a helmet does not burn
Lr_sun:
    ENTER
    mov w0, #2
    mov w1, #6000
    mov w2, #0xF0
    mov w3, #AWF_GRIEF | AWF_BRIGHT
    bl Lw_reset
    AT 0.5, 1.0, 0.5
    mov w0, #0
    bl Lw_mob
    mov x19, x0
    AT 20.5, 1.0, 0.5
    mov w0, #0
    bl Lw_mob
    mov x20, x0
    CSTR x0, "minecraft:diamond_helmet"
    bl _item_find
    mov w9, #1
    add x10, x20, #EN_EQUIP + 160
    stp w0, w9, [x10]
    mov w22, #0
    mov w21, #0
1:  bl Lw_tick
    add w22, w22, #1
    ldr w9, [x19, #EN_FIRE]
    cmp w9, #0
    ccmp w21, #0, #0, gt
    csel w21, w22, w21, eq
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 2f
    cmp w22, #1200
    b.ne 1b
2:  CSTR x0, "  sun: on fire on tick %d, dead on tick %d\n"
    mov w1, w21
    mov w2, w22
    bl Lsay
    sub w9, w22, w21                ; 20 blows of 1. A new flame of 160 ticks hits at once, else one comes
    cmp w9, #200                    ; every 20 ticks; two are at least 10 ticks apart
    mov w10, #400
    ccmp w9, w10, #2, hs
    cset w0, ls
    CHECK "zombie burns to death", x9
    ldr w9, [x20, #EN_FIRE]
    ldr w10, [x20, #EN_FLAGS]
    cmp w9, #0
    cset w0, le
    and w0, w0, w10
    CHECK "helmet keeps it from burning", x9
    LEAVE

; Lr_trace(): host_trace.bin, Horizon's own runs of zombie, skeleton, creeper and spider against a player. Here
; only what test/t_aitrace.s leaves out: the creeper's swell, the tick of its explosion, the hits and their
; damage; and the own random, so that a run that went elsewhere shows.
.section __DATA,__const
.p2align 2
Ltrkind: .long 0, 1, 2, 3, 1, 0         ; scenario -> species
.zerofill __DATA,__bss,Ltrblk,16,3
.text
Lr_trace:
    ENTER 32
    CSTR x0, "build/fixtures2/host_trace.bin"
    CSTR x1, "rb"
    bl _fopen
    cbnz x0, 1f
    CSTR x0, "  SKIP host_trace.bin\n"
    bl _printf
    LEAVE
1:  mov x19, x0
    mov w0, #0x80000                ; 527,360 bytes
    add w0, w0, #0x1000
    bl _malloc
    mov x20, x0
    mov w1, #128
    mov w2, #4128
    mov x3, x19
    bl _fread
    add x21, x20, x0, lsl #7
    mov x0, x19
    bl _fclose
    CSTR x0, "minecraft:grass_block"
    bl _st_find
    ADR x9, Ltrblk
    str w0, [x9]
    CSTR x0, "minecraft:dirt"
    bl _st_find
    ADR x9, Ltrblk
    str w0, [x9, #4]
    stp wzr, wzr, [sp]              ; ticks compared, hits
    str wzr, [sp, #8]               ; explosions
2:  cmp x20, x21                    ; a new run
    b.hs 9f
    ldp w22, w23, [x20]
    mov w0, #2
    mov w1, #6000
    mov w2, #0xF0
    mov w3, #AWF_GRIEF | AWF_BRIGHT
    bl Lw_reset
    ADR x9, _ai_world
    mov w10, #-63
    str w10, [x9, #AW_SEA]
    ADR x9, _stub_level
    mov w10, #1000
    str x10, [x9, #LVL_TIME]
    mov w6, #0
    WFILL -32, 0, -32, 31, 0, 31
    ADR x9, Ltrblk
    ldr w6, [x9, #4]
    WFILL -32, -64, -32, 31, -62, 31
    ADR x9, Ltrblk
    ldr w6, [x9]
    WFILL -32, -61, -32, 31, -61, 31
    cmp w22, #5
    b.ne 3f
    ADR x9, Lstone
    ldr w6, [x9]
    WFILL 3, -60, -3, 3, -58, 3
3:  AT 6.5, -60.0, 0.5
    cmp w22, #4
    b.ne 31f
    AT 5000.0, -60.0, 0.0
31: bl Lw_player
    ADR x9, _ent_g
    MOV32 w10, 99999
    str w10, [x9, #G_NEXTID]        ; the mob is number 100000
    ADR x9, Ltrkind
    ldr w0, [x9, w22, uxtw #2]
    AT 0.5, -60.0, 0.5
    bl Lw_mob
    mov x19, x0
    add x0, x0, #EN_RNG
    mov w1, w23
    bl _lr_seed
4:  ADR x9, Lvt                     ; the recorded player never feels a hit
    stp wzr, wzr, [x9, #VT_INVUL]
    fmov s0, #20.0
    str s0, [x9, #VT_HEALTH]
    bl Lw_tick
    ldr w9, [sp]
    add w9, w9, #1
    str w9, [sp]
    ldr w24, [x20, #92]             ; events
    ldr w9, [x19, #EN_FLAGS]
    mov w10, #EF2_REMOVED
    tst w9, w10
    cset w25, ne
    ubfx w10, w24, #2, #1
    cmp w10, w25
    cset w0, eq
    CHECK "recorded: explodes", x20
    cbnz w25, 6f
    ldr x9, [x20, #96]
    ldr x10, [x19, #EN_RNG]
    cmp x9, x10
    cset w0, eq
    CHECK "recorded: own random", x9
    ldr w9, [x20, #80]
    ldr w10, [x19, #HD_A]
    cmp w22, #2
    csel w10, w10, w9, eq
    cmp w9, w10
    cset w0, eq
    CHECK "recorded: swell", x10
    bl Lw_health                    ; the damage, 0 without a hit
    fmov s1, #20.0
    fsub s0, s1, s0
    ldr s1, [x20, #104]
    movi d2, #0
    tst w24, #1
    fcsel s1, s1, s2, ne
    fcmp s0, s1
    cset w0, eq
    CHECK "recorded: hit", x20
    ldr w9, [sp, #4]
    and w10, w24, #1
    add w9, w9, w10
    str w9, [sp, #4]
5:  add x20, x20, #128
    cmp x20, x21
    b.hs 9f
    ldp w9, w10, [x20]
    cmp w9, w22
    ccmp w10, w23, #0, eq
    b.ne 2b
    b 4b
6:  ldr w9, [sp, #8]
    add w9, w9, #1
    str w9, [sp, #8]
61: add x20, x20, #128              ; gone: on to the next run
    cmp x20, x21
    b.hs 9f
    ldp w9, w10, [x20]
    cmp w9, w22
    ccmp w10, w23, #0, eq
    b.eq 61b
    b 2b
9:  CSTR x0, "  recorded runs: %d ticks, %d hits, %d explosions\n"
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    mov w4, #0
    bl Lsay
    ldp w9, w10, [sp]
    ldr w11, [sp, #8]
    cmp w10, #67                    ; 32 of the zombies, 35 of the skeletons, all four creepers
    ccmp w11, #4, #0, eq
    cset w0, eq
    CHECK "recorded: all hits and explosions seen", x10
    LEAVE

; Lr_all(): every species with all real modules: spawned by the rules, 1200 ticks at night six blocks from the
; player, on stone (the guardian in water). Who must hurt the player does, who is neutral does not.
.section __DATA,__const
.p2align 2
Lallwant:                               ; per species: 1 hurts the player, 0 never does
    .byte 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1
.zerofill __DATA,__bss,Lph,88,3
.text
; Lharm(ctx, const SK*, EI*) -> w0, w1: PH_EFFECTS of projectile.s: every potion a harming one. main.s has to read
; the stack; here only that the witch's throw arrives counts.
Lharm:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x2, [sp, #16]
    CSTR x0, "minecraft:instant_damage"
    bl _eff_find
    ldr x2, [sp, #16]
    mov w9, #1
    stp w0, wzr, [x2]
    stp w9, wzr, [x2, #8]
    mov w0, #1
    mov w1, #0
    ldp x29, x30, [sp], #32
    ret
Lr_all:
    ENTER 32
    ADR x9, Lph
    ADR x10, Lharm
    str x10, [x9, #8]                   ; PH_EFFECTS
    ADR x10, _proj_hooks
    str x9, [x10]
    mov w20, #0
1:  mov w0, #2
    mov w1, #18000
    mov w2, #0
    mov w3, #AWF_GRIEF
    bl Lw_reset
    ADR x9, _stub_level
    mov w10, #1                         ; the nether, where piglins stay piglins
    sub w11, w20, #22
    cmp w11, #1
    csel w10, w10, wzr, ls
    str w10, [x9, #LVL_DIM]
    cmp w20, #17
    b.ne 2f
    CSTR x0, "minecraft:water"
    bl Lstate
    mov w6, w0
    WFILL -20, 1, -20, 20, 8, 20
2:  AT 6.5, 1.0, 0.5
    bl Lw_player
    AT 0.5, 1.0, 0.5
    cmp w20, #14                        ; a phantom comes from above
    b.ne 21f
    AT -4.5, 12.0, 0.5
21: cmp w20, #16                        ; a ghast only sees who is within 4 blocks of its own height
    b.ne 22f
    AT -14.5, 2.0, 0.5
22: mov w0, w20
    bl Lw_mob
    mov x19, x0
    ADR x1, _stub_level
    mov w2, #0
    CKCALL _hostile_finalize
    mov w22, #0                         ; tick, the first hit, hits
    mov w23, #0
    mov w24, #0
3:  ADR x9, Lvt
    stp wzr, wzr, [x9, #VT_INVUL]
    fmov s0, #20.0
    str s0, [x9, #VT_HEALTH]
    add w22, w22, #1
    bl Lw_tick
    bl Lw_health
    fmov s1, #20.0
    fcmp s0, s1
    b.pl 4f
    add w24, w24, #1
    cmp w23, #0
    csel w23, w22, w23, eq
4:  mov w9, #1200
    cmp w22, w9
    b.ne 3b
    CSTR x0, "  %s: first hit %d, ticks with a hit %d\n"
    ADR x9, Lnames
    ldr x1, [x9, w20, uxtw #3]
    stp x1, x23, [sp, #-32]!
    str x24, [sp, #16]
    bl _printf
    add sp, sp, #32
    ADR x9, Lallwant
    ldrb w9, [x9, w20, uxtw]
    cmp w24, #0
    cset w10, ne
    cmp w9, w10
    cset w0, eq
    CHECK "species hurts the player or not", x20
    add w20, w20, #1
    cmp w20, #26
    b.ne 1b
    ADR x9, _stub_level
    str wzr, [x9, #LVL_DIM]
    LEAVE

; Lr_roll(): a spider flees from an armadillo three blocks away, but not from one that is rolled up
; (spider_armadillo_tests.rs: 40 ticks of its goals)
.zerofill __DATA,__bss,Lrolled,4,2
.text
.globl _armadillo_scared
_armadillo_scared:                      ; animal_land_armadillo.s
    ADR x9, Lrolled
    ldr w0, [x9]
    ret
Lr_roll:
    ENTER
    mov w20, #0                     ; 1 = rolled up
1:  mov w0, #2
    mov w1, #6000
    mov w2, #0xF0
    mov w3, #AWF_GRIEF | AWF_BRIGHT
    bl Lw_reset
    ADR x9, Lrolled
    str w20, [x9]
    AT 28.5, 1.0, 28.5
    bl Lw_player
    CSTR x0, "minecraft:armadillo"
    bl _ent_find
    mov w1, w0
    AT 3.5, 1.0, 0.5
    ADR x0, _stub_level
    bl _ent_spawn
    AT 0.5, 1.0, 0.5
    mov w0, #3
    bl Lw_mob
    mov x19, x0
    mov w22, #40
2:  bl Lw_tick
    subs w22, w22, #1
    b.ne 2b
    ldr d0, [x19, #EN_POS]          ; how far it went
    ldr d1, [x19, #EN_POS + 16]
    fmov d2, #0.5
    fsub d0, d0, d2
    fsub d1, d1, d2
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fmov d1, #1.0
    fcmp d0, d1
    cset w9, pl                     ; more than a block
    eor w10, w20, #1
    cmp w9, w10
    cset w0, eq
    CHECK "a spider and an armadillo, rolled up or not", x20
    add w20, w20, #1
    cmp w20, #2
    b.ne 1b
    LEAVE

; Lr_zog(): a zoglin with the player in its reach hits every 41 ticks, a baby every 16 (melee_cooldown_tests.rs)
Lr_zog:
    ENTER
    mov w20, #0                     ; 1 = the baby
1:  mov w0, #2
    mov w1, #18000
    mov w2, #0
    mov w3, #AWF_GRIEF
    bl Lw_reset
    AT 1.5, 1.0, 0.5
    bl Lw_player
    AT 0.5, 1.0, 0.5
    mov w0, #25
    bl Lw_mob
    mov x19, x0
    cbz w20, 2f
    mov x1, x0
    CKCALL _hostile_egg_baby
2:  mov w22, #0                     ; tick, last hit, hits, wrong gaps
    mov w23, #0
    mov w24, #0
    mov w25, #0
3:  ADR x9, Lvt
    stp wzr, wzr, [x9, #VT_INVUL]
    fmov s0, #20.0
    str s0, [x9, #VT_HEALTH]
    add w22, w22, #1
    bl Lw_tick
    bl Lw_health
    fmov s1, #20.0
    fcmp s0, s1
    b.pl 4f
    sub w9, w22, w23
    mov w10, #41
    mov w11, #16
    cmp w20, #0
    csel w10, w11, w10, ne
    cmp w9, w10
    cset w9, ne
    cmp w24, #0
    csel w9, wzr, w9, eq
    add w25, w25, w9
    mov w23, w22
    add w24, w24, #1
4:  cmp w22, #300
    b.ne 3b
    cmp w24, #6
    ccmp w25, #0, #0, ge
    cset w0, eq
    CHECK "zoglin's hits, 41 or 16 ticks apart", x24
    add w20, w20, #1
    cmp w20, #2
    b.ne 1b
    LEAVE

; Lr_breeze(): a breeze ten blocks from the player, then one three blocks away, for 2000 ticks each. It must take every
; pose, come down from every jump, stay on the level, and shoot. Its rules tick by tick are in t_breeze.s.
Lr_breeze:
    ENTER 64
    mov w20, #0
1:  mov w0, #2
    mov w1, #18000
    mov w2, #0
    mov w3, #AWF_GRIEF
    bl Lw_reset
    AT 10.5, 1.0, 0.5
    cbz w20, 2f
    AT 3.5, 1.0, 0.5
2:  bl Lw_player
    AT 0.5, 1.0, 0.5
    mov w0, #26
    bl Lw_mob
    mov x19, x0
    mov w21, #0                     ; poses seen
    mov w22, #0                     ; tick
    mov w23, #0                     ; ticks off the ground at a stretch, the most of it
    mov w24, #0
    mov w25, #0                     ; jumps
    mov w26, #0                     ; the pose before
    mov w27, #0                     ; charges
    fmov d8, #1.0                   ; how high it got
    str wzr, [sp]
3:  ADR x9, Lvt
    stp wzr, wzr, [x9, #VT_INVUL]
    fmov s0, #20.0
    str s0, [x9, #VT_HEALTH]
    add w22, w22, #1
    ADR x9, _ent_g
    ldr w9, [x9, #G_NEXTID]
    str w9, [sp, #4]
    bl Lw_tick
    ADR x9, _ent_g                  ; every new entity here is something it shot
    ldr w9, [x9, #G_NEXTID]
    ldr w10, [sp, #4]
    sub w9, w9, w10
    add w27, w27, w9
    ldr w9, [x19, #HD_A]
    mov w10, #1
    lsl w10, w10, w9
    orr w21, w21, w10
    cmp w9, #3
    ccmp w26, #3, #4, eq
    cinc w25, w25, ne
    mov w26, w9
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    add w23, w23, #1
    csel w23, w23, wzr, eq
    cmp w23, w24
    csel w24, w23, w24, gt
    ldr d0, [x19, #EN_POS + 8]
    fmaxnm d8, d8, d0
    mov w9, #2000
    cmp w22, w9
    b.ne 3b
    fcvtzs w9, d8
    stp x21, x25, [sp, #-48]!
    stp x24, x27, [sp, #16]
    str x9, [sp, #32]
    CSTR x0, "  breeze: poses %x, %d jumps, at most %d ticks in the air, %d charges, up to y %d\n"
    bl _printf
    add sp, sp, #48
    mov w9, #0xf
    mov w10, #0x1f
    cmp w20, #0
    csel w9, w9, w10, eq
    and w10, w21, w9
    cmp w9, w10
    cset w0, eq
    CHECK "a breeze takes its poses", x21
    sub w9, w25, #10
    cmp w9, #60
    cset w0, ls
    CHECK "a breeze jumps", x25
    sub w9, w24, #10
    cmp w9, #70
    cset w0, ls
    CHECK "and comes down", x24
    cmp w27, #10
    cset w0, ge
    CHECK "and shoots", x27
    ldr w9, [x19, #EN_FLAGS]
    and w9, w9, #1
    ldr d0, [x19, #EN_POS + 8]
    fmov d1, #1.0
    fcmp d0, d1
    cset w10, ge
    and w0, w9, w10
    CHECK "and is still on the level", x9
    add w20, w20, #1
    cmp w20, #2
    b.ne 1b
    LEAVE

; Lfrost(d0, d1, d2) -> EN*: a frostbite set up, with an ice ball in hand and the player as its target
Lfrost:
    ENTER
    mov w0, #29
    bl Lw_mob
    mov x19, x0
    mov w1, #0
    movi d0, #0
    mov x2, #0
    bl _hostile_hurt                ; sets it up
    CSTR x0, "minecraft:ice_ball"
    bl _item_find
    mov w9, #1
    str w0, [x19, #EN_EQUIP]
    str w9, [x19, #EN_EQUIP + SK_COUNT]
    mov x0, x19
    mov x1, #1
    bl _ai_set_target
    ldr s0, [x19, #EN_MAXHP]
    str s0, [x19, #EN_HEALTH]
    stp xzr, xzr, [x19, #EN_VEL]    ; the blow of nothing pushed it
    str xzr, [x19, #EN_VEL + 16]
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_GROUND
    str w9, [x19, #EN_FLAGS]
    mov x0, x19
    LEAVE
; Lisland(): only the block below the mob at 0.5 and the one below the player at (x0) stay of the floor
Lisland:
    ENTER
    mov w19, w0
    mov w6, #0
    WFILL -32, 0, -32, 31, 0, 31
    ADR x9, Lstone
    ldr w6, [x9]
    WFILL 0, 0, 0, 0, 0, 0
    ADR x9, Lstone
    ldr w6, [x9]
    mov w0, w19
    mov w1, #0
    mov w2, #0
    mov w3, w19
    mov w4, #0
    mov w5, #0
    bl Lw_fill
    LEAVE
; Lr_frost(): when a frostbite throws, how often, and what flies
.section __DATA,__const
.p2align 3
; distance, isRanged, ball in hand, on an island, may it throw (RangedZombie.shouldDoRangedAttack)
Lfgate:
    .double 16.0
    .long 0, 1, 0, 1
    .double 16.0625
    .long 1, 1, 0, 0
    .double 8.0
    .long 1, 0, 0, 0
    .double 5.0
    .long 0, 1, 0, 1
    .double 4.9375                  ; nearer than 5 and it can walk there
    .long 0, 1, 0, 0
    .double 4.9375
    .long 1, 1, 0, 1
    .double 3.0
    .long 1, 1, 0, 1
    .double 2.9375
    .long 1, 1, 0, 0
    .double 4.9375                  ; nearer than 5 and it cannot
    .long 0, 1, 1, 1
    .double 2.9375
    .long 1, 1, 1, 1
    .double 1.25                    ; in reach of its arms
    .long 0, 1, 1, 0
    .double 1.0                     ; the same, on a fence that it cannot climb
    .long 0, 1, 2, 0
    .double 0
    .long -1, 0, 0, 0
; difficulty, ticks from throw to throw at 8 of 16 blocks: floor(min + (max - min) / 2) of 60-60, 20-40, 15-30; the
; most a part of the speed is off: 1.6 * 0.0172275 * (14 - 4 * difficulty)
Lfwait:
    .long 1, 60
    .double 0.27565
    .long 2, 30
    .double 0.16540
    .long 3, 22
    .double 0.05514
.text
Lr_frost:
    ENTER 64
    ADR x20, Lfgate
    mov w21, #0
1:  ldr w9, [x20, #8]
    tbnz w9, #31, 3f
    mov w0, #2
    mov w1, #18000
    mov w2, #0
    mov w3, #AWF_GRIEF
    bl Lw_reset
    ldr d8, [x20]
    fmov d0, #0.5
    fadd d8, d8, d0
    ldr w9, [x20, #16]
    cbz w9, 2f
    fmov d9, #1.0
    cmp w9, #2
    b.ne 21f
    CSTR x0, "minecraft:oak_fence"
    bl Lstate
    mov w6, w0
    WFILL 1, 1, 0, 1, 1, 0
    fmov d9, #2.5
    b 22f
21: fcvtms w0, d8
    bl Lisland
    b 22f
2:  fmov d9, #1.0
22: fmov d0, d8
    fmov d1, d9
    fmov d2, #0.5
    bl Lw_player
    AT 0.5, 1.0, 0.5
    bl Lfrost
    mov x19, x0
    ldr w9, [x20, #12]
    str w9, [x19, #EN_EQUIP + SK_COUNT]
    stp xzr, xzr, [sp]
    ldr w9, [x20, #8]
    str w9, [sp, #8]                ; isRanged
    ldr x1, [x19, #EN_AI]
    ADR x9, _gl_frostbite
    ldr x16, [x9, #GL_USE]
    mov x0, x19
    mov x2, sp
    mov x3, #0
    bl _ck_call
    mov w22, w0
    ldr w9, [x20, #20]
    cmp w22, w9
    cset w0, eq
    CHECK "a frostbite may throw", x21
    add x20, x20, #24
    add w21, w21, #1
    b 1b
; from an island eight blocks off: the waits, the owner, the direction
3:  ADR x20, Lfwait
    mov w21, #0
4:  ldr w0, [x20]
    mov w1, #18000
    mov w2, #0
    mov w3, #AWF_GRIEF
    bl Lw_reset
    mov w0, #8
    bl Lisland
    AT 8.5, 1.0, 0.5
    bl Lw_player
    AT 0.5, 1.0, 0.5
    bl Lfrost
    mov x19, x0
    mov w22, #0                     ; tick, last throw, throws, wrong waits, wrong balls
    mov w23, #0
    mov w24, #0
    mov w25, #0
    mov w26, #0
5:  ADR x9, Lvt
    stp wzr, wzr, [x9, #VT_INVUL]
    fmov s0, #20.0
    str s0, [x9, #VT_HEALTH]
    add w22, w22, #1
    ADR x9, _ent_g
    ldr w27, [x9, #G_NEXTID]
    bl Lw_tick
    ADR x9, _ent_g
    ldr w9, [x9, #G_NEXTID]
    cmp w9, w27
    b.eq 7f
    sub w9, w22, w23
    ldr w10, [x20, #4]
    cmp w9, w10
    ccmp w24, #0, #4, ne            ; the first one has nothing to wait from
    cinc w25, w25, ne
    mov w23, w22
    add w24, w24, #1
    add w0, w27, #1                 ; G_NEXTID is the last one given
    ldr w1, [x19, #EN_ID]
    bl Lball_ok
    ldr d0, [x20, #8]
    fcmp d1, d0
    ccmp w0, #1, #0, ls
    cinc w26, w26, ne
7:  cmp w22, #400
    b.ne 5b
    CSTR x0, "  frostbite: %d throws in 400 ticks, wrong waits %d, wrong balls %d\n"
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl Lsay
    mov w9, #360                    ; the first comes within 40 ticks
    ldr w10, [x20, #4]
    udiv w9, w9, w10
    cmp w24, w9
    ccmp w25, #0, #0, ge
    cset w0, eq
    CHECK "a frostbite's throws", x24
    cmp w26, #0
    cset w0, eq
    CHECK "its balls", x26
    ldr d0, [x19, #EN_POS]
    fmov d1, #0.5
    fcmp d0, d1
    cset w0, eq
    fcvtzs w9, d0, #10
    CHECK "it could not walk", x9
    add x20, x20, #16
    add w21, w21, #1
    cmp w21, #3
    b.ne 4b
; ten blocks away on the flat it walks in while it throws (frostbite_ranged_tests.rs: nearer than 7 after 40 ticks)
    mov w0, #2
    mov w1, #18000
    mov w2, #0
    mov w3, #AWF_GRIEF
    bl Lw_reset
    AT 10.5, 1.0, 0.5
    bl Lw_player
    AT 0.5, 1.0, 0.5
    bl Lfrost
    mov x19, x0
    mov w22, #40
8:  bl Lw_tick
    subs w22, w22, #1
    b.ne 8b
    mov x0, x19
    bl Lw_dist
    fmov d1, #7.0
    fcmp d0, d1
    cset w0, mi
    fcvtzs w9, d0
    CHECK "a frostbite walks in while it throws", x9
    ; start and stop: isRanged, and the arms up while it aims
    ldr x1, [x19, #EN_AI]
    stp xzr, xzr, [sp]
    ADR x9, _gl_frostbite
    ldr x16, [x9, #GL_START]
    mov x0, x19
    mov x2, sp
    mov x3, #0
    bl _ck_call
    ldr w9, [sp, #8]
    ldr w10, [x19, #EN_FLAGS]
    ubfx w10, w10, #10, #1          ; EF2_AGGRESSIVE
    cmp w9, #1
    ccmp w10, #1, #0, eq
    cset w0, eq
    CHECK "a frostbite aims", x9
    ldr x1, [x19, #EN_AI]
    ADR x9, _gl_frostbite
    ldr x16, [x9, #GL_STOP]
    mov x0, x19
    mov x2, sp
    mov x3, #0
    bl _ck_call
    ldr w9, [sp, #8]
    ldr w10, [x19, #EN_FLAGS]
    ubfx w10, w10, #10, #1
    orr w9, w9, w10
    cmp w9, #0
    cset w0, eq
    CHECK "and lowers its arms", x9
    ; an ice ball flies like a snowball: 0.99 of its speed is left each tick
    CSTR x0, "minecraft:ice_ball"
    bl _ent_find
    mov w1, w0
    ADR x0, _stub_level
    ldr w2, [x19, #EN_ID]
    AT 0.5, 20.0, 0.5
    bl _proj_new
    mov x22, x0
    movi d0, #0
    movi d1, #0
    fmov d2, #1.0
    fmov s3, #1.0
    movi d4, #0
    bl _proj_shoot
    mov w23, #4
81: bl Lw_tick
    subs w23, w23, #1
    b.ne 81b
    ldr d0, [x22, #EN_VEL + 16]     ; three or four ticks' drag: 0.9606 to 0.9703
    adr x9, 82f
    ldp d1, d2, [x9]
    fcmp d0, d1
    ccmp w23, #0, #0, ge
    cset w0, eq
    fcmp d0, d2
    csel w0, w0, wzr, ls
    fcvtzs w9, d0, #20
    CHECK "an ice ball keeps 0.99 of its speed", x9
    ldr d0, [x22, #EN_VEL + 8]      ; and it fell by 0.03 a tick
    adr x9, 82f
    ldp d1, d2, [x9, #16]
    fcmp d0, d1
    cset w0, ge
    fcmp d0, d2
    csel w0, w0, wzr, ls
    fcvtzs w9, d0, #20
    CHECK "an ice ball falls by 0.03", x9
    LEAVE
.p2align 3
82: .double 0.9605, 0.9704, -0.12, -0.085
; Lball_ok(w0 id, w1 owner) -> w0 1 for an ice ball of that owner, thrown at 0.5, d1 how far its speed is off the aim. A new ball
; has already moved once when the tick is over, or not: then its speed is what it was shot with.
Lball_ok:
    ENTER
    mov w21, w1
    bl _ent_by_id
    cbz x0, 9f
    mov x20, x0
    CSTR x0, "minecraft:ice_ball"
    bl _ent_find
    ldr w9, [x20, #EN_TYPE]
    cmp w0, w9
    b.ne 9f
; aim: from (0.5, 1 + 1.74 - 0.1F, 0.5) to a third of 1.8 above the player's feet, and 0.12 up for each block
    fmov d3, #8.0
    ldr d4, 71f
    ldr d5, 71f + 8
    fmul d6, d3, d3
    fmadd d6, d4, d4, d6
    fsqrt d6, d6
    fdiv d3, d3, d6
    fdiv d4, d4, d6
    fmul d3, d3, d5
    fmul d4, d4, d5
    ldp d0, d1, [x20, #EN_VEL]
    ldr d2, [x20, #EN_VEL + 16]
    ldr w9, [x20, #EN_AGE]
    cbz w9, 1f
    ldr d5, 71f + 16                ; one step of flight: (v - 0.03 down) * 0.99F
    fdiv d0, d0, d5
    fdiv d1, d1, d5
    fdiv d2, d2, d5
    ldr d5, 71f + 24
    fadd d1, d1, d5
1:  fabd d0, d0, d3
    fabd d1, d1, d4
    fabs d2, d2
    fmaxnm d1, d1, d0
    fmaxnm d1, d1, d2
    ldr w9, [x20, #EN_OWNER]
    cmp w9, w21
    cset w0, eq
    b 10f
9:  mov w0, #0
    movi d1, #0
10: LEAVE
.p2align 3
71: .double -0.0799999985098839     ; 1.6 - 2.6399999985098839 + 0.96
    .double 1.6
    .double 0.9900000095367432
    .double 0.03

; Lr_ball(): what an ice ball does to the player: ceil(speed * 1.3), thrown from a block away
.section __DATA,__const
.p2align 3
Lbdmg: .long 0x3fcccccd, 3, 0x3f800000, 2, 0x3f333333, 1    ; 1.6, 1.0 and 0.7, less a tick's drag of 0.99
.text
Lr_ball:
    ENTER
    ADR x20, Lbdmg
    mov w21, #0
1:  mov w0, #2
    mov w1, #18000
    mov w2, #0
    mov w3, #AWF_GRIEF
    bl Lw_reset
    AT 8.5, 1.0, 0.5
    bl Lw_player
    AT 0.5, 1.0, 0.5
    bl Lfrost
    mov x19, x0
    CSTR x0, "minecraft:ice_ball"
    bl _ent_find
    mov w1, w0
    ADR x0, _stub_level
    ldr w2, [x19, #EN_ID]
    AT 7.6, 2.0, 0.5
    bl _proj_new
    mov x22, x0
    fmov d0, #1.0
    movi d1, #0
    movi d2, #0
    ldr s3, [x20]
    movi d4, #0
    bl _proj_shoot
    ADR x9, Lvt
    stp wzr, wzr, [x9, #VT_INVUL]
    fmov s0, #20.0
    str s0, [x9, #VT_HEALTH]
    mov x0, x19
    mov x1, #0
    bl _ai_set_target
    mov w23, #3
2:  bl Lw_tick
    subs w23, w23, #1
    b.ne 2b
    bl Lw_health
    fmov s1, #20.0
    fsub s0, s1, s0
    fcvtzs w9, s0
    ldr w10, [x20, #4]
    cmp w9, w10
    cset w0, eq
    CHECK "an ice ball's damage", x9
    add x20, x20, #8
    add w21, w21, #1
    cmp w21, #3
    b.ne 1b
    LEAVE

; Lr_back(): a breeze turns the player's snowball round at half its speed; when the same ball reaches it again, it is
; neither turned nor does it hit
Lr_back:
    ENTER
    ADR x9, Lph
    ADR x10, _hostile_deflect
    str x10, [x9, #64]              ; PH_DEFLECT
    ADR x10, _proj_hooks
    str x9, [x10]
    mov w0, #2
    mov w1, #18000
    mov w2, #0
    mov w3, #AWF_GRIEF
    bl Lw_reset
    AT 12.5, 1.0, 0.5
    bl Lw_player
    AT 0.5, 1.0, 0.5
    mov w0, #26
    bl Lw_mob
    mov x19, x0
    ldr s8, [x19, #EN_HEALTH]
    CSTR x0, "minecraft:snowball"
    bl _ent_find
    mov w1, w0
    ADR x0, _stub_level
    mov w2, #1
    AT 1.7, 1.8, 0.5
    bl _proj_new
    mov x20, x0
    fmov d0, #-1.0
    movi d1, #0
    movi d2, #0
    fmov s3, #1.5
    movi d4, #0
    bl _proj_shoot
    bl Lw_tick
    ldr d0, [x20, #EN_VEL]
    fcvtzs w9, d0, #10
    ldr d1, 8f                      ; 0.75, less at most a tick's drag on either side of the turn
    fmov d2, #0.75
    fcmp d0, d1
    ccmp w9, #0, #4, ge
    cset w0, gt
    fcmp d0, d2
    cset w10, ls
    and w0, w0, w10
    CHECK "a breeze turns a snowball at half speed", x9
    ldr w9, [x20, #EN_FLAGS]
    and w0, w9, #1
    CHECK "and the ball flies on", x9
    AT 1.7, 1.8, 0.5                ; once more
    ldp d3, d4, [x19, #EN_POS]
    fadd d0, d0, d3
    fmov d5, #0.5
    fsub d0, d0, d5
    ldr d2, [x19, #EN_POS + 16]
    fmov d1, d4
    ldr d6, 8f + 8
    fadd d1, d1, d6
    stp d0, d1, [x20, #EN_POS]
    str d2, [x20, #EN_POS + 16]
    fmov d0, #-1.5
    movi d1, #0
    stp d0, d1, [x20, #EN_VEL]
    str xzr, [x20, #EN_VEL + 16]
    bl Lw_tick
    ldr d0, [x20, #EN_VEL]
    fmov d1, #-1.25
    fcmp d0, d1
    cset w0, mi
    fcvtzs w9, d0, #10
    CHECK "the second time it goes on", x9
    ldr w9, [x20, #EN_FLAGS]
    and w0, w9, #1
    CHECK "and is not spent", x9
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, s8
    cset w0, eq
    CHECK "and hurts nobody", x9
    ADR x9, Lph
    str xzr, [x9, #64]
    LEAVE
.p2align 3
8:  .double 0.73, 0.8

; Lr_snow(): ClimbOnTopOfPowderSnowGoal.canUse: species, the block above its feet, wanted
.section __DATA,__const
.p2align 3
Lsnrow:
    .quad 28, Lsnp, 1
    .quad 28, Lsna, 1
    .quad 28, Lsns, 0
    .quad 13, Lsnp, 1
    .quad 0, Lsnp, 0                ; a zombie does not walk on it
    .quad -1
.section __TEXT,__cstring,cstring_literals
Lsnp: .asciz "minecraft:powder_snow"
Lsna: .asciz "minecraft:air"
Lsns: .asciz "minecraft:stone"
.text
Lr_snow:
    ENTER 32
    ADR x20, Lsnrow
    mov w21, #0
1:  ldr x9, [x20]
    tbnz x9, #63, 9f
    mov w0, #2
    mov w1, #18000
    mov w2, #0
    mov w3, #AWF_GRIEF
    bl Lw_reset
    CSTR x0, "minecraft:powder_snow"
    bl Lstate
    mov w6, w0
    WFILL 0, 1, 0, 0, 1, 0
    ldr x0, [x20, #8]
    bl Lstate
    mov w6, w0
    WFILL 0, 2, 0, 0, 2, 0
    AT 0.5, 1.0, 0.5
    ldr w0, [x20]
    bl Lw_mob
    mov x19, x0
    mov w1, #0
    movi d0, #0
    mov x2, #0
    bl _hostile_hurt
    ldr x1, [x19, #EN_AI]
    ADR x9, _gl_climb_snow
    ldr x16, [x9, #GL_USE]
    mov x0, x19
    mov x2, sp
    mov x3, #0
    bl _ck_call
    ldr w9, [x20, #16]
    cmp w0, w9
    cset w0, eq
    CHECK "climbs out of powder snow", x21
    add x20, x20, #24
    add w21, w21, #1
    b 1b
9:  mov w0, #2                      ; no snow at its feet, but its box touched some (E_PF bit 14): then too
    mov w1, #18000
    mov w2, #0
    mov w3, #AWF_GRIEF
    bl Lw_reset
    AT 0.5, 1.0, 0.5
    mov w0, #28
    bl Lw_mob
    mov x19, x0
    mov w1, #0
    movi d0, #0
    mov x2, #0
    bl _hostile_hurt
    mov w22, #0
    mov w23, #2
91: ldr w9, [x19, #E_PF]
    bfi w9, w22, #14, #1
    str w9, [x19, #E_PF]
    ldr x1, [x19, #EN_AI]
    ADR x9, _gl_climb_snow
    ldr x16, [x9, #GL_USE]
    mov x0, x19
    mov x2, sp
    mov x3, #0
    bl _ck_call
    cmp w0, w22
    cset w0, eq
    CHECK "touching powder snow is being in it", x22
    mov w22, #1
    subs w23, w23, #1
    b.ne 91b
  mov w6, #0
    WFILL 0, 1, 0, 0, 2, 0
    LEAVE

; Lr_shulker(): a shulker on the floor eight blocks from the player: it opens, shoots and hits. Then the floor under it
; turns to air beside a wall, and it takes the wall; then the wall goes too, and it must teleport to a place that holds
; it. Its rules tick by tick are in t_shulker.s; here _ent_boxes, _ent_in_box and _proj_new are the real ones.
Lr_shulker:
    ENTER 32
    mov w0, #2
    mov w1, #18000
    mov w2, #0
    mov w3, #AWF_GRIEF
    bl Lw_reset
    AT 8.5, 1.0, 0.5
    bl Lw_player
    AT 0.5, 1.0, 0.5
    mov w0, #27
    bl Lw_mob
    mov x19, x0
    ADR x1, _stub_level
    mov w2, #0
    CKCALL _hostile_finalize
    mov w22, #0                         ; tick
    mov w23, #0                         ; ticks with a hit
    mov w24, #0                         ; bullets
    movi d8, #0                         ; how far it opened
1:  ADR x9, Lvt
    stp wzr, wzr, [x9, #VT_INVUL]
    fmov s0, #20.0
    str s0, [x9, #VT_HEALTH]
    ADR x9, _ent_g
    ldr w25, [x9, #G_NEXTID]
    bl Lw_tick
    ADR x9, _ent_g
    ldr w9, [x9, #G_NEXTID]
    sub w9, w9, w25
    add w24, w24, w9
    ldr s0, [x19, #HD_D]
    fmaxnm s8, s8, s0
    bl Lw_health
    fmov s1, #20.0
    fcmp s0, s1
    cinc w23, w23, mi
    add w22, w22, #1
    cmp w22, #600
    b.ne 1b
    CSTR x0, "  shulker: %d bullets, %d ticks with a hit\n"
    mov w1, w24
    mov w2, w23
    bl Lsay
    fmov s0, #1.0
    fcmp s8, s0
    cset w0, eq
    CHECK "a shulker opens", x24
    sub w9, w24, #5                     ; one each 20 to 110 ticks: 600 / 110 to 600 / 20
    cmp w9, #25
    cset w0, ls
    CHECK "and shoots", x24
    cmp w23, #0
    cset w0, ne
    CHECK "and hits", x23
    ldr w9, [x19, #HD_B]
    cmp w9, #0
    cset w0, eq
    CHECK "and stays on the floor", x9
    ldr d0, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS + 8]
    fmov d2, #0.5
    fmov d3, #1.0
    fcmp d0, d2
    fccmp d1, d3, #0, eq
    cset w0, eq
    CHECK "where it was", xzr

    ADR x9, Lstone
    ldr w6, [x9]
    WFILL -1, 1, 0, -1, 1, 0            ; a wall to the west, then no floor
    mov w6, #0
    WFILL 0, 0, 0, 0, 0, 0
    bl Lw_tick
    ldr w9, [x19, #HD_B]
    cmp w9, #4                          ; west
    cset w0, eq
    CHECK "without its floor it takes the wall", x9
    ldr d0, [x19, #EN_POS]
    fmov d2, #0.5
    fcmp d0, d2
    cset w0, eq
    CHECK "and has not moved", xzr

    mov w6, #0
    WFILL -1, 1, 0, -1, 1, 0
    mov w22, #0                         ; five tries a tick, about one in 17 finds the floor's top or bottom
2:  bl Lw_tick
    add w22, w22, #1
    ldr d0, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS + 16]
    fmov d2, #0.5
    fcmp d0, d2
    fccmp d1, d2, #0, eq
    b.ne 3f
    cmp w22, #200
    b.ne 2b
3:  CSTR x0, "  shulker: gone after %d ticks\n"
    mov w1, w22
    bl Lsay
    cmp w22, #200
    cset w0, ne
    CHECK "without a hold it teleports", x22
    ldr d0, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS + 8]
    ldr d2, [x19, #EN_POS + 16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    stp w1, w2, [sp]
    str w3, [sp, #8]
    ADR x0, _stub_level
    bl _lvl_get
    mov w20, w0
    cmp w20, #0
    cset w0, eq
    CHECK "into air", x20
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    ldr w9, [x19, #HD_B]                ; 0 stands on the floor, 1 hangs under it
    cmp w9, #0
    mov w10, #1
    cneg w10, w10, eq
    add w2, w2, w10
    ADR x0, _stub_level
    bl _lvl_get
    ADR x9, Lstone
    ldr w9, [x9]
    cmp w0, w9
    cset w0, eq
    CHECK "to a place that holds it", x20
    ldr w9, [x19, #EN_FLAGS]
    and w0, w9, #1
    CHECK "and lives", x9
    LEAVE

; Lr_pigs(): three zombified piglins, one hit by the player: that one is angry at once, the two others after an alert
Lr_pigs:
    ENTER 32
    mov w0, #2
    mov w1, #18000
    mov w2, #0
    mov w3, #AWF_GRIEF
    bl Lw_reset
    AT 14.5, 1.0, 0.5
    bl Lw_player
    AT 0.5, 1.0, 0.5
    mov w0, #21
    bl Lw_mob
    mov x19, x0
    AT -5.5, 1.0, 3.5
    mov w0, #21
    bl Lw_mob
    mov x20, x0
    AT 2.5, 1.0, -8.5
    mov w0, #21
    bl Lw_mob
    mov x21, x0
    mov w22, #0
1:  bl Lw_tick                          ; a hit at age 0 is never answered
    add w22, w22, #1
    cmp w22, #20
    b.ne 1b
    ldr x9, [x19, #EN_TARGET]
    ldr x10, [x20, #EN_TARGET]
    orr x9, x9, x10
    cmp x9, #0
    cset w0, eq
    CHECK "zombified piglins are peaceful", x9
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:player_attack"
    bl _reg_find
    mov w1, w0
    mov x0, x19
    fmov s0, #1.0
    mov x2, #1
    CKCALL _ent_hurt
    mov w22, #0
    mov w23, #0                         ; when each has the player as its target
    mov w24, #0
    mov w25, #0
2:  bl Lw_tick
    add w22, w22, #1
    ldr x9, [x19, #EN_TARGET]
    cmp x9, #1
    ccmp w23, #0, #0, eq
    csel w23, w22, w23, eq
    ldr x9, [x20, #EN_TARGET]
    cmp x9, #1
    ccmp w24, #0, #0, eq
    csel w24, w22, w24, eq
    ldr x9, [x21, #EN_TARGET]
    cmp x9, #1
    ccmp w25, #0, #0, eq
    csel w25, w22, w25, eq
    cmp w22, #200
    b.ne 2b
    CSTR x0, "  zombified piglins: angry on ticks %d, %d, %d\n"
    mov w1, w23
    mov w2, w24
    mov w3, w25
    bl Lsay
    sub w9, w23, #1
    cmp w9, #2
    cset w0, lo
    CHECK "the one that was hit is angry", x23
    cmp w24, #0
    ccmp w25, #0, #4, ne
    cset w0, ne
    CHECK "and calls the others", x24
    LEAVE

Lreal:
    ENTER
    bl _jm_init
    ADR x9, _ent_g
    mov x10, #7
    str x10, [x9, #G_SEED]
    CKCALL _ent_init
    bl _ai_init
    bl _proj_init
    bl _hostile_init
    ADR x9, _hostile_arrow
    ADR x10, Lw_shot
    str x10, [x9]
    ADR x9, _hostile_vt
    ADR x10, Lvt
    str x10, [x9]
    ADR x0, Lvt
    bl _vit_init
    ADR x0, Lpl
    ADR x1, _stub_level
    mov x2, #0
    bl _vit_bind
    ADR x0, Lpl
    ADR x1, Lvt
    mov x2, #0
    ADR x3, _stub_level
    bl _ent_set_player
    CSTR x0, "minecraft:stone"
    bl _st_find
    ADR x9, Lstone
    str w0, [x9]
    .ifdef REAL_AI
    bl Lr_zombie
    bl Lr_skeleton
    bl Lr_creeper
    bl Lr_spider
    .endif
    bl Lr_sun
    .ifdef REAL_AI
    bl Lr_trace
    bl Lr_roll
    bl Lr_pigs
    bl Lr_zog
    bl Lr_breeze
    bl Lr_shulker
    bl Lr_frost
    bl Lr_ball
    bl Lr_back
    bl Lr_snow
    bl Lr_all
    .endif
    LEAVE
.endif

.globl _main
_main:
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    bl _access_ok
    cbnz w0, 1f
    CSTR x0, "SKIP hostile: no build/pack/26.4.1.pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    bl _jm_init
    .ifdef REAL_ENTITY
    bl Lreal
    CSTR x0, "hostile, real modules"
    bl _t_done
    LEAVE
    .endif
    CKCALL _hostile_init
    ADR x9, _hostile_halloween      ; whatever today is
    str wzr, [x9]
    bl Lt_fin
    bl Lt_crossbow
.ifdef REAL_ENCH
    CKCALL _loot_init
    cmp w0, #0
    cset w0, eq
    CHECK "_loot_init", x0
    mov x0, #0
    ADR x1, Lnomenus
    bl _work_init
    cmp w0, #0
    cset w0, eq
    CHECK "_work_init", x0
    CKCALL _mobench_init
    cmp w0, #0
    cset w0, eq
    CHECK "_mobench_init", x0
.endif
    CSTR x0, "build/fixtures2/host_final.bin"
    mov w1, #0
    mov w2, #26
    bl Lt_record
    CSTR x0, "build/fixtures2/host_final2.bin"
    mov w1, #26
    mov w2, #29
    bl Lt_record
.ifdef REAL_ENCH
    ADR x9, _hostile_enchant        ; the other checks count draws without it
    str xzr, [x9]
.endif
    bl Lt_creeper
    bl Lt_despawn
    bl Lt_idle
    bl Lt_burn
    bl Lt_xp
    bl Lt_nbt
    bl Lt_arrow
    bl Lt_reinforce
    bl Lt_convert
    bl Lt_mite
    bl Lt_hits
    bl Lt_cube
    bl Lt_ender
    bl Lt_more
    bl Lt_seven
    bl Lt_zog
    bl Lt_names
    bl Lt_fields
    CSTR x0, "hostile"
    bl _t_done
    LEAVE
_access_ok:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, #4
    bl _access
    cmp w0, #0
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret
