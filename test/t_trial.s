; trial.s against Horizon's own recorder (docs/oracle/spawners.md): plays the cases that test/spawner_cases.py wrote, on the
; real modules of the game, and prints what happens in each tick as numbers. spawner_cases.py compares that with
; build/fixtures2/spawners.txt. Run by build/t_trial/run.sh.
;   t_trial CASES > TRACE
; One process per case (fork). Only the block entity ticks: in the recorder too nothing else moves. trial.s is a copy in
; which some calls go to the _tt_ functions below (spawner_cases.py source).
.include "test.inc"
.include "parity.inc"
.include "blk.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.set TR_PTR, 64                             ; trial.s
.set SD_TYPE, 100
.set SD_SCALE, 144
.set NW_SIZE, 32
.set SPF_HOSTILE, 1                         ; spawn.s
.set SP_FLAGS_, 8
.set SE_DARKEN, 0
.set SE_SEA, 4
; a record of the case file, 64 bytes (spawner_cases.py)
.set R_OP, 0
.set R_A, 4
.set R_B, 8
.set R_C, 12
.set R_D, 16
.set R_E, 20
.set R_F, 24
.set R_G, 28
.set R_X, 32
.set R_S, 56
.set R_SIZE, 64
.set OP_CASE, 1                             ; mode, ticks, dimension, difficulty, darken, thunder, number; seed of the level's random
.set OP_MORE, 2                             ; the block x, y, z, kill, moon's phase, rules (1 mobs spawn, 2 spawners work), biome; first game time in x; world seed
.set OP_PLAYER, 3                           ; mode, number, omen (1 trial, 2 bad), its level; xyz
.set OP_BOX, 4                              ; two corners, state
.set OP_LIGHT, 5                            ; two corners, sky << 4 | block
.set OP_ENT, 6                              ; type; xyz
.set OP_SNBT, 7                             ; the block entity's data
.set OP_MOVE, 8                             ; tick; xyz
.set OP_USE, 9                              ; tick, item, count
.set OP_END, 10
.set MODE_SPAWNER, 0
.set MODE_TRIAL, 1
.set MODE_VAULT, 2
.set MAXMOB, 256
.set CX0, -4                                ; the chunks there are, both ways
.set CX1, 3

.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,mobs,4*MAXMOB,3      ; ids of what a trial spawner made and nobody killed
.zerofill __DATA,__bss,nmob,4,2
.zerofill __DATA,__bss,nmade,4,2            ; how many it made: their UUIDs
.zerofill __DATA,__bss,mode,4,2
.zerofill __DATA,__bss,tick,4,2
.zerofill __DATA,__bss,dark,4,2
.zerofill __DATA,__bss,biome,4,2
.zerofill __DATA,__bss,dirty,4,2            ; the data changed since it was last printed
.zerofill __DATA,__bss,file,8,3
.zerofill __DATA,__bss,theblock,8,3         ; BE*
.text

.macro SAY text                             ; printf with up to four values in x1-x4
    CSTR x0, "\text"
    bl say
