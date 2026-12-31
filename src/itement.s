; Things that lie, float and fall: item entities, experience orbs and falling blocks. Primed TNT is
; explode.s's. Ported from reference/horizon crates/horizon-client/src/entities.rs and entities/
; {item_move,item_fall,item_environment,item_damage,item_fire,item_merge,item_no_physics}.rs,
; game/items/item_entities.rs, game/blocks/{spill,falling_blocks}.rs, falling_block.rs,
; game/entities/falling_damage.rs, game/mobs/xp_orb_targeting.rs and
; crates/horizon-world/src/level/falling.rs. Main thread only.
;
; _itement_init registers the three types with entity.s, whose _ent_tick_all then ticks them. The game
; calls _itement_pickups once a tick after that.
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
DCONSTS

; ---------------------------------------------------------------- what the types keep in their record
; Item. EN_STACK, EN_PICKUP (32767 = never), EN_HEALTH 5, EN_AGE = ticks in the level.
.set IE_LIFE, EN_DATA0          ; i32 ItemEntity.age: gone at 6000, -32768 = stays
.set IE_BITS, EN_DATA0+4        ; u32 1 IE_THROWER is set, 2 IE_TARGET is set
.set IE_BOB, EN_DATA0+16        ; f32 bobOffs, where entmodel.s reads it
.set IE_THROWER, EN_EXTRA       ; UUID, 16 bytes as EN_UUID
.set IE_TARGET, EN_EXTRA+16     ; UUID of the only player who may take it
; Orb. EN_TARGET 1 = follows the local player.
.set OE_VALUE, EN_DATA0         ; i32
.set OE_COUNT, EN_DATA0+4       ; i32
.set OE_LIFE, EN_DATA0+8        ; i32
; Falling block. EN_AGE = FallingBlockEntity.time.
.set FE_STATE, EN_DATA0         ; u32 block state
.set FE_BITS, EN_DATA0+4        ; u32 FB_*
.set FE_PER, EN_DATA0+8         ; f32 damage per block fallen
.set FE_MAX, EN_DATA0+12        ; i32 most damage
.set FB_DROP, 1
.set FB_HURT, 2
.set FB_CANCEL, 4

; block kinds in I_KINDS
.set K_CONCRETE, 1
.set K_ANVIL, 2
.set K_DRIPSTONE, 3
.set K_SPIKE, 4
.set K_ICICLE, 5
.set K_BRUSH, 6

.set I_READY, 0
.set I_TITEM, 4                 ; i32 entity type ids
.set I_TORB, 8
.set I_TFALL, 12
.set I_SPICK, 16                ; i32 sound ids
.set I_SORB, 20
.set I_SBURN, 24
.set I_DBLOCK, 28               ; i32 damage type ids
.set I_DANVIL, 32
.set I_DSTAL, 36
.set I_XPDELAY, 40              ; i32 Player.takeXpDelay
.set I_KINDS, 48                ; u8* K_* per block
.set I_LINK, 56                 ; i32* per block: the set concrete's state, the next anvil's first state, or -1
.set I_PRNG, 64                 ; LR: the player's random
.set I_CRNG, 96                 ; LR: the client's random (pickup pitches)
.set I_SIZE, 128
.globl _ie_nodrops
.zerofill __DATA,__common,_ie_nodrops,4,2     ; u32 1 = falling blocks that break drop nothing (rule entity_drops)
.zerofill __DATA,__bss,Lite,I_SIZE,4
; _itement_taken: fn(EN*, w1 item, w2 count) or 0, when the player took a whole stack or one orb (item 0),
; before the record goes: statistics and the flight to the player.
; _itement_survive: fn(LVL*, x, y, z, w4 state) -> 1 when the state may stand there, 0 = always.
.zerofill __DATA,__common,_itement_taken,8,3
.zerofill __DATA,__common,_itement_survive,8,3
.zerofill __DATA,__common,_itement_uuid,16,3
; What of it is the player's: {address, bytes}, ended by 0. serve.s lets a guest's take its place (docs/seat.txt)
.section __DATA,__const
.p2align 3
.globl _itement_seat
_itement_seat:
    .quad Lite + I_XPDELAY, 4
    .quad Lite + I_PRNG, 32
    .quad _itement_uuid, 16
    .quad 0
.text
.globl _itement_taken, _itement_survive, _itement_uuid
.include "take.inc"
.zerofill __DATA,__bss,it_was,32,3    ; SK: what lay there before the inventory took it

