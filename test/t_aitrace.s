; Horizon's zombie, skeleton, creeper and spider against a player, tick by tick, with the real modules:
; path.s, aicore.s, hostile.s, entity.s and what they need. build/fixtures2/host_trace.bin, asked for in
; docs/oracle/hostile.md section 2, scene in tools/oracle2/src/client/host.rs.
;   R=-Wa,-defsym; ASFLAGS="$R,REAL_ENTITY=1 $R,REAL_AI=1 $R,REAL_VITALS=1 $R,REAL_EXPLODE=1 $R,REAL_ITEM=1 $R,REAL_PROJ=1" \
;   TN=aitrace tools/t.sh aicore hostile entity ../test/stub_piston path projectile explode vitals combat item player ray blocks rng nbt \
;     json pack jmath ../test/stub_level ../test/stub_hostile
.include "test.inc"
.include "parity.inc"
.set AI_DEFS_ONLY, 1
.include "../aicore.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.include "../../test/stub_ai.s"
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,vt,VT_SIZE,4
.zerofill __DATA,__bss,species,16,3
.zerofill __DATA,__bss,blk,16,3
.set HX_AMB, 592                        ; hostile.s, private
.set B_BEDROCK, 0
.set B_DIRT, 4
.set B_GRASS, 8
.set B_STONE, 12
.section __DATA,__const
.p2align 3
kinds:  .long 0, 4, 8, 12, 4, 0         ; scenario -> species
.section __TEXT,__const
names:  .asciz "minecraft:zombie"
        .asciz "minecraft:skeleton"
        .asciz "minecraft:creeper"
        .asciz "minecraft:spider"
        .byte 0
blocks: .asciz "minecraft:bedrock"
        .asciz "minecraft:dirt"
        .asciz "minecraft:grass_block"
        .asciz "minecraft:stone"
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

.globl _main
_main:
    ENTER 192
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "aitrace: SKIP, no build/pack/26.4.1.pack\n"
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
    CSTR x0, "host_trace.bin"
    mov x1, sp
    bl _ai_load
    cbz x0, 99f
    mov x20, x0
    ldr x21, [sp]
    add x21, x21, x20
    mov w28, #0                         ; ticks that agree
    mov w27, #0                         ; ambient timers put right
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
    cmp w25, #5
    b.ne 3f
    mov w22, #-60
1:  mov w23, #-3
2:  ADR x0, _stub_level
    mov w1, #3
    mov w2, w22
    mov w3, w23
    ADR x4, blk
    ldr w4, [x4, #B_STONE]
    mov w5, #0
    bl _lvl_set
    add w23, w23, #1
    cmp w23, #3
    b.le 2b
    add w22, w22, #1
    cmp w22, #-58
    b.le 1b
3:  ADR x9, _stub_level
    mov w10, #2
    str w10, [x9, #LVL_DIFFICULTY]
    mov x10, #6000
    str x10, [x9, #LVL_DAYTIME]
    mov x10, #1000
    str x10, [x9, #LVL_TIME]
    ADR x9, _ai_world
    mov w10, #(AWF_BRIGHT | AWF_GRIEF)
    mov w11, #-63
    stp w10, w11, [x9]
    ADR x0, vt
    bl _vit_init
    mov w9, #5000
    scvtf d0, w9
    MOV64 x9, 0x401a000000000000        ; 6.5
    fmov d1, x9
    cmp w25, #4
    fcsel d0, d0, d1, eq
    bl player
    ADR x9, _ent_g
    MOV32 w10, 99999
    str w10, [x9, #G_NEXTID]            ; the mob is number 100000
    ADR x9, kinds
    ldr w9, [x9, w25, uxtw #2]
    ADR x10, species
    ldr w1, [x10, w9, uxtw]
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
    add x0, x19, #EN_RNG
    mov w1, w26
    bl _lr_seed
tick:
    ADR x9, _stub_level
    ldr x10, [x9, #LVL_TIME]
    add x10, x10, #1
    str x10, [x9, #LVL_TIME]
    ADR x9, vt                          ; Horizon's player never feels a hit
    stp wzr, wzr, [x9, #VT_INVUL]
    fmov s0, #20.0
    str s0, [x9, #VT_HEALTH]
    ldr s8, [x19, #EN_HEALTH]
    ADR x0, _stub_level
    CKCALL _ent_tick_all
    ; Mob.playHurtSound starts the wait for the next ambient sound again. hostile.s may not do it yet.
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, s8
    b.pl 1f
    ldr w9, [x19, #HX_AMB]
    cmn w9, #81
    b.eq 1f
    cmn w9, #80
    b.eq 1f
    mov w9, #-80
    str w9, [x19, #HX_AMB]
    add w27, w27, #1
1:  add x24, sp, #16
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
    ldr w9, [x20, #80]                  ; swell: not looked at
    str w9, [x24, #80]
    ldr w9, [x19, #EN_FIRE]
    str w9, [x24, #84]
    ldr x9, [x20, #88]                  ; bow, events: not looked at
    str x9, [x24, #88]
    ldr x9, [x19, #EN_RNG]
    str x9, [x24, #96]
    mov w9, #12
1:  ldr w11, [x24, w9, uxtw]
    ldr w12, [x20, w9, uxtw]
    cmp w11, w12
    b.ne bad
    add w9, w9, #4
    cmp w9, #104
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
    add x0, sp, #16
    mov x1, #128
    mov w2, #2
    bl dumprow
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
    CSTR x0, "  %lld ticks agree; the ambient sound timer of hostile.s put right %lld times\n"
    bl _printf
    add sp, sp, #16
99: CSTR x0, "aitrace"
    bl _t_done
    LEAVE
