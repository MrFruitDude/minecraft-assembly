; sculk.s against Horizon's own recorder (docs/oracle/sculk.md): plays the scenarios that test/sculk_cases.py wrote, on the
; real modules of the game, and prints the state after every tick as numbers. sculk_cases.py compares them with
; build/fixtures2/sculk.txt. Run by build/t_sculk/run.sh.
;   t_sculk CASES > TRACE
; One process per scenario (fork), so nothing is left over from the one before. The scenes are moved by 8 blocks to the east
; and south, so that all their block entities are in one chunk: ours tick chunk by chunk, Horizon's in the order they were
; placed, wherever they are.
.include "test.inc"
.include "parity.inc"
.include "blk.inc"
.include "ge.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
; sculk.s
.set VI_POS, 0
.set VI_EV, 24
.set VI_DIST, 28
.set VI_SRC, 32
.set VI_OWN, 40
.set VI_SIZE, 80
.set SC_CUR, 0
.set SC_SEL, VI_SIZE
.set SC_TICK, 2*VI_SIZE
.set SC_TRAVEL, SC_TICK+8
.set BS_PTR, 64
.set CU_SIZE, 24
.set CL_CU, 8
; a record of the case file, 64 bytes (sculk_cases.py)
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
.set G_SEED, 296                        ; entity.s
.set OP_CASE, 1                     ; ticks, difficulty, wardens, mode, sneaks, warning level or -1; xyz of the player, seed
.set OP_BLOCK, 2                    ; x, y, z, state
.set OP_CMD, 3                      ; the text is at that offset of the file
.set OP_MOB, 4                      ; the same, a /summon; then its seed
.set OP_WATCH, 5
.set OP_REGION, 6                   ; two corners
.set OP_AT, 7                       ; tick, what, ...
.set OP_END, 8
.set AT_EVENT, 0                    ; GE_, who (-1 none, -2 the player, else the number of a mob), state or -1, xyz
.set AT_KILL, 1                     ; mob; s: damage in x
.set AT_IGNITE, 2
.set AT_ATE, 3
.set AT_SET, 4                      ; x, y, z, state
.set MAXMOB, 32
.set MAXCELL, 65536

.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,mobs,4*MAXMOB,3      ; i32 network ids by number
.zerofill __DATA,__bss,nmob,4,2
.zerofill __DATA,__bss,named,4,2            ; how many entities have a name in Horizon's trace: they give the new ones' seeds
.zerofill __DATA,__bss,topid,4,2            ; the highest id that was printed
.zerofill __DATA,__bss,nextid,4,2
.zerofill __DATA,__bss,tick,4,2
.zerofill __DATA,__bss,quiet,4,2            ; 1 = sounds and level events are not printed
.zerofill __DATA,__bss,file,8,3
.zerofill __DATA,__bss,cells,4*MAXCELL,4    ; states of the regions as they were printed
.text

.macro CMD text
    CSTR x0, "\text"
    CKCALL _gc_line
.endm
.macro SAY text                             ; printf with up to four values in x1-x4
    CSTR x0, "\text"
    bl say
