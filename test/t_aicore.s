; aicore.s on test/stub_level.s with the real pack, path.s, ray.s, rng.s and jmath.s. Entities: test/stub_ai.s.
;   python3 -I test/path_ref.py build/t_path && python3 -I test/ai_ref.py build/t_path
;   tools/t.sh aicore path pack ray rng jmath blocks
; ai_atan2.bin and ai_steps.bin come from Horizon when they are in build/fixtures2, otherwise from
; test/ai_ref.py, a second port of the same Rust.
.include "test.inc"
.include "parity.inc"
.set AI_DEFS_ONLY, 1
.include "../aicore.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.include "../../test/stub_level.s"
.set STUB_ENTITIES, 1
.set STUB_WORLD, 1
.include "../../test/stub_ai.s"

.zerofill __DATA,__bss,pal,128,3
.zerofill __DATA,__bss,spcow,SP_SIZE,3
.zerofill __DATA,__bss,ty,64,3          ; u32 entity type ids, TY_*
.set TY_COW, 0
.set TY_ZOMBIE, 4
.set TY_CREEPER, 8
.set TY_SKELETON, 12
.set TY_WOLF, 16
.set TY_SPIDER, 20
.set TY_PHANTOM, 24
.set TY_GOLEM, 28
.set TY_ZPIGLIN, 32

.section __TEXT,__const
.p2align 3
t_pal:
    .asciz "minecraft:air"
    .asciz "minecraft:stone"
    .asciz "minecraft:water[level=0]"
    .asciz "minecraft:lava[level=0]"
    .asciz "minecraft:stone_slab[type=bottom]"
    .asciz "minecraft:oak_leaves"
    .asciz "minecraft:cactus"
    .asciz "minecraft:fire"
    .asciz "minecraft:oak_fence"
    .asciz "minecraft:oak_fence_gate[open=false]"
    .asciz "minecraft:oak_door[half=lower,open=false]"
    .asciz "minecraft:oak_door[half=upper,open=false]"
    .asciz "minecraft:iron_door[half=lower,open=false]"
    .asciz "minecraft:iron_door[half=upper,open=false]"
    .asciz "minecraft:magma_block"
    .asciz "minecraft:white_carpet"
    .asciz "minecraft:rail"
    .asciz "minecraft:honey_block"
    .asciz "minecraft:powder_snow"
    .asciz "minecraft:oak_trapdoor[open=false,half=bottom]"
    .asciz "minecraft:cobblestone_wall"
    .asciz "minecraft:campfire[lit=true]"
    .asciz "minecraft:sweet_berry_bush[age=3]"
    .asciz "minecraft:oak_door[half=lower,open=true]"
    .asciz "minecraft:grass_block"          ; 24
    .asciz "minecraft:short_grass"          ; 25
    .asciz "minecraft:dirt"                 ; 26
    .asciz "minecraft:torch"                ; 27
    .byte 0
.set B_STONE, 1
.set B_WATER, 2
.set B_FENCE, 8
.set B_DOOR, 10
.set B_GRASS, 24
.set B_SHORT, 25
.set B_DIRT, 26
.set B_TORCH, 27
t_ty:
    .asciz "minecraft:cow"
    .asciz "minecraft:zombie"
    .asciz "minecraft:creeper"
    .asciz "minecraft:skeleton"
    .asciz "minecraft:wolf"
    .asciz "minecraft:spider"
    .asciz "minecraft:phantom"
    .asciz "minecraft:iron_golem"
    .asciz "minecraft:zombified_piglin"
    .byte 0

.section __DATA,__const
.p2align 3
g_cow:
    GOAL 0, _gl_float
    GOAL 5, _gl_stroll, p_stroll
    GOAL 6, _gl_look_player, p_look6
    GOAL 7, _gl_look_around
    GOALS_END
g_zombie:
    GOAL 2, _gl_melee, p_melee
    GOAL 7, _gl_stroll, p_stroll
    GOAL 8, _gl_look_player, p_look8
    GOAL 8, _gl_look_around
    GOALS_END
t_zombie:
    GOAL 2, _gl_nearest, p_near
    GOALS_END
p_stroll:
    .double 1.0
    .long 0, GSTF_DRY
    .float 0.001, 0
    .quad 0, 0
p_look6: .float 6.0, 0
    .quad 0, 0
p_look8: .float 8.0, 0
    .quad 0, 0
p_melee: .double 1.0
    .long GMLF_ZOMBIE, 0, 0, 0
    .quad 0
p_near: .long GNTF_SEE | GNTF_PLAYER, 0
    .quad 0, 0, 0, 0, 0, 0, 0
.macro SPEC name, goals, targets, flags, hurt=0, malus=0
\name: .quad \goals, \targets
    .long \flags, NAV_GROUND, MV_GROUND, LK_DEFAULT
    .space SP_MALUS - 32
    .quad \malus, \hurt
    .space SP_SIZE - SP_HURT - 8
.endm
m_animal:                               ; ai.rs: every animal keeps away from fire
    .long PT_NEARFIRE
    .float 16.0
    .long PT_FIRE
    .float -1.0
    .long -1, 0
    SPEC s_cow, g_cow, 0, SPF_FLOAT | SPF_ANIMAL, 0, m_animal
    SPEC s_zombie, g_zombie, t_zombie, SPF_MONSTER, t_nohurt
    SPEC s_plain, 0, 0, SPF_FLOAT | SPF_ANIMAL
.text
t_nohurt:
    mov w0, #1
    ret

