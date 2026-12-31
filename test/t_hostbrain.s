; Horizon's zoglin, breeze and shulker against a player, tick by tick, with the real modules around hostile.s.
; build/fixtures2/host_nether.bin (docs/oracle/hostile.md section 3, scene in tools/oracle2/src/client/host.rs):
; 4 seeds of 400 ticks each. Compared: flags, place, motion, all angles, health, fire, pose or peek, its own random,
; the damage to the player and the ticks of the shots. The other events of the file follow from pose and peek.
; Horizon's recorder has no projectiles flying, so each one is taken away in the tick it is shot.
;   R=-Wa,-defsym; ASFLAGS="$R,REAL_ENTITY=1 $R,REAL_AI=1 $R,REAL_VITALS=1 $R,REAL_EXPLODE=1 $R,REAL_ITEM=1 $R,REAL_PROJ=1" \
;   TN=hostbrain tools/t.sh hostile aicore entity ../test/stub_piston path projectile explode vitals combat item player ray blocks rng nbt \
;     json pack jmath feat_misc ../test/stub_level ../test/stub_hostile
; DUMP=1 prints the whole record of the first tick that differs.
.include "test.inc"
.include "parity.inc"
.set AI_DEFS_ONLY, 1
.include "../aicore.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.include "../../test/stub_ai.s"
; feat_misc.s is here for Java's sine and cosine alone (hostile.s falls back on the system's, which rounds sin(80
; degrees) another way). What its features call to build a world:
.irp n, _dc_attach, _dc_be, _dc_btick, _dc_freezes, _dc_get, _dc_heightat, _dc_mark, _dc_set, _dc_shuffle, _dc_sturdy, _dc_survives
.globl \n
\n:
.endr
.irp n, _fc_alloc, _fc_blocks, _fc_int, _fc_placed, _fc_pred, _fc_prov, _fc_state, _fe_int, _fe_place, _fe_pred, _fe_state, _fe_state_opt
.globl \n
\n:
.endr
.irp n, _jd_f32, _jd_f64, _jd_get, _jd_i32, _jd_id, _jd_is, _jd_need, _tpl_find, _tpl_list, _tpl_place, _tpl_use, _wr_bool, _wr_gauss
.globl \n
\n:
.endr
    brk #1
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,vt,VT_SIZE,4
.zerofill __DATA,__bss,species,16,3
.zerofill __DATA,__bss,blk,16,3
; hostile.s, private
.set HD_A, 280
.set HD_C, 292
.set HX_AMB, 592
.set BZ_FLAGS, 0
.set BZ_SENS, 12
.set BZ_ORDER, 112
.set B_BEDROCK, 0
.set B_DIRT, 4
.set B_GRASS, 8
.section __TEXT,__const
names:  .asciz "minecraft:zoglin"           ; scenarios 6, 7, 8
        .asciz "minecraft:breeze"
        .asciz "minecraft:shulker"
        .byte 0
blocks: .asciz "minecraft:bedrock"
        .asciz "minecraft:dirt"
        .asciz "minecraft:grass_block"
        .byte 0
.p2align 3
box:    .double 0.3, 1.8
        .float 1.62, 0
.text

; ids(x0 names, x1 out, x2 fn(cstr) -> id)
ids:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
1:  ldrb w9, [x19]
    cbz w9, 2f
    mov x0, x19
    blr x21
    str w0, [x20], #4
    mov x0, x19
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1
    b 1b
2:  LEAVE

; fill(w0 y, w1 block offset): one layer of the whole level
fill:
    ENTER
    mov w19, w0
    ADR x9, blk
    ldr w20, [x9, w1, uxtw]
    mov w21, #-32
1:  mov w22, #-32
2:  ADR x0, _stub_level
    mov w1, w21
    mov w2, w19
    mov w3, w22
    mov w4, w20
    mov w5, #0
    bl _lvl_set
    add w22, w22, #1
    cmp w22, #32
    b.lt 2b
    add w21, w21, #1
    cmp w21, #32
    b.lt 1b
    LEAVE

