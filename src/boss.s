; Bosses and mobs built from blocks: the wither (its shape, charge, flight, skulls, armour, block breaking,
; star, saving, boss bar) and the golem shapes. Main thread only. The manual is docs/PARITY-boss.md.
; Ported from reference/horizon/crates/horizon-client/src: block_pattern.rs, mobs/wither.rs, game/mobs/wither.rs,
; game/mobs/golems.rs, mobs/drops.rs. Every function names its source.
.set AI_DEFS_ONLY, 1
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "blk.inc"
.include "score.inc"
.include "advance.inc"
.include "ge.inc"
.include "../aicore.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
; LC of loot.s, as survive.s repeats it: what shearing asks for
.set LC_LEVEL, 0
.set LC_POS, 8
.set LC_TOOL, 48
.set LC_FLAGS, 72
.set LC_SEQS, 144
.set LC_SIZE, 160
.set LCF_POS, 1

; ================================================================ layouts
; The wither's own state. entmodel.s reads the first five.
.set W_COUNT, EN_DATA0+4        ; i32 charging ticks left (extra.counter)
.set W_HYAW, EN_DATA0+8         ; f32[2] yaw of the right and the left head (anim.v[0..2])
.set W_HPITCH, EN_DATA0+16      ; f32[2] their pitch (anim.v[2..4])
.set W_BREAK, EN_EXTRA+0        ; i32 ticks until it breaks the blocks around it (extra.counter2)
.set W_SIDE, EN_EXTRA+4         ; i32[2] targets of the side heads: a mob's EN_ID, -1 the player, 0 none (ints[0..2])
.set W_NEXT, EN_EXTRA+12        ; i32[2] age of their next decision (ints[2..4])
.set W_IDLE, EN_EXTRA+20        ; i32[2] decisions without a target (ints[4..6])
.set W_PSET, EN_EXTRA+28        ; u32 1 = W_POINT is set
.set W_POINT, EN_EXTRA+32       ; f64[3] where it flies to (extra.point)
.set W_AMB, EN_EXTRA+56         ; i32 ambient sound timer
.set W_BODY, EN_EXTRA+60        ; f32 body yaw before the living tick
.set G_FLAGSX, EN_DATA0+36     ; u32 the snow golem's flags as entmodel.s reads them (ED_FLAGS)
.set GX_SHEARED, 11             ; its bit DF_SHEARED: the pumpkin is off
.set ENEMIES, 48                ; room for the list of enemies
.set W_CHARGE, 220              ; wither.rs INVULNERABLE

.set XK_WITHER_SPAWN, 6         ; explode.s
.set PJF_DANGEROUS, 128         ; projectile.s, in EN_EXTRA+0 of a skull: the blue one
.set PB_BUILT, 512              ; passive.s, in EN_DATA0+8 of an iron golem: a player built it
.set IE_LIFE, EN_DATA0          ; itement.s: i32 age of an item
.set PLAYER_ID, 0x7fffffff      ; EN_OWNER of what belongs to the local player
.set PO_SIZE, 112               ; particle.s: options of a particle, f32[4] colour first
.set NV_SIZE, 48                ; nbt.s
.set TAG_STRING, 8
.set TAG_COMPOUND, 10

; PM: a found pattern
.set PM_CORNER, 0       ; i32[3] its front top left cell
.set PM_FWD, 12         ; u32 direction, D U N S W E
.set PM_F, 16           ; i32[3] forwards, up, right as steps
.set PM_U, 28
.set PM_R, 40
.set PM_W, 52           ; u32 width, height
.set PM_H, 56
.set PM_SIZE, 64

; bo: what init looked up
.set BO_READY, 0
.set BO_AIRST, 4        ; states
.set BO_ROSEST, 8
.set BO_AIR, 12         ; blocks
.set BO_ROSE, 16
.set BO_SKULL, 20
.set BO_WSKULL, 24
.set BO_PUMPKIN, 28
.set BO_JACK, 32
.set BO_SNOW, 36
.set BO_IRON, 40
.set BO_WATER, 44
.set BO_LAVA, 48
.set BO_ETWITHER, 52    ; entity types
.set BO_ETSKULL, 56
.set BO_ETWIND, 60
.set BO_ETIRON, 64
.set BO_ETSNOW, 68
.set BO_ETPLAYER, 72
.set BO_DARROW, 76      ; damage types
.set BO_DTRIDENT, 80
.set BO_DWIND, 84
.set BO_TFRIEND, 88     ; tags
.set BO_TIMMUNE, 92
.set BO_TKEEP, 96
.set BO_TSOUL, 100
.set BO_SAMB, 104       ; sound, items
.set BO_ISTAR, 108
.set BO_IROSE, 112
.set BO_PSMOKE, 116     ; T_* of particle.s
.set BO_PEFFECT, 120
.set BO_ETS, 128        ; ET*
.set BO_NOTIFY, 136     ; the hooks that were there before
.set BO_DEATH, 144
.set BO_SNOWST, 152     ; state of one layer of snow
.set BO_ETBALL, 156
.set BO_IBALL, 160
.set BO_ISHEARS, 164
.set BO_DFIRE, 168      ; on_fire
.set BO_SSHOOT, 172     ; sounds of the snow golem
.set BO_SSHEAR, 176
.set BO_SSNOW, 180
.set BO_LTSHEAR, 184    ; i32 loot table, -1 none
.set BO_BIOMES, 192     ; BI*
.set BO_NBIOMES, 200    ; u32
.set BO_HIT, 208        ; VH_HIT of _vit_hooks that was there before
.set BO_SIZE, 224
.set HEADS, 5
.zerofill __DATA,__bss,bo_heads_t,HEADS*8,2     ; {u32 item, u32 entity type + 1}: a worn head and whom it fools
.zerofill __DATA,__bss,_boss_hurt_by_fn,8,3     ; fn(EN*) or 0: this living thing hurt the player (alive.s keeps OW_BY)
.globl _boss_hurt_by_fn
.zerofill __DATA,__bss,bo_enemies,4*(ENEMIES+1),2   ; TL: Enemy
.zerofill __DATA,__bss,bo,BO_SIZE,4
.zerofill __DATA,__bss,bo_opts,2*PO_SIZE,4      ; colours of a powered and of a charging wither
.set MAXPICK, 1024
.zerofill __DATA,__bss,bo_pick,MAXPICK*4,2      ; what a side head may choose from

; BR: a shown boss bar
.set BR_ID, 0           ; u64
.set BR_EN, 8           ; i32 EN_ID
.set BR_PROG, 12        ; u32 bits of the progress it shows
.set BR_AGE, 16         ; u32 ticks it has been up
.set BR_SEEN, 20        ; u32 found in this tick
.set BR_KIND, 24        ; u32 1 = darkens the sky
.set BR_SIZE, 32
.set MAXBAR, 16
.zerofill __DATA,__bss,bo_bars,MAXBAR*BR_SIZE,3
.zerofill __DATA,__bss,bo_nbars,4,2
; Where the bars of withers and the dragon go, 0 = this player's screen (_ui_boss, _ui_boss_remove): serve.s, in a guest's turn
;   +0 fn(x0 id, x1 name or 0 = as it was, s0 progress, w2 color, w3 overlay, w4 flags: 1 dark sky, 2 music, 4 fog)   +8 fn(x0 id)
.comm _boss_bar_fn,16,3
; What of it is the player's: {address, bytes}, ended by 0. serve.s lets a guest's take its place
.section __DATA,__const
.p2align 3
.globl _boss_seat
_boss_seat:
    .quad bo_bars, MAXBAR*BR_SIZE       ; the bars this player sees
    .quad bo_nbars, 4
    .quad _boss_hurt_time, 8            ; when a mob last hurt them
    .quad _ef_shown, 12                 ; endfight.s: the dragon's bar
    .quad 0
.text

.macro SUB
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.endm
.macro RETSUB
    ldp x29, x30, [sp], #16
    ret
.endm
; \d = the f64 constant \v. Clobbers x9
.macro DCONST d, v
    adr x9, 7770f
    ldr \d, [x9]
    b 7771f