.endm
say:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x1, x2, [sp, #16]
    stp x3, x4, [sp, #32]
    ; variadic arguments are on the stack
    sub sp, sp, #32
    stp x1, x2, [sp]
    stp x3, x4, [sp, #16]
    bl _printf
    add sp, sp, #32
    ldp x29, x30, [sp], #48
    ret

; the hooks of level.s: a sound (LVL*, w1, d0-d2, s3, s4), a level event (LVL*, w1, w2-w4, w5)
heard:
    ADR x9, quiet
    ldr w9, [x9]
    cbnz w9, 1f
    ENTER
    fmov s8, s3
    fmov s9, s4
    fcvtms w21, d0
    fcvtms w22, d1
    fcvtms w23, d2
    sxtw x2, w1
    ADR x9, tick
    ldrsw x1, [x9]
    sxtw x3, w21
    sxtw x4, w22
    SAY "%ld sound %ld %ld %ld"
    sxtw x1, w23
    fmov w2, s8
    fmov w3, s9
    SAY " %ld %lx %lx\n"
    LEAVE
1:  ret
told:
    ADR x9, quiet
    ldr w9, [x9]
    cbnz w9, 1f
    ENTER
    sxtw x21, w4
    sxtw x22, w5
    sxtw x4, w3
    sxtw x3, w2
    sxtw x2, w1
    ADR x9, tick
    ldrsw x1, [x9]
    SAY "%ld level %ld %ld %ld"
    mov x1, x21
    mov x2, x22
    SAY " %ld %ld\n"
    LEAVE
1:  ret
wrong:                                      ; (cstr, w1 rgb): what a command complains about
    MOV32 w9, 0xff5555
    cmp w1, w9
    b.ne 1f
    mov x1, x0
    CSTR x0, "# chat: %s\n"
    b say
1:  ret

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
    bl _ui_open
    bl _book_init
    ADR x0, pl
    ADR x1, _lvl_main
    bl _sv_enter
    ADR x9, _lvl_main
    mov w10, #1
    str w10, [x9, #LVL_AUTH]
    bl world
    bl _gc_init
    ADR x9, _save_ws
    mov w10, #1
    str w10, [x9, #WS_COMMANDS]
    ADR x9, _gc_say_fn
    ADR x10, wrong
    str x10, [x9]
    ADR x0, pl
    ADR x1, _lvl_main
    bl _gc_enter
    ADR x0, pl
    bl _gm_enter
    ADR x9, _lvl_hooks
    ADR x10, heard
    ADR x11, told
    stp x10, x11, [x9, #56]
    ADR x19, nomob
    CSTR x0, "minecraft:entity_type"
    CSTR x1, "minecraft:item"
    bl _reg_find
    str w0, [x19]
    CSTR x0, "minecraft:entity_type"
    CSTR x1, "minecraft:snowball"
    bl _reg_find
    str w0, [x19, #4]
    CSTR x0, "minecraft:entity_type"
    CSTR x1, "minecraft:experience_orb"
    bl _reg_find
    str w0, [x19, #8]
    ; creatures the game does not have yet are worth their experience here, or the catalysts have nothing to spread
.irp n, endermite, vex
    CSTR x0, "minecraft:entity_type"
    CSTR x1, "minecraft:\n"
    bl _reg_find
    mov w21, w0
    bl _animal_ops_of
    cbnz x0, 1f
    mov w0, w21
    ADR x1, three_ops
    bl _animal_ops_set
1:
.endr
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
    SAY "# the scenario ended with %ld\n"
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

three:
    mov w0, #3
    ret
.section __DATA,__data
.p2align 3
three_ops:                                  ; animal_land_ops.s AO_*: only AO_XP
    .space 32
    .quad three
    .space 40
.text

; world(): chunks 28..37, -4..5, lit, with bedrock, two of dirt and grass at the bottom (sculk_fixture_reset)
world:
    ENTER 16
    CSTR x0, "minecraft:bedrock"
    bl _st_find
    str w0, [sp]
    CSTR x0, "minecraft:dirt"
    bl _st_find
    stp w0, w0, [sp, #4]
    CSTR x0, "minecraft:grass_block"
    bl _st_find
    str w0, [sp, #12]
    mov w19, #28
1:  mov w20, #-4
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
    mov w22, #0                             ; x | z<<4 | layer<<8
3:  ADR x0, _lvl_main
    and w9, w22, #15
    add w1, w9, w19, lsl #4
    lsr w10, w22, #8
    mov x11, sp
    ldr w4, [x11, w10, uxtw #2]
    sub w2, w10, #64
    ubfx w9, w22, #4, #4
    add w3, w9, w20, lsl #4
    bl _lvl_raw_set
    add w22, w22, #1
    cmp w22, #1024
    b.ne 3b
    mov x0, x21
    bl _chunk_rescan
    add w20, w20, #1
    cmp w20, #5
    b.le 2b
    add w19, w19, #1
    cmp w19, #37
    b.le 1b
    LEAVE

.macro RULE name, v
    CSTR x0, "\name"
    bl _rule_find
    ADR x9, _sv_rules
    mov w10, \v
    str w10, [x9, w0, uxtw #2]
.endm

; case(x0 its first record): sculk_scenario
case:
    ENTER
    mov x19, x0
    ldr w1, [x19, #R_G]
    SAY "== %ld\n"
    ADR x9, quiet
    mov w10, #1
    str w10, [x9]
    ; what a mob draws in the tick it appears, before fresh() seeds it: with the seed of the process a warden looks for prey
    ; at once in one of 20 runs and sniffs, which is a draw from the level's random that the recording does not have
    ADR x9, _ent_g
    mov x10, #1
    str x10, [x9, #G_SEED]
    RULE random_tick_speed, #0
    ADR x9, _lvl_randomticks                ; the command would tell level.s
    str wzr, [x9]
    RULE spawn_mobs, #0
    RULE spawn_monsters, #0
    RULE advance_time, #0
    RULE advance_weather, #0
    ldr w20, [x19, #R_C]
    RULE spawn_wardens, w20
    ADR x20, pl
    ldp d0, d1, [x19, #R_X]
    ldr d2, [x19, #R_X+16]
    mov x0, x20
    bl _player_init
    ldp d0, d1, [x19, #R_X]
    ldr d2, [x19, #R_X+16]
    stp d0, d1, [x20, #PL_POS]
    str d2, [x20, #PL_POS+16]
    stp d0, d1, [x20, #PL_PREV]
    str d2, [x20, #PL_PREV+16]
    ldr w9, [x19, #R_D]
    str w9, [x20, #PL_MODE]
    ldr w9, [x19, #R_E]
    ldr w10, [x20, #PL_FLAGS]
    mov w11, #PF_SNEAK
    cmp w9, #0
    csel w11, w11, wzr, ne
    orr w10, w10, w11
    str w10, [x20, #PL_FLAGS]
    ADR x9, _lvl_main
    mov x10, #1000
    str x10, [x9, #LVL_TIME]
    ldr w9, [x19, #R_F]
    tbnz w9, #31, 1f
    ADR x10, _sculk_warn
    str w9, [x10]
1:  ; the scene
    mov x21, x19
2:  add x21, x21, #R_SIZE
    ldr w9, [x21, #R_OP]
    cmp w9, #OP_BLOCK
    b.eq 3f
    cmp w9, #OP_CMD
    b.eq 4f
    cmp w9, #OP_MOB
    b.eq 5f
    cmp w9, #OP_END
    b.ne 2b
    b 6f
3:  ADR x0, _lvl_main
    ldp w1, w2, [x21, #R_A]
    ldp w3, w4, [x21, #R_C]
    mov w5, #(2|16)
    CKCALL _lvl_set
    b 2b
4:  ldr w9, [x21, #R_A]
    ADR x0, file
    ldr x0, [x0]
    add x0, x0, x9
    CKCALL _gc_line
    b 2b
5:  ldr w9, [x21, #R_A]
    ADR x0, file
    ldr x0, [x0]
    add x0, x0, x9
    CKCALL _gc_line
    bl newest
    cbz x0, 2b
    ldr w9, [x0, #EN_ID]
    ADR x10, nmob
    ldr w11, [x10]
    ADR x12, mobs
    str w9, [x12, w11, uxtw #2]
    add w11, w11, #1
    str w11, [x10]
    ADR x10, topid
    str w9, [x10]
    add x0, x0, #EN_RNG
    ldr x1, [x21, #R_S]
    bl _lr_seed
    b 2b
6:  ADR x9, nmob
    ldr w9, [x9]
    ADR x10, named
    str w9, [x10]
    mov w20, #0                             ; which entity has which number
7:  ADR x9, nmob
    ldr w9, [x9]
    cmp w20, w9
    b.hs 8f
    ADR x9, mobs
    ldrsw x2, [x9, w20, uxtw #2]
    mov w1, w20
    SAY "mob %ld %ld\n"
    add w20, w20, #1
    b 7b
8:  ADR x0, _lvl_main
    add x0, x0, #LVL_RNG
    ldr x1, [x19, #R_S]
    bl _lr_seed
    ADR x9, quiet
    str wzr, [x9]
    mov x0, x19
    mov w1, #1
    bl region
    mov w20, #0
9:  ADR x9, tick
    str w20, [x9]
    cbz w20, 10f
    mov x0, x19
    mov w1, w20
    bl step
10: mov x0, x19
    mov w1, w20
    bl show
    add w20, w20, #1
    ldr w9, [x19, #R_A]
    cmp w20, w9
    b.le 9b
    LEAVE

; newest() -> x0 the entity with the highest id, 0 none
newest:
    ENTER 16
    stp xzr, xzr, [sp]
    ADR x0, _lvl_main
    ADR x1, 1f
    mov x2, sp
    bl _ent_each
    ldr x0, [sp]
    LEAVE
1:  ldr x9, [x1]
    cbz x9, 2f
    ldr w10, [x9, #EN_ID]
    ldr w11, [x0, #EN_ID]
    cmp w11, w10
    b.le 3f
2:  str x0, [x1]
3:  ret

; step(x0 case, w1 tick): sculk_fixture_tick
step:
    ENTER
    mov x19, x0
    mov w20, w1
    ADR x0, _lvl_main
    ldr x9, [x0, #LVL_TIME]
    add x9, x9, #1
    str x9, [x0, #LVL_TIME]
    bl _lvl_tick
    ADR x0, _lvl_main
    CKCALL _bg_tick
    mov x21, x19
1:  add x21, x21, #R_SIZE
    ldr w9, [x21, #R_OP]
    cmp w9, #OP_END
    b.eq 8f
    cmp w9, #OP_AT
    b.ne 1b
    ldp w9, w10, [x21, #R_A]
    cmp w9, w20
    b.ne 1b
    cmp w10, #AT_SET
    b.eq 5f
    cbnz w10, 3f
    ; an event
    ldr w22, [x21, #R_D]
    mov x2, #0
    cmn w22, #1
    b.eq 2f
    mov x2, #1
    cmn w22, #2
    b.eq 2f
    mov w0, w22
    bl mob
    mov x2, x0
2:  ADR x0, _lvl_main
    ldr w1, [x21, #R_C]
    mov x3, #0
    ldr w4, [x21, #R_E]
    ldp d0, d1, [x21, #R_X]
    ldr d2, [x21, #R_X+16]
    CKCALL _ge_post
    b 1b
3:  mov w22, w10
    ldr w0, [x21, #R_C]
    bl mob
    cbz x0, 1b
    mov x23, x0
    cmp w22, #AT_IGNITE
    b.eq 4f
    b.hi 41f
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:player_attack"
    bl _reg_find
    mov w1, w0
    mov x0, x23
    ldr d0, [x21, #R_X]
    fcvt s0, d0
    mov x2, #1
    CKCALL _ent_hurt
    b 1b
4:  ldr w9, [x23, #EN_DATA0+8]              ; hostile.s HDF_IGNITED
    orr w9, w9, #2
    str w9, [x23, #EN_DATA0+8]
    b 1b
41: mov x0, x23
    CKCALL _passive_ate
    b 1b
5:  ADR x0, _lvl_main
    ldp w1, w2, [x21, #R_C]
    ldp w3, w4, [x21, #R_E]
    mov w5, #UPD_ALL
    CKCALL _lvl_set
    b 1b
8:  bl fresh                                ; a warden of the block ticks moves in this tick already
    bl dark
    mov x22, x0
    cbz x0, 9f
    ldr w9, [x0, #EI_DUR]
    add w9, w9, #1
    str w9, [x0, #EI_DUR]
9:  CKCALL _sv_tick
    LEAVE
; dark() -> x0 the player's darkness or 0
dark:
    ENTER
    ADR x19, darkid
    ldr w0, [x19]
    cbnz w0, 1f
    CSTR x0, "minecraft:mob_effect"
    CSTR x1, "minecraft:darkness"
    bl _reg_find
    str w0, [x19]
1:  ADR x9, _sv_vit
    ldr w10, [x9, #VT_NEFF]
    add x9, x9, #VT_EFF
2:  cbz w10, 4f
    ldr w11, [x9, #EI_ID]
    cmp w11, w0
    b.eq 3f
    add x9, x9, #EI_SIZE
    sub w10, w10, #1
    b 2b
3:  mov x0, x9
    LEAVE
4:  mov x0, #0
    LEAVE
mob:                                        ; (w0 number) -> x0 EN* or 0
    ADR x9, mobs
    ldr w0, [x9, w0, uxtw #2]
    b _ent_by_id

; fresh(): what appeared since the last call, by id: printed, and its random seeded as sculk_fixture.rs does
fresh:
    ENTER 16
1:  ADR x9, topid
    ldr w9, [x9]
    stp xzr, x9, [sp]
    ADR x0, _lvl_main
    ADR x1, above
    mov x2, sp
    bl _ent_each
    ldr x19, [sp]
    cbz x19, 9f
    ldr w20, [x19, #EN_ID]
    ADR x9, topid
    str w20, [x9]
    ADR x9, named
    ldr w10, [x9]
    ADR x11, tick
    ldr w12, [x11]
    ldr w11, [x19, #EN_TYPE]
    ADR x9, _ent_g
    ldr x9, [x9, #G_TYPES]
    add x9, x9, x11, lsl #6
    ldr w0, [x9, #ET_NAME]
    bl _pack_str
    mov x2, x0
    ADR x9, tick
    ldrsw x1, [x9]
    ldrsw x3, [x19, #EN_ID]
    ldr w4, [x19, #EN_DATA0]
    SAY "%ld new %s %ld %ld"
    ldp x1, x2, [x19, #EN_POS]
    ldr x3, [x19, #EN_POS+16]
    SAY " %lx %lx %lx\n"
    ldr w9, [x19, #EN_TYPE]
    ADR x10, nomob
    ldr w10, [x10, #8]
    cmp w9, w10
    b.eq 1b
    ADR x9, named
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    add x0, x19, #EN_RNG
    mov w1, #0x5eed
    add w1, w1, w10
    bl _lr_seed
    b 1b
9:  LEAVE
above:                                      ; the lowest id over the one in ctx+8; no items: what drops hangs on the world's seed
    ldr w9, [x0, #EN_TYPE]
    ADR x10, nomob
    ldp w11, w12, [x10]
    cmp w9, w11
    ccmp w9, w12, #4, ne
    b.eq 2f
    ldr w9, [x0, #EN_ID]
    ldr w10, [x1, #8]
    cmp w9, w10
    b.le 2f
    ldr x11, [x1]
    cbz x11, 1f
    ldr w11, [x11, #EN_ID]
    cmp w9, w11
    b.ge 2f
1:  str x0, [x1]
2:  ret

; info(x0 VI*): event+1 distance x y z source, owner; of an entity that is gone 0
info:
    ENTER
    mov x19, x0
    ldrsw x1, [x19, #VI_EV]
    cbz x1, 9f
    ldr w2, [x19, #VI_DIST]
    ldp x3, x4, [x19, #VI_POS]
    SAY " %ld %lx %lx %lx"
    mov x0, x19
    add x0, x0, #VI_SRC
    bl who
    mov x21, x0
    add x0, x19, #VI_OWN
    bl who
    mov x3, x0
    mov x2, x21
    ldr x1, [x19, #VI_POS+16]
    SAY " %lx %ld %ld"
    LEAVE
9:  SAY " 0"
    LEAVE
who:                                        ; ({u32 SRC_, i32 id}*) -> x0 0 nobody, -1 the player, else the id
    ldp w9, w10, [x0]
    cbz w9, 1f
    cmp w9, #1
    b.ne 2f
    mov x0, #-1
    ret
1:  mov x0, #0
    ret
2:  stp x29, x30, [sp, #-32]!
    str w10, [sp, #16]
    mov w0, w10
    bl _ent_by_id
    cbz x0, 3f
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    mov x0, #0
    b.ne 3f
    ldrsw x0, [sp, #16]
3:  ldp x29, x30, [sp], #32
    ret

; show(x0 case, w1 tick): what there is after a tick
show:
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x19
1:  add x21, x21, #R_SIZE
    ldr w9, [x21, #R_OP]
    cmp w9, #OP_END
    b.eq 5f
    cmp w9, #OP_WATCH
    b.ne 1b
    ADR x0, _lvl_main
    ldp w1, w2, [x21, #R_A]
    ldr w3, [x21, #R_C]
    bl _lvl_get
    mov w22, w0
    mov w1, w20
    ldrsw x2, [x21, #R_A]
    ldrsw x3, [x21, #R_B]
    ldrsw x4, [x21, #R_C]
    SAY "%ld blk %ld %ld %ld"
    mov w1, w22
    SAY " %ld"
    ADR x0, _lvl_main
    ldp w1, w2, [x21, #R_A]
    ldr w3, [x21, #R_C]
    bl _lvl_be
    cbz x0, 4f
    mov x23, x0
    ldr x24, [x23, #BS_PTR]
    CSTR x0, "minecraft:sculk_catalyst"
    bl _blk_find
    ADR x28, _bx
    BLKOF w9, w22
    cmp w9, w0
    b.eq 2f
    BISA w22, SculkSensor, 13f
    BISA w22, CalibratedSculkSensor, 13f
    BISA w22, SculkShrieker, 13f
    b 4f                                    ; a comparator
13: ldrsw x1, [x23, #BE_VIBFREQ]            ; a shrieker's warning level is there too
    mov x2, #0
    cbz x24, 11f
    ldrsw x2, [x24, #SC_TRAVEL]
11: SAY " v %ld %ld"
    cbz x24, 12f
    mov x0, x24
    bl info
    add x0, x24, #SC_SEL
    bl info
    ldr x1, [x24, #SC_TICK]
    SAY " %ld"
    b 4f
12: SAY " 0 0 0"
    b 4f
2:  mov w25, #0
    cbz x24, 21f
    ldr w25, [x24]
21: mov w1, w25
    SAY " c %ld"
    add x24, x24, #CL_CU
3:  cbz w25, 4f
    ldr x9, [x24]
    UNP x9
    sxtw x1, w1
    sxtw x2, w2
    sxtw x3, w3
    ldrsw x4, [x24, #8]
    SAY " %ld,%ld,%ld,%ld"
    ldrsw x1, [x24, #12]
    ldrsw x2, [x24, #16]
    ldrsw x3, [x24, #20]
    SAY ",%ld,%ld,%ld"
    add x24, x24, #CU_SIZE
    sub w25, w25, #1
    b 3b
4:  SAY "\n"
    b 1b
5:  mov x0, x19
    mov w1, #0
    bl region
    ; the player: warning level, cooldown, ticks of darkness
    bl dark
    mov x4, #-1
    cbz x0, 8f
    ldrsw x4, [x0, #EI_DUR]
8:  ADR x9, _sculk_warn
    ldrsw x2, [x9]
    ldrsw x3, [x9, #8]
    mov w1, w20
    SAY "%ld warn %ld %ld dark %ld\n"
    bl fresh
    ADR x9, _lvl_main
    ldr x2, [x9, #LVL_RNG+LR_STATE]
    mov w1, w20
    SAY "%ld rng %lx\n"
    LEAVE
.zerofill __DATA,__bss,darkid,4,2

.zerofill __DATA,__bss,nomob,12,2           ; the types item, snowball; then the orb's: it gets no number

; region(x0 case, w1 1 = only remember): the cells that are not what they were
region:
    ENTER
    mov x19, x0
    mov w20, w1
    ADR x28, cells
1:  add x19, x19, #R_SIZE
    ldr w9, [x19, #R_OP]
    cmp w9, #OP_END
    b.eq 9f
    cmp w9, #OP_REGION
    b.ne 1b
    ldr w21, [x19, #R_A]
2:  ldr w22, [x19, #R_B]
3:  ldr w23, [x19, #R_C]
4:  ADR x0, _lvl_main
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _lvl_get
    ldr w9, [x28]
    str w0, [x28], #4
    cbnz w20, 5f
    cmp w9, w0
    b.eq 5f
    mov w24, w0
    ADR x9, tick
    ldrsw x1, [x9]
    sxtw x2, w21
    sxtw x3, w22
    sxtw x4, w23
    SAY "%ld set %ld %ld %ld"
    mov w1, w24
    SAY " %ld\n"
5:  add w23, w23, #1
    ldr w9, [x19, #R_F]
    cmp w23, w9
    b.le 4b
    add w22, w22, #1
    ldr w9, [x19, #R_E]
    cmp w22, w9
    b.le 3b
    add w21, w21, #1
    ldr w9, [x19, #R_D]
    cmp w21, w9
    b.le 2b
    b 1b
9:  LEAVE
