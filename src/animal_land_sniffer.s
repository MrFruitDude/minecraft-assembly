; The sniffer: smells for diggable ground, walks there, digs up a seed, remembers where it dug, lays an egg. Ported from
; reference/horizon crates/horizon-client/src: mobs/sniffer.rs, the sniffer's part of mobs/animal_brain.rs, the end of
; mobs/living.rs jump_from_ground and game/mobs/sniffers.rs. The brain itself is animal_water_brain.s.
.set LAND_DEFS_ONLY, 1
.include "../animal_land.s"
.set BRAIN_DEFS_ONLY, 1
.include "../animal_water_brain.s"

; LDF_A it searches; LD_D1 digs, LD_D2 long sniff, LD_D3 stands up, LD_D4 happy, LD_D5 sniffs: age at the start + 1
.set SN_SEED, LX_OWN            ; i32 the age at which the dug seed drops
.set SN_STATE, LX_OWN+4         ; u8
.set SN_SEEN, LX_OWN+5          ; u8 the state the animations last saw
.set SN_COUNT, LX_OWN+6         ; u8 explored positions, the newest first
.set IDLING, 0
.set HAPPY, 1
.set SCENTING, 2
.set SNIFFING, 3
.set SEARCHING, 4
.set DIGGING, 5
.set RISING, 6
; SX: an explored position, 16 bytes: i32[3], u32 LVL_DIM. They lie where the goals of others are: it has none
.set SX_AT, AI_GOALS
.set SX_MAX, 21                 ; 20 are kept, then one more comes
.set LAID_TICKS, 9600           ; SNIFF_COOLDOWN after a dig

.set M_DIGS, M_FREE             ; sniffer_digging, sniffer_sniffing_target, sniffer_happy, sniff_cooldown
.set M_SMELT, M_FREE+1
.set M_HAPPY, M_FREE+2
.set M_SATED, M_FREE+3
.set SN_TARGET, BR_OWN          ; i32[3] sniffer_sniffing_target
.set ACT_DIG, ACT_OWN
.set ACT_SNIFF, ACT_OWN+1

.set TAG_INTS, 11
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set NW_SIZE, 32
.ifndef NV_SIZE
.set NV_COUNT, 20
.set NV_PTR, 0
.set NV_SIZE, 48
.set NI_SIZE, 32
.endif

    LAND_ROW _land_sniffer, "sniffer", "sniffer_food", "entity.sniffer.idle", "entity.sniffer.hurt", "entity.sniffer.death", Lai_sniffer
    LAND_HOOKS new=Lnew, pre=Lpre, step=Lstep, ambient=Lambient, eat=Leat, write=Lwrite, read=Lread
    LAND_NUM LSF_AGEABLE | LSF_ANIMAL | LSF_SCALE | LSF_BRAIN, 120, 1.0, 0.5, 0.5, 0, -48000

    .p2align 3
Lkind:                                  ; in memory that can be written: how near it follows depends on its age
    .quad Llist, Lsensors, Lspeed, Lactivity, 0, Lfood, Lbreed, Lmate, Lreset
    .long 12, 18, 4, 0
    .float 3.5, 10.0, 5.0
    .long 4
    .float 1.0
    .long 30, 31, 0

.section __DATA,__const
.p2align 3
Lai_sniffer:
    .quad Lnogoals, 0
    .long SPF_ANIMAL | SPF_FLOAT, NAV_GROUND, MV_GROUND, LK_DEFAULT
    .float 0, 0, 0, 0, 0, 0, 50, 0
    .float 0, 0, 0, 0
    .quad Lmalus, 0, 0, _brain_tick
    .space SP_SIZE - SP_CUSTOM - 8
Lmalus:
    LMALUS PT_NEARFIRE, 16.0
    LMALUS PT_FIRE, -1.0
    LMALUS PT_WATER, -1.0
    LMALUS PT_ONPOWDERSNOW, -1.0
    LMALUS PT_CAUTIOUS, -1.0
    .long -1, 0
.p2align 3
Lnogoals:
    GOALS_END
.macro BEH name, start, tick, stop, flags=0
\name: .quad \start, \tick, \stop, \flags
.endm
    BEH Lbv_dig, Ldig_start, Ldig_tick, Ldig_stop                   ; Digging
    BEH Lbv_rise, Lrise_start, Lrise_tick, Lrise_stop               ; FinishedDigging
    BEH Lbv_search, Lsearch_start, Lsearch_tick, Lsearch_stop, BVF_NOTIME   ; Searching, which looks at its time itself
    BEH Lbv_tempt, Ltempt_start, Ltempt_tick, Ltempt_stop, BVF_NOTIME       ; FollowTemptation
    BEH Lbv_happy, Lhappy_start, Lgoeson, Lhappy_stop               ; FeelingHappy
    BEH Lbv_scent, Lscent_start, Lgoeson, Lidle                     ; Scenting
    BEH Lbv_sniff, Lsniff_start, Lcansniff, Lsniff_stop             ; Sniffing
