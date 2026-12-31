; Fishing: the rod, the hook's flight and floating, the fish, what is reeled in. FishingRodItem and FishingHook.
; Ported from reference/horizon crates/horizon-client/src/game/items/fishing.rs (hf below), with projectiles.rs
; border_stop and border_bounce (hp) and using_item.rs use_vibration. Words of the hook: fish.inc. Main thread only.
;
;   _fish_init()                       once, after _pack_open, _ent_init, _snd_init and _json's files
;   _fish_use(PL*, LVL*, SK *rod, w3 hand, VT*) -> w0 1: a click with the rod: casts, or reels in. FishingRodItem.use
;   _fish_of(w0 id of a player) -> EN* of their hook, or 0
;   _fish_born(EN*)                    a hook that somebody else made (remote.s): _fish_of finds it from now on
;   _fish_tick(EN*)                    registered with entity.s: FishingHook.tick where the world is simulated
;   _fish_client_tick(EN*)             a server's hook that holds nothing, between two packets. client_hook_step
;   _fish_client_bite(EN*)             a fish pulls a server's hook down. FishingHook.onSyncedDataUpdated
;   _srv_who                           serve.s: while it is a guest's turn _fish_use casts for them
;   _fish_event_fn                     fn(EN*, w1 31) or 0: the hook pulls what it holds; for the guests of an open world
; A hook is never saved (the pack's entity type says so) and goes with its chunk.
;
; Whose random is drawn from: the hook's own (EN_RNG) for everything that moves it, the fish and the orb's value; the
; level's for the pitch of throw and retrieve and of a rod that breaks; the player's for Unbreaking; the table's own
; sequence for the catch; one made of its UUID and the time for the pull of a fish, so that every client sees the same.
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
DCONSTS
.include "fish.inc"
.include "ge.inc"
.include "advance.inc"
.include "stats.inc"

; explode.s
.set XC_PLAYER, 32
.set XP_POS, 0
.set XP_WIDTH, 24
.set XP_FLAGS, 36
.set XP_VT, 40
.set XP_PUSH, 48
.set RH_LOC, 0
.set RH_SIZE, 48
; projectile.s
.set PH_CTX, 0
.set PH_BLOCKHIT, 40
; loot.s
.set LC_LEVEL, 0
.set LC_POS, 8
.set LC_LUCK, 56
.set LC_BIOME, 64
.set LC_FLAGS, 72
.set LC_THIS, 80
.set LC_SEQS, 144
.set LC_SIZE, 160
.set LCF_POS, 1
.set LCF_EMPTY, 4
.set LE_TYPE, 0
.set LE_FLAGS, 4
.set LE_SIZE, 48
.set LEF_OPENWATER, 32
; json.s
.set JV_PTR, 0                  ; and the length behind it
.set JV_TYPE, 16
.set SLOT_OFFHAND, 40
.set STAND_BITS, EN_EXTRA+76    ; stand.s: bit 0 a marker
.set PULL_EVENT, 31             ; EntityEvent of FishingHook.retrieve

; what a hook can catch, in the order in which hf looks at them: on a tie the first wins
.set C_MOB, 1
.set C_PLAYER, 2
.set C_STAND, 3
.set C_BOAT, 4                  ; vehicle.s VC_BOAT + 3
.set C_CART, 5
.set C_ITEM, 6
.set C_TNT, 7

; ---------------------------------------------------------------- looked up once
.set F_READY, 0
.set F_TYPE, 4                  ; entity types
.set F_BREEZE, 8
.set F_ROD, 12                  ; item
.set F_LILY, 16                 ; blocks
.set F_WATER, 20
.set F_SCAST, 24                ; sounds
.set F_SREEL, 28
.set F_SSPLASH, 32
.set F_SBREEZE, 36
.set F_SBREAK, 40
.set F_PBUBBLE, 44              ; particles, T_* of particle.s
.set F_PFISH, 48
.set F_PSPLASH, 52
.set F_FISHES, 56               ; item tag
.set F_VLURE, 64                ; f32 base, per level above the first: fishing_time_reduction of Lure, seconds
.set F_VLUCK, 72                ; fishing_luck_bonus of Luck of the Sea
.set F_SIZE, 80
.zerofill __DATA,__bss,Lf,F_SIZE,4
.set KINDS, 1024
.zerofill __DATA,__bss,Lkinds,KINDS,4   ; u8 by entity type: C_*, 0 for what decides itself
.set HOOKS, 128
.zerofill __DATA,__bss,Lhooks,HOOKS*8,4 ; {i32 player, i32 hook}: found again by id and looked at, so it may be out of date
.globl _fish_event_fn
.comm _srv_who, 4, 2                 ; serve.s: 0 = the turn of the player at the screen, else the guest's entity id
.zerofill __DATA,__common,_fish_event_fn,8,3

.section __TEXT,__const
.p2align 3
Lkp1:   .double 0.1
Lkp2:   .double 0.2
Lkp3:   .double 0.3
Lkp6:   .double 0.6
Lkp8:   .double 0.8
Lkp9:   .double 0.9
Lkp92:  .double 0.92
Lkp01:  .double 0.01
Lkp08:  .double 0.08
Lk20:   .double 20.0
Lkdev:  .double 0.0103365
Lkfdev: .double 9.188
Lkgrav: .double 0.029999999329447746    ; f64::from(0.03f32)
Lkp1f:  .double 0.10000000149011612     ; f64::from(0.1f32)
Lkem7:  .double 1.0e-7
Lknorm: .double 9.999999747378752e-6    ; Vec3.normalize: shorter than this is nothing
Lkedge: .double 9.999999747378752e-6    ; f64::from(1.0e-5f32), WorldBorder.clampToBounds
Lk1024: .double 1024.0
.text

.set FB_0_01, 0x3c23d70a
.set FB_0_02, 0x3ca3d70a
.set FB_0_04, 0x3d23d70a
.set FB_0_05, 0x3d4ccccd
.set FB_0_1, 0x3dcccccd
.set FB_0_15, 0x3e19999a
.set FB_0_2, 0x3e4ccccd
.set FB_0_4, 0x3ecccccd
.set FB_0_6, 0x3f19999a
.set FB_0_8, 0x3f4ccccd
.set FB_RAD, 0x3c8efa35         ; (PI / 180) as f32
.set FB_PI, 0x40490fdb
.set FB_360, 0x43b40000

; w\r = what was looked up. Changes x\r only
.macro FID r, at
    adrp x\r, Lf@PAGE
    add x\r, x\r, Lf@PAGEOFF
    ldr w\r, [x\r, #\at]
.endm
.macro LOADV a, b, c, base, at=0
    ldp \a, \b, [\base, #\at]
    ldr \c, [\base, #\at+16]
.endm
.macro STOREV a, b, c, base, at=0
    stp \a, \b, [\base, #\at]
    str \c, [\base, #\at+16]
.endm
.macro SUB n=0
    stp x29, x30, [sp, #-(16+\n)]!
    mov x29, sp
.endm
.macro RETSUB n=0
    ldp x29, x30, [sp], #(16+\n)
    ret
.endm
; s0 from the hook's own random
.macro OWNFLOAT
    add x0, x19, #EN_RNG
    bl _lr_float
.endm

; border.s has the bounds of this level's border: {min x, min z, max x, max z}. Without it nothing is outside
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
    .globl _bd_bounds
    .weak_definition _bd_bounds
_bd_bounds:
    mov x0, #0
    ret
.text

; ================================================================ setup
.macro LOOK fn, name, at
    CSTR x0, "minecraft:\name"
    bl \fn
    str w0, [x19, #\at]
.endm
.macro KINDOF name, c
    CSTR x0, "minecraft:\name"
    bl _ent_find
    cmp w0, #KINDS
    b.hs 1f
    mov w9, #\c
    strb w9, [x20, w0, uxtw]
1:
.endm
.macro PARTICLE name, at
    CSTR x0, "minecraft:particle_type"
    CSTR x1, "minecraft:\name"
    bl _reg_find
    tbnz w0, #31, 1f
    bl _pt_type
1:  str w0, [x19, #\at]
.endm

FN _fish_init
    ADR x9, Lf
    ldr w10, [x9]
    cbz w10, 1f
    ret
1:  mov w10, #1
    str w10, [x9]
    ENTER
    bl _xpl_init                    ; _xpl_ray counts on it
    ADR x19, Lf
    ADR x20, Lkinds
    LOOK _ent_find, "fishing_bobber", F_TYPE
    LOOK _ent_find, "breeze", F_BREEZE
    LOOK _item_find, "fishing_rod", F_ROD
    LOOK _blk_find, "lily_pad", F_LILY
    LOOK _blk_find, "water", F_WATER
    LOOK _snd_find, "entity.fishing_bobber.throw", F_SCAST
    LOOK _snd_find, "entity.fishing_bobber.retrieve", F_SREEL
    LOOK _snd_find, "entity.fishing_bobber.splash", F_SSPLASH
    LOOK _snd_find, "entity.breeze.deflect", F_SBREEZE
    LOOK _snd_find, "entity.item.break", F_SBREAK
    PARTICLE "bubble", F_PBUBBLE
    PARTICLE "fishing", F_PFISH
    PARTICLE "splash", F_PSPLASH
    mov w0, #1
    CSTR x1, "minecraft:fishes"
    bl _tag_find
    str w0, [x19, #F_FISHES]
    KINDOF "player", C_PLAYER
    KINDOF "armor_stand", C_STAND
    KINDOF "item", C_ITEM
    KINDOF "tnt", C_TNT
    CSTR x0, "enchantment/lure"
    CSTR x1, "effects|minecraft:fishing_time_reduction|0|effect|value|base"
    CSTR x2, "effects|minecraft:fishing_time_reduction|0|effect|value|per_level_above_first"
    add x3, x19, #F_VLURE
    bl Lvalue
    CSTR x0, "enchantment/luck_of_the_sea"
    CSTR x1, "effects|minecraft:fishing_luck_bonus|0|effect|value|base"
    CSTR x2, "effects|minecraft:fishing_luck_bonus|0|effect|value|per_level_above_first"
    add x3, x19, #F_VLUCK
    bl Lvalue
    ldr w0, [x19, #F_TYPE]
    tbnz w0, #31, 9f
    ADR x1, _fish_tick
    ADR x2, Lunhurt
    mov x3, #0
    bl _ent_register
9:  LEAVE

; nothing hurts a hook
Lunhurt:
    mov w0, #0
    ret

; Lvalue(cstr file, cstr path of base, cstr path of the step, f32 out[2]): 0 where it is missing. As combat.s's
Lvalue:
    ENTER 128
    mov x20, x2
    mov x21, x3
    str xzr, [x21]
    mov x22, x1
    mov x1, sp
    bl _json_file
    cbz x0, 9f
    mov x19, x0
1:  mov x0, x19
    ldr x1, [sp]
    mov x2, x22
    add x3, sp, #16
    bl _json_find
    cmp w0, #1
    b.ne 2f
    ldr w9, [sp, #16+JV_TYPE]
    cmp w9, #'n'
    b.ne 2f
    ldp x1, x2, [sp, #16+JV_PTR]
    cmp x2, #30
    b.hi 2f
    add x0, sp, #80
    strb wzr, [x0, x2]
    bl _memcpy
    add x0, sp, #80
    mov x1, #0
    bl _strtod
    fcvt s0, d0
    str s0, [x21]
2:  add x21, x21, #4
    cbz x20, 9f
    mov x22, x20
    mov x20, #0
    b 1b
9:  LEAVE

; ================================================================ whose hook

; _fish_born(EN*). Leaf
FN _fish_born
    ldr w1, [x0, #EN_OWNER]
    ldr w2, [x0, #EN_ID]
; {w1 player, w2 hook} goes into their old place, else a free one, else that of the hook with the lowest id
    ADR x9, Lhooks
    mov w10, #HOOKS
    mov x11, x9
    mov w12, #0x7fffffff
1:  ldp w13, w14, [x9]
    cbz w14, 2f
    cmp w13, w1
    b.eq 2f
    cmp w14, w12
    csel x11, x9, x11, lo
    csel w12, w14, w12, lo
    add x9, x9, #8
    subs w10, w10, #1
    b.ne 1b
    mov x9, x11
2:  stp w1, w2, [x9]
    ret

; _fish_of(w0 player) -> x0 EN* or 0
FN _fish_of
    ADR x9, Lhooks
    mov w10, #HOOKS
1:  ldp w11, w12, [x9], #8
    cbz w12, 8f
    cmp w11, w0
    b.eq 2f
    subs w10, w10, #1
    b.ne 1b
8:  mov x0, #0
    ret
2:  SUB 16
    str w0, [sp, #16]
    mov w0, w12
    bl _ent_by_id
    cbz x0, 3f
    FID 9, F_TYPE
    ldr w10, [x0, #EN_TYPE]
    cmp w9, w10
    ldr w11, [x0, #EN_OWNER]
    ldr w12, [sp, #16]
    ccmp w11, w12, #0, eq
    csel x0, x0, xzr, eq
3:  RETSUB 16

; Lself() -> w0 entity id of the player whose PL and IV _ent_g has: the local one, in a guest's turn that guest. Leaf, x9
Lself:
    ADR x9, _srv_who
    ldr w0, [x9]
    cbnz w0, 1f
    ADR x9, _xpl_player_id
    ldr w0, [x9]
1:  ret

; Lcan_fish(x1 feet of who fishes) -> flags: ls within 32 blocks of x19. hf fishing_owner. Leaf, d0-d6
Lcan_fish:
    LOADV d0, d1, d2, x19, EN_POS
    LOADV d3, d4, d5, x1
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    LITD d1, Lk1024
    fcmp d0, d1
    ret

; Lis_rod(x0 SK*) -> w0 1. Leaf, x9, x10
Lis_rod:
    ldp w10, w0, [x0]
    FID 9, F_ROD
    cmp w0, #0
    ccmp w9, w10, #0, gt
    cset w0, eq
    ret

; Lowner(x19) -> w0 1 while who fishes is alive, near, no spectator and holds a rod in either hand
Lowner:
    SUB 16
    bl Lself
    ldr w10, [x19, #EN_OWNER]
    cmp w0, w10
    b.ne 2f
    ADR x11, _ent_g
    ldp x1, x9, [x11, #G_PLAYER]
    cbz x1, 8f
    cbz x9, 8f
    ldr s0, [x9, #VT_HEALTH]
    fcmp s0, #0.0
    b.le 8f
    ldr w9, [x1, #PL_MODE]
    cmp w9, #GM_SPECTATOR
    b.eq 8f
    ldr x12, [x11, #G_INV]
    ldr w9, [x12, #IV_SELECTED]
    add x9, x12, x9, lsl #5
    add x12, x12, #SLOT_OFFHAND*SK_SIZE
    b 3f
2:  mov w0, w10
    bl _ent_by_id
    cbz x0, 8f
    ldr s0, [x0, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 8f
    add x1, x0, #EN_POS
    add x9, x0, #EN_EQUIP
    add x12, x9, #SK_SIZE
3:  str x12, [sp, #16]
    str x9, [sp, #24]
    bl Lcan_fish
    b.hi 8f
    ldr x0, [sp, #24]
    bl Lis_rod
    cbnz w0, 9f
    ldr x0, [sp, #16]
    bl Lis_rod
    b 9f
8:  mov w0, #0
9:  RETSUB 16

; ================================================================ the tick

; Lwet(x20 LVL*, w21-w23 cell) -> d8 how high the water stands in it, w24 1 = there is some. hf water_height
Lwet:
    SUB
    mov x0, x20
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _ent_fluid_at
    movi d8, #0
    mov w24, #0
    cmp w0, #1
    b.ne 1f
    fcvt d8, s0
    fcmp d8, #0.0
    cset w24, gt
1:  RETSUB

; the cell x19 is in -> w21-w23. Leaf
Lcell:
    LOADV d0, d1, d2, x19, EN_POS
    fcvtms w21, d0
    fcvtms w22, d1
    fcvtms w23, d2
    ret

; x19 falls into the water: slower, and it floats from now on
Lplop:
    LITD d3, Lkp3
    LITD d4, Lkp2
    LOADV d0, d1, d2, x19, EN_VEL
    fmul d0, d0, d3
    fmul d1, d1, d4
    fmul d2, d2, d3
    STOREV d0, d1, d2, x19, EN_VEL
    mov w9, #FS_BOBBING
    str w9, [x19, #FH_STATE]
    ret

; The water lifts x19 or lets it sink. w22 cell, d8 height of the water
Lfloat:
    SUB
    LOADV d0, d1, d2, x19, EN_VEL
    ldr d3, [x19, #EN_POS+8]
    fadd d3, d3, d1
    scvtf d4, w22
    fsub d3, d3, d4
    fsub d9, d3, d8                 ; force
    fabs d4, d9
    LITD d5, Lkp01
    fcmp d4, d5
    b.pl 1f
    LITD d5, Lkp1
    fneg d6, d5
    fmov x9, d9
    cmp x9, #0                      ; f64::signum: the sign bit also of a zero
    fcsel d5, d6, d5, lt
    fadd d9, d9, d5
1:  OWNFLOAT
    fcvt d3, s0
    LOADV d0, d1, d2, x19, EN_VEL
    LITD d4, Lkp9
    LITD d5, Lkp2
    fmul d0, d0, d4
    fmul d3, d9, d3
    fmul d3, d3, d5
    fsub d1, d1, d3
    fmul d2, d2, d4
    STOREV d0, d1, d2, x19, EN_VEL
    RETSUB

; Lfall(x19, w24 1 = in the water): gravity, the way it can go, what is left of the speed. FishingHook.tick's end
Lfall:
    SUB 48
    ldr w9, [x19, #EN_FLAGS]
    and w9, w9, #EF2_GROUND
    orr w9, w9, w24
    cbnz w9, 1f
    ldr d0, [x19, #EN_VEL+8]
    LITD d1, Lkgrav
    fsub d0, d0, d1
    str d0, [x19, #EN_VEL+8]
1:  LOADV d0, d1, d2, x19, EN_VEL
    STOREV d0, d1, d2, sp, 16
    stp xzr, xzr, [sp, #40]
    str xzr, [sp, #56]
    mov x0, x19
    add x1, sp, #16
    add x2, sp, #40
    bl _ent_collide
    LOADV d0, d1, d2, sp, 16        ; wanted
    LOADV d3, d4, d5, sp, 40        ; moved
    LITD d6, Lkem7
    fabd d7, d3, d0
    fcmp d7, d6
    cset w10, gt
    fabd d7, d5, d2
    fcmp d7, d6
    csinc w10, w10, wzr, le         ; w10: a wall
    fcmp d1, #0.0
    cset w11, mi
    fcmp d4, d1
    csel w11, w11, wzr, gt          ; w11: the ground
    ldr w9, [x19, #EN_FLAGS]
    bfi w9, w11, #1, #1             ; EF2_GROUND
    str w9, [x19, #EN_FLAGS]
    LOADV d0, d1, d2, x19, EN_POS
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    STOREV d0, d1, d2, x19, EN_POS
    LOADV d0, d1, d2, x19, EN_VEL
    ldr w9, [x19, #FH_STATE]
    orr w10, w10, w11
    cmp w9, #FS_FLYING
    ccmp w10, #0, #4, eq
    b.eq 2f
    movi d0, #0
    movi d1, #0
    movi d2, #0
2:  LITD d3, Lkp92
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    STOREV d0, d1, d2, x19, EN_VEL
    RETSUB 48

; Lrebound(x19, x1 where it hit): FishingHook.onHitBlock: its direction, as long as the square of the way there. Leaf
Lrebound:
    LOADV d0, d1, d2, x19, EN_VEL
    fmul d3, d0, d0
    fmul d4, d1, d1
    fmul d5, d2, d2
    fadd d3, d3, d4
    fadd d3, d3, d5
    fsqrt d3, d3
    LITD d4, Lknorm
    fcmp d3, d4
    b.pl 1f
    STOREV xzr, xzr, xzr, x19, EN_VEL
    ret
1:  fdiv d0, d0, d3
    fdiv d1, d1, d3
    fdiv d2, d2, d3
    LOADV d3, d4, d5, x1
    LOADV d16, d17, d18, x19, EN_POS
    fsub d3, d3, d16
    fsub d4, d4, d17
    fsub d5, d5, d18
    fmul d3, d3, d3
    fmul d4, d4, d4
    fmul d5, d5, d5
    fadd d3, d3, d4
    fadd d3, d3, d5
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    STOREV d0, d1, d2, x19, EN_VEL
    ret

; Ltrace(x19, x20, x0 RH*, x1 f64 end[3]) -> w0 1 a block is in the way, w1 1 the border is (then w0 is 0). end = how far it
; comes. hf hook_block_hit, hp border_stop
Ltrace:
    SUB 64
    stp x0, x1, [sp, #16]
    LOADV d0, d1, d2, x19, EN_POS
    LOADV d3, d4, d5, x19, EN_VEL
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    add x2, sp, #40
    STOREV d0, d1, d2, x2
    mov x3, x0
    mov x0, x20
    add x1, x19, #EN_POS
    bl _xpl_ray
    str w0, [sp, #32]
    ldp x9, x10, [sp, #16]
    LOADV d0, d1, d2, x9, RH_LOC
    STOREV d0, d1, d2, x10
    mov w1, #0
    ADR x9, _ent_g                  ; the border that is known is that of the level the player is in
    ldr x9, [x9, #G_PLEVEL]
    cmp x9, x20
    b.ne 9f
    bl _bd_bounds
    mov w1, #0
    cbz x0, 9f
    ldp d3, d4, [x0]                ; min x, min z
    ldp d5, d6, [x0, #16]           ; max x, max z
    ldr d0, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS+16]
    bl Lwithin
    cbz w0, 9f
    ldr x10, [sp, #24]
    ldr d0, [x10]
    ldr d1, [x10, #16]
    bl Lwithin
    cbnz w0, 8f
    LITD d2, Lkedge
    fsub d5, d5, d2
    fsub d6, d6, d2
    fminnm d2, d0, d5
    fcmp d0, d3
    fcsel d0, d3, d2, mi
    fminnm d2, d1, d6
    fcmp d1, d4
    fcsel d1, d4, d2, mi
    str d0, [x10]
    str d1, [x10, #16]
    mov w0, #0
    mov w1, #1
    RETSUB 64
8:  mov w1, #0
9:  ldr w0, [sp, #32]
    RETSUB 64
; Lwithin(d0 x, d1 z, d3-d6 bounds) -> w0 1: the far edges are outside
Lwithin:
    fcmp d0, d3
    cset w0, ge
    fcmp d0, d5
    csel w0, w0, wzr, mi
    fcmp d1, d4
    csel w0, w0, wzr, ge
    fcmp d1, d6
    csel w0, w0, wzr, mi
    ret

.set FT_RH, 0
.set FT_END, RH_SIZE
.set FT_SIZE, RH_SIZE+32

; _fish_tick(EN*): hf tick_fishing_extracted
FN _fish_tick
    ENTER FT_SIZE
    mov x19, x0
    ldr x20, [x19, #EN_LEVEL]
    bl Lowner
    cbz w0, Lgone
    mov x0, x19
    bl _ent_prev
    ldr w9, [x19, #EN_FLAGS]
    ldr w10, [x19, #FH_LIFE]
    add w10, w10, #1
    tst w9, #EF2_GROUND
    csel w10, w10, wzr, ne
    str w10, [x19, #FH_LIFE]
    cmp w10, #1200
    b.ge Lgone
    bl Lcell
    bl Lwet
    ldr w9, [x19, #FH_STATE]
    cmp w9, #FS_BOBBING
    b.eq Lt_bobbing
    b.hi Lt_holding
    ; flying
    cbz w24, 1f
    bl Lplop
    LEAVE
1:  add x0, sp, #FT_RH
    add x1, sp, #FT_END
    bl Ltrace
    mov w25, w0                     ; a block
    mov w26, w1                     ; the border
    add x0, sp, #FT_END
    bl Lsearch
    cbz x0, 3f
    mov x27, x0
    cmp x0, #1
    b.eq 2f
    ldr w9, [x0, #EN_TYPE]
    FID 10, F_BREEZE
    cmp w9, w10
    b.ne 2f
    ldr w9, [x0, #EN_ID]            ; a breeze turns it back, once
    add w9, w9, #1
    ldr w10, [x19, #FH_DEFL]
    cmp w9, w10
    b.eq Lt_move
    str w9, [x19, #FH_DEFL]
    fmov d3, #-0.5
    LOADV d0, d1, d2, x19, EN_VEL
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    STOREV d0, d1, d2, x19, EN_VEL
    LOADV d0, d1, d2, x27, EN_POS
    fmov s3, #1.0
    fmov s4, #1.0
    FID 1, F_SBREEZE
    mov x0, x20
    bl Lsound
    b Lt_move
2:  mov x0, x27                     ; caught
    bl Lid
    add w0, w0, #1
    str w0, [x19, #FH_HOOKED]
    mov w9, #FS_HOOKED
    str w9, [x19, #FH_STATE]
    STOREV xzr, xzr, xzr, x19, EN_VEL
    LOADV d0, d1, d2, x19, EN_POS
    bl Llanded
    LEAVE
3:  cbz w25, 4f
    ADR x9, _proj_hooks             ; targets, bells and what else feels a projectile
    ldr x9, [x9]
    cbz x9, 31f
    ldr x10, [x9, #PH_BLOCKHIT]
    cbz x10, 31f
    ldr x0, [x9, #PH_CTX]
    mov x1, x19
    add x2, sp, #FT_RH
    blr x10
31: LOADV d0, d1, d2, sp, FT_RH+RH_LOC
    bl Llanded
    add x1, sp, #FT_RH+RH_LOC
    bl Lrebound
    b Lt_move
4:  cbz w26, Lt_move
    OWNFLOAT                        ; hp Turn::Reverse: the yaw, which nobody sees, and back at a tenth
    LITD d3, Lkp1
    LOADV d0, d1, d2, x19, EN_VEL
    fnmul d0, d0, d3
    fnmul d1, d1, d3
    fnmul d2, d2, d3
    STOREV d0, d1, d2, x19, EN_VEL
    b Lt_move

Lt_holding:                         ; FishingHook.tick: at 0.8 of the height of what it holds
    ldr w0, [x19, #FH_HOOKED]
    sub w0, w0, #1
    bl Lheld
    cbz x0, 1f
    add x1, sp, #0
    bl Lseat
    LOADV d0, d1, d2, sp
    STOREV d0, d1, d2, x19, EN_POS
    LEAVE
1:  str wzr, [x19, #FH_HOOKED]
    str wzr, [x19, #FH_STATE]       ; FS_FLYING
    LEAVE

Lt_bobbing:
    bl Lfloat
    ldr w9, [x19, #FH_NIBBLE]
    ldr w10, [x19, #FH_WAIT]
    cmp w9, #0
    ccmp w10, #0, #0, le
    mov w0, #1
    b.le 1f
    ldr w9, [x19, #FH_OUT]
    ldr w0, [x19, #FH_OPEN]
    cbz w0, 1f
    mov w0, #0
    cmp w9, #10
    b.ge 1f
    bl Lopen_water
1:  str w0, [x19, #FH_OPEN]
    ldr w9, [x19, #FH_OUT]
    cbz w24, 3f
    subs w9, w9, #1
    csel w9, w9, wzr, gt
    str w9, [x19, #FH_OUT]
    ldr w9, [x19, #FH_NIBBLE]
    cmp w9, #0
    b.le 2f
    mov x0, sp                      ; the fish pulls
    bl Lsync
    mov x0, sp
    bl _lr_float
    fcvt d8, s0
    mov x0, sp
    bl _lr_float
    fcvt d1, s0
    LITD d2, Lkp1
    fnmul d0, d2, d8
    fmul d0, d0, d1
    ldr d1, [x19, #EN_VEL+8]
    fadd d1, d1, d0
    str d1, [x19, #EN_VEL+8]
2:  bl Lcatching
    b Lt_move
3:  add w9, w9, #1
    mov w10, #10
    cmp w9, w10
    csel w9, w9, w10, lt
    str w9, [x19, #FH_OUT]
Lt_move:
    bl Lfall
    LEAVE
Lgone:
    mov x0, x19
    bl _ent_remove
    LEAVE

; Lsound(x0 LVL*, w1 sound, d0-d2, s3 volume, s4 pitch)
Lsound:
    tbnz w1, #31, 1f
    b _lvl_sound
1:  ret

; projectile_land of x19 at d0-d2
Llanded:
    SUB
    bl Lself
    ldr w9, [x19, #EN_OWNER]
    mov x3, #1
    cmp w0, w9
    b.eq 1f
    str d0, [sp, #-32]!
    stp d1, d2, [sp, #8]
    mov w0, w9
    bl _ent_by_id
    mov x3, x0
    ldp d1, d2, [sp, #8]
    ldr d0, [sp], #32
1:  mov x0, x20
    mov w1, #GE_projectile_land
    mov x2, x19
    mov w4, #-1
    bl _ge_post
    RETSUB

; ================================================================ what it hits. A target is an EN*, or 1 for the local player

; Lplayer() -> x0 XP* of the local player, or 0
Lplayer:
    ADR x9, _xpl_cb
    ldr x0, [x9]
    cbz x0, 1f
    ldr x0, [x0, #XC_PLAYER]
1:  ret

; Lid(x0 target) -> w0 its id
Lid:
    cmp x0, #1
    b.eq Lself
    ldr w0, [x0, #EN_ID]
    ret

; Lbox(x0 target, x1 out[6])
Lbox:
    cmp x0, #1
    b.eq 1f
    b _ent_box
1:  SUB 16
    str x1, [sp, #16]
    bl Lplayer
    ldr x2, [sp, #16]
    ldp s0, s1, [x0, #XP_WIDTH]
    mov x1, x0                      ; XP_POS
    bl _xpl_box
    RETSUB 16

; Lthere() -> w0 1 when the local player can be caught: in this level, alive, no spectator, and not the one who fishes
Lthere:
    SUB
    bl Lself
    ldr w9, [x19, #EN_OWNER]
    cmp w0, w9
    b.eq 8f
    ADR x9, _ent_g
    ldr x10, [x9, #G_PLEVEL]
    cmp x10, x20
    b.ne 8f
    bl Lplayer
    cbz x0, 8f
    ldr w9, [x0, #XP_FLAGS]
    tbnz w9, #0, 8f
    ldr x9, [x0, #XP_VT]
    cbz x9, 8f
    ldr s0, [x9, #VT_HEALTH]
    fcmp s0, #0.0
    cset w0, gt
    RETSUB
8:  mov w0, #0
    RETSUB

; Lclass(x0 EN*) -> w0 C_*, or 0 for what no hook catches. Leaf, x9-x12
Lclass:
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 8f
    ldr w10, [x0, #EN_TYPE]
    cmp w10, #KINDS
    b.hs 8f
    ADR x9, Lkinds
    ldrb w11, [x9, w10, uxtw]
    cbnz w11, 2f
    ADR x9, _veh_kind
    ldr w12, [x9, w10, uxtw #2]
    ands w12, w12, #255             ; VK_CLASS
    b.eq 1f
    add w0, w12, #(C_BOAT-1)
    ret
1:  ldr s0, [x0, #EN_MAXHP]         ; everything else that lives is a mob
    fcmp s0, #0.0
    b.le 8f
    mov w11, #C_MOB
2:  cmp w11, #C_ITEM
    b.hs 7f
    ldr s0, [x0, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 8f
    cmp w11, #C_STAND
    b.ne 7f
    ldr w9, [x0, #STAND_BITS]
    tbnz w9, #0, 8f
7:  mov w0, w11
    ret
8:  mov w0, #0
    ret

; Lroot(w0 id) -> w0 the lowest vehicle under it, itself when it rides nothing. hf hook_root_vehicle
Lroot:
    SUB 16
    mov w9, #64                     ; only against a broken ring
    stp w0, w9, [sp, #16]
1:  bl _veh_of
    cbz w0, 2f
    ldr w9, [sp, #20]
    subs w9, w9, #1
    stp w0, w9, [sp, #16]
    b.ne 1b
2:  ldr w0, [sp, #16]
    RETSUB 16

; Lentry(x0 start[3], x1 end[3], x2 box[6]) -> w0 1, d0 how far along it comes in, 0..1. A start inside the box does not
; count. hf segment_entry. Leaf, d0-d7
Lentry:
    LOADV d0, d1, d2, x0
    LOADV d3, d4, d5, x2
    fcmp d0, d3
    cset w9, ge
    fcmp d1, d4
    csel w9, w9, wzr, ge
    fcmp d2, d5
    csel w9, w9, wzr, ge
    LOADV d3, d4, d5, x2, 24
    fcmp d0, d3
    csel w9, w9, wzr, mi
    fcmp d1, d4
    csel w9, w9, wzr, mi
    fcmp d2, d5
    csel w9, w9, wzr, mi
    cbnz w9, 8f
    movi d0, #0                     ; entry
    fmov d1, #1.0                   ; exit
    mov w9, #3
1:  ldr d2, [x0], #8                ; start
    ldr d3, [x1], #8
    ldr d5, [x2, #24]               ; max
    ldr d4, [x2], #8                ; min
    fsub d3, d3, d2                 ; the way
    fcmp d3, #0.0
    b.ne 2f
    fcmp d2, d4
    b.mi 8f
    fcmp d2, d5
    b.gt 8f
    b 3f
2:  fsub d4, d4, d2
    fdiv d4, d4, d3
    fsub d5, d5, d2
    fdiv d5, d5, d3
    fminnm d6, d4, d5
    fmaxnm d7, d4, d5
    fmaxnm d0, d0, d6
    fminnm d1, d1, d7
    fcmp d0, d1
    b.gt 8f
3:  subs w9, w9, #1
    b.ne 1b
    mov w0, #1
    ret
8:  mov w0, #0
    ret

; x1 box: d6 bigger on every side. Leaf
Lgrow:
    ldp d0, d1, [x1]
    ldp d2, d3, [x1, #16]
    ldp d4, d5, [x1, #32]
    fsub d0, d0, d6
    fsub d1, d1, d6
    fsub d2, d2, d6
    fadd d3, d3, d6
    fadd d4, d4, d6
    fadd d5, d5, d6
    stp d0, d1, [x1]
    stp d2, d3, [x1, #16]
    stp d4, d5, [x1, #32]
    ret

; x1 box: also what it covers on a way of x2 v[3]. Aabb.expandTowards. Leaf
Lstretch:
    mov w9, #3
1:  ldr d2, [x2], #8
    ldr d0, [x1]
    ldr d1, [x1, #24]
    fadd d3, d0, d2
    fadd d4, d1, d2
    fcmp d2, #0.0
    fcsel d0, d3, d0, mi
    fcsel d1, d4, d1, gt
    str d1, [x1, #24]
    str d0, [x1], #8
    subs w9, w9, #1
    b.ne 1b
    ret

; Lmeet(x0, x1 boxes) -> w0 1 when they overlap by more than nothing. Leaf
Lmeet:
    mov w9, #3
1:  ldr d0, [x0]
    ldr d1, [x0, #24]
    ldr d2, [x1]
    ldr d3, [x1, #24]
    fcmp d0, d3
    b.pl 2f
    fcmp d1, d2
    b.le 2f
    add x0, x0, #8
    add x1, x1, #8
    subs w9, w9, #1
    b.ne 1b
    mov w0, #1
    ret
2:  mov w0, #0
    ret

.set LS_BOX, 0
.set LS_AREA, 48
.set LS_LIST, 96
.set LS_CAP, 256
; Lsearch(x19, x20, x0 f64 end[3]) -> x0 the first thing on the way from where it is to there, or 0. Projectile
; .checkLeftOwner and canHitEntity: until its box, stretched by its motion and a block bigger, is clear of who fishes and of
; everything on the same vehicle, none of these is hit; a dropped item always is
Lsearch:
    ENTER (LS_LIST + LS_CAP*8)
    mov x23, x0
    ldr w0, [x19, #EN_OWNER]
    bl Lroot
    mov w27, w0
    ldr w9, [x19, #FH_LEFT]
    cbnz w9, 5f
    mov x0, x19                     ; still at home?
    add x1, sp, #LS_AREA
    bl _ent_box
    add x1, sp, #LS_AREA
    add x2, x19, #EN_VEL
    bl Lstretch
    fmov d6, #1.0
    add x1, sp, #LS_AREA
    bl Lgrow
    ADR x9, _ent_g                  ; the local player: who fishes, or somebody on their vehicle
    ldr x9, [x9, #G_PLEVEL]
    cmp x9, x20
    b.ne 2f
    bl Lplayer
    cbz x0, 2f
    bl Lself
    ldr w9, [x19, #EN_OWNER]
    cmp w0, w9
    b.eq 1f
    bl Lroot
    cmp w0, w27
    b.ne 2f
    bl Lthere
    cbz w0, 2f
1:  mov x0, #1
    add x1, sp, #LS_BOX
    bl Lbox
    add x0, sp, #LS_BOX
    add x1, sp, #LS_AREA
    bl Lmeet
    cbnz w0, 5f
2:  mov x0, x20
    add x1, sp, #LS_AREA
    add x2, sp, #LS_LIST
    mov w3, #LS_CAP
    bl _ent_in_box
    mov w24, w0
    add x25, sp, #LS_LIST
3:  cbz w24, 4f
    sub w24, w24, #1
    ldr x26, [x25], #8
    mov x0, x26
    bl Lclass
    cbz w0, 3b
    cmp w0, #C_ITEM
    b.eq 3b
    ldr w0, [x26, #EN_ID]
    bl Lroot
    cmp w0, w27
    b.ne 3b
    b 5f
4:  mov w9, #1
    str w9, [x19, #FH_LEFT]
5:  ; hf entity_hit_margin: from 0 in the second tick to 0.3 in the eighth
    ldr w9, [x19, #EN_AGE]
    subs w9, w9, #2
    csel w9, w9, wzr, gt
    mov w10, #6
    cmp w9, w10
    csel w9, w9, w10, lt
    scvtf d8, w9
    LITD d0, Lk20
    fdiv d8, d8, d0
    LOADV d0, d1, d2, x19, EN_POS   ; the box around the way, a little bigger than need be
    LOADV d3, d4, d5, x23
    fminnm d16, d0, d3
    fminnm d17, d1, d4
    fminnm d18, d2, d5
    fmaxnm d19, d0, d3
    fmaxnm d20, d1, d4
    fmaxnm d21, d2, d5
    stp d16, d17, [sp, #LS_AREA]
    stp d18, d19, [sp, #LS_AREA+16]
    stp d20, d21, [sp, #LS_AREA+32]
    LITD d6, Lkp01
    fadd d6, d6, d8
    add x1, sp, #LS_AREA
    bl Lgrow
    mov x28, #0                     ; best, w22 its C_*, d9 how far
    mov w22, #0
    movi d9, #0
    mov x0, x20
    add x1, sp, #LS_AREA
    add x2, sp, #LS_LIST
    mov w3, #LS_CAP
    bl _ent_in_box
    mov w24, w0
    add x25, sp, #LS_LIST
    bl Lthere
    cbz w0, 6f
    mov x26, #1
    mov w21, #C_PLAYER
    bl Lself
    b 7f
6:  cbz w24, 9f
    sub w24, w24, #1
    ldr x26, [x25], #8
    mov x0, x26
    bl Lclass
    cbz w0, 6b
    mov w21, w0
    cmp w0, #C_ITEM
    b.eq 8f
    ldr w0, [x26, #EN_ID]
    ldr w9, [x19, #EN_OWNER]        ; who fishes never catches themselves
    cmp w0, w9
    b.eq 6b
7:  ldr w9, [x19, #FH_LEFT]
    cbnz w9, 8f
    bl Lroot
    cmp w0, w27
    b.eq 6b
8:  mov x0, x26
    add x1, sp, #LS_BOX
    bl Lbox
    fmov d6, d8
    add x1, sp, #LS_BOX
    bl Lgrow
    add x0, x19, #EN_POS
    mov x1, x23
    add x2, sp, #LS_BOX
    bl Lentry
    cbz w0, 6b
    cbz x28, 81f
    fcmp d0, d9
    b.gt 6b
    b.mi 81f
    cmp w21, w22
    b.hs 6b
81: fmov d9, d0
    mov w22, w21
    mov x28, x26
    b 6b
9:  mov x0, x28
    LEAVE

; Lheld(w0 id, x20 the hook's level) -> x0 target or 0: is what it holds still there?
Lheld:
    SUB 16
    str w0, [sp, #16]
    bl Lself
    ldr w9, [sp, #16]
    cmp w0, w9
    b.ne 1f
    bl Lthere
    and x0, x0, #1
    RETSUB 16
1:  mov w0, w9
    bl _ent_by_id
    cbz x0, 9f
    ldr x9, [x0, #EN_LEVEL]
    cmp x9, x20
    b.ne 8f
    str x0, [sp, #16]
    bl Lclass
    ldr x9, [sp, #16]
    cmp w0, #0
    csel x0, x9, xzr, ne
9:  RETSUB 16
8:  mov x0, #0
    RETSUB 16

; Lseat(x0 target, x1 f64 out[3]): where the hook sits in it. hf updateHookedEntity
Lseat:
    SUB 64
    str x1, [sp, #16]
    cmp x0, #1
    b.eq 2f
    ldr w9, [x0, #EN_TYPE]
    cmp w9, #KINDS
    b.hs 1f
    ADR x10, Lkinds
    ldrb w9, [x10, w9, uxtw]
    cmp w9, #C_PLAYER
    b.eq 2f
1:  LOADV d0, d1, d2, x0, EN_POS     ; w9: its C_* or a type past the table, which is no stand
    ldr s3, [x0, #EN_HEIGHT]
    fcvt d3, s3
    cmp w9, #C_STAND                ; of a stand the height of its box, which is rounded
    b.ne 3f
    fadd d4, d1, d3
    fsub d3, d4, d1
    b 3f
2:  add x1, sp, #32                 ; a player: the middle of their box
    bl Lbox
    ldp d0, d1, [sp, #32]
    ldp d2, d4, [sp, #48]
    ldr d3, [sp, #64]
    fsub d3, d3, d1
    ldr d5, [sp, #72]
    fmov d6, #0.5
    fadd d0, d0, d4
    fmul d0, d0, d6
    fadd d2, d2, d5
    fmul d2, d2, d6
3:  LITD d4, Lkp8
    fmul d3, d3, d4
    fadd d1, d1, d3
    ldr x1, [sp, #16]
    STOREV d0, d1, d2, x1
    RETSUB 64

; ================================================================ open water. hf calculate_open_water

; Lopen_water(x20, w21-w23 the hook's cell) -> w0 1: two layers of water at least, 5 by 5, with nothing in it and nothing but
; air and lily pads above
Lopen_water:
    ENTER
    mov w25, #2                     ; the layer below: 0 above the water, 1 water, 2 neither
    mov w26, #-1                    ; dy
1:  mov w27, #-1                    ; this layer, not known yet
    mov w28, #0
2:  mov w9, #5
    udiv w10, w28, w9
    msub w11, w10, w9, w28
    add w1, w21, w10
    sub w1, w1, #2
    add w2, w22, w26
    add w3, w23, w11
    sub w3, w3, #2
    mov x0, x20
    bl _lvl_get
    ADR x9, _ent_g
    ldr x9, [x9, #G_STATES]
    mov w10, #ST_SIZE
    umaddl x9, w0, w10, x9
    ldr w10, [x9, #ST_FLAGS]
    mov w12, #0
    tst w10, #SF_AIR
    b.ne 3f
    ldrh w11, [x9, #ST_BLOCK]
    FID 13, F_LILY
    cmp w11, w13
    b.eq 3f
    mov w12, #2
    ldrb w11, [x9, #ST_FLUID]
    ldrb w13, [x9, #ST_FLEVEL]
    cmp w11, #1
    ccmp w13, #8, #0, eq            ; full, not falling
    b.ne 3f
    mov w11, #SF_FULLCOLL|SF_LEGACYSOLID
    tst w10, w11
    csinc w12, w12, wzr, ne
3:  cmp w12, #2
    b.eq 8f
    tbnz w27, #31, 4f
    cmp w12, w27
    b.ne 8f
4:  mov w27, w12
    add w28, w28, #1
    cmp w28, #25
    b.lo 2b
    cbnz w27, 5f                    ; air must have water below it, or air
    cmp w25, #2
    b.eq 8f
    b 6f
5:  cbz w25, 8f                     ; water over air
6:  mov w25, w27
    add w26, w26, #1
    cmp w26, #2
    b.le 1b
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; ================================================================ the fish. hf catching_fish

; Lsync(x0 LR*, x19): FishingHook.syncronizedRandom: its UUID's lower half and the time
Lsync:
    ldr x1, [x19, #EN_UUID+8]
    ldr x9, [x19, #EN_LEVEL]
    ldr x9, [x9, #LVL_TIME]
    eor x1, x1, x9
    b _lr_seed

; Lplunge(x19): a fish bites: -0.4F * Mth.nextFloat(syncronizedRandom, 0.6F, 1.0F) downwards
Lplunge:
    SUB 32
    add x0, sp, #16
    bl Lsync
    add x0, sp, #16
    bl _lr_float
    LITS s1, FB_0_6
    fmov s2, #1.0
    fsub s2, s2, s1
    fmul s0, s0, s2
    fadd s0, s0, s1
    LITS s1, FB_0_4
    fnmul s0, s0, s1
    fcvt d0, s0
    str d0, [x19, #EN_VEL+8]
    RETSUB 32

; Lspray(w0 T_*, w1 how many, d0-d2 where, s3-s5 spread, s6 speed): ServerLevel.sendParticles
Lspray:
    tbnz w0, #31, 1f
    SUB 32
    stp s3, s4, [sp, #16]
    stp s5, s6, [sp, #24]
    stp s6, s6, [sp, #32]
    add x5, sp, #16
    mov w2, w1
    mov x1, #0
    mov w3, #0
    mov w4, #0
    bl _pt_packet
    RETSUB 32
1:  ret

; Lwater(d8 x, d9 y, d10 z) -> w0 1 when the block below is water itself, not one with water in it
Lwater:
    SUB
    fmov d1, #1.0
    fsub d1, d9, d1
    fcvtms w1, d8
    fcvtms w2, d1
    fcvtms w3, d10
    mov x0, x20
    bl _lvl_get
    ADR x9, _ent_g
    ldr x9, [x9, #G_STATES]
    mov w10, #ST_SIZE
    umaddl x9, w0, w10, x9
    ldrh w9, [x9, #ST_BLOCK]
    FID 10, F_WATER
    cmp w9, w10
    cset w0, eq
    RETSUB

; Lcircle(x19, s0 degrees) -> s11 sine, s12 cosine, with the table
Lcircle:
    SUB
    LITS s1, FB_RAD
    fmul s0, s0, s1
    fcvt d13, s0
    fmov d0, d13
    bl _jm_sin
    fmov s11, s0
    fmov d0, d13
    bl _jm_cos
    fmov s12, s0
    RETSUB

; d9 = (Mth.floor(y) + 1.0F): the surface over x19
Lsurface:
    ldr d0, [x19, #EN_POS+8]
    frintm d0, d0
    fcvt s0, d0
    fmov s1, #1.0
    fadd s0, s0, s1
    fcvt d9, s0
    ret

; Lcatching(x19 floating in the water, x20, w21-w23 its cell)
Lcatching:
    ENTER
    mov w25, #1                     ; how fast the fish is
    mov x0, x20
    mov w1, w21
    add w2, w22, #1
    mov w3, w23
    bl _lvl_light
    ubfx w26, w0, #4, #4            ; the sky over it
    OWNFLOAT
    fmov s1, #0.25
    fcmp s0, s1
    b.pl 1f
    mov x0, x20
    mov w1, w21
    add w2, w22, #1
    mov w3, w23
    bl _wx_rain_at
    cmp w0, #0
    cinc w25, w25, ne
1:  OWNFLOAT
    fmov s1, #0.5
    fcmp s0, s1
    b.pl 2f
    cmp w26, #15
    cset w9, ne
    sub w25, w25, w9
2:  ldr w9, [x19, #FH_NIBBLE]
    cmp w9, #0
    b.gt Lc_biting
    ldr w9, [x19, #FH_WAIT]
    cmp w9, #0
    b.gt Lc_coming
    ldr w9, [x19, #FH_LURED]
    cmp w9, #0
    b.gt Lc_luring
    add x0, x19, #EN_RNG            ; 100 to 600 ticks less what Lure takes off; may come out below 1 and is drawn again
    mov w1, #501
    bl _lr_bound
    add w0, w0, #100
    ldr w9, [x19, #FH_LURE]
    sub w0, w0, w9
    str w0, [x19, #FH_LURED]
    LEAVE

Lc_biting:
    subs w9, w9, #1
    str w9, [x19, #FH_NIBBLE]
    b.gt 1f
    str wzr, [x19, #FH_LURED]       ; got away
    str wzr, [x19, #FH_WAIT]
    str wzr, [x19, #FH_BITING]
1:  LEAVE

Lc_coming:                          ; the wake of the fish on its way to the hook
    sub w9, w9, w25
    str w9, [x19, #FH_WAIT]
    cmp w9, #0
    b.le Lc_bite
    add x0, x19, #EN_RNG
    bl _lr_double
    fmov d8, d0
    add x0, x19, #EN_RNG
    bl _lr_double
    fsub d0, d8, d0
    LITD d1, Lkfdev
    fmul d0, d1, d0
    fcvt s0, d0
    ldr s1, [x19, #FH_ANGLE]
    fadd s0, s1, s0
    str s0, [x19, #FH_ANGLE]
    bl Lcircle
    ldr s2, [x19, #FH_WAIT]
    scvtf s2, s2
    LITS s3, FB_0_1
    fmul s2, s2, s3                 ; how far away it is
    fmul s0, s11, s2
    fmul s1, s12, s2
    fcvt d0, s0
    fcvt d1, s1
    ldr d8, [x19, #EN_POS]
    ldr d10, [x19, #EN_POS+16]
    fadd d8, d8, d0
    fadd d10, d10, d1
    bl Lsurface
    bl Lwater
    cbz w0, 9f
    OWNFLOAT
    LITS s1, FB_0_15
    fcmp s0, s1
    b.pl 1f
    fmov d0, d8
    LITD d1, Lkp1f
    fsub d1, d9, d1
    fmov d2, d10
    fmov s3, s11
    LITS s4, FB_0_1
    fmov s5, s12
    movi d6, #0
    FID 0, F_PBUBBLE
    mov w1, #1
    bl Lspray
1:  LITS s1, FB_0_04
    fmul s11, s11, s1
    fmul s12, s12, s1
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    fmov s3, s12
    LITS s4, FB_0_01
    fneg s5, s11
    fmov s6, #1.0
    FID 0, F_PFISH
    mov w1, #0
    bl Lspray
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    fneg s3, s12
    LITS s4, FB_0_01
    fmov s5, s11
    fmov s6, #1.0
    FID 0, F_PFISH
    mov w1, #0
    bl Lspray
9:  LEAVE

Lc_bite:
    OWNFLOAT
    fmov s8, s0
    OWNFLOAT
    fsub s0, s8, s0
    LITS s1, FB_0_4
    fmul s0, s0, s1
    fmov s1, #1.0
    fadd s4, s1, s0
    fmov s3, #0.25
    LOADV d0, d1, d2, x19, EN_POS
    FID 1, F_SSPLASH
    mov x0, x20
    bl Lsound
.irp p, F_PBUBBLE, F_PFISH
    LOADV d0, d1, d2, x19, EN_POS
    fmov d3, #0.5
    fadd d1, d1, d3
    fmov s3, #0.25
    movi d4, #0
    fmov s5, #0.25
    LITS s6, FB_0_2
    FID 0, \p
    mov w1, #6                      ; 1 + width * 20
    bl Lspray
.endr
    add x0, x19, #EN_RNG
    mov w1, #21
    bl _lr_bound
    add w0, w0, #20
    str w0, [x19, #FH_NIBBLE]
    mov w9, #1
    str w9, [x19, #FH_BITING]
    bl Lplunge
    LEAVE

Lc_luring:                          ; nothing yet, but splashes where a fish may be
    sub w27, w9, w25
    str w27, [x19, #FH_LURED]
    LITS s8, FB_0_15
    cmp w27, #60
    b.ge 3f
    mov w10, #60
    LITS s2, FB_0_01
    cmp w27, #40
    b.ge 1f
    mov w10, #40
    LITS s2, FB_0_02
    cmp w27, #20
    b.ge 1f
    mov w10, #20
    LITS s2, FB_0_05
1:  sub w10, w10, w27
    scvtf s1, w10
    fmul s1, s1, s2
    fadd s8, s8, s1
3:  OWNFLOAT
    fcmp s0, s8
    b.pl 5f
    OWNFLOAT
    LITS s1, FB_360
    fmul s0, s0, s1
    bl Lcircle
    OWNFLOAT
    MOV32 w9, 0x420c0000            ; 35
    fmov s1, w9
    fmul s0, s0, s1
    fmov s1, #25.0
    fadd s0, s0, s1
    fmul s1, s11, s0
    fmul s2, s12, s0
    fcvt d1, s1
    fcvt d2, s2
    LITD d3, Lkp1
    fmul d1, d1, d3
    fmul d2, d2, d3
    ldr d8, [x19, #EN_POS]
    ldr d10, [x19, #EN_POS+16]
    fadd d8, d8, d1
    fadd d10, d10, d2
    bl Lsurface
    bl Lwater
    cbz w0, 5f
    add x0, x19, #EN_RNG
    mov w1, #2
    bl _lr_bound
    add w1, w0, #2
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    LITS s3, FB_0_1
    movi d4, #0
    fmov s5, s3
    movi d6, #0
    FID 0, F_PSPLASH
    bl Lspray
5:  cmp w27, #0
    b.gt 9f
    OWNFLOAT
    LITS s1, FB_360
    fmul s0, s0, s1
    str s0, [x19, #FH_ANGLE]
    add x0, x19, #EN_RNG
    mov w1, #61
    bl _lr_bound
    add w0, w0, #20
    str w0, [x19, #FH_WAIT]
9:  LEAVE

; ================================================================ on a server

; _fish_client_bite(EN*)
FN _fish_client_bite
    SUB 16
    str x19, [sp, #16]
    mov x19, x0
    bl Lplunge
    ldr x19, [sp, #16]
    RETSUB 16

; _fish_client_tick(EN*): hf client_hook_step for a hook that holds nothing. No fish, no entities, no bounce off the border
FN _fish_client_tick
    ENTER FT_SIZE
    mov x19, x0
    bl _fish_born                   ; so that the rod in its caster's hand is drawn cast
    ldr x20, [x19, #EN_LEVEL]
    ldr w9, [x19, #FH_STATE]        ; it has let go of something
    cmp w9, #FS_HOOKED
    b.ne 1f
    str wzr, [x19, #FH_STATE]
1:  bl Lcell
    bl Lwet
    ldr w9, [x19, #FH_STATE]
    cbz w9, 2f
    bl Lfloat
    b 4f
2:  cbz w24, 3f
    bl Lplop
    LEAVE
3:  ldr w9, [x19, #EN_FLAGS]        ; one that has landed stays there: the server has stopped it
    tst w9, #EF2_GROUND
    b.eq 31f
    LOADV d0, d1, d2, x19, EN_VEL
    movi d3, #0
    fcmp d0, d3
    fccmp d1, d3, #0, eq
    fccmp d2, d3, #0, eq
    b.eq 9f
31: add x0, sp, #FT_RH
    add x1, sp, #FT_END
    bl Ltrace
    cbz w0, 4f
    add x1, sp, #FT_RH+RH_LOC
    bl Lrebound
4:  bl Lfall
9:  LEAVE

; ================================================================ the rod

; Lhow_much(x0 SK*, cstr enchantment, x2 f32[2]) -> s0 what it is worth on that rod
Lhow_much:
    SUB 16
    str x2, [sp, #16]
    bl _item_ench_level
    ldr x9, [sp, #16]
    movi d0, #0
    cmp w0, #0
    b.le 1f
    ldp s0, s1, [x9]
    sub w0, w0, #1
    scvtf s2, w0
    fmul s1, s1, s2
    fadd s0, s0, s1
1:  RETSUB 16

; Ltri(x19) -> d0 0.6 / d8 + triangle(0.5, 0.0103365) of the hook's own random
Ltri:
    SUB 16
    add x0, x19, #EN_RNG
    bl _lr_double
    str d0, [sp, #16]
    add x0, x19, #EN_RNG
    bl _lr_double
    ldr d1, [sp, #16]
    fsub d0, d1, d0
    LITD d1, Lkdev
    fmul d0, d1, d0
    fmov d1, #0.5
    fadd d0, d1, d0
    LITD d1, Lkp6
    fdiv d1, d1, d8
    fadd d0, d1, d0
    RETSUB 16

; _fish_cast(LVL*, w1 whose, d0-d2 their eyes, s3 yaw, s4 pitch, w2 ticks Lure saves, w3 Luck of the Sea) -> EN* or 0.
; FishingHook(Player, Level, int, int)
FN _fish_cast
    ENTER
    mov x20, x0
    mov w21, w1
    mov w22, w2
    mov w23, w3
    fmov d10, d0
    fmov d11, d1
    fmov d12, d2
    fmov s15, s4
    LITS s2, FB_RAD                 ; hf cast_direction, f32 with the table's sines
    LITS s1, FB_PI
    fnmul s0, s3, s2
    fsub s0, s0, s1
    fcvt d9, s0
    fmov d0, d9
    bl _jm_sin
    fmov s13, s0                    ; y_sin
    fmov d0, d9
    bl _jm_cos
    fmov s14, s0                    ; y_cos
    LITS s2, FB_RAD
    fnmul s0, s15, s2
    fcvt d9, s0
    fmov d0, d9
    bl _jm_cos
    fneg s15, s0                    ; x_cos
    fmov d0, d9
    bl _jm_sin
    fdiv s0, s0, s15
    fneg s0, s0
    fmov s1, #5.0
    fmov s2, #-5.0
    fminnm s0, s0, s1
    fmaxnm s15, s0, s2              ; y of the direction
    LITD d3, Lkp3
    fcvt d0, s13
    fmul d0, d0, d3
    fsub d0, d10, d0
    fcvt d2, s14
    fmul d2, d2, d3
    fsub d2, d12, d2
    fmov d1, d11
    mov x0, x20
    FID 1, F_TYPE
    bl _ent_spawn
    cbz x0, 9f
    mov x19, x0
    str wzr, [x19, #E_STEP]         ; it steps up nowhere
    str w21, [x19, #EN_OWNER]
    str w22, [x19, #FH_LURE]
    str w23, [x19, #FH_LUCK]
    mov w9, #1
    str w9, [x19, #FH_OPEN]
    fneg s13, s13                   ; hf cast_velocity
    fneg s14, s14
    fcvt d13, s13
    fcvt d15, s15
    fcvt d14, s14
    fmul d0, d13, d13
    fmul d1, d15, d15
    fmul d2, d14, d14
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d8, d0
    bl Ltri
    fmul d0, d13, d0
    str d0, [x19, #EN_VEL]
    bl Ltri
    fmul d0, d15, d0
    str d0, [x19, #EN_VEL+8]
    bl Ltri
    fmul d0, d14, d0
    str d0, [x19, #EN_VEL+16]
    mov x0, x19
    bl _fish_born
    mov x0, x19
9:  LEAVE

; Lnoise(x20 LVL*, x21 PL*, w1 sound, s8 volume): at their feet, pitch 0.4 / (random * 0.4 + 0.8) of the level's random
Lnoise:
    SUB 16
    str w1, [sp, #16]
    add x0, x20, #LVL_RNG
    bl _lr_float
    LITS s2, FB_0_4
    LITS s1, FB_0_8
    fmul s0, s0, s2
    fadd s0, s0, s1
    fdiv s4, s2, s0
    LOADV d0, d1, d2, x21, PL_POS
    fmov s3, s8
    mov x0, x20
    ldr w1, [sp, #16]
    bl Lsound
    RETSUB 16

; Lfelt(x20, x21, w1 GE_*): the player used something
Lfelt:
    mov x0, x20
    mov x2, #1
    mov x3, #0
    mov w4, #-1
    LOADV d0, d1, d2, x21, PL_POS
    b _ge_post

; _fish_use(PL*, LVL*, SK *rod, w3 hand, VT*) -> w0 1. hf use_fishing_rod. The caller swings the arm
FN _fish_use
    ENTER
    mov x21, x0
    mov x20, x1
    mov x22, x2
    mov x23, x4
    bl Lself
    mov w24, w0
    bl _fish_of
    cbz x0, 5f
    mov x19, x0                     ; reel in
    mov x0, x22
    bl Lretrieve
    mov w1, w0
    mov x0, x22
    bl Lwear
    FID 1, F_SREEL
    fmov s8, #1.0
    bl Lnoise
    ldr w9, [x22, #SK_COUNT]        ; a rod that broke is not felt
    cmp w9, #0
    b.le 9f
    mov w1, #GE_item_interact_finish
    bl Lfelt
    b 9f
5:  FID 1, F_SCAST
    fmov s8, #0.5
    bl Lnoise
    mov x0, x22
    CSTR x1, "minecraft:lure"
    ADR x2, Lf+F_VLURE
    bl Lhow_much
    movi d1, #0
    fmaxnm s0, s0, s1
    fmov s1, #20.0
    fmul s0, s0, s1
    fcvtzs w25, s0
    mov x0, x22
    CSTR x1, "minecraft:luck_of_the_sea"
    ADR x2, Lf+F_VLUCK
    bl Lhow_much
    fcvtzs w3, s0
    cmp w3, #0
    csel w3, w3, wzr, gt
    mov w2, w25
    LOADV d0, d1, d2, x21, PL_POS
    ldr s3, [x21, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    ldp s3, s4, [x21, #PL_YAW]      ; and PL_PITCH
    mov x0, x20
    mov w1, w24
    bl _fish_cast
    ldr w0, [x22, #SK_ITEM]
    bl _stat_used                   ; a cast counts, reeling in does not
    mov w1, #GE_item_interact_start
    bl Lfelt
9:  mov w0, #1
    LEAVE

; Lwear(x0 SK*, w1 amount, x20, x21): ItemStack.hurtAndBreak of the rod in that hand
Lwear:
    cbnz w1, 1f
    ret
1:  SUB 32
    stp x0, x1, [sp, #16]
    ldr w9, [x0, #SK_ITEM]
    str w9, [sp, #32]
    bl _vit_random
    mov x2, x0
    ldp x0, x1, [sp, #16]
    ldr w9, [x21, #PL_MODE]
    cmp w9, #GM_CREATIVE
    cset w3, eq
    bl _combat_durability
    str w0, [sp, #36]
    ADR x9, _ent_g
    ldr x9, [x9, #G_INV]
    cbz x9, 2f
    ldr w10, [x9, #IV_CHANGED]
    add w10, w10, #1
    str w10, [x9, #IV_CHANGED]
2:  ldr w9, [sp, #36]
    cbz w9, 3f
    ldr w0, [sp, #32]
    bl _stat_broke
    add x0, x20, #LVL_RNG           ; 0.8, 0.8 to 1.2
    bl _lr_float
    LITS s1, FB_0_4
    fmul s0, s0, s1
    LITS s3, FB_0_8
    fadd s4, s0, s3
    LOADV d0, d1, d2, x21, PL_POS
    FID 1, F_SBREAK
    mov x0, x20
    bl Lsound
3:  RETSUB 32

; ================================================================ reeling in. hf retrieve_hook

.set RT_LC, 0
.set RT_LE, LC_SIZE
.set RT_N, RT_LE+LE_SIZE        ; u32 how many stacks came
.set RT_SK, RT_N+16             ; SK[RT_MOST]
.set RT_MOST, 16
.set RT_SIZE, RT_SK+RT_MOST*SK_SIZE

; Lcaught(ctx, const SK*): _loot_run's
Lcaught:
    ldr w9, [x0]
    cmp w9, #RT_MOST
    b.hs 1f
    add w10, w9, #1
    str w10, [x0]
    add x0, x0, #RT_SK-RT_N
    add x0, x0, x9, lsl #5
    b _item_copy
1:  ret

; Lretrieve(x19 the hook, x20 their level, x21 PL*, x22 SK *rod, x23 VT*) -> w0 what it costs the rod. The hook is gone then
Lretrieve:
    ENTER RT_SIZE
    mov w28, #0                     ; the damage
    ldr s0, [x23, #VT_HEALTH]       ; too far away: nothing comes, nothing wears
    fcmp s0, #0.0
    b.le 9f
    ldr w9, [x21, #PL_MODE]
    cmp w9, #GM_SPECTATOR
    b.eq 9f
    mov x1, x21                     ; PL_POS
    bl Lcan_fish
    b.hi 9f
    LOADV d0, d1, d2, x21, PL_POS   ; d8-d10: the way to who fishes
    LOADV d3, d4, d5, x19, EN_POS
    fsub d8, d0, d3
    fsub d9, d1, d4
    fsub d10, d2, d5
    ldr x24, [x19, #EN_LEVEL]
    ldr w9, [x19, #FH_STATE]
    cmp w9, #FS_HOOKED
    b.ne 3f
    mov w28, #5
    ldr w0, [x19, #FH_HOOKED]
    sub w0, w0, #1
    mov x25, x20
    mov x20, x24                    ; Lheld looks in the hook's level
    bl Lheld
    mov x20, x25
    cbz x0, 8f
    mov x26, x0
    mov x1, x22                     ; the stack that hangs on it, else the rod
    cmp x26, #1
    b.eq 1f
    bl Lclass
    cmp w0, #C_ITEM
    b.ne 11f
    mov w28, #3
    add x1, x26, #EN_STACK
    b 1f
11: mov x1, x22
1:  ADR x9, _fish_event_fn
    ldr x9, [x9]
    cbz x9, 12f
    str x1, [sp]
    mov x0, x19
    mov w1, #PULL_EVENT
    blr x9
    ldr x1, [sp]
12: str x1, [sp]
    LITD d3, Lkp1                   ; FishingHook.pullEntity: a tenth of the way
    fmul d0, d8, d3
    fmul d1, d9, d3
    fmul d2, d10, d3
    add x9, x26, #EN_VEL
    cmp x26, #1
    b.ne 2f
    ADR x9, _xpl_cb
    ldr x9, [x9]
    ldr x9, [x9, #XC_PLAYER]
    add x9, x9, #XP_PUSH
2:  LOADV d3, d4, d5, x9
    fadd d3, d3, d0
    fadd d4, d4, d1
    fadd d5, d5, d2
    STOREV d3, d4, d5, x9
    ldr x1, [sp]
    mov w0, #TR_FISHING_ROD_HOOKED
    mov x2, x26
    bl _adv_item_entity
    b 8f

3:  ldr w9, [x19, #FH_NIBBLE]
    cmp w9, #0
    b.le 8f
    add x0, sp, #RT_LC              ; something bites: the table gameplay/fishing
    bl _loot_ctx_init
    str x24, [sp, #RT_LC+LC_LEVEL]
    LOADV d0, d1, d2, x19, EN_POS
    STOREV d0, d1, d2, sp, RT_LC+LC_POS
    mov w9, #LCF_POS|LCF_EMPTY
    str w9, [sp, #RT_LC+LC_FLAGS]
    mov x0, x23                     ; luck: the rod's and their own
    mov w1, #6
    bl _vit_attr
    fcvt s0, d0
    ldr w9, [x19, #FH_LUCK]
    scvtf s1, w9
    fadd s0, s1, s0
    str s0, [sp, #RT_LC+LC_LUCK]
    ADR x9, _spawn_biome_fn
    ldr x9, [x9]
    cbz x9, 31f
    LOADV d0, d1, d2, x19, EN_POS
    mov x0, x24
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    blr x9
    str w0, [sp, #RT_LC+LC_BIOME]
31: add x25, sp, #RT_LE             ; the hook itself is asked whether it lies in open water
    stp xzr, xzr, [x25]
    stp xzr, xzr, [x25, #16]
    stp xzr, xzr, [x25, #32]
    ldr w9, [x19, #EN_TYPE]
    ldr w10, [x19, #FH_OPEN]
    cmp w10, #0
    mov w10, #LEF_OPENWATER
    csel w10, w10, wzr, ne
    stp w9, w10, [x25, #LE_TYPE]
    str x25, [sp, #RT_LC+LC_THIS]
    bl _sv_seqs
    str x0, [sp, #RT_LC+LC_SEQS]
    add x0, sp, #RT_N
    mov x1, #RT_SIZE-RT_N
    bl _bzero
    CSTR x0, "minecraft:gameplay/fishing"
    bl _loot_find
    tbnz w0, #31, 9f
    mov w1, w0
    add x0, sp, #RT_LC
    adr x2, Lcaught
    add x3, sp, #RT_N
    bl _loot_run
    ; the triggers see all of it before any lies in the world
    ldr w25, [sp, #RT_N]
    add x26, sp, #RT_SK
4:  cbz w25, 5f
    sub w25, w25, #1
    mov x0, x26
    add x26, x26, #SK_SIZE
    ldr w9, [x0, #SK_COUNT]
    cmp w9, #0
    b.le 4b
    mov x1, x0
    mov w0, #TR_FISHING_ROD_HOOKED
    bl _adv_item
    b 4b
5:  fmul d0, d8, d8                 ; how it flies to them
    fmul d1, d9, d9
    fmul d2, d10, d10
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d0, d0
    fsqrt d0, d0
    LITD d1, Lkp08
    fmul d0, d0, d1
    LITD d3, Lkp1
    fmul d8, d8, d3
    fmul d9, d9, d3
    fadd d9, d9, d0
    fmul d10, d10, d3
    mov w27, #0                     ; first what there is, then the orbs of what came to nothing
6:  ldr w25, [sp, #RT_N]
    add x26, sp, #RT_SK
61: cbz w25, 7f
    sub w25, w25, #1
    ldr w9, [x26, #SK_COUNT]
    cmp w9, #0
    cset w9, le
    cmp w9, w27
    b.ne 63f
    cbnz w9, 62f
    mov x0, x24
    mov x1, x26
    LOADV d0, d1, d2, x19, EN_POS
    bl _ent_drop
    cbz x0, 62f
    STOREV d8, d9, d10, x0, EN_VEL
    str wzr, [x0, #EN_PICKUP]
62: add x0, x19, #EN_RNG            ; one orb of 1 to 6 for each, at who fishes
    mov w1, #6
    bl _lr_bound
    add w1, w0, #1
    LOADV d0, d1, d2, x21, PL_POS
    fmov d3, #0.5
    fadd d1, d1, d3
    fadd d2, d2, d3
    mov x0, x20
    bl _xp_one
    cbnz w27, 63f
    FID 0, F_FISHES
    tbnz w0, #31, 63f
    ldr w1, [x26, #SK_ITEM]
    bl _tag_has
    cbz w0, 63f
    mov w0, #STC_FISH_CAUGHT
    mov w1, #1
    bl _stat_custom
63: add x26, x26, #SK_SIZE
    b 61b
7:  add w27, w27, #1
    cmp w27, #2
    b.lo 6b
    ldr w25, [sp, #RT_N]
    add x26, sp, #RT_SK
71: cbz w25, 72f
    mov x0, x26
    bl _item_clear
    add x26, x26, #SK_SIZE
    sub w25, w25, #1
    b 71b
72: mov w28, #1
8:  ldr w9, [x19, #EN_FLAGS]        ; on the ground it is always 2
    tst w9, #EF2_GROUND
    mov w10, #2
    csel w28, w10, w28, ne
9:  mov x0, x19
    bl _ent_remove
    mov w0, w28
    LEAVE