; player(d0 x): a survival player at x, -60, 0.5 (far away: z 0)
player:
    fmov d2, #0.5
    fmov d7, #30.0
    fcmp d0, d7
    movi d6, #0
    fcsel d2, d6, d2, gt
    mov w9, #-60
    scvtf d1, w9
    ADR x9, pl
    stp d0, d1, [x9, #PL_POS]
    str d2, [x9, #PL_POS+16]
    stp d0, d1, [x9, #PL_PREV]
    str d2, [x9, #PL_PREV+16]
    MOV32 w10, 0x3fcf5c29
    str w10, [x9, #PL_EYE]
    ADR x9, _ai_player
    mov w10, #(TIF_ALIVE | TIF_PLAYER | TIF_PRESENT)
    str w10, [x9, #PV_FLAGS]
    fmov s3, #20.0
    str s3, [x9, #PV_HEALTH]
    stp d0, d1, [x9, #PV_POS]
    str d2, [x9, #PV_POS+16]
    ADR x10, box
    ldp d4, d5, [x10]
    fsub d16, d0, d4
    fadd d17, d0, d4
    fsub d18, d2, d4
    fadd d19, d2, d4
    fadd d20, d1, d5
    stp d16, d1, [x9, #PV_BOX]
    stp d18, d17, [x9, #PV_BOX+16]
    stp d20, d19, [x9, #PV_BOX+32]
    ldr s6, [x10, #16]                  ; the eye height is an f32
    fcvt d6, s6
    fadd d6, d1, d6
    str d6, [x9, #PV_EYEY]
    ADR x10, _stub_level
    str x10, [x9, #PV_LEVEL]
    mov w10, #1
    str w10, [x9, #PV_ID]
    ret

; other(EN*, ctx {EN* the mob, u64 how many}): counts whatever is no mob and takes it away
other:
    ldr x9, [x1]
    cmp x9, x0
    b.eq 1f
    ldr x9, [x1, #8]
    add x9, x9, #1
    str x9, [x1, #8]
    b _ent_remove
1:  ret

; brain(EN* breeze, w1 seed): monster_brain::init(m, seed), which the recorder calls right after seeding
brain:
    ENTER
    mov x19, x0
    mov w20, w1
    ldr x21, [x19, #EN_AI]
    add x21, x21, #AI_USER
    mov w22, #0
1:  add x0, x19, #EN_RNG
    mov w1, #20
    bl _lr_bound
    add x9, x21, #BZ_SENS
    strb w0, [x9, w22, uxtw]
    add w22, w22, #1
    cmp w22, #4
    b.ne 1b
    add x0, x21, #BZ_ORDER
    sxtw x1, w20
    bl _lr_seed
    ldr w9, [x21, #BZ_FLAGS]
    orr w9, w9, #3                      ; made, and at the fight
    str w9, [x21, #BZ_FLAGS]
    LEAVE

.globl _main
_main:
    ENTER 192
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "hostbrain: SKIP, no build/pack/26.4.1.pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  bl _jm_init
    bl _ent_init
    bl _ai_init
    bl _proj_init
    bl _hostile_init
    ADR x9, _hostile_vt
    ADR x10, vt
    str x10, [x9]
    ADR x0, vt
    bl _vit_init
    ADR x0, pl
    ADR x1, _stub_level
    mov x2, #0
    bl _vit_bind
    ADR x0, pl
    ADR x1, vt
    mov x2, #0
    ADR x3, _stub_level
    bl _ent_set_player
    ADR x0, names
    ADR x1, species
    ADR x2, _ent_find
    bl ids
    ADR x0, blocks
    ADR x1, blk
    ADR x2, _st_find
    bl ids
    CSTR x0, "host_nether.bin"
    mov x1, sp
    bl _ai_load
    cbz x0, 99f
    mov x20, x0
    ldr x21, [sp]
    add x21, x21, x20
    mov w28, #0                         ; ticks that agree
    mov w27, #0                         ; shots
new:
    ldp w25, w26, [x20]                 ; scenario, seed
    bl _stub_ents_reset
    bl _stub_reset
    mov w0, #-64
    mov w1, #B_BEDROCK
    bl fill
    mov w0, #-63
    mov w1, #B_DIRT
    bl fill
    mov w0, #-62
    mov w1, #B_DIRT
    bl fill
    mov w0, #-61
    mov w1, #B_GRASS
    bl fill
    ADR x9, _stub_level
    mov w10, #2
    str w10, [x9, #LVL_DIFFICULTY]
    mov x10, #6000
    str x10, [x9, #LVL_DAYTIME]
    mov x10, #1000
    str x10, [x9, #LVL_TIME]
    add x0, x9, #LVL_RNG
    mov w1, #0
    bl _lr_seed
    ADR x9, _ai_world
    mov w10, #(AWF_BRIGHT | AWF_GRIEF)
    mov w11, #-63
    stp w10, w11, [x9]
    ADR x0, vt
    bl _vit_init
    fmov d0, #6.5
    bl player
    ADR x9, _ent_g
    MOV32 w10, 99999
    str w10, [x9, #G_NEXTID]            ; the mob is number 100000
    ADR x10, species
    sub w9, w25, #6
    ldr w1, [x10, w9, uxtw #2]
    fmov d0, #0.5
    fmov d2, #0.5
    mov w9, #-60
    scvtf d1, w9
    ADR x0, _stub_level
    CKCALL _ent_spawn
    mov x19, x0
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x19, #EN_FLAGS]
    mov x0, x19                         ; a hit of nothing: hostile.s sets the mob up
    mov w1, #0
    movi d0, #0
    mov x2, #0
    CKCALL _hostile_hurt
    ldr s0, [x19, #EN_MAXHP]
    str s0, [x19, #EN_HEALTH]
    stp xzr, xzr, [x19, #EN_VEL]        ; and pushes it a little
    str xzr, [x19, #EN_VEL+16]
    str wzr, [x19, #HX_AMB]             ; and starts the wait for its next call again
    add x0, x19, #EN_RNG
    mov w1, w26
    bl _lr_seed
    cmp w25, #7
    b.ne tick
    mov x0, x19
    mov w1, w26
    bl brain
tick:
    ADR x9, _stub_level
    ldr x10, [x9, #LVL_TIME]
    add x10, x10, #1
    str x10, [x9, #LVL_TIME]
    ADR x9, vt                          ; Horizon's player never feels a hit
    stp wzr, wzr, [x9, #VT_INVUL]
    fmov s0, #20.0
    str s0, [x9, #VT_HEALTH]
    ADR x0, _stub_level
    CKCALL _ent_tick_all
    stp x19, xzr, [sp]
    ADR x0, _stub_level
    ADR x1, other
    mov x2, sp
    bl _ent_each
    add x24, sp, #16
    ldr w9, [x19, #EN_FLAGS]
    ubfx w10, w9, #1, #1                ; on ground
    ubfx w11, w9, #2, #1
    orr w10, w10, w11, lsl #1           ; against a wall
    ubfx w11, w9, #10, #1
    orr w10, w10, w11, lsl #2           ; aggressive
    ldr x12, [x19, #EN_TARGET]
    cmp x12, #1
    cset w11, eq
    orr w10, w10, w11, lsl #3
    and w11, w9, #1
    mov w12, #EF2_REMOVED
    tst w9, w12
    csel w11, w11, wzr, eq
    orr w10, w10, w11, lsl #4
    cbnz w11, 1f
    ldr w10, [x20, #12]                 ; gone: only that counts
    tbz w10, #4, gone
1:  str w10, [x24, #12]
    ldp x9, x10, [x19, #EN_POS]
    ldr x11, [x19, #EN_POS+16]
    stp x9, x10, [x24, #16]
    str x11, [x24, #32]
    ldp x9, x10, [x19, #EN_VEL]
    ldr x11, [x19, #EN_VEL+16]
    stp x9, x10, [x24, #40]
    str x11, [x24, #56]
    ldr w9, [x19, #EN_YAW]
    ldr w10, [x19, #EN_HEADYAW]
    stp w9, w10, [x24, #64]
    ldr w9, [x19, #EN_PITCH]
    ldr w10, [x19, #EN_HEALTH]
    stp w9, w10, [x24, #72]
    ldr w9, [x19, #HD_A]                ; the breeze's pose, how far the shulker wants to open
    ldr w10, [x19, #HD_C]
    cmp w25, #7
    csel w9, w9, wzr, eq
    csel w9, w10, w9, hi
    str w9, [x24, #80]
    ldr w9, [x19, #EN_FIRE]
    str w9, [x24, #84]
    ldr w9, [x20, #88]                  ; the bow: nobody has one
    ldr w10, [x20, #92]                 ; events: the shot; a zoglin's hit is its damage
    ldr x11, [sp, #8]
    cmp w25, #6
    b.eq 2f
    cmp x11, #0
    cset w11, ne
    add w27, w27, w11
    bfi w10, w11, #0, #1
2:  stp w9, w10, [x24, #88]
    ADR x9, vt                          ; the damage. Horizon's sum of none is -0
    ldr s0, [x9, #VT_HEALTH]
    fmov s1, #20.0
    fsub s0, s1, s0
    ldr s1, [x20, #104]
    fcmp s0, s1
    fcsel s0, s1, s0, eq
    str s0, [x24, #104]
    ldr x9, [x19, #EN_RNG]
    str x9, [x24, #96]
    mov w9, #12
1:  ldr w11, [x24, w9, uxtw]
    ldr w12, [x20, w9, uxtw]
    cmp w11, w12
    b.ne bad
    add w9, w9, #4
    cmp w9, #108
    b.lo 1b
gone:
    add w28, w28, #1
    mov x0, #1
    CHECK "tick", x26
    add x20, x20, #128
    cmp x20, x21
    b.hs done
    ldp w0, w1, [x20]
    cmp w0, w25
    ccmp w1, w26, #0, eq
    b.eq tick
    b new
bad:
    ldr w0, [x20, #8]
    stp x25, x26, [sp, #-48]!
    stp x0, x9, [sp, #16]
    stp x11, x12, [sp, #32]
    CSTR x0, "  scenario %lld seed %lld tick %lld: byte %lld is %llx, should be %llx\n"
    bl _printf
    add sp, sp, #48
    .ifdef DUMP
    mov w23, #12
2:  add x24, sp, #16
    ldr w9, [x24, w23, uxtw]
    ldr w10, [x20, w23, uxtw]
    stp x23, x9, [sp, #-32]!
    str x10, [sp, #16]
    CSTR x0, "    %3lld: %08llx %08llx\n"
    bl _printf
    add sp, sp, #32
    add w23, w23, #4
    cmp w23, #108
    b.lo 2b
    .endif
    mov x0, #0
    CHECK "tick", x25
1:  add x20, x20, #128
    cmp x20, x21
    b.hs done
    ldp w0, w1, [x20]
    cmp w0, w25
    ccmp w1, w26, #0, eq
    b.eq 1b
    b new
done:
    stp x28, x27, [sp, #-16]!
    CSTR x0, "  %lld ticks agree, %lld shots\n"
    bl _printf
    add sp, sp, #16
99: CSTR x0, "hostbrain"
    bl _t_done
    LEAVE