; en_new(w0 index, w1 type id, const SP*, d0 x, d1 y, d2 z) -> EN*: a mob of that type on the ground with an AI
en_new:
    ENTER
    mov w20, w0
    mov w21, w1
    mov x22, x2
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    ADR x19, _stub_ens
    add x19, x19, x20, lsl #10
    ldr x0, [x19, #EN_AI]
    cbz x0, 1f
    mov x0, x19
    bl _ai_free
1:  mov x0, x19
    mov x1, #STUB_EN
    bl _bzero
    add w0, w20, #2
    str w0, [x19, #EN_ID]
    str w21, [x19, #EN_TYPE]
    mov w0, #(EF2_ALIVE | EF2_GROUND)
    str w0, [x19, #EN_FLAGS]
    stp d8, d9, [x19, #EN_POS]
    str d10, [x19, #EN_POS+16]
    stp d8, d9, [x19, #EN_PREV]
    str d10, [x19, #EN_PREV+16]
    ADR x0, _stub_level
    str x0, [x19, #EN_LEVEL]
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    add x0, x0, x21, lsl #6
    ldp s0, s1, [x0, #ET_WIDTH]
    stp s0, s1, [x19, #EN_WIDTH]
    fmov s0, #20.0
    stp s0, s0, [x19, #EN_HEALTH]
    add x0, x19, #EN_RNG
    mov w1, w20
    bl _lr_seed
    ADR x1, _stub_nen
    ldr w0, [x1]
    add w2, w20, #1
    cmp w0, w2
    csel w0, w0, w2, hs
    str w0, [x1]
    cbz x22, 2f
    mov x0, x19
    mov x1, x22
    CKCALL _ai_new
    cmp x0, #0
    cset x0, ne
    CHECK "a new mob gets an AI", x20
2:  mov x0, x19
    LEAVE

; pl_at(d0, d1, d2): a living survival player there
pl_at:
    ADR x0, _ai_player
    mov w1, #(TIF_PRESENT | TIF_ALIVE)
    str w1, [x0, #PV_FLAGS]
    fmov s3, #20.0
    str s3, [x0, #PV_HEALTH]
    stp d0, d1, [x0, #PV_POS]
    str d2, [x0, #PV_POS+16]
    MOV32 w1, 0x3F19999A                ; 0.6
    fmov s3, w1
    fmov s4, #0.5
    fmul s3, s3, s4
    fcvt d3, s3
    MOV32 w1, 0x3FE66666                ; 1.8
    fmov s4, w1
    fcvt d4, s4
    fsub d5, d0, d3
    fsub d6, d2, d3
    fadd d7, d0, d3
    fadd d16, d1, d4
    fadd d17, d2, d3
    stp d5, d1, [x0, #PV_BOX]
    stp d6, d7, [x0, #PV_BOX+16]
    stp d16, d17, [x0, #PV_BOX+32]
    MOV32 w1, 0x3FCF5C29                ; 1.62
    fmov s4, w1
    fcvt d4, s4
    fadd d4, d1, d4
    str d4, [x0, #PV_EYEY]
    ADR x1, _stub_level
    str x1, [x0, #PV_LEVEL]
    mov w1, #1
    str w1, [x0, #PV_ID]
    ret

.globl _main
_main:
    ENTER 64
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "aicore: SKIP, no build/pack/26.4.1.pack\n"
    bl _puts
    mov w0, #0
    LEAVE
1:  bl _jm_init
    bl _stub_reset
    CKCALL _ai_init
    cmp w0, #0
    cset x0, eq
    CHECK "_ai_init", x0
    ADR x19, t_pal
    ADR x20, pal
2:  ldrb w0, [x19]
    cbz w0, 3f
    mov x0, x19
    bl _st_find
    str w0, [x20], #4
    mov x0, x19
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1
    b 2b
3:  ADR x19, t_ty
    ADR x20, ty
4:  ldrb w0, [x19]
    cbz w0, 5f
    mov x0, x19
    bl _ent_find
    str w0, [x20], #4
    mov x0, x19
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1
    b 4b
5:  bl t_atan
    bl t_steps
    bl t_goals
    CSTR x0, "aicore"
    bl _t_done
    LEAVE

; _ai_turn_to is the only way in from outside: a mob at 0 whose eyes are at 0, max turn 1e9 degrees
t_atan:
    ENTER 32
    CSTR x0, "ai_atan2.bin"
    mov x1, sp
    bl _ai_load
    cbz x0, 9f
    mov x20, x0
    ldr x21, [sp]
    mov x0, #20
    udiv x21, x21, x0
    mov w22, #0
    mov w0, #0
    ADR x1, ty
    ldr w1, [x1, #TY_COW]
    ADR x2, s_plain
    movi d0, #0
    movi d1, #0
    movi d2, #0
    bl en_new
    mov x19, x0
1:  cmp x22, x21
    b.hs 8f
    ldp d2, d0, [x20]                   ; y is z here, x is x
    str wzr, [x19, #EN_YAW]
    str wzr, [x19, #EN_PITCH]
    movi d1, #0
    MOV32 w0, 0x4e6e6b28                ; 1e9
    fmov s3, w0
    fmov s4, w0
    mov x0, x19
    CKCALL _ai_turn_to
    ; yaw = wrap(atan2 - 90)
    ldr s0, [x20, #16]
    mov w0, #0x42b40000                 ; 90
    fmov s1, w0
    fsub s0, s0, s1
    MOV32 w0, 0xc3340000                ; -180
    fmov s1, w0
    fcmp s0, s1
    b.pl 2f
    mov w0, #0x43b40000
    fmov s1, w0
    fadd s0, s0, s1
2:  ldr s1, [x19, #EN_YAW]
    fcmp s0, s1
    cset x0, eq
    CHECK "atan2", x22
    add x20, x20, #20
    add x22, x22, #1
    b 1b
8:  mov x0, x21
    str x0, [sp]
    CSTR x0, "  %lld angles\n"
    bl _printf
9:  LEAVE

; terrain(x0 bytes of path_terrain.bin, w1 number)
terrain:
    ENTER
    mov x19, x0
    mov w20, w1
    bl _stub_reset
    add x24, x19, x20, lsl #14
    mov w25, #0
2:  ldrb w0, [x24, w25, uxtw]
    ADR x1, pal
    ldr w4, [x1, w0, uxtw #2]
    ubfx w1, w25, #0, #5
    sub w1, w1, #16
    ubfx w2, w25, #10, #4
    ubfx w3, w25, #5, #5
    sub w3, w3, #16
    ADR x0, _stub_level
    mov w5, #0
    bl _lvl_set
    add w25, w25, #1
    cmp w25, #(1<<14)
    b.lo 2b
    LEAVE

; one tick of a mob the way docs/oracle/path.md section 5 describes it
mobtick:
    ENTER
    mov x19, x0
    ldr x20, [x19, #EN_AI]
    ldp q0, q1, [x19, #EN_POS]          ; previous position and rotations
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    stp d0, d1, [x19, #EN_PREV]
    str d2, [x19, #EN_PREV+16]
    ldr w0, [x19, #EN_AGE]
    add w0, w0, #1
    str w0, [x19, #EN_AGE]
    str wzr, [x19, #EN_NOACTION]
    ADR x1, _stub_level
    ldr x0, [x1, #LVL_TIME]
    add x0, x0, #1
    str x0, [x1, #LVL_TIME]
    mov x0, x19
    CKCALL _ai_begin
    mov x0, x19
    CKCALL _ai_step
    mov w21, #AI_PATH
    add x21, x20, x21
    ldp w0, w1, [x21, #PH_HAS]
    cbz w0, 3f
    ldr w2, [x21, #PH_NEXT]
    cmp w2, w1
    b.hs 3f
    add x3, x21, #PH_NODES
    add x3, x3, w2, uxtw #4
    ldp w4, w5, [x3]
    ldr w6, [x3, #8]
    scvtf d0, w4
    scvtf d1, w5
    scvtf d2, w6
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    ldr d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d6, d0, d4
    fsub d7, d2, d5
    fmul d16, d6, d6
    fmul d17, d7, d7
    fadd d16, d16, d17
    fsqrt d16, d16
    MOV64 x7, 0x3fc3333333333333        ; 0.15
    fmov d18, x7
    fcmp d16, d18
    b.le 2f
    fdiv d6, d6, d16
    fmul d6, d6, d18
    fadd d4, d4, d6
    fdiv d7, d7, d16
    fmul d7, d7, d18
    fadd d5, d5, d7
    str d4, [x19, #EN_POS]
    str d5, [x19, #EN_POS+16]
    b 3f
2:  stp d0, d1, [x19, #EN_POS]
    str d2, [x19, #EN_POS+16]
3:  mov x0, x19
    CKCALL _ai_body
    LEAVE

; steprec(x0 EN*, x1 128 bytes out, w2 scenario, w3 terrain, w4 tick)
steprec:
    ENTER
    mov x19, x0
    mov x21, x1
    ldr x20, [x0, #EN_AI]
    stp w2, w3, [x21]
    str w4, [x21, #8]
    stp xzr, xzr, [x21, #112]
    ldr w0, [x20, #AI_FLAGS]
    ubfx w22, w0, #1, #1                ; jumping
    ldr w0, [x19, #EN_FLAGS]
    ubfx w1, w0, #10, #1
    orr w22, w22, w1, lsl #1
    mov x0, x19
    CKCALL _nav_done
    eor w0, w0, #1
    orr w22, w22, w0, lsl #2
    ldr x0, [x19, #EN_TARGET]
    cmp x0, #0
    cset w0, ne
    orr w22, w22, w0, lsl #3
    str w22, [x21, #12]
    ldp x0, x1, [x19, #EN_POS]
    ldr x2, [x19, #EN_POS+16]
    stp x0, x1, [x21, #16]
    str x2, [x21, #32]
    ldp x0, x1, [x20, #AI_MW]
    ldr x2, [x20, #AI_MW+16]
    stp x0, x1, [x21, #40]
    str x2, [x21, #56]
    ldp w0, w1, [x19, #EN_YAW]
    stp w0, w1, [x21, #64]
    ldp w0, w1, [x19, #EN_HEADYAW]
    stp w0, w1, [x21, #72]
    ldp w0, w1, [x19, #EN_SPEED]        ; speed, strafe, up, forward
    stp w0, w1, [x21, #80]
    ldp w0, w1, [x19, #EN_MOVE+4]
    stp w0, w1, [x21, #88]
    ldr x0, [x19, #EN_RNG]
    str x0, [x21, #96]
    mov w0, #AI_GOALS
    ldr w1, [x20, #AI_NGOALS]
    bl 5f
    str w2, [x21, #104]
    mov w0, #AI_TARGETS
    ldr w1, [x20, #AI_NTARGETS]
    bl 5f
    str w2, [x21, #108]
    LEAVE
5:  add x0, x20, x0
    mov w2, #0
    mov w3, #1
6:  cbz w1, 7f
    sub w1, w1, #1
    ldr w4, [x0, #GS_RUN]
    cmp w4, #0
    csel w4, w3, wzr, ne
    orr w2, w2, w4
    lsl w3, w3, #1
    add x0, x0, #GS_SIZE
    b 6b
7:  ret

; Horizon's or the reference's cow and zombie, tick by tick
t_steps:
    ENTER 192
    CSTR x0, "path_terrain.bin"
    mov x1, sp
    bl _ai_load
    mov x23, x0
    CSTR x0, "ai_steps.bin"
    mov x1, sp
    bl _ai_load
    cbz x0, 99f
    cbz x23, 99f
    mov x20, x0
    ldr x21, [sp]
    add x21, x21, x20
    mov w28, #0                         ; ticks that agree
    str wzr, [sp, #8]
1:  cmp x20, x21
    b.hs 90f
    ldp w25, w26, [x20]                 ; a new run
    mov x0, x23
    mov w1, w26
    bl terrain
    ADR x1, _stub_level
    str xzr, [x1, #LVL_TIME]
    ADR x1, _stub_nen
    str wzr, [x1]
    ADR x1, ty
    ldr w1, [x1, w25, uxtw #2]
    ADR x2, s_cow
    ADR x3, s_zombie
    cmp w25, #0
    csel x2, x2, x3, eq
    mov w0, #0
    ldp d0, d1, [x20, #16]              ; nothing moves in the first tick
    ldr d2, [x20, #32]
    bl en_new
    mov x19, x0
    add x0, x19, #EN_RNG
    add x1, x26, #7
    bl _lr_seed
    ldr w0, [x20, #8]                   ; Horizon's runs begin with a row before the first tick
    cbnz w0, 21f
    ldr x0, [x20, #96]
    str x0, [x19, #EN_RNG]
    ldp w0, w1, [x20, #64]
    stp w0, w1, [x19, #EN_YAW]
    ldp w0, w1, [x20, #72]
    stp w0, w1, [x19, #EN_HEADYAW]
    add x20, x20, #128
21: ldp d0, d1, [x20, #16]
    ldr d2, [x20, #32]
    fmov d3, #5.0
    fmov d4, #3.0
    fadd d0, d0, d3
    fadd d2, d2, d4
    bl pl_at
2:  mov x0, x19
    bl mobtick
    mov x0, x19
    add x1, sp, #16
    mov w2, w25
    mov w3, w26
    ldr w4, [x20, #8]
    bl steprec
    mov w9, #0
3:  add x10, sp, #16
    ldr w11, [x10, w9, uxtw]
    ldr w12, [x20, w9, uxtw]
    cmp w11, w12
    b.ne 6f
    add w9, w9, #4
    cmp w9, #112
    b.lo 3b
    add w28, w28, #1
    mov x0, #1
    CHECK "step", #0
    add x20, x20, #128
    cmp x20, x21
    b.hs 90f
    ldp w0, w1, [x20]
    cmp w0, w25
    ccmp w1, w26, #0, eq
    b.eq 2b
    b 1b
6:  ldr w0, [x20, #8]                   ; the first difference of a run
    sxtw x12, w12
    sxtw x11, w11
    stp x25, x26, [sp, #-48]!
    stp x0, x9, [sp, #16]
    stp x11, x12, [sp, #32]
    CSTR x0, "  scenario %lld terrain %lld tick %lld: byte %lld is %llx, should be %llx\n"
    bl _printf
    add sp, sp, #48
    mov x0, #0
    CHECK "step", x26
7:  add x20, x20, #128                  ; on to the next run
    cmp x20, x21
    b.hs 90f
    ldp w0, w1, [x20]
    cmp w0, w25
    ccmp w1, w26, #0, eq
    b.eq 7b
    b 1b
90: str x28, [sp]
    CSTR x0, "  %lld ticks agree\n"
    bl _printf
99: LEAVE

; ================================================================ selectors, navigation values, goals
; What Horizon's recordings do not reach. The expected values are worked out by hand from the Rust named at each
; test, or are those of its own unit tests.
.macro DBL r, v
    .section __TEXT,__const
    .p2align 3
Ldb\@: .double \v
    .text
    adrp x17, Ldb\@@PAGE
    add x17, x17, Ldb\@@PAGEOFF
    ldr \r, [x17]
.endm
.macro FLT r, v
    .section __TEXT,__const
    .p2align 2
Lfb\@: .float \v
    .text
    adrp x17, Lfb\@@PAGE
    add x17, x17, Lfb\@@PAGEOFF
    ldr \r, [x17]
.endm
.macro MOB idx, type, x, y, z, spec=s_plain
    ADR x1, ty
    ldr w1, [x1, #\type]
    ADR x2, \spec
    DBL d0, \x
    DBL d1, \y
    DBL d2, \z
    mov w0, #\idx
    bl en_new
.endm
.macro ME type, x, y, z, spec=s_plain   ; x19 the mob, x20 its AI
    MOB 0, \type, \x, \y, \z, \spec
    mov x19, x0
    ldr x20, [x0, #EN_AI]
.endm
.macro AT en, x, y, z
    DBL d0, \x
    DBL d1, \y
    DBL d2, \z
    stp d0, d1, [\en, #EN_POS]
    str d2, [\en, #EN_POS+16]
.endm
.macro PLAYER x, y, z
    DBL d0, \x
    DBL d1, \y
    DBL d2, \z
    bl pl_at
.endm
.macro BLOCK x, y, z, what
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    mov w4, #\what
    bl setb
.endm
.macro IS name, want                    ; w0 = \want
    mov w9, w0
    MOV32 w10, \want
    cmp w0, w10
    cset x0, eq
    CHECK "\name", x9
.endm
.macro BETWEEN name, lo, hi
    mov w9, w0
    mov w10, #\lo
    mov w11, #\hi
    cmp w0, w10
    ccmp w0, w11, #0, ge
    cset x0, le
    CHECK "\name", x9
.endm
.macro DIS name, r, want                ; the double \r is exactly \want
    DBL d31, \want
    fcmp \r, d31
    cset x0, eq
    CHECK "\name", #0
.endm
.macro GC goal, which, params=p_zero    ; a goal's function with the state in gst
    mov x0, x19
    mov x1, x20
    ADR x2, gst
    ADR x3, \params
    ADR x16, \goal
    ldr x16, [x16, #\which]
    bl _ck_call
.endm
.macro ADDG en, goal, prio, params=p_zero, targets=0
    mov x0, \en
    mov w1, #\targets
    mov w2, #\prio
    ADR x3, \goal
    ADR x4, \params
    CKCALL _ai_goal_add
.endm
.macro TICKS n
    mov x0, x19
    mov w1, #\n
    bl tk
.endm
.macro LOG name, want
    CSTR x0, "\want"
    bl lgis
    CHECK "\name", #0
.endm

.zerofill __DATA,__bss,gst,128,4
.zerofill __DATA,__bss,lgb,256,4
.zerofill __DATA,__bss,lgn,4,2
.zerofill __DATA,__bss,calls,64,4       ; what the callbacks saw
.zerofill __DATA,__bss,rcopy,32,4
.section __TEXT,__const
wk:
    .byte 0, 0, 0, 0, 0, 1, 0, 0, -1, 1, 0, 0, 1, 0, 1, 1, 0, -1, -1, 0, 0, -1, 0, 1, -1, 0, -1, 0, 0, 2
    .byte 0, 0, -2, 1, 0, 2, 1, 0, -2, -1, 0, 2, -1, 0, -2, 2, 0, 0, 2, 0, 1, 2, 0, -1, 2, 0, 2, 2, 0, -2
    .byte -2, 0, 0, -2, 0, 1, -2, 0, -1, -2, 0, 2, -2, 0, -2, 0, 1, 0, 0, 1, 1, 0, 1, -1, 1, 1, 0, 1, 1, 1
    .byte 1, 1, -1, -1, 1, 0, -1, 1, 1, -1, 1, -1, 0, 1, 2, 0, 1, -2, 1, 1, 2, 1, 1, -2, -1, 1, 2, -1, 1, -2
    .byte 2, 1, 0, 2, 1, 1, 2, 1, -1, 2, 1, 2, 2, 1, -2, -2, 1, 0, -2, 1, 1, -2, 1, -1, -2, 1, 2, -2, 1, -2
    .byte 0, -1, 0, 0, -1, 1, 0, -1, -1, 1, -1, 0, 1, -1, 1, 1, -1, -1, -1, -1, 0, -1, -1, 1, -1, -1, -1, 0, -1, 2
    .byte 0, -1, -2, 1, -1, 2, 1, -1, -2, -1, -1, 2, -1, -1, -2, 2, -1, 0, 2, -1, 1, 2, -1, -1, 2, -1, 2, 2, -1, -2
    .byte -2, -1, 0, -2, -1, 1, -2, -1, -1, -2, -1, 2, -2, -1, -2
.section __DATA,__const
.p2align 3
p_zero: .space 96
p_speed: .double 1.0
    .space 64
p_near4: .float 4.0, 1.0                ; _gl_interact with mobs
    .long 2, 0
    .quad 0
p_leap: .float 0.4, 0
p_alert: .quad 1, 0, 0, 0
p_alertign: .quad 1, tl_creeper, 0, 0
p_alertexc: .quad 1, 0, tl_zombie, 0
p_alertif: .quad 1, 0, 0, cb_no
p_rangedmove: .double 1.0
    .long 40, 60
    .float 10.0
    .long 1
    .quad cb_shoot
p_avoid: .double 1.0, 1.2
    .float 6.0
    .long 1
    .quad 0, 0, 0
p_avoidw: .double 1.0, 1.2
    .float 6.0
    .long 0
    .quad tl_wolf, 0, 0
p_tempt: .double 1.0
    .quad tl_food
    .long 1, 0
    .double 0
p_breed: .double 1.0
    .quad 0, cb_breed
p_block: .double 1.0
    .long 3, 1
    .quad cb_none, cb_there
    .double 0
    .quad 0
p_blockw: .double 1.0
    .long 3, 1
    .quad cb_five, cb_there
    .double 0
    .quad 0
p_eat: .quad cb_ate
p_bow: .double 1.0
    .long 20, 40
    .float 15.0, 0
    .quad cb_shoot, 0
p_ranged: .double 1.0
    .long 40, 60
    .float 10.0
    .long 0
    .quad cb_shoot
p_stroll0: .double 1.0
    .long 0, 0
    .quad 0, 0, 0
p_any: .long GNTF_SEE | GNTF_MOBS, -1
    .quad tl_wolf, 0, 0, 0, 0, 0, 0
.section __DATA,__data
.p2align 3
tl_food: .long 2, 700, 701
tl_creeper: .long 1, 0
tl_zombie: .long 1, 0
tl_wolf: .long 1, 0
la: .long 'A', 0, 0                     ; name, can start, can go on
lb: .long 'B', 0, 0
lc: .long 'C', 0, 0
ld: .long 'D', 0, 0
.text
GOALDEF _lg_move, GF_MOVE, lg_use, lg_cont, lg_start, lg_stop, lg_tick
GOALDEF _lg_move2, GF_MOVE, lg_use, lg_cont, lg_start, lg_stop, lg_tick
GOALDEF _lg_look, GF_LOOK, lg_use, lg_cont, lg_start, lg_stop, lg_tick
GOALDEF _lg_noint, GF_MOVE | GF_NOINT, lg_use, lg_cont, lg_start, lg_stop, lg_tick
GOALDEF _lg_every, GF_MOVE | GF_EVERY, lg_use, lg_cont, lg_start, lg_stop, lg_tick
GOALDEF _lg_target, GF_TARGET, lg_use, lg_cont, lg_start, lg_stop, lg_tick
lg_use:
    ldr w0, [x3, #4]
    ret
lg_cont:
    ldr w0, [x3, #8]
    ret
lg_start:
    mov w0, #'s'
    b 1f
lg_stop:
    mov w0, #'e'
    b 1f
lg_tick:
    mov w0, #'t'
1:  ADR x4, lgn
    ldr w5, [x4]
    ADR x6, lgb
    add x6, x6, x5
    strb w0, [x6]
    ldr w0, [x3]
    strb w0, [x6, #1]
    strb wzr, [x6, #2]
    add w5, w5, #2
    str w5, [x4]
    ret
; lgis(cstr) -> x0 1: that is what the log says. Empties it
lgis:
    ENTER
    mov x19, x0
    ADR x1, lgb
    bl _strcmp
    mov w20, w0
    cbz w0, 1f
    ADR x1, lgb
    sub sp, sp, #16
    stp x1, x19, [sp]
    CSTR x0, "  log %s, should be %s\n"
    bl _printf
    add sp, sp, #16
1:  ADR x0, lgn
    str wzr, [x0]
    ADR x0, lgb
    strb wzr, [x0]
    cmp w20, #0
    cset x0, eq
    LEAVE

; callbacks
cb_none:                                ; writes down the cell
    ADR x4, calls
    ldr w5, [x4]
    ADR x6, cells
    mov w7, #12
    madd x6, x5, x7, x6
    cmp w5, #100
    b.hs 1f
    stp w1, w2, [x6]
    str w3, [x6, #8]
1:  add w5, w5, #1
    str w5, [x4]
    mov w0, #0
    ret
cb_five:                                ; the cell (2, 0, 1)
    cmp w1, #2
    ccmp w2, #0, #0, eq
    ccmp w3, #1, #0, eq
    cset w0, eq
    ret
cb_no:
    mov w0, #0
    ret
cb_there:
    ADR x4, calls
    ldr w5, [x4, #4]
    add w5, w5, #1
    str w5, [x4, #4]
    ret
cb_breed:
    ADR x4, calls
    ldr w5, [x4]
    add w5, w5, #1
    str w5, [x4]
    ldr w5, [x0, #EN_AGE]
    str w5, [x4, #4]
    stp x0, x1, [x4, #8]
    ldr x5, [x1, #EN_AI]
    str wzr, [x5, #AI_INLOVE]           ; the partner is the function's job
    ret
cb_ate:
    ADR x4, calls
    ldr w5, [x4]
    add w5, w5, #1
    str w5, [x4]
    ret
cb_shoot:                               ; count, then {number of the tick, power} for the first 4
    ADR x4, calls
    ldr w5, [x4]
    add w6, w5, #1
    str w6, [x4]
    cmp w5, #4
    b.hs 1f
    add x5, x4, x5, lsl #3
    ldr w6, [x4, #4]
    str w6, [x5, #8]
    str s0, [x5, #12]
1:  ret
.zerofill __DATA,__bss,cells,1200,4

; setb(w1 x, w2 y, w3 z, w4 index into pal)
setb:
    ADR x5, pal
    ldr w4, [x5, w4, uxtw #2]
    ADR x0, _stub_level
    mov w5, #0
    b _lvl_set
; getb(w1, w2, w3) -> w0 state
getb:
    ADR x0, _stub_level
    b _lvl_get
; tk(EN*, w1 ticks)
tk:
    ENTER
    mov x19, x0
    mov w20, w1
1:  cbz w20, 9f
    sub w20, w20, #1
    mov x0, x19
    bl mobtick
    b 1b
9:  LEAVE
; tries(x19, x20, w0 how often, x1 fn, x2 params) -> w0 how often it said 1. Forgets the sight each time
tries:
    stp x29, x30, [sp, #-64]!
    stp x21, x22, [sp, #16]
    stp x23, x24, [sp, #32]
    mov w21, w0
    mov x22, x1
    mov x23, x2
    mov w24, #0
1:  cbz w21, 9f
    sub w21, w21, #1
    mov x0, x19
    CKCALL _ai_begin
    mov x0, x19
    mov x1, x20
    ADR x2, gst
    mov x3, x23
    mov x16, x22
    bl _ck_call
    add w24, w24, w0
    b 1b
9:  mov w0, w24
    ldp x21, x22, [sp, #16]
    ldp x23, x24, [sp, #32]
    ldp x29, x30, [sp], #64
    ret
.macro TRIES n, goal, which, params=p_zero
    ADR x1, \goal
    ldr x1, [x1, #\which]
    ADR x2, \params
    mov w0, #\n
    bl tries
.endm

; arena(): an empty level with a stone floor at y 0, nobody in it, no player, day, Normal
arena:
    ENTER
    bl _stub_reset
    ADR x19, _stub_ens
    mov w20, #16
1:  ldr x0, [x19, #EN_AI]
    cbz x0, 2f
    mov x0, x19
    CKCALL _ai_free
2:  mov x0, x19
    mov x1, #STUB_EN
    bl _bzero
    add x19, x19, #STUB_EN
    subs w20, w20, #1
    b.ne 1b
    ADR x0, _stub_nen
    str wzr, [x0]
    ADR x0, _ai_player
    mov x1, #PV_SIZE
    bl _bzero
    ADR x0, _ai_world
    mov w1, #(AWF_BRIGHT | AWF_GRIEF)
    mov w2, #63
    stp w1, w2, [x0]
    stp wzr, wzr, [x0, #8]
    ADR x0, _stub_level
    mov w1, #2
    str w1, [x0, #LVL_DIFFICULTY]
    str xzr, [x0, #LVL_TIME]
    ADR x0, gst
    mov x1, #128
    bl _bzero
    ADR x0, calls
    mov x1, #64
    bl _bzero
    mov w19, #-32
3:  mov w20, #-32
4:  mov w1, w19
    mov w2, #0
    mov w3, w20
    mov w4, #B_STONE
    bl setb
    add w20, w20, #1
    cmp w20, #32
    b.lt 4b
    add w19, w19, #1
    cmp w19, #32
    b.lt 3b
    LEAVE
; rsave(x19): keeps its random in rcopy
rsave:
    add x0, x19, #EN_RNG
    ADR x1, rcopy
    ldp q0, q1, [x0]
    stp q0, q1, [x1]
    ret
; gst0(): a fresh state
gst0:
    ADR x0, gst
    mov x1, #128
    b _bzero

t_goals:
    ENTER
    ADR x19, ty
    ldr w0, [x19, #TY_CREEPER]
    ADR x1, tl_creeper
    str w0, [x1, #4]
    ldr w0, [x19, #TY_ZOMBIE]
    ADR x1, tl_zombie
    str w0, [x1, #4]
    ldr w0, [x19, #TY_WOLF]
    ADR x1, tl_wolf
    str w0, [x1, #4]
    bl t_select
    bl t_navval
    bl t_senses
    bl t_dropped
    bl t_float
    bl t_interact
    bl t_leap
    bl t_panic
    bl t_hurtby
    bl t_nearest
    bl t_avoid
    bl t_sun
    bl t_doors
    bl t_parent
    bl t_breed
    bl t_tempt
    bl t_block
    bl t_eat
    bl t_bow
    bl t_ranged
    bl t_stroll
    LEAVE

.macro SAY who, use, cont               ; what a logging goal answers
    ADR x0, \who
    mov w1, #\use
    mov w2, #\cont
    stp w1, w2, [x0, #4]
.endm
; goals.rs GoalSelector (vanilla GoalSelector.tick, tickRunningGoals) and Mob.serverAiStep. The mob's id is 2 and
; its first tick has age 1, so the ticks 1, 2, 4, 6 .. are full ones
t_select:
    ENTER
    bl arena
    ME TY_COW, 0.5, 1, 0.5
    ADDG x19, _lg_move, 1, la
    IS "the slot of the first goal", 0
    ADDG x19, _lg_move2, 2, lb
    IS "the slot of the second", 1
    SAY la, 1, 1
    SAY lb, 1, 1
    TICKS 1
    LOG "the better goal starts alone", "sAtA"
    bl arena
    ME TY_COW, 0.5, 1, 0.5
    ADDG x19, _lg_move, 1, la
    ADDG x19, _lg_move2, 2, lb
    SAY la, 0, 1
    TICKS 1
    LOG "the other one if it cannot", "sBtB"
    SAY la, 1, 1
    TICKS 1
    LOG "a better goal takes over", "eBsAtA"
    TICKS 1
    LOG "nothing in an odd tick", ""
    TICKS 1
    LOG "it goes on", "tA"
    SAY la, 1, 0
    TICKS 2
    LOG "stopped and started again", "eAsAtA"
    mov w0, #GF_MOVE
    str w0, [x20, #AI_GOALDIS]
    TICKS 4
    LOG "a switched-off flag", "eA"
    str wzr, [x20, #AI_GOALDIS]

    bl arena                            ; not interruptable
    ME TY_COW, 0.5, 1, 0.5
    ADDG x19, _lg_move, 1, la
    ADDG x19, _lg_noint, 2, lb
    SAY la, 0, 1
    SAY lb, 1, 1
    TICKS 1
    SAY la, 1, 1
    TICKS 1
    LOG "GF_NOINT stays", "sBtBtB"

    bl arena                            ; every tick, and the target selector first
    ME TY_COW, 0.5, 1, 0.5
    ADDG x19, _lg_every, 1, la
    ADDG x19, _lg_look, 1, lb
    ADDG x19, _lg_target, 1, lc, 1
    SAY la, 1, 1
    SAY lb, 1, 1
    SAY lc, 1, 1
    TICKS 2
    LOG "targets before goals", "sCtCsAsBtAtBtCtAtB"
    TICKS 1
    LOG "GF_EVERY in an odd tick", "tA"

    bl arena                            ; removing a running goal: remove_all_stops_the_running_goal_and_moves_the_locks
    ME TY_COW, 0.5, 1, 0.5
    ADDG x19, _lg_move, 1, la
    ADDG x19, _lg_look, 2, lb
    ADDG x19, _lg_look, 3, ld
    SAY la, 1, 1
    SAY lb, 1, 1
    SAY ld, 1, 1
    TICKS 1
    LOG "two flags, two goals", "sAsBtAtB"
    mov x0, x19
    ADR x1, _lg_move
    CKCALL _ai_goal_running
    IS "running", 1
    mov x0, x19
    ADR x1, _lg_move
    CKCALL _ai_goal_remove
    LOG "removing stops it", "eA"
    mov x0, x19
    ADR x1, _lg_move
    CKCALL _ai_goal_running
    IS "gone", 0
    TICKS 1
    LOG "the other keeps its lock", "tB"
    mov x0, x19
    CKCALL _ai_goals_clear
    LOG "clearing stops it", "eB"
    LEAVE

; nav.rs surface_position, should_recompute_path, max_fall_distance; control.rs body_rotation_tick, with their tests
t_navval:
    ENTER
    bl _stub_reset
    bl arena
    bl _stub_reset
    ME TY_COW, 0.5, 1, 0.5
.macro SURF name, y, want
    mov x0, x19
    mov w1, #4
    MOV32 w2, \y
    mov w3, #4
    CKCALL _nav_surface
    MOV32 w9, \want
    mov w10, w0
    cmp w0, w9
    cset x0, eq
    CHECK "\name", x10
.endm
    SURF "surface far above", 2000000000, 2000000001
    SURF "surface far below", 0x88CA6C00, 64
    SURF "surface at the top", 63, 64
    SURF "surface in the middle", 0, 64
    BLOCK 4, 63, 4, B_TORCH
    SURF "surface above a torch", 100, 64
    SURF "surface at a torch", 63, 63
    BLOCK 4, 63, 4, 0
    BLOCK 4, 5, 4, B_STONE
    BLOCK 4, 6, 4, B_STONE
    BLOCK 4, 7, 4, B_STONE
    SURF "surface inside stone", 6, 8
    SURF "surface over stone", 20, 8

.macro SHOULD name, x, y, z, want
    mov x0, x19
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    CKCALL _nav_should
    IS "\name", \want
.endm
    AT x19, 0.5, 0.0, 0.5
    SHOULD "recompute without a path", 5, 0, 0, 0
    mov x0, #AI_PATH
    add x21, x20, x0
    mov w0, #1
    mov w1, #11
    stp w0, w1, [x21, #PH_HAS]
    str wzr, [x21, #PH_NEXT]
    add x1, x21, #PH_NODES
    mov w0, #0
    mov w2, #PT_WALKABLE
1:  stp w0, wzr, [x1], #8
    stp wzr, w2, [x1], #8
    add w0, w0, #1
    cmp w0, #11
    b.lt 1b
    SHOULD "recompute in the middle", 5, 0, 0, 1
    SHOULD "recompute above", 5, 5, 0, 1
    SHOULD "recompute too far", 5, 12, 0, 0
    SHOULD "recompute behind", -9, 0, 0, 0
    ldr w0, [x20, #AI_FLAGS]
    orr w1, w0, #AIF_DELAYED
    str w1, [x20, #AI_FLAGS]
    SHOULD "recompute while one waits", 5, 0, 0, 0
    ldr w0, [x20, #AI_FLAGS]
    and w0, w0, #~AIF_DELAYED
    str w0, [x20, #AI_FLAGS]
    mov w0, #11
    str w0, [x21, #PH_NEXT]
    SHOULD "recompute a done path", 5, 0, 0, 0

.macro FALL name, want
    mov x0, x19
    CKCALL _nav_maxfall
    IS "\name", \want
.endm
    FALL "fall without a target", 3
    PLAYER 3, 1, 0.5
    mov x0, x19
    mov x1, #1
    CKCALL _ai_set_target
    ADR x21, _stub_level
    str wzr, [x21, #LVL_DIFFICULTY]
    FALL "fall in Peaceful", 4
    mov w0, #1
    str w0, [x21, #LVL_DIFFICULTY]
    FALL "fall in Easy", 8
    mov w0, #2
    str w0, [x21, #LVL_DIFFICULTY]
    FALL "fall in Normal", 12
    mov w0, #3
    str w0, [x21, #LVL_DIFFICULTY]
    FALL "fall in Hard", 16
    fmov s0, #2.0
    str s0, [x19, #EN_HEALTH]
    FALL "fall when nearly dead", 3
    ME TY_CREEPER, 0.5, 1, 0.5
    FALL "a creeper's fall without a target", 3
    mov x0, x19
    mov x1, #1
    CKCALL _ai_set_target
    FALL "a creeper's fall", 22
    fmov s0, #4.0
    str s0, [x19, #EN_HEALTH]
    FALL "a hurt creeper's fall", 6

    bl arena                            ; the body follows the head of a standing mob, but not under a rider
    mov w22, #0
2:  ME TY_SPIDER, 0.5, 1, 0.5
    FLT s0, 40.0
    str s0, [x19, #EN_HEADYAW]
    str wzr, [x19, #EN_BODYYAW]
    cbz w22, 3f
    ldr w0, [x20, #AI_FLAGS]
    orr w0, w0, #AIF_MOBRIDER
    str w0, [x20, #AI_FLAGS]
3:  mov w21, #30
4:  mov x0, x19
    CKCALL _ai_body
    subs w21, w21, #1
    b.ne 4b
    ldr s0, [x19, #EN_BODYYAW]
    fcvtzs w0, s0
    cbnz w22, 5f
    IS "a free mob's body", 40
    mov w22, #1
    b 2b
5:  IS "a ridden mob's body", 0
    FLT s0, 90.0
    str s0, [x19, #EN_YAW]
    AT x19, 1.5, 1, 0.5
    mov x0, x19
    CKCALL _ai_body
    ldr s0, [x19, #EN_BODYYAW]
    fcvtzs w0, s0
    IS "a ridden mob's body walking", 90

    bl arena                            ; no paths in the air, except for one that rides something
    ME TY_COW, 0.5, 4, 0.5
    str wzr, [x19, #EN_FLAGS]
    mov w0, #EF2_ALIVE
    str w0, [x19, #EN_FLAGS]
.macro CREATE name, want
    mov x0, x19
    mov w1, #5
    mov w2, #1
    mov w3, #0
    mov w4, #0
    CKCALL _nav_create
    cmp x0, #0
    cset w0, ne
    IS "\name", \want
.endm
    CREATE "a path in the air", 0
    ldr w0, [x20, #AI_FLAGS]
    orr w0, w0, #AIF_SEATED
    str w0, [x20, #AI_FLAGS]
    CREATE "a path while seated", 1
    LEAVE

; world.rs sight; goals.rs forCombat
t_senses:
    ENTER
    bl arena
    ME TY_COW, 0.5, 1, 0.5
    PLAYER 4.5, 1, 0.5
.macro SEES name, want
    mov x0, x19
    mov x1, #1
    CKCALL _ai_sees
    IS "\name", \want
.endm
    SEES "sees the player", 1
    BLOCK 2, 1, 0, B_STONE
    BLOCK 2, 2, 0, B_STONE
    BLOCK 2, 3, 0, B_STONE
    SEES "remembered for the tick", 1
    mov x0, x19
    CKCALL _ai_begin
    SEES "a wall", 0
    BLOCK 2, 1, 0, B_WATER
    BLOCK 2, 2, 0, B_WATER
    BLOCK 2, 3, 0, B_WATER
    SEES "the wall is remembered too", 0
    mov x0, x19
    CKCALL _ai_begin
    SEES "through water", 1
.macro CLEARS name, fluids, want
    ADR x0, _stub_level
    ADR x1, c_from
    ADR x2, c_to
    mov w3, #\fluids
    CKCALL _ai_clear
    IS "\name", \want
.endm
    CLEARS "clear through water", 0, 1
    CLEARS "water in the way", 1, 0
    ADR x22, _ai_player
.macro COMBAT name, range, want
    mov x0, x19
    CKCALL _ai_begin
    mov x0, x19
    mov x1, #1
    DBL d0, \range
    CKCALL _ai_can_target
    IS "\name", \want
.endm
    COMBAT "a target in range", 4.0, 1
    COMBAT "a target out of range", 3.9, 0
    DBL d0, 0.5
    str d0, [x22, #PV_VIS]
    COMBAT "half visible", 7.9, 0
    COMBAT "half visible, close enough", 8.0, 1
    str xzr, [x22, #PV_VIS]
    ldr w0, [x22, #PV_FLAGS]
    orr w1, w0, #TIF_HIDDEN
    str w1, [x22, #PV_FLAGS]
    COMBAT "one that cannot be an enemy", 16.0, 0
    ldr w0, [x22, #PV_FLAGS]
    and w0, w0, #~TIF_HIDDEN
    str w0, [x22, #PV_FLAGS]
    ADR x0, _stub_level
    str wzr, [x0, #LVL_DIFFICULTY]
    COMBAT "Peaceful", 16.0, 0
    ; a_worn_head_hides_the_player_only_from_its_own_type: 16 blocks, halved to 8, the player 10 away
    bl arena
    ME TY_ZOMBIE, 0.5, 1, 0.5
    PLAYER 10.5, 1, 0.5
    COMBAT "10 blocks away", 16.0, 1
    ADR x9, ty
    ldr w0, [x9, #TY_ZOMBIE]
    add w0, w0, #1
    str w0, [x22, #PV_HEADTYPE]
    COMBAT "wearing its head", 16.0, 0
    ADR x9, ty
    ldr w0, [x9, #TY_SKELETON]
    add w0, w0, #1
    str w0, [x22, #PV_HEADTYPE]
    COMBAT "wearing another head", 16.0, 1
    LEAVE
.section __TEXT,__const
.p2align 3
c_from: .double 0.5, 1.5, 0.5
c_to: .double 4.5, 1.5, 0.5
.text

; _ai_begin drops a player no mob may have as a target (phantom.rs and vanish_target_tests.rs)
t_dropped:
    ENTER
.macro DROPS name, type, flags, diff, target, hurtby
    bl arena
    ME \type, 0.5, 1, 0.5
    PLAYER 4.5, 1, 0.5
    ADR x0, _ai_player
    mov w1, #(TIF_PRESENT | \flags)
    str w1, [x0, #PV_FLAGS]
    ldr x0, [x19, #EN_LEVEL]
    mov w1, #\diff
    str w1, [x0, #LVL_DIFFICULTY]
    mov x0, x19
    mov x1, #1
    CKCALL _ai_set_target
    add x0, x20, #AI_HURTBY
    mov x1, #1
    CKCALL _ai_remember
    ldr w0, [x19, #EN_AGE]
    str w0, [x20, #AI_HURTBYAGE]
    mov x0, x19
    CKCALL _ai_begin
    ldr x0, [x19, #EN_TARGET]
    IS "\name: target", \target
    ldr x0, [x20, #AI_TGT+WH_WHO]
    IS "\name: target record", \target
    ldr x0, [x20, #AI_HURTBY+WH_WHO]
    IS "\name: attacker", \hurtby
.endm
    DROPS "zombie, survival", TY_ZOMBIE, TIF_ALIVE, 2, 1, 1
    DROPS "zombie, creative", TY_ZOMBIE, (TIF_ALIVE | TIF_CREATIVE), 2, 0, 1
    DROPS "zombie, spectator", TY_ZOMBIE, (TIF_ALIVE | TIF_SPECTATOR), 2, 0, 1
    DROPS "zombie, hidden", TY_ZOMBIE, (TIF_ALIVE | TIF_HIDDEN), 2, 0, 1
    DROPS "zombie, Peaceful", TY_ZOMBIE, TIF_ALIVE, 0, 0, 1
    DROPS "zombie, dead player", TY_ZOMBIE, 0, 2, 0, 0
    DROPS "phantom, creative", TY_PHANTOM, (TIF_ALIVE | TIF_CREATIVE), 2, 1, 1
    DROPS "phantom, creative spectator", TY_PHANTOM, (TIF_ALIVE | TIF_CREATIVE | TIF_SPECTATOR), 2, 0, 1
    DROPS "phantom, Peaceful", TY_PHANTOM, TIF_ALIVE, 0, 0, 1
    DROPS "golem, survival", TY_GOLEM, TIF_ALIVE, 2, 1, 1
    DROPS "golem, creative", TY_GOLEM, (TIF_ALIVE | TIF_CREATIVE), 2, 0, 0
    DROPS "zombified piglin, creative", TY_ZPIGLIN, (TIF_ALIVE | TIF_CREATIVE), 2, 0, 0
    LEAVE

; Float: deeper than the jump threshold, then 80 of 100 ticks
t_float:
    ENTER
    bl arena
    ME TY_COW, 0.5, 1, 0.5
    GC _gl_float, GL_USE
    IS "floats on land", 0
    DBL d0, 0.4
    str d0, [x19, #E_WATERH]
    GC _gl_float, GL_USE
    IS "floats in shallow water", 0
    DBL d0, 0.41
    str d0, [x19, #E_WATERH]
    GC _gl_float, GL_USE
    IS "floats", 1
    str xzr, [x19, #E_WATERH]
    ldr w0, [x19, #EN_FLAGS]
    orr w0, w0, #EF2_INLAVA
    str w0, [x19, #EN_FLAGS]
    GC _gl_float, GL_USE
    IS "floats in lava", 1
    mov w21, #0
    mov w22, #2000
1:  ldr w0, [x20, #AI_FLAGS]
    and w0, w0, #~AIF_JUMP
    str w0, [x20, #AI_FLAGS]
    GC _gl_float, GL_TICK
    ldr w0, [x20, #AI_FLAGS]
    and w0, w0, #AIF_JUMP
    add w21, w21, w0
    subs w22, w22, #1
    b.ne 1b
    mov w0, w21
    BETWEEN "jumps while floating, of 2000", 1530, 1670
    LEAVE

; LookAtPlayer over mobs
t_interact:
    ENTER
    bl arena
    ME TY_COW, 0.5, 1, 0.5
    ADDG x19, _gl_interact, 1, p_near4
    PLAYER 0.5, 1, 3.5
    TICKS 6
    mov x0, x19
    ADR x1, _gl_interact
    CKCALL _ai_goal_running
    IS "looks at mobs, not at the player", 0
    MOB 1, TY_WOLF, 3.5, 1, 0.5
    TICKS 14
    mov x0, x19
    ADR x1, _gl_interact
    CKCALL _ai_goal_running
    IS "looks at the wolf", 1
    ldr s0, [x19, #EN_HEADYAW]
    fcvtns w0, s0
    IS "turned to the wolf", -90
    LEAVE

; LeapAtTarget: 2 to 4 blocks away, on the ground, one in three
t_leap:
    ENTER
    bl arena
    ME TY_WOLF, 0.5, 1, 0.5
    TRIES 50, _gl_leap, GL_USE, p_leap
    IS "leaps without a target", 0
    PLAYER 3.5, 1, 0.5
    mov x0, x19
    mov x1, #1
    CKCALL _ai_set_target
    TRIES 3000, _gl_leap, GL_USE, p_leap
    BETWEEN "leaps, of 3000", 900, 1100
    PLAYER 2.4, 1, 0.5
    TRIES 200, _gl_leap, GL_USE, p_leap
    IS "leaps when too near", 0
    PLAYER 4.6, 1, 0.5
    TRIES 200, _gl_leap, GL_USE, p_leap
    IS "leaps when too far", 0
    PLAYER 3.5, 1, 0.5
    GC _gl_leap, GL_CONT, p_leap
    IS "a leap ends on the ground", 0
    mov w0, #EF2_ALIVE
    str w0, [x19, #EN_FLAGS]
    GC _gl_leap, GL_CONT, p_leap
    IS "a leap goes on in the air", 1
    TRIES 200, _gl_leap, GL_USE, p_leap
    IS "leaps in the air", 0
    mov w0, #(EF2_ALIVE | EF2_GROUND)
    str w0, [x19, #EN_FLAGS]
1:  GC _gl_leap, GL_USE, p_leap
    cbz w0, 1b
    DBL d0, 0.1
    DBL d1, 0.7
    DBL d2, 0.2
    stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
    GC _gl_leap, GL_START, p_leap
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    fmov d8, d1
    fmov d9, d2
    DIS "leap x", d0, 0.42000000000000004
    DIS "leap z", d9, 0.04000000000000001
    FLT s0, 0.4
    fcvt d0, s0
    fcmp d0, d8
    cset x0, eq
    CHECK "leap y", #0
    LEAVE

; dmg(cstr name) -> w0 damage type id
dmg:
    mov x1, x0
    CSTR x0, "minecraft:damage_type"
    b _reg_find
.macro HURT en, type, who
    CSTR x0, "\type"
    bl dmg
    mov w1, w0
    mov x2, \who
    mov x0, \en
    CKCALL _ai_on_hurt
.endm
; Panic, should_panic and water_pos (animal_panic.rs)
t_panic:
    ENTER
    bl arena
    ME TY_COW, 0.5, 1, 0.5
    mov w0, #100
    str w0, [x19, #EN_AGE]
    TRIES 30, _gl_panic, GL_USE, p_speed
    IS "panics unhurt", 0
    mov w0, #20
    str w0, [x19, #EN_FIRE]
    TRIES 30, _gl_panic, GL_USE, p_speed
    IS "panics only because it burns", 0
    str wzr, [x19, #EN_FIRE]
    HURT x19, "minecraft:drown", #0
    TRIES 30, _gl_panic, GL_USE, p_speed
    IS "panics after drowning damage", 0
    HURT x19, "minecraft:cactus", #0
    TRIES 400, _gl_panic, GL_USE, p_speed ; 1 in 9 heights, ten attempts: 0.69
    BETWEEN "panics after a cactus, of 400", 240, 315
    mov w0, #140
    str w0, [x19, #EN_AGE]
    TRIES 400, _gl_panic, GL_USE, p_speed
    BETWEEN "panics 40 ticks later, of 400", 240, 315
    mov w0, #141
    str w0, [x19, #EN_AGE]
    TRIES 30, _gl_panic, GL_USE, p_speed
    IS "panics 41 ticks later", 0
    mov w0, #120
    str w0, [x19, #EN_AGE]
    BLOCK -4, 1, 0, B_WATER             ; 4 away
    BLOCK 1, 1, 2, B_WATER              ; 3 away, +z before -z
    BLOCK 1, 1, -2, B_WATER
    mov w0, #20
    str w0, [x19, #EN_FIRE]
    GC _gl_panic, GL_USE, p_speed
    IS "burning, to the water", 1
    ADR x21, gst
    ldp d8, d9, [x21]
    ldr d10, [x21, #16]
    DIS "water x", d8, 1.0
    DIS "water y", d9, 1.0
    DIS "water z", d10, 2.0
    BLOCK 0, 1, 0, 15                   ; standing on a carpet it does not look for water
    mov w22, #0
    mov w23, #50
1:  GC _gl_panic, GL_USE, p_speed
    ldp d8, d9, [x21]
    ldr d10, [x21, #16]
    fmov d0, #1.0
    fmov d1, #2.0
    fcmp d8, d0
    fccmp d9, d0, #0, eq
    fccmp d10, d1, #0, eq
    cset w1, eq
    and w0, w0, w1
    add w22, w22, w0
    subs w23, w23, #1
    b.ne 1b
    mov w0, w22
    IS "to the water from a carpet", 0
    BLOCK 0, 1, 0, 0
    GC _gl_panic, GL_USE, p_speed
    GC _gl_panic, GL_START, p_speed
    ldr w0, [x20, #AI_FLAGS]
    ubfx w0, w0, #2, #1
    IS "AIF_PANIC", 1
    mov x0, x19
    CKCALL _nav_done
    IS "panic walks", 0
    GC _gl_panic, GL_STOP, p_speed
    ldr w0, [x20, #AI_FLAGS]
    ubfx w0, w0, #2, #1
    IS "AIF_PANIC after", 0
    LEAVE

.macro TARGETIS en, want, name
    mov x0, \en
    CKCALL _ai_target
    mov x9, x0
    cmp x0, \want
    cset x0, eq
    CHECK "\name", x9
.endm
; HurtByTarget: who it answers, whom it alerts
t_hurtby:
    ENTER
    mov w28, #0                         ; run
1:  bl arena
    ME TY_ZOMBIE, 0.5, 1, 0.5
    mov w0, #10                         ; a hit at age 0 is never answered, in Horizon either
    str w0, [x19, #EN_AGE]
    MOB 1, TY_ZOMBIE, 10.5, 1, 0.5      ; near
    mov x21, x0
    MOB 2, TY_ZOMBIE, 0.5, 1, 9.5       ; has a target
    mov x22, x0
    MOB 3, TY_CREEPER, 3.5, 1, 0.5      ; another kind
    mov x23, x0
    MOB 4, TY_ZOMBIE, 0.5, 11.9, 0.5    ; just within 11 blocks above
    mov x24, x0
    MOB 5, TY_ZOMBIE, 0.5, 12.1, 0.5
    mov x25, x0
    MOB 6, TY_ZOMBIE, 25.5, 1, 0.5      ; follow range below makes this one too far
    mov x26, x0
    DBL d0, 20.0
    str d0, [x20, #AI_FOLLOW]
    mov x0, x22
    mov x1, x23
    CKCALL _ai_set_target
    PLAYER 2.5, 1, 2.5
    ADR x27, _ai_world
    cmp w28, #1
    b.ne 2f
    ldr w0, [x27, #AW_FLAGS]            ; universal anger leaves the player's hits to other goals
    orr w0, w0, #AWF_UNIANGER
    str w0, [x27, #AW_FLAGS]
2:  cmp w28, #2
    b.eq 3f
    cmp w28, #3
    b.eq 4f
    ADDG x19, _gl_hurt_by, 1, p_alert, 1
    HURT x19, "minecraft:player_attack", #1
    b 5f
3:  ADDG x19, _gl_hurt_by, 1, p_alertign, 1
    HURT x19, "minecraft:mob_attack", x23
    b 5f
4:  ADDG x19, _gl_hurt_by, 1, p_alertexc, 1
    HURT x19, "minecraft:mob_attack", x23
5:  TICKS 2                             ; ages 11 and 12
    cmp w28, #0
    b.ne 6f
    TARGETIS x19, #1, "answers the player"
    TARGETIS x21, #1, "alerts a near one"
    TARGETIS x22, x23, "leaves one with a target alone"
    TARGETIS x23, #0, "leaves other kinds alone"
    TARGETIS x24, #1, "alerts 11 blocks up"
    TARGETIS x25, #0, "not higher"
    TARGETIS x26, #0, "not beyond the follow range"
    b 9f
6:  cmp w28, #3
    b.eq 7f
    TARGETIS x19, #0, "ignores this attacker"
    TARGETIS x21, #0, "and alerts nobody"
    b 9f
7:  TARGETIS x19, x23, "answers the creeper"
    TARGETIS x21, #0, "alerts no excepted type"
9:  add w28, w28, #1
    cmp w28, #4
    b.lt 1b
    bl arena                            ; a creative player, and one answer per hit
    ME TY_ZOMBIE, 0.5, 1, 0.5
    PLAYER 2.5, 1, 2.5
    ADR x21, _ai_player
    ldr w22, [x21, #PV_FLAGS]
    orr w0, w22, #TIF_CREATIVE
    str w0, [x21, #PV_FLAGS]
    mov w0, #50
    str w0, [x19, #EN_AGE]
    HURT x19, "minecraft:player_attack", #1
    GC _gl_hurt_by, GL_USE
    IS "answers a creative player", 0
    str w22, [x21, #PV_FLAGS]
    GC _gl_hurt_by, GL_USE
    IS "answers the hit", 1
    GC _gl_hurt_by, GL_START
    GC _gl_hurt_by, GL_USE
    IS "answers the same hit again", 0
    mov w0, #51
    str w0, [x19, #EN_AGE]
    HURT x19, "minecraft:player_attack", #1
    GC _gl_hurt_by, GL_USE
    IS "answers the next hit", 1
    mov w28, #0                         ; pets: 0 hit by a creeper, 1 by their owner, 2 a filter that says no
10: bl arena
.macro TAME en, owner
    ldr x9, [\en, #EN_AI]
    ldr w10, [x9, #AI_FLAGS]
    mov w11, #AIF_TAME
    orr w10, w10, w11
    str w10, [x9, #AI_FLAGS]
    mov w10, #\owner
    str w10, [\en, #EN_OWNER]
.endm
    ME TY_WOLF, 0.5, 1, 0.5
    mov w0, #10
    str w0, [x19, #EN_AGE]
    TAME x19, 1
    MOB 1, TY_WOLF, 3.5, 1, 0.5
    mov x21, x0
    TAME x21, 1
    MOB 2, TY_WOLF, 0.5, 1, 3.5
    mov x22, x0
    TAME x22, 9
    MOB 3, TY_WOLF, 3.5, 1, 3.5
    mov x23, x0
    MOB 4, TY_CREEPER, -2.5, 1, 0.5
    mov x24, x0
    PLAYER -2.5, 1, 3.5
    cmp w28, #1
    csinc x25, x24, xzr, ne
    cmp w28, #2
    b.eq 11f
    ADDG x19, _gl_hurt_by, 1, p_alert, 1
    b 12f
11: ADDG x19, _gl_hurt_by, 1, p_alertif, 1
12: HURT x19, "minecraft:mob_attack", x25
    TICKS 2
    cmp w28, #1                         ; never its own owner (spares_target)
    csel x26, xzr, x25, eq
    TARGETIS x19, x26, "a pet answers"
    cmp w28, #0
    csel x26, x25, xzr, eq
    TARGETIS x21, x26, "a pet of the same owner"
    TARGETIS x22, #0, "a pet of another owner"
    TARGETIS x23, #0, "a wild one"
    add w28, w28, #1
    cmp w28, #3
    b.lt 10b
    bl arena                            ; ai.rs after_hurt, hurt_by.rs resolve: #no_anger_from_wind_charge
    ME TY_ZOMBIE, 0.5, 1, 0.5
    PLAYER 2.5, 1, 2.5
    mov w0, #500
    str w0, [x19, #EN_NOACTION]
    str w0, [x19, #EN_AGE]
    HURT x19, "minecraft:wind_charge", #1
    ldr w0, [x19, #EN_NOACTION]
    IS "a hit ends the idling", 0
    ldr w0, [x20, #AI_HURTBY]
    IS "a zombie forgives a wind charge", 0
    ME TY_WOLF, 0.5, 1, 0.5
    HURT x19, "minecraft:wind_charge", #1
    ldr w0, [x20, #AI_HURTBY]
    IS "a wolf does not", 1
    LEAVE

; NearestTarget over mobs: the nearest it sees, by type
t_nearest:
    ENTER
    bl arena
    ME TY_ZOMBIE, 0.5, 1, 0.5
    DBL d0, 16.0
    str d0, [x20, #AI_FOLLOW]
    MOB 1, TY_WOLF, 0.5, 1, 9.5
    mov x21, x0
    MOB 2, TY_WOLF, 6.5, 1, 0.5
    mov x22, x0
    MOB 3, TY_CREEPER, 2.5, 1, 0.5
    ADDG x19, _gl_nearest, 1, p_any, 1
    TICKS 1
    TARGETIS x19, x22, "the nearest wolf"
    AT x22, 20.0, 1, 0.5
    TICKS 1
    TARGETIS x19, x21, "then the other wolf"
    AT x21, 20.0, 1, 0.5
    TICKS 2
    TARGETIS x19, #0, "nobody in range"
    LEAVE

; AvoidEntity
t_avoid:
    ENTER
    bl arena
    ME TY_COW, 0.5, 1, 0.5
    PLAYER 4.5, 1, 0.5
    TRIES 400, _gl_avoid, GL_USE, p_avoid ; 1 in 15 heights has a floor, 0.64 of the directions fit: 0.35
    BETWEEN "runs from the player, of 400", 105, 180
1:  GC _gl_avoid, GL_USE, p_avoid
    cbz w0, 1b
    mov w0, #AI_PEND                    ; where to: not nearer to the player than now
    add x21, x20, x0
    ldr w0, [x21, #PH_TARGET]
    ldr w1, [x21, #PH_TARGET+8]
    sub w0, w0, #4
    mul w0, w0, w0
    madd w0, w1, w1, w0
    BETWEEN "runs away", 12, 1000
    GC _gl_avoid, GL_START, p_avoid
    ldr d8, [x20, #AI_NSPD]
    DIS "walks at first", d8, 1.0
    GC _gl_avoid, GL_TICK, p_avoid
    ldr d8, [x20, #AI_NSPD]
    DIS "sprints when near", d8, 1.2
    PLAYER 7.5, 1, 0.5                  ; 7 blocks
    GC _gl_avoid, GL_TICK, p_avoid
    ldr d8, [x20, #AI_NSPD]
    DIS "walks when far", d8, 1.0
    mov x0, x19
    CKCALL _nav_stop
    TRIES 40, _gl_avoid, GL_USE, p_avoid
    IS "runs from 7 blocks away", 0
    PLAYER 4.5, 1, 0.5
    ADR x21, _stub_level
    str wzr, [x21, #LVL_DIFFICULTY]
    TRIES 40, _gl_avoid, GL_USE, p_avoid
    IS "runs in Peaceful", 0
    mov w0, #2
    str w0, [x21, #LVL_DIFFICULTY]
    BLOCK 2, 1, 0, B_STONE
    BLOCK 2, 2, 0, B_STONE
    BLOCK 2, 3, 0, B_STONE
    TRIES 40, _gl_avoid, GL_USE, p_avoid
    IS "runs from behind a wall", 0
    TRIES 40, _gl_avoid, GL_USE, p_avoidw
    IS "runs from no wolf", 0
    MOB 1, TY_WOLF, 0.5, 1, 4.5
    TRIES 400, _gl_avoid, GL_USE, p_avoidw
    BETWEEN "runs from a wolf, of 400", 105, 180
    LEAVE

; draws(x19): the mob's random is where ten tries of hide_pos leave it -> w0 1; 0 draws -> w0 0; else 2
t_sundraws:
    ENTER
    ADR x20, rcopy
    ldr x0, [x20]
    ldr x1, [x19, #EN_RNG]
    mov w22, #0
    cmp x0, x1
    b.eq 9f
    mov w21, #10
1:  mov x0, x20
    mov w1, #20
    bl _lr_bound
    mov x0, x20
    mov w1, #6
    bl _lr_bound
    mov x0, x20
    mov w1, #20
    bl _lr_bound
    subs w21, w21, #1
    b.ne 1b
    ldr x0, [x20]
    ldr x1, [x19, #EN_RNG]
    cmp x0, x1
    mov w22, #1
    cinc w22, w22, ne
9:  mov w0, w22
    LEAVE
; FleeSun, RestrictSun
t_sun:
    ENTER
    bl arena
    ME TY_SKELETON, 0.5, 1, 0.5
    ADR x21, _ai_world
.macro SUN name, draws
    bl rsave
    GC _gl_flee_sun, GL_USE, p_speed
    IS "\name", 0
    bl t_sundraws
    IS "\name (draws)", \draws
.endm
    SUN "flees the sun unburnt", 0
    mov w0, #20
    str w0, [x19, #EN_FIRE]
    SUN "finds shade in the open", 1
    PLAYER 3.5, 1, 0.5
    mov x0, x19
    mov x1, #1
    CKCALL _ai_set_target
    SUN "flees the sun with a target", 0
    mov x0, x19
    mov x1, #0
    CKCALL _ai_set_target
    ADR x0, _stub_light
    str wzr, [x0]
    SUN "flees the sun in the shade", 0
    ADR x0, _stub_light
    mov w1, #0xF0
    str w1, [x0]
    GC _gl_restrict_sun, GL_USE
    IS "avoids the sun by day", 1
    GC _gl_restrict_sun, GL_START
    ldr w0, [x20, #AI_FLAGS]
    ubfx w0, w0, #4, #1
    IS "AIF_AVOIDSUN", 1
    GC _gl_restrict_sun, GL_STOP
    ldr w0, [x20, #AI_FLAGS]
    ubfx w0, w0, #4, #1
    IS "AIF_AVOIDSUN after", 0
    mov w0, #700                        ; a hat
    mov w1, #1
    add x2, x19, #(EN_EQUIP + 5*SK_SIZE)
    stp w0, w1, [x2]
    GC _gl_restrict_sun, GL_USE
    IS "avoids the sun with a hat", 0
    SUN "flees the sun with a hat", 0
    str xzr, [x19, #EN_EQUIP + 5*SK_SIZE]
    ldr w0, [x21, #AW_FLAGS]
    and w0, w0, #~AWF_BRIGHT
    str w0, [x21, #AW_FLAGS]
    GC _gl_restrict_sun, GL_USE
    IS "avoids the sun at night", 0
    SUN "flees the sun at night", 0
    LEAVE

; a path (1,1,0) (2,1,0) (3,1,0) at its second node, and a door in the middle; w0, w1 = the halves in pal
doorway:
    ENTER
    mov w21, w0
    mov w22, w1
    bl arena
    ME TY_ZOMBIE, 1.5, 1, 0.5
    mov w1, #2
    mov w2, #1
    mov w3, #0
    mov w4, w21
    bl setb
    mov w1, #2
    mov w2, #2
    mov w3, #0
    mov w4, w22
    bl setb
    mov w0, #AI_PATH
    add x0, x20, x0
    mov w1, #1
    mov w2, #3
    stp w1, w2, [x0, #PH_HAS]
    str w1, [x0, #PH_NEXT]
    add x0, x0, #PH_NODES
    mov w3, #PT_WALKABLE
1:  stp w1, wzr, [x0]
    mov w4, #1
    str w4, [x0, #4]
    stp wzr, w3, [x0, #8]
    add x0, x0, #16
    add w1, w1, #1
    cmp w1, #4
    b.lt 1b
    LEAVE
.macro DOORWAY lower
    mov w0, #\lower
    mov w1, #(\lower + 1)
    bl doorway
    ADR x19, _stub_ens
    ldr x20, [x19, #EN_AI]
    bl gst0
.endm
.macro BUMP                             ; horizontal collision
    ldr w0, [x19, #EN_FLAGS]
    orr w0, w0, #EF2_HCOLLIDE
    str w0, [x19, #EN_FLAGS]
.endm
; dopen() -> w0: bit 0 the lower half is open, bit 1 the upper; 4 both gone
dopen:
    ENTER
    mov w19, #0
    mov w20, #0
1:  mov w1, #2
    add w2, w20, #1
    mov w3, #0
    bl getb
    cbz w0, 3f
    CSTR x1, "open"
    bl _st_get_str
    cbz x0, 2f
    ldrb w0, [x0]
    cmp w0, #'t'
    cset w0, eq
    lsl w0, w0, w20
    orr w19, w19, w0
    b 2f
3:  add w19, w19, #2
2:  add w20, w20, #1
    cmp w20, #2
    b.lt 1b
    mov w0, w19
    LEAVE
; doors.rs: Interact, RaiderOpenDoor, BreakDoor
t_doors:
    ENTER
    DOORWAY B_DOOR
    GC _gl_open_door, GL_USE
    IS "opens a door it did not bump into", 0
    BUMP
    GC _gl_open_door, GL_USE
    IS "opens the door", 1
    GC _gl_open_door, GL_START
    bl dopen
    and w0, w0, #2
    IS "the door is open", 2
    GC _gl_open_door, GL_CONT
    IS "RaiderOpenDoor never goes on", 0
    GC _gl_open_door, GL_STOP
    bl dopen
    IS "the door is shut again", 0
    DOORWAY 12                          ; iron
    BUMP
    GC _gl_open_door, GL_USE
    IS "opens an iron door", 0

    DOORWAY B_DOOR
    BUMP
    ADR x21, _stub_level
    ADR x22, _ai_world
    GC _gl_break_door, GL_USE
    IS "breaks a door in Normal", 0
    mov w0, #3
    str w0, [x21, #LVL_DIFFICULTY]
    str wzr, [x22, #AW_FLAGS]
    GC _gl_break_door, GL_USE
    IS "breaks a door without griefing", 0
    mov w0, #AWF_GRIEF
    str w0, [x22, #AW_FLAGS]
    GC _gl_break_door, GL_USE
    IS "breaks the door", 1
    GC _gl_break_door, GL_START
    mov w23, #0
1:  GC _gl_break_door, GL_CONT
    cbz w0, 2f
    GC _gl_break_door, GL_TICK
    add w23, w23, #1
    mov w1, #2
    mov w2, #2
    mov w3, #0
    bl getb
    cbz w0, 2f
    cmp w23, #300
    b.lt 1b
2:  mov w0, w23
    IS "ticks until the door is gone", 240
    ldr w0, [x19, #EN_SWING]
    cmp w0, #0
    cset w0, ne
    IS "swings at it", 1
    DOORWAY B_DOOR                      ; too far from the door
    BUMP
    mov w0, #3
    str w0, [x21, #LVL_DIFFICULTY]
    GC _gl_break_door, GL_USE
    GC _gl_break_door, GL_START
    AT x19, 0.4, 1, 0.5
    GC _gl_break_door, GL_CONT
    IS "goes on 2.6 blocks away", 0
    LEAVE

; FollowParent
t_parent:
    ENTER
    bl arena
    ME TY_COW, 0.5, 1, 0.5
    MOB 1, TY_COW, 5.5, 1, 0.5
    mov x21, x0
    GC _gl_follow_parent, GL_USE, p_speed
    IS "a grown one follows", 0
    mov w0, #-1000
    str w0, [x20, #AI_GROWTH]
    GC _gl_follow_parent, GL_USE, p_speed
    IS "a calf follows", 1
    GC _gl_follow_parent, GL_START, p_speed
    GC _gl_follow_parent, GL_TICK, p_speed
    mov x0, x19
    CKCALL _nav_done
    IS "follows on a path", 0
    AT x21, 3.4, 1, 0.5
    GC _gl_follow_parent, GL_CONT, p_speed
    IS "goes on nearer than 3", 0
    GC _gl_follow_parent, GL_USE, p_speed
    IS "follows nearer than 3", 0
    AT x21, 16.4, 1, 0.5
    GC _gl_follow_parent, GL_CONT, p_speed
    IS "goes on within 16", 1
    AT x21, 16.6, 1, 0.5
    GC _gl_follow_parent, GL_CONT, p_speed
    IS "goes on beyond 16", 0
    AT x21, 8.4, 1, 0.5
    GC _gl_follow_parent, GL_USE, p_speed
    IS "follows within 8", 1
    AT x21, 8.6, 1, 0.5
    GC _gl_follow_parent, GL_USE, p_speed
    IS "follows beyond 8", 0
    AT x21, 5.5, 1, 0.5
    ldr w0, [x21, #EN_FLAGS]
    orr w0, w0, #EF2_BABY
    str w0, [x21, #EN_FLAGS]
    GC _gl_follow_parent, GL_USE, p_speed
    IS "follows another calf", 0
    ADR x0, ty
    ldr w0, [x0, #TY_WOLF]
    str w0, [x21, #EN_TYPE]
    GC _gl_follow_parent, GL_USE, p_speed
    IS "follows a wolf", 0
    MOB 1, TY_COW, 5.5, 1, 0.5
    MOB 2, TY_COW, 2.5, 1, 0.5
    GC _gl_follow_parent, GL_USE, p_speed
    IS "follows past a nearer parent", 0
    LEAVE

; Breed: 30 goal ticks and nearer than 3 blocks
t_breed:
    ENTER
    bl arena
    ME TY_COW, 0.5, 1, 0.5
    MOB 1, TY_COW, 2.5, 1, 0.5
    mov x21, x0
    ldr x22, [x0, #EN_AI]
    GC _gl_breed, GL_USE, p_breed
    IS "breeds without love", 0
    mov w0, #600
    str w0, [x20, #AI_INLOVE]
    GC _gl_breed, GL_USE, p_breed
    IS "breeds with one without love", 0
    mov w0, #600
    str w0, [x22, #AI_INLOVE]
    ldr w23, [x22, #AI_FLAGS]
    orr w0, w23, #AIF_PANIC
    str w0, [x22, #AI_FLAGS]
    GC _gl_breed, GL_USE, p_breed
    IS "breeds with one in panic", 0
    str w23, [x22, #AI_FLAGS]
    AT x21, 8.6, 1, 0.5
    GC _gl_breed, GL_USE, p_breed
    IS "breeds beyond 8", 0
    AT x21, 2.5, 1, 0.5
    GC _gl_breed, GL_USE, p_breed
    IS "breeds", 1
    orr w0, w23, #AIF_PANIC
    str w0, [x22, #AI_FLAGS]
    GC _gl_breed, GL_CONT, p_breed
    IS "goes on when the partner panics", 0
    str w23, [x22, #AI_FLAGS]
    GC _gl_breed, GL_CONT, p_breed
    IS "goes on", 1
    ADDG x19, _gl_breed, 1, p_breed
    ADDG x21, _gl_breed, 1, p_breed
    mov w23, #70
1:  TICKS 1
    mov x0, x21
    mov w1, #1
    bl tk
    subs w23, w23, #1
    b.ne 1b
    ADR x23, calls
    ldr w0, [x23]
    IS "calves", 1
    ldr w0, [x23, #4]                   ; ticks 1, 2, 4 .. 58
    IS "age when the calf came", 58
    ldp x0, x1, [x23, #8]
    cmp x0, x19
    ccmp x1, x21, #0, eq
    cset x0, eq
    CHECK "the parents", #0
    ldr w0, [x20, #AI_INLOVE]
    IS "love afterwards", 0
    ldr w0, [x20, #AI_GROWTH]
    IS "growth afterwards", 6000
    LEAVE

; Tempt
t_tempt:
    ENTER
    bl arena
    ME TY_COW, 0.5, 1, 0.5
    ADR x21, _ai_player
.macro FOOD main, off
    mov w0, #\main
    mov w1, #\off
    stp w0, w1, [x21, #PV_MAIN]
.endm
    PLAYER 5.5, 1, 0.5
    GC _gl_tempt, GL_USE, p_tempt
    IS "tempted by nothing", 0
    FOOD 700, 0
    GC _gl_tempt, GL_USE, p_tempt
    IS "tempted", 1
    FOOD 5, 701
    GC _gl_tempt, GL_USE, p_tempt
    IS "tempted by the other hand", 1
    PLAYER 10.5, 1, 0.5
    GC _gl_tempt, GL_USE, p_tempt
    IS "tempted from 10 blocks", 1
    PLAYER 10.6, 1, 0.5
    GC _gl_tempt, GL_USE, p_tempt
    IS "tempted from farther", 0
    DBL d0, 0.07
    str d0, [x21, #PV_VIS]
    PLAYER 2.4, 1, 0.5
    GC _gl_tempt, GL_USE, p_tempt
    IS "an invisible player within 2", 1
    PLAYER 2.6, 1, 0.5
    GC _gl_tempt, GL_USE, p_tempt
    IS "an invisible player beyond 2", 0
    str xzr, [x21, #PV_VIS]
    ldr w22, [x21, #PV_FLAGS]
    orr w0, w22, #TIF_SPECTATOR
    str w0, [x21, #PV_FLAGS]
    GC _gl_tempt, GL_USE, p_tempt
    IS "tempted by a spectator", 0
    str w22, [x21, #PV_FLAGS]

    PLAYER 5.5, 1, 0.5                  ; can be scared
    GC _gl_tempt, GL_USE, p_tempt
    GC _gl_tempt, GL_START, p_tempt
    GC _gl_tempt, GL_CONT, p_tempt
    IS "goes on", 1
    PLAYER 5.55, 1, 0.5
    GC _gl_tempt, GL_CONT, p_tempt
    IS "goes on after a small step", 1
    FLT s0, 361.0                       ; the same view after a full turn
    str s0, [x21, #PV_YAW]
    GC _gl_tempt, GL_CONT, p_tempt
    IS "goes on after a full turn", 1
    FLT s0, 368.0
    str s0, [x21, #PV_YAW]
    GC _gl_tempt, GL_CONT, p_tempt
    IS "scared by a turn", 0
    str wzr, [x21, #PV_YAW]
    PLAYER 5.7, 1, 0.5
    GC _gl_tempt, GL_CONT, p_tempt
    IS "scared by a step", 0
    PLAYER 8.5, 1, 0.5
    GC _gl_tempt, GL_CONT, p_tempt
    IS "not scared from afar", 1

    PLAYER 5.5, 1, 0.5
    GC _gl_tempt, GL_TICK, p_tempt
    mov x0, x19
    CKCALL _nav_done
    IS "comes nearer", 0
    PLAYER 2.9, 1, 0.5
    GC _gl_tempt, GL_TICK, p_tempt
    mov x0, x19
    CKCALL _nav_done
    IS "stops within 2.5", 1
    GC _gl_tempt, GL_STOP, p_tempt
    mov w22, #0
1:  add w22, w22, #1
    GC _gl_tempt, GL_USE, p_tempt
    cbnz w0, 2f
    cmp w22, #200
    b.lt 1b
2:  mov w0, w22
    IS "asks until it is tempted again", 51
    LEAVE

; MoveToBlock: the order of the search, the waits, home, arriving
t_block:
    ENTER
    bl arena
    ME TY_ZOMBIE, 0.5, 1, 0.5
    ADR x21, gst
    ADR x22, calls
    ADR x23, rcopy
    bl rsave
    GC _gl_move_block, GL_USE, p_block
    IS "finds nothing", 0
    ldr w0, [x22]
    IS "cells looked at", 75
    mov w24, #0
    mov w25, #0
    ADR x0, wk
    ADR x1, cells
1:  ldrsb w2, [x0, x24]
    ldr w3, [x1, x24, lsl #2]
    cmp w2, w3
    cinc w25, w25, ne
    add w24, w24, #1
    cmp w24, #225
    b.lt 1b
    mov w0, w25
    IS "cells out of order", 0
    mov x0, x23
    mov w1, #200
    bl _lr_bound
    add w0, w0, #201
    lsr w25, w0, #1
    ldr w0, [x21, #12]
    cmp w0, w25
    cset x0, eq
    CHECK "wait after a miss", x25
    str wzr, [x22]
    mov w24, #0
2:  GC _gl_move_block, GL_USE, p_block
    ldr w0, [x22]
    cbnz w0, 3f
    add w24, w24, #1
    cmp w24, #1000
    b.lt 2b
3:  cmp w24, w25
    cset x0, eq
    CHECK "asks without a search", x24

    bl gst0
    ldr x24, [x19, #EN_RNG]
    GC _gl_move_block, GL_USE, p_blockw
    IS "finds the block", 1
    ldr w0, [x21, #12]
    IS "wait after a find", 10
    ldr x0, [x19, #EN_RNG]
    cmp x0, x24
    cset x0, eq
    CHECK "a find draws nothing", #0
    bl gst0
    bl rsave
    GC _gl_walk_block, GL_USE, p_blockw
    IS "_gl_walk_block finds it", 1
    mov x0, x23
    mov w1, #200
    bl _lr_bound
    add w0, w0, #201
    lsr w25, w0, #1
    ldr w0, [x21, #12]
    cmp w0, w25
    cset x0, eq
    CHECK "_gl_walk_block draws the wait first", x25
    bl rsave                            ; the two draws of start
    GC _gl_move_block, GL_START, p_blockw
    mov x0, x23
    mov w1, #1200
    bl _lr_bound
    add w1, w0, #1200
    mov x0, x23
    bl _lr_bound
    add w25, w0, #1200
    ldr w0, [x21, #20]
    cmp w0, w25
    cset x0, eq
    CHECK "how long it stays", x25
    mov x0, x19
    CKCALL _nav_done
    IS "walks to the block", 0
    str wzr, [x22, #4]
    GC _gl_move_block, GL_TICK, p_blockw
    ldp w0, w1, [x21, #20]
    ldr w0, [x21, #16]
    IS "tries on the way", 1
    ldr w0, [x21, #24]
    IS "not there yet", 0
.macro RETRY name, at, want
    mov x0, x19
    CKCALL _nav_stop
    mov w0, #\at
    str w0, [x21, #16]
    GC _gl_move_block, GL_TICK, p_blockw
    mov x0, x19
    CKCALL _nav_done
    IS "\name", \want
.endm
    RETRY "no new path at 39 tries", 38, 1
    RETRY "a new path at 40 tries", 39, 0
    mov w0, #1
    str w0, [x21, #16]
    AT x19, 2.5, 1, 1.5
    GC _gl_move_block, GL_TICK, p_blockw
    ldr w0, [x21, #24]
    IS "there", 1
    ldr w0, [x21, #16]
    IS "counts down there", 0
    ldr w0, [x22, #4]
    IS "GMB_THERE", 1
    mov w0, #1200
    str w0, [x21, #16]
    GC _gl_move_block, GL_CONT, p_blockw
    IS "goes on for 1200", 1
    mov w0, #1201
    str w0, [x21, #16]
    GC _gl_move_block, GL_CONT, p_blockw
    IS "gives up", 0
    str wzr, [x21, #16]
    GC _gl_move_block, GL_CONT, p_block
    IS "goes on without the block", 0

    AT x19, 0.5, 1, 0.5                 ; within_home: the radius itself is out
    mov w0, #0
    mov w1, #0
    stp w0, w1, [x20, #AI_HOME]
    mov w0, #1
    mov w1, #2
    stp w0, w1, [x20, #AI_HOME+8]
    bl gst0
    GC _gl_move_block, GL_USE, p_blockw
    IS "a block at the edge of its home", 0
    mov w1, #3
    str w1, [x20, #AI_HOMER]
    bl gst0
    GC _gl_move_block, GL_USE, p_blockw
    IS "a block at home", 1
    LEAVE

; EatBlock
t_eat:
    ENTER
    bl arena
    ME TY_COW, 0.5, 1, 0.5
    ADR x22, calls
    ADR x23, _ai_world
    TRIES 5000, _gl_eat_block, GL_USE, p_eat
    IS "eats stone", 0
    BLOCK 0, 0, 0, B_GRASS
    TRIES 10000, _gl_eat_block, GL_USE, p_eat
    BETWEEN "eats, of 10000", 5, 40
    ldr w0, [x19, #EN_FLAGS]
    orr w0, w0, #EF2_BABY
    str w0, [x19, #EN_FLAGS]
    TRIES 10000, _gl_eat_block, GL_USE, p_eat
    BETWEEN "a lamb eats, of 10000", 320, 480
    mov w24, #0                         ; grass, grass without griefing, short grass
1:  BLOCK 0, 0, 0, B_GRASS
    BLOCK 0, 1, 0, 0
    cmp w24, #2
    b.ne 2f
    BLOCK 0, 1, 0, B_SHORT
2:  mov w0, #AWF_GRIEF
    cmp w24, #1
    csel w0, wzr, w0, eq
    str w0, [x23, #AW_FLAGS]
    str wzr, [x22]
    GC _gl_eat_block, GL_START, p_eat
    mov w25, #0                         ; ticks
    mov w26, #0                         ; the tick that ate
3:  GC _gl_eat_block, GL_CONT, p_eat
    cbz w0, 4f
    add w25, w25, #1
    GC _gl_eat_block, GL_TICK, p_eat
    ldr w0, [x22]
    cmp w26, #0
    ccmp w0, #0, #4, eq
    csel w26, w25, w26, ne
    cmp w25, #100
    b.lt 3b
4:  mov w0, w25
    IS "ticks of eating", 20
    mov w0, w26
    IS "the tick that eats", 18
    ldr w0, [x22]
    IS "GEB_ATE", 1
    ADR x27, pal
    ldr w28, [x27, #4*B_GRASS]          ; grass stays without griefing and under short grass
    ldr w0, [x27, #4*B_DIRT]
    cmp w24, #0
    csel w28, w0, w28, eq
    mov w1, #0
    mov w2, #0
    mov w3, #0
    bl getb
    cmp w0, w28
    cset x0, eq
    CHECK "the ground after eating", x24
    mov w1, #0
    mov w2, #1
    mov w3, #0
    bl getb
    cmp w0, #0
    cset x0, eq
    CHECK "the plant after eating", x24
    add w24, w24, #1
    cmp w24, #3
    b.lt 1b
    LEAVE

.macro SHOT n, tick, power, name
    ldr w0, [x22, #(8 + 8*\n)]
    IS "\name", \tick
    ldr s8, [x22, #(12 + 8*\n)]
    FLT s9, \power
    fcmp s8, s9
    cset x0, eq
    CHECK "\name (power)", #0
.endm
; BowAttack (undead.rs): draws for 20 ticks, waits 20
t_bow:
    ENTER
    bl arena
    ME TY_SKELETON, 0.5, 1, 0.5
    ADR x22, calls
    PLAYER 10.5, 1, 0.5
    mov x0, x19
    mov x1, #1
    CKCALL _ai_set_target
    GC _gl_bow, GL_USE, p_bow
    IS "shoots without a bow", 0
    CSTR x0, "minecraft:bow"
    bl _item_find
    mov w1, #1
    add x2, x19, #EN_EQUIP
    stp w0, w1, [x2]
    GC _gl_bow, GL_USE, p_bow
    IS "shoots with a bow", 1
    ADDG x19, _gl_bow, 1, p_bow
    mov w23, #0
1:  add w23, w23, #1
    str w23, [x22, #4]
    TICKS 1
    cmp w23, #130
    b.lt 1b
    ldr w0, [x22]
    IS "shots", 3
    SHOT 0, 21, 1.0, "first shot"
    SHOT 1, 61, 1.0, "second shot"
    SHOT 2, 101, 1.0, "third shot"
    ldr w0, [x19, #EN_FLAGS]
    ubfx w0, w0, #10, #1
    IS "aims", 1
    str xzr, [x19, #EN_EQUIP]
    TICKS 2
    ldr w0, [x19, #EN_FLAGS]
    ubfx w0, w0, #10, #1
    IS "aims without its bow", 0
    ldr w0, [x20, #AI_USING]
    IS "still draws it", 0

    bl arena                            ; one tick at a time from a given state
    ME TY_SKELETON, 0.5, 1, 0.5
    ADR x21, gst
    CSTR x0, "minecraft:bow"
    bl _item_find
    mov w23, w0
    mov w1, #1
    add x2, x19, #EN_EQUIP
    stp w0, w1, [x2]
    PLAYER 14.5, 1, 0.5
    mov x0, x19
    mov x1, #1
    CKCALL _ai_set_target
.macro BOWTICK see, strafe, cw, back
    bl gst0
    mov w0, #\see
    str w0, [x21, #4]
    mov w0, #\cw
    mov w1, #\back
    stp w0, w1, [x21, #8]
    mov w0, #\strafe
    str w0, [x21, #16]
    mov x0, x19
    CKCALL _ai_begin
    GC _gl_bow, GL_TICK, p_bow
.endm
.macro STRAFE name, fwd, right
    ldp s8, s9, [x20, #AI_MFWD]
    FLT s10, \fwd
    FLT s11, \right
    fcmp s8, s10
    fccmp s9, s11, #0, eq
    cset x0, eq
    CHECK "\name", #0
.endm
    BOWTICK 25, 3, 1, 1
    STRAFE "comes nearer from 14 blocks", 0.5, 0.5
    PLAYER 10.5, 1, 0.5
    BOWTICK 25, 3, 0, 1
    STRAFE "keeps its way at 10 blocks", -0.5, -0.5
    PLAYER 5.5, 1, 0.5
    BOWTICK 25, 3, 0, 0
    STRAFE "backs off at 5 blocks", -0.5, -0.5
    PLAYER 10.5, 1, 0.5                 ; every 20 ticks it turns round with 0.3
    BOWTICK 25, 1, 0, 0
    mov w24, #0
    mov w25, #4000
    mov w26, #0
2:  GC _gl_bow, GL_TICK, p_bow
    ldr w0, [x21, #8]
    cmp w0, w26
    cinc w24, w24, ne
    mov w26, w0
    subs w25, w25, #1
    b.ne 2b
    mov w0, w24
    BETWEEN "turns round, of 200", 35, 90
    bl gst0                             ; the interval by difficulty
    GC _gl_bow, GL_USE, p_bow
    ldr w0, [x21, #20]
    IS "interval in Normal", 20
    ADR x0, _stub_level
    mov w1, #3
    str w1, [x0, #LVL_DIFFICULTY]
    GC _gl_bow, GL_USE, p_bow
    ldr w0, [x21, #20]
    IS "interval in Hard", 40
.macro HAND name, want
    str wzr, [x20, #AI_USING]
    BOWTICK 1, 0, 0, 0
    ldp w0, w22, [x20, #AI_USING]
    IS "\name (draws)", 1
    mov w0, w22
    IS "\name", \want
.endm
    HAND "bow in the main hand", 0
    add x2, x19, #EN_EQUIP
    mov w1, #1
    stp w23, w1, [x2, #SK_SIZE]
    str xzr, [x2]
    HAND "bow in the other hand", 1
    BLOCK 5, 1, 0, B_STONE              ; out of sight for 60 ticks: the bow goes down
    BLOCK 5, 2, 0, B_STONE
    BLOCK 5, 3, 0, B_STONE
    mov w0, #10
    str w0, [x20, #AI_USING]
    BOWTICK -59, 0, 0, 0
    ldr w0, [x20, #AI_USING]
    IS "still draws after 60 ticks", 11
    BOWTICK -60, 0, 0, 0
    ldr w0, [x20, #AI_USING]
    IS "gives up after 61", 0
    LEAVE

; RangedAttack (witch.rs): 40 to 60 ticks by distance
t_ranged:
    ENTER
    bl arena
    ME TY_ZOMBIE, 0.5, 1, 0.5
    ADR x22, calls
    GC _gl_ranged, GL_USE, p_ranged
    IS "throws without a target", 0
    PLAYER 5.5, 1, 0.5
    mov x0, x19
    mov x1, #1
    CKCALL _ai_set_target
    GC _gl_ranged, GL_USE, p_ranged
    IS "throws", 1
    mov w23, #0
1:  add w23, w23, #1
    str w23, [x22, #4]
    GC _gl_ranged, GL_TICK, p_ranged
    cmp w23, #5
    b.ne 2f
    mov x0, x19
    CKCALL _nav_done
    IS "stands once it has seen it 5 ticks", 1
2:  cmp w23, #4
    b.ne 3f
    mov x0, x19
    CKCALL _nav_done
    IS "comes nearer until then", 0
3:  cmp w23, #120
    b.lt 1b
    ldr w0, [x22]
    IS "throws in 120 ticks", 2
    SHOT 0, 51, 0.5, "first throw"
    SHOT 1, 101, 0.5, "second throw"
    ADR x21, gst
.macro THROW x                          ; the tick in which attackTime reaches 0, at that player x
    bl gst0
    str xzr, [x22]
    PLAYER \x, 1, 0.5
    mov w0, #2
    mov w1, #10
    stp w0, w1, [x21]
    mov x0, x19
    CKCALL _ai_begin
    GC _gl_ranged, GL_TICK, p_ranged
.endm
    THROW 1.0
    SHOT 0, 0, 0.1, "least power"
    ldr w0, [x21]
    IS "wait after the nearest", 42
    THROW 14.5
    SHOT 0, 0, 1.0, "most power"
    ldr w0, [x21]
    IS "wait after a far one", 69
    BLOCK 2, 1, 0, B_STONE
    BLOCK 2, 2, 0, B_STONE
    BLOCK 2, 3, 0, B_STONE
    THROW 5.5
    ldr w0, [x22]
    IS "throws at what it cannot see", 0
    bl arena
    ME TY_ZOMBIE, 0.5, 1, 0.5
    PLAYER 5.5, 1, 0.5
    mov x0, x19
    mov x1, #1
    CKCALL _ai_set_target
    mov w23, #10
4:  GC _gl_ranged, GL_TICK, p_rangedmove
    subs w23, w23, #1
    b.ne 4b
    mov x0, x19
    CKCALL _nav_done
    IS "GRA_FLAGS 1 keeps moving", 0
    LEAVE

; Stroll and the places it picks (goals/stroll.rs, land_stroll_on_grass_draws_all_ten_attempts)
t_stroll:
    ENTER 32
    bl arena
    ME TY_COW, 0.5, 1, 0.5
    TRIES 20000, _gl_stroll, GL_USE, p_stroll0
    BETWEEN "strolls, of 20000", 120, 215
    ADDG x19, _gl_stroll, 1, p_stroll0
    mov w21, #0                         ; asked for: at the next full tick, when a place is found
    mov w22, #40
1:  mov x0, x19
    CKCALL _nav_stop
    TICKS 2
    mov x0, x19
    CKCALL _nav_stop
    mov x0, x19
    CKCALL _ai_stroll_now
    TICKS 2
    mov x0, x19
    ADR x1, _gl_stroll
    CKCALL _ai_goal_running
    add w21, w21, w0
    subs w22, w22, #1
    b.ne 1b
    mov w0, w21
    BETWEEN "strolls when told, of 40", 10, 32
    mov w0, #100                        ; not when nobody has been near for 100 ticks
    str w0, [x19, #EN_NOACTION]
    TRIES 3000, _gl_stroll, GL_USE, p_stroll0
    IS "strolls when idle", 0

    bl arena                            ; ten attempts of three draws on grass
    mov w21, #-16
2:  mov w22, #-16
3:  mov w1, w21
    mov w2, #0
    mov w3, w22
    mov w4, #B_GRASS
    bl setb
    add w22, w22, #1
    cmp w22, #17
    b.lt 3b
    add w21, w21, #1
    cmp w21, #17
    b.lt 2b
    ME TY_COW, 0.5, 1, 0.5
    mov w21, #0
    mov w23, #0
4:  add x0, x19, #EN_RNG
    mov w1, w21
    bl _lr_seed
    ADR x0, rcopy
    mov w1, w21
    bl _lr_seed
    mov w22, #10
5:  ADR x0, rcopy
    mov w1, #21
    bl _lr_bound
    ADR x0, rcopy
    mov w1, #15
    bl _lr_bound
    ADR x0, rcopy
    mov w1, #21
    bl _lr_bound
    subs w22, w22, #1
    b.ne 5b
    mov x0, x19
    mov w1, #10
    mov w2, #7
    mov x3, sp
    CKCALL _ai_rand_land
    add w23, w23, w0
    cbz w0, 6f
    ldr d8, [sp, #8]
    DIS "a place on the grass", d8, 1.0
6:  ADR x0, rcopy
    ldr x0, [x0]
    ldr x1, [x19, #EN_RNG]
    cmp x0, x1
    cset x0, eq
    CHECK "ten attempts", x21
    add w21, w21, #1
    cmp w21, #40
    b.lt 4b
    mov w0, w23
    BETWEEN "places on grass, of 40", 10, 32

    bl arena                            ; a pool: swimmers stay in it
    mov w21, #-6
7:  mov w22, #1
8:  mov w23, #-6
9:  mov w1, w21
    mov w2, w22
    mov w3, w23
    mov w4, #B_WATER
    bl setb
    add w23, w23, #1
    cmp w23, #7
    b.lt 9b
    add w22, w22, #1
    cmp w22, #6
    b.lt 8b
    add w21, w21, #1
    cmp w21, #7
    b.lt 7b
    ME TY_COW, 0.5, 3, 0.5, s_swim
    mov w21, #200
    mov w22, #0
    mov w23, #0
10: mov x0, x19
    mov w1, #10
    mov w2, #7
    mov x3, sp
    CKCALL _ai_rand_swim
    cbz w0, 11f
    add w22, w22, #1
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    bl getb
    ADR x1, pal
    ldr w1, [x1, #4*B_WATER]
    cmp w0, w1
    cinc w23, w23, ne
11: subs w21, w21, #1
    b.ne 10b
    mov w0, w22
    BETWEEN "swimming places, of 200", 190, 200
    mov w0, w23                         ; the pool is 0.128 of the space, 11 searches: 0.22 end outside
    BETWEEN "places outside the pool", 20, 70

    bl arena                            ; flyers: air within 8 and 7
    ME TY_COW, 0.5, 5, 0.5, s_fly
    mov w21, #200
    mov w22, #0
    mov w23, #0
12: mov x0, x19
    mov x1, sp
    CKCALL _ai_rand_fly
    cbz w0, 13f
    add w22, w22, #1
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    add w4, w1, #9
    add w5, w3, #9
    add w6, w2, #3
    cmp w4, #18
    ccmp w5, #18, #2, ls
    ccmp w6, #17, #2, ls
    cinc w23, w23, hi
    bl getb
    cmp w0, #0
    cinc w23, w23, ne
13: subs w21, w21, #1
    b.ne 12b
    mov w0, w22
    BETWEEN "places in the air, of 200", 100, 200
    mov w0, w23
    IS "places too far or in a block", 0
    LEAVE
.section __DATA,__const
.p2align 3
s_swim: .quad 0, 0
    .long 0, NAV_WATER, MV_SWIM, LK_SWIM
    .space SP_MALUS - 32
    .quad m_swim
    .space SP_SIZE - SP_MALUS - 8
m_swim:                                 ; every water animal sets this
    .long PT_WATER
    .float 0
    .long -1, 0
s_fly: .quad 0, 0
    .long 0, NAV_FLY, MV_FLY, LK_DEFAULT
    .space SP_SIZE - 32
.text
