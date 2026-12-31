; What fishing.s, entity.s and explode.s call, for test/t_fishing.s: a level of 64 x 64 x 64 blocks as in stub_level.s, but with a
; record of what is heard and seen, and answers for loot, vitals and statistics from the variables below.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "ge.inc"

.globl _fs_last, _fs_prev, _snd_name, _fs_level, _fs_light, _fs_rain, _fs_bounds, _fs_border, _fs_heard, _fs_seen, _fs_landed, _fs_fallen, _fs_break, _fs_calls
.globl _fs_on, _fs_nloot, _fs_loot, _fs_drops, _fs_orbs, _fs_luck, _fs_lootctx, _fs_lc, _fs_le, _fs_wear, _fs_felt
.globl _veh_kind, _proj_hooks, _spawn_biome_fn, _blk_npistons
.data
.p2align 4
_fs_level:
    .long -32, 64, 0, 1             ; min y, height, overworld, simulated here
    .long 1, 2
    .quad 0, 0
    .long 0, 0
    .quad 1234, 0
    .quad 0x5DEECE66D ^ 42, 0, 0, 0 ; its random, Java seed 42
    .quad 0, 0
    .space LVL_SIZE - 112
_fs_light: .long 0xF0
_fs_rain: .long 0
_fs_bounds: .long 0                 ; 1: _fs_border holds
_fs_break: .long 0                  ; what _combat_durability answers
.p2align 3
_fs_heard: .quad 0, 0               ; the sounds folded into a number, how many
_fs_last: .space 48
_fs_prev: .space 48                ; the one before it
_fs_seen: .quad 0                   ; the particles
_fs_landed: .quad 0, 0, 0, 0        ; how many projectile_land, and where the last
_fs_felt: .long 0, 0                ; other game events, the last
_fs_calls: .space 64                ; u32: 0 used, 1 broke, 2 custom statistic, 3 its last, 4 _adv_item, 5 _adv_item_entity, 6 wear calls, 7 last amount,
                                    ; 8 last entity of _adv_item_entity is a pointer (0 none, 1 the player, 2 an entity), 9 item of the last _adv_
_fs_luck: .double 0.0
_fs_wear: .long 0, 0
_fs_nloot: .long 0, 0               ; how many stacks of _fs_loot the table gives
_proj_hooks: .quad 0
_spawn_biome_fn: .quad 0
_blk_npistons: .long 0
.zerofill __DATA,__common,_veh_kind,4096,3
.zerofill __DATA,__common,_fs_on,4096,3     ; u32 by entity id: what it rides
.zerofill __DATA,__common,_fs_border,32,3
.zerofill __DATA,__common,_fs_loot,1024,4
.zerofill __DATA,__common,_fs_drops,16384,4 ; {u32 how many}, 16 bytes; then 1024 each: the EN _ent_drop gave
.zerofill __DATA,__common,_fs_orbs,1024,3   ; {u32 how many}, 8 bytes; then {f64[3], u32 value, 0}
.zerofill __DATA,__common,_fs_lc,256,4      ; the last _loot_run's context, and its entity
.zerofill __DATA,__common,_fs_le,64,4
.zerofill __DATA,__bss,Lcells,64*64*64*2,4
.zerofill __DATA,__bss,Lrandom,32,3
.text
.p2align 2
; w1 x, w2 y, w3 z -> x9 cell, b.hs outside
.macro CELL
    add w9, w1, #32
    add w10, w2, #32
    add w11, w3, #32
    orr w12, w9, w10
    orr w12, w12, w11
    add w10, w11, w10, lsl #6
    add w9, w9, w10, lsl #6
    cmp w12, #64