.endm
say:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x1, x2, [sp, #16]
    stp x3, x4, [sp, #32]
    sub sp, sp, #32                         ; variadic arguments are on the stack
    stp x1, x2, [sp]
    stp x3, x4, [sp, #16]
    bl _printf
    add sp, sp, #32
    ldp x29, x30, [sp], #48
    ret
now:                                        ; "TICK "
    ADR x9, tick
    ldrsw x1, [x9]
    CSTR x0, "%ld "
    b say
.macro PLACE                                ; " x y z" of d0-d2 as bits
    fmov x1, d0
    fmov x2, d1
    fmov x3, d2
    CSTR x0, " %lx %lx %lx"
    bl say
.endm

; the hooks of level.s: a sound (LVL*, w1, d0-d2, s3, s4), a level event (LVL*, w1, w2-w4, w5)
heard:
    ENTER
    mov w21, w1
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    fmov s11, s3
    fmov s12, s4
    bl now
    mov w1, w21
    SAY "sound %ld"
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    PLACE
    fmov w1, s11
    fmov w2, s12
    SAY " %lx %lx\n"
    LEAVE
told:
    ENTER
    sxtw x21, w1
    sxtw x22, w2
    sxtw x23, w3
    sxtw x24, w4
    sxtw x25, w5
    bl now
    mov x1, x21
    mov x2, x22
    mov x3, x23
    mov x4, x24
    SAY "levent %ld %ld %ld %ld"
    mov x1, x25
    SAY " %ld\n"
    LEAVE
darkness:                                   ; FX_SKYDARKEN
    ADR x9, dark
    ldr w0, [x9]
    ret
biomeat:                                    ; _spawn_biome_fn
    ADR x9, biome
    ldr w0, [x9]
    ret

; ---------------------------------------------------------------- what the copy of trial.s calls instead

FN _tt_spawn_finalize_any
    ret
; (as tr_make): the mob gets its plain box and, from a trial spawner, the next UUID; the level's random stays as it was
FN _tt_tr_make
    ENTER 32
    mov x20, x0
    mov w22, w1
    add x21, x19, #LVL_RNG
    ldp q4, q5, [x21]
    stp q4, q5, [sp]
    bl tr_make
    ldp q4, q5, [sp]
    stp q4, q5, [x21]
    mov x23, x0
    cbz x0, 9f
    ADR x9, _ent_g
    ldr x9, [x9, #G_TYPES]
    ldr w10, [x20, #SD_TYPE]
    add x9, x9, x10, lsl #6
    ldp s0, s1, [x9, #ET_WIDTH]
    ADR x9, mode
    ldr w24, [x9]
    cmp w24, #MODE_TRIAL
    b.ne 1f
    ldr s2, [x20, #SD_SCALE]
    fmul s0, s0, s2
    fmul s1, s1, s2
1:  stp s0, s1, [x23, #EN_WIDTH]
    cmp w24, #MODE_TRIAL
    b.ne 2f
    ldr w9, [x23, #EN_FLAGS]        ; a baby is half as high, which counts for what hovers above it
    tst w9, #EF2_BABY
    fmov s2, #0.5
    fmul s2, s1, s2
    fcsel s1, s1, s2, eq
    str s1, [x23, #EN_HEIGHT]
    ADR x9, nmade
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    MOV64 x11, 0x100000000
    stp x11, x10, [x23, #EN_UUID]
    ADR x9, nmob
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    ADR x9, mobs
    ldr w11, [x23, #EN_ID]
    str w11, [x9, w10, uxtw #2]
2:  bl now
    ldr w1, [x23, #EN_TYPE]
    SAY "spawn %ld"
    ldp d0, d1, [x23, #EN_POS]
    ldr d2, [x23, #EN_POS+16]
    PLACE
    ldr w1, [x23, #EN_YAW]
    SAY " %lx\n"
9:  mov x0, x23
    LEAVE
FN _tt_pt_poof
    stp x29, x30, [sp, #-16]!
    bl now
    SAY "eevent 20\n"
    ldp x29, x30, [sp], #16
    ret
; (LVL*, w1 GE_, x2 EN*, .., d0-d2): only entity_place comes from trial.s
FN _tt_ge_post
    ENTER
    fcvtms w21, d0
    fcvtms w22, d1
    fcvtms w23, d2
    bl now
    sxtw x1, w21
    sxtw x2, w22
    sxtw x3, w23
    SAY "gevent minecraft:entity_place %ld %ld %ld\n"
    LEAVE
FN _tt_sp_delay
    stp x29, x30, [sp, #-16]!
    bl now
    SAY "bevent 1 0\n"
    ldp x29, x30, [sp], #16
    b sp_delay
; (as _spawn_fits) with the player far above
FN _tt_spawn_fits
    ADR x9, _ent_g
    ldr x9, [x9, #G_PLAYER]
    cbz x9, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr x10, [x9, #8]
    stp x9, x10, [sp, #16]
    MOV64 x10, 0x40c3880000000000   ; 10000.0
    str x10, [x9, #8]
    bl _spawn_fits
    ldp x9, x10, [sp, #16]
    str x10, [x9, #8]
    ldp x29, x30, [sp], #32
    ret
1:  b _spawn_fits
FN _tt_changed
    ADR x9, dirty
    mov w10, #1
    str w10, [x9]
    b _lvl_be_changed
; (as tr_hang: x0 const SK*, w1 ticks, d8-d10)
FN _tt_tr_hang
    ENTER
    mov x21, x0
    mov w22, w1
    bl now
    ldr w1, [x21, #SK_ITEM]
    SAY "ispawner %ld 1"
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    PLACE
    mov w1, w22
    SAY " %ld\n"
    mov x0, x21
    mov w1, w22
    bl tr_hang
    LEAVE
; (as tr_throw: x0 const SK*)
FN _tt_tr_throw
    ENTER
    mov x21, x0
    ADR x9, _ent_g
    ldr w22, [x9, #G_NEXTID]
    bl tr_throw
    add w0, w22, #1
    bl _ent_by_id
    cbz x0, 9f
    mov x22, x0
    bl now
    ldr w1, [x22, #EN_STACK+SK_ITEM]
    ldrsw x2, [x22, #EN_STACK+SK_COUNT]
    SAY "item %ld %ld"
    ldp d0, d1, [x22, #EN_POS]
    ldr d2, [x22, #EN_POS+16]
    PLACE
    ldp d0, d1, [x22, #EN_VEL]
    ldr d2, [x22, #EN_VEL+16]
    PLACE
    SAY "\n"
9:  LEAVE
FN _tt_vit_effect_remove
    ENTER
    mov x20, x0
    mov w21, w1
    bl now
    mov w1, w21
    SAY "effect remove %ld\n"
    mov x0, x20
    mov w1, w21
    bl _vit_effect_remove
    LEAVE
FN _tt_vit_effect_add
    ENTER
    mov x20, x0
    mov x21, x1
    bl now
    ldr w1, [x21, #EI_ID]
    ldrsw x2, [x21, #EI_DUR]
    ldrsw x3, [x21, #EI_AMP]
    SAY "effect add %ld %ld %ld\n"
    mov x0, x20
    mov x1, x21
    bl _vit_effect_add
    LEAVE

; ---------------------------------------------------------------- the cases

FN _main
    ENTER 32
    ldr x20, [x1, #8]                       ; argv[1]
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    cbnz w0, 99f
    bl _jm_init
    bl _sv_init
    cbnz w0, 99f
    mov x0, #0
    bl _bg_init
    bl _bd_reset                            ; the world's border as main.s sets it up
    bl _al_init
    bl _land_init
    ADR x9, _al_spawning
    str wzr, [x9]
    bl _ui_open                             ; _sv_enter clears the text fields of the screens
    bl _book_init
    ADR x0, pl
    ADR x1, _lvl_main
    bl _sv_enter
    ADR x9, _lvl_main
    mov w10, #1
    str w10, [x9, #LVL_AUTH]
    ADR x9, _lvl_hooks
    ADR x10, heard
    ADR x11, told
    stp x10, x11, [x9, #56]
    ADR x9, _blk_fx
    ADR x10, darkness
    str x10, [x9, #8*FX_SKYDARKEN]
    ADR x9, _spawn_biome_fn
    ADR x10, biomeat
    str x10, [x9]
    ADR x9, _lvl_sim                        ; everywhere is near enough
    str xzr, [x9]
    str xzr, [x9, #8]
    ; the file
    mov x0, x20
    CSTR x1, "rb"
    bl _fopen
    cbz x0, 99f
    mov x21, x0
    mov w0, #0x1000000
    bl _malloc
    mov x22, x0
    ADR x9, file
    str x0, [x9]
    mov x1, #1
    mov x2, #0x1000000
    mov x3, x21
    bl _fread
    mov x23, x22
1:  ldr w9, [x23, #R_OP]
    cmp w9, #OP_CASE
    b.ne 9f
    mov x0, #0
    bl _fflush
    bl _fork
    cbnz w0, 2f
    mov w0, #60
    bl _alarm
    mov x0, x23
    bl case
    mov x0, #0
    bl _fflush
    mov w0, #0
    bl __exit
2:  tbnz w0, #31, 99f
    str wzr, [sp]
    mov x1, sp
    mov w2, #0
    bl _waitpid
    ldr w1, [sp]
    cbz w1, 3f
    ldr w2, [x23, #R_G]
    SAY "# the case ended with %ld\n"
3:  ldr w9, [x23, #R_OP]
    add x23, x23, #R_SIZE
    cmp w9, #OP_END
    b.ne 3b
    b 1b
9:  mov w0, #0
    LEAVE
99: SAY "# could not start\n"
    mov w0, #1
    LEAVE

.macro RULE name, v
    CSTR x0, "\name"
    bl _rule_find
    ADR x9, _sv_rules
    str \v, [x9, w0, uxtw #2]
.endm
.macro TEXT x                               ; the text that the record's number \x stands for
    ADR x0, file
    ldr x0, [x0]
    add x0, x0, w\x, uxtw
.endm

; chunks(): empty ones in full daylight
chunks:
    ENTER
    mov w19, #CX0
1:  mov w20, #CX0
2:  mov w0, w19
    mov w1, w20
    bl _chunk_new
    mov x21, x0
    bl _world_insert
    mov w9, #CS_LIT
    str w9, [x21, #CH_STATE]
    MOV32 x0, CH_LIGHT
    add x0, x0, x21
    mov w1, #0xf0
    MOV32 x2, WORLD_H*256
    bl _memset
    add w20, w20, #1
    cmp w20, #CX1
    b.le 2b
    add w19, w19, #1
    cmp w19, #CX1
    b.le 1b
    LEAVE

; box(x0 record): every cell of it is a block or has a light
box:
    ENTER
    mov x19, x0
    ldr w21, [x19, #R_A]
1:  ldr w22, [x19, #R_B]
2:  ldr w23, [x19, #R_C]
3:  ldr w9, [x19, #R_OP]
    cmp w9, #OP_LIGHT
    b.eq 4f
    ADR x0, _lvl_main
    mov w1, w21
    mov w2, w22
    mov w3, w23
    ldr w4, [x19, #R_G]
    mov w5, #0
    bl _lvl_raw_set
    b 5f
4:  ADR x0, _lvl_main
    asr w1, w21, #4
    asr w2, w23, #4
    bl _lvl_chunk
    cbz x0, 5f
    MOV32 x9, CH_LIGHT
    add x0, x0, x9
    and w9, w21, #15
    ubfiz w10, w23, #4, #4
    orr w9, w9, w10
    add w10, w22, #64
    add w9, w9, w10, lsl #8
    ldr w10, [x19, #R_G]
    strb w10, [x0, w9, uxtw]
5:  add w23, w23, #1
    ldr w9, [x19, #R_F]
    cmp w23, w9
    b.le 3b
    add w22, w22, #1
    ldr w9, [x19, #R_E]
    cmp w22, w9
    b.le 2b
    add w21, w21, #1
    ldr w9, [x19, #R_D]
    cmp w21, w9
    b.le 1b
    LEAVE

; ent(x0 record): an entity that stands there already. In peaceful there are no monsters
ent:
    ENTER
    mov x19, x0
    ldr w9, [x19, #R_A]
    TEXT 9
    bl _ent_find
    tbnz w0, #31, 9f
    mov w20, w0
    bl _spawn_species
    ldr w9, [x0, #SP_FLAGS_]
    ADR x10, _lvl_main
    ldr w10, [x10, #LVL_DIFFICULTY]
    cbnz w10, 1f
    tst w9, #SPF_HOSTILE
    b.ne 9f
1:  ldp d0, d1, [x19, #R_X]
    ldr d2, [x19, #R_X+16]
    CSTR x0, "minecraft:shulker"
    ADR x9, shulker
    ldr w9, [x9]
    cmp w9, w20
    b.ne 2f
    fmov d3, #0.5                           ; one sits in the middle of its block (spawner.rs entity_position)
    frintm d0, d0
    fadd d0, d0, d3
    fadd d1, d1, d3
    frintm d1, d1
    frintm d2, d2
    fadd d2, d2, d3
2:  ADR x0, _lvl_main
    mov w1, w20
    bl _ent_spawn
    cbz x0, 9f
    ADR x9, _ent_g
    ldr x9, [x9, #G_TYPES]
    add x9, x9, x20, lsl #6
    ldp s0, s1, [x9, #ET_WIDTH]
    stp s0, s1, [x0, #EN_WIDTH]
9:  LEAVE
.zerofill __DATA,__bss,shulker,4,2

; player(x0 record)
player:
    ENTER EI_SIZE
    mov x19, x0
    ADR x20, pl
    mov x0, x20
    ldp d0, d1, [x19, #R_X]
    ldr d2, [x19, #R_X+16]
    bl _player_init
    ldp w9, w10, [x19, #R_A]
    str w9, [x20, #PL_MODE]
    ADR x11, _passive_player_uuid
    stp xzr, x10, [x11]
    ADR x11, _ent_g
    ADR x12, _sv_vit
    stp x20, x12, [x11, #G_PLAYER]
    ADR x12, _lvl_main
    str x12, [x11, #G_PLEVEL]
    mov w12, #EPF_CREATIVE
    cmp w9, #GM_CREATIVE
    csel w12, w12, wzr, eq
    mov w13, #EPF_SPECTATOR
    cmp w9, #GM_SPECTATOR
    csel w12, w13, w12, eq
    str w12, [x11, #G_PFLAGS]
    ldr w9, [x19, #R_C]
    cbz w9, 9f
    CSTR x0, "minecraft:trial_omen"
    CSTR x10, "minecraft:bad_omen"
    cmp w9, #1
    csel x0, x0, x10, eq
    bl _eff_find
    ldr w9, [x19, #R_D]
    stp w0, w9, [sp]
    mov w9, #30000
    mov w10, #6
    stp w9, w10, [sp, #EI_DUR]
    ADR x0, _sv_vit
    mov x1, sp
    bl _vit_effect_add
9:  LEAVE

; data(x0 record): what the block entity was saved with
data:
    ENTER NW_SIZE
    mov x19, x0
    ldr w1, [x19, #R_A]
    mov x0, sp
    bl _nbtw_init
    ldr w9, [x19, #R_A]
    TEXT 9
    mov x1, sp
    bl _snbt_compound
    cbnz w0, 1f
    SAY "# cannot read its data\n"
    b 9f
1:  mov x0, sp
    bl tr_nwblob
    ADR x9, theblock
    ldr x9, [x9]
    cbz x9, 8f
    str x0, [x9, #BE_RAW]
    b 9f
8:  SAY "# there is no block entity\n"
9:  LEAVE

; raw(): the block entity's saved data in hex, brought up to date
raw:
    ENTER
    ADR x9, theblock
    ldr x20, [x9]
    mov x0, x20
    bl _trial_be_save
    ldr x20, [x20, #BE_RAW]
    cbz x20, 9f
    ldr w21, [x20], #8
1:  cbz w21, 9f
    ldrb w1, [x20], #1
    SAY "%02lx"
    sub w21, w21, #1
    b 1b
9:  LEAVE
; changes(): what has to be printed when its data changed since the last time
changes:
    ENTER
    ADR x9, dirty
    ldr w10, [x9]
    cbz w10, 9f
    str wzr, [x9]
    bl now
    SAY "changed "
    ADR x9, mode
    ldr w9, [x9]
    cmp w9, #MODE_VAULT
    b.ne 1f
    bl raw
1:  SAY "\n"
9:  LEAVE
; thestate(x0 OP_MORE) -> w0 the block that stands there
thestate:
    ldp w1, w2, [x0, #R_A]
    ldr w3, [x0, #R_C]
    ADR x0, _lvl_main
    b _lvl_get

; case(x0 its first record)
case:
    ENTER
    mov x19, x0
    add x20, x19, #R_SIZE                   ; OP_MORE
    ldr w1, [x19, #R_G]
    SAY "== %ld\n"
    ADR x21, _lvl_main
    ldr w9, [x19, #R_A]
    ADR x10, mode
    str w9, [x10]
    mov x0, x21
    ldr w1, [x19, #R_C]
    bl _dim_set
    cbz w0, 1f
    SAY "# no such dimension\n"
1:  bl chunks
    ldr w9, [x19, #R_D]
    str w9, [x21, #LVL_DIFFICULTY]
    ldr w9, [x19, #R_E]
    ADR x10, dark
    str w9, [x10]
    ADR x10, _spawn_env
    str w9, [x10, #SE_DARKEN]
    mov w9, #63
    stp w9, w9, [x10, #SE_SEA]
    str w9, [x10, #SE_SEA+8]
    ldr w9, [x19, #R_F]
    scvtf s0, w9
    stp s0, s0, [x21, #LVL_RAIN]
    ldrsw x9, [x20, #R_E]
    mov x10, #24000
    mul x9, x9, x10
    str x9, [x21, #LVL_DAYTIME]
    ldr x1, [x20, #R_S]
    str x1, [x21, #LVL_SEED]
    bl _sv_seqs
    ldr x1, [x20, #R_S]
    bl _loot_seq_init
    ldr w9, [x20, #R_G]
    TEXT 9
    bl _biome_find
    ADR x9, biome
    str w0, [x9]
    ldr w22, [x20, #R_F]
    and w23, w22, #1
    RULE spawn_mobs, w23
    ubfx w23, w22, #1, #1
    RULE spawner_blocks_work, w23
    CSTR x0, "minecraft:shulker"
    bl _ent_find
    ADR x9, shulker
    str w0, [x9]
    ADR x9, _ent_g                          ; nobody is there yet
    str xzr, [x9, #G_PLAYER]
    str xzr, [x9, #G_PLEVEL]
    ; the scene
    mov x22, x20
2:  add x22, x22, #R_SIZE
    ldr w9, [x22, #R_OP]
    cmp w9, #OP_END
    b.eq 5f
    mov x0, x22
    cmp w9, #OP_BOX
    b.eq 21f
    cmp w9, #OP_LIGHT
    b.ne 22f
21: bl box
    b 2b
22: cmp w9, #OP_ENT
    b.ne 23f
    bl ent
    b 2b
23: cmp w9, #OP_PLAYER
    b.ne 24f
    bl player
    b 2b
24: cmp w9, #OP_SNBT
    b.ne 2b
    ldp w1, w2, [x20, #R_A]
    ldr w3, [x20, #R_C]
    mov x0, x21
    bl _lvl_be
    ADR x9, theblock
    str x0, [x9]
    mov x0, x22
    bl data
    b 2b
5:  ADR x9, theblock
    ldr x9, [x9]
    cbz x9, 9f
    add x0, x21, #LVL_RNG
    ldr x1, [x19, #R_S]
    bl _lr_seed
    ldr d0, [x20, #R_X]
    fcvtzs x24, d0                          ; the first game time
    mov w23, #0
6:  ldr w9, [x19, #R_B]
    cmp w23, w9
    b.ge 8f
    ADR x9, tick
    str w23, [x9]
    add x9, x24, w23, uxtw
    str x9, [x21, #LVL_TIME]
    mov x0, x19
    mov x1, x20
    bl step
    add w23, w23, #1
    b 6b
8:  mov x0, x20
    bl thestate
    mov w1, w0
    SAY "end %ld "
    bl raw
    add x0, x21, #LVL_RNG
    mov w1, #1000
    bl _lr_bound
    mov w1, w0
    SAY "\nnext %ld\n"
9:  LEAVE

; step(x0 OP_CASE, x1 OP_MORE): one tick
step:
    ENTER SK_SIZE
    mov x19, x0
    mov x20, x1
    ADR x9, tick
    ldr w23, [x9]
    mov x0, x20
    bl thestate
    mov w24, w0
    mov x22, x20                            ; whom moves, who has a key
1:  add x22, x22, #R_SIZE
    ldp w9, w10, [x22, #R_OP]
    cmp w9, #OP_END
    b.eq 4f
    cmp w9, #OP_MOVE
    ccmp w10, w23, #0, eq
    b.ne 2f
    ADR x9, pl
    ldp d0, d1, [x22, #R_X]
    ldr d2, [x22, #R_X+16]
    stp d0, d1, [x9, #PL_POS]
    str d2, [x9, #PL_POS+16]
2:  b 1b
4:  mov x22, x20
5:  add x22, x22, #R_SIZE
    ldp w9, w10, [x22, #R_OP]
    cmp w9, #OP_END
    b.eq 7f
    cmp w9, #OP_USE
    ccmp w10, w23, #0, eq
    b.ne 5b
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    ldr w9, [x22, #R_B]
    TEXT 9
    bl _item_find
    ldr w9, [x22, #R_C]
    stp w0, w9, [sp]
    ADR x0, _lvl_main
    ldp w1, w2, [x20, #R_A]
    ldr w3, [x20, #R_C]
    mov x4, sp
    bl _trial_use_vault
    mov w25, w0
    bl changes
    mov x0, x20
    mov w1, w24
    bl state
    mov w24, w0
    ldr w9, [sp, #SK_COUNT]
    cmp w25, #0
    csel w10, w25, wzr, gt
    ADR x11, pl
    ldr w11, [x11, #PL_MODE]
    cmp w11, #GM_CREATIVE
    csel w10, wzr, w10, eq
    sub w26, w9, w10
    bl now
    CSTR x1, "ok"
    CSTR x2, "pass"
    cmn w25, #1
    csel x1, x2, x1, eq
    sxtw x2, w26
    SAY "use %s %ld\n"
    b 5b
7:  ADR x0, theblock
    ldr x0, [x0]
    CKCALL _trial_be_tick
    bl changes
    mov x0, x20
    mov w1, w24
    bl state
    ldr w9, [x20, #R_D]                     ; every so many ticks all its mobs die
    cbz w9, 9f
    add w10, w23, #1
    udiv w11, w10, w9
    msub w10, w11, w9, w10
    cbnz w10, 9f
    mov w25, #0
    ADR x26, nmob
    ldr w27, [x26]
    str wzr, [x26]
    ADR x26, mobs
8:  cbz w27, 81f
    sub w27, w27, #1
    ldr w0, [x26], #4
    bl _ent_by_id
    cbz x0, 8b
    bl _ent_remove
    add w25, w25, #1
    b 8b
81: cbz w25, 9f
    bl now
    mov w1, w25
    SAY "kill %ld\n"
9:  LEAVE
; state(x0 OP_MORE, w1 what it was) -> w0 the block now, printed when it is another one
state:
    ENTER
    mov w20, w1
    bl thestate
    cmp w0, w20
    b.eq 1f
    mov w20, w0
    bl now
    mov w1, w20
    SAY "state %ld\n"
1:  mov w0, w20
    LEAVE