; SnifferAi.getActivities by priority; the activities of one priority as their slots come
Llist:
    BD _bv_swim, ACT_CORE, 60, 60
    BD Lbv_dig, ACT_DIG, 160, 180
    BD Lbv_rise, ACT_DIG, 40, 40
    BD _bv_love, ACT_IDLE, 110, 110
    BD Lbv_search, ACT_SNIFF, 600, 600
    BD _bv_panic, ACT_CORE, 100, 120, 2.0
    BD Lbv_tempt, ACT_IDLE, 60, 60
    BD _bv_move, ACT_CORE, 500, 700
    BD _bv_look, ACT_IDLE, 45, 90
    BD _bv_count, ACT_CORE, 60, 60, 0, M_TEMPTCD, BR_TEMPTCD
    BD Lbv_happy, ACT_IDLE, 40, 100
    BD _bv_gate, ACT_IDLE, GTF_SHUFFLE, 0, 0, 12, 6
    BD _bv_walklook, ACT_KID, 0, 0, 1.0, 3, 0, 2                    ; 12
    BD Lbv_scent, ACT_KID, 40, 80
    BD Lbv_sniff, ACT_KID, 40, 80
    BD _bv_seeplayer, ACT_KID
    BD _bv_stroll, ACT_KID, 0, 0, 1.0
    BD _bv_nothing, ACT_KID, 5, 20, 0, 0, 0, 2
Lsensors: .quad _bs_living, _bs_hurt, _bs_players, _bs_tempt
Ldims: .quad Ln_over, Ln_nether, Ln_end
Lbare: .quad Ln_over+10, Ln_nether+10, Ln_end+10, 0      ; as _land_nbt_name wants them
Lrad: .float 0.017453292
Lpi: .float 3.1415927
.section __TEXT,__cstring,cstring_literals
Ln_over: .asciz "minecraft:overworld"
Ln_nether: .asciz "minecraft:the_nether"
Ln_end: .asciz "minecraft:the_end"

.data
.p2align 2
Lready: .long 0
Lt_dig: .long -1                        ; block tag
Lt_item: .long -1                       ; the egg
Ls_state: .long -1, -1, -1, -1, -1, -1, -1      ; the sound a state begins with, by state
Ls_eat: .long -1
Ls_seed: .long -1
Ls_plop: .long -1
Ls_searching: .long -1
.text
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                             ; ld takes the first symbol of a section for a strong one
.globl _pt_land
.weak_definition _pt_land
_pt_land:                               ; without particle.s no dust
    ret
.text
.p2align 2

; ids, once, with the first sniffer
Lids:
    LDG w9, Lready
    cbz w9, 1f
    ret
1:  ENTER
    mov w9, #1
    ADR x10, Lready
    str w9, [x10]
    bl _brain_setup
    LTAG Lt_dig, 0, "minecraft:sniffer_diggable_block"
    LFIND Lt_item, _item_find, "minecraft:sniffer_egg"
    LFIND Ls_eat, _snd_find, "minecraft:entity.sniffer.eat"
    LFIND Ls_seed, _snd_find, "minecraft:entity.sniffer.drop_seed"
    LFIND Ls_plop, _snd_find, "minecraft:block.sniffer_egg.plop"
    LFIND Ls_searching, _snd_find, "minecraft:entity.sniffer.searching"