.endm
FN _lvl_get
    CELL
    b.hs 1f
    ADR x10, Lcells
    ldrh w0, [x10, w9, uxtw #1]
    ret
1:  mov w0, #0
    ret
FN _lvl_set
    CELL
    b.hs 1f
    ADR x10, Lcells
    strh w4, [x10, w9, uxtw #1]
1:  mov w0, #0
    ret
; _fs_reset(): all air
FN _fs_reset
    ADR x0, Lcells
    mov w1, #0
    mov w2, #(64*64*64*2)
    b _memset
FN _lvl_loaded
    mov w0, #1
    ret
FN _lvl_light
    ADR x9, _fs_light
    ldr w0, [x9]
    ret
FN _lvl_height
FN _lvl_main
FN _world_get_block
FN _world_get_chunk
FN _blk_pistonboxes
FN _vit_hurt_by
FN _sv_seqs
    mov x0, #0
    ret
FN _wx_rain_at
    ADR x9, _fs_rain
    ldr w0, [x9]
    ret
FN _bd_bounds
    ADR x9, _fs_bounds
    ldr w9, [x9]
    ADR x0, _fs_border
    cmp w9, #0
    csel x0, x0, xzr, ne
    ret
FN _veh_of
    ADR x9, _fs_on
    cmp w0, #1024
    b.hs 1f
    ldr w0, [x9, w0, uxtw #2]
    ret
1:  mov w0, #0
    ret

; ---------------------------------------------------------------- heard and seen. mix: h = rotl((h ^ x) * 0x100000001b3, 23)
; x11 the number, x12 the factor
.macro MIX r
    eor x11, x11, \r
    mul x11, x11, x12
    ror x11, x11, #41
.endm
.macro MIXD d
    fmov x10, \d
    MIX x10
.endm
.macro MIXS s
    fmov w10, \s
    MIX x10
.endm
.set FACTOR, 0x100000001b3
FN _lvl_sound
    ADR x9, _fs_last
    ldp q16, q17, [x9]
    ldr q18, [x9, #32]
    ADR x10, _fs_prev
    stp q16, q17, [x10]
    str q18, [x10, #32]
    stp w1, wzr, [x9]
    stp d0, d1, [x9, #8]
    str d2, [x9, #24]
    stp s3, s4, [x9, #32]
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    mov w0, w1
    bl _snd_name
    cmp w0, #0
    b.eq 1f
    mov w0, w0
    ADR x9, _fs_heard
    ldr x11, [x9]
    MOV64 x12, FACTOR
    MIX x0
    ADR x13, _fs_last
    ldp d0, d1, [x13, #8]
    ldr d2, [x13, #24]
    ldp s3, s4, [x13, #32]
    MIXD d0
    MIXD d1
    MIXD d2
    MIXS s3
    MIXS s4
    str x11, [x9]
    ldr x10, [x9, #8]
    add x10, x10, #1
    str x10, [x9, #8]
1:  ldp x29, x30, [sp], #48
    ret
; _snd_name(w0 id) -> w0 what fishing_oracle.rs calls it: 11 splash, 12 a breeze, 13 throw, 14 retrieve, 15 a rod breaks
_snd_name:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov w19, w0
    mov w20, #11
.macro SND name
    CSTR x0, "minecraft:\name"
    bl _snd_find
    cmp w0, w19
    b.eq 8f
    add w20, w20, #1
.endm
    SND entity.fishing_bobber.splash
    SND entity.breeze.deflect
    SND entity.fishing_bobber.throw
    SND entity.fishing_bobber.retrieve
    SND entity.item.break
    mov w20, #0
8:  mov w0, w20
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
; the registry's numbers: _pt_type hands them on
FN _pt_type
    ret
FN _pt_packet
    stp x29, x30, [sp, #-96]!
    mov x29, sp
    stp d0, d1, [sp, #16]
    str d2, [sp, #32]
    stp w2, w3, [sp, #40]
    stp w4, w0, [sp, #48]
    ldp x9, x10, [x5]
    ldr x11, [x5, #16]
    stp x9, x10, [sp, #56]
    str x11, [sp, #72]
    str x1, [sp, #80]
    CSTR x0, "minecraft:particle_type"
    CSTR x1, "minecraft:bubble"
    bl _reg_find
    ldr w9, [sp, #52]
    mov w10, #1
    cmp w0, w9
    b.eq 1f
    CSTR x0, "minecraft:particle_type"
    CSTR x1, "minecraft:fishing"
    bl _reg_find
    ldr w9, [sp, #52]
    mov w10, #2
    cmp w0, w9
    b.eq 1f
    CSTR x0, "minecraft:particle_type"
    CSTR x1, "minecraft:splash"
    bl _reg_find
    ldr w9, [sp, #52]
    cmp w0, w9
    mov w10, #3
    csel w10, w10, wzr, eq
1:  ADR x9, _fs_seen
    ldr x11, [x9]
    MOV64 x12, FACTOR
    MIX x10
    ldp d0, d1, [sp, #16]
    ldr d2, [sp, #32]
    MIXD d0
    MIXD d1
    MIXD d2
    ldp s0, s1, [sp, #56]
    ldp s2, s3, [sp, #64]
    ldp s4, s5, [sp, #72]
    MIXS s0
    MIXS s1
    MIXS s2
    MIXS s3
    ldr w10, [sp, #40]
    MIX x10
    ; the three speeds are one, nothing random or forced, no option
    ldr w13, [sp, #44]
    ldr w14, [sp, #48]
    ldr x15, [sp, #80]
    orr w13, w13, w14
    orr x13, x13, x15
    fcmp s3, s4
    fccmp s3, s5, #0, eq
    ccmp x13, #0, #0, eq
    csinv x11, x11, xzr, eq
    str x11, [x9]
    ldp x29, x30, [sp], #96
    ret
FN _ge_post
    cmp w1, #GE_projectile_land
    b.ne 1f
    ADR x9, _fs_landed
    ldr x10, [x9]
    add x10, x10, #1
    stp x10, xzr, [x9]
    stp d0, d1, [x9, #8]
    str d2, [x9, #24]
    ret
1:  ADR x9, _fs_felt
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w1, [x9]
    ret
; _fs_fold() -> x0 the sounds and then the landing of this tick as fishing_oracle.rs folds them; both begin again
FN _fs_fold
    ADR x9, _fs_heard
    ldr x11, [x9]
    stp xzr, xzr, [x9]
    ADR x9, _fs_landed
    ldr x13, [x9]
    str xzr, [x9]
    cbz x13, 1f
    MOV64 x12, FACTOR
    mov x10, #21
    MIX x10
    ldp d0, d1, [x9, #8]
    ldr d2, [x9, #24]
    MIXD d0
    MIXD d1
    MIXD d2
1:  mov x0, x11
    ret

; ---------------------------------------------------------------- what reeling in calls
.macro COUNT at
    ADR x9, _fs_calls
    ldr w10, [x9, #\at*4]
    add w10, w10, #1
    str w10, [x9, #\at*4]
.endm
FN _stat_used
    COUNT 0
    ret
FN _stat_broke
    COUNT 1
    ret
FN _stat_custom
    COUNT 2
    str w0, [x9, #12]
    ret
FN _adv_item
    ldr w11, [x1]
    COUNT 4
    str w11, [x9, #36]
    ret
FN _adv_item_entity
    ldr w11, [x1]
    COUNT 5
    str w11, [x9, #36]
    cmp x2, #1
    mov w10, #2
    csel w10, w10, w2, hi
    str w10, [x9, #32]
    ret
FN _vit_random
    ADR x0, Lrandom
    ret
FN _vit_attr
    ADR x9, _fs_luck
    ldr d0, [x9]
    cmp w1, #6
    b.eq 1f
    movi d0, #0
1:  ret
FN _combat_durability
    COUNT 6
    str w1, [x9, #28]
    ADR x9, _fs_wear
    str w3, [x9]
    ADR x9, _fs_break
    ldr w9, [x9]
    cbz w9, 1f
    str wzr, [x0, #SK_COUNT]
1:  mov w0, w9
    ret
FN _loot_ctx_init
    mov w1, #0
    mov w2, #160
    b _memset
FN _loot_find
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    CSTR x1, "minecraft:gameplay/fishing"
    bl _strcmp
    cmp w0, #0
    mov w0, #77
    csinv w0, w0, wzr, eq
    ldp x29, x30, [sp], #16
    ret
FN _loot_run
    ENTER
    mov x19, x0
    mov x20, x2
    mov x21, x3
    ADR x0, _fs_lc
    mov x1, x19
    mov x2, #160
    bl _memcpy
    ADR x0, _fs_le
    ldr x1, [x19, #80]
    mov x2, #48
    bl _memcpy
    ADR x9, _fs_nloot
    ldr w22, [x9]
    ADR x23, _fs_loot
1:  cbz w22, 2f
    sub w22, w22, #1
    mov x0, x21
    mov x1, x23
    add x23, x23, #SK_SIZE
    blr x20
    b 1b
2:  mov w0, #0
    LEAVE
FN _ent_drop
    ADR x9, _fs_drops
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    add x0, x9, #16
    add x0, x0, x10, lsl #10
    ldr w12, [x1]
    str w12, [x0, #EN_STACK]
    stp d0, d1, [x0, #EN_POS]
    str d2, [x0, #EN_POS+16]
    mov w12, #10
    str w12, [x0, #EN_PICKUP]
    ret
FN _xp_one
    ADR x9, _fs_orbs
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    add x9, x9, #8
    add x9, x9, x10, lsl #5
    stp d0, d1, [x9]
    str d2, [x9, #16]
    str w1, [x9, #24]
    ret
; both enchantments of the rod have the level _fs_ench
.globl _fs_ench
.zerofill __DATA,__common,_fs_ench,4,2
FN _item_ench_level
    ADR x9, _fs_ench
    ldr w0, [x9]
    ret
FN _item_copy                       ; no components here
    ldp q0, q1, [x1]
    stp q0, q1, [x0]
    ret
FN _item_clear
    movi v0.16b, #0
    stp q0, q0, [x0]
    ret
FN _item_comp_release
    ret
