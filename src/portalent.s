; Items, mobs, boats, carts and projectiles through Nether portals and through those of the End. Who leaves waits as NBT in a list, which is
; Horizon's data/horizon_portal_arrivals.dat, until its exit's chunks are lit. For that _dim_pump loads the dimension, and it stays loaded.
; Main thread. docs/PARITY-dimension.md has the rest.
;   _pe_open(LVL*): a world was opened and this is its first level: before _ew_open. Finishes the saves of its other dimensions that were
;       cut short, then reads the list. Again for a world that is open: nothing. -> 0, or -1: one of them cannot be finished now
;   _pe_close(): no world is open any more.
;   _pe_tick(LVL*): once a tick of each level of an own world, before its entities move: who stands in a portal leaves, who waits for this
;       level lands, and the chunks of who cannot land yet are asked for (TKK_WAIT)
;       Who goes through an End gateway stays in the level. Items, mobs, boats and carts wait in it, alive, until the exit's chunks are lit;
;       an ender pearl is on the list like somebody for another dimension. Both leave a ticket where they come out
;   _pe_late(LVL*) -> 0: the end of a tick: who has left for this level since it ticked lands as well (addDuringTeleport)
;   _pe_want() -> w0 bit d: somebody waits for dimension d. Not those we cannot let in: they stay in the file and hold nothing
;   _pe_flew(EN*): an ender pearl has moved and goes on: ThrownEnderpearl.tick's ticket. Its chunk ticks for 40 ticks, asked for anew after 39
;       and in every new chunk, as long as who threw it plays here, so that it goes on when they are elsewhere
;   _pe_pearl(EN*) -> x0: the player's ender pearl has landed in the level in place. 1 he goes there within it; 0 not at all: he is dead or
;       asleep, or cannot come (isAllowedToTeleportOwner); else const f64[3]: there he is, in another dimension, and he comes to EN_PREV
;       between this tick and the next, where it hurts him (_dim_hurt). A pearl that has just come out of a portal keeps him out of them
;   _pe_count() -> w0 how many wait
;   _dim_send(EN*, const DT*) -> 0, or -1 and nothing happened: to that very place in another dimension, with who rides it (/tp). DT_KIND is
;       not read; DT_YAW and DT_PITCH are how it looks there, DT_VEL its speed. It leaves what it rides, and the EN* is gone after a 0.
;       -1: the player rides it, the dimension is the same or closed, a kind that is never saved, the dragon, or no own world is open
; The list goes to disk in the same batch as the entities (_ew_batch_fn), so everybody is there exactly once, whenever the game ends.
; E_PCOOL (entity.s) is Entity.portalCooldown: ticks until a portal takes it again.
; Rules: horizon-client/src/game/blocks/nether_portal.rs, src/nether_portal.rs, game/entities/entity.rs below reference/horizon/crates.
; There a portal is noted after the move and taken before the next one, with a transition time of 0. Here both happen before the move.
; Into the End they arrive on the platform, which is made again for each of them, a block higher than players and facing west; out of
; it on top of the column of the world's spawn, turned by its angles. An ender pearl may leave the End whoever threw it: we have no
; credits, and Horizon asks for them only on a server.
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.include "blk.inc"
.include "portal.inc"
.include "advance.inc"

; nbt.s
.set NW_BUF, 0
.set NW_LEN, 8
.set NW_SIZE, 32
.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_ELEM, 24
.set NV_SIZE, 48
.set NI_SIZE, 32
.set TAG_INT, 3
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set MAX_NBT, 256 << 20
; projectile.s, stand.s, animal_land.s
.set PJ_FLAGS, EN_EXTRA
.set PJF_GROUND, 1
.set PJF_NOPHYS, 256
.set PR_HOLDER, EN_DATA0+12
.set PP_TIMER, EN_EXTRA+8       ; of an ender pearl, 0 for a new or loaded one: i32 ticks until its ticket begins anew
.set PEARL_REFRESH, 39          ; ENDER_PEARL_TICKET_REFRESH, ticket_levels.rs
.set OWNER_DELAY, 10            ; Player.getDimensionChangingDelay
.set SD_MARK, EN_EXTRA+76
.set LD_FLAGS, EN_DATA0+36
.set LDF_B, 0x4000              ; of a fox: it sleeps
; vehicle.s
.set VC_BOAT, 1
.set VC_CART, 2
.set VR_ID, 0                   ; of _veh_ride

; AR: somebody who waits
.set AR_NEXT, 0
.set AR_PT, 8                   ; PT
.set AR_DATA, 72                ; malloc'd: its compound in the file's list, with the end tag
.set AR_LEN, 80
.set AR_STATE, 88               ; u32 AS_*
.set AR_RETRY, 92               ; i32 ticks until it is tried again
.set AR_EXIT, 96                ; i32[3] a block of the portal it will come out of
.set AR_SIZE, 112
.set AS_WAIT, 0
.set AS_EXIT, 1                 ; AR_EXIT is known
.set AS_NONE, 3                 ; no portal is in reach: one is built when the ground there is loaded
.set AS_KEPT, 2                 ; not for us: a dimension or an entity we do not have. Stays in the file

; GW: a thing that waits for the exit of an End gateway
.set GW_DIM, 0                  ; u32
.set GW_ID, 4                   ; u32
.set GW_EXIT, 8                 ; i32[3]
.set GW_EXACT, 20               ; u32
.set GW_KIND, 24                ; u32 PK_*
.set GW_SIZE, 32
.set MAXGATE, 64                ; a gateway takes one in 40 ticks

; What a type does with portals
.set PK_THING, 1                ; items, orbs, TNT, falling blocks
.set PK_THROWN, 2
.set PK_ARROW, 3                ; and tridents
.set PK_ROCKET, 4
.set PK_MOB, 5                  ; from here on the place across the portal is not kept
.set PK_FOX, 6
.set PK_STAND, 7
.set PK_BOAT, 8
.set PK_CART, 9

.set MAXGO, 256                 ; more than that leave with the next tick
.set LAND_NS, 2000000           ; nobody else lands in this tick after that
.set TOOFAR, 64                 ; blocks: not a move but a teleport
.set RIDERS, 16
.set ENTITY_DELAY, 300
.set PATH_CAP, 1024

.zerofill __DATA,__bss,pe_ready,4,2
.zerofill __DATA,__bss,pe_open,4,2              ; the list of the open world was read
.zerofill __DATA,__bss,pe_bad,4,2               ; its file could not be read: it is set aside before a new one is written
.zerofill __DATA,__bss,pe_dirty,4,2             ; the list is not the one of the last batch
.zerofill __DATA,__bss,pe_lo,4,2                ; u32 first state of nether_portal: axis x, then z
.zerofill __DATA,__bss,pe_end,4,2               ; u32 the state of end_portal, - pe_lo
.zerofill __DATA,__bss,pe_gate,4,2              ; and of end_gateway
.zerofill __DATA,__bss,pe_pearl,4,2             ; the type
.zerofill __DATA,__bss,pe_item,4,2
.zerofill __DATA,__bss,pe_player,4,2
.zerofill __DATA,__bss,pe_kinds,8,3             ; u8[] PK_* by entity type
.zerofill __DATA,__bss,pe_list,8,3              ; AR*
.zerofill __DATA,__bss,pe_n,4,2
.zerofill __DATA,__bss,go_n,4,2                 ; who leaves in this tick: EN*, i32[3] portal block, u32 kind
.zerofill __DATA,__bss,go_list,24*MAXGO,3
.zerofill __DATA,__bss,gw_n,4,2
.zerofill __DATA,__bss,gw_list,GW_SIZE*MAXGATE,3
; portal blocks around a chunk, for all who land in one tick: those of the chunks in memory, then those from disk
.zerofill __DATA,__bss,sr_on,4,2
.zerofill __DATA,__bss,sr_at,8,2                ; i32 chunk x, z
.zerofill __DATA,__bss,sr_live,4,2
.zerofill __DATA,__bss,sr_all,4,2
.zerofill __DATA,__bss,sr_disk,4,2              ; i32 chunks around that were read from disk, -1 none
.zerofill __DATA,__bss,sr_list,8*PT_MAXLIST,3

.section __TEXT,__cstring,cstring_literals
Ldim0: .asciz "minecraft:overworld"
Ldim1: .asciz "minecraft:the_nether"
Ldim2: .asciz "minecraft:the_end"
Ljou0: .asciz "dimensions/minecraft/overworld/asm_chunks/journal"
Ljou1: .asciz "dimensions/minecraft/the_nether/asm_chunks/journal"
Ljou2: .asciz "dimensions/minecraft/the_end/asm_chunks/journal"
Lfile: .asciz "data/horizon_portal_arrivals.dat"
.section __TEXT,__const                ; not among the strings: the linker cuts those apart at every zero
Lnames:
.irp n, item, experience_orb, tnt, falling_block
    .byte PK_THING
    .asciz "minecraft:\n"
.endr
.irp n, snowball, ice_ball, egg, ender_pearl, experience_bottle, splash_potion, lingering_potion, small_fireball, fireball, dragon_fireball, wither_skull, wind_charge, breeze_wind_charge, shulker_bullet
    .byte PK_THROWN
    .asciz "minecraft:\n"
.endr
.irp n, arrow, spectral_arrow, trident
    .byte PK_ARROW
    .asciz "minecraft:\n"
.endr
    .byte PK_ROCKET
    .asciz "minecraft:firework_rocket"
    .byte PK_FOX
    .asciz "minecraft:fox"
    .byte PK_STAND
    .asciz "minecraft:armor_stand"
.irp n, wither, ender_dragon, player, mannequin
    .byte 0
    .asciz "minecraft:\n"
.endr
    .byte 255
.section __DATA,__const
.p2align 3
dims: .quad Ldim0, Ldim1, Ldim2
journals: .quad Ljou0, Ljou1, Ljou2
.section __TEXT,__literal8,8byte_literals
.p2align 3
Lmargin: .quad 0x3ee4f8b580000000       ; 1.0e-5 as a float
Lcart: .double 0.4
Lminus90: .quad 0xbff921fb60000000      ; -90 degrees in radians, as a float
.text
.macro LDC r, s
    adrp x16, \s@PAGE
    ldr \r, [x16, \s@PAGEOFF]