7770: .double \v
7771:
.endm
; \w = field \o of bo
.macro BO w, o
    adrp x16, bo@PAGE
    add x16, x16, bo@PAGEOFF
    ldr \w, [x16, #\o]
.endm
; x0 = the wither's random (x19)
.macro OWNRNG
    add x0, x19, #EN_RNG
.endm
; w1, w2, w3 = floor of the position of the entity in x19
.macro FLOORPOS
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
.endm
; eq = the entity in \e is alive and not removed. Clobbers w9, w10
.macro ALIVE e
    ldr w9, [\e, #EN_FLAGS]
    mov w10, #(EF2_ALIVE | EF2_REMOVED)
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
.endm

; ================================================================ shapes of blocks (block_pattern.rs)
; A pattern: u8 width, u8 height, then the rows from the top. Every pattern here is one block deep.
.set K_ANY, 0
.set K_AIR, 1
.set K_SKULL, 2         ; wither skeleton skull, on a wall or not
.set K_SOUL, 3          ; #wither_summon_base_blocks
.set K_HEAD, 4          ; carved pumpkin or jack o'lantern
.set K_SNOW, 5
.set K_IRON, 6
.section __TEXT,__const
bo_wither_full: .byte 3, 3,  2,2,2,  3,3,3,  1,3,1
bo_wither_base: .byte 3, 3,  0,0,0,  3,3,3,  1,3,1
bo_snow_full:   .byte 1, 3,  4,  5,  5
bo_snow_base:   .byte 1, 3,  0,  5,  5
bo_iron_full:   .byte 3, 3,  1,4,1,  6,6,6,  1,6,1
bo_iron_base:   .byte 3, 3,  1,0,1,  6,6,6,  1,6,1
.p2align 2
bo_dirs:        .long 0,-1,0,  0,1,0,  0,0,-1,  0,0,1,  -1,0,0,  1,0,0     ; D U N S W E
.text
.p2align 2

; bo_is(w0 state, w1 K_*) -> w0 1 when the state fits
bo_is:
    cbz w1, 8f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    bl _st_rec
    ldr w10, [sp, #16]
    ldp x29, x30, [sp], #32
    ldrh w1, [x0, #ST_BLOCK]
    ldr w9, [x0, #ST_FLAGS]
    adrp x11, bo@PAGE
    add x11, x11, bo@PAGEOFF
    cmp w10, #K_AIR
    b.eq 1f
    cmp w10, #K_SOUL
    b.eq 2f
    ldp w12, w13, [x11, #BO_SKULL]
    cmp w10, #K_SKULL
    b.eq 3f
    ldp w12, w13, [x11, #BO_PUMPKIN]
    cmp w10, #K_HEAD
    b.eq 3f
    ldp w12, w13, [x11, #BO_SNOW]
    cmp w10, #K_SNOW
    csel w12, w12, w13, eq
    mov w13, w12
3:  cmp w1, w12
    ccmp w1, w13, #4, ne
    cset w0, eq
    ret
1:  tst w9, #SF_AIR
    cset w0, ne
    ret
2:  ldr w0, [x11, #BO_TSOUL]
    b _tag_has
8:  mov w0, #1
    ret

; bo_cell(x0 const PM*, w1 across, w2 down) -> w1, w2, w3 the cell. Leaf. PatternMatch::block
bo_cell:
    mov w9, w1
    mov w10, w2
    ldp w1, w2, [x0, #PM_CORNER]
    ldr w3, [x0, #PM_CORNER+8]
    ldp w11, w12, [x0, #PM_U]
    ldr w13, [x0, #PM_U+8]
    msub w1, w11, w10, w1
    msub w2, w12, w10, w2
    msub w3, w13, w10, w3
    ldp w11, w12, [x0, #PM_R]
    ldr w13, [x0, #PM_R+8]
    madd w1, w11, w9, w1
    madd w2, w12, w9, w2
    madd w3, w13, w9, w3
    ret

; bo_find(LVL*, x1 pattern, w2 x, w3 y, w4 z, x5 PM *out) -> w0 1 when the pattern stands at or around the block.
; BlockPattern::find: corners from the block up to its largest side away, x first, then every way to turn it.
bo_find:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov x24, x5
    ldrb w9, [x20]
    ldrb w10, [x20, #1]
    stp w9, w10, [x24, #PM_W]
    cmp w9, w10
    csel w25, w9, w10, hi               ; the largest side
    mov w26, #0
1:  udiv w9, w26, w25                   ; corner n = dx + side * (dy + side * dz)
    msub w10, w9, w25, w26              ; dx
    udiv w11, w9, w25                   ; dz
    msub w12, w11, w25, w9              ; dy
    cmp w11, w25
    b.hs 8f
    add w10, w10, w21
    add w12, w12, w22
    add w11, w11, w23
    stp w10, w12, [x24, #PM_CORNER]
    str w11, [x24, #PM_CORNER+8]
    mov w27, #0                         ; forwards * 6 + up
2:  mov w9, #6
    udiv w10, w27, w9
    msub w11, w10, w9, w27
    lsr w12, w10, #1
    cmp w12, w11, lsr #1                ; the same axis
    b.eq 7f
    str w10, [x24, #PM_FWD]
    mov x0, x24
    bl bo_turn
    mov w28, #0
3:  ldp w9, w10, [x24, #PM_W]
    udiv w11, w28, w9                   ; down
    cmp w11, w10
    b.hs 9f                             ; every cell fits
    msub w1, w11, w9, w28
    mov w2, w11
    mov x0, x24
    bl bo_cell
    mov x0, x19
    bl _lvl_get
    add x9, x20, #2
    ldrb w1, [x9, w28, uxtw]
    bl bo_is
    cbz w0, 7f
    add w28, w28, #1
    b 3b
7:  add w27, w27, #1
    cmp w27, #36
    b.lo 2b
    add w26, w26, #1
    b 1b
8:  mov w0, #0
    LEAVE
9:  mov w0, #1
    LEAVE

; bo_turn(x0 PM*, w10 forwards, w11 up): the three steps. right = forwards x up. Leaf
bo_turn:
    adrp x9, bo_dirs@PAGE
    add x9, x9, bo_dirs@PAGEOFF
    mov w12, #12
    umaddl x10, w10, w12, x9
    umaddl x11, w11, w12, x9
    ldp w1, w2, [x10]
    ldr w3, [x10, #8]
    ldp w4, w5, [x11]
    ldr w6, [x11, #8]
    stp w1, w2, [x0, #PM_F]
    str w3, [x0, #PM_F+8]
    stp w4, w5, [x0, #PM_U]
    str w6, [x0, #PM_U+8]
    mul w12, w2, w6
    msub w12, w3, w5, w12
    mul w13, w3, w4
    msub w13, w1, w6, w13
    mul w14, w1, w5
    msub w14, w2, w4, w14
    stp w12, w13, [x0, #PM_R]
    str w14, [x0, #PM_R+8]
    ret

; bo_clear(LVL*, x1 const PM*): every cell becomes air without updates, with the particles and sound of a broken
; block. game/mobs/golems.rs clear_pattern_blocks, columns first
bo_clear:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, #0
1:  ldr w9, [x20, #PM_H]
    udiv w1, w21, w9
    msub w2, w1, w9, w21
    ldr w10, [x20, #PM_W]
    cmp w1, w10
    b.hs 9f
    mov x0, x20
    bl bo_cell
    mov w22, w1
    mov w23, w2
    mov w24, w3
    mov x0, x19
    bl _lvl_get
    mov w25, w0
    mov w1, #K_AIR
    bl bo_is
    cbnz w0, 2f
    mov x0, x19
    mov w1, w22
    mov w2, w23
    mov w3, w24
    BO w4, BO_AIRST
    mov w5, #2
    bl _blk_set
    mov x0, x19
    mov w1, #2001
    mov w2, w22
    mov w3, w23
    mov w4, w24
    mov w5, w25
    bl _lvl_event
2:  add w21, w21, #1
    b 1b
9:  LEAVE

; bo_settle(LVL*, x1 const PM*): the neighbours of every cleared cell hear of it. update_pattern_blocks
bo_settle:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, #0
1:  ldr w9, [x20, #PM_H]
    udiv w1, w21, w9
    msub w2, w1, w9, w21
    ldr w10, [x20, #PM_W]
    cmp w1, w10
    b.hs 9f
    mov x0, x20
    bl bo_cell
    mov x0, x19
    BO w4, BO_AIR
    bl bo_upd
    add w21, w21, #1
    b 1b
9:  LEAVE

; bo_upd(LVL*, w1 x, w2 y, w3 z, w4 block): Level.updateNeighborsAt
bo_upd:
    BXENTER
    PK x0, w1, w2, w3
    mov w1, w4
    bl _bx_upd
    LEAVE
; bo_destroy(LVL*, w1 x, w2 y, w3 z): Level.destroyBlock with its drops
bo_destroy:
    BXENTER
    PK x0, w1, w2, w3
    mov w1, #1
    bl _bx_destroy
    LEAVE
; bo_survives(LVL*, w1 x, w2 y, w3 z, w4 state) -> w0
bo_survives:
    BXENTER
    PK x0, w1, w2, w3
    mov w1, w4
    bl _bx_survive
    LEAVE

; ================================================================ building
; _boss_notify(LVL*, w1 x, w2 y, w3 z, w4 state, w5 NF_*): FX_NOTIFY of _blk_fx. What is not ours goes on
FN _boss_notify
    cmp w5, #NF_WITHER
    b.eq bo_build_wither
    cmp w5, #NF_GOLEM
    b.eq bo_build_golem
    BO x16, BO_NOTIFY
    cbz x16, 1f
    br x16
1:  ret

; bo_witness(EN* just built, w1 blocks): summoned_entity for the player whose box meets the mob's, grown by that much on every
; side; none for a spectator. game/mobs/golems.rs summon_witnesses, trigger_summoned
bo_witness:
    ADR x10, _ai_player
    ldr w9, [x10, #PV_FLAGS]
    tbz w9, #8, 1f                      ; TIF_PRESENT
    tst w9, #TIF_SPECTATOR
    b.ne 1f
    ldr x11, [x10, #PV_LEVEL]
    ldr x12, [x0, #EN_LEVEL]
    cmp x11, x12
    b.ne 1f
    BOXOF x0                            ; uses d6
    scvtf d6, w1
    fsub d0, d0, d6
    fsub d1, d1, d6
    fsub d2, d2, d6
    fadd d3, d3, d6
    fadd d4, d4, d6
    fadd d5, d5, d6
    ADR x10, _ai_player
    ldp d16, d17, [x10, #PV_BOX]
    ldp d18, d19, [x10, #(PV_BOX+16)]
    ldp d20, d21, [x10, #(PV_BOX+32)]
    fcmp d16, d3
    fccmp d17, d4, #0, mi
    fccmp d18, d5, #0, mi
    fccmp d0, d19, #0, mi
    fccmp d1, d20, #0, mi
    fccmp d2, d21, #0, mi
    b.pl 1f
    mov x1, x0
    mov w0, #TR_SUMMONED_ENTITY
    b _adv_entity
1:  ret

; bo_build_wither(LVL*, w1 x, w2 y, w3 z): WitherSkullBlock.checkSpawn. game/mobs/wither.rs check_wither_spawn
bo_build_wither:
    ENTER PM_SIZE
    mov x19, x0
    ldr w9, [x0, #LVL_DIFFICULTY]
    cbz w9, 9f
    mov w4, w3
    mov w3, w2
    mov w2, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w1, w2
    mov w2, w3
    mov w3, w4
    bl _lvl_get
    mov w1, #K_SKULL
    bl bo_is
    cbz w0, 9f
    mov x0, x19
    adrp x1, bo_wither_full@PAGE
    add x1, x1, bo_wither_full@PAGEOFF
    mov w2, w21
    mov w3, w22
    mov w4, w23
    mov x5, sp
    bl bo_find
    cbz w0, 9f
    mov x0, x19
    mov x1, sp
    bl bo_clear
    mov x0, sp
    mov w1, #1
    mov w2, #2
    bl bo_cell
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    DCONST d3, 0.55
    fadd d1, d1, d3
    mov x0, x19
    BO w1, BO_ETWITHER
    bl _ent_spawn
    cbz x0, 8f
    mov x20, x0
    ldr w9, [sp, #PM_FWD]               ; along x it looks along z
    cmp w9, #4
    mov w10, #0x42b40000                ; 90
    csel w9, wzr, w10, hs
    str w9, [x20, #EN_YAW]
    stp w9, w9, [x20, #EN_HEADYAW]
    str w9, [x20, #EN_PYAW]
    stp w9, w9, [x20, #EN_PHEADYAW]
    ldr w9, [x20, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x20, #EN_FLAGS]
    mov x0, x20
    bl _boss_charge
    mov x0, x20
    mov w1, #50
    bl bo_witness
8:  mov x0, x19
    mov x1, sp
    bl bo_settle
9:  LEAVE

; _boss_charge(EN *wither): WitherBoss.makeInvulnerable. Leaf
FN _boss_charge
    mov w9, #W_CHARGE
    str w9, [x0, #W_COUNT]
    ldr s0, [x0, #EN_MAXHP]
    fmov s1, #3.0
    fdiv s0, s0, s1
    str s0, [x0, #EN_HEALTH]
    ret

; bo_build_golem(LVL*, w1 x, w2 y, w3 z): CarvedPumpkinBlock.trySpawnGolem: snow, then iron. The copper golem is
; missing. game/mobs/golems.rs
bo_build_golem:
    ENTER PM_SIZE
    mov x19, x0
    mov w21, w1
    mov w22, w2
    mov w23, w3
    adrp x1, bo_snow_full@PAGE
    add x1, x1, bo_snow_full@PAGEOFF
    mov w2, w21
    mov w3, w22
    mov w4, w23
    mov x5, sp
    bl bo_find
    BO w25, BO_ETSNOW
    mov w26, #0
    cbnz w0, 1f
    mov x0, x19
    adrp x1, bo_iron_full@PAGE
    add x1, x1, bo_iron_full@PAGEOFF
    mov w2, w21
    mov w3, w22
    mov w4, w23
    mov x5, sp
    bl bo_find
    cbz w0, 9f
    BO w25, BO_ETIRON
    mov w26, #1
1:  mov x0, x19
    mov x1, sp
    bl bo_clear
    mov x0, sp
    mov w1, w26                         ; the lowest block of the middle column
    mov w2, #2
    bl bo_cell
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    DCONST d3, 0.05
    fadd d1, d1, d3
    mov x0, x19
    mov w1, w25
    bl _ent_spawn
    cbz x0, 2f
    mov x20, x0
    str wzr, [x0, #EN_YAW]
    stp wzr, wzr, [x0, #EN_HEADYAW]
    str wzr, [x0, #EN_PYAW]
    stp wzr, wzr, [x0, #EN_PHEADYAW]
    cbz w26, 11f
    bl _passive_new                     ; its constructor clears the animal's fields: before the bit, not at its first tick
    ldr w9, [x0, #EN_DATA0+8]
    orr w9, w9, #PB_BUILT
    str w9, [x0, #EN_DATA0+8]
11: mov x0, x20
    mov w1, #5
    bl bo_witness
2:  mov x0, x19
    mov x1, sp
    bl bo_settle
9:  LEAVE

; _boss_can_wither(LVL*, w1 x, w2 y, w3 z) -> w0 1 when a dispenser may place a wither skeleton skull there:
; WitherSkullBlock.canSpawnMob. The cell itself must be free, which the caller checks
FN _boss_can_wither
    ldr w9, [x0, #LVL_DIFFICULTY]
    cbz w9, 8f
    ldr w9, [x0, #LVL_DMINY]
    add w9, w9, #2
    cmp w2, w9
    b.lt 8f
    adrp x4, bo_wither_base@PAGE
    add x4, x4, bo_wither_base@PAGEOFF
    b bo_base
8:  mov w0, #0
    ret
; _boss_can_golem(LVL*, w1 x, w2 y, w3 z) -> w0 1 when a carved pumpkin there completes a golem: canSpawnGolem
FN _boss_can_golem
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x0, [sp, #16]
    stp w1, w2, [sp, #24]
    str w3, [sp, #32]
    adrp x4, bo_snow_base@PAGE
    add x4, x4, bo_snow_base@PAGEOFF
    bl bo_base
    cbnz w0, 1f
    ldr x0, [sp, #16]
    ldp w1, w2, [sp, #24]
    ldr w3, [sp, #32]
    adrp x4, bo_iron_base@PAGE
    add x4, x4, bo_iron_base@PAGEOFF
    bl bo_base
1:  ldp x29, x30, [sp], #48
    ret
; bo_base(LVL*, w1 x, w2 y, w3 z, x4 pattern) -> w0
bo_base:
    stp x29, x30, [sp, #-(16+PM_SIZE)]!
    mov x29, sp
    mov x9, x4
    mov w4, w3
    mov w3, w2
    mov w2, w1
    mov x1, x9
    add x5, sp, #16
    bl bo_find
    ldp x29, x30, [sp], #(16+PM_SIZE)
    ret

; ================================================================ the wither
.section __DATA,__const
.p2align 3
bo_goals:
    GOAL 0, bo_gl_nothing
    GOAL 2, _gl_ranged, bo_p_fire
    GOAL 5, _gl_stroll, bo_p_stroll
    GOAL 6, _gl_look_player, bo_p_look
    GOAL 7, _gl_look_around
    GOALS_END
bo_targets:
    GOAL 1, _gl_hurt_by, bo_p_hurt
    GOAL 2, _gl_nearest, bo_p_player
    GOAL 2, _gl_nearest, bo_p_mobs
    GOALS_END
bo_p_fire:   .double 1.0
             .long 40, 40
             .float 20.0
             .long 0
             .quad bo_fire
bo_p_stroll: .double 1.0
             .long 0, GSTF_FLY
             .float 0, 0
             .quad 0, 0
bo_p_look:   .float 8.0, 0
             .quad 0, 0
bo_p_hurt:   .quad 0, 0, 0, 0
bo_p_player: .long GNTF_PLAYER, -1
             .quad 0, bo_notfriend, 0, 0
             .double 0, 0
             .quad 0
bo_p_mobs:   .long GNTF_MOBS, -1
             .quad 0, bo_notfriend, 0, 0
             .double 0, 0
             .quad 0
.p2align 3
bo_spec:                                ; species.rs and wither.rs register
    .quad bo_goals, bo_targets
    .long SPF_FLOAT, NAV_FLY, MV_FLY, LK_DEFAULT
    .float 10.0, 0, 0, 0                ; SP_MP
    .space SP_FLYSPEED - SP_MP - 16
    .float 0.6
    .space SP_CUSTOM - SP_FLYSPEED - 4
    .quad bo_custom
    .space SP_SIZE - SP_CUSTOM - 8
.text
GOALDEF bo_gl_nothing, GF_MOVE | GF_LOOK | GF_JUMP, bo_charging
.p2align 2
bo_charging:                            ; WitherDoNothingGoal
    ldr w0, [x0, #W_COUNT]
    cmp w0, #0
    cset w0, gt
    ret

; bo_friend(w0 entity type) -> w0 1 in #wither_friends. wither.rs friend
bo_friend:
    mov w1, w0
    BO w0, BO_TFRIEND
    b _tag_has
; bo_living(EN*) -> w0 1 for a LivingEntity: only those have a health attribute. Leaf
bo_living:
    ldr w9, [x0, #EN_TYPE]
    BO x10, BO_ETS
    add x10, x10, x9, lsl #6
    ldr s0, [x10, #ET_HEALTH]
    fcmp s0, #0.0
    cset w0, gt
    ret
; bo_notfriend(EN*, who) -> w0: whom it hunts
bo_notfriend:
    SUB
    cmp x1, #1
    b.ne 1f
    BO w0, BO_ETPLAYER
    b 2f
1:  stp x1, xzr, [sp, #-16]!
    mov x0, x1
    bl bo_living
    ldp x1, xzr, [sp], #16
    cbz w0, 9f
    ldr w0, [x1, #EN_TYPE]
2:  bl bo_friend
    eor w0, w0, #1
9:  RETSUB

; bo_deg(d0 y, d1 x) -> s0: trig::atan2_degrees
bo_deg:
    SUB
    bl _proj_atan2
    MOV64 x9, 0x404ca5dc00000000        ; (double) (180f / (float) PI)
    fmov d1, x9
    fmul d0, d0, d1
    fcvt s0, d0
    RETSUB
; bo_wrap(s0) -> s0: living.rs wrap. The remainder of an f32 is exact, so f64 gives the same. Leaf
bo_wrap:
    fcvt d16, s0
    mov w9, #360
    scvtf d17, w9
    fdiv d18, d16, d17
    frintz d18, d18
    fmul d18, d18, d17                  ; exact: a whole number of turns
    fsub d16, d16, d18
    mov w9, #180
    scvtf d18, w9
    fcmp d16, d18
    b.lt 1f
    fsub d16, d16, d17
1:  fneg d18, d18
    fcmp d16, d18
    b.ge 2f
    fadd d16, d16, d17
2:  fcvt s0, d16
    ret
; _boss_rotlerp(s0 from, s1 to, s2 most) -> s0: wither.rs head_rotlerp, not wrapped
FN _boss_rotlerp
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp s0, s2, [sp, #16]
    fsub s0, s1, s0
    bl bo_wrap
    ldp s1, s2, [sp, #16]
    fneg s3, s2
    fmax s0, s0, s3
    fmin s0, s0, s2
    fadd s0, s1, s0
    ldp x29, x30, [sp], #32
    ret

; _boss_head(EN*, w1 head 0 middle, 1 right, 2 left, s0 body yaw) -> d0, d1, d2: wither.rs head_pos at scale 1
FN _boss_head
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    cbz w1, 1f
    sub w1, w1, #1
    scvtf s1, w1
    mov w9, #180
    scvtf s2, w9
    fmul s1, s2, s1
    fadd s0, s0, s1
    LITS s1, F_RAD
    fmul s0, s0, s1
    fcvt d0, s0
    str d0, [sp, #24]
    bl _jm_sin
    fcvt d0, s0
    str d0, [sp, #32]
    ldr d0, [sp, #24]
    bl _jm_cos
    fcvt d0, s0
    ldr d2, [sp, #32]
    DCONST d3, 1.3
    fmul d0, d0, d3
    fmul d2, d2, d3
    ldp d4, d5, [x19, #EN_POS]
    ldr d6, [x19, #EN_POS+16]
    fadd d0, d4, d0
    fadd d2, d6, d2
    DCONST d3, 2.2
    fadd d1, d5, d3
    b 9f
1:  ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fmov d3, #3.0
    fadd d1, d1, d3
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #64
    ret

; bo_event(EN*, w1 level event): at its feet, unless it is silent
bo_event:
    ldr w9, [x0, #E_PF]
    tbnz w9, #15, 1f                    ; PF_SILENT
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    fcvtms w2, d0
    fcvtms w3, d1
    fcvtms w4, d2
    mov w5, #0
    ldr x0, [x0, #EN_LEVEL]
    b _lvl_event
1:  ret

; _boss_shoot(EN*, w1 head, w2 1 = the blue skull, d0, d1, d2 at): performRangedAttack. wither.rs shoot
FN _boss_shoot
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    mov w1, #1024
    bl bo_event
    mov x0, x19
    mov w1, w20
    ldr s0, [x19, #EN_BODYYAW]
    bl _boss_head
    fsub d8, d8, d0
    fsub d9, d9, d1
    fsub d10, d10, d2
    ldr x0, [x19, #EN_LEVEL]
    BO w1, BO_ETSKULL
    ldr w2, [x19, #EN_ID]
    bl _proj_new
    cbz x0, 9f
    mov x22, x0
    ldr s0, [x19, #EN_YAW]              ; shot_by: Entity.setRot
    bl bo_turns
    str s0, [x22, #EN_YAW]
    str s0, [x22, #EN_PYAW]
    ldr s0, [x19, #EN_PITCH]
    bl bo_turns
    mov w9, #90
    scvtf s1, w9
    fmin s0, s0, s1
    fneg s1, s1
    fmax s0, s0, s1
    str s0, [x22, #EN_PITCH]
    str s0, [x22, #EN_PPITCH]
    cbz w21, 1f
    ldr w9, [x22, #EN_EXTRA]
    orr w9, w9, #PJF_DANGEROUS
    str w9, [x22, #EN_EXTRA]
1:  mov x0, x22
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _proj_hurl
9:  LEAVE
; bo_turns(s0) -> s0 % 360. Leaf
bo_turns:
    fcvt d16, s0
    mov w9, #360
    scvtf d17, w9
    fdiv d18, d16, d17
    frintz d18, d18
    fmul d18, d18, d17
    fsub d16, d16, d18
    fcvt s0, d16
    ret

; bo_fire(EN*, who, s0): the middle head at its target, one skull in a thousand blue
bo_fire:
    ENTER TI_SIZE
    mov x19, x0
    mov x0, x1
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    OWNRNG
    bl _lr_float
    MOV32 w9, 0x3a83126f                ; 0.001
    fmov s1, w9
    fcmp s0, s1
    cset w2, mi
    mov x0, x19
    mov x1, sp
    mov w3, #0
    bl bo_volley
9:  LEAVE
; bo_volley(EN*, x1 const TI*, w2 blue, w3 head): at half the height of its eyes
bo_volley:
    ldp d0, d1, [x1, #TI_POS]
    ldr d2, [x1, #TI_POS+16]
    ldr d3, [x1, #TI_EYEY]
    fsub d3, d3, d1
    fmov d4, #0.5
    fmul d3, d3, d4
    fadd d1, d1, d3
    mov w1, w3
    b _boss_shoot

; bo_powered(EN*) -> w0: at half its health or less. Leaf
bo_powered:
    ldp s0, s1, [x0, #EN_HEALTH]
    fmov s2, #0.5
    fmul s1, s1, s2
    fcmp s0, s1
    cset w0, ls
    ret

; _boss_steer(EN*): WitherBoss.aiStep before travel. wither.rs steer
FN _boss_steer
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    DCONST d7, 0.6
    fmul d1, d1, d7
    ldr w9, [x19, #W_PSET]
    cbz w9, 3f
    ldr x9, [x19, #EN_TARGET]
    cbz x9, 3f
    ldr d3, [x19, #W_POINT]
    ldr d4, [x19, #W_POINT+8]
    ldr d5, [x19, #W_POINT+16]
    ldp d16, d17, [x19, #EN_POS]
    ldr d18, [x19, #EN_POS+16]
    fcmp d17, d4
    b.mi 1f
    ldp s20, s21, [x19, #EN_HEALTH]
    fmov s22, #0.5
    fmul s21, s21, s22
    fcmp s20, s21
    b.ls 2f                             ; powered: it comes down to its target
    fmov d19, #5.0
    fadd d19, d4, d19
    fcmp d17, d19
    b.pl 2f
1:  movi d6, #0
    fmaxnm d1, d1, d6
    LITSD 6, F_0_6
    fmul d6, d1, d6
    DCONST d19, 0.3
    fsub d6, d19, d6
    fadd d1, d1, d6
2:  fsub d3, d3, d16
    fsub d5, d5, d18
    fmul d20, d3, d3
    fmul d21, d5, d5
    fadd d20, d20, d21
    fmov d21, #9.0
    fcmp d20, d21
    b.le 3f
    fsqrt d20, d20
    DCONST d19, 0.3
    fdiv d3, d3, d20
    fmul d3, d3, d19
    fmul d21, d0, d7
    fsub d3, d3, d21
    fadd d0, d0, d3
    fdiv d5, d5, d20
    fmul d5, d5, d19
    fmul d21, d2, d7
    fsub d5, d5, d21
    fadd d2, d2, d5
3:  stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
    fmul d3, d0, d0
    fmul d4, d2, d2
    fadd d3, d3, d4
    DCONST d4, 0.05
    fcmp d3, d4
    b.le 9f
    fmov d1, d0
    fmov d0, d2
    bl _proj_atan2
    fcvt s0, d0
    MOV64 x9, 0x404ca5dc00000000
    fmov d1, x9
    fcvt s1, d1
    fmul s0, s0, s1
    mov w9, #90
    scvtf s1, w9
    fsub s0, s0, s1
    str s0, [x19, #EN_YAW]
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; bo_side(w0 W_SIDE id, x1 TI*) -> who, or 0 when that target is gone. wither.rs target_pos
bo_side:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x1
    mov x20, #0
    cbz w0, 9f
    cmn w0, #1
    b.eq 1f
    bl _ent_by_id
    cbz x0, 9f
    mov x20, x0
    b 2f
1:  mov x20, #1
2:  mov x0, x20
    mov x1, x19
    bl _ai_info
    cbz w0, 8f
    ldr w9, [x19, #TI_FLAGS]
    tbz w9, #0, 8f
    mov w10, #(TIF_CREATIVE | TIF_SPECTATOR | TIF_HIDDEN)
    cmp x20, #1
    b.ne 9f
    tst w9, w10
    b.eq 9f
8:  mov x20, #0
9:  mov x0, x20
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; PKX: what bo_consider needs. EN *wither, u32 found
.set PKX_EN, 0
.set PKX_N, 8
; bo_near(x0 EN*, x1 const f64[3]) -> w0: within 20 blocks aside and 8 up or down. Leaf
bo_near:
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    ldp d3, d4, [x1]
    ldr d5, [x1, #16]
    fmov d6, #20.0
    fmov d7, #8.0
    fabd d0, d3, d0
    fabd d1, d4, d1
    fabd d2, d5, d2
    fcmp d0, d6
    fccmp d1, d7, #2, ls
    fccmp d2, d6, #2, ls
    cset w0, ls
    ret
; bo_consider(EN *other, x1 PKX*): one of _ent_each
bo_consider:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x1
    ALIVE x19
    b.ne 9f
    ldr x0, [x20, #PKX_EN]
    cmp x0, x19
    b.eq 9f
    add x1, x19, #EN_POS
    bl bo_near
    cbz w0, 9f
    ldr x0, [x20, #PKX_EN]
    mov x1, x19
    bl bo_notfriend
    cbz w0, 9f
    ldr x0, [x20, #PKX_EN]
    mov x1, x19
    fmov d0, #20.0
    bl _ai_can_target
    cbz w0, 9f
    ldr w0, [x19, #EN_ID]
    mov x1, x20
    bl bo_note
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
bo_note:                                ; (w0 id, x1 PKX*). Leaf
    ldr w9, [x1, #PKX_N]
    cmp w9, #MAXPICK
    b.hs 1f
    adrp x10, bo_pick@PAGE
    add x10, x10, bo_pick@PAGEOFF
    str w0, [x10, w9, uxtw #2]
    add w9, w9, #1
    str w9, [x1, #PKX_N]
1:  ret

; bo_choose(EN*) -> w0 the id a side head picks, or 0
bo_choose:
    ENTER TI_SIZE + 16
    mov x19, x0
    str x19, [sp, #PKX_EN]
    str xzr, [sp, #PKX_N]
    ldr x0, [x19, #EN_LEVEL]
    ADR x1, bo_consider
    mov x2, sp
    bl _ent_each
    mov w0, #-1
    add x1, sp, #16
    bl bo_side
    cbz x0, 1f
    mov x0, x19
    add x1, sp, #16 + TI_POS
    bl bo_near
    cbz w0, 1f
    mov x0, x19
    mov x1, #1
    bl bo_notfriend
    cbz w0, 1f
    mov x0, x19
    mov x1, #1
    fmov d0, #20.0
    bl _ai_can_target
    cbz w0, 1f
    mov w0, #-1
    mov x1, sp
    bl bo_note
1:  ldr w1, [sp, #PKX_N]
    mov w0, #0
    cbz w1, 9f
    OWNRNG
    bl _lr_bound
    adrp x10, bo_pick@PAGE
    add x10, x10, bo_pick@PAGEOFF
    ldr w0, [x10, w0, uxtw #2]
9:  LEAVE

; bo_custom(EN*, AI*): WitherBoss.customServerAiStep. wither.rs custom_server_ai_step
bo_custom:
    ENTER TI_SIZE
    mov x19, x0
    ldr w21, [x19, #EN_AGE]
    ldr w20, [x19, #W_COUNT]
    cmp w20, #0
    b.le 3f
    subs w20, w20, #1
    str w20, [x19, #W_COUNT]
    b.gt 1f
    ldr x0, [x19, #EN_LEVEL]            ; the charge is over
    mov w1, #XK_WITHER_SPAWN
    mov x2, x19
    mov x3, #0
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr s3, [x19, #E_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    movi d3, #0
    bl _explode_as
    mov x0, x19
    mov w1, #1023
    bl bo_event
1:  mov w9, #10
    udiv w10, w21, w9
    msub w10, w10, w9, w21
    cbnz w10, 99f
    mov x0, x19
    fmov s0, #10.0
    bl _ent_heal
    b 99f

3:  str wzr, [x19, #W_PSET]
    mov x0, x19
    bl _ai_target
    mov x1, sp
    bl _ai_info
    cbz w0, 4f
    ldp d0, d1, [sp, #TI_POS]
    ldr d2, [sp, #TI_POS+16]
    str d0, [x19, #W_POINT]
    str d1, [x19, #W_POINT+8]
    str d2, [x19, #W_POINT+16]
    mov w9, #1
    str w9, [x19, #W_PSET]
4:  mov w22, #0                         ; the side heads, k
5:  add x23, x19, w22, uxtw #2
    ldr w9, [x23, #W_NEXT]
    cmp w21, w9
    b.lt 8f
    OWNRNG
    mov w1, #10
    bl _lr_bound
    add w9, w21, #10
    add w9, w9, w0
    str w9, [x23, #W_NEXT]
    ldr x9, [x19, #EN_LEVEL]
    ldr w9, [x9, #LVL_DIFFICULTY]
    cmp w9, #2
    b.lo 6f
    ldr w9, [x23, #W_IDLE]
    add w9, w9, #1
    str w9, [x23, #W_IDLE]
    cmp w9, #16
    b.le 6f
    fmov d1, #10.0                      ; nobody for a while: a blue skull anywhere
    ldr d0, [x19, #EN_POS]
    bl bo_between
    fmov d8, d0
    fmov d1, #5.0
    ldr d0, [x19, #EN_POS+8]
    bl bo_between
    fmov d9, d0
    fmov d1, #10.0
    ldr d0, [x19, #EN_POS+16]
    bl bo_between
    fmov d2, d0
    fmov d1, d9
    fmov d0, d8
    mov x0, x19
    add w1, w22, #2                     ; wither.rs passes i + 1 for the heads 1 and 2
    mov w2, #1
    bl _boss_shoot
    str wzr, [x23, #W_IDLE]
6:  ldr w0, [x23, #W_SIDE]
    cbz w0, 7f
    mov x1, sp
    bl bo_side
    mov x24, x0
    cbz x24, 65f
    ldp d0, d1, [sp, #TI_POS]
    ldr d2, [sp, #TI_POS+16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    mov w9, #900
    scvtf d1, w9
    fcmp d0, d1
    b.hi 65f
    mov x0, x19
    mov x1, x24
    bl _ai_sees
    cbz w0, 65f
    mov x0, x19
    mov x1, sp
    mov w2, #0
    add w3, w22, #2
    bl bo_volley
    OWNRNG
    mov w1, #20
    bl _lr_bound
    add w9, w21, #40
    add w9, w9, w0
    str w9, [x23, #W_NEXT]
    str wzr, [x23, #W_IDLE]
    b 8f
65: str wzr, [x23, #W_SIDE]
    b 8f
7:  mov x0, x19
    bl bo_choose
    cbz w0, 8f
    str w0, [x23, #W_SIDE]
8:  add w22, w22, #1
    cmp w22, #2
    b.lo 5b
    ldr w9, [x19, #W_BREAK]
    cmp w9, #0
    b.le 9f
    sub w9, w9, #1
    str w9, [x19, #W_BREAK]
    cbnz w9, 9f
    ADR x9, _ent_g
    ldr w9, [x9, #G_GRIEF]
    cbz w9, 9f
    mov x0, x19
    bl bo_smash
9:  mov w9, #20
    udiv w10, w21, w9
    msub w10, w10, w9, w21
    cbnz w10, 99f
    mov x0, x19
    fmov s0, #1.0
    bl _ent_heal
99: LEAVE
; bo_between(d0 middle, d1 reach) -> d0: Mth.nextDouble(random, middle - reach, middle + reach) of x19's random
bo_between:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    fsub d2, d0, d1
    fadd d3, d0, d1
    fsub d3, d3, d2
    stp d2, d3, [sp, #16]
    OWNRNG
    bl _lr_double
    ldp d2, d3, [sp, #16]
    fmul d0, d0, d3
    fadd d0, d0, d2
    ldp x29, x30, [sp], #32
    ret

; bo_smash(EN*): it breaks what is around it, half a second after it was hurt
bo_smash:
    ENTER 32
    mov x19, x0
    ldr x20, [x19, #EN_LEVEL]
    ldp s0, s1, [x19, #EN_WIDTH]
    fmov s2, #0.5
    fmul s0, s0, s2
    fmov s2, #1.0
    fadd s0, s0, s2
    fcvtms w9, s0                       ; aside
    fcvtms w10, s1                      ; up
    FLOORPOS
    stp w2, w3, [sp]
    add w27, w1, w9                     ; last x, y, z
    add w28, w2, w10
    add w26, w3, w9
    sub w21, w1, w9
    sub w9, w3, w9
    str w9, [sp, #8]                    ; first z
    mov w25, #0
1:  ldr w22, [sp]
2:  ldr w23, [sp, #8]
3:  mov x0, x20
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tst w9, #SF_AIR
    b.ne 4f
    ldrh w24, [x0, #ST_BLOCK]
    BO w0, BO_TKEEP
    mov w1, w24
    bl _tag_has
    cbnz w0, 4f
    mov x0, x20
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl bo_destroy
    BO w9, BO_WATER
    BO w10, BO_LAVA
    cmp w24, w9
    ccmp w24, w10, #4, ne
    csinc w25, w25, wzr, eq             ; a liquid stays what it is
4:  add w23, w23, #1
    cmp w23, w26
    b.le 3b
    add w22, w22, #1
    cmp w22, w28
    b.le 2b
    add w21, w21, #1
    cmp w21, w27
    b.le 1b
    cbz w25, 9f
    mov x0, x19
    mov w1, #1022
    bl bo_event
9:  LEAVE

; _boss_wither_tick(EN*): the whole tick
FN _boss_wither_tick
    ENTER
    mov x19, x0
    ALIVE x19
    b.eq 1f
    mov x1, #0
    bl _ent_living_tick
    LEAVE
1:  ldr x9, [x19, #EN_AI]
    cbnz x9, 2f
    ADR x1, bo_spec
    bl _ai_new
2:  str wzr, [x19, #EN_NOACTION]
    str wzr, [x19, #E_NEFF]             ; canBeAffected and addEffect are false, makeStuckInBlock does nothing
    str xzr, [x19, #E_STUCK]
    str xzr, [x19, #E_STUCK+8]
    str xzr, [x19, #E_STUCK+16]
    mov x0, x19
    bl _boss_steer
    BO w0, BO_SAMB
    mov w1, #80
    bl bo_ambient
    ldr w9, [x19, #EN_BODYYAW]
    str w9, [x19, #W_BODY]
    mov x0, x19
    mov x1, #0
    bl _ent_living_tick
    ALIVE x19
    b.ne 9f
    bl bo_heads
    bl bo_shed
9:  LEAVE

; bo_ambient(x19 EN*, w0 sound, w1 interval): Mob.baseTick's ambient sound
bo_ambient:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    OWNRNG
    mov w1, #1000
    bl _lr_bound
    ldr w9, [x19, #W_AMB]
    add w10, w9, #1
    str w10, [x19, #W_AMB]
    cmp w0, w9
    b.ge 9f
    ldr w9, [sp, #20]
    neg w9, w9
    str w9, [x19, #W_AMB]
    ldr w9, [x19, #E_PF]
    tbnz w9, #15, 9f
    mov x0, x19
    bl _ent_voice_pitch
    fmov s4, s0
    fmov s3, #1.0
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr x0, [x19, #EN_LEVEL]
    ldr w1, [sp, #16]
    bl _lvl_sound
9:  ldp x29, x30, [sp], #32
    ret

; bo_heads(x19 EN*): the side heads turn to their targets, or back to the body. wither.rs turn_heads
bo_heads:
    ENTER TI_SIZE
    mov w22, #0
1:  add x23, x19, w22, uxtw #2
    ldr w0, [x23, #W_SIDE]
    mov x1, sp
    bl bo_side
    cbnz x0, 2f
    ldr s0, [x23, #W_HYAW]
    ldr s1, [x19, #W_BODY]
    b 3f
2:  mov x0, x19
    add w1, w22, #1
    ldr s0, [x19, #W_BODY]
    bl _boss_head
    ldr d3, [sp, #TI_POS]
    ldr d4, [sp, #TI_EYEY]
    ldr d5, [sp, #TI_POS+16]
    fsub d8, d3, d0
    fsub d9, d4, d1
    fsub d10, d5, d2
    fmov d0, d10
    fmov d1, d8
    bl bo_deg
    mov w9, #90
    scvtf s1, w9
    fsub s11, s0, s1
    fmul d1, d8, d8
    fmul d2, d10, d10
    fadd d1, d1, d2
    fsqrt d1, d1
    fmov d0, d9
    bl bo_deg
    fneg s1, s0
    ldr s0, [x23, #W_HPITCH]
    mov w9, #40
    scvtf s2, w9
    bl _boss_rotlerp
    str s0, [x23, #W_HPITCH]
    ldr s0, [x23, #W_HYAW]
    fmov s1, s11
3:  fmov s2, #10.0
    bl _boss_rotlerp
    str s0, [x23, #W_HYAW]
    add w22, w22, #1
    cmp w22, #2
    b.lo 1b
    LEAVE

; bo_shed(x19 EN*): smoke at the heads, the armour's shimmer, the cloud of the charge. wither.rs head_particles
bo_shed:
    ENTER 32
    mov x0, x19
    bl bo_powered
    mov w23, w0
    mov w22, #0
1:  mov x0, x19
    mov w1, w22
    ldr s0, [x19, #W_BODY]
    bl _boss_head
    stp d0, d1, [sp]
    str d2, [sp, #16]
    bl bo_jitter
    BO w0, BO_PSMOKE
    mov x1, #0
    bl bo_puff
    cbz w23, 2f
    ldr x0, [x19, #EN_LEVEL]
    add x0, x0, #LVL_RNG
    mov w1, #4
    bl _lr_bound
    cbnz w0, 2f
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    bl bo_jitter
    BO w0, BO_PEFFECT
    ADR x1, bo_opts
    bl bo_puff
2:  add w22, w22, #1
    cmp w22, #3
    b.lo 1b
    ldr w9, [x19, #W_COUNT]
    cmp w9, #0
    b.le 9f
    mov w22, #3
3:  OWNRNG
    bl _lr_gauss
    ldr d1, [x19, #EN_POS]
    fadd d8, d1, d0
    OWNRNG
    bl _lr_float
    fcvt d0, s0
    DCONST d1, 3.3
    fmul d0, d0, d1
    ldr d1, [x19, #EN_POS+8]
    fadd d9, d1, d0
    OWNRNG
    bl _lr_gauss
    ldr d1, [x19, #EN_POS+16]
    fadd d2, d1, d0
    fmov d1, d9
    fmov d0, d8
    BO w0, BO_PEFFECT
    ADR x1, bo_opts + PO_SIZE
    bl bo_puff
    subs w22, w22, #1
    b.ne 3b
9:  LEAVE
; bo_jitter(d0-d2) -> d0-d2 moved by its own gaussians times 0.3
bo_jitter:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp d8, d9, [sp, #16]
    str d10, [sp, #32]
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    bl 1f
    fadd d8, d8, d0
    bl 1f
    fadd d9, d9, d0
    bl 1f
    fadd d2, d10, d0
    fmov d1, d9
    fmov d0, d8
    ldp d8, d9, [sp, #16]
    ldr d10, [sp, #32]
    ldp x29, x30, [sp], #48
    ret
1:  SUB
    OWNRNG
    bl _lr_gauss
    DCONST d1, 0.3
    fmul d0, d0, d1
    RETSUB
; bo_puff(w0 T_*, x1 options or 0, d0-d2 at)
bo_puff:
    movi d3, #0
    movi d4, #0
    movi d5, #0
    tbnz w0, #31, 1f
    b _pt_add
1:  ret

; ---------------------------------------------------------------- hurt
; bo_shield(EN *attacker) -> w0 1 for a wither or one of its friends. wither.rs shielded_from
bo_shield:
    ldr w0, [x0, #EN_TYPE]
    BO w9, BO_ETWITHER
    cmp w0, w9
    b.ne bo_friend
    mov w0, #1
    ret

; _boss_wither_hurt(EN*, w1 damage type, s0 amount, x2 attacker) -> w0: WitherBoss.hurtServer. wither.rs accepts
FN _boss_wither_hurt
    ENTER
    mov x19, x0
    mov w20, w1
    fmov s8, s0
    mov x21, x2
    ALIVE x19
    b.ne 7f
    ADR x9, _ent_g
    ldr x9, [x9, #G_DMG]
    ldr w22, [x9, w20, uxtw #2]         ; DB_*
    tbnz w22, #0, 8f                    ; fire immune
    ldr w9, [x19, #E_PF]
    tst w9, #PF_INVULN
    b.eq 1f
    tst w22, #DB_NOINVUL
    b.eq 8f
1:  mov w23, #0                         ; 1 = a wind charge of the player
    cbz x21, 3f
    cmp x21, #1
    b.ne 2f
    BO w0, BO_ETPLAYER
    bl bo_friend
    cbnz w0, 8f
    mov w23, #1
    b 3f
2:  mov x0, x21
    bl bo_shield
    cbnz w0, 8f
    ldr w9, [x21, #EN_TYPE]
    BO w10, BO_ETWIND
    cmp w9, w10
    cset w23, eq
    ldr w0, [x21, #EN_OWNER]            ; who shot it
    cmp w0, #0
    b.le 3f
    MOV32 w9, PLAYER_ID
    cmp w0, w9
    b.eq 3f
    bl _ent_by_id
    cbz x0, 3f
    bl bo_shield
    cbnz w0, 8f
3:  BO w0, BO_TIMMUNE
    mov w1, w20
    bl _tag_has
    cbnz w0, 8f
    ldr w9, [x19, #W_COUNT]
    cmp w9, #0
    b.le 4f
    tst w22, #DB_NOINVUL
    b.eq 8f
4:  mov x0, x19
    bl bo_powered
    cbz w0, 5f
    BO w9, BO_DARROW
    BO w10, BO_DTRIDENT
    cmp w20, w9
    ccmp w20, w10, #4, ne
    b.eq 8f
    BO w9, BO_DWIND
    cmp w20, w9
    ccmp w23, #1, #0, eq
    b.eq 8f
5:  ldr w9, [x19, #W_BREAK]
    cmp w9, #0
    b.gt 6f
    mov w9, #20
    str w9, [x19, #W_BREAK]
6:  add x11, x19, #W_IDLE
    ldp w9, w10, [x11]
    add w9, w9, #3
    add w10, w10, #3
    stp w9, w10, [x11]
    mov w26, #80
    bl bo_hit
    LEAVE
7:  bl 77f
    LEAVE
8:  mov w0, #0
    LEAVE
77: mov x0, x19
    mov w1, w20
    fmov s0, s8
    mov x2, x21
    b _ent_living_hurt
; bo_hit(x19 EN*, w20 damage type, s8 amount, x21 attacker, w26 ambient interval) -> w0: the living rules, then
; Mob.playHurtSound puts the ambient sound off. Changes x24, x25
bo_hit:
    SUB
    ldr w24, [x19, #EN_HURTTIME]        ; a mark: a hit outside the cooldown writes its own time over it
    mov w9, #-1
    str w9, [x19, #EN_HURTTIME]
    bl 77b
    mov w25, w0
    ldr w9, [x19, #EN_HURTTIME]
    cmn w9, #1
    b.ne 61f
    str w24, [x19, #EN_HURTTIME]
    b 62f
61: ldr s0, [x19, #EN_HEALTH]           ; Mob.playHurtSound
    fcmp s0, #0.0
    b.ls 62f
    neg w9, w26
    str w9, [x19, #W_AMB]
62: mov w0, w25
    RETSUB

; bo_wither_death(EN*, w1, x2): the type's own death, after the hook
bo_wither_death:
    b _ai_free

; ================================================================ the snow golem (golem.rs)
.section __DATA,__const
.p2align 3
bo_sgoals:
    GOAL 1, _gl_ranged, bo_p_throw
    GOAL 2, _gl_stroll, bo_p_sstroll
    GOAL 3, _gl_look_player, bo_p_slook
    GOAL 4, _gl_look_around
    GOALS_END
bo_stargets:
    GOAL 1, _gl_nearest, bo_p_enemy
    GOALS_END
bo_p_throw:   .double 1.25
              .long 20, 20
              .float 10.0
              .long 0
              .quad bo_snowball
bo_p_sstroll: .double 1.0
              .long 0, GSTF_DRY
              .float 1.0000001e-5, 0
              .quad 0, 0
bo_p_slook:   .float 6.0, 0
              .quad 0, 0
bo_p_enemy:   .long GNTF_SEE | GNTF_MOBS, 0
              .quad bo_enemies, 0, 0, 0
              .double 0, 0
              .quad 0
bo_sspec:
    .quad bo_sgoals, bo_stargets
    .long 0, NAV_GROUND, MV_GROUND, LK_DEFAULT
    .space SP_SIZE - 32
; ai.rs hostile_species: the monsters and those that are only Enemy
bo_nenemies:
.macro NAMES n:vararg
    .irp x, \n
    .quad 7790f
    .section __TEXT,__cstring
7790: .asciz "minecraft:\x"
    .section __DATA,__const
    .endr
.endm
    NAMES zombie, husk, drowned, frostbite, zombie_villager, zombified_piglin, giant, skeleton, stray, bogged, parched
    NAMES wither_skeleton, creeper, spider, cave_spider, enderman, endermite, silverfish, witch, pillager, vindicator
    NAMES evoker, illusioner, ravager, vex, piglin, piglin_brute, zoglin, blaze, guardian, elder_guardian, breeze
    NAMES creaking, warden, wither, hoglin, ghast, phantom, shulker, slime, magma_cube
    .quad 0
bo_nheads:                              ; item, whom it fools
    NAMES skeleton_skull, skeleton, zombie_head, zombie, creeper_head, creeper, piglin_head, piglin
    .quad 0
.text
.p2align 2

; bo_snowball(EN*, who, s0 power): SnowGolem.performRangedAttack
bo_snowball:
    ENTER TI_SIZE + SK_SIZE
    mov x19, x0
    mov x0, x1
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    mov x0, x19
    bl _ent_eye_y
    DCONST d3, 0.10000000149011612      ; 0.1f
    fsub d9, d0, d3                     ; the ball's y
    ldr d8, [x19, #EN_POS]
    ldr d10, [x19, #EN_POS+16]
    ldr d11, [sp, #TI_POS]
    fsub d11, d11, d8
    ldr d13, [sp, #TI_POS+16]
    fsub d13, d13, d10
    ldr d12, [sp, #TI_EYEY]
    DCONST d3, 1.100000023841858        ; 1.1f
    fsub d12, d12, d3
    fmul d0, d11, d11
    fmul d1, d13, d13
    fadd d0, d0, d1
    fsqrt d0, d0
    DCONST d3, 0.20000000298023224      ; 0.2f
    fmul d0, d0, d3
    fadd d12, d12, d0
    fsub d12, d12, d9
    ldr x0, [x19, #EN_LEVEL]
    BO w1, BO_ETBALL
    ldr w2, [x19, #EN_ID]
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _proj_new
    cbz x0, 1f
    mov x20, x0
    add x1, sp, #TI_SIZE
    stp xzr, xzr, [x1]
    stp xzr, xzr, [x1, #16]
    BO w9, BO_IBALL
    mov w10, #1
    stp w9, w10, [x1]
    mov w2, #0
    bl _proj_set_item
    mov x0, x20
    fmov d0, d11
    fmov d1, d12
    fmov d2, d13
    MOV32 w9, 0x3fcccccd                ; 1.6
    fmov s3, w9
    fmov s4, #12.0
    bl _proj_shoot
1:  OWNRNG
    bl _lr_float
    MOV32 w9, 0x3ecccccd                ; 0.4
    fmov s1, w9
    MOV32 w9, 0x3f4ccccd                ; 0.8
    fmov s2, w9
    fmul s0, s0, s1
    fadd s0, s0, s2
    fdiv s4, s1, s0
    BO w1, BO_SSHOOT
    bl bo_say
9:  LEAVE
; bo_say(x19 EN*, w1 sound, s4 pitch): at its feet, volume 1
bo_say:
    ldr w9, [x19, #E_PF]
    tbnz w9, #15, 9f                    ; Silent
    fmov s3, #1.0
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr x0, [x19, #EN_LEVEL]
    b _lvl_sound
9:  ret

; bo_smind(x19 EN*): its goals, once
bo_smind:
    ldr x9, [x19, #EN_AI]
    cbnz x9, 1f
    mov x0, x19
    ADR x1, bo_sspec
    b _ai_new
1:  ret

; _boss_snow_tick(EN*): the whole tick
FN _boss_snow_tick
    ENTER
    mov x19, x0
    ALIVE x19
    b.ne 1f
    bl bo_smind
    BO w0, BO_SSNOW
    mov w1, #120
    bl bo_ambient
1:  mov x0, x19
    mov x1, #0
    bl _ent_living_tick
    ALIVE x19
    b.ne 9f
    bl bo_melt
    bl bo_trail
9:  LEAVE

; _boss_snow_hurt(EN*, w1 damage type, s0 amount, x2 attacker) -> w0
FN _boss_snow_hurt
    ENTER
    mov x19, x0
    mov w20, w1
    fmov s8, s0
    mov x21, x2
    mov w26, #120
    bl bo_hit
    LEAVE

; bo_melt(x19 EN*): one point of fire every tick in the Nether and in biomes warmer than 1. The biome's plain
; temperature: height does not count. snow_ai_step
bo_melt:
    SUB
    ldr x0, [x19, #EN_LEVEL]
    ldr w9, [x0, #LVL_DIM]
    cmp w9, #1
    b.eq 1f
    FLOORPOS
    ADR x9, _spawn_biome_fn
    ldr x9, [x9]
    cbz x9, 9f
    blr x9
    BO w9, BO_NBIOMES
    cmp w0, w9
    b.hs 9f
    BO x9, BO_BIOMES
    ubfiz x10, x0, #6, #32              ; BI_SIZE
    add x9, x9, x10
    ldr s0, [x9, #BI_TEMP]
    fmov s1, #1.0
    fcmp s0, s1
    b.le 9f
1:  mov x0, x19
    BO w1, BO_DFIRE
    fmov s0, #1.0
    mov x2, #0
    bl _ent_hurt
9:  RETSUB

; bo_trail(x19 EN*): a layer of snow in each of the four cells its feet touch. snow_ai_step
bo_trail:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x20, x21, [sp, #16]
    stp x22, x23, [sp, #32]
    str x24, [sp, #48]
    ADR x9, _ent_g
    ldr w9, [x9, #G_GRIEF]
    cbz w9, 9f
    ldr x24, [x19, #EN_LEVEL]
    ldr d1, [x19, #EN_POS+8]
    fcvtms w21, d1
    mov w23, #0
1:  fmov d3, #0.25
    fneg d4, d3
    tst w23, #1
    fcsel d5, d3, d4, ne
    tst w23, #2
    fcsel d6, d3, d4, ne
    ldr d0, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fadd d0, d0, d5
    fadd d2, d2, d6
    fcvtms w20, d0
    fcvtms w22, d2
    mov x0, x24
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl _lvl_get
    mov w1, #K_AIR
    bl bo_is
    cbz w0, 2f
    mov x0, x24
    mov w1, w20
    mov w2, w21
    mov w3, w22
    BO w4, BO_SNOWST
    bl bo_survives
    cbz w0, 2f
    mov x0, x24
    mov w1, w20
    mov w2, w21
    mov w3, w22
    BO w4, BO_SNOWST
    mov w5, #3
    bl _blk_set
    fmov d3, #0.5
    scvtf d0, w20
    fadd d0, d0, d3
    scvtf d1, w21
    fadd d1, d1, d3
    scvtf d2, w22
    fadd d2, d2, d3
    mov x0, x24
    mov w1, #GE_block_place             ; SnowGolem.aiStep: Context.of(this, state)
    mov x2, x19
    mov x3, #0
    BO w4, BO_SNOWST
    bl _ge_post
2:  add w23, w23, #1
    cmp w23, #4
    b.lo 1b
9:  ldr x24, [sp, #48]
    ldp x22, x23, [sp, #32]
    ldp x20, x21, [sp, #16]
    ldp x29, x30, [sp], #64
    ret

; _boss_shear(EN*, x1 const SK *tool) -> w0 1 when a snow golem lost its pumpkin: SnowGolem.shear, by hand or by a
; dispenser. game/mobs/creatures/mod.rs interact_shear_mob
FN _boss_shear
    ENTER LC_SIZE
    mov x19, x0
    mov x20, x1
    ldr w9, [x19, #EN_TYPE]
    BO w10, BO_ETSNOW
    cmp w9, w10
    b.ne 8f
    ALIVE x19
    b.ne 8f
    ldr w9, [x19, #G_FLAGSX]
    tbnz w9, #GX_SHEARED, 8f
    orr w9, w9, #(1 << GX_SHEARED)
    str w9, [x19, #G_FLAGSX]
    BO w1, BO_SSHEAR
    fmov s4, #1.0
    bl bo_say
    mov x0, sp
    bl _loot_ctx_init
    ldr x9, [x19, #EN_LEVEL]
    str x9, [sp, #LC_LEVEL]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    stp d0, d1, [sp, #LC_POS]
    str d2, [sp, #LC_POS+16]
    str x20, [sp, #LC_TOOL]
    mov w9, #LCF_POS
    str w9, [sp, #LC_FLAGS]
    bl _sv_seqs
    str x0, [sp, #LC_SEQS]
    BO w1, BO_LTSHEAR
    tbnz w1, #31, 7f
    mov x0, sp
    ADR x2, bo_shorn
    mov x3, x19
    bl _loot_run
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
; bo_shorn(EN*, const SK*): at the height of its eyes
bo_shorn:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl _ent_eye_y
    fmov d1, d0
    ldp x9, x1, [sp, #16]
    ldr d0, [x9, #EN_POS]
    ldr d2, [x9, #EN_POS+16]
    ldr x0, [x9, #EN_LEVEL]
    bl _ent_drop
    ldp x29, x30, [sp], #32
    ret

; _boss_interact(EN*, x1 SK *held, w2 1 creative) -> w0 1 when the player's click did something: shears on a snow golem
FN _boss_interact
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    ldp w9, w10, [x20]                  ; SK_ITEM, SK_COUNT
    BO w11, BO_ISHEARS
    cmp w9, w11
    ccmp w10, #0, #4, eq
    b.le 8f
    bl _boss_shear
    cbz w0, 8f
    ldr x0, [x19, #EN_LEVEL]            ; a dispenser says it itself, of its own block
    mov w1, #GE_shear
    mov x2, #1
    mov x3, #0
    mov w4, #-1
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _ge_post
    mov x0, x20
    mov w1, #1
    ldr x2, [x19, #EN_LEVEL]
    add x2, x2, #LVL_RNG
    mov w3, w21
    bl _combat_durability
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; _boss_snow_read(EN*, const NV*), _boss_snow_write(EN*, NW*): Pumpkin, true when it is not there.
; entity_nbt.rs 1663, 3110
FN _boss_snow_read
    ENTER NV_SIZE
    mov x19, x0
    mov x20, x1
    bl bo_smind
    mov x0, sp
    mov x1, x20
    CSTR x2, "Pumpkin"
    bl _nbtr_get
    sub w9, w0, #1
    cmp w9, #5
    mov w0, #1
    b.hi 1f
    mov x0, sp
    bl _nbtr_int
1:  tst w0, #0xff
    cset w10, eq
    ldr w9, [x19, #G_FLAGSX]
    bfi w9, w10, #GX_SHEARED, #1
    str w9, [x19, #G_FLAGSX]
    LEAVE
FN _boss_snow_write
    ldr w2, [x0, #G_FLAGSX]
    ubfx w2, w2, #GX_SHEARED, #1
    eor w2, w2, #1
    mov x0, x1
    CSTR x1, "Pumpkin"
    b _nbtw_byte

; ================================================================ deaths (drops.rs, game/mobs/wither.rs)
; _boss_death(EN*, w1 damage type, x2 attacker): G_DEATHHOOK. The hook that was there first: loot and experience
FN _boss_death
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    BO x9, BO_DEATH
    cbz x9, 1f
    blr x9
1:  mov x0, x19
    mov x1, x21
    bl bo_credit
    mov w22, w0
    ldr w9, [x19, #EN_TYPE]
    BO w10, BO_ETWITHER
    cmp w9, w10
    b.ne 2f
    ADR x9, _ent_g
    ldr w9, [x9, #G_LUTRULE]
    cbnz w9, 2f
    BO w0, BO_ISTAR                     ; WitherBoss.dropCustomDeathLoot
    mov x1, x19
    bl bo_drop
    cbz x0, 11f
    mov w9, #-6000                      ; setExtendedLifetime
    str w9, [x0, #IE_LIFE]
11: cbz w22, 2f
    ldr x0, [x19, #EN_LEVEL]
    mov w1, #50
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _xp_spawn
2:  cbnz w22, 9f                        ; the player gets the kill, not the wither
    mov x0, x19
    mov x1, x21
    bl bo_killer
    cbz x0, 9f
    ldr w9, [x0, #EN_TYPE]
    BO w10, BO_ETWITHER
    cmp w9, w10
    b.ne 9f
    ALIVE x0
    b.ne 9f
    ldr x0, [x19, #EN_LEVEL]
    add x1, x19, #EN_POS
    bl bo_rose
9:  LEAVE

; bo_drop(w0 item, x1 EN *at) -> EN* or 0: one of it at its feet. bo_drop_at(w0, x1 const f64[3], x2 LVL*)
bo_drop:
    ldr x2, [x1, #EN_LEVEL]
    add x1, x1, #EN_POS
bo_drop_at:
    stp x29, x30, [sp, #-(16+SK_SIZE)]!
    mov x29, sp
    mov w9, #1
    stp w0, w9, [sp, #16+SK_ITEM]
    stp wzr, wzr, [sp, #16+SK_DAMAGE]
    stp xzr, xzr, [sp, #16+SK_COMP]
    ldp d0, d1, [x1]
    ldr d2, [x1, #16]
    mov x0, x2
    add x1, sp, #16
    bl _ent_drop
    ldp x29, x30, [sp], #(16+SK_SIZE)
    ret

; bo_credit(EN*, x1 attacker) -> w0 1 when the kill is the player's: it, its projectile, or its hit within 5 seconds.
; Leaf
bo_credit:
    cmp x1, #1
    b.eq 8f
    b.lo 1f
    ldr w9, [x1, #EN_OWNER]
    MOV32 w10, PLAYER_ID
    cmp w9, w10
    b.eq 8f
1:  ldr x9, [x0, #EN_AI]
    cbz x9, 7f
    ldr w10, [x9, #AI_PLAYERHIT]
    cbz w10, 7f
    ldr w11, [x0, #EN_AGE]
    add w11, w11, #1
    sub w11, w11, w10
    cmp w11, #100
    cset w0, lt
    ret
7:  mov w0, #0
    ret
8:  mov w0, #1
    ret

; bo_killer(EN*, x1 attacker) -> EN* the mob that last hurt it within 5 seconds, or 0. getKillCredit without players
bo_killer:
    ldr x9, [x0, #EN_AI]
    cbz x9, 2f
    ldr w10, [x0, #EN_AGE]
    ldr w11, [x9, #AI_HURTBYAGE]
    sub w10, w10, w11
    cmp w10, #100
    b.gt 1f
    SUB
    add x0, x9, #AI_HURTBY
    bl _ai_who
    mov x1, x0
    ldp x29, x30, [sp], #16
2:  cmp x1, #1                          ; it has no memory: the attacker. For a shot, who shot it
    b.ls 1f
    ldr w0, [x1, #EN_OWNER]
    cmp w0, #0
    b.le 3f
    b _ent_by_id
3:  mov x0, x1
    ret
1:  mov x0, #0
    ret

; bo_rose(LVL*, x1 const f64 at[3]): a wither rose where something died, planted or dropped. create_wither_rose_at
bo_rose:
    ENTER
    mov x20, x0
    mov x19, x1
    ADR x9, _ent_g
    ldr w9, [x9, #G_GRIEF]
    cbz w9, 5f
    ldp d0, d1, [x19]
    ldr d2, [x19, #16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    mov w21, w1
    mov w22, w2
    mov w23, w3
    mov x0, x20
    bl _lvl_get
    mov w1, #K_AIR
    bl bo_is
    cbz w0, 5f
    mov x0, x20
    mov w1, w21
    mov w2, w22
    mov w3, w23
    BO w4, BO_ROSEST
    bl bo_survives
    cbz w0, 5f
    mov x0, x20
    mov w1, w21
    mov w2, w22
    mov w3, w23
    BO w4, BO_ROSEST
    mov w5, #3
    bl _blk_set
    LEAVE
5:  BO w0, BO_IROSE
    mov x1, x19
    mov x2, x20
    bl bo_drop_at
    LEAVE

; _boss_player_died(LVL*, x1 const f64 at[3]): a rose where the player died when a wither that still lives hurt it
; last, within 100 ticks (alive.s forgets _passive_owner's OW_BY after them). create_wither_rose_by
FN _boss_player_died
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x0, _passive_owner              ; OW_BY: a WH
    bl _ai_who
    cmp x0, #1
    b.ls 9f
    ldr w9, [x0, #EN_TYPE]
    BO w10, BO_ETWITHER
    cmp w9, w10
    b.ne 9f
    ALIVE x0
    b.ne 9f
    mov x0, x19
    mov x1, x20
    bl bo_rose
9:  bl bo_forget                        ; a new life has no attacker
    LEAVE
; bo_forget: nobody hurt the player. Leaf
bo_forget:
    ADR x9, _passive_owner              ; passive.s: OW_BY, a WH, and OW_BYT at 16
    stp xzr, xzr, [x9]
    str xzr, [x9, #16]
    ret

; bo_player_hit: VH_HIT of _vit_hooks (vitals.s): (w0 type, s0 amount, x1 attacker, x2 direct, x3 IV*, x4 PL*, x5 LVL*,
; d1 fall). LivingEntity.setLastHurtByMob for the player: tamed wolves and the rose above ask for it. Then the hook
; that was there
bo_player_hit:
    cmp x1, #1
    b.ls 1f
    ldr s2, [x1, #EN_MAXHP]
    fcmp s2, #0.0
    b.le 1f
    ldr x16, [x5, #LVL_TIME]            ; the dragon's wings spare who was hurt just now
    ADR x17, _boss_hurt_time
    str x16, [x17]
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp x2, x3, [sp, #32]
    stp x4, x5, [sp, #48]
    stp d0, d1, [sp, #64]
    mov x0, x1
    ADR x9, _boss_hurt_by_fn
    ldr x9, [x9]
    cbz x9, 3f
    blr x9
3:
    ldp x0, x1, [sp, #16]
    ldp x2, x3, [sp, #32]
    ldp x4, x5, [sp, #48]
    ldp d0, d1, [sp, #64]
    ldp x29, x30, [sp], #80
1:  BO x16, BO_HIT
    cbz x16, 2f
    br x16
2:  ret

; _boss_head_type(w0 item worn on the head, 0 none) -> w0 the entity type + 1 it fools at half the range, or 0: PV_HEADTYPE.
; The items' minecraft:mob_visibility, as Horizon's mobs.rs worn_mob_heads_halve_that_mobs_detection_range lists it.
; Leaf
FN _boss_head_type
    ADR x9, bo_heads_t
    mov w10, #HEADS
1:  ldp w11, w12, [x9], #8
    cmp w11, w0
    ccmp w12, #0, #4, eq
    b.ne 2f
    subs w10, w10, #1
    b.ne 1b
    mov w12, #0
2:  mov w0, w12
    ret

; ================================================================ saving
; _boss_wither_read(EN*, const NV*), _boss_wither_write(EN*, NW*): WitherBoss.addAdditionalSaveData
FN _boss_wither_read
    ENTER NV_SIZE
    mov x19, x0
    mov x20, x1
    ldr x9, [x19, #EN_AI]
    cbnz x9, 1f
    ADR x1, bo_spec
    bl _ai_new
1:  mov x0, sp
    mov x1, x20
    CSTR x2, "Invul"
    bl _nbtr_get
    sub w9, w0, #1                      ; byte to double
    mov w0, #0
    cmp w9, #5
    b.hi 2f
    mov x0, sp
    bl _nbtr_int
2:  str w0, [x19, #W_COUNT]
    LEAVE
FN _boss_wither_write
    ldrsw x2, [x0, #W_COUNT]
    mov x0, x1
    CSTR x1, "Invul"
    b _nbtw_int

; ================================================================ boss bars
; bo_bar_id(EN*) -> x0: as remote.s makes it from the UUID. Leaf
bo_bar_id:
    ldp x9, x10, [x0, #EN_UUID]
    eor x0, x9, x10
    ret

; BTX: what bo_bar_see needs
.set BTX_X, 0           ; f64 the player
.set BTX_Z, 8
.set BTX_R2, 16         ; f64 squared range
; bo_bar_see(EN*, x1 const BTX*): one of _ent_each: a living wither near the player has a bar
bo_bar_see:
    ENTER
    mov x19, x0
    ldr w9, [x19, #EN_TYPE]
    BO w10, BO_ETWITHER
    cmp w9, w10
    b.ne 9f
    ALIVE x19
    b.ne 9f
    ldr d0, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS+16]
    ldp d2, d3, [x1, #BTX_X]
    fsub d0, d0, d2
    fsub d1, d1, d3
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    ldr d1, [x1, #BTX_R2]
    fcmp d0, d1
    b.hi 9f
    ldr w9, [x19, #W_COUNT]
    cmp w9, #0
    b.le 1f
    scvtf s0, w9                        ; while it charges the bar fills
    mov w10, #W_CHARGE
    scvtf s1, w10
    fdiv s0, s0, s1
    fmov s1, #1.0
    fsub s8, s1, s0
    b 2f
1:  ldp s0, s1, [x19, #EN_HEALTH]
    fdiv s0, s0, s1
    movi d1, #0
    fmax s0, s0, s1
    fmov s1, #1.0
    fmin s8, s0, s1
2:  mov x0, x19
    bl bo_bar_id
    mov x20, x0
    adrp x21, bo_bars@PAGE
    add x21, x21, bo_bars@PAGEOFF
    adrp x22, bo_nbars@PAGE
    add x22, x22, bo_nbars@PAGEOFF
    ldr w23, [x22]
    mov w9, #0
3:  cmp w9, w23
    b.hs 4f
    ldr x10, [x21, #BR_ID]
    cmp x10, x20
    b.eq 5f
    add x21, x21, #BR_SIZE
    add w9, w9, #1
    b 3b
4:  cmp w23, #MAXBAR
    b.hs 9f
    add w23, w23, #1
    str w23, [x22]
    str x20, [x21, #BR_ID]
    ldr w9, [x19, #EN_ID]
    mov w10, #-1                        ; no progress has these bits
    stp w9, w10, [x21, #BR_EN]
    str wzr, [x21, #BR_AGE]
    mov w9, #1
    str w9, [x21, #BR_KIND]
5:  mov w9, #1
    str w9, [x21, #BR_SEEN]
    ldr w24, [x21, #BR_AGE]
    add w9, w24, #1
    str w9, [x21, #BR_AGE]
    mov x25, #0
    mov w10, #20                        ; the name now and then: a name tag may change it
    udiv w9, w24, w10
    msub w9, w9, w10, w24
    cbnz w9, 6f
    mov x0, x19
    bl bo_name
    mov x25, x0
6:  fmov w9, s8
    ldr w10, [x21, #BR_PROG]
    cmp w9, w10
    b.ne 7f
    cbz x25, 9f
7:  str w9, [x21, #BR_PROG]
    mov x0, x20
    mov x1, x25
    fmov s0, s8
    mov w2, #5                          ; purple, plain
    mov w3, #0
    mov w4, #1                          ; it darkens the sky
    bl bo_ui_show
9:  LEAVE

; bo_ui_show, bo_ui_gone: _ui_boss and _ui_boss_remove, or who is asked instead
bo_ui_show:
    ADR x16, _boss_bar_fn
    ldr x16, [x16]
    cbz x16, 1f
    br x16
1:  b _ui_boss
bo_ui_gone:
    ADR x16, _boss_bar_fn
    ldr x16, [x16, #8]
    cbz x16, 1f
    br x16
1:  b _ui_boss_remove

; bo_name(EN*) -> cstr: its own name with its style (entname.s), or the type's. Valid until the name changes
bo_name:
    ENTER
    bl _name_get
    cbz x0, 8f
    ldr x0, [x0, #CT_TEXT]
    LEAVE
8:  CSTR x0, "entity.minecraft.wither"
    bl _lang_get
    cbnz x0, 9f
    CSTR x0, "Wither"
9:  LEAVE

; _boss_tick(LVL*, const PL*, w2 view distance in chunks): once a tick, after the entities have moved: this player's bars and
; the dragon's fight
FN _boss_tick
    ENTER
    mov x19, x0
    bl bo_see
    mov x0, x19
    bl _ef_tick                         ; the dragon's fight, in the End
    LEAVE

; _boss_bars(LVL*, const PL*, w2 view distance in chunks): only the bars, for another player whose seat is in. After _boss_tick
FN _boss_bars
    ENTER
    mov x19, x0
    bl bo_see
    mov x0, x19
    bl _ef_bars
    LEAVE

; bo_see(LVL*, const PL*, w2 view distance): a bar for every wither the player's client would know, away again when it dies,
; unloads or is too far
bo_see:
    ENTER 32
    mov x19, x0
    mov w9, #10                         ; the tracking range of the type
    cmp w2, w9
    csel w2, w2, w9, lt
    lsl w2, w2, #4
    mul w2, w2, w2
    scvtf d2, w2
    ldr d0, [x1, #PL_POS]
    ldr d1, [x1, #PL_POS+16]
    stp d0, d1, [sp, #BTX_X]
    str d2, [sp, #BTX_R2]
    adrp x20, bo_bars@PAGE
    add x20, x20, bo_bars@PAGEOFF
    mov w9, #0
1:  add x10, x20, x9, lsl #5
    str wzr, [x10, #BR_SEEN]
    add w9, w9, #1
    cmp w9, #MAXBAR
    b.lo 1b
    ADR x1, bo_bar_see
    mov x2, sp
    bl _ent_each
    adrp x22, bo_nbars@PAGE
    add x22, x22, bo_nbars@PAGEOFF
    ldr w21, [x22]
2:  cbz w21, 9f
    sub w21, w21, #1
    add x23, x20, x21, lsl #5
    ldr w9, [x23, #BR_SEEN]
    cbnz w9, 2b
    ldr x0, [x23, #BR_ID]
    bl bo_ui_gone
    ldr w9, [x22]                       ; the last one takes its place
    sub w9, w9, #1
    str w9, [x22]
    add x10, x20, x9, lsl #5
    ldp q0, q1, [x10]
    stp q0, q1, [x23]
    b 2b
9:  LEAVE

; _boss_leave(): the world closes. The fight in the End stays until _ew_close has saved it, which forgets it as well
FN _boss_leave
    ENTER
    bl bo_forget                        ; its entity goes with the level
    adrp x20, bo_bars@PAGE
    add x20, x20, bo_bars@PAGEOFF
    adrp x22, bo_nbars@PAGE
    add x22, x22, bo_nbars@PAGEOFF
    ldr w21, [x22]
    str wzr, [x22]
    ADR x9, _sky_boss                   ; the next world starts bright
    stp wzr, wzr, [x9]
1:  cbz w21, 9f
    sub w21, w21, #1
    add x9, x20, x21, lsl #5
    ldr x0, [x9, #BR_ID]
    bl bo_ui_gone
    b 1b
9:  LEAVE

; _boss_flags() -> w0 what the bars ask for, like _rm_boss_flags: 1 dark sky, 2 music, 4 fog
FN _boss_flags
    stp x29, x30, [sp, #-16]!
    bl _ef_flags
    adrp x9, bo_nbars@PAGE
    ldr w9, [x9, bo_nbars@PAGEOFF]
    cmp w9, #0
    cset w9, ne
    orr w0, w0, w9
    ldp x29, x30, [sp], #16
    ret

; _boss_sky(w0 flags of the bars, of this world or a server): once a tick. The sky darkens in a second and brightens in
; four. boss_overlay.rs tick_darken. Leaf
FN _boss_sky
    ADR x9, _sky_boss
    ldr s0, [x9]
    MOV32 w10, 0x3d4ccccd               ; 0.05
    MOV32 w11, 0xbc4ccccd               ; -0.0125
    tst w0, #1
    csel w10, w10, w11, ne
    fmov s1, w10
    fadd s0, s0, s1
    fmov s1, #1.0
    fmin s0, s0, s1
    movi d1, #0
    fmax s0, s0, s1
    str s0, [x9]
    ubfx w10, w0, #2, #1
    str w10, [x9, #4]                   ; _sky_bossfog
    ret

; ================================================================ init
; bo[\off] = \fn("\name")
.macro LOOK fn, off, name
    CSTR x0, "minecraft:\name"
    bl \fn
    str w0, [x19, #\off]
.endm
.macro LOOKREG reg, off, name
    CSTR x0, "minecraft:\reg"
    CSTR x1, "minecraft:\name"
    bl _reg_find
    str w0, [x19, #\off]
.endm
.macro LOOKTAG kind, off, name
    mov w0, #\kind
    CSTR x1, "minecraft:\name"
    bl _tag_find
    str w0, [x19, #\off]
.endm
; _boss_init(): after _bg_init and the other modules' inits. Calling it again only puts back hooks that were taken away
FN _boss_init
    ENTER 16
    ADR x19, bo
    ldr w9, [x19, #BO_READY]
    cbnz w9, 5f
    LOOK _blk_find, BO_AIR, "air"
    LOOK _blk_find, BO_ROSE, "wither_rose"
    LOOK _blk_find, BO_SKULL, "wither_skeleton_skull"
    LOOK _blk_find, BO_WSKULL, "wither_skeleton_wall_skull"
    LOOK _blk_find, BO_PUMPKIN, "carved_pumpkin"
    LOOK _blk_find, BO_JACK, "jack_o_lantern"
    LOOK _blk_find, BO_SNOW, "snow_block"
    LOOK _blk_find, BO_IRON, "iron_block"
    LOOK _blk_find, BO_WATER, "water"
    LOOK _blk_find, BO_LAVA, "lava"
    LOOK _ent_find, BO_ETWITHER, "wither"
    LOOK _ent_find, BO_ETSKULL, "wither_skull"
    LOOK _ent_find, BO_ETWIND, "wind_charge"
    LOOK _ent_find, BO_ETIRON, "iron_golem"
    LOOK _ent_find, BO_ETSNOW, "snow_golem"
    LOOK _ent_find, BO_ETPLAYER, "player"
    LOOK _ent_find, BO_ETBALL, "snowball"
    LOOK _item_find, BO_IBALL, "snowball"
    LOOK _item_find, BO_ISHEARS, "shears"
    LOOK _snd_find, BO_SSHOOT, "entity.snow_golem.shoot"
    LOOK _snd_find, BO_SSHEAR, "entity.snow_golem.shear"
    LOOK _snd_find, BO_SSNOW, "entity.snow_golem.ambient"
    LOOK _loot_find, BO_LTSHEAR, "shearing/snow_golem"
    LOOKREG "damage_type", BO_DFIRE, "on_fire"
    ADR x0, bo_enemies
    ADR x1, bo_nenemies
    bl _ai_types
    bl bo_find_heads
    LOOKREG "damage_type", BO_DARROW, "arrow"
    LOOKREG "damage_type", BO_DTRIDENT, "trident"
    LOOKREG "damage_type", BO_DWIND, "wind_charge"
    LOOKTAG 2, BO_TFRIEND, "wither_friends"
    LOOKTAG 5, BO_TIMMUNE, "wither_immune_to"
    LOOKTAG 0, BO_TKEEP, "wither_immune"
    LOOKTAG 0, BO_TSOUL, "wither_summon_base_blocks"
    LOOK _snd_find, BO_SAMB, "entity.wither.ambient"
    LOOK _item_find, BO_ISTAR, "nether_star"
    LOOK _item_find, BO_IROSE, "wither_rose"
    LOOKREG "particle_type", BO_PSMOKE, "smoke"
    bl _pt_type
    str w0, [x19, #BO_PSMOKE]
    LOOKREG "particle_type", BO_PEFFECT, "entity_effect"
    bl _pt_type
    str w0, [x19, #BO_PEFFECT]
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    cbz x0, 9f
    ldr w9, [x19, #BO_AIR]
    add x9, x0, x9, lsl #6
    ldr w9, [x9, #BK_DEFAULT]
    str w9, [x19, #BO_AIRST]
    ldr w9, [x19, #BO_ROSE]
    add x9, x0, x9, lsl #6
    ldr w9, [x9, #BK_DEFAULT]
    str w9, [x19, #BO_ROSEST]
    str x0, [sp]
    LOOK _blk_find, BO_SNOWST, "snow"
    ldr x0, [sp]
    ldr w9, [x19, #BO_SNOWST]
    add x9, x0, x9, lsl #6
    ldr w9, [x9, #BK_DEFAULT]
    str w9, [x19, #BO_SNOWST]
    mov w0, #SEC_BIOMES
    add x1, sp, #8
    bl _pack_sec
    str x0, [x19, #BO_BIOMES]
    ldr w9, [sp, #8]
    str w9, [x19, #BO_NBIOMES]
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    str x0, [x19, #BO_ETS]
    ADR x20, bo_opts                    ; two colours
    mov x0, x20
    ADR x1, _pt_simple
    mov x2, #PO_SIZE
    bl _memcpy
    add x0, x20, #PO_SIZE
    ADR x1, _pt_simple
    mov x2, #PO_SIZE
    bl _memcpy
    MOV32 w9, 0x3f333333                ; 0.7
    stp w9, w9, [x20]
    stp w9, w9, [x20, #PO_SIZE]
    mov w10, #0x3f000000                ; 0.5
    str w10, [x20, #8]
    MOV32 w10, 0x3f666666               ; 0.9
    str w10, [x20, #PO_SIZE+8]
    ldr w0, [x19, #BO_ETWITHER]
    ADR x1, _boss_wither_tick
    ADR x2, _boss_wither_hurt
    ADR x3, bo_wither_death
    bl _ent_register
    CSTR x0, "wither"
    ADR x1, _boss_wither_read
    ADR x2, _boss_wither_write
    mov w3, #0
    bl _entsave_register_named
    ldr w0, [x19, #BO_ETSNOW]
    ADR x1, _boss_snow_tick
    ADR x2, _boss_snow_hurt
    ADR x3, bo_wither_death
    bl _ent_register
    CSTR x0, "snow_golem"
    ADR x1, _boss_snow_read
    ADR x2, _boss_snow_write
    mov w3, #0
    bl _entsave_register_named
    mov w9, #1
    str w9, [x19, #BO_READY]
5:  adrp x9, _blk_fx@PAGE               ; the hooks. One that is there already keeps its turn
    add x9, x9, _blk_fx@PAGEOFF
    ldr x10, [x9, #8*FX_NOTIFY]
    ADR x11, _boss_notify
    cmp x10, x11
    b.eq 6f
    str x10, [x19, #BO_NOTIFY]
    str x11, [x9, #8*FX_NOTIFY]
6:  ADR x9, _ent_g
    ldr x10, [x9, #G_DEATHHOOK]
    ADR x11, _boss_death
    cmp x10, x11
    b.eq 7f
    str x10, [x19, #BO_DEATH]
    str x11, [x9, #G_DEATHHOOK]
7:  ADR x9, _vit_hooks
    ldr x10, [x9]                       ; VH_HIT
    ADR x11, bo_player_hit
    cmp x10, x11
    b.eq 9f
    str x10, [x19, #BO_HIT]
    str x11, [x9]
9:  bl _warden_init
    bl _elder_init
    bl _creak_init
    bl _drg_init
    LEAVE
; bo_find_heads(): the pairs of bo_nheads
bo_find_heads:
    ENTER
    ADR x19, bo_nheads
    ADR x20, bo_heads_t
1:  ldr x0, [x19], #8
    cbz x0, 9f
    bl _item_find
    mov w21, w0
    ldr x0, [x19], #8
    bl _ent_find
    add w9, w0, #1
    stp w21, w9, [x20], #8
    b 1b
9:  LEAVE

; until dragon.s and endfight.s are linked
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.globl _drg_init
.weak_definition _drg_init
_drg_init:
    ret
.globl _warden_init
.weak_definition _warden_init
_warden_init:
    ret
.globl _creak_init
.weak_definition _creak_init
.globl _elder_init
.weak_definition _elder_init
_elder_init:
_creak_init:
    ret
.globl _ef_tick
.weak_definition _ef_tick
_ef_tick:
    ret
.globl _ef_bars
.weak_definition _ef_bars
_ef_bars:
    ret
.globl _ef_flags
.weak_definition _ef_flags
_ef_flags:
    mov w0, #0
    ret
.text
.section __DATA,__fallback
.p2align 3
    .quad 0
.globl _ef_shown
.weak_definition _ef_shown
_ef_shown:
    .quad 0, 0
.text
.zerofill __DATA,__common,_boss_hurt_time,8,3   ; LVL_TIME when a mob last hurt the player
.globl _boss_hurt_time
.include "advweak.inc"
.include "sculkweak.inc"