.macro BEGINS state, name
    CSTR x0, "minecraft:entity.sniffer.\name"
    bl _snd_find
    ADR x9, Ls_state
    str w0, [x9, #4*\state]
.endm
    BEGINS HAPPY, happy
    BEGINS SCENTING, scenting
    BEGINS SNIFFING, sniffing
    BEGINS RISING, digging_stop
    LEAVE

; new(EN*): Brain.Provider.makeBrain: four draws of 20
Lnew:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl Lids
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
; _sniffer_brain(EN*): a new brain, also for the replay, which seeds it afterwards
FN _sniffer_brain
    ADR x1, Lkind
    b _brain_init

; ---------------------------------------------------------------- its states
; idle(): transition(IDLING)
Lidle:
    mov w1, #IDLING
; transition(x19 EN*, w1 state): Sniffer.transitionTo: the state, its sound, its size
Ltransition:
    ENTER
    mov w26, w1
    ldrb w27, [x19, #SN_STATE]
    strb w1, [x19, #SN_STATE]
    ADR x9, Ls_state
    ldr w1, [x9, w26, uxtw #2]
    fmov s0, #1.0
    fmov s1, #1.0
    cmp w26, #SCENTING
    b.ne 1f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.eq 1f
    LFS s1, 0x3fa66666                  ; 1.3
1:  mov x0, x19
    bl _land_play
    cmp w26, #DIGGING
    b.ne 2f
    ldr w9, [x19, #EN_AGE]
    add w9, w9, #120
    str w9, [x19, #SN_SEED]
2:  cmp w26, #DIGGING                   ; DIGGING_DIMENSIONS
    cset w9, eq
    cmp w27, #DIGGING
    cset w10, eq
    cmp w9, w10
    b.eq 9f
    ldr w10, [x19, #EN_FLAGS]
    tst w10, #EF2_BABY
    b.ne 9f
    LROW x10, x19
    LLDP s0, s1, x10, LS_W
    ldr s2, [x10, #LS_E]
    cbz w9, 3f
    LFS s3, 0x3ecccccd                  ; 0.4
    fsub s1, s1, s3
    LFS s2, 0x3f4f5c29                  ; 0.81
3:  mov x0, x19
    bl _ent_set_size
    mov x0, x19
    bl _land_sync
9:  LEAVE

; reset(): SnifferAi.resetSniffing
Lreset:
    MCLR M_DIGS
    MCLR M_SMELT
    b Lidle

; ---------------------------------------------------------------- what it can
; cansniff() -> w0 1: Sniffer.canSniff
Lcansniff:
    ldr w9, [x21, #BR_HAVE]
    mov w10, #((1 << M_TPLAYER) | (1 << M_PANIC))
    tst w9, w10
    b.ne 8f
    ldr w9, [x20, #AI_INLOVE]
    cmp w9, #0
    b.gt 8f
    ldr w9, [x19, #EN_FLAGS]
    mov w10, #(EF2_GROUND | EF2_INWATER)
    and w9, w9, w10
    cmp w9, #EF2_GROUND
    b.ne 8f
    ldr w9, [x20, #AI_FLAGS]
    tst w9, #AIF_SEATED
    b.ne 8f
    stp x29, x30, [sp, #-16]!
    mov x0, x19
    bl _lead_on                         ; isLeashed: 1 to 3
    sub w0, w0, #1
    cmp w0, #3
    cset w0, hs
    ldp x29, x30, [sp], #16
    ret
8:  mov w0, #0
    ret

; candig() -> w0 1: Sniffer.canDig: the block under its nose
Lcandig:
    ldr w9, [x21, #BR_HAVE]
    mov w10, #((1 << M_TPLAYER) | (1 << M_PANIC))
    tst w9, w10
    b.ne 8f
    ldr w9, [x19, #EN_FLAGS]
    mov w10, #(EF2_GROUND | EF2_INWATER | EF2_BABY)
    and w9, w9, w10
    cmp w9, #EF2_GROUND
    b.ne 8f
    ldr w9, [x20, #AI_FLAGS]
    tst w9, #AIF_SEATED
    b.ne 8f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lhead
    sub w2, w2, #1
    ldp x29, x30, [sp], #16
    b Ldiggable
8:  mov w0, #0
    ret
; diggable(w1 x, w2 y, w3 z) -> w0 1: Sniffer.canDig(BlockPos): the right ground, not dug before, within its reach
Ldiggable:
    ENTER
    mov w26, w1
    mov w27, w2
    mov w28, w3
    mov x0, x19
    bl _land_block
    LDG w0, Lt_dig
    bl _tag_has
    cbz w0, 9f
    ldr x9, [x19, #EN_LEVEL]
    ldr w9, [x9, #LVL_DIM]
    ldrb w10, [x19, #SN_COUNT]
    add x11, x20, #SX_AT
1:  cbz w10, 2f
    sub w10, w10, #1
    ldp w12, w13, [x11], #16
    ldp w14, w15, [x11, #-8]
    cmp w12, w26
    ccmp w13, w27, #0, eq
    ccmp w14, w28, #0, eq
    ccmp w15, w9, #0, eq
    b.ne 1b
    mov w0, #0
    b 9f
2:  mov x0, x19
    mov w1, w26
    mov w2, w27
    mov w3, w28
    mov w4, #1
    bl _nav_create
    cbz x0, 9f
    ldr w0, [x0, #PH_REACHED]
    cmp w0, #0
    cset w0, ne
9:  LEAVE

; head(x19 EN*) -> w1, w2, w3: Sniffer.getHeadBlock: 2.25 blocks along where it faces
Lhead:
    ENTER
    ADR x9, Lrad
    ldp s2, s3, [x9]                    ; and pi
    ldr s0, [x19, #EN_YAW]
    fneg s0, s0
    fmul s0, s0, s2
    fsub s0, s0, s3
    fcvt d8, s0
    ldr s0, [x19, #EN_PITCH]
    fneg s0, s0
    fmul s0, s0, s2
    fcvt d0, s0
    bl _jm_cos
    fneg s9, s0
    fmov d0, d8
    bl _jm_sin
    fmul s10, s0, s9
    fmov d0, d8
    bl _jm_cos
    fmul s0, s0, s9
    fcvt d0, s0
    fcvt d1, s10
    fmov d2, #2.25
    fmul d1, d1, d2
    fmul d0, d0, d2
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fadd d1, d1, d3
    fadd d0, d0, d5
    LFS s2, 0x3e4ccccd                  ; 0.2
    fcvt d2, s2
    fadd d2, d2, d4
    fcvtms w1, d1
    fcvtms w2, d2
    fcvtms w3, d0
    LEAVE

; ---------------------------------------------------------------- the species' part of the brain
Lspeed:                                 ; towards food
    fmov s0, #1.25
    ret
Lfood:
    mov w1, w0
    mov x0, x19
    b _land_is_food
Lmate:                                  ; (EN* other): both must be calm
    ldrb w9, [x0, #LX_SPEC]
    cbz w9, 1f
    ldrb w9, [x0, #SN_STATE]
    ldrb w10, [x19, #SN_STATE]
    cmp w9, w10
    csel w9, w9, w10, hi
    cmp w9, #SCENTING
    cset w0, ls
    ret
1:  mov w0, #0
    ret
Lactivity:                              ; SnifferAi.updateActivity: the first that fits
    ldr w9, [x21, #BR_HAVE]
    tbnz w9, #M_PANIC, 2f
    tbnz w9, #M_WALK, 1f
    tbz w9, #M_DIGS, 2f
    mov w10, #ACT_DIG
    b 3f
1:  tbz w9, #M_SMELT, 2f
    mov w10, #ACT_SNIFF
    b 3f
2:  tbnz w9, #M_DIGS, 4f
    mov w10, #ACT_IDLE
3:  str w10, [x21, #BR_ACT]
4:  ret
; breed(EN *parent, EN *partner): Sniffer.spawnChildFromBreeding: experience, the plop, both rest, an egg to pick up
Lbreed:
    ENTER SK_SIZE
    mov x26, x1
    bl _land_orb
    LFLOAT
    fmov s8, s0
    LFLOAT
    fsub s0, s8, s0
    LFS s1, 0x3e4ccccd                  ; 0.2
    fmul s0, s0, s1
    fmov s1, #0.5
    fadd s1, s0, s1
    fmov s0, #1.0
    mov x0, x19
    LDG w1, Ls_plop
    bl _land_play
    mov x0, x19
    mov x1, x26
    bl _land_rest
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov x0, sp
    LDG w1, Lt_item
    mov w2, #1
    bl _item_set
    ldr x0, [x19, #EN_LEVEL]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    mov x1, sp
    bl _ent_drop
    mov x0, sp
    bl _item_clear
    LEAVE

; ---------------------------------------------------------------- behaviours
Lgoeson:
    mov w0, #1
    ret
Lno:
    mov w0, #0
    ret
.macro BEGIN state                      ; the start of a behaviour that brings a state with it, and is the last thing in it
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, #\state
    bl Ltransition
    mov w0, #1
    ldp x29, x30, [sp], #16
    ret
.endm
.macro CANSNIFF no
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lcansniff
    ldp x29, x30, [sp], #16
    cbz w0, \no
.endm
; ---- FeelingHappy
Lhappy_start:
    LACKS M_HAPPY, Lno
    BEGIN HAPPY
Lhappy_stop:
    MCLR M_HAPPY
    b Lidle
; ---- Digging
Ldig_start:
    ldr w9, [x21, #BR_HAVE]
    mov w10, #((1 << M_PANIC) | (1 << M_WALK))
    movk w10, #(((1 << M_DIGS) | (1 << M_SATED)) >> 16), lsl #16
    and w9, w9, w10
    mov w10, #(1 << M_DIGS)
    cmp w9, w10
    b.ne Lno
    CANSNIFF Lno
    BEGIN DIGGING
Ldig_tick:
    LACKS M_DIGS, Lno
    ldr w9, [x20, #AI_INLOVE]
    cmp w9, #0
    b.gt Lno
    b Lcandig
Ldig_stop:
    ldr x9, [x22, #BE_END]
    cmp x24, x9
    b.le Lreset
    mov w9, #LAID_TICKS
    mov x11, x9
    MTTL M_SATED, x11
    ret
; ---- FinishedDigging
Lrise_start:
    ldr w9, [x21, #BR_HAVE]
    mov w10, #((1 << M_PANIC) | (1 << M_WALK))
    movk w10, #(((1 << M_DIGS) | (1 << M_SATED)) >> 16), lsl #16
    and w9, w9, w10
    mov w10, #((1 << M_DIGS) | (1 << M_SATED))
    cmp w9, w10
    b.ne Lno
    BEGIN RISING
Lrise_tick:
    ldr w0, [x21, #BR_HAVE]
    ubfx w0, w0, #M_DIGS, #1
    ret
Lrise_stop:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lidle
    ldr x9, [x22, #BE_END]
    cmp x24, x9
    b.le 1f
    ldp d0, d1, [x19, #EN_POS]          ; storeExploredPosition: the ground it stands on
    ldr d2, [x19, #EN_POS+16]
    LFS s3, 0x3e4ccccd                  ; 0.2
    fcvt d3, s3
    fsub d1, d1, d3
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    ldr x9, [x19, #EN_LEVEL]
    ldr w4, [x9, #LVL_DIM]
    bl Lexplored
1:  MCLR M_DIGS
    MSET M_HAPPY
    ldp x29, x30, [sp], #16
    ret
; explored(x19 EN*, x20 AI*, w1 x, w2 y, w3 z, w4 dimension): in front of the others, of which 20 stay. Leaf
Lexplored:
    ldrb w9, [x19, #SN_COUNT]
    mov w10, #(SX_MAX - 1)
    cmp w9, w10
    csel w9, w9, w10, lo
    add w10, w9, #1
    strb w10, [x19, #SN_COUNT]
    add x11, x20, #SX_AT
    add x10, x11, w9, uxtw #4
2:  cbz w9, 3f
    ldr q0, [x10, #-16]
    str q0, [x10], #-16
    sub w9, w9, #1
    b 2b
3:  stp w1, w2, [x11]
    stp w3, w4, [x11, #8]
    ret
; ---- Searching
Lsearch_start:
    ldr w9, [x21, #BR_HAVE]
    mov w10, #((1 << M_PANIC) | (1 << M_WALK))
    movk w10, #((1 << M_SMELT) >> 16), lsl #16
    and w9, w9, w10
    mov w10, #(1 << M_WALK)
    movk w10, #((1 << M_SMELT) >> 16), lsl #16
    cmp w9, w10
    b.ne Lno
    CANSNIFF Lno
    BEGIN SEARCHING
Lsearch_tick:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lcansniff
    cbnz w0, 1f
    bl Lidle
    b 8f
1:  ldr x9, [x22, #BE_END]
    cmp x24, x9
    b.gt 8f
    ldr w9, [x21, #BR_HAVE]
    tbz w9, #M_WALK, 8f
    tbz w9, #M_SMELT, 8f
    add x0, x21, #BR_WALK
    bl _br_trblock
    cbz w0, 9f
    add x9, x21, #SN_TARGET
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    cmp w1, w10
    ccmp w2, w11, #0, eq
    ccmp w3, w12, #0, eq
    cset w0, eq
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #16
    ret
Lsearch_stop:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lcandig
    cbz w0, 1f
    bl Lcansniff
    cbz w0, 1f
    MSET M_DIGS
1:  MCLR M_WALK
    MCLR M_SMELT
    ldp x29, x30, [sp], #16
    ret
; ---- Scenting
Lscent_start:
    ldr w9, [x21, #BR_HAVE]
    MOV32 w10, ((1 << M_PANIC) | (1 << M_DIGS) | (1 << M_SMELT) | (1 << M_HAPPY) | (1 << M_BREED) | (1 << M_TPLAYER))
    tst w9, w10
    b.ne Lno
    BEGIN SCENTING
; ---- Sniffing
Lsniff_start:
    ldr w9, [x21, #BR_HAVE]
    MOV32 w10, ((1 << M_WALK) | (1 << M_SMELT) | (1 << M_SATED))
    tst w9, w10
    b.ne Lno
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    b.ne Lno
    CANSNIFF Lno
    BEGIN SNIFFING
Lsniff_stop:                            ; Sniffer.calculateDigPosition: five places, each farther away
    ENTER 32
    bl Lidle
    ldr x9, [x22, #BE_END]
    cmp x24, x9
    b.le 9f
    mov w26, #0
1:  mov x0, x19
    add w1, w26, #10
    mov w2, #3
    mov x3, sp
    bl _ai_rand_land
    cbz w0, 2f
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    scvtf d0, w1
    scvtf d2, w3
    ADR x9, _port_border                ; WorldBorder.isWithinBounds
    ldp d4, d5, [x9]
    ldp d6, d7, [x9, #16]
    fcmp d0, d4
    b.lt 2f
    fcmp d2, d5
    b.lt 2f
    fcmp d0, d6
    b.ge 2f
    fcmp d2, d7
    b.ge 2f
    sub w2, w2, #1
    add x9, x21, #SN_TARGET
    stp w1, w2, [x9]
    str w3, [x9, #8]
    bl Ldiggable
    cbnz w0, 3f
2:  add w26, w26, #2
    cmp w26, #10
    b.lo 1b
    b 9f
3:  MSET M_SMELT
    add x9, x21, #SN_TARGET
    ldp w1, w2, [x9]
    ldr w3, [x9, #8]
    fmov s0, #1.25
    mov w4, #0
    bl _br_walk_block
9:  LEAVE
; ---- FollowTemptation: it forgets what it smelt, and a small one comes closer
.macro TEMPT at
    ADR x9, _bv_tempt
    ldr x9, [x9, #\at]
.endm
Ltempt_start:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    TEMPT BV_START
    blr x9
    cbz w0, 1f
    bl Lreset
    mov w0, #1
1:  ldp x29, x30, [sp], #16
    ret
Ltempt_tick:
    fmov s0, #3.5
    fmov s1, #2.5
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    fcsel s0, s1, s0, ne
    str s0, [x25, #BK_TCLOSE]
    TEMPT BV_TICK
    br x9
Ltempt_stop:
    TEMPT BV_STOP
    br x9

; ---------------------------------------------------------------- its tick
; pre(EN*): the shared tick, then Sniffer.jumpFromGround: a hop its walk asks for from standing still goes forward too
Lpre:
    ENTER
    mov x19, x0
    bl _ai_step
    ldr x20, [x19, #EN_AI]
    cbz x20, 9f
    ldr w9, [x20, #AI_FLAGS]
    tst w9, #AIF_JUMPING
    b.eq 9f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.eq 9f
    LDW w9, x19, E_JDELAY
    cbnz w9, 9f
    ldr d0, [x20, #AI_MSPD]
    fcmp d0, #0.0
    b.le 9f
    ldr d0, [x19, #EN_VEL]
    ldr d1, [x19, #EN_VEL+16]
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    LFD d1, 0x3f847ae147ae147b          ; 0.01
    fcmp d0, d1
    b.pl 9f
    ldr s0, [x19, #EN_YAW]
    ADR x9, Lrad
    ldr s1, [x9]
    fmul s0, s0, s1
    fcvt d8, s0
    LFS s1, 0x3dcccccd                  ; 0.1
    fcvt d9, s1
    fmov d0, d8
    bl _jm_sin
    fcvt d0, s0
    fmul d0, d0, d9
    ldr d2, [x19, #EN_VEL]
    fsub d2, d2, d0
    str d2, [x19, #EN_VEL]
    fmov d0, d8
    bl _jm_cos
    fcvt d0, s0
    fmul d0, d0, d9
    ldr d2, [x19, #EN_VEL+16]
    fadd d2, d2, d0
    str d2, [x19, #EN_VEL+16]
9:  LEAVE

; step(EN*): Sniffer.tick and aiStep after the living tick: animations, the seed, how it takes water; what a player sees
Lstep:
    ENTER
    mov x19, x0
    ldr w22, [x19, #EN_AGE]
    ldrb w20, [x19, #SN_STATE]
    ldrb w9, [x19, #SN_SEEN]
    cmp w9, w20
    b.eq 1f
    strb w20, [x19, #SN_SEEN]           ; onSyncedDataUpdated
    str wzr, [x19, #LD_D1]
    str xzr, [x19, #LD_D2]
    str xzr, [x19, #LD_D4]
    adr x9, Lwords
    ldrb w9, [x9, w20, uxtw]
    add w10, w22, #1
    cbz w9, 11f
    add x9, x19, x9
    str w10, [x9, #LD_D0]
11: ldr w9, [x19, #LD_FLAGS]
    cmp w20, #SEARCHING
    cset w10, eq
    bfi w9, w10, #13, #1                ; LDF_A
    str w9, [x19, #LD_FLAGS]
1:  cmp w20, #DIGGING
    b.ne 2f
    ldr w9, [x19, #SN_SEED]
    cmp w9, w22
    b.ne 2f
    bl Lhead                            ; Sniffer.dropSeed
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    mov x0, x19
    CSTR x1, "minecraft:gameplay/sniffer_digging"
    bl _land_gift_at
    ldr w9, [x19, #E_PF]
    tst w9, #PF_SILENT
    b.ne 2f
    ldr s3, [x19, #EN_HEIGHT]
    fcvt d3, s3
    fmov d4, #0.5
    fmul d3, d3, d4
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fadd d1, d1, d3
    LDG w1, Ls_seed
    fmov s3, #1.0
    fmov s4, #1.0
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_sound
2:  ldr x9, [x19, #EN_AI]
    cbz x9, 3f
    ldr w10, [x19, #EN_FLAGS]
    ubfx w10, w10, #4, #1               ; EF2_INWATER
    ldr w11, [x19, #EN_FIRE]
    cmp w11, #0
    cset w11, gt
    orr w10, w10, w11
    fmov s0, #-1.0
    movi d1, #0
    cmp w10, #0
    fcsel s0, s1, s0, ne
    str s0, [x9, #AI_MALUS + 4*PT_WATER]
3:  cmp w20, #SEARCHING
    b.eq 4f
    cmp w20, #DIGGING
    b.ne 9f
4:  ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 9f
    ADR x9, _ai_player                  ; within 32 blocks of the player
    ldr w10, [x9, #PV_FLAGS]
    tst w10, #TIF_PRESENT
    b.eq 9f
    ldr x10, [x9, #PV_LEVEL]
    ldr x11, [x19, #EN_LEVEL]
    cmp x10, #0
    ccmp x10, x11, #4, ne
    b.ne 9f
    add x1, x9, #PV_POS
    mov x0, x19
    bl _land_dist2
    mov w9, #1024
    scvtf d1, w9
    fcmp d0, d1
    b.hi 9f
    cmp w20, #DIGGING
    b.eq 5f
    mov w9, #20                         ; playSearchingSound, also from a silent one
    udiv w10, w22, w9
    msub w10, w10, w9, w22
    cbnz w10, 9f
    fmov s3, #1.0
    fmov s4, #1.0
    LDG w1, Ls_searching
    bl Lhear
    b 9f
5:  ldr w9, [x19, #LD_D1]               ; emitDiggingParticles: between the 1.7th and the 6th second
    cbz w9, 9f
    sub w9, w22, w9
    add w9, w9, #1
    sub w9, w9, #35
    cmp w9, #84
    b.hi 9f
    bl Lhead
    mov w23, w1
    mov w24, w2
    mov w25, w3
    mov x0, x19
    sub w2, w2, #1
    bl _land_block
    mov w26, w0
    mov w27, w1
    cbz x2, 9f
    ldr w9, [x2, #ST_FLAGS]
    mov w10, #SF_AIR
    tst w9, w10
    b.ne 9f
    fmov d3, #0.5
    scvtf d0, w23
    scvtf d1, w24
    scvtf d2, w25
    fadd d0, d0, d3
    fadd d2, d2, d3
    fadd d1, d1, d3
    LFS s3, 0x3f266666                  ; 0.65
    fcvt d3, s3
    fsub d1, d1, d3
    movi d3, #0
    mov w0, w26
    mov w1, #30
    bl _pt_land
    mov w9, #10
    udiv w10, w22, w9
    msub w10, w10, w9, w22
    cbnz w10, 9f
    mov w0, #SEC_BLOCKS                 ; the sound of a blow on that block
    mov x1, #0
    bl _pack_sec
    add x0, x0, x27, lsl #6             ; BK_SIZE
    ldrh w1, [x0, #BK_SNDHIT]
    mov w9, #0xffff
    cmp w1, w9
    b.eq 9f
    fmov s3, #0.5
    fmov s4, #0.5
    bl Lhear
9:  LEAVE
Lwords: .byte 0, LD_D4-LD_D0, LD_D5-LD_D0, LD_D2-LD_D0, 0, LD_D1-LD_D0, LD_D3-LD_D0
    .p2align 2
Lhear:                                  ; (x19 EN*, w1 sound, s3 volume, s4 pitch) at its feet
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr x0, [x19, #EN_LEVEL]
    b _lvl_sound

Lambient:                               ; (EN*) -> w0: silent while it digs or searches. Leaf
    LROW x9, x0
    ldr w9, [x9, #LS_SND]
    ldrb w10, [x0, #SN_STATE]
    sub w10, w10, #SEARCHING
    cmp w10, #(DIGGING - SEARCHING)
    csinv w0, w9, wzr, hi
    ret
Leat:                                   ; (EN*): at 0.8 to 1.2, drawn from the level's random
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr x0, [x0, #EN_LEVEL]
    add x0, x0, #LVL_RNG
    bl _lr_float
    LFS s1, 0x3ecccccd                  ; 0.4
    fmul s0, s0, s1
    LFS s1, 0x3f4ccccd                  ; 0.8
    fadd s4, s0, s1
    fmov s3, #1.0
    LDG w1, Ls_eat
    bl Lhear
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- saving
Lwrite:                                 ; (EN*, NW*): Brain{memories{minecraft:sniffer_explored_positions{value:[..]}}}
    ENTER
    mov x19, x0
    mov x20, x1
    CSTR x1, "Brain"
    mov x0, x20
    bl _nbtw_begin
    CSTR x1, "memories"
    mov x0, x20
    bl _nbtw_begin
    ldrb w21, [x19, #SN_COUNT]
    ldr x22, [x19, #EN_AI]
    cbz w21, 3f
    cbz x22, 3f
    add x22, x22, #SX_AT
    CSTR x1, "minecraft:sniffer_explored_positions"
    mov x0, x20
    bl _nbtw_begin
    CSTR x1, "value"
    mov x0, x20
    mov w2, #TAG_COMPOUND
    mov w3, w21
    bl _nbtw_list
1:  ldr w9, [x22, #12]
    ADR x10, Ldims
    cmp w9, #2                          ; a level of a data pack is not told apart: it counts as the overworld
    csel w9, w9, wzr, ls
    ldr x2, [x10, w9, uxtw #3]
    LNUM _nbtw_string, "dimension"
    mov x0, x20
    CSTR x1, "pos"
    mov x2, x22
    mov w3, #3
    bl _nbtw_ints
    mov x0, x20
    bl _nbtw_end
    add x22, x22, #16
    subs w21, w21, #1
    b.ne 1b
    mov x0, x20
    bl _nbtw_end
3:  mov x0, x20
    bl _nbtw_end
    mov x0, x20
    bl _nbtw_end
    LEAVE

.set RD_NV, 0                           ; NV what is looked into, NI, NV one of the list, NV a field of it, i32[4]
.set RD_IT, NV_SIZE
.set RD_ONE, RD_IT+NI_SIZE
.set RD_VAL, RD_ONE+NV_SIZE
.set RD_POS, RD_VAL+NV_SIZE
Lread:                                  ; (EN*, const NV*)
    ENTER RD_POS+16
    mov x19, x0
    ldr x20, [x0, #EN_AI]
    cbz x20, 9f
    strb wzr, [x19, #SN_COUNT]
.macro INTO from, key
    mov x0, sp
    mov x1, \from
    CSTR x2, "\key"
    bl _nbtr_get
    cbz w0, 9f
.endm
    INTO x1, "Brain"
    INTO sp, "memories"
    INTO sp, "minecraft:sniffer_explored_positions"
    INTO sp, "value"
    add x0, sp, #RD_IT
    mov x1, sp
    bl _nbtr_iter
    mov w21, #0
1:  add x0, sp, #RD_IT
    add x1, sp, #RD_ONE
    bl _nbtr_next
    cbz w0, 8f
    add x0, sp, #RD_VAL
    add x1, sp, #RD_ONE
    CSTR x2, "pos"
    bl _nbtr_get
    cmp w0, #TAG_INTS
    b.ne 1b
    ldr w9, [sp, #RD_VAL+NV_COUNT]
    cmp w9, #3
    b.ne 1b
    ldr x9, [sp, #RD_VAL+NV_PTR]
    ldr x10, [x9]
    ldr w11, [x9, #8]
    rev32 x10, x10
    rev w11, w11
    add x9, sp, #RD_POS
    str x10, [x9]
    str w11, [x9, #8]
    add x0, sp, #RD_ONE
    CSTR x1, "dimension"
    ADR x2, Lbare
    bl _land_nbt_name
    cmp w0, #0
    csel w0, w0, wzr, gt
    add x9, sp, #RD_POS
    str w0, [x9, #12]
    ldr q0, [x9]
    add x9, x20, #SX_AT
    add x9, x9, w21, uxtw #4
    str q0, [x9]
    add w21, w21, #1
    cmp w21, #SX_MAX
    b.lo 1b
8:  strb w21, [x19, #SN_COUNT]
9:  LEAVE