; a box into d16-d21
.macro LDBOXTO base, off=0
    ldp d16, d17, [\base, #\off]
    ldp d18, d19, [\base, #\off+16]
    ldp d20, d21, [\base, #\off+32]
.endm

; the frame of one move: x20 points to it, x19 is the entity
.set MF_WANT, 0
.set MF_MOVED, 24
.set MF_FROM, 48
.set MF_BOX, 72
.set MF_CELLS, 120
.set MF_SIZE, 144

; Level.setBlock with block behaviours when blocktick.s is linked, else only the block itself. In a
; section of its own so that the linker can replace it (see WEAK in gui.s).
.section __TEXT,__fallback,regular,pure_instructions
ite_weak:
    nop
.globl _blk_set
.weak_definition _blk_set
_blk_set:
    b _lvl_set
.globl _bdl_spill                  ; without bundle.s nothing falls out
.weak_definition _bdl_spill
_bdl_spill:
    ret
.text

; ---------------------------------------------------------------- setup

.macro NAMEK text, v
    .section __TEXT,__cstring,cstring_literals
Lnk\@: .asciz "minecraft:\text"
    .section __DATA,__const
    .quad Lnk\@, \v
.endm
.section __DATA,__const
.p2align 3
Lkindnames:
    NAMEK anvil, K_ANVIL
    NAMEK chipped_anvil, K_ANVIL
    NAMEK damaged_anvil, K_ANVIL
    NAMEK pointed_dripstone, K_DRIPSTONE
    NAMEK sulfur_spike, K_SPIKE
    NAMEK icicle, K_ICICLE
    NAMEK suspicious_sand, K_BRUSH
    NAMEK suspicious_gravel, K_BRUSH
    .quad 0, 0
.text

; _itement_init() -> 1, or 0 when the pack lacks one of the types. After _pack_open; repeated calls are free.
FN _itement_init
    ENTER 128
    ADR x19, Lite
    ldr w9, [x19, #I_READY]
    cbnz w9, 8f
    bl _ent_init
    cbz w0, 9f
.macro FIND fn, name, off
    CSTR x0, "\name"
    bl \fn
    str w0, [x19, #\off]
.endm
.macro FINDD name, off
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "\name"
    bl _reg_find
    str w0, [x19, #\off]
.endm
    ADR x9, _take_pop
    ADR x10, _itement_pop
    str x10, [x9]
    FIND _ent_find, "minecraft:item", I_TITEM
    FIND _ent_find, "minecraft:experience_orb", I_TORB
    FIND _ent_find, "minecraft:falling_block", I_TFALL
    FIND _snd_find, "minecraft:entity.item.pickup", I_SPICK
    FIND _snd_find, "minecraft:entity.experience_orb.pickup", I_SORB
    FIND _snd_find, "minecraft:entity.generic.burn", I_SBURN
    FINDD "minecraft:falling_block", I_DBLOCK
    FINDD "minecraft:falling_anvil", I_DANVIL
    FINDD "minecraft:falling_stalactite", I_DSTAL
    ldp w9, w10, [x19, #I_TITEM]
    ldr w11, [x19, #I_TFALL]
    orr w9, w9, w10
    orr w9, w9, w11
    tbnz w9, #31, 9f

    ; what kind of falling block each block is
    ADR x20, _ent_g
    ldr w21, [x20, #G_NBLOCKS]
    mov w0, w21
    mov w1, #5
    bl _calloc
    cbz x0, 9f
    str x0, [x19, #I_LINK]
    add x9, x0, w21, uxtw #2
    str x9, [x19, #I_KINDS]
    ldr x22, [x20, #G_BLOCKS]
    mov w23, #0
1:  cmp w23, w21
    b.hs 5f
    ldr x9, [x19, #I_LINK]
    mov w10, #-1
    str w10, [x9, w23, uxtw #2]
    ldr w0, [x22, #BK_NAME]
    bl _pack_str
    mov x24, x0
    CSTR x1, "_concrete_powder"
    bl _strstr
    cbz x0, 2f
    add x9, x0, #9                  ; the name up to "_concrete"
    sub x25, x9, x24
    cmp x25, #120
    b.hi 4f
    mov x0, sp
    mov x1, x24
    mov x2, x25
    bl _memcpy
    strb wzr, [sp, x25]
    mov x0, sp
    bl _blk_find
    tbnz w0, #31, 4f
    mov w1, #BK_SIZE
    ldr x9, [x20, #G_BLOCKS]
    umaddl x9, w0, w1, x9
    ldr w10, [x9, #BK_DEFAULT]
    mov w25, #K_CONCRETE
    b 35f
2:  ADR x25, Lkindnames
3:  ldp x1, x26, [x25], #16
    cbz x1, 4f
    mov x0, x24
    bl _strcmp
    cbnz w0, 3b
    mov w25, w26
    mov w10, #-1
    cmp w25, #K_ANVIL
    b.ne 35f
    ; the anvil it turns into when it wears
    mov x0, x24
    CSTR x1, "minecraft:anvil"
    bl _strcmp
    cbnz w0, 31f
    CSTR x0, "minecraft:chipped_anvil"
    b 32f
31: mov x0, x24
    CSTR x1, "minecraft:chipped_anvil"
    bl _strcmp
    mov w10, #-1
    cbnz w0, 35f
    CSTR x0, "minecraft:damaged_anvil"
32: bl _blk_find
    mov w10, #-1
    tbnz w0, #31, 35f
    mov w1, #BK_SIZE
    ldr x9, [x20, #G_BLOCKS]
    umaddl x9, w0, w1, x9
    ldr w10, [x9, #BK_FIRST]
35: ldp x9, x11, [x19, #I_KINDS]
    strb w25, [x9, w23, uxtw]
    str w10, [x11, w23, uxtw #2]
4:  add x22, x22, #BK_SIZE
    add w23, w23, #1
    b 1b

5:  ldr x1, [x20, #G_SEED]          ; two streams of their own
    MOV64 x9, 0x2545f4914f6cdd1d
    eor x1, x1, x9
    str x1, [sp]
    add x0, x19, #I_PRNG
    bl _lr_seed
    ldr x1, [sp]
    add x1, x1, #77
    add x0, x19, #I_CRNG
    bl _lr_seed
    ldr w0, [x19, #I_TITEM]
    ADR x1, _item_tick
    ADR x2, _itement_hurt
    mov x3, #0
    bl _ent_register
    ldr w0, [x19, #I_TORB]
    ADR x1, _orb_tick
    ADR x2, _orb_hurt
    mov x3, #0
    bl _ent_register
    ldr w0, [x19, #I_TFALL]
    ADR x1, _fall_tick
    mov x2, #0
    mov x3, #0
    bl _ent_register
    mov w9, #1
    str w9, [x19, #I_READY]
8:  mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; Lnew(x0 LVL*, w1 offset of the type id in Lite, d0-d2) -> EN* or 0, health 5, no step
Lnew:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp d0, d1, [sp, #32]
    str d2, [sp, #48]
    ADR x9, Lite
    ldr w10, [x9, #I_READY]
    cbnz w10, 1f
    bl _itement_init
    cbz w0, 2f
1:  ldp x0, x1, [sp, #16]
    ldp d0, d1, [sp, #32]
    ldr d2, [sp, #48]
    ADR x9, Lite
    ldr w1, [x9, w1, uxtw]
    bl _ent_spawn
    cbz x0, 2f
    fmov s0, #5.0
    str s0, [x0, #EN_HEALTH]
    str wzr, [x0, #EN_MAXHP]
    str wzr, [x0, #E_STEP]
2:  ldp x29, x30, [sp], #64
    ret

; ---------------------------------------------------------------- making items

; Lnewitem(LVL*, const SK*, d0-d2) -> EN* or 0 for an empty stack. Pickup delay 10. Draws the bob and the
; yaw as ItemEntity's constructor does. item_entity_spawn.rs prepare_item_random
Lnewitem:
    ENTER
    mov x20, x0
    mov x21, x1
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    mov x0, x21
    bl _item_empty
    cbnz w0, 8f
    mov x0, x20
    mov w1, #I_TITEM
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl Lnew
    cbz x0, 9f
    mov x19, x0
    add x0, x19, #EN_STACK
    mov x1, x21
    bl _item_copy
    mov w9, #10
    str w9, [x19, #EN_PICKUP]
    add x0, x19, #EN_RNG
    bl _lr_float
    LITS s1, 0x40490fdb             ; pi
    fmul s0, s0, s1
    fadd s0, s0, s0
    str s0, [x19, #IE_BOB]
    add x0, x19, #EN_RNG
    bl _lr_float
    MOV32 w9, 0x43b40000            ; 360
    fmov s1, w9
    fmul s0, s0, s1
    str s0, [x19, #EN_YAW]
    str s0, [x19, #EN_PYAW]
    mov x0, x19
    b 9f
8:  mov x0, #0
9:  LEAVE

; _ent_drop(LVL*, const SK*, d0 x, d1 y, d2 z) -> EN* or 0: an item entity as a block or a mob drops it:
; pickup delay 10 and the constructor's own motion. The stack is copied. spill.rs spawn_item_own
FN _ent_drop
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x19, [sp, #16]
    str d8, [sp, #24]
    bl Lnewitem
    mov x19, x0
    cbz x0, 1f
    bl Lspread
    fmov d8, d0
    bl Lspread
    LITD d1, Lp2
    str d8, [x19, #EN_VEL]
    str d1, [x19, #EN_VEL+8]
    str d0, [x19, #EN_VEL+16]
1:  mov x0, x19
    ldr x19, [sp, #16]
    ldr d8, [sp, #24]
    ldp x29, x30, [sp], #48
    ret
; Lspread(x19 EN*) -> d0 nextDouble() * 0.2 - 0.1 of its own random
Lspread:
    str x30, [sp, #-16]!
    add x0, x19, #EN_RNG
    bl _lr_double
    LITD d1, Lp2
    fmul d0, d0, d1
    LITD d1, Lp1
    fsub d0, d0, d1
    ldr x30, [sp], #16
    ret

; _item_throw(LVL*, const SK*, const PL*, w3 1 = in any direction) -> EN* or 0: thrown by the player from the
; eyes, delay 40. entities.rs drop_motion, item_entities.rs throw_from_eyes. Sine and cosine of the scatter
; are the C library's (Horizon has fdlibm's: the last bit may differ).
FN _item_throw
    ENTER 16
    mov x20, x2
    mov w21, w3
    ldp d0, d1, [x20, #PL_POS]
    ldr d2, [x20, #PL_POS+16]
    ldr s3, [x20, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    LITSD 3, F_0_3
    fsub d1, d1, d3
    bl Lnewitem
    cbz x0, 9f
    mov x19, x0
    mov w9, #40
    str w9, [x19, #EN_PICKUP]
    ADR x22, Lite + I_PRNG
    LITS s15, F_TAU
    cbz w21, 1f
    mov x0, x22
    bl _lr_float
    fmov s1, #0.5
    fmul s8, s0, s1
    mov x0, x22
    bl _lr_float
    fmul s0, s0, s15
    fcvt d9, s0
    fmov d0, d9
    bl _jm_sin
    fneg s0, s0
    fmul s0, s0, s8
    fcvt d10, s0
    fmov d0, d9
    bl _jm_cos
    fmul s0, s0, s8
    fcvt d12, s0
    LITSD 11, F_0_2
    b 2f
1:  LITS s2, F_RAD
    ldp s0, s1, [x20, #PL_YAW]
    fmul s0, s0, s2
    fmul s1, s1, s2
    fcvt d8, s0                     ; yaw, pitch in radians
    fcvt d9, s1
    fmov d0, d9
    bl _jm_sin
    fmov s13, s0
    fmov d0, d9
    bl _jm_cos
    fmov s14, s0
    fmov d0, d8
    bl _jm_sin
    fneg s0, s0
    fmul s0, s0, s14
    LITS s1, F_0_3
    fmul s0, s0, s1
    fcvt d10, s0
    fmov d0, d8
    bl _jm_cos
    fmul s0, s0, s14
    LITS s1, F_0_3
    fmul s0, s0, s1
    fcvt d12, s0
    mov x0, x22
    bl _lr_float
    fmul s0, s0, s15
    fcvt d8, s0
    mov x0, x22
    bl _lr_float
    LITS s1, F_0_02
    fmul s0, s1, s0
    fcvt d9, s0
    fmov d0, d8
    bl _cos
    fmul d0, d0, d9
    fadd d10, d10, d0
    mov x0, x22
    bl _lr_float
    fmov s11, s0
    mov x0, x22
    bl _lr_float
    fsub s0, s11, s0
    LITS s1, F_0_1
    fmul s0, s0, s1
    LITS s2, F_0_3
    fneg s3, s13
    fmul s3, s3, s2
    fadd s3, s3, s1
    fadd s0, s3, s0
    fcvt d11, s0
    fmov d0, d8
    bl _sin
    fmul d0, d0, d9
    fadd d12, d12, d0
2:  str d10, [x19, #EN_VEL]
    str d11, [x19, #EN_VEL+8]
    str d12, [x19, #EN_VEL+16]
    mov x0, x19
9:  LEAVE

; _item_pop(LVL*, w1 x, w2 y, w3 z, w4 item, w5 count, w6 direction or -1): Block.popResource and
; popResourceFromFace: the signature of _blk_fx's POP hook. _item_pop_stack(LVL*, w1-w3, x4 const SK*,
; w5 direction or -1) takes a stack. The level's random places it; nothing appears with drops off.
FN _item_pop
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp w4, w5, [sp, #16]
    str xzr, [sp, #24]
    stp xzr, xzr, [sp, #32]
    add x4, sp, #16
    mov w5, w6
    bl _item_pop_stack
    ldp x29, x30, [sp], #48
    ret
FN _item_pop_stack
    ENTER
    mov x20, x0
    mov w21, w1
    mov w22, w2
    mov w23, w3
    mov x24, x4
    mov w25, w5
    ; the axis and sign of the face: down up north south west east
    mov w26, #-1
    fmov d15, #1.0
    tbnz w25, #31, 1f
    lsr w9, w25, #1                 ; 0 y, 1 z, 2 x
    mov w10, #0x021                 ; to 1 y, 2 z, 0 x
    lsl w9, w9, #2
    lsr w26, w10, w9
    and w26, w26, #3
    mov w9, #1
    bics wzr, w9, w25
    fneg d0, d15
    fcsel d15, d0, d15, ne
1:  ; the place: x, y, z
    fmov d14, #0.5
    fmov d13, #0.25
.macro PLACE ax, cell, out
    cmp w26, #\ax
    b.eq 2f
    add x0, x20, #LVL_RNG
    bl _lr_double
    fmul d0, d0, d14
    fsub d0, d0, d13
    b 3f
2:  MOV64 x9, 0x3fe4000000000000    ; 0.5 + half an item
    fmov d0, x9
    fmul d0, d15, d0
3:  scvtf d1, \cell
    fadd d1, d1, d14
    fadd \out, d1, d0
.endm
    PLACE 0, w21, d8
    PLACE 1, w22, d9
    fmov d0, #0.125
    fsub d9, d9, d0
    PLACE 2, w23, d10
    tbnz w25, #31, 5f
    ; the motion off a face
.macro PUSHOFF ax, out
    cmp w26, #\ax
    b.eq 2f
    add x0, x20, #LVL_RNG
    bl _lr_double
  .if \ax == 1
    LITD d1, Lp1
    fmul \out, d0, d1
  .else
    LITD d1, Lp2
    fmul d0, d0, d1
    LITD d1, Lp1
    fsub \out, d0, d1
  .endif
    b 3f
2:  LITD d1, Lp1
    fmul \out, d15, d1
  .if \ax == 1
    fadd \out, \out, d1
  .endif
3:
.endm
    PUSHOFF 0, d11
    PUSHOFF 1, d12
    PUSHOFF 2, d13
5:  ADR x9, _ent_g
    ldr w9, [x9, #G_LUTRULE]
    mov x0, #0
    cbnz w9, 9f
    mov x0, x20
    mov x1, x24
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    tbz w25, #31, 6f
    bl _ent_drop
    b 9f
6:  bl Lnewitem
    cbz x0, 9f
    str d11, [x0, #EN_VEL]
    str d12, [x0, #EN_VEL+8]
    str d13, [x0, #EN_VEL+16]
9:  LEAVE

; ---------------------------------------------------------------- parts of a tick

; Lblocked(x19, x20): w0 not 0 when a block's collision box reaches into the box at MF_BOX
Lblocked:
    ldr x0, [x19, #EN_LEVEL]
    add x1, x20, #MF_BOX
    mov x2, #0
    mov w3, #1
    mov x4, #0
    b _ent_boxes

; Lescspeed(x19) -> s0 nextFloat() * 0.2 + 0.1
Lescspeed:
    str x30, [sp, #-16]!
    add x0, x19, #EN_RNG
    bl _lr_float
    LITS s1, F_0_2
    fmul s0, s0, s1
    LITS s1, F_0_1
    fadd s0, s0, s1
    ldr x30, [sp], #16
    ret

; Lescape(x19, s0 speed): Entity.moveTowardsClosestSpace. entities.rs towards_closest_space
.section __TEXT,__const
.p2align 2
Lsides:                             ; axis, step: north south west east up
    .long 2, -1, 2, 1, 0, -1, 0, 1, 1, 1
.text
Lescape:
    ENTER 48
    fmov s8, s0
    BOXOF x19
    fadd d1, d1, d4
    fmov d3, #0.5
    fmul d1, d1, d3
    ldr d0, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    stp w9, w10, [sp]
    str w11, [sp, #8]
    scvtf d3, w9
    scvtf d4, w10
    scvtf d5, w11
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    stp d0, d1, [sp, #16]
    str d2, [sp, #32]
    mov w21, #1                     ; axis and step so far: up
    mov w22, #1
    MOV64 x9, 0x7fefffffffffffff
    fmov d9, x9
    ADR x23, Lsides
    mov w24, #5
1:  ldp w25, w26, [x23], #8
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    cmp w25, #1
    csel w9, w26, wzr, lo
    add w1, w1, w9
    csel w9, w26, wzr, eq
    add w2, w2, w9
    csel w9, w26, wzr, hi
    add w3, w3, w9
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_get
    bl Lflags
    tst w0, #SF_FULLCOLL
    b.ne 2f
    add x9, sp, #16
    ldr d0, [x9, w25, uxtw #3]
    fmov d1, #1.0
    fsub d1, d1, d0
    cmp w26, #0
    fcsel d0, d1, d0, gt
    fcmp d0, d9
    b.pl 2f
    fmov d9, d0
    mov w21, w25
    mov w22, w26
2:  subs w24, w24, #1
    b.ne 1b
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    fmov d3, #0.75
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
    scvtf s0, w22
    fmul s0, s0, s8
    fcvt d0, s0
    add x9, x19, #EN_VEL
    str d0, [x9, w21, uxtw #3]
    LEAVE

; Lflags(w0 state) -> w0 SF_*, x9 its ST record. Lfluid(w0 state) -> w0 0 none, 1 water, 2 lava. Leaf.
Lflags:
    ADR x9, _ent_g
    ldr x9, [x9, #G_STATES]
    mov w10, #ST_SIZE
    umaddl x9, w0, w10, x9
    ldr w0, [x9, #ST_FLAGS]
    ret
Lfluid:
    ADR x9, _ent_g
    ldr x9, [x9, #G_STATES]
    mov w10, #ST_SIZE
    umaddl x9, w0, w10, x9
    ldrb w0, [x9, #ST_FLUID]
    ret
; Lfeetfluid(x19, d0 above the feet) -> w0 the fluid of the block there
Lfeetfluid:
    str x30, [sp, #-16]!
    ldp d1, d2, [x19, #EN_POS]
    ldr d3, [x19, #EN_POS+16]
    fadd d2, d2, d0
    fcvtms w1, d1
    fcvtms w2, d2
    fcvtms w3, d3
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_get
    bl Lfluid
    ldr x30, [sp], #16
    ret

; Lfluids(x19, w1 1 = quiet): fluids, currents, the end of a fall in water, and the splash of coming into it,
; which is as loud as the motion before the currents. ahead.rs move_item
Lfluids:
    ENTER
    mov w24, w1
    ldr w23, [x19, #EN_FLAGS]
    ldp d8, d9, [x19, #EN_VEL]
    ldr d10, [x19, #EN_VEL+16]
    mov x0, x19
    bl _ent_fluids
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.eq 9f
    str xzr, [x19, #EN_FALL]
    tst w23, #EF2_INWATER
    b.ne 9f
    cbnz w24, 9f
    ldp d11, d12, [x19, #EN_VEL]
    ldr d13, [x19, #EN_VEL+16]
    stp d8, d9, [x19, #EN_VEL]
    str d10, [x19, #EN_VEL+16]
    mov x0, x19
    mov w1, #0
    bl _ent_water_entry
    stp d11, d12, [x19, #EN_VEL]
    str d13, [x19, #EN_VEL+16]
9:  LEAVE

; Lresolve(x19, x20, w0 1 = the position changes only when the move applies) -> w0 1 if it applies.
; Entity.move up to the collision flags: a stuck block scales the move once, blocks stop it, then
; ground and supporting block. Fills MF_WANT, MF_MOVED, MF_FROM. A wanted move is cut at 256 blocks.
Lresolve:
    ENTER
    mov w21, w0
    ldp d8, d9, [x19, #EN_VEL]
    ldr d10, [x19, #EN_VEL+16]
    movi d0, #0
    mov w9, #256
    scvtf d1, w9
    fneg d2, d1
.irp r, d8, d9, d10
    fcmp \r, \r
    fcsel \r, \r, d0, vc
    fminnm \r, \r, d1
    fmaxnm \r, \r, d2
.endr
    add x9, x19, #E_STUCK
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    fmul d3, d0, d0
    fmul d4, d1, d1
    fmul d5, d2, d2
    fadd d3, d3, d4
    fadd d3, d3, d5
    LITD d4, Leps
    fcmp d3, d4
    b.le 1f
    fmul d8, d8, d0
    fmul d9, d9, d1
    fmul d10, d10, d2
    stp xzr, xzr, [x9]
    str xzr, [x9, #16]
    stp xzr, xzr, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+16]
1:  stp d8, d9, [x20, #MF_WANT]
    str d10, [x20, #MF_WANT+16]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    stp d0, d1, [x20, #MF_FROM]
    str d2, [x20, #MF_FROM+16]
    mov x0, x19
    add x1, x20, #MF_WANT
    add x2, x20, #MF_MOVED
    bl _ent_collide
    add x0, x20, #MF_WANT
    add x1, x20, #MF_MOVED
    bl _ent_applies
    mov w22, w0
    ldp d11, d12, [x20, #MF_MOVED]
    ldr d13, [x20, #MF_MOVED+16]
    bic w9, w21, w22
    cbnz w9, 2f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fadd d0, d0, d11
    fadd d1, d1, d12
    fadd d2, d2, d13
    stp d0, d1, [x19, #EN_POS]
    str d2, [x19, #EN_POS+16]
2:  LITSD 7, F_1EM5
    fsub d0, d11, d8
    fabs d0, d0
    fcmp d0, d7
    cset w9, ge
    fsub d0, d13, d10
    fabs d0, d0
    fcmp d0, d7
    cset w10, ge
    orr w9, w9, w10
    fcmp d9, d12
    cset w10, ne
    fcmp d9, #0.0
    cset w11, mi
    and w11, w11, w10
    ldr w12, [x19, #EN_FLAGS]
    bic w12, w12, #(EF2_HCOLLIDE | EF2_VCOLLIDE | EF2_GROUND)
    orr w12, w12, w9, lsl #2
    orr w12, w12, w10, lsl #3
    orr w12, w12, w11, lsl #1
    str w12, [x19, #EN_FLAGS]
    mov x0, x19
    add x1, x20, #MF_MOVED
    bl _ent_support
    mov w0, w22
    LEAVE

; Lstop(x19, x20, d7 slack): the speed ends along x and z where the move lost that much, along y where it
; lost anything. With slack 0 anything counts on all three. Leaf.
Lstop:
    ldp d0, d1, [x20, #MF_WANT]
    ldr d2, [x20, #MF_WANT+16]
    ldp d3, d4, [x20, #MF_MOVED]
    ldr d5, [x20, #MF_MOVED+16]
    fcmp d0, d3
    b.eq 1f
    fsub d0, d0, d3
    fabs d0, d0
    fcmp d0, d7
    b.lt 1f
    str xzr, [x19, #EN_VEL]
1:  fcmp d2, d5
    b.eq 2f
    fsub d2, d2, d5
    fabs d2, d2
    fcmp d2, d7
    b.lt 2f
    str xzr, [x19, #EN_VEL+16]
2:  fcmp d1, d4
    b.eq 3f
    str xzr, [x19, #EN_VEL+8]
3:  ret

; Lclip(x19, x20): a move of a block or more that passed water or a block of fall_damage_resetting forgets
; the fall it began with. fluids.rs fall_reset_hit
Lclip:
    ldr d0, [x19, #EN_FALL]
    fcmp d0, #0.0
    b.eq 1f
    ldp d0, d1, [x20, #MF_MOVED]
    ldr d2, [x20, #MF_MOVED+16]
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fmov d1, #1.0
    fcmp d0, d1
    b.mi 1f
    str x30, [sp, #-16]!
    mov x0, x19
    add x1, x20, #MF_FROM
    bl _ent_break_fall
    ldr x30, [sp], #16
    ldr w9, [x19, #E_PF]
    tst w9, #PF_TOUCHW
    b.eq 1f
    str xzr, [x19, #EN_FALL]
1:  ret

; Lfallon(x19): Block.fallOn for something that does not live: farmland draws from the level's random.
; A bed or a shelf mushroom takes its share of EN_FALL. falling_damage.rs non_living_fall_on; honey's sounds are not made
Lfallon:
    str x30, [sp, #-16]!
    mov x0, x19
    LITS s0, F_0_2
    mov x1, #0
    bl _ent_on_pos
    bl _ent_bounce                  ; keeps w1
    fmov s0, #1.0
    fsub s0, s0, s1
    fcvt d0, s0
    ldr d1, [x19, #EN_FALL]
    fmul d0, d1, d0
    str d0, [x19, #EN_FALL]
    tst w1, #CB_FARMLAND
    b.eq 1f
    ldr x0, [x19, #EN_LEVEL]
    add x0, x0, #LVL_RNG
    bl _lr_float
1:  ldr x30, [sp], #16
    ret

; Lslime(x19): SlimeBlock.stepOn when it lies on one
Lslime:
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.eq 1f
    str x30, [sp, #-16]!
    mov x0, x19
    LITS s0, F_0_2
    mov x1, #0
    bl _ent_on_pos
    ldr x30, [sp], #16
    tst w1, #CB_SLIME
    b.eq 1f
    mov x0, x19
    b _ent_slime_step
1:  ret

; Ldrag(x19) -> d0: 0.98 times the friction of the ground it is on, multiplied as f32
Ldrag:
    str x30, [sp, #-16]!
    fmov s0, #1.0
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.eq 1f
    mov x0, x19
    LITS s0, F_0_999999
    bl _ent_friction
1:  LITS s1, F_0_98
    fmul s0, s1, s0
    fcvt d0, s0
    ldr x30, [sp], #16
    ret

; Lcellsdo(x19, x20, x0 fn, w1 1 = from MF_FROM on, not only where it is now) -> x0: calls fn for every cell
; the box touches, a little smaller, in x, y, z order. fn(w0 state, w1 CB_* bits) has the cell in w24-w26
; and may use d0-d7, x0-x17 and x28, which starts as 0 and is what comes back.
Lcellsdo:
    ENTER
    mov x27, x0
    mov w23, w1
    BOXOF x19
    cbz w23, 1f
    STBOX x20, MF_BOX
    ldp d0, d1, [x20, #MF_FROM]
    ldr d2, [x20, #MF_FROM+16]
    BOXAT x19, d0, d1, d2
    LDBOXTO x20, MF_BOX
    fminnm d0, d0, d16
    fminnm d1, d1, d17
    fminnm d2, d2, d18
    fmaxnm d3, d3, d19
    fmaxnm d4, d4, d20
    fmaxnm d5, d5, d21
1:  LITD d6, L1em5
    DEFLATE
    fcvtms w24, d0
    fcvtms w10, d1
    fcvtms w11, d2
    fcvtms w12, d3
    fcvtms w13, d4
    fcvtms w14, d5
    stp w24, w10, [x20, #MF_CELLS]
    stp w11, w12, [x20, #MF_CELLS+8]
    stp w13, w14, [x20, #MF_CELLS+16]
    mov x28, #0
2:  ldr w9, [x20, #MF_CELLS+12]
    cmp w24, w9
    b.gt 9f
    ldr w25, [x20, #MF_CELLS+4]
3:  ldr w9, [x20, #MF_CELLS+16]
    cmp w25, w9
    b.gt 6f
    ldr w26, [x20, #MF_CELLS+8]
4:  ldr w9, [x20, #MF_CELLS+20]
    cmp w26, w9
    b.gt 5f
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _ent_block
    blr x27
    add w26, w26, #1
    b 4b
5:  add w25, w25, #1
    b 3b
6:  add w24, w24, #1
    b 2b
9:  mov x0, x28
    LEAVE

; Lhit(x19, w0 points): health down
Lhit:
    scvtf s0, w0
    ldr s1, [x19, #EN_HEALTH]
    fsub s1, s1, s0
    str s1, [x19, #EN_HEALTH]
    ret
; Lfireup(x19, w0 ticks): burns at least that long
Lfireup:
    ldr w9, [x19, #EN_FIRE]
    cmp w9, w0
    csel w9, w9, w0, gt
    str w9, [x19, #EN_FIRE]
    ret

; Lsound(x19, w1 id, s3 volume, s4 pitch) at the entity
Lsound:
    tbnz w1, #31, 1f
    ldr w0, [x19, #E_PF]
    tst w0, #PF_SILENT
    b.ne 1f
    ldr x0, [x19, #EN_LEVEL]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    b _lvl_sound
1:  ret
; Lburnsound(x19): Entity.lavaHurt
Lburnsound:
    str x30, [sp, #-16]!
    add x0, x19, #EN_RNG
    bl _lr_float
    LITS s3, F_0_4
    fmul s0, s0, s3
    fmov s1, #2.0
    fadd s4, s1, s0
    ADR x9, Lite
    ldr w1, [x9, #I_SBURN]
    bl Lsound
    ldr x30, [sp], #16
    ret
; Lhiss(x19): playEntityOnFireExtinguishedSound
Lhiss:
    stp x30, x19, [sp, #-32]!
    str d8, [sp, #16]
    add x0, x19, #EN_RNG
    bl _lr_float
    fmov s8, s0
    add x0, x19, #EN_RNG
    bl _lr_float
    fsub s0, s8, s0
    LITS s1, F_0_4
    fmul s0, s0, s1
    LITS s1, 0x3fcccccd             ; 1.6
    fadd s4, s1, s0
    LITS s3, 0x3f333333             ; 0.7
    ADR x9, _ent_g
    ldr w1, [x9, #G_SHISS]
    bl Lsound
    ldr d8, [sp, #16]
    ldp x30, x19, [sp], #32
    ret

; ---------------------------------------------------------------- items

; Lresists(x19) -> w0 1 when fire and lava do nothing to its stack. From the item record; a
; damage_resistant component on the stack itself is not looked at.
Lresists:
    ldr w0, [x19, #EN_STACK+SK_ITEM]
    ADR x9, _ent_g
    ldr x9, [x9, #G_ITEMS]
    ubfiz x10, x0, #6, #32
    add x9, x9, x10
    ldr w0, [x9, #IT_FLAGS]
    and w0, w0, #IF_FIRERESIST
    ret

; _itement_hurt(EN*, w1 damage type, s0 amount, x2 attacker) -> w0 1: ItemEntity.hurtServer: no cooldown. What a
; destroyed bundle or container held falls out: bundle.s
FN _itement_hurt
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x19, [sp, #16]
    stp w1, wzr, [sp, #24]
    str s0, [sp, #32]
    mov x19, x0
    bl Lresists
    cbz w0, 1f
    ADR x9, _ent_g
    ldr w10, [x9, #G_NDMG]
    ldr x9, [x9, #G_DMG]
    ldr w11, [sp, #24]
    cmp w11, w10
    b.hs 1f
    ldr w9, [x9, w11, uxtw #2]
    tst w9, #DB_FIRE
    mov w0, #0
    b.ne 9f
1:  ldr s0, [sp, #32]
    mov w9, #1
    str w9, [sp, #28]
    b Lthinghurt
; _orb_hurt(EN*, w1 damage type, s0 amount, x2 attacker) -> w0 1: ExperienceOrb.hurtServer
FN _orb_hurt
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x19, [sp, #16]
    str wzr, [sp, #28]              ; not an item
    mov x19, x0
Lthinghurt:                         ; health is an int: the result is cut
    ldr s1, [x19, #EN_HEALTH]
    fsub s1, s1, s0
    frintz s1, s1
    str s1, [x19, #EN_HEALTH]
    fcmp s1, #0.0
    b.gt 2f
    ldr w9, [sp, #28]
    cbz w9, 1f
    mov x0, x19
    bl _bdl_spill
1:  mov x0, x19
    bl _ent_remove
2:  mov w0, #1
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; _item_tick(EN*): ItemEntity.tick
FN _item_tick
    ENTER MF_SIZE
    mov x19, x0
    mov x20, sp
    add x0, x19, #EN_STACK
    bl _item_empty
    cbnz w0, Litgone
    BOXOF x19                       ; inside a block: no physics, and out to the nearest open side
    LITD d6, Leps
    DEFLATE
    STBOX x20, MF_BOX
    bl Lblocked
    mov w22, w0
    cbz w22, 1f
    bl Lescspeed
    fmov s8, s0
1:  ldr w9, [x19, #EN_AGE]
    cmp w9, #0
    cset w1, eq
    bl Lfluids
    bl Lresists                     ; Entity.baseTick's burning
    mov w25, w0
    cbz w25, 2f
    str wzr, [x19, #EN_FIRE]
2:  ldr w9, [x19, #EN_FIRE]
    cmp w9, #0
    b.le 4f
    mov w10, #20
    udiv w11, w9, w10
    msub w11, w11, w10, w9
    cbnz w11, 3f
    LITD d0, Lp1
    bl Lfeetfluid
    cmp w0, #2
    b.eq 3f
    mov w0, #1
    bl Lhit
3:  ldr w9, [x19, #EN_FIRE]
    sub w9, w9, #1
    str w9, [x19, #EN_FIRE]
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    b.le Litdead
4:  ldr d0, [x19, #E_LAVAH]
    fcmp d0, #0.0
    b.le 5f
    ldr d0, [x19, #EN_FALL]
    fmov d1, #0.5
    fmul d0, d0, d1
    str d0, [x19, #EN_FALL]
5:  mov x0, x19
    bl _ent_prev
    ldr w9, [x19, #EN_PICKUP]
    mov w10, #32767
    cmp w9, w10
    ccmp w9, #0, #4, ne
    b.le 6f
    sub w9, w9, #1
    str w9, [x19, #EN_PICKUP]

    ; buoyancy, or gravity
6:  ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    LITSD 3, F_0_1
    LITS s5, F_0_99
    ldr d4, [x19, #E_WATERH]
    fcmp d4, d3
    b.gt 61f
    LITS s5, F_0_95
    ldr d4, [x19, #E_LAVAH]
    fcmp d4, d3
    b.gt 61f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_NOGRAV
    b.ne 63f
    LITD d4, Lp04
    fsub d1, d1, d4
    b 62f
61: fcvt d5, s5
    fmul d0, d0, d5
    fmul d2, d2, d5
    LITSD 6, F_0_06
    fcmp d1, d6
    b.pl 62f
    LITSD 6, F_5EM4
    fadd d1, d1, d6
62: stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
63: cbz w22, 7f
    fmov s0, s8
    bl Lescape

    ; lying still it moves only every fourth tick
7:  mov w23, #1
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.eq 71f
    ldr d0, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    fmul d0, d0, d0
    fmul d2, d2, d2
    fadd d0, d0, d2
    LITD d1, L1em5
    fcmp d0, d1
    b.gt 71f
    ldp w9, w10, [x19, #EN_ID]
    ldr w10, [x19, #EN_AGE]
    add w9, w9, w10
    tst w9, #3
    b.eq 71f
    mov w23, #0
    cbnz w22, 8f
    bl Lslime
    b 8f
71: cbz w22, 72f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp d3, d4, [x19, #EN_VEL]
    ldr d5, [x19, #EN_VEL+16]
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    stp d0, d1, [x19, #EN_POS]
    str d2, [x19, #EN_POS+16]
    ldr w9, [x19, #EN_FLAGS]
    bic w9, w9, #(EF2_HCOLLIDE | EF2_VCOLLIDE)
    str w9, [x19, #EN_FLAGS]
    b 77f
72: mov w0, #1
    bl Lresolve
    mov w24, w0
    movi d7, #0
    bl Lstop
    ldr w26, [x19, #EN_FLAGS]
    ; slime, beds and shelf mushrooms throw it back by 0.8 of what they give the living. entities.rs vertical_bounce_velocity
    tst w26, #EF2_GROUND
    b.eq 73f
    ldr d8, [x20, #MF_WANT+8]
    LITD d9, Lp04
    fneg d0, d8
    fcmp d0, d9
    b.le 73f
    mov x0, x19
    LITS s0, F_0_2
    mov x1, #0
    bl _ent_on_pos
    tst w1, #CB_NOBOUNCE
    b.ne 73f
    bl _ent_bounce
    fcmp s0, #0.0
    b.le 73f
    LITS s1, F_0_8
    fmul s0, s0, s1
    fcvt d3, s0
    ldr d0, [x20, #MF_MOVED+8]
    fdiv d0, d0, d8                 ; portion
    LITSD 1, F_0_98
    fmov d2, #1.0
    fsub d1, d1, d2
    fmul d1, d0, d1
    fadd d1, d2, d1
    fmul d0, d0, d9
    fsub d0, d0, d8
    fmul d0, d0, d1
    fmul d0, d0, d3
    str d0, [x19, #EN_VEL+8]
73: ; the fall. item_fall.rs check_fall
    cbz w24, 74f
    bl Lclip
    ldr d0, [x19, #EN_POS+8]
    ldr d1, [x20, #MF_FROM+8]
    fsub d0, d0, d1
    fcmp d0, #0.0
    b.pl 74f
    ldr d1, [x19, #EN_FALL]
    fsub d1, d1, d0
    str d1, [x19, #EN_FALL]
74: tst w26, #EF2_INWATER
    b.eq 75f
    str xzr, [x19, #EN_FALL]
75: tst w26, #EF2_GROUND
    b.eq 76f
    ldr d0, [x19, #EN_FALL]
    fcmp d0, #0.0
    b.le 76f
    bl Lfallon
    str xzr, [x19, #EN_FALL]
76: mov x0, x19
    bl _ent_speed_factor
    fcvt d0, s0
    ldr d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    fmul d1, d1, d0
    fmul d2, d2, d0
    str d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
77: add x9, x19, #E_STUCK
    stp xzr, xzr, [x9]
    str xzr, [x9, #16]
    ADR x0, Litinside
    mov w1, #0
    bl Lcellsdo

8:  mov x0, x19
    bl _ent_bubbles
    cbz w23, 85f
    cbnz w22, 81f
    bl Lslime
81: bl Ldrag                        ; tick_settle
    LITSD 3, F_0_98
    ldp d1, d2, [x19, #EN_VEL]
    ldr d4, [x19, #EN_VEL+16]
    fmul d1, d1, d0
    fmul d2, d2, d3
    fmul d4, d4, d0
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.eq 82f
    fcmp d2, #0.0
    b.pl 82f
    fmov d3, #-0.5
    fmul d2, d2, d3
82: stp d1, d2, [x19, #EN_VEL]
    str d4, [x19, #EN_VEL+16]
85: ldr w9, [x19, #IE_LIFE]
    cmn w9, #8, lsl #12             ; -32768 stays
    cinc w9, w9, ne
    str w9, [x19, #IE_LIFE]
    mov w1, #0
    bl Lfluids

    ; Entity.applyEffectsFromBlocks unless it began below the world. item_environment.rs
    ldr x9, [x19, #EN_LEVEL]
    ldr w9, [x9, #LVL_MINY]
    sub w9, w9, #64
    scvtf d15, w9
    ldr d0, [x19, #EN_PREV+8]
    fcmp d0, d15
    b.lt Litmerge
    cbz w25, 86f
    str wzr, [x19, #EN_FIRE]
86: ldr w9, [x19, #EN_FIRE]
    cmp w9, #0
    cset w26, gt                    ; burned before
    LITD d0, Lp1
    bl Lfeetfluid
    mov w27, w0
    ADR x0, Lfirecell
    mov w1, #0
    bl Lcellsdo
    mov x28, x0
    mov w24, #0                     ; hurt by lava
    cbnz w25, 89f
    lsr x21, x28, #32               ; lava cauldrons
    cmp w27, #2
    cinc w21, w21, eq
    cbz w21, 88f
    mov w0, #300
    bl Lfireup
87: mov w24, #1
    mov w0, #4
    bl Lhit
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 88f
    subs w21, w21, #1
    b.ne 87b
88: tst w28, #CB_SOULFIRE
    mov w21, #2
    b.ne 881f
    tst w28, #CB_FIRE
    mov w21, #1
    b.eq 89f
881: mov w0, #160
    bl Lfireup
    mov w0, w21
    bl Lhit
89: tst w28, #CB_CACTUS
    b.eq 891f
    mov w0, #1
    bl Lhit
891: cmp w27, #1
    b.eq 892f
    mov x0, x19
    bl _ent_in_rain
    cbz w0, 893f
892: ldr w9, [x19, #EN_FIRE]
    cmp w9, #0
    csel w9, w9, wzr, lt
    str w9, [x19, #EN_FIRE]
893: cbz w24, 895f
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 894f
    ldr w9, [x19, #EN_AGE]
    mov w10, #10
    udiv w11, w9, w10
    msub w11, w11, w10, w9
    cbnz w11, 895f
894: bl Lburnsound
895: ldr w9, [x19, #EN_FIRE]
    cmp w9, #0
    ccmp w26, #0, #4, le
    b.eq 896f
    bl Lhiss
896: ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    b.le Litdead

Litmerge:                           ; every 2 ticks on the way to another block, else every 40
    ldr d0, [x19, #EN_POS+8]
    fcmp d0, d15
    b.lt Litgone
    ldr w9, [x19, #IE_LIFE]
    mov w10, #6000
    cmp w9, w10
    b.gt Litgone
    mov w11, #40
    mov w12, #2
.irp o, 0, 8, 16
    ldr d0, [x19, #EN_POS+\o]
    ldr d1, [x19, #EN_PREV+\o]
    frintm d0, d0
    frintm d1, d1
    fcmp d0, d1
    csel w11, w11, w12, eq
.endr
    ldr w9, [x19, #EN_AGE]
    udiv w10, w9, w11
    msub w10, w10, w11, w9
    cbnz w10, 1f
    bl Lmerge
    cbnz w0, 2f
1:  ldr w9, [x19, #IE_LIFE]
    mov w10, #6000
    cmp w9, w10
    b.ge Litgone
2:  LEAVE
Litdead:                            ; ItemStack.onDestroyed
    mov x0, x19
    bl _bdl_spill
Litgone:
    mov x0, x19
    bl _ent_remove
    LEAVE

; Lcellsdo's functions for an item. Honey slides it and keeps the fall, cobweb and powder snow hold its next move
Litinside:
    stp x30, x19, [sp, #-32]!
    mov w9, #(CB_COBWEB | CB_POWDER | CB_HONEY)
    tst w1, w9
    b.eq 9f
    mov w28, w1
    tst w28, #CB_HONEY
    b.eq 1f
    ldr x9, [x19, #EN_FALL]
    str x9, [sp, #16]
    mov x0, x19
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _ent_honey
    ldr x9, [sp, #16]
    str x9, [x19, #EN_FALL]
1:  tst w28, #CB_COBWEB
    b.eq 2f
    mov x0, x19
    fmov d0, #0.25
    LITSD 1, F_0_05
    fmov d2, d0
    bl _ent_stuck
2:  tst w28, #CB_POWDER
    b.eq 9f
    mov x0, x19
    LITSD 0, F_0_9
    fmov d1, #1.5
    fmov d2, d0
    bl _ent_stuck
9:  ldp x30, x19, [sp], #32
    ret
; all bits together, and the number of lava cauldrons from bit 32 up (the whole cell counts)
Lfirecell:
    mov w9, w1
    orr x28, x28, x9
    tst w1, #CB_LAVACAULD
    b.eq 1f
    mov x9, #1
    add x28, x28, x9, lsl #32
1:  ret

; Lage(x0 EN*) -> w0 IE_LIFE as mergeWithNeighbours sees it: this tick's step of x19 is not yet counted
Lage:
    ldr w9, [x0, #IE_LIFE]
    cmp x0, x19
    b.ne 1f
    cmn w9, #8, lsl #12
    b.eq 1f
    sub w9, w9, #1
1:  mov w0, w9
    ret
; Lmergeable(x0 EN*) -> w0 1 or 0, w1 its stack limit
Lmergeable:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    add x0, x0, #EN_STACK
    bl _item_max
    str w0, [sp, #24]
    ldr x0, [sp, #16]
    bl Lage
    ldr x10, [sp, #16]
    ldr w1, [sp, #24]
    mov w9, w0
    mov w0, #0
    cmn w9, #8, lsl #12
    b.eq 1f
    mov w11, #6000
    cmp w9, w11
    b.ge 1f
    ldr w9, [x10, #EN_PICKUP]
    mov w11, #32767
    cmp w9, w11
    b.eq 1f
    ldr w9, [x10, #EN_STACK+SK_COUNT]
    cmp w9, w1
    cset w0, lt
1:  ldp x29, x30, [sp], #32
    ret

; Lmerge(x19) -> w0 1 when its own stack went into another: ItemEntity.mergeWithNeighbours, with everything
; in its box wider by half a block, in the order they joined. item_merge.rs. The first 256 entities there.
.set MG_CAP, 256
Lmerge:
    ENTER (48 + MG_CAP*8)
    mov x0, x19
    bl Lmergeable
    cbz w0, 8f
    BOXOF x19
    fmov d6, #0.5
    fsub d0, d0, d6
    fsub d2, d2, d6
    fadd d3, d3, d6
    fadd d5, d5, d6
    STBOX sp
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    add x2, sp, #48
    mov w3, #MG_CAP
    bl _ent_in_box
    mov w21, w0
    add x20, sp, #48
1:  cbz w21, 8f
    sub w21, w21, #1
    ldr x22, [x20], #8
    cmp x22, x19
    b.eq 1b
    ldr w9, [x22, #EN_TYPE]
    ldr w10, [x19, #EN_TYPE]
    cmp w9, w10
    b.ne 1b
    ldr w9, [x22, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 1b
    ldr w9, [x22, #EN_STACK+SK_ITEM]
    ldr w10, [x19, #EN_STACK+SK_ITEM]
    cmp w9, w10
    b.ne 1b
    ldr w9, [x22, #IE_BITS]         ; the same player may take them
    ldr w10, [x19, #IE_BITS]
    eor w11, w9, w10
    tbnz w11, #1, 1b
    tbz w9, #1, 2f
    add x9, x22, #IE_TARGET
    add x10, x19, #IE_TARGET
    ldp x11, x12, [x9]
    ldp x13, x14, [x10]
    cmp x11, x13
    ccmp x12, x14, #0, eq
    b.ne 1b
2:  mov x0, x22
    bl Lmergeable
    cbz w0, 1b
    mov w23, w1
    ldr w9, [x22, #EN_STACK+SK_COUNT]
    ldr w10, [x19, #EN_STACK+SK_COUNT]
    add w9, w9, w10
    cmp w9, w23
    b.gt 1b
    add x0, x19, #EN_STACK
    add x1, x22, #EN_STACK
    bl _item_same
    cbz w0, 1b
    ldr w9, [x22, #EN_STACK+SK_COUNT]
    ldr w10, [x19, #EN_STACK+SK_COUNT]
    cmp w9, w10                     ; the smaller stack goes into the larger
    csel x24, x19, x22, lt          ; to
    csel x25, x22, x19, lt          ; from
    add x0, x24, #EN_STACK
    bl _item_max
    mov w9, #64
    cmp w0, w9
    csel w9, w0, w9, lt
    ldr w10, [x24, #EN_STACK+SK_COUNT]
    ldr w11, [x25, #EN_STACK+SK_COUNT]
    sub w9, w9, w10
    cmp w9, w11
    csel w9, w9, w11, lt
    add w10, w10, w9
    sub w11, w11, w9
    str w10, [x24, #EN_STACK+SK_COUNT]
    str w11, [x25, #EN_STACK+SK_COUNT]
    ldr w9, [x24, #EN_PICKUP]
    ldr w10, [x25, #EN_PICKUP]
    cmp w9, w10
    csel w9, w9, w10, gt
    str w9, [x24, #EN_PICKUP]
    mov x0, x24
    bl Lage
    mov w26, w0
    mov x0, x25
    bl Lage
    cmp w26, w0
    csel w9, w26, w0, lt
    cmp x24, x19
    cinc w9, w9, eq
    str w9, [x24, #IE_LIFE]
    ldr w9, [x25, #EN_STACK+SK_COUNT]
    cbnz w9, 1b
    mov x0, x25
    bl _ent_remove
    cmp x25, x19
    b.ne 1b
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; ---------------------------------------------------------------- experience orbs

; _xp_spawn(LVL*, w1 points, d0 x, d1 y, d2 z): ExperienceOrb.award: the points in orbs of vanilla's sizes.
; One that fits an orb already there only raises its count. An orb that starts inside a block stays there
; and is pushed out by its tick (vanilla looks for a free spot at once).
.section __TEXT,__const
.p2align 2
Lorbsizes: .long 2477, 1237, 617, 307, 149, 73, 37, 17, 7, 3, 1
.text
FN _xp_spawn
    ENTER
    mov x20, x0
    mov w21, w1
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    ADR x9, Lite
    ldr w9, [x9, #I_READY]
    cbnz w9, 1f
    bl _itement_init
    cbz w0, 9f
1:  cmp w21, #0
    b.le 9f
    ADR x9, Lorbsizes
2:  ldr w22, [x9], #4
    cmp w21, w22
    b.lt 2b
    sub w21, w21, w22
    add x0, x20, #LVL_RNG
    mov w1, #40
    bl _lr_bound
    mov w1, w0
    bl Lorbjoin
    cbnz w0, 1b
    mov x0, x20
    mov w1, w22
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _xp_one
    b 1b
9:  LEAVE

; Lorbjoin(x20 LVL*, w22 value, d8-d10, w1 merge id) -> w0 1 if an orb there took it. tryMergeToExisting
Lorbjoin:
    ENTER (48 + MG_CAP*8)
    mov w23, w1
    fmov d6, #0.5
    fsub d0, d8, d6
    fsub d1, d9, d6
    fsub d2, d10, d6
    fadd d3, d8, d6
    fadd d4, d9, d6
    fadd d5, d10, d6
    STBOX sp
    mov x0, x20
    mov x1, sp
    add x2, sp, #48
    mov w3, #MG_CAP
    bl _ent_in_box
    add x9, sp, #48
    ADR x10, Lite
    ldr w10, [x10, #I_TORB]
1:  cbz w0, 9f
    sub w0, w0, #1
    ldr x11, [x9], #8
    ldp w12, w13, [x11, #EN_ID]
    cmp w13, w10
    b.ne 1b
    LD2 w13, w14, x11, OE_VALUE, 4
    cmp w13, w22
    b.ne 1b
    ldr w13, [x11, #EN_FLAGS]
    tst w13, #EF2_REMOVED
    b.ne 1b
    sub w12, w12, w23
    mov w13, #40
    sdiv w15, w12, w13
    msub w12, w15, w13, w12
    cbnz w12, 1b
    adds w14, w14, #1
    b.vs 1b
    str w14, [x11, #OE_COUNT]
    str wzr, [x11, #OE_LIFE]
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; _xp_one(LVL*, w1 value, d0-d2) -> EN* or 0: one orb of that value with a random hop. add_orb
FN _xp_one
    ENTER
    mov w21, w1
    mov w1, #I_TORB
    bl Lnew
    cbz x0, 9f
    mov x19, x0
    mov w9, #1
    ST2 w21, w9, x19, OE_VALUE, 4
    add x0, x19, #EN_RNG
    bl _lr_float
    MOV32 w9, 0x43b40000            ; 360
    fmov s1, w9
    fmul s0, s0, s1
    str s0, [x19, #EN_YAW]
    str s0, [x19, #EN_PYAW]
    bl Lspread
    fadd d0, d0, d0
    str d0, [x19, #EN_VEL]
    add x0, x19, #EN_RNG
    bl _lr_double
    LITD d1, Lp2
    fmul d0, d0, d1
    fadd d0, d0, d0
    str d0, [x19, #EN_VEL+8]
    bl Lspread
    fadd d0, d0, d0
    str d0, [x19, #EN_VEL+16]
    mov x0, x19
9:  LEAVE

; Lorbmerge(x19): ExperienceOrb.scanForMerges: takes the orbs of its value around it whose id is a multiple
; of 40 away
Lorbmerge:
    ENTER (48 + MG_CAP*8)
    BOXOF x19
    fmov d6, #-0.5
    DEFLATE
    STBOX sp
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    add x2, sp, #48
    mov w3, #MG_CAP
    bl _ent_in_box
    mov w21, w0
    add x20, sp, #48
1:  cbz w21, 9f
    sub w21, w21, #1
    ldr x22, [x20], #8
    cmp x22, x19
    b.eq 1b
    ldp w9, w10, [x22, #EN_ID]
    ldp w11, w12, [x19, #EN_ID]
    cmp w10, w12
    b.ne 1b
    sub w9, w9, w11
    mov w10, #40
    sdiv w11, w9, w10
    msub w9, w11, w10, w9
    cbnz w9, 1b
    ldr w9, [x22, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 1b
    LD2 w9, w10, x22, OE_VALUE, 4
    LD2 w11, w12, x19, OE_VALUE, 4
    cmp w9, w11
    b.ne 1b
    adds w10, w10, w12
    b.vs 1b
    str w10, [x19, #OE_COUNT]
    ldr w9, [x22, #OE_LIFE]
    ldr w10, [x19, #OE_LIFE]
    cmp w9, w10
    csel w9, w9, w10, lt
    str w9, [x19, #OE_LIFE]
    mov x0, x22
    bl _ent_remove
    b 1b
9:  LEAVE

; Ltaker(x0 LVL*) -> x0 PL* of the local player when they are there, alive and no spectator, else 0. Leaf.
Ltaker:
    ADR x9, _ent_g
    ldr x10, [x9, #G_PLEVEL]
    cmp x10, x0
    ldp x0, x11, [x9, #G_PLAYER]
    csel x0, x0, xzr, eq
    cbz x0, 1f
    cbz x11, 1f
    ldr w10, [x9, #G_PFLAGS]
    tst w10, #EPF_SPECTATOR
    csel x0, x0, xzr, eq
    ldr s0, [x11, #VT_HEALTH]
    fcmp s0, #0.0
    csel x0, x0, xzr, gt
1:  ret

; _orb_tick(EN*): ExperienceOrb.tick
FN _orb_tick
    ENTER MF_SIZE
    mov x19, x0
    mov x20, sp
    ldr w9, [x19, #EN_AGE]
    mov w10, #20
    udiv w11, w9, w10
    msub w11, w11, w10, w9
    cbnz w11, 1f
    bl Lorbmerge
    ; followNearbyPlayer: keeps the player up to 8 blocks away, finds one below 8. xp_orb_targeting.rs
1:  ldr x0, [x19, #EN_LEVEL]
    bl Ltaker
    mov x22, #0
    cbz x0, 2f
    ldp d8, d9, [x0, #PL_POS]
    ldr d10, [x0, #PL_POS+16]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fsub d0, d8, d0
    fsub d1, d9, d1
    fsub d2, d10, d2
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    mov w9, #64
    scvtf d1, w9
    ldr x22, [x19, #EN_TARGET]
    fcmp d0, d1
    cset w9, mi
    csel x22, x22, xzr, ls
    orr w22, w22, w9
    ldr s0, [x0, #PL_EYE]           ; the middle of the way to the eyes
    fcvt d0, s0
    fmov d1, #0.5
    fmul d0, d0, d1
    fadd d9, d9, d0
2:  str x22, [x19, #EN_TARGET]
    ldr w23, [x19, #EN_AGE]
    mov x0, x19
    bl _ent_prev
    mov x0, x19
    bl _ent_fluids
    ldr w26, [x19, #EN_FLAGS]
    tst w26, #EF2_INWATER
    b.eq 3f
    str xzr, [x19, #EN_FALL]
3:  ldr w9, [x19, #EN_FIRE]         ; burning
    cmp w9, #0
    b.le 5f
    mov w10, #20
    udiv w11, w9, w10
    msub w11, w11, w10, w9
    cbnz w11, 4f
    ubfx w11, w26, #5, #1           ; EF2_INLAVA: not in lava after the first tick
    cmp w23, #0
    csel w11, w11, wzr, gt
    cbnz w11, 4f
    mov w0, #1
    bl Lhit
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 99f
    ldr w9, [x19, #EN_FIRE]
4:  sub w9, w9, #1
5:  cmp w9, #0
    csel w9, w9, wzr, gt
    str w9, [x19, #EN_FIRE]
    BOXOF x19
    STBOX x20, MF_BOX
    bl Lblocked
    mov w24, w0
    ldr w9, [x19, #E_PF]
    tst w9, #PF_EYEW
    b.eq 6f
    ldp d0, d1, [x19, #EN_VEL]      ; setUnderwaterMovement
    ldr d2, [x19, #EN_VEL+16]
    LITSD 3, F_0_99
    fmul d0, d0, d3
    fmul d2, d2, d3
    LITSD 3, F_5EM4
    fadd d1, d1, d3
    LITSD 3, F_0_06
    fminnm d1, d1, d3
    stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
    b 7f
6:  cbnz w24, 7f
    tst w26, #EF2_NOGRAV
    b.ne 7f
    ldr d0, [x19, #EN_VEL+8]
    LITD d1, Lp03
    fsub d0, d0, d1
    str d0, [x19, #EN_VEL+8]
7:  movi d0, #0
    bl Lfeetfluid
    cmp w0, #2
    b.ne 8f
    bl Ltoss                        ; lava throws it back out
    str d0, [x19, #EN_VEL]
    LITSD 0, F_0_2
    str d0, [x19, #EN_VEL+8]
    bl Ltoss
    str d0, [x19, #EN_VEL+16]
8:  cbz w22, 81f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fmov d3, #8.0
    fsub d0, d8, d0
    fsub d1, d9, d1
    fsub d2, d10, d2
    fdiv d0, d0, d3
    fdiv d1, d1, d3
    fdiv d2, d2, d3
    fmul d3, d0, d0
    fmul d4, d1, d1
    fmul d5, d2, d2
    fadd d3, d3, d4
    fadd d3, d3, d5
    fsqrt d3, d3                    ; length
    fmov d4, #1.0
    fsub d4, d4, d3                 ; power
    fcmp d4, #0.0
    b.le 82f
    LITD d5, Lfoot
    fcmp d3, d5
    b.le 82f
    fmul d4, d4, d4
    LITD d5, Lp1
.irp p, 0, 1, 2
    fdiv d\p, d\p, d3
    fmul d\p, d\p, d4
    fmul d\p, d\p, d5
.endr
    ldp d3, d4, [x19, #EN_VEL]
    ldr d5, [x19, #EN_VEL+16]
    fadd d0, d3, d0
    fadd d1, d4, d1
    fadd d2, d5, d2
    stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
    b 82f
81: cbz w24, 82f                    ; stuck, and still stuck after this move: to the nearest open side
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    BOXAT x19, d0, d1, d2
    ldp d16, d17, [x19, #EN_VEL]
    ldr d18, [x19, #EN_VEL+16]
    fadd d0, d0, d16
    fadd d1, d1, d17
    fadd d2, d2, d18
    fadd d3, d3, d16
    fadd d4, d4, d17
    fadd d5, d5, d18
    STBOX x20, MF_BOX
    bl Lblocked
    cbz w0, 82f
    bl Lescspeed
    bl Lescape

82: mov w0, #0
    bl Lresolve
    LITD d7, L1em5
    bl Lstop
    bl Lclip                        ; the fall. ordered_tick.rs orb_moved
    ldr w26, [x19, #EN_FLAGS]
    tst w26, #EF2_INWATER
    b.ne 83f
    ldr d0, [x20, #MF_MOVED+8]
    fcmp d0, #0.0
    b.pl 83f
    fcvt s0, d0
    fcvt d0, s0
    ldr d1, [x19, #EN_FALL]
    fsub d1, d1, d0
    str d1, [x19, #EN_FALL]
83: tst w26, #EF2_GROUND
    b.eq 84f
    ldr d0, [x19, #EN_FALL]
    fcmp d0, #0.0
    b.le 84f
    bl Lfallon
    str xzr, [x19, #EN_FALL]
84: mov x0, x19
    bl _ent_bubbles
    ADR x0, Lorbcell                ; lava, lava cauldrons, cactus
    mov w1, #0
    bl Lcellsdo
    mov x28, x0
    tst x28, #(1 << 32)
    b.eq 85f
    mov w0, #300
    bl Lfireup
85: and w27, w28, #0xffff
86: cbz w27, 87f
    sub w27, w27, #1
    mov w0, #4
    bl Lhit
    bl Lburnsound
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    b.gt 86b
    b 99f
87: tst x28, #(1 << 32)
    b.eq 88f
    mov x0, x19
    bl _ent_in_rain
    cbz w0, 88f
    str wzr, [x19, #EN_FIRE]
88: ubfx w0, w28, #16, #16
    bl Lhit
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 99f
    bl Ldrag
    ldp d1, d2, [x19, #EN_VEL]
    ldr d3, [x19, #EN_VEL+16]
    fmul d1, d1, d0
    fmul d2, d2, d0
    fmul d3, d3, d0
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.eq 89f
    ldr d4, [x20, #MF_WANT+8]
    LITD d5, Lp03
    fneg d5, d5
    fcmp d4, d5
    b.pl 89f
    fneg d4, d4
    LITD d5, Lp4
    fmul d2, d4, d5
89: stp d1, d2, [x19, #EN_VEL]
    str d3, [x19, #EN_VEL+16]
    ldr w9, [x19, #OE_LIFE]
    add w9, w9, #1
    str w9, [x19, #OE_LIFE]
    mov w10, #6000
    cmp w9, w10
    b.ge 99f
    ldr x9, [x19, #EN_LEVEL]        ; Entity.checkBelowWorld
    ldr w9, [x9, #LVL_MINY]
    sub w9, w9, #64
    scvtf d0, w9
    ldr d1, [x19, #EN_POS+8]
    fcmp d1, d0
    b.lt 99f
    LEAVE
99: mov x0, x19
    bl _ent_remove
    LEAVE

; Ltoss(x19) -> d0 (f - f) * 0.2 of two floats, as f32
Ltoss:
    stp x30, x19, [sp, #-32]!
    str d8, [sp, #16]
    add x0, x19, #EN_RNG
    bl _lr_float
    fmov s8, s0
    add x0, x19, #EN_RNG
    bl _lr_float
    fsub s0, s8, s0
    LITS s1, F_0_2
    fmul s0, s0, s1
    fcvt d0, s0
    ldr d8, [sp, #16]
    ldp x30, x19, [sp], #32
    ret

; Lcellsdo's function for an orb: x28 = lava contacts | cactuses << 16 | (a lava cauldron) << 32
Lorbcell:
    str x30, [sp, #-16]!
    tst w1, #CB_CACTUS
    b.eq 1f
    add x28, x28, #16, lsl #12
1:  tst w1, #CB_LAVACAULD
    b.eq 2f
    add x28, x28, #1
    orr x28, x28, #(1 << 32)
2:  bl Lfluid
    cmp w0, #2
    b.ne 9f
    ldrb w9, [x9, #ST_FLEVEL]       ; down to the surface: amount / 9, or the whole cell under more lava
    and w9, w9, #15
    scvtf s0, w9
    fmov s1, #9.0
    fdiv s0, s0, s1
    str s0, [sp, #8]
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w24
    add w2, w25, #1
    mov w3, w26
    bl _lvl_get
    bl Lfluid
    ldr s0, [sp, #8]
    fmov s1, #1.0
    cmp w0, #2
    fcsel s0, s1, s0, eq
    fcvt d0, s0
    scvtf d1, w25
    fadd d0, d1, d0
    ldr d1, [x19, #EN_POS+8]
    fcmp d1, d0
    b.pl 9f
    add x28, x28, #1
9:  ldr x30, [sp], #16
    ret

; ---------------------------------------------------------------- picking up

; _itement_pop(const EN*): _take_pop: the sound of whatever is picked up, at the thing (handleTakeItemEntity, with the
; listener's own random)
FN _itement_pop
    ENTER
    mov x19, x0
    ADR x23, Lite
    add x0, x23, #I_CRNG
    bl _lr_float
    fmov s8, s0
    add x0, x23, #I_CRNG
    bl _lr_float
    fsub s0, s8, s0
    ldr w9, [x19, #EN_TYPE]
    ldr w10, [x23, #I_TORB]
    cmp w9, w10
    b.eq 1f
    LITS s1, 0x3fb33333             ; 1.4
    fmov s2, #2.0
    LITS s3, F_0_2
    ldr w1, [x23, #I_SPICK]
    b 2f
1:  LITS s1, 0x3eb33333             ; 0.35
    LITS s2, 0x3f666666             ; 0.9
    LITS s3, 0x3dcccccd             ; 0.1
    ldr w1, [x23, #I_SORB]
2:  fmul s0, s0, s1
    fadd s4, s0, s2
    tbnz w1, #31, 9f
    ldr x0, [x19, #EN_LEVEL]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _lvl_sound
9:  LEAVE

; _itement_pickups(LVL*): what the local player touches goes into the inventory, and one orb of those they
; touch into their experience. Once a tick after _ent_tick_all. item_entities.rs tick_experience,
; item_picked_up.rs native_player_pickups, native_item_entity_refs.rs host_take_orb. Mending is missing.
.set PU_CAP, 512
FN _itement_pickups
    ENTER (64 + PU_CAP*8)
    mov x20, x0
    ADR x23, Lite
    ldr w9, [x23, #I_READY]
    cbz w9, 9f
    ldr w9, [x23, #I_XPDELAY]
    subs w9, w9, #1
    csel w9, w9, wzr, gt
    str w9, [x23, #I_XPDELAY]
    mov x0, x20
    bl Ltaker
    cbz x0, 9f
    mov x24, x0
    ADR x25, _ent_g
    bl Lplayerbox                   ; wider by (1, 0.5, 1)
    fmov d6, #1.0
    fmov d7, #0.5
    fsub d0, d0, d6
    fsub d1, d1, d7
    fsub d2, d2, d6
    fadd d3, d3, d6
    fadd d4, d4, d7
    fadd d5, d5, d6
    STBOX sp
    mov x0, x20
    mov x1, sp
    add x2, sp, #64
    mov w3, #PU_CAP
    bl _ent_in_box
    mov w21, w0
    add x22, sp, #64
    mov w26, #0                     ; orbs, gathered at the start of the list
    mov w27, #0
1:  cmp w27, w21
    b.hs 5f
    ldr x19, [x22, w27, uxtw #3]
    add w27, w27, #1
    ldp w9, w10, [x23, #I_TITEM]
    ldr w11, [x19, #EN_TYPE]
    cmp w11, w10
    b.ne 2f
    str x19, [x22, w26, uxtw #3]
    add w26, w26, #1
    b 1b
2:  cmp w11, w9
    b.ne 1b
    ldr w9, [x19, #EN_FLAGS]
    MOV32 w10, (EF2_REMOVED | EF2_REMOTE)
    tst w9, w10
    b.ne 1b
    ldr w9, [x19, #EN_PICKUP]
    cbnz w9, 1b
    ldr w9, [x19, #IE_BITS]
    tbz w9, #1, 3f
    ADR x9, _itement_uuid
    ldp x10, x11, [x9]
    add x9, x19, #IE_TARGET
    ldp x12, x13, [x9]
    cmp x10, x12
    ccmp x11, x13, #0, eq
    b.ne 1b
3:  ldr x0, [x25, #G_INV]
    cbz x0, 1b
    ldp w28, w9, [x19, #EN_STACK]
    stp w28, w9, [sp, #48]
    ADR x0, it_was
    add x1, x19, #EN_STACK
    bl _item_copy
    ldr x0, [x25, #G_INV]
    add x1, x19, #EN_STACK
    bl _inv_add
    cbnz w0, 4f
    ldr w9, [x25, #G_PFLAGS]        ; part of it at most: the rest stays, without a sound
    tst w9, #EPF_CREATIVE
    b.ne 4f
    ADR x0, it_was
    bl _item_clear
    b 1b
4:  ADR x28, it_was                 ; it flies to who took it, as it was
    TAKENME x19, x28
    mov x0, x28
    bl _item_clear
    ADR x9, _itement_taken
    ldr x9, [x9]
    cbz x9, 41f
    mov x0, x19
    ldp w1, w2, [sp, #48]
    blr x9
41: add x0, x23, #I_CRNG
    bl _lr_float
    fmov s8, s0
    add x0, x23, #I_CRNG
    bl _lr_float
    fsub s0, s8, s0
    LITS s1, 0x3fb33333             ; 1.4
    fmul s0, s0, s1
    fmov s1, #2.0
    fadd s4, s0, s1
    LITS s3, F_0_2
    ldr w1, [x23, #I_SPICK]
    tbnz w1, #31, 42f
    mov x0, x20
    ldp d0, d1, [x24, #PL_POS]
    ldr d2, [x24, #PL_POS+16]
    bl _lvl_sound
42: mov x0, x19
    bl _ent_remove
    b 1b

5:  cbz w26, 9f                     ; one of the orbs, drawn even while the last one still counts
    add x0, x23, #I_PRNG
    mov w1, w26
    bl _lr_bound
    ldr w9, [x23, #I_XPDELAY]
    cbnz w9, 9f
    ldr x19, [x22, w0, uxtw #3]
    ldr w9, [x19, #EN_FLAGS]
    MOV32 w10, (EF2_REMOVED | EF2_REMOTE)
    tst w9, w10
    b.ne 9f
    mov w9, #2
    str w9, [x23, #I_XPDELAY]
    TAKENME x19
    add x0, x23, #I_CRNG
    bl _lr_float
    fmov s8, s0
    add x0, x23, #I_CRNG
    bl _lr_float
    fsub s0, s8, s0
    LITS s1, 0x3eb33333             ; 0.35
    fmul s0, s0, s1
    LITS s1, F_0_9
    fadd s4, s0, s1
    LITS s3, F_0_1
    ldr w1, [x23, #I_SORB]
    bl Lsound
    ADR x9, _itement_taken
    ldr x9, [x9]
    cbz x9, 6f
    mov x0, x19
    mov w1, #0
    mov w2, #1
    blr x9
6:  ldr w1, [x19, #OE_VALUE]
    cmp w1, #0
    b.le 7f
    ldr x0, [x25, #G_VIT]
    bl _vit_xp_add
7:  ldr w9, [x19, #OE_COUNT]
    subs w9, w9, #1
    str w9, [x19, #OE_COUNT]
    b.gt 9f
    mov x0, x19
    bl _ent_remove
9:  LEAVE

; Lplayerbox() -> d0-d5 the local player's box; as in entity.s. Leaf.
Lplayerbox:
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLAYER]
    ldp d16, d17, [x9, #PL_POS]
    ldr d18, [x9, #PL_POS+16]
    LITSD 6, F_0_6
    fmov d7, #0.5
    fmul d6, d6, d7
    PLHEIGHT s7, x9
    fcvt d7, s7
    fsub d0, d16, d6
    fmov d1, d17
    fsub d2, d18, d6
    fadd d3, d16, d6
    fadd d4, d17, d7
    fadd d5, d18, d6
    ret

; ---------------------------------------------------------------- falling blocks

; Lkind(w0 state) -> w0 K_*, w1 its block, w2 I_LINK's value. Leaf.
Lkind:
    ADR x9, _ent_g
    ldr x9, [x9, #G_STATES]
    mov w10, #ST_SIZE
    umaddl x9, w0, w10, x9
    ldrh w1, [x9, #ST_BLOCK]
    ADR x9, Lite
    ldp x9, x10, [x9, #I_KINDS]
    ldrb w0, [x9, w1, uxtw]
    ldr w2, [x10, w1, uxtw #2]
    ret

; _fall_spawn(LVL*, w1 x, w2 y, w3 z, w4 state, s0 damage per block or -1) -> EN* or 0: a falling block at
; that cell, the signature of _blk_fx's FALL hook. The caller has taken the block away.
FN _fall_spawn
    ENTER
    mov w21, w4
    fmov s8, s0
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    mov w1, #I_TFALL
    bl Lnew
    cbz x0, 9f
    mov x19, x0
    str wzr, [x19, #EN_HEALTH]
    mov w22, #FB_DROP
    fcmp s8, #0.0
    b.lt 1f
    b.vs 1f
    orr w22, w22, #FB_HURT
    str s8, [x19, #FE_PER]
1:  mov w9, #40
    str w9, [x19, #FE_MAX]
    str w21, [x19, #FE_STATE]
    mov w0, w21
    bl Lkind
    cmp w0, #K_BRUSH                ; BrushableBlock: breaks where it lands
    orr w9, w22, #FB_CANCEL
    csel w22, w9, w22, eq
    str w22, [x19, #FE_BITS]
    mov x0, x19
9:  LEAVE

; Ldropblock(x19, d0-d2): its block as an item, unless it drops nothing or entity drops are off
Ldropblock:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp d0, d1, [sp, #16]
    ldr w9, [x19, #FE_BITS]
    tbz w9, #0, 1f
    ADR x9, _ie_nodrops             ; entity_drops off
    ldr w10, [x9]
    cbnz w10, 1f
    ldr w0, [x19, #FE_STATE]
    bl Lkind
    ADR x9, _ent_g
    ldr x9, [x9, #G_BLOCKS]
    mov w10, #BK_SIZE
    umaddl x9, w1, w10, x9
    ldrh w9, [x9, #BK_ITEM]
    cbz w9, 1f
    mov w10, #1
    stp w9, w10, [sp, #32]
    str xzr, [sp, #40]
    stp xzr, xzr, [sp, #48]
    ldr x0, [x19, #EN_LEVEL]
    add x1, sp, #32
    ldp d0, d1, [sp, #16]
    bl _ent_drop
1:  ldp x29, x30, [sp], #64
    ret

; _fall_tick(EN*): FallingBlockEntity.tick. falling_blocks.rs fall_step
FN _fall_tick
    ENTER MF_SIZE
    mov x19, x0
    mov x20, sp
    ldr w0, [x19, #FE_STATE]
    bl Lflags
    tst w0, #SF_AIR
    b.ne 99f
    mov x0, x19
    bl _ent_prev
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_NOGRAV
    b.ne 1f
    ldr d0, [x19, #EN_VEL+8]
    LITD d1, Lp04
    fsub d0, d0, d1
    str d0, [x19, #EN_VEL+8]
1:  mov w0, #0
    bl Lresolve
    movi d7, #0
    bl Lstop
    ADR x0, Lfallcell               ; cobwebs hold it, bubble columns push it
    mov w1, #1
    bl Lcellsdo
    mov x0, x19
    bl _ent_bubbles
    ; the fall
    ldr d8, [x20, #MF_MOVED+8]
    ldr w9, [x19, #E_PF]
    tst w9, #PF_TOUCHW
    b.ne 3f
    ldr d0, [x19, #EN_FALL]
    fcmp d0, #0.0
    b.gt 2f
    fcmp d8, #0.0
    b.pl 3f
2:  mov x0, x19
    add x1, x20, #MF_FROM
    bl _ent_break_fall
3:  ldr d0, [x19, #EN_FALL]
    fcmp d8, #0.0
    b.pl 4f
    fsub d0, d0, d8
4:  ldr w9, [x19, #E_PF]
    tst w9, #PF_TOUCHW
    movi d1, #0
    fcsel d0, d0, d1, eq
    str d0, [x19, #EN_FALL]
    ldr w26, [x19, #EN_FLAGS]
    ands w26, w26, #EF2_GROUND
    b.eq 5f
    fcmp d0, #0.0
    b.le 41f
    bl Lfallon
    ldr d0, [x19, #EN_FALL]
    bl Limpact
41: str xzr, [x19, #EN_FALL]
5:  ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w22, d0
    fcvtms w23, d1
    fcvtms w24, d2
    ; concrete powder lands in water as on the ground, and a fast one in the first water source on its way
    mov w25, #0
    ldr w0, [x19, #FE_STATE]
    bl Lkind
    cmp w0, #K_CONCRETE
    b.ne 6f
    movi d0, #0
    bl Lfeetfluid
    cmp w0, #1
    cset w25, eq
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fmov d1, #1.0
    fcmp d0, d1
    b.le 6f
    ldr d0, [x19, #EN_PREV+8]       ; Level.clip down one column
    fcvtms w27, d0
51: cmp w27, w23
    b.lt 6f
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w22
    mov w2, w27
    mov w3, w24
    bl _lvl_get
    bl Lfluid
    ldrb w9, [x9, #ST_FLEVEL]
    cmp w0, #1
    ccmp w9, #8, #0, eq
    b.eq 52f
    sub w27, w27, #1
    b 51b
52: mov w23, w27
    mov w25, #1
6:  orr w9, w26, w25
    cbnz w9, 7f
    ldr w9, [x19, #EN_AGE]
    mov w10, #600
    cmp w9, w10
    b.gt 61f
    cmp w9, #100
    b.le 8f
    ldr x10, [x19, #EN_LEVEL]
    ldp w11, w12, [x10]             ; LVL_MINY, LVL_HEIGHT
    add w12, w12, w11
    cmp w23, w11
    b.le 61f
    cmp w23, w12
    b.lt 8f
61: ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl Ldropblock
    b 99f
7:  ldr x0, [x19, #EN_LEVEL]
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl _ent_block
    tst w1, #CB_MOVING
    b.ne 71f
    bl Lland
    b 99f
71: ldp d0, d1, [x19, #EN_VEL]      ; a moving piston is there: it bounces and falls on
    ldr d2, [x19, #EN_VEL+16]
    LITD d3, Lp7
    fmov d4, #-0.5
    fmul d0, d0, d3
    fmul d1, d1, d4
    fmul d2, d2, d3
    stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
8:  ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    LITSD 3, F_0_98
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
    LEAVE
99: mov x0, x19
    bl _ent_remove
    LEAVE

Lfallcell:
    tst w1, #CB_COBWEB
    b.eq 1f
    mov x0, x19
    fmov d0, #0.25
    LITSD 1, F_0_05
    fmov d2, d0
    b _ent_stuck
1:  ret

; Limpact(x19, d0 blocks fallen): FallingBlockEntity.causeFallDamage: hurts the living in its box and wears an
; anvil down. falling_block.rs impact, falling_damage.rs falling_block_impact
Limpact:
    ENTER (48 + MG_CAP*8)
    ldr w9, [x19, #FE_BITS]
    tst w9, #FB_HURT
    b.eq 9f
    fmov d1, #1.0
    fsub d0, d0, d1
    fcvtps w21, d0
    tbnz w21, #31, 9f
    scvtf s0, w21
    ldr s1, [x19, #FE_PER]
    fmul s0, s0, s1
    fcvtms w9, s0
    ldr w10, [x19, #FE_MAX]
    cmp w9, w10
    csel w9, w9, w10, lt
    cmp w9, #0
    b.le 9f
    scvtf s8, w9
    ldr w0, [x19, #FE_STATE]
    bl Lkind
    mov w22, w0
    mov w23, w1
    mov w24, w2
    ADR x9, Lite
    ldp w25, w10, [x9, #I_DBLOCK]
    ldr w11, [x9, #I_DSTAL]
    cmp w22, #K_ANVIL
    csel w25, w10, w25, eq
    sub w10, w22, #K_DRIPSTONE
    cmp w10, #K_ICICLE - K_DRIPSTONE
    csel w25, w11, w25, ls
    BOXOF x19
    STBOX sp
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    add x2, sp, #48
    mov w3, #MG_CAP
    bl _ent_in_box
    mov w26, w0
    add x27, sp, #48
1:  cbz w26, 2f
    sub w26, w26, #1
    ldr x0, [x27], #8
    ldr s0, [x0, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 1b
    mov w1, w25
    fmov s0, s8
    mov x2, x19
    bl _ent_hurt
    b 1b
2:  ldr x0, [x19, #EN_LEVEL]
    bl Ltaker
    cbz x0, 3f
    bl Lplayerbox
    add x9, sp, #48
    STBOX x9
    mov x10, sp
    MISS x9, x10, 3f
    ADR x9, _ent_g
    ldr x0, [x9, #G_VIT]
    mov w1, w25
    fmov s0, s8
    mov x2, x19
    bl _vit_hurt
3:  cmp w22, #K_ANVIL
    b.ne 9f
    add x0, x19, #EN_RNG
    bl _lr_float
    LITS s1, F_0_05
    scvtf s2, w21
    fmul s2, s2, s1
    fadd s1, s1, s2
    fcmp s0, s1
    b.pl 9f
    tbnz w24, #31, 4f
    ADR x9, _ent_g                  ; the same facing of the next anvil
    ldr x9, [x9, #G_BLOCKS]
    mov w10, #BK_SIZE
    umaddl x9, w23, w10, x9
    ldr w10, [x9, #BK_FIRST]
    ldr w9, [x19, #FE_STATE]
    sub w9, w9, w10
    add w9, w9, w24
    str w9, [x19, #FE_STATE]
    b 9f
4:  ldr w9, [x19, #FE_BITS]
    orr w9, w9, #FB_CANCEL
    str w9, [x19, #FE_BITS]
9:  LEAVE

; Lland(x19, w22-w24 cell, w25 1 = stuck in water): puts the block there or drops it.
; level/falling.rs falling_block_landed, falling_damage.rs finish_falling_block. A block entity's saved
; data (TileEntityData) is not carried.
.section __TEXT,__const
.p2align 2
Lbreakevent: .long 0, 0, 1029, 1045, 1052, 1055, 0   ; level event by K_*
.text
Lland:
    ENTER
    ldr w21, [x19, #FE_STATE]
    ldr x20, [x19, #EN_LEVEL]
    mov w0, w21
    bl Lkind
    mov w26, w0
    mov w27, w2
    ldr w9, [x19, #FE_BITS]
    tst w9, #FB_CANCEL
    b.eq 1f
    mov w1, #2001                   ; Fallable.onBrokenAfterFall and nothing else
    mov w5, w21
    cmp w26, #K_BRUSH
    b.eq Llandevent
    b Lbreakev

1:  mov x0, x20
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl _lvl_get
    mov w28, w0                     ; what is there now
    bl Lflags
    tst w0, #SF_REPLACEABLE
    b.eq 7f
    mov x0, x20                     ; FallingBlock.isFree below: it would only fall on
    mov w1, w22
    sub w2, w23, #1
    mov w3, w24
    bl _ent_block
    tst w1, #(CB_FIRE | CB_SOULFIRE)
    b.ne 2f
    bl Lflags
    MOV32 w9, (SF_AIR | SF_REPLACEABLE)
    tst w0, w9
    b.eq 3f
2:  cmp w26, #K_CONCRETE
    ccmp w25, #0, #4, eq
    b.eq 7f
3:  ADR x9, _itement_survive
    ldr x9, [x9]
    cbz x9, 4f
    mov x0, x20
    mov w1, w22
    mov w2, w23
    mov w3, w24
    mov w4, w21
    blr x9
    cbz w0, 7f
4:  mov w0, w28
    bl Lfluid
    mov w28, w0
    mov w4, w21
    cmp w28, #1
    b.ne 5f
    mov w0, w21
    CSTR x1, "waterlogged"
    CSTR x2, "true"
    bl _st_with
    mov w4, w0
5:  bl Lput
    tbnz w0, #31, 7f
    cmp w26, #K_ANVIL
    b.ne 6f
    mov w1, #1031                   ; AnvilBlock.onLand
    mov w5, #0
    b Llandevent
6:  cmp w26, #K_CONCRETE
    b.ne 9f
    tbnz w27, #31, 9f
    cmp w28, #1
    b.eq 61f
    bl Ltouchwater
    cbz w0, 9f
61: mov w4, w27
    bl Lput
    b 9f

7:  ldr w9, [x19, #FE_BITS]         ; no room for it
    tbz w9, #0, 9f
    ADR x9, _ie_nodrops             ; entity_drops off
    ldr w9, [x9]
    cbnz w9, 9f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl Ldropblock
Lbreakev:
    ADR x9, Lbreakevent
    ldr w1, [x9, w26, uxtw #2]
    cbz w1, 9f
    mov w5, #0
Llandevent:                         ; w1 event, w5 data; a silent one makes none of its own
    ldr w9, [x19, #E_PF]
    tst w9, #PF_SILENT
    mov w10, #2001
    ccmp w1, w10, #4, ne
    b.ne 9f
    mov x0, x20
    mov w2, w22
    mov w3, w23
    mov w4, w24
    bl _lvl_event
9:  LEAVE

; Lput(x20 LVL*, w22-w24 cell, w4 state) -> w0 negative when nothing changed
Lput:
    mov x0, x20
    mov w1, w22
    mov w2, w23
    mov w3, w24
    mov w5, #UPD_ALL
    b _blk_set

; Ltouchwater(x20, w22-w24) -> w0 1: ConcretePowderBlock.touchesLiquid: water above or beside with an open
; face towards the cell. shapes.rs concrete_touches_liquid
.section __TEXT,__const
.p2align 2
Lfivesides: .long 0,1,0, 0,0,-1, 0,0,1, -1,0,0, 1,0,0    ; directions 1 to 5
.text
Ltouchwater:
    ENTER
    ADR x21, Lfivesides
    mov w26, #1
1:  ldp w1, w2, [x21], #8
    ldr w3, [x21], #4
    add w1, w1, w22
    add w2, w2, w23
    add w3, w3, w24
    mov x0, x20
    bl _lvl_get
    bl Lfluid
    ldrb w9, [x9, #ST_STURDY]
    cmp w0, #1
    b.ne 2f
    eor w10, w26, #1                ; the face that looks back
    lsr w9, w9, w10
    tbnz w9, #0, 2f
    mov w0, #1
    LEAVE
2:  add w26, w26, #1
    cmp w26, #6
    b.lo 1b
    mov w0, #0
    LEAVE
