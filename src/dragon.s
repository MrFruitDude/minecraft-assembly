; The ender dragon and the end crystals: flight, phases, body parts, damage, contacts, blocks in its way, death.
; Main thread only. The manual is docs/PARITY-dragon.md. The fight around it (crystals that count, boss bar, respawn,
; gateways, its file) is asked through the weak _ef_* functions at the end.
; Ported from reference/horizon/crates/horizon-client/src: game/mobs/dragon.rs, game/mobs/dragon/{path,walls,death,
; crystal}.rs, mobs/dragon_contacts.rs, mobs/path_heap.rs. Every function names its source.
.ifndef AI_DEFS_ONLY
.set AI_DEFS_ONLY, 1
.endif
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "blk.inc"
.include "ge.inc"
.include "../aicore.s"
.ifndef ENT_DEFS_ONLY
.set ENT_DEFS_ONLY, 1
.endif
.include "../entity.s"

; ================================================================ layouts
; what entmodel.s reads of a dragon
.set M_POSE, EN_DATA0           ; i32 0 flies, 1 sits, 2 lands or takes off
.set M_DIST, EN_DATA0+4         ; f32 distance to the podium's top
.set M_FLAP, EN_DATA0+16        ; f32[2] flap now and before
.set X_DR, EN_EXTRA+0           ; DR* of a dragon and of each of its parts
.set X_PART, EN_EXTRA+8         ; u32 part number + 1, 0 = the dragon itself
.set C_FLAGS, EN_DATA0+36       ; u32 a crystal's flags as entmodel.s reads them (ED_FLAGS)
.set CF_BASE, 13                ; its bit DF_A: stands on a base
.set C_GONE, EN_EXTRA+0         ; u32 1 = it is being destroyed
.set C_BEAM, EN_EXTRA+4         ; u32 1 = the next three are set
.set C_TARGET, EN_EXTRA+8       ; i32[3] beam_target

; phases (Phase::id)
.set P_HOLDING, 0
.set P_STRAFE, 1
.set P_APPROACH, 2
.set P_LANDING, 3
.set P_TAKEOFF, 4
.set P_FLAMING, 5
.set P_SCANNING, 6
.set P_ATTACKING, 7
.set P_CHARGING, 8
.set P_DYING, 9
.set P_HOVER, 10
.set PM_SIT, 0x4e0              ; bit masks of them: isSitting
.set PM_PERCH, 0x0e0

; DR: the state of one dragon. The parts are EN records of their own, in no list
.set DR_NEXT, 0
.set DR_EN, 8
.set DR_EID, 16         ; i32 EN_ID of its dragon: a record that was given to somebody else has another
.set DR_PHASE, 20       ; i32
.set DR_TSET, 24        ; u32 1 = DR_TARGET is set
.set DR_PATHN, 28       ; i32 points of the path, -1 = no path
.set DR_PATHI, 32       ; i32 the next one
.set DR_CLOCK, 36       ; u32 clockwise
.set DR_COUNT, 40       ; i32 charge, time, ticks or since, by the phase
.set DR_FIRST, 44       ; u32 takeoff: nothing decided yet
.set DR_WHO, 48         ; u32 1 = it strafes the player
.set DR_NODESET, 52
.set DR_HEAD, 56        ; u32 newest history entry
.set DR_YACC, 60        ; f32
.set DR_FLAP, 64        ; f32
.set DR_OFLAP, 68
.set DR_INWALL, 72      ; u32
.set DR_FLAMES, 76      ; i32
.set DR_SITDMG, 80      ; f32
.set DR_GROWL, 84       ; i32
.set DR_AMB, 88         ; i32
.set DR_TICKS, 92       ; i32
.set DR_NEAR, 96        ; i32 EN_ID of the crystal that heals it, 0 none
.set DR_WANT, 100       ; u32 1 = a crystal was destroyed: strafe the player next
.set DR_HITBY, 104      ; i32 DR_TICKS + 1 of the player's last hit, 0 none
.set DR_FLAME, 108      ; i32 EN_ID of its flame cloud, 0 none
.set DR_STHEAD, 112     ; f32 last stable head yaw
.set DR_STTIME, 116     ; i32 for how long
.set DR_TARGET, 128     ; f64[3]
.set DR_CRNG, 160       ; LR of what only a client draws
.set DR_PATH, 192       ; i32[26][3]
.set DR_NODES, 512      ; i32[24][3]
.set DR_HIST, 816       ; {f64 y, f32 yaw, 0}[64]
.set DR_PARTS, 1856     ; EN[8], E_STRIDE each: head, neck, body, tail 1-3, wing 1-2
.set NPARTS, 8
.set DR_SIZE, DR_PARTS + NPARTS*E_STRIDE

.set PLAYER_ID, 0x7fffffff
.set F_DEG, 0x42652ee0           ; 180/pi as f32
.set XK_CRYSTAL, 5              ; explode.s
.set PC_RADIUS, EN_DATA0+0      ; projectile.s: a cloud
.set PC_DURATION, EN_DATA0+8
.set PC_PERTICK, EN_DATA0+12
.set PJF_WEAK, 2048             ; projectile.s, in PJ_FLAGS: breath with instant damage I
.set PJ_FLAGS, EN_EXTRA+0
.set NV_SIZE, 48                ; nbt.s
.set TAG_BYTE, 1
.set TAG_INT, 3
.set TAG_FLOAT, 5
.set TAG_INTS, 11

; dg: what init looked up
.set DG_READY, 0
.set DG_ETDRAGON, 4     ; entity types
.set DG_ETCRYSTAL, 8
.set DG_ETBALL, 12
.set DG_DMOB, 16        ; damage types
.set DG_DKILL, 20
.set DG_DPLAYER, 24
.set DG_DMACE, 28
.set DG_DTHORNS, 32
.set DG_DEXPL, 36
.set DG_TALWAYS, 40     ; tags of damage types
.set DG_TSHRUG, 44
.set DG_TEXPL, 48
.set DG_THEIGHT, 52     ; tags of blocks
.set DG_TCLEAR, 56
.set DG_TKEEP, 60
.set DG_SAMB, 64        ; sounds
.set DG_SHURT, 68
.set DG_SFLAP, 72
.set DG_SGROWL, 76
.set DG_SSHOOT, 80
.set DG_STHORNS, 84
.set DG_PEMIT, 88       ; T_* of particle.s
.set DG_PEXPL, 92
.set DG_PBREATH, 96
.set DG_AIRST, 100      ; states
.set DG_FIREST, 104
.set DG_AIR, 108
.set DG_SIZE, 128
.ifndef DRG_DEFS_ONLY
.ifdef DRG_TEST                 ; test/t_dragon.s calls these with x19-x21 set
.globl dg_contacts, dg_walls, dg_ring, dg_nodes, dg_seek, dg_client, dg_tick_phase
.endif
.zerofill __DATA,__bss,dg,DG_SIZE,4
.zerofill __DATA,__bss,dg_prng,LR_SIZE,4  ; for the breath's puffs
.zerofill __DATA,__bss,dg_list,8,3      ; DR*
.set MAXNEAR, 512
.zerofill __DATA,__bss,dg_near,MAXNEAR*8,3
.set MAXTOUCH, 256
.zerofill __DATA,__bss,dg_touch,MAXTOUCH*8,3

.macro SUB
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.endm
.macro RETSUB
    ldp x29, x30, [sp], #16
    ret
.endm
; \d = the f64 constant \v, \s = the f32 constant \v. Clobber x9
.macro DCONST d, v
    adr x9, 7770f
    ldr \d, [x9]
    b 7771f
7770: .double \v
7771:
.endm
.macro FCONST s, v
    adr x9, 7772f
    ldr \s, [x9]
    b 7773f