.endm

; ---------------------------------------------------------------- once per run

Linit:
    ENTER
    ADR x19, pe_ready
    ldr w9, [x19]
    cbnz w9, 9f
    mov w9, #1
    str w9, [x19]
    bl _ent_init
    bl _veh_init
    CSTR x0, "minecraft:nether_portal"
    bl _st_find
    mov w20, w0
    STATEREC 9, 20, 10
    ldrh w21, [x9, #ST_BLOCK]
1:  sub w11, w20, #1                    ; the default is one of the two
    STATEREC 9, 11, 10
    ldrh w12, [x9, #ST_BLOCK]
    cmp w12, w21
    csel w20, w11, w20, eq
    b.eq 1b
    ADR x9, pe_lo
    str w20, [x9]
    CSTR x0, "minecraft:end_portal"
    bl _st_find
    sub w0, w0, w20
    ADR x9, pe_end
    str w0, [x9]
    GOT x16, _gw_state
    blr x16
    sub w0, w0, w20
    ADR x9, pe_gate
    str w0, [x9]
    CSTR x0, "minecraft:ender_pearl"
    bl _ent_find
    ADR x9, pe_pearl
    str w0, [x9]
    CSTR x0, "minecraft:item"
    bl _ent_find
    ADR x9, pe_item
    str w0, [x9]
    CSTR x0, "minecraft:player"
    bl _ent_find
    ADR x9, pe_player
    str w0, [x9]
    ADR x22, _ent_g
    ldr w23, [x22, #G_NTYPES]
    add x0, x23, #1
    bl _rt_alloc
    mov x24, x0
    ADR x9, pe_kinds
    str x0, [x9]
    ldr x25, [x22, #G_TYPES]
    ADR x26, _veh_kind
    mov w19, #0
2:  add x9, x25, x19, lsl #6            ; ET_SIZE
    ldr s0, [x9, #ET_HEALTH]
    fcmp s0, #0.0
    mov w10, #PK_MOB
    csel w10, w10, wzr, gt
    cmp w19, #256
    b.hs 3f
    ldr w11, [x26, x19, lsl #2]
    and w11, w11, #255                  ; VK_CLASS
    mov w12, #PK_BOAT
    cmp w11, #VC_BOAT
    csel w10, w12, w10, eq
    mov w12, #PK_CART
    cmp w11, #VC_CART
    csel w10, w12, w10, eq
3:  strb w10, [x24, x19]
    add w19, w19, #1
    cmp w19, w23
    b.lo 2b
    ADR x21, Lnames
4:  ldrb w20, [x21], #1
    cmp w20, #255
    b.eq 9f
    mov x0, x21
    bl _ent_find
    cmp w0, w23
    b.hs 5f
    strb w20, [x24, w0, uxtw]
5:  mov x0, x21
    bl _strlen
    add x21, x21, x0
    add x21, x21, #1
    b 4b
9:  LEAVE

; ---------------------------------------------------------------- who leaves

; Lcan(x19 EN*, w20 kind) -> w0 1: a portal may take it (Entity.canUsePortal, and that it goes into portal blocks at all)
Lcan:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cmp w20, #PK_ARROW
    b.lo 7f
    b.ne 1f
    ldr w9, [x19, #PJ_FLAGS]
    tst w9, #PJF_NOPHYS
    b.ne 8f
    tbz w9, #0, 7f                      ; in the ground, but it moved in this tick
    ldp d0, d1, [x19, #EN_POS]
    ldp d2, d3, [x19, #EN_PREV]
    fcmp d0, d2
    fccmp d1, d3, #0, eq
    ldr d0, [x19, #EN_POS+16]
    ldr d2, [x19, #EN_PREV+16]
    fccmp d0, d2, #0, eq
    b.ne 7f
    b 8f
1:  cmp w20, #PK_ROCKET
    b.ne 2f
    ldr w9, [x19, #PR_HOLDER]
    cbnz w9, 8f
    b 7f
2:  cmp w20, #PK_STAND
    b.ne 3f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_NOGRAV
    b.ne 8f
    ldr w9, [x19, #SD_MARK]
    tbnz w9, #0, 8f
    b 7f
3:  cmp w20, #PK_BOAT
    b.hs 4f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_ALIVE
    b.eq 8f
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 8f
    cmp w20, #PK_FOX
    b.ne 31f
    ldr w9, [x19, #LD_FLAGS]
    tst w9, #LDF_B
    b.ne 8f
31: ldr w0, [x19, #EN_ID]
    bl _veh_of
    cbnz w0, 8f
4:  mov x0, x19                         ; what the player rides stays with him
    bl _veh_aboard
    cbnz w0, 8f
7:  mov w0, #1
    ldp x29, x30, [sp], #16
    ret
8:  mov w0, #0
    ldp x29, x30, [sp], #16
    ret

; Ldelay(w20 kind) -> w0 Entity.getDimensionChangingDelay. Leaf
Ldelay:
    mov w0, #ENTITY_DELAY
    mov w9, #10
    cmp w20, #PK_BOAT
    csel w0, w9, w0, hs
    mov w9, #2
    sub w10, w20, #PK_THROWN
    cmp w10, #(PK_ROCKET-PK_THROWN)
    csel w0, w9, w0, ls
    ret

; the part of the way, 0 to 1, in which the moving box is over the cell on one axis: narrows d22, d23
.macro SLAB c, lo, hi, w
    fcmp \w, #0.0
    b.eq 98f
    scvtf d5, \c
    fsub d6, d5, \hi
    fdiv d6, d6, \w
    fmov d7, #1.0
    fadd d5, d5, d7
    fsub d5, d5, \lo
    fdiv d5, d5, \w
    fminnm d7, d5, d6
    fmaxnm d5, d5, d6
    fmaxnm d22, d22, d7
    fminnm d23, d23, d5
98:
.endm
; the same for the height of an End portal, 6/16 to 12/16 of its block (EndPortalBlock.getEntityInsideCollisionShape)
.macro ENDSLAB c, lo, hi, w, miss
    scvtf d5, \c
    fmov d6, #0.375
    fadd d6, d5, d6
    fmov d7, #0.75
    fadd d5, d5, d7
    fcmp \w, #0.0
    b.ne 97f
    fcmp \lo, d5
    b.ge \miss
    fcmp \hi, d6
    b.le \miss
    b 98f
97: fsub d6, d6, \hi
    fdiv d6, d6, \w
    fsub d5, d5, \lo
    fdiv d5, d5, \w
    fminnm d7, d5, d6
    fmaxnm d5, d5, d6
    fmaxnm d22, d22, d7
    fminnm d23, d23, d5
98:
.endm

; Lgate(x19 EN*, w20 kind, x1 i32 block[3]) -> w0 1: a gateway may take it, and that one has just done so (gateway_enter): only
; items, mobs, boats, carts and ender pearls. Of those the player's own needs no exit while he is here: it goes the way he would go, and
; for his advancements he has been in it
Lgate:
    ENTER
    ldr w9, [x19, #EN_TYPE]
    mov w2, #0
    cmp w20, #PK_THING
    b.eq 1f
    cmp w20, #PK_STAND
    b.eq 8f
    cmp w20, #PK_MOB
    b.hs 2f
    ADR x10, pe_pearl
    ldr w10, [x10]
    cmp w9, w10
    b.ne 8f
    ADR x10, _xpl_player_id
    ldr w10, [x10]
    ldr w11, [x19, #EN_OWNER]
    cmp w10, w11
    b.ne 2f
    mov x21, x1
    ADR x9, pe_lo
    ldr w1, [x9]
    ADR x9, pe_gate
    ldr w9, [x9]
    add w1, w1, w9
    mov w0, #TR_ENTER_BLOCK
    GOT x16, _adv_state
    blr x16
    mov x1, x21
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLAYER]
    cmp x9, #0
    cset w2, ne
    b 2f
1:  ADR x10, pe_item
    ldr w10, [x10]
    cmp w9, w10
    b.ne 8f
2:  ldr x0, [x19, #EN_LEVEL]
    GOT x16, _gw_ready
    blr x16
    LEAVE
8:  mov w0, #0
    LEAVE

; Lone(EN*): one entity of the level: counts its cooldown and puts it on the list when it goes through a portal
Lone:
    ldr w9, [x0, #EN_FLAGS]
    MOV32 w10, (EF2_REMOVED | EF2_REMOTE)
    tst w9, w10
    b.ne 1f
    ADR x9, pe_kinds
    ldr x9, [x9]
    ldr w10, [x0, #EN_TYPE]
    ldrb w9, [x9, x10]
    cbnz w9, 2f
1:  ret
2:  ENTER 32
    mov x19, x0
    mov w20, w9
    ldr x21, [x19, #EN_LEVEL]
    ; the box, a little smaller, and the way it came
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp s3, s4, [x19, #EN_WIDTH]
    fcvt d3, s3
    fcvt d4, s4
    fmov d5, #0.5
    fmul d3, d3, d5
    LDC d7, Lmargin
    fsub d16, d0, d3
    fadd d16, d16, d7
    fadd d17, d1, d7
    fsub d18, d2, d3
    fadd d18, d18, d7
    fadd d19, d0, d3
    fsub d19, d19, d7
    fadd d20, d1, d4
    fsub d20, d20, d7
    fadd d21, d2, d3
    fsub d21, d21, d7
    ldp d8, d9, [x19, #EN_PREV]
    ldr d10, [x19, #EN_PREV+16]
    fsub d8, d0, d8
    fsub d9, d1, d9
    fsub d10, d2, d10
    cmp w20, #PK_CART                   ; only where it is (without minecart_improvements)
    b.eq 3f
    fabs d5, d8
    fabs d6, d9
    fmaxnm d5, d5, d6
    fabs d6, d10
    fmaxnm d5, d5, d6
    mov w9, #TOOFAR
    scvtf d6, w9
    fcmp d5, d6
    b.ls 4f
3:  movi d8, #0
    movi d9, #0
    movi d10, #0
4:  fsub d11, d16, d8                   ; the box where it began: d11-d13, d14, d15, d24
    fsub d12, d17, d9
    fsub d13, d18, d10
    fsub d14, d19, d8
    fsub d15, d20, d9
    fsub d24, d21, d10
    fminnm d0, d16, d11
    fminnm d1, d17, d12
    fminnm d2, d18, d13
    fmaxnm d3, d19, d14
    fmaxnm d4, d20, d15
    fmaxnm d5, d21, d24
    fcvtms w22, d0                      ; x
    fcvtms w23, d1                      ; lowest and highest y
    fcvtms w24, d2                      ; lowest z
    fcvtms w25, d3
    fcvtms w26, d4
    fcvtms w27, d5
    mov w9, #MIN_Y
    cmp w23, w9
    csel w23, w23, w9, gt
    mov w9, #(MIN_Y+WORLD_H-1)
    cmp w26, w9
    csel w26, w26, w9, lt
    ADR x9, pe_lo
    ldr w28, [x9]
    str w24, [sp]
5:  ldr w24, [sp]
6:  mov x0, x21
    asr w1, w22, #4
    asr w2, w24, #4
    bl _lvl_chunk
    cbz x0, 8f
    add x0, x0, #CH_BLOCKS
    and w9, w22, #15
    bfi w9, w24, #4, #4
    add x0, x0, x9, lsl #1
    mov w13, w23
    ADR x12, pe_end
    ldr w12, [x12]
    ADR x11, pe_gate
    ldr w11, [x11]
7:  cmp w13, w26
    b.gt 8f
    sub w9, w13, #MIN_Y
    lsl w9, w9, #9
    ldrh w9, [x0, x9]
    sub w9, w9, w28
    movi d22, #0
    fmov d23, #1.0
    cmp w9, w12
    b.eq 73f
    cmp w9, w11
    ccmp w9, #1, #0, ne                 ; a gateway is a whole block too
    b.hi 71f
    SLAB w13, d12, d15, d9
72: SLAB w22, d11, d14, d8
    SLAB w24, d13, d24, d10
    fcmp d22, d23
    b.ls 10f
71: add w13, w13, #1
    b 7b
73: ENDSLAB w13, d12, d15, d9, 71b
    b 72b
8:  add w24, w24, #1
    cmp w24, w27
    b.le 6b
    add w22, w22, #1
    cmp w22, w25
    b.le 5b
    mov w23, #0
    ldr w9, [x19, #E_PCOOL]
    cbz w9, 99f
    b 11f
10: mov w26, w13                        ; w22, w26, w24 the block
    cmp w9, w11
    mov w23, #1                         ; 2 a gateway
    cinc w23, w23, eq
11: ; one whose chunk is not there rests, and so does its cooldown
    ldr d0, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS+16]
    mov x0, x21
    fcvtms w1, d0
    fcvtms w2, d1
    bl _lvl_loaded
    cbz w0, 99f
    ldr d0, [x19, #EN_POS]              ; nor does one move that stands where nothing ticks
    ldr d1, [x19, #EN_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    GOT x16, _lvl_rests
    blr x16
    cbnz w0, 99f
    cbz w23, 12f
    bl Lcan
    cmp w0, #0
    csel w23, w23, wzr, ne
    cmp w23, #2
    b.ne 12f
    add x1, sp, #16
    stp w22, w26, [x1]
    str w24, [x1, #8]
    bl Lgate
    mov w23, w0
12: ldr w25, [x19, #E_PCOOL]
    cmp w25, #0
    b.le 13f
    cbz w23, 14f                        ; setAsInsidePortal
    bl Ldelay
    mov w25, w0
14: sub w25, w25, #1
    str w25, [x19, #E_PCOOL]
    b 99f
13: cbz w23, 99f
    ADR x9, go_n
    ldr w10, [x9]
    cmp w10, #MAXGO
    b.hs 99f
    add w11, w10, #1
    str w11, [x9]
    ADR x9, go_list
    mov w11, #24
    umaddl x9, w10, w11, x9
    str x19, [x9]
    stp w22, w26, [x9, #8]
    stp w24, w20, [x9, #16]
99: LEAVE

; Lsend(x0 EN*, x1 i32 entry[3], w2 kind): through the portal at entry (send_through_portal)
.set S_PT, 0
.set S_NW, PT_SIZE
Lsend:
    ENTER (S_NW+NW_SIZE)
    mov x19, x0
    mov x21, x1
    mov w20, w2
    bl Ldelay
    str w0, [x19, #E_PCOOL]            ; also when it may not go
    ldr x0, [x19, #EN_LEVEL]
    ldr w25, [x0, #LVL_DIM]
    ldp w1, w2, [x21]
    ldr w3, [x21, #8]
    bl _lvl_get
    ADR x9, pe_lo
    ldr w9, [x9]
    sub w0, w0, w9
    ADR x9, pe_end
    ldr w9, [x9]
    cmp w0, w9
    b.eq 10f
    ADR x9, pe_gate
    ldr w9, [x9]
    cmp w0, w9
    b.eq 12f
    ldr x0, [x19, #EN_LEVEL]
    mov x1, x21
    add x2, x19, #EN_POS
    add x3, sp, #S_PT
    cmp w20, #PK_MOB
    cset w4, lo
    ldp s0, s1, [x19, #EN_WIDTH]
    bl _port_plan
    cbnz w0, 9f
11: ldr w0, [sp, #S_PT+PT_DIM]
    bl _dim_can
    cbz w0, 9f
    ldr w0, [sp, #S_PT+PT_DIM]
    bl _port_may
    cbz w0, 9f
    ldr d0, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS+16]
    fcvtms w26, d0
    fcvtms w27, d1
Lgo:                                    ; from _dim_send too: x19 EN*, w20 kind, w25 the dimension and w26, w27 the block column it leaves
    cmp w20, #PK_MOB
    b.lo 1f
    cmp w20, #PK_BOAT
    b.hs 1f
    mov x0, x19                         ; removeAfterChangingDimensions
    CSTR x1, "leash"
    bl _entsave_untag
    mov x0, x19
    bl _lead_gone
1:  cmp w20, #PK_CART
    b.ne 3f
    ldr d0, [x19, #EN_VEL]              ; AbstractMinecart.getKnownMovement
    ldr d1, [x19, #EN_VEL+8]
    ldr d2, [x19, #EN_VEL+16]
    fadd d3, d0, d1
    fadd d3, d3, d2
    fcmp d3, d3
    b.vc 2f
    movi d0, #0
    movi d1, #0
    movi d2, #0
2:  LDC d3, Lcart
    fneg d4, d3
    fminnm d0, d0, d3
    fmaxnm d0, d0, d4
    fminnm d2, d2, d3
    fmaxnm d2, d2, d4
    stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
3:  add x23, sp, #S_NW
    mov x0, x23
    bl _nbtw_init
    mov x0, x23
    CSTR x1, ""
    bl _nbtw_begin
.macro PINT key, reg
    sxtw x2, \reg
    mov x0, x23
    CSTR x1, "\key"
    bl _nbtw_int
.endm
    ADR x24, dims
    ldr w9, [sp, #S_PT+PT_DIM]
    ldr x2, [x24, x9, lsl #3]
    mov x0, x23
    CSTR x1, "dimension"
    bl _nbtw_string
    ldr w9, [sp, #S_PT+PT_AT]
    PINT "x", w9
    ldr w9, [sp, #S_PT+PT_AT+4]
    PINT "y", w9
    ldr w9, [sp, #S_PT+PT_AT+8]
    PINT "z", w9
    ldr w9, [sp, #S_PT+PT_AXIS]
    PINT "x_axis", w9
.irp k, right, up, forward
    mov x0, x23
    CSTR x1, "\k"
.ifc \k, right
    ldr d0, [sp, #S_PT+PT_OFF]
.endif
.ifc \k, up
    ldr d0, [sp, #S_PT+PT_OFF+8]
.endif
.ifc \k, forward
    ldr d0, [sp, #S_PT+PT_OFF+16]
.endif
    bl _nbtw_double
.endr
    mov x0, x23
    CSTR x1, "width"
    ldr s0, [sp, #S_PT+PT_W]
    bl _nbtw_float
    mov x0, x23
    CSTR x1, "height"
    ldr s0, [sp, #S_PT+PT_H]
    bl _nbtw_float
    ldr w9, [sp, #S_PT+PT_FLAGS]
    and w9, w9, #PTF_END
    PINT "end", w9
    ldr w9, [sp, #S_PT+PT_FLAGS]
    ubfx w9, w9, #1, #1                 ; PTF_ENTRY
    PINT "end_entry", w9
    ldr w9, [sp, #S_PT+PT_FLAGS]
    tbz w9, #4, 4f                      ; PTF_EXACT. Horizon does not know it and puts it on top of the column
    mov w9, #1
    PINT "horizon_asm:exact", w9
4:  ldr w9, [sp, #S_PT+PT_FLAGS]
    tbz w9, #3, 5f                      ; PTF_GATE. Horizon does not save these
    ubfx w9, w9, #5, #1                 ; PTF_ONTO
    add w9, w9, #1
    PINT "horizon_asm:gate", w9
5:  mov x0, x23
    CSTR x1, "entity"
    mov x2, x19
    bl _entsave_put
    ldr x2, [x24, w25, uxtw #3]
    mov x0, x23
    CSTR x1, "from_dimension"
    bl _nbtw_string
    asr w9, w26, #4
    PINT "from_chunk_x", w9
    asr w9, w27, #4
    PINT "from_chunk_z", w9
    mov x0, x23
    bl _nbtw_end
    ldp x0, x1, [x23, #NW_BUF]          ; without the root's type and empty name
    add x0, x0, #3
    sub x1, x1, #3
    bl Ladd
    ldp q0, q1, [sp, #S_PT]
    ldp q2, q3, [sp, #S_PT+32]
    add x0, x0, #AR_PT
    stp q0, q1, [x0]
    stp q2, q3, [x0, #32]
    mov x0, x23
    bl _nbtw_free
    mov x0, x19                         ; with who rides it
    bl _entsave_forget
    mov w0, #0
9:  LEAVE
10: add x0, sp, #S_PT                   ; an End portal (Plan::end_portal)
    mov w1, w25
    bl _port_endplan
    ldp s0, s1, [x19, #EN_WIDTH]
    stp s0, s1, [sp, #S_PT+PT_W]
    b 11b
12: ldr x0, [x19, #EN_LEVEL]            ; a gateway
    mov x1, x21
    add x2, sp, #S_PT+PT_AT
    GOT x16, _gw_exit
    blr x16
    ldr w9, [x19, #EN_TYPE]
    ADR x10, pe_pearl
    ldr w10, [x10]
    cmp w9, w10
    b.eq 13f
    cbz w0, 9b
    mov x0, x19
    add x2, sp, #S_PT+PT_AT
    bl Lgatein
    LEAVE
13: cbz w0, 14f
    mov w9, #(PTF_END | PTF_GATE)
    bfi w9, w1, #5, #1                  ; PTF_ONTO
    str w9, [sp, #S_PT+PT_FLAGS]
    stp w25, wzr, [sp, #S_PT+PT_DIM]    ; and PT_AXIS
    stp xzr, xzr, [sp, #S_PT+PT_OFF]
    str xzr, [sp, #S_PT+PT_OFF+16]
    ldp s0, s1, [x19, #EN_WIDTH]
    stp s0, s1, [sp, #S_PT+PT_W]
    ldr d0, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS+16]
    fcvtms w26, d0
    fcvtms w27, d1
    b Lgo
14: ldr w9, [x19, #EN_OWNER]
    ADR x10, _xpl_player_id
    ldr w10, [x10]
    cmp w9, w10
    b.ne 9b
    ADR x9, _ent_g                      ; his own pearl, and there is no exit yet: he comes along and finds it
    ldr x0, [x9, #G_PLAYER]
    cbz x0, 9b
    mov x1, x21
    mov w2, #1
    GOT x16, _gw_start
    blr x16
    cbz w0, 9b
    mov x0, x19
    bl _entsave_forget
    LEAVE

; Lgatein(x0 EN*, w1 exact, x2 const i32 exit[3], w20 kind): a thing goes through a gateway: now, or when the exit's chunks are there. It
; keeps its cooldown only when it is there: a game that is saved meanwhile has it in front of the gateway, and it goes in again
Lgatein:
    ENTER GW_SIZE
    mov x19, x0
    ldr x9, [x19, #EN_LEVEL]
    ldr w9, [x9, #LVL_DIM]
    ldr w10, [x19, #EN_ID]
    stp w9, w10, [sp, #GW_DIM]
    ldr x9, [x2]
    ldr w10, [x2, #8]
    str x9, [sp, #GW_EXIT]
    stp w10, w1, [sp, #GW_EXIT+8]
    str w20, [sp, #GW_KIND]
    ADR x21, gw_list
    ADR x22, gw_n
    ldr w23, [x22]
    mov w24, w23
1:  cbz w24, 2f
    sub w24, w24, #1
    ldr w9, [x21, #GW_ID]
    ldr w10, [sp, #GW_ID]
    cmp w9, w10
    b.eq 8f                             ; it waits already
    add x21, x21, #GW_SIZE
    b 1b
2:  mov x20, sp
    bl Lcross
    cbnz w0, 9f
    cmp w23, #MAXGATE
    b.hs 8f
    ldp q0, q1, [sp]
    stp q0, q1, [x21]
    add w23, w23, #1
    str w23, [x22]
8:  str wzr, [x19, #E_PCOOL]
9:  LEAVE

; Lcross(x19 EN*, x20 const GW*) -> w0 1 it stands at the exit, 0 its chunks are not there: they are asked for
Lcross:
    ENTER 32
    add x0, x20, #GW_EXIT
    mov w1, #1
    bl Llit
    cbz w0, 8f
    mov x0, x19                         ; the player has got into it meanwhile
    bl _veh_aboard
    cbnz w0, 8f
    add x0, x20, #GW_EXIT
    ldr w1, [x20, #GW_EXACT]
    mov x2, sp
    GOT x16, _gw_land
    blr x16
    cbz w0, 8f
    mov x0, x19
    mov x1, sp
    GOT x16, _gw_thing
    blr x16
    ldr w20, [x20, #GW_KIND]
    bl Ldelay                           ; setPortalCooldown
    str w0, [x19, #E_PCOOL]
    mov x0, sp
    GOT x16, _tkt_at
    blr x16
    mov w0, #1
    LEAVE
8:  ldr w0, [x20, #GW_EXIT]
    ldr w1, [x20, #GW_EXIT+8]
    asr w0, w0, #4
    asr w1, w1, #4
    mov w2, #TKK_WAIT
    GOT x16, _tkt_add
    blr x16
    mov w0, #0
    LEAVE

; Lgates(x0 LVL*): the things of this level that wait for an exit. Who is gone does not wait any more
Lgates:
    ENTER
    ldr w21, [x0, #LVL_DIM]
    ADR x20, gw_list
    ADR x22, gw_n
    mov w23, #0
1:  ldr w9, [x22]
    cmp w23, w9
    b.hs 9f
    ldp w9, w0, [x20, #GW_DIM]
    cmp w9, w21
    b.ne 3f
    bl _ent_by_id
    mov x19, x0
    cbz x0, 2f
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 2f
    bl Lcross
    cbz w0, 3f
2:  ldr w9, [x22]                       ; the last one takes its place
    sub w9, w9, #1
    str w9, [x22]
    ADR x10, gw_list
    mov w11, #GW_SIZE
    umaddl x10, w9, w11, x10
    ldp q0, q1, [x10]
    stp q0, q1, [x20]
    b 1b
3:  add x20, x20, #GW_SIZE
    add w23, w23, #1
    b 1b
9:  LEAVE

; Entity.teleportCrossDimension for a command (vehicle_teleport.rs)
FN _dim_send
    ENTER (S_NW+NW_SIZE)                ; as Lsend, which writes it
    mov x19, x0
    mov x21, x1
    ADR x9, _rm_active
    ldr w9, [x9]
    cbnz w9, 8f
    ADR x9, pe_open
    ldr w9, [x9]
    cbz w9, 8f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 8f
    CSTR x0, "minecraft:ender_dragon"
    bl _ent_find
    ldr w22, [x19, #EN_TYPE]
    cmp w0, w22
    b.eq 8f
    ADR x9, _ent_g                      ; what is never saved, a fishing bobber for example, could not wait for it
    ldr x9, [x9, #G_TYPES]
    add x9, x9, x22, lsl #6             ; ET_SIZE
    ldrb w9, [x9, #ET_FLAGS]
    tbz w9, #2, 8f
    ldr x9, [x19, #EN_LEVEL]
    ldr w25, [x9, #LVL_DIM]
    ldr w0, [x21, #DT_DIM]
    cmp w0, w25
    b.eq 8f
    bl _dim_can
    cbz w0, 8f
    ADR x9, _veh_ride                   ; not with the player on it or on who rides it
    ldr w0, [x9, #VR_ID]
    mov w23, #8
1:  cbz w0, 2f
    ldr w9, [x19, #EN_ID]
    cmp w0, w9
    b.eq 8f
    bl _veh_of
    subs w23, w23, #1
    b.ne 1b
2:  ldr w0, [x19, #EN_ID]
    bl _veh_unlink
    ADR x9, pe_kinds
    ldr x9, [x9]
    ldrb w20, [x9, w22, uxtw]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w26, d0
    fcvtms w27, d2
    ldp d3, d4, [x21, #DT_POS]
    ldr d5, [x21, #DT_POS+16]
    fcvtms w9, d3
    fcvtms w10, d4
    fcvtms w11, d5
    add x12, sp, #S_PT
    stp xzr, xzr, [x12]
    stp xzr, xzr, [x12, #16]
    stp xzr, xzr, [x12, #32]
    stp xzr, xzr, [x12, #48]
    stp w9, w10, [x12, #PT_AT]
    str w11, [x12, #PT_AT+8]
    ldr w9, [x21, #DT_DIM]
    mov w10, #1
    stp w9, w10, [x12]                  ; PT_DIM, PT_AXIS
    mov w9, #(PTF_END|PTF_EXACT)
    str w9, [x12, #PT_FLAGS]
    fmov d6, #0.5
    str d6, [x12, #PT_OFF]
    ldp s6, s7, [x19, #EN_WIDTH]
    stp s6, s7, [x12, #PT_W]
    ldp x9, x10, [x21, #DT_VEL]
    ldr x11, [x21, #DT_VEL+16]
    stp x9, x10, [x19, #EN_VEL]
    str x11, [x19, #EN_VEL+16]
    ldp d0, d1, [x19, #EN_POS]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    add x1, sp, #S_NW                   ; not in use yet
    stp d3, d4, [x1]
    str d5, [x1, #16]
    ldp s8, s9, [x21, #DT_YAW]
    ldp s2, s3, [x19, #EN_YAW]
    fsub s0, s8, s2
    fsub s1, s9, s3
    fcmp s0, #0.0
    cset w23, ne
    mov x0, x19
    bl Lshift                           ; its riders with it, each turned as much
    cbz w23, 3f
    str s8, [x19, #EN_YAW]
    str s8, [x19, #EN_PYAW]
    str s8, [x19, #EN_HEADYAW]
    str s8, [x19, #EN_PHEADYAW]
3:  str s9, [x19, #EN_PITCH]
    str s9, [x19, #EN_PPITCH]
    ldp x9, x10, [x21, #DT_POS]         ; itself exactly there
    ldr x11, [x21, #DT_POS+16]
    stp x9, x10, [x19, #EN_POS]
    str x11, [x19, #EN_POS+16]
    mov x0, x19
    GOT x16, _hang_moved                ; a frame or a painting: into that block
    blr x16
    b Lgo
8:  mov w0, #-1
    LEAVE

; Ladd(x0 bytes, x1 length) -> x0 AR* at the end of the list, with a copy of them
Ladd:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, #AR_SIZE
    bl _rt_alloc
    mov x21, x0
    mov x0, x20
    bl _rt_alloc
    stp x0, x20, [x21, #AR_DATA]
    mov x1, x19
    mov x2, x20
    bl _memcpy
    ADR x9, pe_list
1:  ldr x10, [x9]
    cbz x10, 2f
    mov x9, x10
    b 1b
2:  str x21, [x9]
    ADR x9, pe_n
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ADR x9, pe_dirty
    str w10, [x9]
    mov x0, x21
    LEAVE

; ---------------------------------------------------------------- landing

; Llit(x0 i32 block[3], w1 r) -> w0 1: the chunks up to r around it are lit
Llit:
    ENTER
    ldr w19, [x0]
    ldr w20, [x0, #8]
    asr w19, w19, #4
    asr w20, w20, #4
    mov w21, w1
    neg w22, w21
1:  neg w23, w21
2:  add w0, w19, w22
    add w1, w20, w23
    bl _world_get_chunk
    cbz x0, 8f
    ldr w9, [x0, #CH_STATE]
    cmp w9, #CS_LIT
    b.lo 8f
    add w23, w23, #1
    cmp w23, w21
    b.le 2b
    add w22, w22, #1
    cmp w22, w21
    b.le 1b
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; Lthere(w0 cx, w1 cz) -> x0 its chunk when its blocks are in memory, else 0
Lthere:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _world_get_chunk
    cbz x0, 1f
    ldr w9, [x0, #CH_STATE]
    cmp w9, #CS_GENERATED
    csel x0, x0, xzr, hs
1:  ldp x29, x30, [sp], #16
    ret

; Lscan(x0 chunk): its portal blocks go behind the sr_live of sr_list
Lscan:
    ENTER
    mov x19, x0
    ldr w9, [x19, #CH_MAXY]
    subs w9, w9, #MIN_Y
    b.le 9f
    lsl w20, w9, #8                     ; cells
    add x21, x19, #CH_BLOCKS
    ADR x9, pe_lo
    ldr w22, [x9]
    dup v16.8h, w22
    movi v17.8h, #2
    ADR x23, sr_live
    ldr w24, [x23]
    ADR x25, sr_list
    mov w26, #0
1:  ldp q0, q1, [x21]
    ldp q2, q3, [x21, #32]
    sub v0.8h, v0.8h, v16.8h
    sub v1.8h, v1.8h, v16.8h
    sub v2.8h, v2.8h, v16.8h
    sub v3.8h, v3.8h, v16.8h
    umin v0.8h, v0.8h, v1.8h
    umin v2.8h, v2.8h, v3.8h
    umin v0.8h, v0.8h, v2.8h
    cmhi v0.8h, v17.8h, v0.8h
    umaxv h0, v0.8h
    fmov w9, s0
    cbz w9, 4f
    mov w10, #0
2:  ldrh w9, [x21, w10, uxtw #1]
    sub w9, w9, w22
    cmp w9, #1
    b.hi 3f
    MOV32 w9, PT_MAXLIST
    cmp w24, w9
    b.hs 8f
    add w11, w26, w10
    ldp w12, w13, [x19, #CH_X]
    ubfx w14, w11, #0, #4
    add w12, w14, w12, lsl #4
    ubfx w14, w11, #4, #4
    add w13, w14, w13, lsl #4
    lsr w14, w11, #8
    sub w14, w14, #-MIN_Y
    PK x9, w12, w14, w13
    str x9, [x25, w24, uxtw #3]
    add w24, w24, #1
3:  add w10, w10, #1
    cmp w10, #32
    b.lo 2b
4:  add x21, x21, #64
    add w26, w26, #32
    cmp w26, w20
    b.lo 1b
8:  str w24, [x23]
9:  LEAVE

; Lsearch(x0 PT*, x1 i32 out[3]) -> w0 1 a block of the portal it comes out of, 0 there is none (search_exit_portal). What is in memory
; counts as it is there, the rest as it was saved. Reads from disk only as far as a nearer one could be.
Lsearch:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w21, [x19, #PT_AT]
    ldr w22, [x19, #PT_AT+8]
    asr w21, w21, #4
    asr w22, w22, #4
    ldr w9, [x19, #PT_DIM]
    mov w23, #9                         ; as _port_centre
    mov w10, #2
    cmp w9, #1
    csel w23, w10, w23, eq
    ADR x24, sr_on
    ADR x9, sr_at
    ldp w10, w11, [x9]
    ldr w12, [x24]
    cmp w10, w21
    ccmp w11, w22, #0, eq
    ccmp w12, #1, #0, eq
    b.eq 3f
    stp w21, w22, [x9]
    mov w12, #1
    str w12, [x24]
    ADR x9, sr_live
    str wzr, [x9]
    ADR x9, sr_disk
    mov w10, #-1
    str w10, [x9]
    neg w26, w23
1:  neg w25, w23
2:  add w0, w21, w25
    add w1, w22, w26
    bl Lthere
    cbz x0, 21f
    bl Lscan
21: add w25, w25, #1
    cmp w25, w23
    b.le 2b
    add w26, w26, #1
    cmp w26, w23
    b.le 1b
    ADR x9, sr_live
    ldr w10, [x9]
    ADR x9, sr_all
    str w10, [x9]
3:  bl Lnear
    cbz w0, 4f
    ldp w9, w10, [x20]                  ; none in a chunk farther away than this one is nearer
    ldr w11, [x20, #8]
    ldp w12, w13, [x19, #PT_AT]
    ldr w14, [x19, #PT_AT+8]
    sub w9, w9, w12
    sub w10, w10, w13
    sub w11, w11, w14
    mul w9, w9, w9
    madd w9, w10, w10, w9
    madd w9, w11, w11, w9
    ucvtf d0, w9
    fsqrt d0, d0
    fcvtps w9, d0
    asr w9, w9, #4
    add w9, w9, #1
    cmp w9, w23
    csel w23, w9, w23, lt
4:  ADR x24, sr_disk
    ldr w9, [x24]
    cmp w9, w23
    b.ge 8f                             ; read already
    neg w26, w23
5:  neg w25, w23
6:  add w0, w21, w25
    add w1, w22, w26
    bl Lthere
    cbz x0, 7f
    add w25, w25, #1
    cmp w25, w23
    b.le 6b
    add w26, w26, #1
    cmp w26, w23
    b.le 5b
    b 8f                                ; all of them are in memory
7:  str w23, [x24]
    ADR x26, sr_live
    ldr w26, [x26]
    CSTR x0, "minecraft:nether_portal"
    mov w1, w21
    mov w2, w22
    mov w3, w23
    ADR x27, sr_list
    add x27, x27, w26, uxtw #3
    mov x4, x27
    MOV32 w5, PT_MAXLIST
    sub w5, w5, w26
    bl _save_find
    mov w24, w0
    mov x25, x27                        ; without those of chunks in memory
71: cbz w24, 73f
    sub w24, w24, #1
    ldr x23, [x27], #8
    UNP x23
    asr w0, w1, #4
    asr w1, w3, #4
    bl Lthere
    cbnz x0, 71b
    str x23, [x25], #8
    add w26, w26, #1
    b 71b
73: ADR x9, sr_all
    str w26, [x9]
8:  bl Lnear
    LEAVE
; near(x19 PT*, x20 out) -> w0
Lnear:
    mov x0, x19
    ADR x1, sr_list
    ADR x2, sr_all
    ldr w2, [x2]
    mov x3, x20
    b _port_near

; Lshift(x0 EN*, x1 f64 by[3], s0 turn, s1 turn of the pitch): moves it and who rides it. Nothing of that is a move of theirs
Lshift:
    ENTER RIDERS*8
    mov x19, x0
    mov x20, x1
    fmov s8, s0
    fmov s9, s1
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp d3, d4, [x20]
    ldr d5, [x20, #16]
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    stp d0, d1, [x19, #EN_POS]
    str d2, [x19, #EN_POS+16]
    stp d0, d1, [x19, #EN_PREV]
    str d2, [x19, #EN_PREV+16]
    add x9, x19, #E_FROM
    stp d0, d1, [x9]
    str d2, [x9, #16]
.irp f, EN_YAW, EN_HEADYAW, EN_BODYYAW, EN_PYAW, EN_PHEADYAW, EN_PBODYYAW
    ldr s0, [x19, #\f]
    fadd s0, s0, s8
    str s0, [x19, #\f]
.endr
    fcmp s9, #0.0
    b.eq 2f
    ldr s0, [x19, #EN_PITCH]
    fadd s0, s0, s9
    mov w9, #90
    scvtf s1, w9
    fminnm s0, s0, s1
    fneg s1, s1
    fmaxnm s0, s0, s1
    str s0, [x19, #EN_PITCH]
    str s0, [x19, #EN_PPITCH]
2:
    mov x0, x19
    bl _ent_moved
    mov x0, x19
    mov x1, sp
    mov w2, #RIDERS
    bl _veh_riders
    mov w21, w0
    mov x22, sp
1:  cbz w21, 9f
    sub w21, w21, #1
    ldr x0, [x22], #8
    mov x1, x20
    fmov s0, s8
    fmov s1, s9
    bl Lshift
    b 1b
9:  LEAVE

; Lendexit(x19 AR*, x21 EN*, x22 f64 at[3]) -> s0 turn, s1 turn of the pitch (end_portal_exit, end_portal_rotation)
Lendexit:
    ENTER
    ldp w23, w24, [x19, #AR_PT+PT_AT]
    ldr w25, [x19, #AR_PT+PT_AT+8]
    ldr w9, [x19, #AR_PT+PT_FLAGS]
    tbz w9, #1, 1f
    ADR x0, _lvl_main
    bl _port_eo
    bl _eport_platform
    b 5f
1:  ADR x0, _lvl_main                   ; the highest full block or fluid that is not leaves (motion_top)
    ADR x28, _bx
    str x0, [x28, #BX_LVL]
    mov w24, #320
    mov w9, #128
    ldr w10, [x0, #LVL_DIM]
    cmp w10, #1
    csel w24, w9, w24, eq
2:  sub w24, w24, #1
    ADR x0, _lvl_main
    ldr w9, [x0, #LVL_DMINY]
    cmp w24, w9
    b.lt 4f
    mov w1, w23
    mov w2, w24
    mov w3, w25
    bl _lvl_get
    cbz w0, 2b
    mov w26, w0
    STATEREC 9, 26, 10
    ldrb w10, [x9, #ST_FLUID]
    ldr w9, [x9, #ST_FLAGS]
    cbnz w10, 3f
    tst w9, #SF_FULLCOLL
    b.eq 2b
3:  BISA w26, Leaves, 2b
4:  add w24, w24, #1
5:  fmov d3, #0.5
    scvtf d0, w23
    fadd d0, d0, d3
    scvtf d1, w24
    scvtf d2, w25
    fadd d2, d2, d3
    stp d0, d1, [x22]
    str d2, [x22, #16]
    ADR x9, _save_ws
    ldp s0, s1, [x9, #WS_SPAWNROT]
    ldr w9, [x19, #AR_PT+PT_FLAGS]
    tbz w9, #1, 6f
    MOV32 w9, 0x42b40000                ; 90: west
    fmov s0, w9
    ldr s1, [x21, #EN_YAW]
    fsub s0, s0, s1
    movi d1, #0
6:  LEAVE

; Lplace(x0 AR*, x1 const RC*) -> w0 1 it is in the level, 0 it stays on the list. It is on nobody's list twice: one whose UUID is
; in the level already is taken for landed.
.set L_AT, 0
.set L_BY, 24
.set L_NV, 48
.set L_EN, 96
.set L_TAG, 144
Lplace:
    ENTER (L_TAG+NV_SIZE)
    mov x19, x0
    mov x20, x1
    ldr w9, [x19, #AR_PT+PT_FLAGS]
    tbz w9, #3, 9f                      ; PTF_GATE
    add x0, x19, #AR_PT+PT_AT
    ubfx w1, w9, #5, #1                 ; PTF_ONTO
    add x2, sp, #L_AT
    GOT x16, _gw_land
    blr x16
    cbnz w0, 9f
    LEAVE                               ; with the next tick
9:  ldp x9, x10, [x19, #AR_DATA]
    add x10, x9, x10
    stp x9, x10, [sp, #L_NV+NV_PTR]
    mov w9, #TAG_COMPOUND
    str w9, [sp, #L_NV+NV_TYPE]
    add x0, sp, #L_EN
    add x1, sp, #L_NV
    CSTR x2, "entity"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    ADR x0, _lvl_main
    add x1, sp, #L_EN
    bl _entsave_summon
    cbz x0, 8f
    cmn x0, #1
    b.eq 7f
    mov x21, x0
    ldr w9, [x19, #AR_PT+PT_FLAGS]
    tbz w9, #0, 10f
    tbnz w9, #3, 12f
    tbz w9, #4, 11f                     ; PTF_EXACT: it is where it should be
    ldp x9, x10, [x21, #EN_POS]
    ldr x11, [x21, #EN_POS+16]
    stp x9, x10, [sp, #L_AT]
    str x11, [sp, #L_AT+16]
    movi d8, #0
    movi d11, #0
    b 1f
11:
    add x22, sp, #L_AT
    bl Lendexit                         ; its motion is kept (Relative.DELTA)
    fmov s8, s0
    fmov s11, s1
    b 1f
12: stp xzr, xzr, [x21, #EN_VEL]        ; place_pearl: it begins to fall
    str xzr, [x21, #EN_VEL+16]
    stp wzr, wzr, [x21, #EN_YAW]        ; and pitch
    movi d8, #0
    movi d11, #0
    b 1f
10: movi d11, #0
    ADR x0, _lvl_main
    add x1, x19, #AR_PT
    mov x2, x20
    add x3, sp, #L_AT
    bl _port_place
    fmov s8, s0
    fcmp s8, #0.0
    b.eq 1f
    LDC d0, Lminus90                    ; its motion turns with it (Vec3.yRot)
    bl _jm_cos
    fcvt d9, s0
    LDC d0, Lminus90
    bl _jm_sin
    fcvt d10, s0
    ldr d0, [x21, #EN_VEL]
    ldr d2, [x21, #EN_VEL+16]
    fmul d3, d0, d9
    fmul d4, d2, d10
    fadd d3, d3, d4
    fmul d4, d2, d9
    fmul d5, d0, d10
    fsub d4, d4, d5
    str d3, [x21, #EN_VEL]
    str d4, [x21, #EN_VEL+16]
1:  ldp d0, d1, [sp, #L_AT]
    ldr d2, [sp, #L_AT+16]
    ldp d3, d4, [x21, #EN_POS]
    ldr d5, [x21, #EN_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    stp d0, d1, [sp, #L_BY]
    str d2, [sp, #L_BY+16]
    mov x0, x21
    add x1, sp, #L_BY
    fmov s0, s8
    fmov s1, s11
    bl Lshift
    ldp x9, x10, [sp, #L_AT]            ; itself exactly there
    ldr x11, [sp, #L_AT+16]
    stp x9, x10, [x21, #EN_POS]
    str x11, [x21, #EN_POS+16]
    stp x9, x10, [x21, #EN_PREV]
    str x11, [x21, #EN_PREV+16]
    mov w22, #0
    add x0, sp, #L_TAG
    add x1, sp, #L_EN
    CSTR x2, "PortalCooldown"
    bl _nbtr_get
    cmp w0, #TAG_INT
    b.ne 2f
    add x0, sp, #L_TAG
    bl _nbtr_int
    mov w22, w0
2:  mov w9, #ENTITY_DELAY
    ldr w10, [x19, #AR_PT+PT_FLAGS]
    tst w10, #PTF_EXACT                 ; a command leaves the cooldown as it is
    csel w9, w9, wzr, eq
    cmp w22, #0
    csel w9, w22, w9, gt
    str w9, [x21, #E_PCOOL]
    ; the ticket: where it arrives, in the End, out of it and by a new portal; one that was there got its own. An ender pearl always
    ldr w9, [x19, #AR_PT+PT_FLAGS]
    tbnz w9, #4, 7f                     ; PTF_EXACT: a command leaves none
    ldr w10, [x19, #AR_STATE]
    and w9, w9, #PTF_END
    cmp w10, #AS_NONE
    csinc w9, w9, wzr, ne
    ldr w10, [x21, #EN_TYPE]
    ADR x11, pe_pearl
    ldr w11, [x11]
    cmp w10, w11
    ccmp w9, #0, #0, ne
    b.eq 7f
    add x0, sp, #L_AT
    GOT x16, _tkt_at
    blr x16
7:  mov w0, #1
    LEAVE
8:  mov w9, #AS_KEPT
    str w9, [x19, #AR_STATE]
    mov w0, #0
    LEAVE

; cooldown(x19 AR*) -> w0 PortalCooldown of who waits, ENTITY_DELAY without one: until a portal is tried again
Lcool:
    ENTER 3*NV_SIZE
    ldp x9, x10, [x19, #AR_DATA]
    add x10, x9, x10
    stp x9, x10, [sp, #NV_PTR]
    mov w9, #TAG_COMPOUND
    str w9, [sp, #NV_TYPE]
    mov w20, #0
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "entity"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 1f
    add x0, sp, #2*NV_SIZE
    add x1, sp, #NV_SIZE
    CSTR x2, "PortalCooldown"
    bl _nbtr_get
    cmp w0, #TAG_INT
    b.ne 1f
    add x0, sp, #2*NV_SIZE
    bl _nbtr_int
    mov w20, w0
1:  cmp w20, #0
    mov w0, #ENTITY_DELAY
    csel w0, w20, w0, gt
    LEAVE

; Lland(x0 LVL*, w1 0 a tick of it begins, 1 later in the same one: nobody's time to try again runs)
Lland:
    ENTER RC_SIZE+8
    mov x20, x0
    mov w22, w1
    ADR x9, sr_on
    str wzr, [x9]
    bl _rt_time_ns
    mov x23, x0
    ADR x21, pe_list                    ; where the pointer to the next one is
1:  ldr x19, [x21]
    cbz x19, 9f
    ldr w9, [x19, #AR_PT+PT_DIM]
    ldr w10, [x20, #LVL_DIM]
    cmp w9, w10
    b.ne 8f
    ldr w9, [x19, #AR_STATE]
    cmp w9, #AS_KEPT
    b.eq 8f
    ldr w10, [x19, #AR_RETRY]
    cbz w10, 2f
    cbnz w22, 80f
    subs w10, w10, #1
    str w10, [x19, #AR_RETRY]
    b.ne 80f
2:  ldr w10, [x19, #AR_PT+PT_FLAGS]
    tbz w10, #0, 20f
    add x0, x19, #AR_PT+PT_AT           ; PTF_END: the place is known
    mov w1, #1
    bl Llit
    cbz w0, 80f
    b 5f
20: cmp w9, #AS_EXIT
    b.eq 3f
    cmp w9, #AS_NONE
    b.ne 21f
    add x0, x19, #AR_PT+PT_AT           ; what is built around it reaches no further than two chunks
    mov w1, #2
    bl Llit
    cbz w0, 80f
21: ldp w9, w10, [x19, #AR_PT+PT_AT]    ; also when he is far from there: the portal may be where he is
    ldr w10, [x19, #AR_PT+PT_AT+8]
    asr w9, w9, #4
    asr w10, w10, #4
    ADR x11, sr_at
    ldp w12, w13, [x11]
    ADR x11, sr_on
    ldr w11, [x11]
    cmp w9, w12
    ccmp w10, w13, #0, eq
    ccmp w11, #1, #0, eq
    b.eq 23f                            ; the same search again costs nothing
    bl _rt_time_ns                      ; another one may read from the disk: not after a long one in the same tick
    sub x0, x0, x23
    MOV32 x9, LAND_NS
    cmp x0, x9
    b.hs 80f
23: add x0, x19, #AR_PT
    add x1, x19, #AR_EXIT
    bl Lsearch
    cbnz w0, 22f
    ldr w9, [x19, #AR_STATE]
    cmp w9, #AS_NONE
    b.eq 4f
    mov w9, #AS_NONE
    str w9, [x19, #AR_STATE]
    b 80f
22: mov w9, #AS_EXIT
    str w9, [x19, #AR_STATE]
3:  add x0, x19, #AR_EXIT               ; it may be in a chunk that comes later
    mov w1, #2
    bl Llit
    cbz w0, 80f
    mov x0, x20
    add x1, x19, #AR_EXIT
    mov x2, sp
    bl _port_rect
    cbz w0, 31f
    mov x0, sp
    GOT x16, _tkt_rect
    blr x16
    b 5f
31: str wzr, [x19, #AR_STATE]           ; it is gone: another one, with the next tick
    b 80f
4:  mov x0, x20
    add x1, x19, #AR_PT
    mov x2, sp
    bl _port_build
    ADR x9, sr_on
    str wzr, [x9]
    cbnz w0, 5f
    bl Lcool                            ; no room for one now
    str w0, [x19, #AR_RETRY]
    b 80f
5:  mov x0, x19
    mov x1, sp
    bl Lplace
    cbz w0, 8f
    ldr x9, [x19]
    str x9, [x21]
    ldr x0, [x19, #AR_DATA]
    bl _free
    mov x0, x19
    bl _free
    ADR x9, pe_n
    ldr w10, [x9]
    sub w10, w10, #1
    str w10, [x9]
    ADR x9, pe_dirty
    mov w10, #1
    str w10, [x9]
    bl _rt_time_ns
    sub x0, x0, x23
    MOV32 x9, LAND_NS
    cmp x0, x9
    b.lo 1b
    b 9f
80: ldr w9, [x19, #AR_STATE]            ; its chunks are wanted: around the exit, or where that is looked for
    cmp w9, #AS_EXIT
    ldr w0, [x19, #AR_PT+PT_AT]
    ldr w1, [x19, #AR_PT+PT_AT+8]
    ldr w10, [x19, #AR_EXIT]
    ldr w11, [x19, #AR_EXIT+8]
    csel w0, w10, w0, eq
    csel w1, w11, w1, eq
    asr w0, w0, #4
    asr w1, w1, #4
    mov w2, #TKK_WAIT
    GOT x16, _tkt_add
    blr x16
8:  mov x21, x19
    b 1b
9:  LEAVE

FN _pe_late
    ADR x9, pe_list
    ldr x9, [x9]
    cbz x9, 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, #1
    bl Lland
    ldp x29, x30, [sp], #16
1:  mov w0, #0
    ret

FN _pe_want
    mov w0, #0
    ADR x9, pe_list
    ldr x9, [x9]
1:  cbz x9, 3f
    ldr w10, [x9, #AR_STATE]
    cmp w10, #AS_KEPT
    b.eq 2f
    ldr w10, [x9, #AR_PT+PT_DIM]
    mov w11, #1
    lsl w11, w11, w10
    orr w0, w0, w11
2:  ldr x9, [x9]
    b 1b
3:  ret

FN _pe_tick
    ENTER
    mov x19, x0
    ADR x9, _rm_active                  ; a server does this itself
    ldr w9, [x9]
    cbnz w9, 9f
    ADR x9, pe_open
    ldr w9, [x9]
    cbz w9, 9f
    ADR x9, gw_n
    ldr w9, [x9]
    cbz w9, 3f
    bl Lgates
3:  ADR x20, go_n
    str wzr, [x20]
    mov x0, x19
    ADR x1, Lone
    mov x2, #0
    bl _ent_each
    ldr w20, [x20]
    ADR x21, go_list
1:  cbz w20, 2f
    sub w20, w20, #1
    ldr x0, [x21]
    add x1, x21, #8
    ldr w2, [x21, #20]
    bl Lsend
    add x21, x21, #24
    b 1b
2:  ADR x9, pe_list
    ldr x9, [x9]
    cbz x9, 9f
    mov x0, x19
    mov w1, #0
    bl Lland
9:  LEAVE

FN _pe_flew
    ldr w10, [x0, #PP_TIMER]
    sub w10, w10, #1
    str w10, [x0, #PP_TIMER]
    ldr d0, [x0, #EN_POS]
    ldr d1, [x0, #EN_POS+16]
    ldr d2, [x0, #EN_PREV]
    ldr d3, [x0, #EN_PREV+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    fcvtms w4, d3
    asr w1, w1, #4
    asr w2, w2, #4
    cmp w1, w3, asr #4
    ccmp w10, #0, #4, eq
    b.le 2f
    cmp w2, w4, asr #4
    b.ne 2f
1:  ret
2:  ldr w9, [x0, #EN_OWNER]
    cbz w9, 1b
    ADR x10, _xpl_player_id
    ldr w10, [x10]
    cmp w9, w10
    b.eq 3f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    str x0, [sp, #24]
    mov w0, w9
    bl _ent_by_id                       ; a guest's
    mov x9, x0
    ldp w1, w2, [sp, #16]
    ldr x0, [sp, #24]
    ldp x29, x30, [sp], #32
    cbz x9, 1b
    ldr w9, [x9, #EN_TYPE]
    ADR x10, pe_player
    ldr w10, [x10]
    cmp w9, w10
    b.ne 1b
3:  mov w9, #PEARL_REFRESH
    str w9, [x0, #PP_TIMER]
    mov w0, w1
    mov w1, w2
    mov w2, #TKK_PEARL
    GOT x16, _tkt_add
    br x16

FN _pe_pearl
    ENTER DT_SIZE
    mov x19, x0
    ADR x9, _sv_vit
    ldr s0, [x9, #VT_HEALTH]
    fcmp s0, #0.0
    b.le 8f
    ADR x9, _bg_sleeping
    ldr w9, [x9]
    cbnz w9, 8f
    mov x20, #1
    ADR x9, _dim_place
    ldr w10, [x9]
    ADR x9, _dim_player
    ldr w9, [x9]
    cmp w9, w10
    b.eq 1f
    ADR x9, _dim_pl
    ldr x20, [x9]
    cbz x20, 8f
    mov w0, #DTK_PLACE
    GOT x16, _srv_dim                   ; not while others play in his world
    blr x16
    cbz w0, 8f
    ADR x9, _dim_place
    ldr w9, [x9]
    stp w9, wzr, [sp]                   ; DTK_PLACE
    ldp x9, x10, [x19, #EN_PREV]
    ldr x11, [x19, #EN_PREV+16]
    stp x9, x10, [sp, #DT_POS]
    str x11, [sp, #DT_POS+16]
    ldr x9, [x20, #PL_YAW]              ; and pitch
    str x9, [sp, #DT_YAW]
    stp xzr, xzr, [sp, #DT_VEL]
    str xzr, [sp, #DT_VEL+16]
    mov x0, sp
    bl _dim_go
    cbnz w0, 8f
    ADR x9, _dim_hurt
    mov w10, #1
    str w10, [x9]
    add x20, x20, #PL_POS
1:  ldr w9, [x19, #E_PCOOL]
    cmp w9, #0
    b.le 2f
    ADR x9, _port_cool
    mov w10, #OWNER_DELAY
    str w10, [x9]
2:  mov x0, x20
    LEAVE
8:  mov x0, #0
    LEAVE

FN _pe_count
    ADR x9, pe_n
    ldr w0, [x9]
    ret

; ---------------------------------------------------------------- the file

; Lpath(buf of PATH_CAP)
Lpath:
    mov x1, #PATH_CAP
    mov w2, #SP_ROOT
    ADR x3, Lfile
    b _save_path

; Lparse(x19 AR*): PT and AR_STATE from its compound (arrival_from_tag)
Lparse:
    ENTER 2*NV_SIZE                     ; [sp] the compound, [sp,#48] a tag
    add x20, x19, #AR_PT
    ldp x9, x10, [x19, #AR_DATA]
    add x10, x9, x10
    stp x9, x10, [sp, #NV_PTR]
    mov w9, #TAG_COMPOUND
    str w9, [sp, #NV_TYPE]
    mov w9, #AS_KEPT
    str w9, [x19, #AR_STATE]
.macro PGET key, type
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "\key"
    bl _nbtr_get
    cmp w0, #\type
.endm
    PGET "dimension", 8
    b.ne 9f
    ADR x22, dims
    mov w21, #0
1:  add x0, sp, #NV_SIZE
    ldr x1, [x22, w21, uxtw #3]
    bl _nbtr_is
    cbnz w0, 2f
    add w21, w21, #1
    cmp w21, #3
    b.lo 1b
    b 9f
2:  str w21, [x20, #PT_DIM]
.macro PGETI key, to
    PGET "\key", TAG_INT
    b.ne 9f
    add x0, sp, #NV_SIZE
    bl _nbtr_int
    str w0, [x20, #\to]
.endm
    PGETI "x", PT_AT
    PGETI "y", PT_AT+4
    PGETI "z", PT_AT+8
    PGET "entity", TAG_COMPOUND
    b.ne 9f
    mov w23, #1                         ; x_axis, end, end_entry
    PGET "x_axis", TAG_INT
    b.ne 3f
    add x0, sp, #NV_SIZE
    bl _nbtr_int
    cmp w0, #0
    cset w23, ne
3:  str w23, [x20, #PT_AXIS]
    mov w23, #0
    PGET "end", TAG_INT
    b.ne 4f
    add x0, sp, #NV_SIZE
    bl _nbtr_int
    cmp w0, #0
    cset w23, ne
4:  PGET "end_entry", TAG_INT
    b.ne 5f
    add x0, sp, #NV_SIZE
    bl _nbtr_int
    cmp w0, #0
    cset w9, ne
    orr w23, w23, w9, lsl #1
    b 6f
5:  cbz w23, 6f                         ; from before there was such a field: only at the End's spawn point (end.rs END_SPAWN)
    cmp w21, #2
    b.ne 6f
    ldp w9, w10, [x20, #PT_AT]
    ldr w11, [x20, #PT_AT+8]
    cmp w9, #100
    mov w12, #50
    ccmp w10, w12, #0, eq
    ccmp w11, #0, #0, eq
    cset w9, eq
    orr w23, w23, w9, lsl #1
6:  tbz w23, #0, 7f
    PGET "horizon_asm:exact", TAG_INT
    b.ne 61f
    orr w23, w23, #PTF_EXACT
61: PGET "horizon_asm:gate", TAG_INT
    b.ne 7f
    add x0, sp, #NV_SIZE
    bl _nbtr_int
    orr w23, w23, #PTF_GATE
    cmp w0, #2
    b.ne 7f
    orr w23, w23, #PTF_ONTO
7:  str w23, [x20, #PT_FLAGS]
.macro PGETN key, type, reg, to
    PGET "\key", \type
    b.ne 97f
    add x0, sp, #NV_SIZE
    bl _nbtr_num
.if \type == 5
    fcvt s0, d0
.endif
    str \reg, [x20, #\to]
97:
.endm
    fmov d0, #0.5
    str d0, [x20, #PT_OFF]
    fmov s0, #0.25
    stp s0, s0, [x20, #PT_W]
    PGETN "right", 6, d0, PT_OFF
    PGETN "up", 6, d0, PT_OFF+8
    PGETN "forward", 6, d0, PT_OFF+16
    PGETN "width", 5, s0, PT_W
    PGETN "height", 5, s0, PT_H
    str wzr, [x19, #AR_STATE]
9:  LEAVE

.set O_NI, 0
.set O_NV, 32
.set O_LEN, 80
.set O_PATH, 96
FN _pe_open
    ENTER (O_PATH+PATH_CAP)
    mov x19, x0
    ADR x20, pe_open
    ldr w9, [x20]
    cbnz w9, 9f
    mov w9, #1
    str w9, [x20]
    ADR x9, _rm_active
    ldr w9, [x9]
    cbnz w9, 9f
    bl Linit
    ADR x9, _ew_batch_fn
    ADR x10, Lbatch
    str x10, [x9]
    ; a journal has a list too, and that of a dimension he is not in would be finished after this one has written newer ones
    ldr w21, [x19, #LVL_DIM]
    mov w22, #0
    mov w23, #0
    mov x0, x19                         ; and one of all of them
    bl _entsave_recover_all
    mov w24, w0
1:  cmp w22, w21                        ; its own comes last
    b.ne 11f
    add w22, w22, #1
    b 2f
11: mov w0, w22
    bl Lfinish
    orr w24, w24, w0
    add w22, w22, #1
2:  cmp w22, #3
    b.lo 1b
    mov w0, w21
    bl Lfinish
    orr w24, w24, w0
    str w21, [x19, #LVL_DIM]
    cbz w23, 21f
    mov w0, w21
    bl _save_dim
    orr w24, w24, w0
21: cbz w24, 3f
    str wzr, [x20]                      ; not now: the world does not open
    mov w0, #-1
    LEAVE
; finish(w0 dimension) -> 0, or -1 its journal is still there. x19 LVL; w23 becomes 1 when save.s was turned to it
Lfinish:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w25, w0
    sub sp, sp, #PATH_CAP
    mov x0, sp
    mov x1, #PATH_CAP
    mov w2, #SP_ROOT
    ADR x9, journals
    ldr x3, [x9, x25, lsl #3]
    bl _save_path
    mov x0, sp
    mov w1, #0                          ; F_OK
    bl _fs_access
    mov w9, w0
    mov w0, #0
    cbnz w9, 1f
    mov w23, #1
    mov w0, w25
    bl _save_dim
    cbnz w0, 1f
    str w25, [x19, #LVL_DIM]
    mov x0, x19
    bl _entsave_recover
1:  mov sp, x29
    ldp x29, x30, [sp], #16
    ret
3:  add x0, sp, #O_PATH
    bl Lpath
    add x0, sp, #O_PATH
    mov w1, #0
    bl _fs_access
    cbnz w0, 9f                         ; nobody waits
    ADR x9, pe_bad
    mov w10, #1
    str w10, [x9]
    add x0, sp, #O_PATH
    add x1, sp, #O_LEN
    bl _rt_read_file
    cbz x0, 9f
    mov x21, x0
    ldr x1, [sp, #O_LEN]
    add x2, sp, #O_LEN
    MOV32 x3, MAX_NBT
    bl _nbt_inflate
    mov x22, x0
    mov x0, x21
    bl _free
    cbz x22, 9f
    add x0, sp, #O_NV
    mov x1, x22
    ldr x2, [sp, #O_LEN]
    bl _nbtr_root
    cbz w0, 8f
    add x0, sp, #O_NV
    add x1, sp, #O_NV
    CSTR x2, "arrivals"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 8f
    ldr w9, [sp, #O_NV+NV_COUNT]
    cbz w9, 5f
    ldr w9, [sp, #O_NV+NV_ELEM]
    cmp w9, #TAG_COMPOUND
    b.ne 8f
5:  add x0, sp, #O_NI
    add x1, sp, #O_NV
    bl _nbtr_iter
6:  add x0, sp, #O_NI
    add x1, sp, #O_NV
    bl _nbtr_next
    cbz w0, 7f
    ldp x0, x1, [sp, #O_NV+NV_PTR]
    sub x1, x1, x0
    bl Ladd
    mov x19, x0
    bl Lparse
    b 6b
7:  ADR x9, pe_bad
    str wzr, [x9]
    ADR x9, pe_dirty
    str wzr, [x9]
8:  mov x0, x22
    bl _free
9:  mov w0, #0
    LEAVE

; Lbatch(LVL*): the list goes along with the batch of entities that is being made, when it changed
Lbatch:
    ENTER (PATH_CAP+NW_SIZE+16)
    mov x19, x0
    ; Once: every batch is that of all levels, and the player's is always among them
    ADR x9, _dim_place
    ldr w9, [x9]
    ADR x10, _dim_player
    ldr w10, [x10]
    cmp w9, w10
    b.ne 9f
    ADR x20, pe_dirty
    ldr w9, [x20]
    cbz w9, 9f
    ADR x21, pe_bad
    ldr w9, [x21]
    cbz w9, 1f
    bl Laside
    cbnz w0, 9f                         ; the old one stays, and we try again with the next batch
    str wzr, [x21]
1:  add x23, sp, #PATH_CAP
    mov x0, x23
    bl _nbtw_init
    mov x0, x23
    CSTR x1, ""
    bl _nbtw_begin
    ADR x9, pe_n
    ldr w3, [x9]
    mov w2, #TAG_COMPOUND
    cmp w3, #0
    csel w2, w2, wzr, ne
    mov x0, x23
    CSTR x1, "arrivals"
    bl _nbtw_list
    ADR x22, pe_list
2:  ldr x22, [x22]
    cbz x22, 3f
    mov x0, x23
    ldp x1, x2, [x22, #AR_DATA]
    bl _nbtw_raw
    b 2b
3:  mov x0, x23
    bl _nbtw_end
    ldp x0, x1, [x23, #NW_BUF]
    add x2, sp, #PATH_CAP+NW_SIZE
    mov w3, #1                          ; gzip
    mov x4, #0
    bl _nbt_deflate
    mov x24, x0
    mov x0, x23
    bl _nbtw_free
    cbz x24, 9f
    mov x0, x19
    ADR x1, Lfile
    mov x2, x24
    ldr x3, [sp, #PATH_CAP+NW_SIZE]
    bl _entsave_put_file
    cbnz w0, 8f
    str wzr, [x20]
    LEAVE
8:  mov x0, x24
    bl _free
9:  LEAVE

; Laside() -> w0 0: the file has another name now, .dat.corrupt or .dat.corrupt.1 and so on (set_aside_unreadable); -1 it cannot
Laside:
    ENTER (2*PATH_CAP+16)
    mov x0, sp
    bl Lpath
    mov w19, #0
1:  mov x9, sp
    add x0, sp, #PATH_CAP
    mov x1, #PATH_CAP
    CSTR x2, "%s.corrupt.%d"
    CSTR x10, "%s.corrupt"
    cmp w19, #0
    csel x2, x10, x2, eq
    sub sp, sp, #16
    str x9, [sp]
    str x19, [sp, #8]
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #PATH_CAP
    mov w1, #0
    bl _fs_access
    cbnz w0, 2f
    add w19, w19, #1
    cmp w19, #1000
    b.lo 1b
    mov w0, #-1
    LEAVE
2:  mov x0, sp
    add x1, sp, #PATH_CAP
    bl _fs_rename
    LEAVE

FN _pe_close
    ENTER
    ADR x20, pe_list
    ldr x19, [x20]
    str xzr, [x20]
1:  cbz x19, 2f
    ldr x20, [x19]
    ldr x0, [x19, #AR_DATA]
    bl _free
    mov x0, x19
    bl _free
    mov x19, x20
    b 1b
2:
.irp v, pe_open, pe_bad, pe_dirty, pe_n, gw_n
    ADR x9, \v
    str wzr, [x9]
.endr
    ADR x9, _ew_batch_fn
    str xzr, [x9]
    LEAVE

; Without gateway.s nobody goes through one, without hanging.s nothing hangs. At the end of the file: what follows a weak definition may be moved with it
.globl _srv_dim
.weak_definition _srv_dim
.p2align 2
_srv_dim:                               ; serve.s
    mov w0, #1
    ret
.globl _gw_exit, _gw_land, _adv_state
.weak_definition _gw_exit
.weak_definition _gw_land
.weak_definition _adv_state
.globl _gw_state, _gw_ready, _gw_thing, _hang_moved, _tkt_at, _tkt_rect, _tkt_add, _lvl_rests
.weak_definition _tkt_add
.weak_definition _lvl_rests
.weak_definition _tkt_at
.weak_definition _tkt_rect
.weak_definition _hang_moved
.weak_definition _gw_state
.weak_definition _gw_ready
.weak_definition _gw_thing
.p2align 2
_gw_state:
    mov w0, #-1
    ret
_tkt_add:
_lvl_rests:
_tkt_at:
_tkt_rect:
_hang_moved:
_gw_ready:
_gw_thing:
_gw_exit:
_gw_land:
_adv_state:
    mov w0, #0
    ret

.include "leadweak.inc"