7772: .float \v
7773:
.endm
; \w = field \o of dg. Clobbers x16
.macro DG w, o
    adrp x16, dg@PAGE
    add x16, x16, dg@PAGEOFF
    ldr \w, [x16, #\o]
.endm
; the dragon's own random
.macro OWNRNG
    add x0, x19, #EN_RNG
.endm
; eq = the entity in \e is alive and not removed. Clobbers w9, w10
.macro ALIVE e
    ldr w9, [\e, #EN_FLAGS]
    mov w10, #(EF2_ALIVE | EF2_REMOVED)
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
.endm
; ne = the phase of x20 is one of the mask \m. Clobbers w9, w10
.macro INPHASE m
    ldr w9, [x20, #DR_PHASE]
    mov w10, #1
    lsl w9, w10, w9
    mov w10, #\m
    tst w9, w10
.endm
; \x = part \i of the DR in x20
.macro PART x, i
    add \x, x20, #DR_PARTS + ((\i)*E_STRIDE & 0xfff)
.if ((\i)*E_STRIDE) >> 12
    add \x, \x, #(((\i)*E_STRIDE) >> 12), lsl #12
.endif
.endm

.section __TEXT,__const
.p2align 2
dg_sizes: .float 1, 1,  3, 3,  5, 3,  2, 2,  2, 2,  2, 2,  4, 2,  4, 2      ; PART_SIZES: width, height
dg_adj:   .long 6146, 8197, 8202, 16404, 32808, 32848, 65696, 131392, 131712, 263424, 526848, 525313    ; ADJACENCY
          .long 1581057, 3166214, 2138120, 6373424, 4358208, 12910976, 9044480, 9706496, 15216640, 13688832, 11763712, 8257536
.text
.p2align 2

; ================================================================ small maths
; dg_wrap(s0) -> s0: dragon.rs wrap. The remainder of an f32 is exact, so f64 gives the same. Leaf
dg_wrap:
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
; dg_wrap64(d0) -> d0: wrap64
dg_wrap64:
    SUB
    mov w9, #360
    scvtf d1, w9
    bl _fmod
    mov w9, #360
    scvtf d17, w9
    mov w9, #180
    scvtf d18, w9
    fcmp d0, d18
    b.lt 1f
    fsub d0, d0, d17
1:  fneg d18, d18
    fcmp d0, d18
    b.ge 2f
    fadd d0, d0, d17
2:  RETSUB

; dg_norm(d0, d1, d2) -> the same at length 1, or zeros: vanilla_normalize. Leaf
dg_norm:
    fmul d3, d0, d0
    fmul d4, d1, d1
    fadd d3, d3, d4
    fmul d4, d2, d2
    fadd d3, d3, d4
    fsqrt d3, d3
    FCONST s4, 1.0e-5
    fcvt d4, s4
    fcmp d3, d4
    b.mi 1f
    fdiv d0, d0, d3
    fdiv d1, d1, d3
    fdiv d2, d2, d3
    ret
1:  movi d0, #0
    movi d1, #0
    movi d2, #0
    ret

; dg_sc(s0 radians) -> s0 sine, s1 cosine from the game's table (Mth.sin, Mth.cos of the widened angle)
dg_sc:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    fcvt d0, s0
    str d0, [sp, #16]
    bl _jm_sin
    str s0, [sp, #24]
    ldr d0, [sp, #16]
    bl _jm_cos
    fmov s1, s0
    ldr s0, [sp, #24]
    ldp x29, x30, [sp], #32
    ret

; dg_scdeg(s0 degrees) -> s0 sine, s1 cosine
dg_scdeg:
    LITS s1, F_RAD
    fmul s0, s0, s1
    b dg_sc

; dg_rotif(s0 base, s1 target, s2 most) -> s0: control.rs rotate_if_necessary
dg_rotif:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp s1, s2, [sp, #16]
    fsub s0, s1, s0
    bl dg_wrap
    ldp s1, s2, [sp, #16]
    fneg s3, s2
    fmaxnm s0, s0, s3
    fminnm s0, s0, s2
    fsub s0, s1, s0
    ldp x29, x30, [sp], #32
    ret

; dg_dist2(x19, d0, d1, d2 a point) -> d0 its squared distance from the dragon. Leaf
dg_dist2:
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
    ret

; dg_far(x19, x20) -> flags of an fcmp: hi when the target is within reach (< 10 blocks) or beyond 150, else ls.
; Without a target the distance counts as 0. tick_phase's far and its test. Clobbers w9
dg_far:
    movi d0, #0
    ldr w9, [x20, #DR_TSET]
    cbz w9, 1f
    stp x29, x30, [sp, #-16]!
    ldp d0, d1, [x20, #DR_TARGET]
    ldr d2, [x20, #DR_TARGET+16]
    bl dg_dist2
    ldp x29, x30, [sp], #16
1:  mov w9, #100
    scvtf d1, w9
    fcmp d0, d1
    b.mi 2f
    mov w9, #22500
    scvtf d1, w9
    fcmp d0, d1
    cset w9, gt
    cmp w9, #0
    ret
2:  mov w9, #1
    cmp w9, #0
    ret

; ================================================================ a dragon's state
; _drg_of(EN *dragon) -> DR*: its state, made the first time. Dragon::new: it hovers until told otherwise
FN _drg_of
    ldr x1, [x0, #X_DR]
    cbz x1, 1f
    ldr w9, [x1, #DR_EID]
    ldr w10, [x0, #EN_ID]
    cmp w9, w10
    b.ne 1f
    mov x0, x1
    ret
1:  ENTER
    mov x19, x0
    bl dg_reap
    mov w0, #1
    mov x1, #DR_SIZE
    bl _calloc
    cbz x0, 9f
    mov x20, x0
    str x20, [x19, #X_DR]
    str wzr, [x19, #X_PART]
    ADR x9, dg_list
    ldr x10, [x9]
    stp x10, x19, [x20]
    str x20, [x9]
    ldr w9, [x19, #EN_ID]
    mov w10, #P_HOVER
    stp w9, w10, [x20, #DR_EID]
    mov w9, #-1
    str w9, [x20, #DR_PATHN]
    mov w9, #1
    str w9, [x20, #DR_FIRST]
    mov w9, #100
    str w9, [x20, #DR_GROWL]
    ldr d0, [x19, #EN_POS+8]
    ldr s1, [x19, #EN_YAW]
    add x9, x20, #DR_HIST
    mov w10, #64
2:  str d0, [x9]
    str s1, [x9, #8]
    add x9, x9, #16
    subs w10, w10, #1
    b.ne 2b
    ldr w9, [x19, #EN_AGE]
    cbnz w9, 3f
    stp wzr, wzr, [x19, #EN_HEADYAW]    ; and EN_BODYYAW
3:  add x0, x20, #DR_CRNG
    ldr x1, [x19, #EN_UUID]
    add x1, x1, #1
    bl _lr_seed
    ADR x9, _ent_g                      ; eight ids for the parts
    ldr w22, [x9, #G_NEXTID]
    add w10, w22, #NPARTS
    str w10, [x9, #G_NEXTID]
    PART x21, 0
    adrp x23, dg_sizes@PAGE
    add x23, x23, dg_sizes@PAGEOFF
    mov w24, #0
4:  add w22, w22, #1
    ldr w9, [x19, #EN_TYPE]
    stp w22, w9, [x21, #EN_ID]
    mov w9, #EF2_ALIVE
    str w9, [x21, #EN_FLAGS]
    ldr x9, [x19, #EN_LEVEL]
    str x9, [x21, #EN_LEVEL]
    ldp s0, s1, [x23], #8
    stp s0, s1, [x21, #EN_WIDTH]
    FCONST s2, 0.85
    fmul s1, s1, s2
    str s1, [x21, #E_EYE]
    ldp s0, s1, [x19, #EN_HEALTH]
    stp s0, s1, [x21, #EN_HEALTH]
    mov w9, #-1
    str w9, [x21, #EN_OWNER]
    str w9, [x21, #E_LASTDMG]
    str x20, [x21, #X_DR]
    add w24, w24, #1
    str w24, [x21, #X_PART]
    add x21, x21, #E_STRIDE
    cmp w24, #NPARTS
    b.lo 4b
    mov x0, x20
9:  LEAVE

; dg_reap(): frees the state of dragons that are gone. Leaves the records of their parts to nobody
dg_reap:
    ENTER
    ADR x19, dg_list
1:  ldr x20, [x19]
    cbz x20, 9f
    ldr x9, [x20, #DR_EN]
    ldr w10, [x9, #EN_ID]
    ldr w11, [x20, #DR_EID]
    ldr w12, [x9, #EN_FLAGS]
    cmp w10, w11
    b.ne 2f
    tst w12, #EF2_REMOVED
    b.ne 2f
    mov x19, x20                        ; DR_NEXT is the first field
    b 1b
2:  ldr x9, [x20]
    str x9, [x19]
    mov x0, x20
    bl _free
    b 1b
9:  LEAVE

; dg_sample(w0 ticks ago) -> d0 height, s1 yaw: DragonFlightHistory.get. x20 = DR. Leaf
dg_sample:
    ldr w9, [x20, #DR_HEAD]
    sub w9, w9, w0
    and w9, w9, #63
    add x10, x20, #DR_HIST
    add x10, x10, w9, uxtw #4
    ldr d0, [x10]
    ldr s1, [x10, #8]
    ret

; dg_own() -> w0 crystals that stand when x19 is the dragon of its level's fight, else -1: own_fight_crystals
dg_own:
    mov x0, x19
    b _ef_own

; dg_player() -> x0 PV* of the player in the level of x21, or 0. dg_enemy: only one it may attack. Leaf
dg_player:
    ADR x0, _ai_player
    ldr w9, [x0, #PV_FLAGS]
    ldr x10, [x0, #PV_LEVEL]
    tst w9, #TIF_PRESENT
    ccmp x10, x21, #0, ne
    csel x0, x0, xzr, eq
    ret
dg_enemy:
    ADR x0, _ai_player
    ldr w9, [x0, #PV_FLAGS]
    ldr x10, [x0, #PV_LEVEL]
    mov w11, #(TIF_PRESENT | TIF_ALIVE | TIF_CREATIVE | TIF_SPECTATOR | TIF_HIDDEN)
    and w9, w9, w11
    mov w11, #(TIF_PRESENT | TIF_ALIVE)
    cmp w9, w11
    ccmp x10, x21, #0, eq
    csel x0, x0, xzr, eq
    ret
; dg_inrange(x0 PV*, d0 range) -> w0 1 within the range times how visible the player is, at least 2 blocks.
; nearest_enemy's range. Leaf
dg_inrange:
    ldr d1, [x0, #PV_VIS]
    fmov d2, #1.0
    fcmp d1, #0.0
    fcsel d1, d2, d1, eq
    fmul d0, d0, d1
    fmov d1, #2.0
    fmaxnm d6, d0, d1
    mov x11, x30
    ldp d0, d1, [x0, #PV_POS]
    ldr d2, [x0, #PV_POS+16]
    bl dg_dist2
    fmul d6, d6, d6
    fcmp d0, d6
    cset w0, ls
    ret x11

; ================================================================ nodes and paths (dragon.rs, path.rs)
; _drg_column(w0 node) -> w0 x, w1 z: dragon_node_column
FN _drg_column
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    mov w9, #60
    mov w10, #12
    mov w11, w0
    cmp w0, #12
    b.lo 1f
    mov w9, #40
    mov w10, #8
    sub w11, w0, #12
    cmp w0, #20
    b.lo 1f
    mov w9, #20
    mov w10, #4
    sub w11, w0, #20
1:  scvtf s5, w9                        ; radius
    scvtf s2, w10
    MOV32 w12, 0x40490fdb               ; PI
    fmov s3, w12
    fdiv s2, s3, s2                     ; step
    scvtf s4, w11
    fmul s2, s2, s4
    fneg s3, s3
    fadd s0, s3, s2
    fmov s1, #2.0
    fmul s0, s1, s0
    str s5, [sp, #16]
    bl dg_sc
    ldr s5, [sp, #16]
    fmul s1, s5, s1
    fmul s0, s5, s0
    fcvtms w0, s1
    fcvtms w1, s0
    ldp x29, x30, [sp], #48
    ret

; _drg_noleaves(LVL*, w1 x, w2 z) -> w0 first free y of the MOTION_BLOCKING_NO_LEAVES height map
FN _drg_noleaves
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    bl _lvl_height                      ; the same with leaves: it cannot be higher than that
    mov w22, w0
    ldr w23, [x19, #LVL_MINY]
1:  cmp w22, w23
    b.le 9f
    sub w22, w22, #1
    mov x0, x19
    mov w1, w20
    mov w2, w22
    mov w3, w21
    bl _lvl_get
    cbz w0, 1b
    bl _st_rec
    ldrb w9, [x0, #ST_FLUID]
    cbnz w9, 8f
    ldrh w1, [x0, #ST_BLOCK]
    DG w0, DG_THEIGHT
    bl _tag_has
    cbz w0, 1b
8:  add w22, w22, #1
9:  mov w0, w22
    LEAVE

; dg_nodes(): fills DR_NODES, each node once. dragon_nodes. Horizon does all of them on the first use; here one whose chunk
; is not there yet counts as 73, the least there is, and is measured when the chunk has come
dg_nodes:
    ldr w9, [x20, #DR_NODESET]
    mvn w9, w9
    tst w9, #0xffffff
    b.ne 1f
    ret
1:  ENTER
    ldr x21, [x19, #EN_LEVEL]
    add x22, x20, #DR_NODES
    mov w23, #0
2:  ldr w9, [x20, #DR_NODESET]
    lsr w9, w9, w23
    tbnz w9, #0, 3f
    mov w0, w23
    bl _drg_column
    str w0, [x22]
    str w1, [x22, #8]
    mov w2, w1
    mov w1, w0
    mov x0, x21
    bl _lvl_loaded
    mov w24, w0
    mov x0, x21
    ldr w1, [x22]
    ldr w2, [x22, #8]
    bl _drg_noleaves
    sub w9, w23, #12
    cmp w9, #8
    mov w10, #5
    mov w11, #15
    csel w10, w11, w10, lo
    add w0, w0, w10
    mov w9, #73
    cmp w0, w9
    csel w0, w0, w9, gt
    str w0, [x22, #4]
    ldr w9, [x20, #DR_NODESET]
    lsl w10, w24, w23
    orr w9, w9, w10
    str w9, [x20, #DR_NODESET]
3:  add x22, x22, #12
    add w23, w23, #1
    cmp w23, #24
    b.lo 2b
    LEAVE

; dg_lowest() -> w0 the first node it may use: 12, or 0 for the fight's dragon while crystals stand
dg_lowest:
    SUB
    bl dg_own
    cmp w0, #0
    mov w9, #12
    csel w0, wzr, w9, gt
    RETSUB

; dg_closest(d0, d1, d2) -> w0 node: closest_node
dg_closest:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    stp w9, w10, [sp, #16]
    str w11, [sp, #24]
    bl dg_nodes
    bl dg_lowest
    ldp w9, w10, [sp, #16]
    ldr w11, [sp, #24]
    mov w1, w0
    mov w12, #12
    add x2, x20, #DR_NODES
    umaddl x2, w1, w12, x2
    mov w12, #10000
    scvtf s1, w12
    mov w0, #0
1:  ldp w3, w4, [x2]
    ldr w5, [x2, #8]
    sub w3, w3, w9
    sub w4, w4, w10
    sub w5, w5, w11
    mul w3, w3, w3
    madd w3, w4, w4, w3
    madd w3, w5, w5, w3
    scvtf s0, w3
    fcmp s0, s1
    b.pl 2f
    fmov s1, s0
    mov w0, w1
2:  add x2, x2, #12
    add w1, w1, #1
    cmp w1, #24
    b.lo 1b
    ldp x29, x30, [sp], #48
    ret
dg_closest_self:
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    b dg_closest

; _drg_path(const i32 nodes[24][3], w1 lowest node, w2 from, w3 to, x4 const i32 last[3] or 0, x5 i32 out[26][3])
; -> w0 points, or -1 when the node it is at is the best it can do. path.rs find_dragon_path with path_heap.rs
.set HN_IDX, 0          ; i32 place in the heap, -1 none
.set HN_G, 4            ; f32
.set HN_F, 8
.set HN_FROM, 12        ; i32, -1 none
.set HN_CLOSED, 16      ; u32
.set HN_SIZE, 32
.set PF_ST, 0           ; HN[24]
.set PF_HEAP, 768       ; u32[24]
.set PF_LOCAL, 864
FN _drg_path
    ENTER PF_LOCAL
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov x23, x4
    mov x24, x5
    mov x9, sp
    mov w10, #24
    mov w11, #-1
1:  stp w11, wzr, [x9]
    stp wzr, w11, [x9, #8]
    str wzr, [x9, #HN_CLOSED]
    add x9, x9, #HN_SIZE
    subs w10, w10, #1
    b.ne 1b
    mov w0, w21
    mov w1, w22
    bl 80f
    mov x9, sp
    add x9, x9, x21, lsl #5
    str s0, [x9, #HN_F]
    mov w28, #0                         ; size of the heap
    mov w0, w21
    bl 60f
    mov w25, w21                        ; closest
2:  cbz w28, 7f
    ldr w26, [sp, #PF_HEAP]             ; pop
    sub w28, w28, #1
    cbz w28, 3f
    add x10, sp, #PF_HEAP
    ldr w0, [x10, w28, uxtw #2]
    str w0, [x10]
    mov x9, sp
    add x9, x9, x0, lsl #5
    str wzr, [x9]
    mov w1, #0
    bl 75f
3:  mov x27, sp
    add x27, x27, x26, lsl #5
    mov w9, #-1
    str w9, [x27]
    cmp w26, w22
    b.ne 4f
    mov w25, w22
    b 7f
4:  mov w0, w26
    mov w1, w22
    bl 80f
    fmov s8, s0
    mov w0, w25
    mov w1, w22
    bl 80f
    fcmp s8, s0
    csel w25, w26, w25, mi
    mov w9, #1
    str w9, [x27, #HN_CLOSED]
    str w20, [sp, #PF_LOCAL-16]         ; the neighbour
5:  ldr w1, [sp, #PF_LOCAL-16]
    cmp w1, #24
    b.hs 2b
    add w9, w1, #1
    str w9, [sp, #PF_LOCAL-16]
    adrp x9, dg_adj@PAGE
    add x9, x9, dg_adj@PAGEOFF
    ldr w9, [x9, w26, uxtw #2]
    lsr w9, w9, w1
    tbz w9, #0, 5b
    mov x10, sp
    add x10, x10, x1, lsl #5
    str x10, [sp, #PF_LOCAL-8]
    ldr w9, [x10, #HN_CLOSED]
    cbnz w9, 5b
    mov w0, w26
    bl 80f
    ldr s1, [x27, #HN_G]
    fadd s9, s1, s0                     ; tentative
    ldr x10, [sp, #PF_LOCAL-8]
    ldr w9, [x10]
    tbnz w9, #31, 6f
    ldr s1, [x10, #HN_G]
    fcmp s9, s1
    b.pl 5b
6:  str w26, [x10, #HN_FROM]
    str s9, [x10, #HN_G]
    ldr w0, [sp, #PF_LOCAL-16]
    sub w0, w0, #1
    mov w1, w22
    bl 80f
    fadd s0, s9, s0
    ldr x10, [sp, #PF_LOCAL-8]
    ldr w1, [x10]
    ldr s1, [x10, #HN_F]
    str s0, [x10, #HN_F]
    ldr w0, [sp, #PF_LOCAL-16]
    sub w0, w0, #1
    tbnz w1, #31, 61f
    fcmp s0, s1                         ; change_cost
    b.pl 62f
    bl 70f
    b 5b
62: bl 75f
    b 5b
61: bl 60f
    b 5b
7:  cmp w25, w21                        ; no way but the node it is at
    b.ne 71f
    cmp w21, w22
    b.eq 71f
    mov w0, #-1
    LEAVE
71: mov w9, w25                         ; how long
    mov w10, #0
72: add w10, w10, #1
    mov x11, sp
    add x11, x11, x9, lsl #5
    ldr w9, [x11, #HN_FROM]
    tbz w9, #31, 72b
    mov w0, w10
    mov w12, #12
    umaddl x13, w10, w12, x24           ; behind the last one
    mov w9, w25
73: sub x13, x13, #12
    umaddl x11, w9, w12, x19
    ldp w14, w15, [x11]
    ldr w16, [x11, #8]
    stp w14, w15, [x13]
    str w16, [x13, #8]
    mov x11, sp
    add x11, x11, x9, lsl #5
    ldr w9, [x11, #HN_FROM]
    tbz w9, #31, 73b
    cbz x23, 74f
    umaddl x13, w0, w12, x24
    ldp w14, w15, [x23]
    ldr w16, [x23, #8]
    stp w14, w15, [x13]
    str w16, [x13, #8]
    add w0, w0, #1
74: LEAVE
; insert node w0
60: mov x9, sp
    add x9, x9, x0, lsl #5
    str w28, [x9]
    mov w1, w28
    add w28, w28, #1
; up_heap: node w0 at place w1. Leaf
70: add x2, sp, #PF_HEAP
    mov x3, sp
    add x3, x3, x0, lsl #5
    ldr s2, [x3, #HN_F]
701: cbz w1, 702f
    sub w4, w1, #1
    lsr w4, w4, #1
    ldr w5, [x2, w4, uxtw #2]
    mov x6, sp
    add x6, x6, x5, lsl #5
    ldr s3, [x6, #HN_F]
    fcmp s2, s3
    b.ge 702f
    str w5, [x2, w1, uxtw #2]
    str w1, [x6]
    mov w1, w4
    b 701b
702: str w0, [x2, w1, uxtw #2]
    str w1, [x3]
    ret
; down_heap: node w0 at place w1. Leaf
75: add x2, sp, #PF_HEAP
    mov x3, sp
    add x3, x3, x0, lsl #5
    ldr s2, [x3, #HN_F]
751: lsl w4, w1, #1
    add w4, w4, #1
    cmp w4, w28
    b.hs 702b
    ldr w5, [x2, w4, uxtw #2]
    mov x6, sp
    add x6, x6, x5, lsl #5
    ldr s3, [x6, #HN_F]
    mov w9, #0x7f800000
    fmov s4, w9
    add w7, w4, #1
    cmp w7, w28
    b.hs 752f
    ldr w8, [x2, w7, uxtw #2]
    mov x10, sp
    add x10, x10, x8, lsl #5
    ldr s4, [x10, #HN_F]
752: fcmp s3, s4
    b.pl 753f
    fcmp s3, s2
    b.ge 702b
    str w5, [x2, w1, uxtw #2]
    str w1, [x6]
    mov w1, w4
    b 751b
753: fcmp s4, s2
    b.ge 702b
    str w8, [x2, w1, uxtw #2]
    str w1, [x10]
    mov w1, w7
    b 751b
; distance of the nodes w0, w1 -> s0. Leaf
80: mov w9, #12
    umaddl x2, w0, w9, x19
    umaddl x3, w1, w9, x19
    ldp w4, w5, [x2]
    ldr w6, [x2, #8]
    ldp w7, w8, [x3]
    ldr w9, [x3, #8]
    sub w4, w7, w4
    sub w5, w8, w5
    sub w6, w9, w6
    scvtf s0, w4
    scvtf s1, w5
    scvtf s2, w6
    fmul s0, s0, s0
    fmul s1, s1, s1
    fmul s2, s2, s2
    fadd s0, s0, s1
    fadd s0, s0, s2
    fsqrt s0, s0
    ret

; dg_path(w0 from, w1 to, x2 const i32 last[3] or 0) -> w0 1: the path is set, and its first point is behind it.
; dragon_path with the advance that always follows
dg_path:
    ENTER
    mov w22, w0
    mov w23, w1
    mov x24, x2
    bl dg_nodes
    bl dg_lowest
    mov w1, w0
    add x0, x20, #DR_NODES
    mov w2, w22
    mov w3, w23
    mov x4, x24
    add x5, x20, #DR_PATH
    bl _drg_path
    mov w9, #1
    stp w0, w9, [x20, #DR_PATHN]
    cmp w0, #0
    cset w0, ge
    LEAVE

; dg_done() -> flags: lt = points are left, ge = the path is walked, and w9 -1 without a path (also ge). Leaf
dg_done:
    ldp w9, w10, [x20, #DR_PATHN]
    cmp w10, w9
    ret

; dg_next(): next_target: the next point of the path, up to 20 blocks higher, becomes the target if there is one
dg_next:
    ldp w9, w10, [x20, #DR_PATHN]
    cmp w10, w9
    b.lt 1f
    ret
1:  SUB
    add w11, w10, #1
    str w11, [x20, #DR_PATHI]
    mov w11, #12
    add x9, x20, #DR_PATH
    umaddl x9, w10, w11, x9
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    scvtf d0, w10
    scvtf d1, w11
    scvtf d2, w12
    stp d0, d1, [x20, #DR_TARGET]
    str d2, [x20, #DR_TARGET+16]
    mov w9, #1
    str w9, [x20, #DR_TSET]
    OWNRNG
    bl _lr_float
    fmov s1, #20.0
    fmul s0, s0, s1
    fcvt d0, s0
    ldr d1, [x20, #DR_TARGET+8]
    fadd d0, d1, d0
    str d0, [x20, #DR_TARGET+8]
    RETSUB

; dg_inner(w0) -> w0: a node of the middle ring. dg_outer(w0): of the outer one. Leaf
dg_inner:
    sub w0, w0, #12
    and w0, w0, #7
    add w0, w0, #12
    ret
dg_outer:
    mov w9, #12
    sdiv w10, w0, w9
    msub w0, w10, w9, w0
    tst w0, #0x80000000
    csel w9, w9, wzr, ne
    add w0, w0, w9
    ret

; dg_ring(w0 1 = holding pattern, 0 = strafe): ring_path: a path to the next node around a ring
dg_ring:
    ENTER
    mov w22, w0
    OWNRNG
    mov w1, #8
    bl _lr_bound
    mov w23, w0
    bl dg_closest_self
    mov w24, w0
    mov w25, w0
    ldr w9, [x20, #DR_CLOCK]
    cbnz w23, 1f
    eor w9, w9, #1
    str w9, [x20, #DR_CLOCK]
    add w25, w25, #6
1:  sub w10, w25, #1
    cmp w9, #0
    csinc w25, w10, w25, eq
    bl dg_own
    sub w9, w22, #1                     ; >= 0 holding, > 0 strafing; -1 is no fight
    cmn w9, #1
    csinc w10, wzr, wzr, ne             ; least count
    cmp w0, w10
    mov w0, w25
    b.lt 2f
    bl dg_outer
    b 3f
2:  bl dg_inner
3:  mov w1, w0
    mov w0, w24
    mov x2, #0
    bl dg_path
    LEAVE

; ================================================================ phases (dragon.rs tick_phase)
; dg_phase(w0 P_*) -> w0 1 when it begins: EnderDragonPhaseManager.setPhase. x20 = DR
dg_phase:
    ldr w9, [x20, #DR_PHASE]
    cmp w9, w0
    ccmp w0, #P_STRAFE, #0, eq
    b.eq 1f
    cmp w9, w0
    b.eq 8f
    cmp w9, #P_DYING                    ; nothing ends the dying flight
    b.eq 7f
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    cmp w9, #P_FLAMING
    b.ne 2f
    ldr w0, [x20, #DR_FLAME]            ; DragonSittingFlamingPhase.end
    cbz w0, 2f
    str wzr, [x20, #DR_FLAME]
    bl _ent_by_id
    cbz x0, 2f
    bl _ent_remove
2:  ldr w0, [sp, #16]
    cmp w0, #P_FLAMING
    b.ne 3f
    ldr w9, [x20, #DR_FLAMES]
    add w9, w9, #1
    str w9, [x20, #DR_FLAMES]
3:  mov w9, #-1
    stp w0, wzr, [x20, #DR_PHASE]       ; and no target
    stp w9, wzr, [x20, #DR_PATHN]
    stp wzr, wzr, [x20, #DR_CLOCK]      ; and DR_COUNT
    mov w9, #1
    stp w9, wzr, [x20, #DR_FIRST]       ; and DR_WHO
    ldp x29, x30, [sp], #32
8:  mov w0, #1
    ret
7:  mov w0, #0
    ret

; dg_look(double out[3]): dragon_look: where the head looks along. x19, x20, x21
dg_look:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    movi d0, #0
    ldr w9, [x20, #DR_PHASE]
    cmp w9, #P_LANDING
    ccmp w9, #P_TAKEOFF, #4, ne
    b.eq 1f
    INPHASE PM_SIT
    b.eq 3f
    FCONST s0, -45.0
    b 3f
1:  mov x0, x21
    mov w1, #0
    mov w2, #0
    bl _drg_noleaves
    scvtf d1, w0
    fmov d0, #0.5
    fmov d2, #0.5
    bl dg_dist2
    fsqrt d0, d0
    fcvt s0, d0
    fmov s1, #0.25                      ; / 4
    fmul s0, s0, s1
    fmov s1, #1.0
    fmaxnm s0, s0, s1
    fmov s1, #-6.0
    fdiv s0, s1, s0
    fmov s1, #1.5
    fmul s0, s0, s1
    fmov s1, #5.0
    fmul s0, s0, s1
3:  ldr s1, [x19, #EN_YAW]
    ldr x0, [sp, #16]
    bl _jm_look
    ldp x29, x30, [sp], #32
    ret

; dg_ho(x0 const f64 pos[3], d0 height, d1 horizontal distance) -> d1 how high it aims: y + min(0.4 + d/80 - 1, 10). Leaf
dg_ho:
    FCONST s2, 0.4
    fcvt d2, s2
    mov w9, #80
    scvtf d3, w9
    fdiv d1, d1, d3
    fadd d1, d2, d1
    fmov d3, #1.0
    fsub d1, d1, d3
    fmov d3, #10.0
    fminnm d1, d1, d3
    fadd d1, d0, d1
    ret

; dg_begin(x0 const f64 at[3]): strafe_begin: a path to the player there
dg_begin:
    ENTER 16
    mov x22, x0
    bl dg_closest_self
    mov w23, w0
    ldp d0, d1, [x22]
    ldr d2, [x22, #16]
    bl dg_closest
    mov w24, w0
    ldp d0, d4, [x22]
    ldr d2, [x22, #16]
    fcvtms w25, d0
    fcvtms w26, d2
    scvtf d0, w25
    scvtf d2, w26
    ldr d3, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d0, d0, d3
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d2, d2, d2
    fadd d0, d0, d2
    fsqrt d1, d0
    fmov d0, d4
    bl dg_ho
    fcvtms w9, d1
    stp w25, w9, [sp]
    str w26, [sp, #8]
    mov w0, w23
    mov w1, w24
    mov x2, sp
    bl dg_path
    bl dg_next
    LEAVE

; _drg_aims(s0 yaw, d1 dx, d2 dz) -> w0 1 within 9.5 degrees of its heading: within_strafe_angle
FN _drg_aims
    SUB
    bl dg_angle
    fcmp s0, #0.0
    b.lt 1f
    fmov s1, #10.0
    fcmp s0, s1
    cset w0, mi
    RETSUB
1:  mov w0, #0
    RETSUB
; dg_angle(s0 yaw, d1 dx, d2 dz) -> s0 degrees between them + 0.5. The float dot, Math.acos
dg_angle:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp d1, d2, [sp, #16]
    bl dg_scdeg
    fneg s1, s1
    fcvt d0, s0
    fcvt d2, s1
    movi d1, #0
    bl dg_norm
    stp d0, d2, [sp, #32]
    ldp d0, d2, [sp, #16]
    movi d1, #0
    bl dg_norm
    ldp d3, d4, [sp, #32]
    fmul d0, d3, d0
    movi d1, #0
    fadd d0, d0, d1                     ; the height adds a zero between them
    fmul d2, d4, d2
    fadd d0, d0, d2
    fcvt s0, d0
    fcvt d0, s0
    bl _acos
    LITS s1, F_DEG
    fcvt d1, s1
    fmul d0, d0, d1
    fcvt s0, d0
    fmov s1, #0.5
    fadd s0, s0, s1
    ldp x29, x30, [sp], #48
    ret

; dg_tick_phase(): one step of the phase. x19 EN*, x20 DR*, x21 LVL*. d8 = the podium's height, d9-d11 = where it is
dg_tick_phase:
    ENTER 64
    ldr w9, [x20, #DR_WANT]             ; a crystal was destroyed
    cbz w9, 1f
    str wzr, [x20, #DR_WANT]
    ldr w9, [x20, #DR_PHASE]
    cbnz w9, 1f                         ; P_HOLDING only
    bl dg_player
    cbz x0, 1f
    mov x22, x0
    mov w0, #P_STRAFE
    bl dg_phase
    mov w9, #1
    str w9, [x20, #DR_WHO]
    add x0, x22, #PV_POS
    bl dg_begin
1:  mov x0, x21
    mov w1, #0
    mov w2, #0
    bl _drg_noleaves
    scvtf d8, w0
    ldp d9, d10, [x19, #EN_POS]
    ldr d11, [x19, #EN_POS+16]
    ldr w9, [x20, #DR_PHASE]
    adr x10, 2f
    ldrsw x9, [x10, w9, uxtw #2]
    add x10, x10, x9
    br x10
2:  .long dp_holding-2b, dp_strafe-2b, dp_approach-2b, dp_landing-2b, dp_takeoff-2b, dp_flaming-2b
    .long dp_scanning-2b, dp_attacking-2b, dp_charging-2b, dp_dying-2b, dp_hover-2b
dp_begin:                               ; w0: the next phase
    bl dg_phase
dp_end:
    LEAVE

dp_holding:
    bl dg_far
    b.eq dp_end
    ldp w9, w10, [x20, #DR_PATHN]
    tbnz w9, #31, 5f
    cmp w10, w9
    b.lt 6f
    bl dg_own                           ; the path is walked: land, strafe, or go on
    cmp w0, #0
    csel w22, w0, wzr, gt
    add w1, w22, #3
    OWNRNG
    bl _lr_bound
    cbnz w0, 3f
    mov w0, #P_APPROACH
    b dp_begin
3:  bl dg_enemy
    cbz x0, 5f
    mov x23, x0
    ldp d0, d1, [x23, #PV_POS]          ; from the egg's centre
    ldr d2, [x23, #PV_POS+16]
    fmov d3, #0.5
    fadd d4, d8, d3
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d3
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    mov w9, #512
    scvtf d1, w9
    fdiv d0, d0, d1
    fmov d1, #2.0
    fadd d0, d0, d1
    fcvtzs w1, d0
    OWNRNG
    bl _lr_bound
    cbz w0, 4f
    add w1, w22, #2
    OWNRNG
    bl _lr_bound
    cbnz w0, 5f
4:  mov w0, #P_STRAFE
    bl dg_phase
    mov w9, #1
    str w9, [x20, #DR_WHO]
    add x0, x23, #PV_POS
    bl dg_begin
    b dp_end
5:  mov w0, #1
    bl dg_ring
6:  bl dg_next
    b dp_end

dp_strafe:
    bl dg_player
    ldr w9, [x20, #DR_WHO]
    cmp w9, #0
    csel x22, x0, xzr, ne
    cbnz x22, 1f
    mov w0, #P_HOLDING
    b dp_begin
1:  ldp d12, d13, [x22, #PV_POS]
    ldr d14, [x22, #PV_POS+16]
    ldp w9, w10, [x20, #DR_PATHN]
    tbnz w9, #31, 2f
    cmp w10, w9
    b.lt 2f
    fsub d0, d12, d9
    fsub d1, d14, d11
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fsqrt d1, d0
    fmov d0, d13
    bl dg_ho
    stp d12, d1, [x20, #DR_TARGET]
    str d14, [x20, #DR_TARGET+16]
    mov w9, #1
    str w9, [x20, #DR_TSET]
2:  bl dg_far
    b.eq 4f
    bl dg_done
    b.lt 3f
    mov w0, #0
    bl dg_ring
3:  bl dg_next
4:  fmov d0, d12
    fmov d1, d13
    fmov d2, d14
    bl dg_dist2
    mov w9, #4096
    scvtf d1, w9
    fcmp d0, d1
    b.pl 6f
    DCONST d0, 6.8
    fadd d0, d10, d0
    stp d9, d0, [sp]
    str d11, [sp, #16]
    ldr d0, [x22, #PV_BOX+32]
    DCONST d1, 0.18
    fsub d0, d0, d1
    stp d12, d0, [sp, #24]
    str d14, [sp, #40]
    mov x0, x21
    mov x1, sp
    add x2, sp, #24
    mov w3, #0
    bl _ai_clear
    cbz w0, 6f
    ldr w9, [x20, #DR_COUNT]
    add w9, w9, #1
    str w9, [x20, #DR_COUNT]
    cmp w9, #5
    b.lt dp_end
    ldr s0, [x19, #EN_YAW]
    fsub d1, d12, d9
    fsub d2, d14, d11
    bl _drg_aims
    cbz w0, dp_end
    movi d0, #0                         ; from the head, one block back along the view
    ldr s1, [x19, #EN_YAW]
    mov x0, sp
    bl _jm_look
    PART x9, 0
    ldp d0, d1, [x9, #EN_POS]
    ldr d2, [x9, #EN_POS+16]
    ldr d3, [sp]
    ldr d4, [sp, #16]
    fsub d0, d0, d3
    fmov d5, #0.5
    fadd d1, d1, d5
    fadd d1, d1, d5
    fsub d2, d2, d4
    fsub d3, d12, d0
    DCONST d4, 0.9
    fadd d4, d13, d4
    fsub d4, d4, d1
    fsub d5, d14, d2
    bl dg_fireball
    mov w0, #P_HOLDING
    b dp_begin
6:  ldr w9, [x20, #DR_COUNT]
    cmp w9, #0
    b.le dp_end
    sub w9, w9, #1
    str w9, [x20, #DR_COUNT]
    b dp_end

dp_approach:
    bl dg_far
    b.eq dp_end
    bl dg_done
    b.lt 3f
    bl dg_closest_self
    mov w22, w0
    bl dg_enemy
    mov w9, #40
    scvtf d3, w9
    cbz x0, 1f
    ldr d0, [x0, #PV_POS]               ; the far side of the fountain from the player
    ldr d2, [x0, #PV_POS+16]
    bl dg_norm2
    fneg d0, d0
    fneg d2, d2
    fmul d0, d0, d3
    fmul d2, d2, d3
    mov w9, #105
    scvtf d1, w9
    b 2f
1:  fmov d0, d3
    fmov d1, d8
    movi d2, #0
2:  bl dg_closest
    mov w1, w0
    fcvtzs w9, d8
    stp wzr, w9, [sp]
    str wzr, [sp, #8]
    mov x2, sp
    mov w0, w22
    bl dg_path
3:  bl dg_next
    ldp w9, w10, [x20, #DR_PATHN]
    tbnz w9, #31, dp_end
    cmp w10, w9
    b.lt dp_end
    mov w0, #P_LANDING
    b dp_begin

dp_landing:
    bl dp_podium
    ldp d0, d1, [x20, #DR_TARGET]
    ldr d2, [x20, #DR_TARGET+16]
    bl dg_dist2
    fmov d1, #1.0
    fcmp d0, d1
    b.pl dp_end
    str wzr, [x20, #DR_FLAMES]
    mov w0, #P_SCANNING
    b dp_begin
dp_podium:                              ; the podium's top unless there is a target. Leaf
    ldr w9, [x20, #DR_TSET]
    cbnz w9, 1f
    fmov d0, #0.5
    stp d0, d8, [x20, #DR_TARGET]
    str d0, [x20, #DR_TARGET+16]
    mov w9, #1
    str w9, [x20, #DR_TSET]
1:  ret

dp_takeoff:
    ldr w9, [x20, #DR_FIRST]
    ldr w10, [x20, #DR_PATHN]
    cbnz w9, 1f
    tbnz w10, #31, 1f
    fmov d0, #0.5
    fmov d1, d8
    fmov d2, #0.5
    bl dg_dist2
    mov w9, #100
    scvtf d1, w9
    fcmp d0, d1
    b.lt dp_end
    mov w0, #P_HOLDING
    b dp_begin
1:  str wzr, [x20, #DR_FIRST]
    bl dg_closest_self
    mov w22, w0
    mov x0, sp
    bl dg_look
    ldr d0, [sp]
    ldr d2, [sp, #16]
    mov w9, #40
    scvtf d3, w9
    fneg d0, d0
    fneg d2, d2
    fmul d0, d0, d3
    fmul d2, d2, d3
    mov w9, #105
    scvtf d1, w9
    bl dg_closest
    mov w23, w0
    bl dg_own
    cmp w0, #0
    mov w0, w23
    b.le 2f
    bl dg_outer
    b 3f
2:  bl dg_inner
3:  mov w1, w0
    mov w0, w22
    mov x2, #0
    bl dg_path
    bl dg_next
    ldr w9, [x20, #DR_PATHN]            ; no way: an empty path
    tbz w9, #31, dp_end
    stp wzr, wzr, [x20, #DR_PATHN]
    b dp_end

dp_scanning:
    ldr w22, [x20, #DR_COUNT]
    add w22, w22, #1
    str w22, [x20, #DR_COUNT]
    bl dg_enemy
    cbz x0, 5f
    mov x23, x0
    ldr d0, [x23, #PV_POS+8]
    fabd d0, d0, d10
    fmov d1, #10.0
    fcmp d0, d1
    b.hi 5f
    fmov d0, #20.0
    bl dg_inrange
    cbz w0, 5f
    cmp w22, #25
    b.le 1f
    mov w0, #P_ATTACKING
    b dp_begin
1:  ldr d1, [x23, #PV_POS]              ; it turns while the player is off its heading
    ldr d2, [x23, #PV_POS+16]
    fsub d1, d1, d9
    fsub d2, d2, d11
    ldr s0, [x19, #EN_YAW]
    bl dg_angle
    fcmp s0, #0.0
    b.lt 2f
    fmov s1, #10.0
    fcmp s0, s1
    b.ls dp_end
2:  PART x9, 0
    ldr d0, [x9, #EN_POS]
    ldr d1, [x9, #EN_POS+16]
    ldr d12, [x23, #PV_POS]
    ldr d13, [x23, #PV_POS+16]
    fsub d12, d12, d0
    fsub d13, d13, d1
    fmov d0, d12
    fmov d1, d13
    bl _proj_atan2
    LITS s1, F_DEG
    fcvt d1, s1
    fmul d0, d0, d1
    mov w9, #180
    scvtf d1, w9
    fsub d0, d1, d0
    ldr s1, [x19, #EN_YAW]
    fcvt d1, s1
    fsub d0, d0, d1
    bl dg_wrap64
    mov w9, #100
    scvtf d1, w9
    fminnm d0, d0, d1
    fneg d1, d1
    fmaxnm d0, d0, d1
    fcvt s0, d0
    fmul d1, d12, d12
    fmul d2, d13, d13
    fadd d1, d1, d2
    fsqrt d1, d1
    fcvt s1, d1
    fmov s2, #1.0
    fadd s1, s1, s2
    mov w9, #40
    scvtf s2, w9
    fminnm s1, s1, s2
    FCONST s2, 0.7
    fdiv s2, s2, s1
    fdiv s2, s2, s1
    fmul s0, s0, s2
    ldr s3, [x20, #DR_YACC]
    FCONST s4, 0.8
    fmul s3, s3, s4
    fadd s3, s3, s0
    str s3, [x20, #DR_YACC]
    ldr s0, [x19, #EN_YAW]
    fadd s0, s0, s3
    str s0, [x19, #EN_YAW]
    b dp_end
5:  cmp w22, #100
    b.lt dp_end
    bl dg_enemy
    cbz x0, 6f
    mov x23, x0
    mov w9, #150
    scvtf d0, w9
    bl dg_inrange
    cbz w0, 6f
    mov w0, #P_CHARGING
    bl dg_phase
    ldp x9, x10, [x23, #PV_POS]
    ldr x11, [x23, #PV_POS+16]
    stp x9, x10, [x20, #DR_TARGET]
    str x11, [x20, #DR_TARGET+16]
    mov w9, #1
    str w9, [x20, #DR_TSET]
    b dp_end
6:  mov w0, #P_TAKEOFF
    b dp_begin

dp_attacking:
    ldr w9, [x20, #DR_COUNT]
    add w9, w9, #1
    str w9, [x20, #DR_COUNT]
    cmp w9, #40
    b.le dp_end
    mov w0, #P_FLAMING
    b dp_begin

dp_flaming:
    ldr w9, [x20, #DR_COUNT]
    add w9, w9, #1
    str w9, [x20, #DR_COUNT]
    cmp w9, #200
    b.lt 1f
    ldr w9, [x20, #DR_FLAMES]
    cmp w9, #4
    mov w0, #P_SCANNING
    mov w10, #P_TAKEOFF
    csel w0, w10, w0, ge
    b dp_begin
1:  cmp w9, #10
    b.ne dp_end
    PART x9, 0
    ldp d12, d13, [x9, #EN_POS]
    ldr d14, [x9, #EN_POS+16]
    fsub d0, d12, d9
    fsub d2, d14, d11
    bl dg_norm2
    fmov d3, #2.5
    fmul d0, d0, d3
    fmul d2, d2, d3
    fadd d12, d12, d0
    fadd d14, d14, d2
    fmov d0, #0.5
    fadd d13, d13, d0
2:  fcmp d13, #0.0                      ; down to the ground
    b.le 3f
    mov x0, x21
    fcvtms w1, d12
    fcvtms w2, d13
    fcvtms w3, d14
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tst w9, #SF_AIR
    b.eq 3f
    fmov d0, #1.0
    fsub d13, d13, d0
    b 2b
3:  frintm d1, d13
    fmov d0, #1.0
    fadd d1, d1, d0
    fmov d0, d12
    fmov d2, d14
    mov x0, x21
    ldr w1, [x19, #EN_ID]
    mov x2, #0
    bl _cloud_spawn
    cbz x0, dp_end
    ldr w9, [x0, #EN_ID]
    str w9, [x20, #DR_FLAME]
    fmov s0, #5.0
    str s0, [x0, #PC_RADIUS]
    mov w9, #200
    str w9, [x0, #PC_DURATION]
    str wzr, [x0, #PC_PERTICK]
    ldr w9, [x0, #PJ_FLAGS]
    orr w9, w9, #PJF_WEAK
    str w9, [x0, #PJ_FLAGS]
    fmov s0, #10.0
    fmov s1, #0.5
    stp s0, s1, [x0, #EN_WIDTH]
    bl _ent_resized
    b dp_end

dp_charging:
    ldr w9, [x20, #DR_TSET]
    cbz w9, 2f
    ldr w22, [x20, #DR_COUNT]           ; charge_tick
    cmp w22, #0
    b.le 1f
    add w9, w22, #1
    str w9, [x20, #DR_COUNT]
    cmp w22, #10
    b.ge 2f
1:  bl dg_far
    b.eq dp_end
    ldr w9, [x20, #DR_COUNT]
    add w9, w9, #1
    str w9, [x20, #DR_COUNT]
    b dp_end
2:  mov w0, #P_HOLDING
    b dp_begin

dp_dying:
    ldr w22, [x20, #DR_COUNT]
    add w9, w22, #1
    str w9, [x20, #DR_COUNT]
    mov w10, #10
    udiv w9, w22, w10
    msub w9, w9, w10, w22
    cbnz w9, 1f
    DG w0, DG_PEMIT
    add x1, x20, #DR_CRNG
    bl dg_puff
1:  bl dp_podium
    ldp d0, d1, [x20, #DR_TARGET]
    ldr d2, [x20, #DR_TARGET+16]
    bl dg_dist2
    mov w9, #100
    scvtf d1, w9
    mov w9, #22500
    scvtf d2, w9
    fmov s3, #1.0
    movi d4, #0
    fcmp d0, d1
    fccmp d0, d2, #2, ge
    fcsel s0, s3, s4, ls
    str s0, [x19, #EN_HEALTH]
    b dp_end

dp_hover:
    ldr w9, [x20, #DR_TSET]
    cbnz w9, dp_end
    stp d9, d10, [x20, #DR_TARGET]
    str d11, [x20, #DR_TARGET+16]
    mov w9, #1
    str w9, [x20, #DR_TSET]
    b dp_end

; dg_norm2(d0, d2) -> d0, d2: glam's normalize_or_zero of two numbers: times the reciprocal. Keeps d3. Leaf
dg_norm2:
    fmul d4, d0, d0
    fmul d5, d2, d2
    fadd d4, d4, d5
    fsqrt d4, d4
    fmov d5, #1.0
    fdiv d4, d5, d4
    fmov x9, d4
    mov x10, #0x7ff0000000000000
    cmp x9, x10
    b.hs 1f                             ; infinite or no number
    fmul d0, d0, d4
    fmul d2, d2, d4
    ret
1:  movi d0, #0
    movi d2, #0
    ret

; dg_fireball(d0-d2 from, d3-d5 direction): spawn_dragon_fireball
dg_fireball:
    ENTER 48
    stp d0, d1, [sp]
    str d2, [sp, #16]
    stp d3, d4, [sp, #24]
    str d5, [sp, #40]
    DG w1, DG_SSHOOT
    mov x0, x21
    fmov s3, #10.0
    fmov s4, #1.0
    bl _lvl_sound
    DG w1, DG_ETBALL
    mov x0, x21
    ldr w2, [x19, #EN_ID]
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    bl _proj_new
    cbz x0, 9f
    mov x22, x0
    ldp d0, d1, [sp, #24]
    ldr d2, [sp, #40]
    bl dg_norm
    mov x0, x22
    bl _proj_hurl                       ; normalises once more and takes a tenth
9:  LEAVE

; dg_puff(w0 T_* or -1, x1 LR*): one explosion somewhere in its body: 2 up, 8 by 4 by 8 around
dg_puff:
    ENTER
    mov w22, w0
    mov x23, x1
    fmov s8, #8.0
    bl 1f
    fmov d9, d0
    fmov s8, #4.0
    bl 1f
    fmov d10, d0
    fmov s8, #8.0
    bl 1f
    tbnz w22, #31, 9f
    fmov d2, d0
    ldp d0, d1, [x19, #EN_POS]
    ldr d3, [x19, #EN_POS+16]
    fadd d0, d0, d9
    fmov d4, #2.0
    fadd d1, d1, d4
    fadd d1, d1, d10
    fadd d2, d3, d2
    movi d3, #0
    movi d4, #0
    movi d5, #0
    mov w0, w22
    mov x1, #0
    bl _pt_add
9:  LEAVE
1:  SUB
    mov x0, x23
    bl _lr_float
    fmov s1, #0.5
    fsub s0, s0, s1
    fmul s0, s0, s8
    fcvt d0, s0
    RETSUB

; ================================================================ body (dragon.rs place_dragon_parts, tick_body_rotation)
; dg_put(w0 part, s0 x, d1 y, s2 z from the feet). Leaf
dg_put:
    PART x9, 0
    add x9, x9, x0, lsl #10            ; E_STRIDE
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fcvt d0, s0
    fcvt d2, s2
    fadd d0, d3, d0
    fadd d1, d4, d1
    fadd d2, d5, d2
    stp d0, d1, [x9, #EN_POS]
    str d2, [x9, #EN_POS+16]
    ret

; dg_place(): where the parts are, from its yaw and its flight history, then the body's rotation
; s8 cos and s9 sin of the tilt, s10, s11 sine and cosine of the yaw, s12 yaw in radians
dg_place:
    ENTER
    mov w0, #5
    bl dg_sample
    fmov d13, d0                        ; d13, s14: five ticks ago
    fmov s14, s1
    mov w0, #10
    bl dg_sample
    fsub d0, d13, d0
    fcvt s0, d0
    fmov s1, #10.0
    fmul s0, s0, s1
    bl dg_scdeg
    fmov s8, s1
    fmov s9, s0
    ldr s0, [x19, #EN_YAW]
    LITS s1, F_RAD
    fmul s12, s0, s1
    fmov s0, s12
    bl dg_sc
    fmov s10, s0
    fmov s11, s1
    fmov s3, #0.5
    fmul s0, s10, s3
    fneg s2, s11
    fmul s2, s2, s3
    movi d1, #0
    mov w0, #2
    bl dg_put
    fmov s3, #4.5
    fmul s0, s11, s3
    fmul s2, s10, s3
    fmov d1, #2.0
    mov w0, #6
    bl dg_put
    fmov s3, #-4.5
    fmul s0, s11, s3
    fmul s2, s10, s3
    fmov d1, #2.0
    mov w0, #7
    bl dg_put
    ldr s0, [x20, #DR_YACC]
    FCONST s1, 0.01
    fmul s0, s0, s1
    fsub s0, s12, s0
    bl dg_sc
    fmov s15, s1
    str s0, [sp, #-16]!
    fmov s4, #-1.0                      ; how high the head is held
    INPHASE PM_SIT
    b.ne 1f
    mov w0, #0
    bl dg_sample
    fsub d0, d13, d0
    fcvt s4, d0
1:  str s4, [sp, #4]
    fmov s5, #6.5
    mov w0, #0
    bl 7f
    fmov s5, #5.5
    mov w0, #1
    bl 7f
    add sp, sp, #16
    mov w22, #0
2:  lsl w0, w22, #1
    add w0, w0, #12
    bl dg_sample
    fsub d15, d0, d13                   ; its height over the one five ticks ago
    fsub s0, s1, s14
    bl dg_wrap
    LITS s1, F_RAD
    fmul s0, s0, s1
    fadd s0, s12, s0
    bl dg_sc
    add w9, w22, #1
    scvtf s3, w9
    fadd s3, s3, s3                     ; (i + 1) * 2
    fmov s4, #1.5
    fmul s5, s10, s4
    fmul s0, s0, s3
    fadd s0, s5, s0
    fneg s0, s0
    fmul s0, s0, s8
    fmul s5, s11, s4
    fmul s1, s1, s3
    fadd s2, s5, s1
    fmul s2, s2, s8
    fadd s3, s3, s4
    fmul s3, s3, s9
    fcvt d3, s3
    fsub d1, d15, d3
    fmov d3, #1.5
    fadd d1, d1, d3
    add w0, w22, #3
    bl dg_put
    add w22, w22, #1
    cmp w22, #3
    b.lo 2b
    bl dg_body
    LEAVE
; head and neck: w0 part, s5 how far ahead; [sp] sine, [sp+4] height
7:  ldp s0, s4, [sp]
    fmul s0, s0, s5
    fmul s0, s0, s8
    fneg s2, s15
    fmul s2, s2, s5
    fmul s2, s2, s8
    fmul s1, s9, s5
    fadd s1, s4, s1
    fcvt d1, s1
    b dg_put

; dg_body(): tick_body_rotation: the body follows the flight, or the head once it is still
dg_body:
    SUB
    ldr d0, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS+16]
    ldr d2, [x19, #EN_PREV]
    ldr d3, [x19, #EN_PREV+16]
    fsub d0, d0, d2
    fsub d1, d1, d3
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    DCONST d1, 2.5000003e-7
    fcmp d0, d1
    b.le 1f
    ldr s1, [x19, #EN_YAW]
    str s1, [x19, #EN_BODYYAW]
    ldr s0, [x19, #EN_HEADYAW]
    mov w9, #75
    scvtf s2, w9
    bl dg_rotif
    str s0, [x19, #EN_HEADYAW]
    str s0, [x20, #DR_STHEAD]
    str wzr, [x20, #DR_STTIME]
    RETSUB
1:  ldr s1, [x19, #EN_HEADYAW]
    ldr s0, [x20, #DR_STHEAD]
    fabd s0, s1, s0
    fmov s2, #15.0
    fcmp s0, s2
    b.le 2f
    str wzr, [x20, #DR_STTIME]
    str s1, [x20, #DR_STHEAD]
    ldr s0, [x19, #EN_BODYYAW]
    mov w9, #75
    scvtf s2, w9
    b 3f
2:  ldr w9, [x20, #DR_STTIME]
    add w9, w9, #1
    str w9, [x20, #DR_STTIME]
    subs w9, w9, #10
    b.le 4f
    scvtf s2, w9
    fmov s3, #10.0
    fdiv s2, s2, s3
    fmov s3, #1.0
    fminnm s2, s2, s3
    fsub s2, s3, s2
    mov w9, #75
    scvtf s3, w9
    fmul s2, s3, s2
    ldr s0, [x19, #EN_BODYYAW]
3:  bl dg_rotif
    str s0, [x19, #EN_BODYYAW]
4:  RETSUB

; dg_box(x0 const EN*, x1 f64 out[6], d5 grown sideways, d6 grown up and down, d7 moved up). Leaf
dg_box:
    ldp s0, s1, [x0, #EN_WIDTH]
    fcvt d0, s0
    fcvt d1, s1
    fmov d2, #0.5
    fmul d0, d0, d2
    ldp d2, d3, [x0, #EN_POS]
    ldr d4, [x0, #EN_POS+16]
    fsub d16, d2, d0
    fadd d17, d2, d0
    fsub d18, d4, d0
    fadd d19, d4, d0
    fadd d20, d3, d1
    fsub d16, d16, d5
    fadd d17, d17, d5
    fsub d18, d18, d5
    fadd d19, d19, d5
    fsub d3, d3, d6
    fadd d20, d20, d6
    fadd d3, d3, d7
    fadd d20, d20, d7
    stp d16, d3, [x1]
    stp d18, d17, [x1, #16]
    stp d20, d19, [x1, #32]
    ret
; dg_meet(x0, x1 boxes) -> w0 1 when they overlap by more than nothing. Leaf
dg_meet:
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

; ================================================================ contacts (dragon.rs dragon_contacts, dragon_contacts.rs)
; dg_push(d0 x, d1 z of the victim; d8, d9 middle of the body) -> d0, d1, d2 the wing's push. Leaf
dg_push:
    fsub d0, d0, d8
    fsub d2, d1, d9
    fmul d3, d0, d0
    fmul d4, d2, d2
    fadd d3, d3, d4
    DCONST d4, 0.1
    fmaxnm d3, d3, d4
    fdiv d0, d0, d3
    fdiv d2, d2, d3
    fmov d4, #4.0
    fmul d0, d0, d4
    fmul d2, d2, d4
    FCONST s1, 0.2
    fcvt d1, s1
    ret
; the parts that touch, in this order: wing, wing, head, neck
.section __TEXT,__const
dg_order: .byte 6, 7, 0, 1
.text
dg_contacts:
    ENTER 48
    ldr w9, [x19, #EN_HURTTIME]
    cmp w9, #0
    b.gt 9f
    PART x0, 2                          ; the middle of its box
    mov x1, sp
    movi d5, #0
    movi d6, #0
    movi d7, #0
    bl dg_box
    ldr d0, [sp]
    ldr d1, [sp, #24]
    fadd d0, d0, d1
    fmov d2, #0.5
    fmul d8, d0, d2
    ldr d0, [sp, #16]
    ldr d1, [sp, #40]
    fadd d0, d0, d1
    fmul d9, d0, d2
    bl dg_enemy
    mov x22, x0
    cbz x22, 4f
    ADR x9, _ent_g
    ldr x23, [x9, #G_PLAYER]
    ldr x24, [x9, #G_VIT]
    cbz x23, 4f
    cbz x24, 4f
    mov w25, #0
1:  bl 70f
    mov x0, sp
    add x1, x22, #PV_BOX
    bl dg_meet
    cbz w0, 3f
    cmp w25, #2
    b.hs 2f
    INPHASE PM_SIT                      ; dragon_wing_knock_back: only a wing that hurts throws the player
    b.ne 3f
    ADR x9, _boss_hurt_time
    ldr x9, [x9]
    ldr x10, [x21, #LVL_TIME]
    sub x10, x10, #2
    cmp x9, x10
    b.ge 3f
    ldp q0, q1, [x23, #PL_VEL-8]        ; as it was before
    stp q0, q1, [sp]
    ldr d0, [x22, #PV_POS]
    ldr d1, [x22, #PV_POS+16]
    bl dg_push
    add x9, x23, #PL_VEL
    ldp d3, d4, [x9]
    ldr d5, [x9, #16]
    fadd d0, d3, d0
    fadd d1, d4, d1
    fadd d2, d5, d2
    stp d0, d1, [x9]
    str d2, [x9, #16]
    fmov s0, #5.0
    bl 75f
    cbnz w0, 3f
    ldp x9, x10, [sp, #8]
    ldr x11, [sp, #24]
    stp x9, x10, [x23, #PL_VEL]
    str x11, [x23, #PL_VEL+16]
    b 3f
2:  fmov s0, #10.0
    bl 75f
3:  add w25, w25, #1
    cmp w25, #4
    b.lo 1b
4:  mov w25, #0                         ; the same for everything that lives
5:  bl 70f
    mov x0, x21
    mov x1, sp
    ADR x2, dg_touch
    mov w3, #MAXTOUCH
    bl _ent_in_box
    mov w26, w0
    ADR x27, dg_touch
6:  cbz w26, 8f
    sub w26, w26, #1
    ldr x22, [x27], #8
    ldr s0, [x22, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 6b
    ldr w9, [x22, #EN_FLAGS]
    mov w10, #(EF2_ALIVE | EF2_REMOTE | EF2_REMOVED)
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
    b.ne 6b
    ldr w9, [x22, #EN_TYPE]
    DG w10, DG_ETDRAGON
    cmp w9, w10
    b.eq 6b
    fmov s10, #10.0
    cmp w25, #2
    b.hs 7f
    ldr d0, [x22, #EN_POS]
    ldr d1, [x22, #EN_POS+16]
    bl dg_push
    ldp d3, d4, [x22, #EN_VEL]
    ldr d5, [x22, #EN_VEL+16]
    fadd d0, d3, d0
    fadd d1, d4, d1
    fadd d2, d5, d2
    stp d0, d1, [x22, #EN_VEL]
    str d2, [x22, #EN_VEL+16]
    INPHASE PM_SIT
    b.ne 6b
    ldr w9, [x22, #EN_AGE]              ; not when a mob hurt it in the last two ticks
    subs w9, w9, #2
    csel w9, wzr, w9, lt
    ldr x10, [x22, #EN_AI]
    mov w11, #0
    cbz x10, 61f
    ldr w11, [x10, #AI_HURTBYAGE]
61: cmp w11, w9
    b.ge 6b
    fmov s10, #5.0
7:  mov x0, x22
    DG w1, DG_DMOB
    fmov s0, s10
    mov x2, x19
    bl _ent_hurt
    b 6b
8:  add w25, w25, #1
    cmp w25, #4
    b.lo 5b
9:  LEAVE
; the zone of touching part w25 -> [sp of the caller]
70: mov x1, sp
    adrp x9, dg_order@PAGE
    add x9, x9, dg_order@PAGEOFF
    ldrb w9, [x9, w25, uxtw]
    PART x0, 0
    add x0, x0, x9, lsl #10
    fmov d5, #1.0
    fmov d6, #1.0
    movi d7, #0
    cmp w25, #2
    b.hs dg_box
    fmov d5, #4.0
    fmov d6, #2.0
    fmov d7, #-2.0
    b dg_box
; the player loses s0
75: mov x0, x24
    DG w1, DG_DMOB
    mov x2, x19
    b _vit_hurt

; ================================================================ blocks in its way (walls.rs)
.set WL_BOX, 0          ; f64[6]
.set WL_N, 48           ; u32 blocks that go
.set WL_LIST, 64        ; i32[4] each
.set WL_CAP, 256
dg_walls:
    ENTER (WL_LIST + WL_CAP*16)
    mov w22, #0                         ; in a wall
    mov w23, #0                         ; box: head, neck, body
1:  PART x0, 0
    add x0, x0, x23, lsl #10
    mov x1, sp
    movi d5, #0
    movi d6, #0
    movi d7, #0
    bl dg_box
    str wzr, [sp, #WL_N]
    ldr d0, [sp]
    fcvtms w24, d0
2:  ldr d0, [sp, #8]
    fcvtms w25, d0
3:  ldr d0, [sp, #16]
    fcvtms w26, d0
4:  mov x0, x21
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _lvl_get
    cbz w0, 6f
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tst w9, #SF_AIR
    b.ne 6f
    ldrh w27, [x0, #ST_BLOCK]
    DG w0, DG_TCLEAR
    mov w1, w27
    bl _tag_has
    cbnz w0, 6f
    ADR x9, _ent_g
    ldr w9, [x9, #G_GRIEF]
    cbz w9, 5f
    DG w0, DG_TKEEP
    mov w1, w27
    bl _tag_has
    cbnz w0, 5f
    ldr w9, [sp, #WL_N]
    cmp w9, #WL_CAP
    b.hs 5f
    add x10, sp, #WL_LIST
    add x10, x10, w9, uxtw #4
    stp w24, w25, [x10]
    str w26, [x10, #8]
    add w9, w9, #1
    str w9, [sp, #WL_N]
    b 6f
5:  mov w22, #1
6:  add w26, w26, #1
    ldr d0, [sp, #40]
    fcvtms w9, d0
    cmp w26, w9
    b.le 4b
    add w25, w25, #1
    ldr d0, [sp, #32]
    fcvtms w9, d0
    cmp w25, w9
    b.le 3b
    add w24, w24, #1
    ldr d0, [sp, #24]
    fcvtms w9, d0
    cmp w24, w9
    b.le 2b
    ldr w28, [sp, #WL_N]
    cbz w28, 8f
    add x27, sp, #WL_LIST
7:  mov x0, x21
    ldp w1, w2, [x27]
    ldr w3, [x27, #8]
    DG w4, DG_AIRST
    mov w5, #3
    bl _blk_set
    add x27, x27, #16
    subs w28, w28, #1
    b.ne 7b
    mov w24, #0                         ; one cloud of smoke somewhere in the box
71: ldr d0, [sp, w24, uxtw #3]
    add x9, sp, #24
    ldr d1, [x9, w24, uxtw #3]
    fcvtms w25, d0
    fcvtms w1, d1
    sub w1, w1, w25
    add w1, w1, #1
    OWNRNG
    bl _lr_bound
    add w0, w0, w25
    add x9, sp, #WL_LIST
    str w0, [x9, w24, uxtw #2]
    add w24, w24, #1
    cmp w24, #3
    b.lo 71b
    mov x0, x21
    mov w1, #2008
    ldp w2, w3, [sp, #WL_LIST]
    ldr w4, [sp, #WL_LIST+8]
    mov w5, #0
    bl _lvl_event
8:  add w23, w23, #1
    cmp w23, #3
    b.lo 1b
    str w22, [x20, #DR_INWALL]
    LEAVE

; ================================================================ what only a client does
; dg_voice(w0 sound, s0 volume): at its feet with a pitch of 0.8 to 1.1, unless it is silent
dg_voice:
    ldr w9, [x19, #E_PF]
    tbnz w9, #15, 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    str s0, [sp, #20]
    add x0, x20, #DR_CRNG
    bl _lr_float
    FCONST s1, 0.3
    fmul s0, s0, s1
    FCONST s1, 0.8
    fadd s4, s1, s0
    ldr s3, [sp, #20]
    ldr w1, [sp, #16]
    mov x0, x21
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _lvl_sound
    ldp x29, x30, [sp], #32
9:  ret

; dg_growls(): the growl of a dragon that does not sit
dg_growls:
    INPHASE PM_SIT
    b.ne 9f
    ldr w9, [x19, #E_PF]
    tbnz w9, #15, 9f
    ldr w9, [x20, #DR_GROWL]
    subs w9, w9, #1
    str w9, [x20, #DR_GROWL]
    b.lt 1f
9:  ret
1:  SUB
    add x0, x20, #DR_CRNG
    mov w1, #200
    bl _lr_bound
    add w0, w0, #200
    str w0, [x20, #DR_GROWL]
    DG w0, DG_SGROWL
    fmov s0, #2.5
    bl dg_voice
    RETSUB

; dg_beat(x20 DR*) -> w0 1: its wings beat, cos(flap) came up through -0.3. EnderDragon.isFlapping
dg_beat:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    LITS s1, 0x40c90fdb                 ; TAU
    ldr s0, [x20, #DR_OFLAP]
    fmul s0, s0, s1
    fcvt d0, s0
    bl _jm_cos
    str s0, [sp, #16]
    LITS s1, 0x40c90fdb
    ldr s0, [x20, #DR_FLAP]
    fmul s0, s0, s1
    fcvt d0, s0
    bl _jm_cos
    ldr s1, [sp, #16]
    FCONST s2, -0.3
    mov w0, #0
    fcmp s1, s2
    b.gt 9f
    fcmp s0, s2
    b.lt 9f
    mov w0, #1
9:  ldp x29, x30, [sp], #32
    ret
; dg_flaps(): what is heard of a beat. onFlap
dg_flaps:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    bl dg_beat
    cbz w0, 9f
    DG w0, DG_SFLAP
    fmov s0, #5.0
    bl dg_voice
9:  ldp x29, x30, [sp], #32
    ret

; dg_client(): the breath of a landing and of a flaming dragon, the roar of an attacking one.
; remote_dragon_phase_tick, breath_puffs. d8-d10 speed of a puff, d11-d13 the head's middle
dg_client:
    ldr w9, [x20, #DR_PHASE]
    cmp w9, #P_ATTACKING
    b.eq 3f
    cmp w9, #P_LANDING
    b.eq 1f
    cmp w9, #P_FLAMING
    b.ne 2f
    ldr w9, [x20, #DR_COUNT]
    tbnz w9, #0, 2f
    cmp w9, #10
    b.lt 1f
2:  ret
3:  DG w0, DG_SGROWL
    fmov s0, #2.5
    b dg_voice
1:  ENTER 32
    mov x0, sp
    bl dg_look
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    bl dg_norm
    fneg d8, d0
    fneg d9, d1
    fneg d10, d2
    FCONST s3, 0.08
    fcvt d3, s3
    fmul d8, d8, d3
    fmul d10, d10, d3
    PART x9, 0
    ldp d11, d12, [x9, #EN_POS]
    ldr d13, [x9, #EN_POS+16]
    fmov d0, #0.5
    fadd d12, d12, d0
    mov w24, #1                         ; puffs of one start
    FCONST s3, 0.6
    ldr w9, [x20, #DR_PHASE]
    cmp w9, #P_FLAMING
    b.ne 4f
    fcvt d3, s3
    fmul d9, d9, d3
    mov w24, #6
    b 5f
4:  FCONST s3, 0.3
    fcvt d3, s3
    fmul d9, d9, d3
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    fadd d8, d8, d0
    fadd d9, d9, d1
    fadd d10, d10, d2
5:  mov w22, #8
6:  bl 9f
    fadd d0, d11, d0
    str d0, [sp]
    bl 9f
    fadd d0, d12, d0
    str d0, [sp, #8]
    bl 9f
    fadd d0, d13, d0
    str d0, [sp, #16]
    mov w23, #0
7:  scvtf d6, w23
    fmov d7, #1.0
    cmp w24, #1
    fcsel d6, d7, d6, eq
    fmul d3, d8, d6
    fmov d4, d9
    fmul d5, d10, d6
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    DG w0, DG_PBREATH
    tbnz w0, #31, 8f
    mov x1, #0
    bl _pt_add
8:  add w23, w23, #1
    cmp w23, w24
    b.lo 7b
    subs w22, w22, #1
    b.ne 6b
    LEAVE
9:  SUB
    add x0, x20, #DR_CRNG
    bl _lr_gauss
    fmov d1, #0.5
    fmul d0, d0, d1
    RETSUB

; _drg_puffs(EN *cloud of its breath): one tick of what a client sees of it: about one puff per square block of the disc,
; or two near the middle now and then while it waits. game/network/remote_projectiles.rs cloud_client_tick
.set PC_WAIT, EN_DATA0+4
FN _drg_puffs
    ENTER
    mov x19, x0
    DG w20, DG_PBREATH
    tbnz w20, #31, 9f
    ADR x21, dg_prng
    ldr w9, [x19, #EN_AGE]
    ldr w10, [x19, #PC_WAIT]
    cmp w9, w10
    cset w22, lt                        ; it waits
    cbz w22, 1f
    mov x0, x21
    mov w1, #2
    bl _lr_bound
    cbnz w0, 9f
    mov w23, #2
    FCONST s8, 0.2
    b 2f
1:  ldr s8, [x19, #PC_RADIUS]
    movi d0, #0
    fmaxnm s8, s8, s0
    mov w9, #32
    scvtf s0, w9
    fminnm s8, s8, s0
    LITS s0, 0x40490fdb                 ; PI
    fmul s0, s0, s8
    fmul s0, s0, s8
    fcvtps w23, s0
2:  cbz w23, 9f
3:  mov x0, x21
    bl _lr_float
    LITS s1, 0x40c90fdb                 ; TAU
    fmul s9, s0, s1
    mov x0, x21
    bl _lr_float
    fsqrt s0, s0
    fmul s10, s0, s8
    fmov s0, s9
    bl _sinf
    fmul s0, s0, s10
    ldr d1, [x19, #EN_POS+16]
    fcvt d0, s0
    fadd d13, d1, d0
    fmov s0, s9
    bl _cosf
    fmul s0, s0, s10
    ldr d1, [x19, #EN_POS]
    fcvt d0, s0
    fadd d12, d1, d0
    movi d14, #0
    movi d15, #0
    movi d11, #0
    cbnz w22, 4f
    mov x0, x21
    bl _lr_double
    fmov d1, #0.5
    fsub d14, d1, d0
    DCONST d1, 0.15
    fmul d14, d14, d1
    mov x0, x21
    bl _lr_double
    fmov d1, #0.5
    fsub d15, d1, d0
    DCONST d1, 0.15
    fmul d15, d15, d1
    FCONST s0, 0.01
    fcvt d11, s0
4:  mov w0, w20
    mov x1, #0
    mov w2, #2                          ; however far it is
    fmov d0, d12
    ldr d1, [x19, #EN_POS+8]
    fmov d2, d13
    fmov d3, d14
    fmov d4, d11
    fmov d5, d15
    bl _pt_add_with
    subs w23, w23, #1
    b.ne 3b
9:  LEAVE

; ================================================================ one tick (dragon.rs tick_dragon)
; dg_tick(EN*): the type's tick
dg_tick:
    ENTER 32
    mov x19, x0
    bl _drg_of
    cbz x0, 99f
    mov x20, x0
    ldr x21, [x19, #EN_LEVEL]
    mov x0, x19
    bl _ent_prev
    bl dg_beat                          ; Entity.processFlappingMovement: the beat of the last tick, from where it is now
    cbz w0, 11f
    mov x0, x21
    mov w1, #GE_flap
    mov x2, x19
    mov x3, #0
    mov w4, #-1
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _ge_post
11: ldr w9, [x20, #DR_FLAP]
    str w9, [x20, #DR_OFLAP]
    ldr w9, [x20, #DR_TICKS]
    add w9, w9, #1
    str w9, [x20, #DR_TICKS]
    ldp w9, w10, [x19, #EN_HURTTIME]    ; and EN_INVUL
    subs w9, w9, #1
    csel w9, wzr, w9, lt
    subs w10, w10, #1
    csel w10, wzr, w10, lt
    stp w9, w10, [x19, #EN_HURTTIME]
    PART x9, 0
    mov w10, #NPARTS
1:  ldp x11, x12, [x9, #EN_POS]
    ldr x13, [x9, #EN_POS+16]
    stp x11, x12, [x9, #EN_PREV]
    str x13, [x9, #EN_PREV+16]
    add x9, x9, #E_STRIDE
    subs w10, w10, #1
    b.ne 1b
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    b.gt 2f
    bl dg_dying
    b 99f
2:  OWNRNG                              ; Mob.baseTick: the ambient sound
    mov w1, #1000
    bl _lr_bound
    ldr w9, [x20, #DR_AMB]
    add w10, w9, #1
    str w10, [x20, #DR_AMB]
    cmp w0, w9
    b.ge 3f
    mov w9, #-80
    str w9, [x20, #DR_AMB]
    OWNRNG
    bl _lr_float
    fmov s8, s0
    OWNRNG
    bl _lr_float
    fsub s0, s8, s0
    FCONST s1, 0.2
    fmul s0, s0, s1
    fmov s1, #1.0
    fadd s4, s0, s1
    ldr w9, [x19, #E_PF]
    tbnz w9, #15, 3f
    DG w1, DG_SAMB
    mov x0, x21
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fmov s3, #5.0
    bl _lvl_sound
3:  ldr d0, [x19, #EN_VEL]              ; the wings
    ldr d1, [x19, #EN_VEL+16]
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fsqrt d0, d0
    fcvt s0, d0
    fmov s1, #10.0
    fmul s0, s0, s1
    fmov s1, #1.0
    fadd s0, s0, s1
    FCONST s1, 0.2
    fdiv s8, s1, s0
    fmov d0, #2.0
    ldr d1, [x19, #EN_VEL+8]
    bl _pow
    fcvt s0, d0
    fmul s8, s8, s0
    fmov s0, #0.5
    fmul s0, s8, s0
    ldr w9, [x20, #DR_INWALL]
    cmp w9, #0
    fcsel s8, s0, s8, ne
    FCONST s0, 0.1
    INPHASE PM_SIT
    fcsel s8, s0, s8, ne
    ldr s0, [x20, #DR_FLAP]
    fadd s0, s0, s8
    str s0, [x20, #DR_FLAP]
    bl dg_flaps
    bl dg_growls
    bl dg_near_ok                       ; checkCrystals
    cbz x0, 4f
    ldr w9, [x20, #DR_TICKS]
    mov w10, #10
    sdiv w11, w9, w10
    msub w9, w11, w10, w9
    cbnz w9, 4f
    ldp s0, s1, [x19, #EN_HEALTH]
    fcmp s0, s1
    b.ge 4f
    fmov s2, #1.0
    fadd s0, s0, s2
    fminnm s0, s0, s1
    str s0, [x19, #EN_HEALTH]
4:  OWNRNG
    mov w1, #10
    bl _lr_bound
    cbnz w0, 5f
    bl dg_seek
    str w0, [x20, #DR_NEAR]
5:  ldr s0, [x19, #EN_YAW]
    bl dg_wrap
    str s0, [x19, #EN_YAW]
    ldr w9, [x19, #E_PF]
    tst w9, #PF_NOAI
    b.eq 6f
    fmov s0, #0.5
    str s0, [x20, #DR_FLAP]
    bl dg_body
    b 98f
6:  ldr w9, [x20, #DR_HEAD]             ; DragonFlightHistory.record
    add w9, w9, #1
    and w9, w9, #63
    str w9, [x20, #DR_HEAD]
    add x10, x20, #DR_HIST
    add x10, x10, w9, uxtw #4
    ldr d0, [x19, #EN_POS+8]
    ldr s1, [x19, #EN_YAW]
    str d0, [x10]
    str s1, [x10, #8]
    bl dg_tick_phase
    bl dg_client
    bl dg_steer
    bl dg_place
    bl dg_contacts
    ldr w9, [x19, #EN_FLAGS]            ; Thorns may have ended it
    tst w9, #EF2_REMOVED
    b.ne 99f
    bl dg_walls
98: bl dg_model
99: LEAVE

; dg_model(): what the model asks for
dg_model:
    SUB
    mov w11, #0
    INPHASE PM_SIT
    cinc w11, w11, ne
    INPHASE ((1 << P_LANDING) | (1 << P_TAKEOFF))
    mov w12, #2
    csel w11, w12, w11, ne
    str w11, [x19, #M_POSE]
    ldp w9, w10, [x20, #DR_FLAP]
    str w9, [x19, #M_FLAP]
    str w10, [x19, #M_FLAP+4]
    cbz w11, 1f
    mov x0, x21
    mov w1, #0
    mov w2, #0
    bl _drg_noleaves
    scvtf d1, w0
    fmov d0, #0.5
    fmov d2, #0.5
    bl dg_dist2
    fsqrt d0, d0
    fcvt s0, d0
    str s0, [x19, #M_DIST]
1:  RETSUB

; dg_steer(): from the phase's target to the next position
; d8, d9, d10 the way to it, d11-d13 where it looks, d14 the squared distance, s15 the dot
dg_steer:
    ldr w9, [x20, #DR_TSET]
    cbnz w9, 1f
    ret
1:  ENTER 32
    ldp d0, d1, [x20, #DR_TARGET]
    ldr d2, [x20, #DR_TARGET+16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d8, d0, d3
    fsub d9, d1, d4
    fsub d10, d2, d5
    fmul d0, d8, d8
    fmul d1, d9, d9
    fmul d2, d10, d10
    fadd d14, d0, d1
    fadd d14, d14, d2
    fadd d0, d0, d2
    fsqrt d0, d0                        ; along the ground
    ldr w9, [x20, #DR_PHASE]            ; fly_speed
    fmov s1, #1.0
    cmp w9, #P_HOVER
    b.eq 2f
    fmov s1, #1.5
    cmp w9, #P_LANDING
    b.eq 2f
    fmov s1, #3.0
    cmp w9, #P_CHARGING
    ccmp w9, #P_DYING, #4, ne
    b.eq 2f
    FCONST s1, 0.6
2:  fcvt d1, s1
    fmov d2, d9
    fcmp d0, #0.0
    b.le 3f
    fdiv d2, d9, d0
    fneg d3, d1
    fmaxnm d2, d2, d3
    fminnm d2, d2, d1
3:  DCONST d1, 0.01
    fmul d2, d2, d1
    ldr d1, [x19, #EN_VEL+8]
    fadd d1, d1, d2
    str d1, [x19, #EN_VEL+8]
    ldr s0, [x19, #EN_YAW]
    bl dg_wrap
    str s0, [x19, #EN_YAW]
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl dg_norm
    stp d0, d1, [sp]
    str d2, [sp, #16]
    ldr s0, [x19, #EN_YAW]
    bl dg_scdeg
    fneg s1, s1
    fcvt d0, s0
    fcvt d2, s1
    ldr d1, [x19, #EN_VEL+8]
    bl dg_norm
    fmov d11, d0
    fmov d12, d1
    fmov d13, d2
    ldp d3, d4, [sp]
    ldr d5, [sp, #16]
    fmul d0, d0, d3
    fmul d1, d1, d4
    fmul d2, d2, d5
    fadd d0, d0, d1
    fadd d0, d0, d2
    fcvt s0, d0
    fmov s1, #0.5
    fadd s0, s0, s1
    fmov s1, #1.5
    fdiv s0, s0, s1
    movi d1, #0
    fmaxnm s15, s0, s1
    FCONST s0, 1.0e-5
    fcvt d0, s0
    fabs d1, d8
    fabs d2, d10
    fcmp d1, d0
    b.gt 4f
    fcmp d2, d0
    b.le 6f
4:  fmov d0, d8                         ; turn
    fmov d1, d10
    bl _proj_atan2
    fcvt s0, d0
    LITS s1, F_DEG
    fmul s0, s0, s1
    mov w9, #180
    scvtf s1, w9
    fsub s0, s1, s0
    ldr s1, [x19, #EN_YAW]
    fsub s0, s0, s1
    bl dg_wrap
    mov w9, #50
    scvtf s1, w9
    fneg s2, s1
    fmaxnm s0, s0, s2
    fminnm s0, s0, s1
    ldr d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d1, d1, d2
    fsqrt d1, d1
    fcvt s1, d1
    fmov s2, #1.0
    fadd s1, s1, s2                     ; rot
    mov w9, #40
    scvtf s2, w9
    fminnm s2, s1, s2
    ldr w9, [x20, #DR_PHASE]
    cmp w9, #P_LANDING
    b.eq 5f
    FCONST s3, 0.7
    fdiv s2, s3, s2
5:  fdiv s2, s2, s1
    fmul s0, s0, s2
    ldr s3, [x20, #DR_YACC]
    FCONST s4, 0.8
    fmul s3, s3, s4
    fadd s3, s3, s0
    str s3, [x20, #DR_YACC]
    FCONST s4, 0.1
    fmul s3, s3, s4
    ldr s0, [x19, #EN_YAW]
    fadd s0, s0, s3
    str s0, [x19, #EN_YAW]
6:  fmov d0, #1.0
    fadd d1, d14, d0
    fmov d2, #2.0
    fdiv d1, d2, d1
    fcvt s1, d1                         ; span
    fmov s0, #1.0
    fmul s2, s15, s1
    fsub s0, s0, s1
    fadd s0, s2, s0
    FCONST s1, 0.06
    fmul s8, s1, s0                     ; speed
    ldr s0, [x19, #EN_YAW]
    bl dg_scdeg
    fcvt d2, s8
    fcvt d0, s0
    fcvt d1, s1
    fmul d0, d2, d0
    fneg d2, d2
    fmul d1, d2, d1
    ldp d3, d4, [x19, #EN_VEL]
    ldr d5, [x19, #EN_VEL+16]
    fadd d8, d3, d0
    fmov d9, d4
    fadd d10, d5, d1
    DCONST d0, 0.800000011920929
    fmov d1, #1.0
    ldr w9, [x20, #DR_INWALL]
    cmp w9, #0
    fcsel d0, d0, d1, ne
    fmul d1, d8, d0
    fmul d2, d9, d0
    fmul d3, d10, d0
    ldp d4, d5, [x19, #EN_POS]
    ldr d6, [x19, #EN_POS+16]
    fadd d4, d4, d1
    fadd d5, d5, d2
    fadd d6, d6, d3
    stp d4, d5, [x19, #EN_POS]
    str d6, [x19, #EN_POS+16]
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl dg_norm
    fmul d0, d0, d11
    fmul d1, d1, d12
    fmul d2, d2, d13
    fadd d0, d0, d1
    fadd d0, d0, d2
    fmov d1, #1.0
    fadd d0, d0, d1
    DCONST d1, 0.15
    fmul d0, d1, d0
    fmov d1, #0.5
    fmul d0, d0, d1
    DCONST d1, 0.8
    fadd d0, d1, d0
    fmul d8, d8, d0
    fmul d10, d10, d0
    DCONST d0, 0.9100000262260437
    fmul d9, d9, d0
    stp d8, d9, [x19, #EN_VEL]
    str d10, [x19, #EN_VEL+16]
    LEAVE

; ================================================================ death (death.rs)
; dg_xp(s0 part of its experience): orbs, unless mobs drop nothing
dg_xp:
    ADR x9, _ent_g
    ldr w9, [x9, #G_LUTRULE]
    cbz w9, 1f
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str s0, [sp, #16]
    mov x0, x19
    bl _ef_first                        ; 12000 for the first one of a fight
    cmp w0, #0
    mov w9, #12000
    mov w10, #500
    csel w9, w9, w10, ne
    scvtf s1, w9
    ldr s0, [sp, #16]
    fmul s0, s1, s0
    fcvtzu w1, s0
    mov x0, x21
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _xp_spawn
    ldp x29, x30, [sp], #32
    ret

; dg_dying(): tick_dragon_death: it rises for 200 ticks
dg_dying:
    ENTER
    ldr w22, [x19, #EN_DEATHTIME]
    add w22, w22, #1
    str w22, [x19, #EN_DEATHTIME]
    sub w9, w22, #180
    cmp w9, #20
    b.hi 1f
    DG w0, DG_PEMIT
    OWNRNG
    mov x1, x0
    DG w0, DG_PEMIT
    bl dg_puff
1:  cmp w22, #150
    b.le 2f
    mov w9, #5
    sdiv w10, w22, w9
    msub w10, w10, w9, w22
    cbnz w10, 2f
    FCONST s0, 0.08
    bl dg_xp
2:  cmp w22, #1
    b.ne 3f
    ldr w9, [x19, #E_PF]
    tbnz w9, #15, 3f
    mov x0, x21
    mov w1, #1028
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w2, d0
    fcvtms w3, d1
    fcvtms w4, d2
    mov w5, #0
    bl _lvl_event
3:  bl dg_growls
    DG w0, DG_PEXPL
    add x1, x20, #DR_CRNG
    bl dg_puff
    FCONST s8, 0.1
    fcvt d8, s8
    ldr d0, [x19, #EN_POS+8]
    fadd d0, d0, d8
    str d0, [x19, #EN_POS+8]
    PART x9, 0
    mov w10, #NPARTS
4:  ldr d0, [x9, #EN_POS+8]
    fadd d0, d0, d8
    str d0, [x9, #EN_POS+8]
    add x9, x9, #E_STRIDE
    subs w10, w10, #1
    b.ne 4b
    bl dg_model
    cmp w22, #200
    b.lt 9f
    FCONST s0, 0.2
    bl dg_xp
    mov x0, x19
    bl _drg_end
9:  LEAVE

; _drg_end(EN*): it is gone, and with it the fight if it was the fight's: remove_resident_dragon, dragon_killed
FN _drg_end
    ENTER
    mov x19, x0
    ldr x21, [x19, #EN_LEVEL]
    bl dg_own
    mov w22, w0
    mov x0, x19
    bl _ent_remove
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    cset w23, gt
    cbz w23, 1f
    bl dg_heard                         ; /kill: before the fight hears of it
1:  tbnz w22, #31, 2f
    mov x0, x21
    bl _ef_killed
2:  cbnz w23, 9f
    bl dg_heard
9:  LEAVE
; dg_heard(x19 EN*): sensors hear its death and a catalyst near it blooms, without experience: dragon_died_event
dg_heard:
    stp x29, x30, [sp, #-16]!
    mov x0, x19
    bl _sculk_mob_died
    cbz w0, 1f
    mov x0, x19
    mov w1, #0
    bl _sculk_xp
1:  ldp x29, x30, [sp], #16
    ret

; ================================================================ damage (dragon.rs hurt_from_with, hurt_dragon_part_at)
; dg_hurt(EN* the dragon or one of its parts, w1 damage type, s0 amount, x2 attacker 0, 1 the player, or EN*) -> w0 1 when
; the hit landed, so that an arrow is spent. The dragon itself takes a hit like its body
dg_hurt:
    ENTER
    mov w22, w1
    mov x23, x2
    fmov s8, s0
    ldr w24, [x0, #X_PART]
    ldr x9, [x0, #X_DR]
    cbz w24, 1f
    ldr x0, [x9, #DR_EN]
1:  mov x19, x0
    subs w24, w24, #1
    mov w9, #2
    csel w24, w9, w24, lt               ; part number
    bl _drg_of
    cbz x0, 8f
    mov x20, x0
    ldr x21, [x19, #EN_LEVEL]
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 8f
    DG w9, DG_DKILL                     ; /kill: save_lending.rs kill_dragon
    cmp w22, w9
    ccmp x23, #0, #0, eq
    b.ne 2f
    mov x0, x19
    bl _drg_end
    b 7f
2:  mov w25, #0                         ; DB_*
    cmp w22, #256
    b.hs 21f
    ADR x9, _ent_g
    ldr x9, [x9, #G_DMG]
    ldr w25, [x9, w22, uxtw #2]
21: tst w25, #DB_FIRE                   ; its parts cannot burn
    b.ne 8f
    ldr w9, [x20, #DR_PHASE]
    cmp w9, #P_DYING
    b.eq 8f
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 8f
    INPHASE PM_PERCH                    ; AbstractDragonSittingPhase.onHurt
    b.eq 3f
    DG w0, DG_TSHRUG
    mov w1, w22
    bl _tag_has
    cbz w0, 3f
    cmp x23, #1
    b.ls 8f
    ldr w9, [x23, #EN_FIRE]             ; what hit it burns for a second
    mov w10, #20
    cmp w9, w10
    csel w9, w9, w10, gt
    str w9, [x23, #EN_FIRE]
    b 8f
3:  cmp w24, #1                         ; head and neck take all of it
    b.ls 31f
    fmov s0, #0.25
    fmul s0, s8, s0
    fmov s1, #1.0
    fminnm s1, s8, s1
    fadd s8, s0, s1
31: FCONST s0, 0.01
    fcmp s8, s0
    b.mi 8f
    mov w26, #0                         ; 1 = the player is behind it
    cbz x23, 33f
    cmp x23, #1
    b.eq 32f
    ldr w9, [x23, #EN_OWNER]
    MOV32 w10, PLAYER_ID
    cmp w9, w10
    b.ne 33f
32: mov w26, #1
    b 34f
33: DG w0, DG_TALWAYS                   ; only players and explosions take health from it
    mov w1, w22
    bl _tag_has
    cbz w0, 7f
34: ldr w9, [x19, #E_PF]
    tst w9, #PF_INVULN
    b.eq 4f
    tst w25, #DB_NOINVUL
    b.ne 4f
    cbz w26, 8f                         ; a creative player may
    ADR x9, _ai_player
    ldr w9, [x9, #PV_FLAGS]
    tst w9, #TIF_CREATIVE
    b.eq 8f
4:  movi d0, #0
    fmaxnm s8, s8, s0
    MOV32 w9, 0x7f7fffff
    fmov s0, w9
    fminnm s8, s8, s0
    fmov s9, s8                         ; what it takes
    mov w27, #1                         ; a full hit
    ldr w9, [x19, #EN_INVUL]
    cmp w9, #10
    b.le 41f
    ldr s0, [x19, #EN_LASTHURT]
    fcmp s8, s0
    b.le 7f
    fsub s9, s8, s0
    mov w27, #0
41: ldr s10, [x19, #EN_HEALTH]          ; before
    fsub s11, s10, s9
    str s8, [x19, #EN_LASTHURT]
    str w22, [x19, #E_LASTDMG]
    cbz w27, 42f
    mov w9, #10
    mov w10, #20
    stp w9, w10, [x19, #EN_HURTTIME]    ; and EN_INVUL
42: movi d0, #0
    fmaxnm s11, s11, s0                 ; setHealth
    str s11, [x19, #EN_HEALTH]
    cbz w26, 43f
    ldr w9, [x20, #DR_TICKS]
    add w9, w9, #1
    str w9, [x20, #DR_HITBY]
43: cbz w27, 5f                         ; dealDefaultKnockback: a blow of the player
    cmp x23, #1
    b.ne 5f
    DG w9, DG_DPLAYER
    DG w10, DG_DMACE
    DG w11, DG_DTHORNS
    cmp w22, w9
    ccmp w22, w10, #4, ne
    ccmp w22, w11, #4, ne
    b.ne 5f
    INPHASE PM_SIT
    b.ne 5f
    bl dg_knock
5:  mov w28, #-1                        ; the phase this asks for
    INPHASE PM_SIT
    cset w24, ne                        ; it sits
    b.eq 51f
    fsub s0, s10, s11
    ldr s1, [x20, #DR_SITDMG]
    fadd s0, s1, s0
    mov w9, #50                         ; a quarter of its health
    scvtf s1, w9
    fcmp s0, s1
    b.le 52f
    movi d0, #0
    mov w28, #P_TAKEOFF
52: str s0, [x20, #DR_SITDMG]
51: fcmp s11, #0.0
    b.gt 6f
    bl dg_credit
    cbnz w24, 53f                       ; handleKillingBlow
    fmov s0, #1.0
    str s0, [x19, #EN_HEALTH]
    mov w28, #P_DYING
    b 6f
53: ldr w9, [x19, #EN_FLAGS]
    and w9, w9, #~EF2_ALIVE
    str w9, [x19, #EN_FLAGS]
6:  tbnz w28, #31, 61f
    mov w0, w28
    bl dg_phase
61: cbz w27, 7f                         ; Mob.playHurtSound
    mov w9, #-80
    str w9, [x20, #DR_AMB]
    DG w0, DG_SHURT
    fmov s0, #5.0
    bl dg_voice
    DG w9, DG_DTHORNS
    cmp w22, w9
    b.ne 7f
    DG w1, DG_STHORNS
    mov x0, x21
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fmov s3, #1.0
    fmov s4, #1.0
    bl _lvl_sound
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; dg_knock(): LivingEntity.knockback 0.4 away from the player, along the ground only
dg_knock:
    ENTER
    ADR x9, _ai_player
    ldr d8, [x9, #PV_POS]
    ldr d9, [x9, #PV_POS+16]
    ldr d0, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS+16]
    fsub d8, d8, d0
    fsub d9, d9, d1
1:  fmul d0, d8, d8
    fmul d1, d9, d9
    fadd d0, d0, d1
    FCONST s1, 1.0e-5
    fcvt d1, s1
    fcmp d0, d1
    b.pl 2f
    bl 3f
    fmov d8, d0
    bl 3f
    fmov d9, d0
    b 1b
2:  fsqrt d0, d0
    FCONST s1, 0.4
    fcvt d1, s1
    fdiv d8, d8, d0
    fmul d8, d8, d1
    fdiv d9, d9, d0
    fmul d9, d9, d1
    fmov d2, #0.5
    ldr d0, [x19, #EN_VEL]
    ldr d1, [x19, #EN_VEL+16]
    fmul d0, d0, d2
    fmul d1, d1, d2
    fsub d0, d0, d8
    fsub d1, d1, d9
    str d0, [x19, #EN_VEL]
    str d1, [x19, #EN_VEL+16]
    LEAVE
3:  SUB
    OWNRNG
    bl _lr_double
    fmov d10, d0
    OWNRNG
    bl _lr_double
    fsub d0, d10, d0
    DCONST d1, 0.01
    fmul d0, d0, d1
    RETSUB

; dg_credit(): credit_dragon_kill: the kill is the player's when it hurt the dragon in the last 100 ticks. Statistics,
; scores and advancements hang on the hook every mob's death runs; its loot and experience are switched off meanwhile
dg_credit:
    ldr w9, [x20, #DR_HITBY]
    cbz w9, 9f
    ldr w10, [x20, #DR_TICKS]
    sub w9, w9, #1
    sub w9, w10, w9
    cmp w9, #100
    b.gt 9f
    ADR x9, _ent_g
    ldr x10, [x9, #G_DEATHHOOK]
    cbz x10, 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr w11, [x9, #G_LUTRULE]
    str w11, [sp, #16]
    mov w11, #1
    str w11, [x9, #G_LUTRULE]
    mov x0, x19
    mov w1, w22
    mov x2, #1
    blr x10
    ADR x9, _ent_g
    ldr w11, [sp, #16]
    str w11, [x9, #G_LUTRULE]
    ldp x29, x30, [sp], #32
9:  ret

; ================================================================ finding the parts
; _drg_in_box(LVL*, const f64 box[6], EN **out, w3 cap, w4 1 = without the dragon itself) -> w0 count: _ent_in_box, and
; behind it the parts of our dragons that meet the box. A part is a record like an entity's, so that whoever looks for
; something to hit needs to know nothing about it; _ent_hurt takes it too. Level.getEntities with getSubEntities
FN _drg_in_box
    ENTER 48
    mov x21, x0
    mov x22, x1
    mov x23, x2
    mov w24, w3
    mov w25, w4
    bl _ent_in_box
    ADR x20, dg_list
    ldr x20, [x20]
    cbz x20, 9f
    cbz w25, 2f
    mov w9, #0                          ; the box of the whole dragon is mostly air
    mov w10, #0
    DG w13, DG_ETDRAGON
1:  cmp w9, w0
    b.hs 12f
    ldr x11, [x23, w9, uxtw #3]
    add w9, w9, #1
    ldr w12, [x11, #EN_TYPE]
    cmp w12, w13
    b.ne 11f
    ldr w12, [x11, #EN_FLAGS]           ; a server's dragon has no parts here
    tst w12, #EF2_REMOTE
    b.ne 11f
    ldr x12, [x11, #X_DR]
    cbnz x12, 1b
11: str x11, [x23, w10, uxtw #3]
    add w10, w10, #1
    b 1b
12: mov w0, w10
2:  mov w26, w0
3:  ldr x19, [x20, #DR_EN]
    ldr w9, [x19, #EN_ID]
    ldr w10, [x20, #DR_EID]
    ldr x11, [x19, #EN_LEVEL]
    cmp w9, w10
    ccmp x11, x21, #0, eq
    b.ne 6f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 6f
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 6f
    ldr w9, [x20, #DR_TICKS]            ; its first tick puts them in place
    cbz w9, 6f
    PART x27, 0
    mov w28, #NPARTS
4:  mov x0, x27
    mov x1, sp
    movi d5, #0
    movi d6, #0
    movi d7, #0
    bl dg_box
    mov x0, sp
    mov x1, x22
    bl dg_meet
    cbz w0, 5f
    cmp w26, w24
    b.hs 5f
    str x27, [x23, w26, uxtw #3]
    add w26, w26, #1
5:  add x27, x27, #E_STRIDE
    subs w28, w28, #1
    b.ne 4b
6:  ldr x20, [x20]
    cbnz x20, 3b
    mov w0, w26
9:  LEAVE

; _drg_is_part(EN*) -> w0 1 for a part of a dragon: no living thing of its own. Clobbers x16, x17 only. Leaf
FN _drg_is_part
    DG w17, DG_ETDRAGON
    ldr w16, [x0, #EN_TYPE]
    cmp w16, w17
    ldr w16, [x0, #EN_FLAGS]
    mov w17, #EF2_REMOTE
    and w16, w16, w17
    ccmp w16, #0, #0, eq
    ldr w16, [x0, #X_PART]
    ccmp w16, #0, #4, eq
    cset w0, ne
    ret

; _drg_whole(EN*) -> EN*: the dragon of a part, anything else as it is. Clobbers x16, x17 only. Leaf
FN _drg_whole
    ldr w16, [x0, #EN_TYPE]
    adrp x17, dg@PAGE
    add x17, x17, dg@PAGEOFF
    ldr w17, [x17, #DG_ETDRAGON]
    cmp w16, w17
    b.ne 1f
    ldr w16, [x0, #X_PART]
    cbz w16, 1f
    ldr x16, [x0, #X_DR]
    ldr x0, [x16, #DR_EN]
1:  ret

; ================================================================ crystals (dragon.rs, crystal.rs)
; dg_near_ok() -> x0 EN* of the crystal that heals it, or 0 when it is gone
dg_near_ok:
    ldr w0, [x20, #DR_NEAR]
    cbz w0, 1f
    SUB
    bl _ent_by_id
    cbz x0, 2f
    ldr w9, [x0, #C_GONE]
    cbz w9, 3f
    mov x0, #0
2:  str wzr, [x20, #DR_NEAR]
3:  RETSUB
1:  mov x0, #0
    ret

; dg_seek() -> w0 EN_ID of the nearest crystal whose box meets the dragon's grown by 32, or 0: nearest_crystal_to
dg_seek:
    ENTER 48
    mov w9, #40
    scvtf d3, w9
    mov w9, #32
    scvtf d4, w9
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fsub d5, d0, d3
    fsub d6, d1, d4
    stp d5, d6, [sp]
    fsub d5, d2, d3
    fadd d6, d0, d3
    stp d5, d6, [sp, #16]
    fadd d5, d1, d3
    fadd d6, d2, d3
    stp d5, d6, [sp, #32]
    mov x0, x21
    mov x1, sp
    ADR x2, dg_near
    mov w3, #MAXNEAR
    bl _ent_in_box
    mov w22, w0
    ADR x23, dg_near
    mov w24, #0
    DG w25, DG_ETCRYSTAL
1:  cbz w22, 9f
    sub w22, w22, #1
    ldr x26, [x23], #8
    ldr w9, [x26, #EN_TYPE]
    cmp w9, w25
    b.ne 1b
    ldr w9, [x26, #C_GONE]
    cbnz w9, 1b
    ldp d0, d1, [x26, #EN_POS]
    ldr d2, [x26, #EN_POS+16]
    bl dg_dist2
    cbz w24, 2f
    fcmp d0, d8
    b.pl 1b
2:  fmov d8, d0
    ldr w24, [x26, #EN_ID]
    b 1b
9:  mov w0, w24
    LEAVE

; dg_crystal_tick(EN*): it turns, and burns in the End. tick_crystals
dg_crystal_tick:
    ENTER
    mov x19, x0
    ldr w9, [x19, #EN_AGE]
    cbnz w9, 1f
    OWNRNG
    MOV32 w1, 100000
    bl _lr_bound
    str w0, [x19, #EN_AGE]
1:  mov x0, x19
    bl _ent_prev
    str wzr, [x19, #EN_FIRE]
    ldr x21, [x19, #EN_LEVEL]
    mov x0, x21
    bl _ef_here
    cbz w0, 9f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w22, d0
    fcvtms w23, d1
    fcvtms w24, d2
    mov x0, x21
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl _lvl_get
    bl _st_rec
    ldr w9, [x0, #ST_FLAGS]
    tst w9, #SF_AIR
    b.eq 9f
    mov x0, x21
    mov w1, w22
    mov w2, w23
    mov w3, w24
    DG w4, DG_FIREST
    mov w5, #3
    bl _blk_set
9:  LEAVE

; dg_crystal_hurt(EN*, w1 damage type, s0, x2 attacker) -> w0 1: destroy_crystal: any hit ends it with a blast of 6, a
; blast without one of its own
dg_crystal_hurt:
    ENTER 32
    mov x19, x0
    mov w22, w1
    mov x23, x2
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 8f
    ldr w9, [x19, #C_GONE]
    cbnz w9, 8f
    ldr x21, [x19, #EN_LEVEL]
    mov w25, #0
    cmp w22, #256
    b.hs 1f
    ADR x9, _ent_g
    ldr x9, [x9, #G_DMG]
    ldr w25, [x9, w22, uxtw #2]
1:  tst w25, #DB_FIRE
    b.ne 8f
    mov w26, #0                         ; 1 = the player did it
    cbz x23, 3f
    cmp x23, #1
    b.eq 2f
    ldr w9, [x23, #EN_TYPE]             ; the dragon leaves them alone
    DG w10, DG_ETDRAGON
    cmp w9, w10
    b.eq 8f
    ldr w9, [x23, #EN_OWNER]
    MOV32 w10, PLAYER_ID
    cmp w9, w10
    b.ne 3f
2:  mov w26, #1
3:  ldr w9, [x19, #E_PF]
    tst w9, #PF_INVULN
    b.eq 4f
    tst w25, #DB_NOINVUL
    b.ne 4f
    cbz w26, 8f
    ADR x9, _ai_player
    ldr w9, [x9, #PV_FLAGS]
    tst w9, #TIF_CREATIVE
    b.eq 8f
4:  mov w9, #1
    str w9, [x19, #C_GONE]
    mov x0, x21
    mov x1, x19
    bl _ef_respawner                    ; asked before the blast, which can take others
    mov w27, w0
    DG w0, DG_TEXPL
    mov w1, w22
    bl _tag_has
    cbnz w0, 6f
    cbz w26, 5f
    MOV32 w9, PLAYER_ID                 ; the blast is the player's
    str w9, [x19, #EN_OWNER]
5:  mov x0, x21
    mov w1, #XK_CRYSTAL
    mov x2, x19
    mov x3, #0
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fmov s3, #6.0
    bl _explode_as
6:  ldp x9, x10, [x19, #EN_POS]
    ldr x11, [x19, #EN_POS+16]
    stp x9, x10, [sp]
    str x11, [sp, #16]
    ldr w24, [x19, #EN_ID]
    mov x0, x19
    bl _ent_remove
    mov x0, x21
    mov w1, w24
    mov w2, w26
    mov w3, w27
    mov x4, sp
    bl _ef_crystal_gone
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; _drg_crystal_gone(EN *dragon, w1 EN_ID of the crystal, w2 1 = there is a player behind it, w3 1 = as the source of the
; hit): EnderDragon.onCrystalDestroyed. One that healed it hurts its head by 10; a circling dragon goes for the player
FN _drg_crystal_gone
    ENTER
    mov x19, x0
    mov w22, w1
    mov w23, w2
    bl _drg_of
    cbz x0, 9f
    mov x20, x0
    ldr x21, [x19, #EN_LEVEL]
    ldr w9, [x20, #DR_NEAR]
    cmp w9, w22
    b.ne 1f
    PART x0, 0
    DG w1, DG_DEXPL
    fmov s0, #10.0
    mov w2, w23                         ; 1 is the player
    bl _ent_hurt
    str wzr, [x20, #DR_NEAR]
1:  cbz w23, 9f
    bl dg_enemy
    cbz x0, 9f
    ldr w9, [x20, #DR_PHASE]
    cbnz w9, 9f
    mov w9, #1
    str w9, [x20, #DR_WANT]
9:  LEAVE

; _drg_killed(EN*): before /kill takes it away. A crystal tells the fight first, nobody did it, and there is no blast:
; kill_crystal of dragon.rs. Everything else: nothing
FN _drg_killed
    ENTER
    mov x19, x0
    ldr w9, [x19, #EN_TYPE]
    DG w10, DG_ETCRYSTAL
    cmp w9, w10
    b.ne 9f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 9f
    ldr x0, [x19, #EN_LEVEL]
    mov x1, x19
    bl _ef_respawner
    mov w3, w0
    ldr x0, [x19, #EN_LEVEL]
    ldr w1, [x19, #EN_ID]
    mov w2, #0
    add x4, x19, #EN_POS
    bl _ef_crystal_gone
9:  LEAVE

; _drg_healer(EN *dragon) -> x0 EN* of the crystal whose beam it hangs on, or 0. For the renderer. Leaf but for the lookup
FN _drg_healer
    ldr x9, [x0, #X_DR]
    cbz x9, 1f
    ldr w0, [x9, #DR_NEAR]
    cbz w0, 1f
    b _ent_by_id
1:  mov x0, #0
    ret
; _drg_part(EN *dragon, w1 part) -> EN* its record: head, neck, body, tail 1-3, wing 1-2. _drg_phase(EN*) -> w0 its phase;
; _drg_set_phase(EN*, w1 phase). _drg_set_target(EN*, d0-d2)
FN _drg_part
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    bl _drg_of
    ldr w1, [sp, #16]
    add x0, x0, #DR_PARTS
    add x0, x0, x1, lsl #10
    ldp x29, x30, [sp], #32
    ret
FN _drg_phase
    SUB
    bl _drg_of
    ldr w0, [x0, #DR_PHASE]
    RETSUB
FN _drg_set_phase
    ENTER
    mov x19, x0
    mov w22, w1
    bl _drg_of
    mov x20, x0
    mov w0, w22
    bl dg_phase
    LEAVE

; ================================================================ saving (dragon.rs to_nbt, from_nbt; crystal.rs)
; dg_num(x19 EN*, x20 const NV* compound, x1 key, x22 NV scratch) -> w0 1 and d0 when it is a number
dg_num:
    SUB
    mov x2, x1
    mov x0, x22
    mov x1, x20
    bl _nbtr_get
    sub w9, w0, #1
    cmp w9, #5
    b.hi 1f
    mov x0, x22
    bl _nbtr_num
    mov w0, #1
    RETSUB
1:  mov w0, #0
    RETSUB
dg_read:
    ENTER NV_SIZE
    mov x19, x0
    mov x20, x1
    mov x22, sp
    bl _drg_of
    cbz x0, 9f
    mov x21, x0
    CSTR x1, "DragonPhase"
    bl dg_num
    cbz w0, 1f
    fcvtzs w9, d0
    cmp w9, #P_HOVER
    csel w9, w9, wzr, ls
    str w9, [x21, #DR_PHASE]
1:  CSTR x1, "DragonDeathTime"
    bl dg_num
    cbz w0, 2f
    fcvtzs w9, d0
    str w9, [x19, #EN_DEATHTIME]
2:  CSTR x1, "sitting_damage_received"
    bl dg_num
    cbz w0, 3f
    fcvt s0, d0
    str s0, [x21, #DR_SITDMG]
3:  ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    b.gt 9f
    ldr w9, [x19, #EN_FLAGS]
    and w9, w9, #~EF2_ALIVE
    str w9, [x19, #EN_FLAGS]
9:  LEAVE
dg_write:
    ENTER
    mov x19, x0
    mov x22, x1
    bl _drg_of
    cbz x0, 9f
    mov x20, x0
    mov x0, x22
    CSTR x1, "DragonPhase"
    ldrsw x2, [x20, #DR_PHASE]
    bl _nbtw_int
    mov x0, x22
    CSTR x1, "DragonDeathTime"
    ldrsw x2, [x19, #EN_DEATHTIME]
    bl _nbtw_int
    mov x0, x22
    CSTR x1, "sitting_damage_received"
    ldr s0, [x20, #DR_SITDMG]
    bl _nbtw_float
9:  LEAVE
dg_crystal_read:
    ENTER NV_SIZE
    mov x19, x0
    mov x20, x1
    mov x22, sp
    CSTR x1, "ShowBottom"
    bl dg_num
    fmov d1, #1.0
    cmp w0, #0
    fcsel d0, d0, d1, ne
    fcmp d0, #0.0
    cset w9, ne
    ldr w10, [x19, #C_FLAGS]
    bfi w10, w9, #CF_BASE, #1
    str w10, [x19, #C_FLAGS]
    mov x0, x22
    mov x1, x20
    CSTR x2, "beam_target"
    bl _nbtr_get
    cmp w0, #TAG_INTS
    b.ne 9f
    ldr w9, [x22, #20]                  ; NV_COUNT
    cmp w9, #3
    b.ne 9f
    ldr x9, [x22]                       ; NV_PTR: big-endian numbers
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    rev w10, w10
    rev w11, w11
    rev w12, w12
    str w10, [x19, #C_TARGET]
    str w11, [x19, #C_TARGET+4]
    str w12, [x19, #C_TARGET+8]
    mov w9, #1
    str w9, [x19, #C_BEAM]
9:  LEAVE
dg_crystal_write:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, x20
    CSTR x1, "ShowBottom"
    ldr w2, [x19, #C_FLAGS]
    ubfx w2, w2, #CF_BASE, #1
    bl _nbtw_byte
    ldr w9, [x19, #C_BEAM]
    cbz w9, 1f
    mov x0, x20
    CSTR x1, "beam_target"
    add x2, x19, #C_TARGET
    mov w3, #3
    bl _nbtw_ints
    b 9f
1:  mov x0, x19                         ; written only when set, so an old one must not come back
    CSTR x1, "beam_target"
    bl _entsave_untag
9:  LEAVE

; ================================================================ init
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
.macro LOOKPT off, name
    LOOKREG "particle_type", \off, "\name"
    bl _pt_type
    str w0, [x19, #\off]
.endm
; _drg_init(): once, after _bg_init and the other modules' inits
FN _drg_init
    ENTER
    ADR x19, dg
    ldr w9, [x19, #DG_READY]
    cbnz w9, 9f
    LOOK _ent_find, DG_ETDRAGON, "ender_dragon"
    LOOK _ent_find, DG_ETCRYSTAL, "end_crystal"
    LOOK _ent_find, DG_ETBALL, "dragon_fireball"
    LOOKREG "damage_type", DG_DMOB, "mob_attack"
    LOOKREG "damage_type", DG_DKILL, "generic_kill"
    LOOKREG "damage_type", DG_DPLAYER, "player_attack"
    LOOKREG "damage_type", DG_DMACE, "mace_smash"
    LOOKREG "damage_type", DG_DTHORNS, "thorns"
    LOOKREG "damage_type", DG_DEXPL, "explosion"
    LOOKTAG 5, DG_TALWAYS, "always_hurts_ender_dragons"
    LOOKTAG 5, DG_TSHRUG, "cannot_hurt_perching_ender_dragon"
    LOOKTAG 5, DG_TEXPL, "is_explosion"
    LOOKTAG 0, DG_THEIGHT, "blocks_motion_in_heightmap_no_leaves"
    LOOKTAG 0, DG_TCLEAR, "dragon_transparent"
    LOOKTAG 0, DG_TKEEP, "dragon_immune"
    LOOK _snd_find, DG_SAMB, "entity.ender_dragon.ambient"
    LOOK _snd_find, DG_SHURT, "entity.ender_dragon.hurt"
    LOOK _snd_find, DG_SFLAP, "entity.ender_dragon.flap"
    LOOK _snd_find, DG_SGROWL, "entity.ender_dragon.growl"
    LOOK _snd_find, DG_SSHOOT, "entity.ender_dragon.shoot"
    LOOK _snd_find, DG_STHORNS, "enchant.thorns.hit"
    LOOKPT DG_PEMIT, "explosion_emitter"
    LOOKPT DG_PEXPL, "explosion"
    LOOKPT DG_PBREATH, "dragon_breath"
    ADR x0, dg_prng
    mov w1, #0
    bl _lr_seed
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    cbz x0, 9f
    mov x20, x0
    LOOK _blk_find, DG_AIR, "air"
    add x9, x20, x0, lsl #6
    ldr w9, [x9, #BK_DEFAULT]
    str w9, [x19, #DG_AIRST]
    CSTR x0, "minecraft:fire"
    bl _blk_find
    add x9, x20, x0, lsl #6
    ldr w9, [x9, #BK_DEFAULT]
    str w9, [x19, #DG_FIREST]
    ldr w0, [x19, #DG_ETDRAGON]
    ADR x1, dg_tick
    ADR x2, dg_hurt
    mov x3, #0
    bl _ent_register
    ldr w0, [x19, #DG_ETCRYSTAL]
    ADR x1, dg_crystal_tick
    ADR x2, dg_crystal_hurt
    mov x3, #0
    bl _ent_register
    CSTR x0, "ender_dragon"
    ADR x1, dg_read
    ADR x2, dg_write
    mov w3, #0
    bl _entsave_register_named
    CSTR x0, "end_crystal"
    ADR x1, dg_crystal_read
    ADR x2, dg_crystal_write
    mov w3, #0
    bl _entsave_register_named
    bl _ef_init
    mov w9, #1
    str w9, [x19, #DG_READY]
9:  LEAVE

; ================================================================ the fight, until endfight.s is linked
; _ef_own(EN*) -> crystals of its fight or -1 when it is no fight's dragon; _ef_first(EN*) -> 1 the fight's first win;
; _ef_here(LVL*) -> 1 the level has a dragon fight; _ef_killed(LVL*); _ef_respawner(LVL*, EN *crystal) -> 1 it stands there
; for a new dragon; _ef_crystal_gone(LVL*, w1 EN_ID, w2 1 = by the player, w3 1 = it stood there for a new dragon, x4 at)
.macro WEAKFN n
    .p2align 2
    .weak_definition \n
    .globl \n
\n:
.endm
; in a section of their own: the assembler ties calls within a section to the label it sees
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
WEAKFN _ef_own
    mov w0, #-1
    ret
WEAKFN _ef_first
    mov w0, #0
    ret
WEAKFN _ef_here
    ldr w9, [x0, #LVL_DIM]
    cmp w9, #2
    cset w0, eq
    ret
WEAKFN _ef_killed
    ret
WEAKFN _ef_respawner
    mov w0, #0
    ret
WEAKFN _ef_crystal_gone
    ret
WEAKFN _ef_init
    ret
.include "sculkweak.inc"

; What is a level's own: {address, bytes}, ended by 0. _dim_enter exchanges it, so no worker may use it
.section __DATA,__const
.p2align 3
.globl _dragon_level
_dragon_level:
    .quad dg_list, 8
    .quad 0
.text
.endif
