; animal_water_ghast.s over the real entities, paths, items and data pack:
;   R=-Wa,-defsym; ASFLAGS="$R,REAL_ENTITY=1 $R,REAL_AI=1" TN=animal_water_ghast tools/t.sh animal_water animal_land_ops \
;     animal_water_brain animal_water_axolotl animal_water_dolphin animal_water_frog animal_water_allay animal_water_nautilus \
;     animal_water_ghast animal_land animal_land_goat passive nbt rng jmath json pack entity ../test/stub_piston itement item loot \
;     player blocks aicore path ray ../test/stub_passive
; ghast_reach.inc: whether the way is clear, worked out by a second version of Horizon's rule. The other numbers are arithmetic
; from Horizon's happy_ghast.rs, animal_brain.rs, game/mobs/ghasts.rs, and the cases of their tests.
.set AWATER_DEFS_ONLY, 1
.include "test.inc"
.include "parity.inc"
.include "../animal_water.s"
.set BRAIN_DEFS_ONLY, 1
.include "../animal_water_brain.s"
.set ANIMAL_DEFS_ONLY, 1
.include "../animal_land_ops.s"
.include "../../test/animal_water_help.inc"

.set SETUP, W_U
.set STILL, W_U+4
.set FLOATS, W_U+8
.set HAIR, W_U+12
.set D3, 0x4008000000000000
.set D5, 0x4014000000000000
.set D8, 0x4020000000000000
.set D10, 0x4024000000000000
.set D20, 0x4034000000000000
.set D40, 0x4044000000000000
.set CR_BYTES, 528
.zerofill __DATA,__bss,gslot,160,3
.zerofill __DATA,__bss,rngc,48,4
.zerofill __DATA,__bss,aboard,8,2       ; how many ride it, what it rides
.zerofill __DATA,__bss,sky,16,2         ; f32 height, alpha of the clouds, u32 weather possible, what falls
.section __TEXT,__const
.p2align 1
reaches:
.include "../../test/ghast_reach.inc"
.text
.zerofill __DATA,__bss,led,4,2           ; what _lead_on answers: 4 waits for its holder
.globl _lead_on
_lead_on:
    adrp x9, led@PAGE
    ldr w0, [x9, led@PAGEOFF]
    ret
.globl _veh_count, _veh_of, _mount_ridden, _sky_clouds, _wx_can, _wx_kind
_veh_count:
_mount_ridden:
    ADR x9, aboard
    ldr w0, [x9]
    ret
_veh_of:
    ADR x9, aboard
    ldr w0, [x9, #4]
    ret
_sky_clouds:
    ADR x9, sky
    ldp s0, s1, [x9]
    ret
_wx_can:
    ADR x9, sky
    ldr w0, [x9, #8]
    ret
_wx_kind:
    ADR x9, sky
    ldr w0, [x9, #12]
    ret

.macro COPYRNG e, from
    add x9, \e, \from
    ldp q0, q1, [x9]
    ADR x9, rngc
    stp q0, q1, [x9]
.endm
.macro SAMERNG e, from, name
    add x9, \e, \from
    ldp x10, x11, [x9]
    ADR x9, rngc
    ldp x12, x13, [x9]
    cmp x10, x12
    ccmp x11, x13, #0, eq
    cset w0, eq
    CHECK "\name", #0
.endm
.macro BITIS off, bit, want, name
    MOV32 w9, \off
    ldr w0, [x19, x9]
    tst w0, #\bit
    cset w0, ne
    EQ w0, \want, "\name"
.endm
.macro AIIS off, want, name             ; a word of its AI
    ldr x9, [x19, #EN_AI]
    mov w10, #\off
    ldr w0, [x9, x10]
    EQ w0, \want, "\name"
.endm
.macro NEAR d, bits, name               ; within 1e-9
    MOV64 x9, \bits
    fmov d1, x9
    fsub d0, \d, d1
    fabs d0, d0
    MOV64 x9, 0x3e112e0be826d695
    fmov d1, x9
    fcmp d0, d1
    cset w0, mi
    CHECK "\name", #0
.endm
.macro SKY y, alpha, can, kind
    ADR x9, sky
    MOV32 w10, \y
    MOV32 w11, \alpha
    stp w10, w11, [x9]
    mov w10, #\can
    mov w11, #\kind
    stp w10, w11, [x9, #8]
.endm
.macro GHAST y=D20, baby=0
    bl empty
    SPAWN x19, happy_ghast, DHALF, \y, DHALF
.if \baby
    bl young
.endif
    bl quiet
.endm
.macro CLICK want, name
    bl click
    EQ w0, \want, "\name"
.endm
.macro GO goal, member                  ; one function of a goal, its state in gslot
    ADR x9, \goal
    ldr x9, [x9, #\member]
    mov x0, x19
    ldr x1, [x19, #EN_AI]
    ADR x2, gslot
    mov x3, #0
    blr x9
.endm
.macro SPEC member                      ; a control of its record
    ldr x1, [x19, #EN_AI]
    ldr x9, [x1, #AI_SPEC]
    ldr x9, [x9, #\member]
    mov x0, x19
    blr x9
.endm
.macro SND n, snd, name
    CSTR x0, "minecraft:entity.\snd"
    bl heard
    EQ w0, \n, "\name"
.endm
.macro MWIS n, d, name
    ldr x9, [x19, #EN_AI]
    ldr d0, [x9, #AI_MW+8*\n]
    fcmp d0, \d
    cset w0, eq
    CHECK "\name", #0
.endm
.macro YAWIS at, bits, name
    ldr s0, [x19, #\at]
    MOV32 w9, \bits
    fmov s1, w9
    fsub s0, s0, s1
    fabs s0, s0
    MOV32 w9, 0x38d1b717                ; 0.0001
    fmov s1, w9
    fcmp s0, s1
    cset w0, mi
    CHECK "\name", #0
.endm

FN _main
    ENTER
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP animal_water_ghast: no data pack"
    bl _puts
    b Ldone
1:  bl setup
    bl body
    bl names
    bl ways
    bl pushes
    bl looks
    bl tempting
    bl wandering
    bl walkvals
    bl standing
    bl healing
    bl homes
    bl air
    bl voices
    bl clicks
    bl hatching
    bl keeping
    bl friends
    bl brain
    bl growing
    bl alive
Ldone:
    CSTR x0, "animal_water_ghast"
    bl _t_done
    LEAVE

empty:                                  ; nothing anywhere, nobody there
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, _stub_level
    bl _ent_clear
    bl _stub_clear
    bl _stub_reset
    ADR x9, _ai_player
    str wzr, [x9, #PV_FLAGS]
    str xzr, [x9, #PV_LEVEL]
    str xzr, [x9, #PV_VIS]
    stp wzr, wzr, [x9, #PV_VEHICLE]
    ADR x9, aboard
    str xzr, [x9]
    SKY 0x43800000, 0x3f800000, 0, 0
    ADR x0, gslot
    mov w1, #160
    bl _bzero
    ldp x29, x30, [sp], #16
    ret
young:
    mov x0, x19
    mov w1, #-24000
    b _awater_set_age
post:
    mov x0, x19
    b _hg_post
block:                                  ; (x0 name, w1 x, w2 y, w3 z)
    ENTER
    mov w20, w1
    mov w21, w2
    mov w22, w3
    bl _st_find
    mov w4, w0
    ADR x0, _stub_level
    mov w1, w20
    mov w2, w21
    mov w3, w22
    mov w5, #0
    bl _lvl_set
    LEAVE
plane:                                  ; stone everywhere at y 0
    ENTER
    mov w23, #-32
1:  mov w24, #-32
2:  CSTR x0, "minecraft:stone"
    mov w1, w23
    mov w2, #0
    mov w3, w24
    bl block
    add w24, w24, #1
    cmp w24, #32
    b.lt 2b
    add w23, w23, #1
    cmp w23, #32
    b.lt 1b
    LEAVE
has:                                    ; (x0 tag's name, w1 registry, x2 name, x3 finder) -> w0
    ENTER
    mov x19, x2
    mov x20, x3
    mov x9, x0
    mov w0, w1
    mov x1, x9
    bl _tag_find
    mov w21, w0
    mov x0, x19
    blr x20
    mov w1, w0
    mov w0, w21
    bl _tag_has
    LEAVE
playerhas:                              ; x0 item name, in the main hand
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _item_find
    ADR x9, _ai_player
    stp w0, wzr, [x9, #PV_MAIN]
    ldp x29, x30, [sp], #16
    ret

body:
    ENTER
    GHAST
    ldr w0, [x19, #EN_TYPE]
    bl _awater_owns
    EQ w0, 1, "the happy ghast is ours"
    IS x19, EN_WIDTH, 0x40800000, "4 wide"
    IS x19, EN_WIDTH+4, 0x40800000, "4 high"
    IS x19, EN_MAXHP, 0x41a00000, "20 health"
    IS x19, SETUP, 2, "set up as a grown one"
    AIIS AI_NGOALS, 3, "with three goals"
    ldr x9, [x19, #EN_AI]
    ldr d8, [x9, #AI_FLYATTR]
    NEAR d8, 0x3fa999999999999a, "flying speed 0.05"
    bl young
    IS x19, EN_WIDTH, 0x3f733333, "a ghastling is 0.95 wide"
    IS x19, EN_WIDTH+4, 0x3f733333, "and high"
    mov x0, x19
    bl _awater_xp
    EQ w0, 0, "and gives no experience"
    ldr x9, [x19, #EN_AI]
    mov w10, #MOP_MOVE
    str w10, [x9, #AI_MOP]
    mov x0, x19
    bl _hg_pre
    IS x19, SETUP, 1, "its next turn makes it a ghastling"
    AIIS AI_NGOALS, 0, "without goals"
    AIIS AI_NKIND, NAV_FLY, "it finds its way through the air"
    AIIS AI_MKIND, MV_FLY, "and flies"
    AIIS AI_NPATHLEN, 0x42400000, "48 blocks far"
    AIIS AI_NVISIT, 768, "and thinks as far"
    LEAVE

names:                                  ; the tags hold what Horizon names
    ENTER
.irp n, camel, cat, chicken, cow, donkey, fox, goat, happy_ghast, horse, skeleton_horse, llama, mule, ocelot, panda, parrot, pig, polar_bear, rabbit, sheep, sniffer, strider, villager, wolf
    CSTR x0, "minecraft:followable_friendly_mobs"
    mov w1, #2
    CSTR x2, "minecraft:\n"
    ADR x3, _ent_find
    bl has
    EQ w0, 1, "\n is good to follow"
.endr
.irp n, white, orange, magenta, light_blue, yellow, lime, pink, gray, light_gray, cyan, purple, blue, brown, green, red, black
    CSTR x0, "minecraft:harnesses"
    mov w1, #1
    CSTR x2, "minecraft:\n\()_harness"
    ADR x3, _item_find
    bl has
    EQ w0, 1, "the \n harness is one"
.endr
    CSTR x0, "minecraft:happy_ghast_food"
    mov w1, #1
    CSTR x2, "minecraft:snowball"
    ADR x3, _item_find
    bl has
    EQ w0, 1, "it eats snowballs"
    CSTR x0, "minecraft:happy_ghast_avoids"
    mov w1, #0
    CSTR x2, "minecraft:sweet_berry_bush"
    ADR x3, _blk_id
    bl has
    EQ w0, 1, "it avoids sweet berry bushes"
    LEAVE
_blk_id:
    mov x1, x0
    CSTR x0, "minecraft:block"
    b _reg_find

ways:                                   ; can_reach against the second version
    ENTER CR_BYTES
    ADR x22, reaches
    mov w23, #0
    GHAST
1:  mov w24, #0                         ; its blocks
2:  add x9, x22, w24, uxtw #3
    ldrsh w1, [x9, #12]
    ldrsh w2, [x9, #14]
    ldrsh w3, [x9, #16]
    ldrsh w10, [x9, #18]
    cbz w10, 3f
    ADR x12, whats
    ldr x0, [x12, w10, uxtw #3]
    bl block
3:  add w24, w24, #1
    cmp w24, #3
    b.lo 2b
    ldrsh w9, [x22, #36]
    ldr w10, [x19, #EN_FLAGS]
    mov w11, #(EF2_INWATER | EF2_INLAVA)
    bic w10, w10, w11
    mov w11, #EF2_INWATER
    tst w9, #1
    csel w11, w11, wzr, ne
    orr w10, w10, w11
    mov w11, #EF2_INLAVA
    tst w9, #2
    csel w11, w11, wzr, ne
    orr w10, w10, w11
    str w10, [x19, #EN_FLAGS]
.irp n, 0, 1, 2
    ldrsh w9, [x22, #2*\n]
    scvtf d0, w9, #6
    str d0, [x19, #EN_POS+8*\n]
    ldrsh w9, [x22, #6+2*\n]
    scvtf d\n, w9, #6
    fmov d1\n, d\n
.endr
    fmov d0, d10
    mov x21, sp
    bl _hghast_reach               ; takes x19 and x21, so not through the check of the kept registers
    ldrsh w9, [x22, #38]
    cmp w0, w9
    cset w0, eq
    CHECK "the way is clear or not", x23
    mov w24, #0
4:  add x9, x22, w24, uxtw #3
    ldrsh w1, [x9, #12]
    ldrsh w2, [x9, #14]
    ldrsh w3, [x9, #16]
    ADR x0, _stub_level
    mov w4, #0
    mov w5, #0
    bl _lvl_set
    add w24, w24, #1
    cmp w24, #3
    b.lo 4b
    add x22, x22, #40
    add w23, w23, #1
    cmp w23, #REACHES
    b.lo 1b
    LEAVE

.section __DATA,__data
.p2align 3
whats: .quad 0, wh1, wh2, wh3, wh4, wh5
.section __TEXT,__cstring,cstring_literals
wh1: .asciz "minecraft:stone"
wh2: .asciz "minecraft:stone_slab"
wh3: .asciz "minecraft:water"
wh4: .asciz "minecraft:lava"
wh5: .asciz "minecraft:sweet_berry_bush"
.text
.p2align 2

pushes:                                 ; move_control
    ENTER
    GHAST
    COPYRNG x19, #EN_RNG
    mov x0, x19
    AT D10, D20, DHALF
    MOV64 x9, D1
    fmov d3, x9
    bl _ai_want
    str wzr, [x19, #FLOATS]
    SPEC SP_MOVEFN
    ADR x0, rngc
    mov w1, #5
    bl _lr_bound
    add w20, w0, #1                     ; -1 + 2 + the draw
    ldr w0, [x19, #FLOATS]
    cmp w0, w20
    cset w0, eq
    CHECK "the next push in 2 to 6 ticks", #0
    SAMERNG x19, #EN_RNG, "one draw"
    ldr d8, [x19, #EN_VEL]
    NEAR d8, 0x3fb5555555555555, "a push of 0.05 * 5 / 3"
    ldr x0, [x19, #EN_VEL+8]
    cmp x0, #0
    cset w0, eq
    CHECK "straight there", #0
    PUT x19, FLOATS, 1
    SPEC SP_MOVEFN
    IS x19, FLOATS, 0, "then it counts"
    ldr d8, [x19, #EN_VEL]
    NEAR d8, 0x3fb5555555555555, "and glides"
    SAMERNG x19, #EN_RNG, "without a draw"
    CSTR x0, "minecraft:stone"
    mov w1, #6
    mov w2, #21
    mov w3, #0
    bl block
    SPEC SP_MOVEFN
    AIIS AI_MOP, MOP_WAIT, "a stone in its way: it gives up"
    ldr d8, [x19, #EN_VEL]
    NEAR d8, 0x3fb5555555555555, "and gets no push"
    PUT x19, STILL, 5
    ldr x9, [x19, #EN_AI]
    mov w10, #MOP_MOVE
    str w10, [x9, #AI_MOP]
    SPEC SP_MOVEFN
    AIIS AI_MOP, MOP_WAIT, "somebody on it: it wants nothing"
    ldp x9, x10, [x19, #EN_VEL]
    ldr x11, [x19, #EN_VEL+16]
    orr x9, x9, x10
    orr x9, x9, x11
    cmp x9, #0
    cset w0, eq
    CHECK "and stops at once", #0
    ; its own way through the air
    GHAST
    mov x9, #0x3ff0000000000000
    str x9, [x19, #EN_VEL]
    mov x0, x19
    bl _hg_travel
    ldr d8, [x19, #EN_POS]
    NEAR d8, 0x3ff8000000000000, "it glides"
    ldr d8, [x19, #EN_VEL]
    MOV32 w9, 0x3f68f5c3                ; 0.91
    fmov s0, w9
    fcvt d0, s0
    fsub d8, d8, d0
    NEAR d8, 0, "slower by 0.91"
    LEAVE

.macro YAW bits
    MOV32 w9, \bits
    str w9, [x19, #EN_YAW]
.endm
looks:                                  ; look_control
    ENTER
    GHAST
    PUT x19, STILL, 5
    YAW 0x42c80000                      ; 100
    SPEC SP_LOOKFN
    YAWIS EN_YAW, 0x42b40000, "100 is nearest to 90"
    YAWIS EN_HEADYAW, 0x42b40000, "its head too"
    YAW 0x430c0000                      ; 140
    SPEC SP_LOOKFN
    YAWIS EN_YAW, 0x43340000, "140 to 180"
    YAW 0xc2480000                      ; -50
    SPEC SP_LOOKFN
    YAWIS EN_YAW, 0xc2b40000, "-50 to -90"
    YAW 0xc2300000                      ; -44
    SPEC SP_LOOKFN
    YAWIS EN_YAW, 0, "-44 to 0"
    PUT x19, STILL, 0
    mov x0, x19
    AT D10, D20, DHALF
    bl _ai_look_at
    SPEC SP_LOOKFN
    YAWIS EN_YAW, 0xc2b40000, "it turns to what it looks at"
    YAWIS EN_BODYYAW, 0xc2b40000, "all of it"
    YAWIS EN_HEADYAW, 0xc2b40000, "at once"
    AIIS AI_LCOOL, 1, "for two ticks"
    SPEC SP_LOOKFN
    mov x9, #0xbff0000000000000
    str xzr, [x19, #EN_VEL]
    str x9, [x19, #EN_VEL+16]
    SPEC SP_LOOKFN
    ldr s0, [x19, #EN_YAW]
    fabs s0, s0
    str s0, [x19, #EN_YAW]
    YAWIS EN_YAW, 0x43340000, "then where it flies"
    LEAVE

.macro TEMPTED want, name
    GO _gl_hg_tempt, GL_USE
    EQ w0, \want, "\name"
.endm
tempting:                               ; TemptGoal.ForNonPathfinders
    ENTER
    GHAST
    CSTR x0, "minecraft:snowball"
    bl playerhas
    AT 0x402f000000000000, D20, DHALF   ; 15.5: 15 away
    mov w0, #0
    bl playerat
    TEMPTED 1, "15 blocks: it sees the snowball"
    AT 0x4030a00000000000, D20, DHALF   ; 16.625
    mov w0, #TIF_CREATIVE
    bl playerat
    TEMPTED 0, "more than 16: not"
    AT 0x4030800000000000, D20, DHALF   ; 16.5
    mov w0, #TIF_CREATIVE
    bl playerat
    TEMPTED 1, "exactly 16, and in creative"
    ldr w9, [x19, #EN_TYPE]
    add w9, w9, #1
    ADR x10, _ai_player
    str w9, [x10, #PV_HEADTYPE]
    TEMPTED 0, "with its head on: half as far"
    ADR x10, _ai_player
    str wzr, [x10, #PV_HEADTYPE]
    mov w0, #TIF_SPECTATOR
    AT D10, D20, DHALF
    bl playerat
    TEMPTED 0, "no spectator"
    mov w0, #0
    AT D10, D20, DHALF
    bl playerat
    CSTR x0, "minecraft:stick"
    bl playerhas
    TEMPTED 0, "nobody with a stick"
    CSTR x0, "minecraft:red_harness"
    bl playerhas
    TEMPTED 1, "a harness to a bare one"
    CSTR x0, "minecraft:red_harness"
    bl _item_find
    mov w1, w0
    add x0, x19, #EN_EQUIP+4*32
    mov w2, #1
    bl _item_set
    TEMPTED 0, "not to one that wears one"
    CSTR x0, "minecraft:snowball"
    bl _item_find
    ADR x9, _ai_player
    stp wzr, w0, [x9, #PV_MAIN]
    TEMPTED 1, "a snowball in the other hand"
    ; its tick
    COPYRNG x19, #EN_RNG
    GO _gl_hg_tempt, GL_TICK
    ADR x0, rngc
    bl _lr_double
    fmov d8, d0
    SAMERNG x19, #EN_RNG, "one double"
    MOV64 x9, 0x4023000000000000        ; 9.5 to the player
    fmov d1, x9
    fmul d9, d8, d1
    fmov d1, #0.5
    fadd d9, d9, d1
    MWIS 0, d9, "somewhere on the way"
    MOV64 x9, 0x3ffa000000000000        ; their eyes: 1.625 higher
    fmov d1, x9
    fmul d9, d8, d1
    MOV64 x9, D20
    fmov d1, x9
    fadd d9, d9, d1
    MWIS 1, d9, "to their eyes"
    AIIS AI_MOP, MOP_MOVE, "it goes"
    AIIS AI_LCOOL, 2, "and looks at them"
    AT 0x4020000000000000, D20, DHALF   ; 8: 7.5 away
    mov w0, #0
    bl playerat
    GO _gl_hg_tempt, GL_TICK
    AIIS AI_MOP, MOP_MOVE, "it still comes at 7.5"
    COPYRNG x19, #EN_RNG
    AT 0x401d000000000000, D20, DHALF   ; 7.25: 6.75 away
    mov w0, #0
    bl playerat
    GO _gl_hg_tempt, GL_TICK
    AIIS AI_MOP, MOP_WAIT, "nearer than 7 it waits"
    SAMERNG x19, #EN_RNG, "no draw"
    GO _gl_hg_tempt, GL_STOP
    ADR x9, gslot
    ldr w0, [x9]
    EQ w0, 50, "calm for 100 ticks"
    TEMPTED 0, "however near"
    ADR x9, gslot
    ldr w0, [x9]
    EQ w0, 49, "and counts"
    LEAVE

; draw3() -> d8-d10: three draws of rngc as places around x19
draw3:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.irp n, 8, 9, 10
    ADR x0, rngc
    bl _lr_float
    fmov s1, #2.0
    fmul s0, s0, s1
    fmov s1, #1.0
    fsub s0, s0, s1
    fmov s1, #16.0
    fmul s0, s0, s1
    fcvt d0, s0
    ldr d1, [x19, #EN_POS+8*(\n-8)]
    fadd d\n, d1, d0
.endr
    ldp x29, x30, [sp], #16
    ret
.macro WANTS name
    ldr x9, [x19, #EN_AI]
    ldp d0, d1, [x9, #AI_MW]
    ldr d2, [x9, #AI_MW+16]
    fcmp d0, d8
    fccmp d1, d9, #0, eq
    fccmp d2, d10, #0, eq
    cset w0, eq
    CHECK "\name", #0
    SAMERNG x19, #EN_RNG, "\name: the draws"
.endm
wandering:                              ; RandomFloatAroundGoal
    ENTER
    GHAST
    ldr x9, [x19, #EN_AI]
    GO _gl_hg_around, GL_USE
    EQ w0, 1, "it wants nothing: it may start"
    mov x0, x19
    AT D10, D20, DHALF
    bl _ai_want
    GO _gl_hg_around, GL_USE
    EQ w0, 0, "not while it is on its way"
    GO _gl_hg_around, GL_CONT
    EQ w0, 0, "it is over at once"
    mov x0, x19
    AT DHALF, 0x4034800000000000, DHALF
    bl _ai_want
    GO _gl_hg_around, GL_USE
    EQ w0, 1, "nearer than 1"
    mov x0, x19
    AT 0x404f000000000000, D20, DHALF   ; 62
    bl _ai_want
    GO _gl_hg_around, GL_USE
    EQ w0, 1, "farther than 60"
    COPYRNG x19, #EN_RNG                ; nothing solid anywhere: the last of 64
    GO _gl_hg_around, GL_START
    mov w20, #64
1:  bl draw3
    subs w20, w20, #1
    b.ne 1b
    WANTS "the last of 64 places"
    ldr x9, [x19, #EN_AI]               ; a home it cannot reach
    mov w10, #100
    stp w10, w10, [x9, #AI_HOME]
    stp w10, w10, [x9, #AI_HOME+8]
    mov w10, #5
    str w10, [x9, #AI_HOMER]
    COPYRNG x19, #EN_RNG
    GO _gl_hg_around, GL_START
    mov w20, #65
2:  bl draw3
    subs w20, w20, #1
    b.ne 2b
    WANTS "none at home: a 65th"
    bl empty
    bl plane
    SPAWN x19, happy_ghast, DHALF, D10, DHALF
    mov w21, #120                       ; near the ground: the first that is less than 16 from it
3:  COPYRNG x19, #EN_RNG
    GO _gl_hg_around, GL_START
4:  bl draw3
    fcvtms w9, d9
    cbz w9, 4b
    cmp w9, #0
    cneg w9, w9, lt
    cmp w9, #15
    b.hi 4b
    WANTS "beside something solid"
    subs w21, w21, #1
    b.ne 3b
    SPAWN x19, happy_ghast, DHALF, D40, DHALF
    COPYRNG x19, #EN_RNG                ; far above it: not above its own height
    GO _gl_hg_around, GL_START
    mov w20, #64
5:  bl draw3
    subs w20, w20, #1
    b.ne 5b
    ldr d0, [x19, #EN_POS+8]
    fsub d1, d0, d9
    fabs d1, d1
    fsub d9, d0, d1
    WANTS "down, not up"
    LEAVE

.macro VALUE y, bits, name
    mov x0, x19
    mov w1, #0
    mov w2, #\y
    mov w3, #0
    ldr x9, [x19, #EN_AI]
    ldr x9, [x9, #AI_SPEC]
    ldr x9, [x9, #SP_WALKVAL]
    blr x9
    fmov w0, s0
    EQ w0, \bits, "\name"
.endm
walkvals:
    ENTER
    GHAST
    CSTR x0, "minecraft:stone"
    mov w1, #0
    mov w2, #5
    mov w3, #0
    bl block
    VALUE 5, 0, "not in a stone"
    VALUE 6, 0x40a00000, "5 right above it"
    VALUE 7, 0x41200000, "10 one higher"
    VALUE 8, 0x40a00000, "5 in the open air"
    LEAVE

.macro STANDS x, y, want, name, flags=0
    PUT x19, STILL, 0
    AT \x, \y, DHALF
    mov w0, #\flags
    bl playerat
    bl post
    IS x19, STILL, \want, "\name"
.endm
standing:                               ; still_tick, player_above
    ENTER
    GHAST
    STANDS DHALF, 0x4038000000000000, 10, "the player stands on it"
    mov x0, x19
    CKCALL _hghast_still
    EQ w0, 1, "it is solid now"
    STANDS 0x400b000000000000, 0x4038000000000000, 10, "2.875 beside its middle"
    STANDS 0x400d000000000000, 0x4038000000000000, 0, "3.125 is too far"
    STANDS DHALF, 0x4037ff0000000000, 0, "beside its top"
    STANDS DHALF, 0x4039f00000000000, 10, "just above it"
    STANDS DHALF, 0x403a100000000000, 0, "half its height above it"
    STANDS DHALF, 0x4038000000000000, 0, "no spectator", TIF_SPECTATOR
    SPAWN x20, pig, DHALF, 0x4038000000000000, DHALF
    ldr w9, [x20, #EN_ID]
    ADR x10, _ai_player
    str w9, [x10, #PV_VEHICLE]
    STANDS D20, 0x4038000000000000, 10, "what carries them counts"
    ldr w9, [x19, #EN_ID]
    ADR x10, _ai_player
    str w9, [x10, #PV_VEHICLE]
    STANDS DHALF, 0x4038000000000000, 0, "not on its own back"
    SPAWN x20, happy_ghast, DHALF, 0x4038000000000000, DHALF
    ldr w9, [x20, #EN_ID]
    ADR x10, _ai_player
    str w9, [x10, #PV_VEHICLE]
    STANDS DHALF, 0x4038000000000000, 0, "nor on another's"
    ADR x10, _ai_player
    str wzr, [x10, #PV_VEHICLE]
    str wzr, [x10, #PV_FLAGS]
    PUT x19, STILL, 10
    PUT x19, EN_AGE, 60
    bl post
    IS x19, STILL, 10, "it does not count in its first three seconds"
    PUT x19, EN_AGE, 61
    bl post
    IS x19, STILL, 9, "then it does"
    PUT x19, STILL, 1
    bl post
    bl post
    IS x19, STILL, 0, "to 0"
    PUT x19, STILL, 10
    mov x0, x19
    bl _hghast_boarded
    IS x19, STILL, 0, "somebody gets on"
    mov x0, x19
    CKCALL _hghast_left
    IS x19, STILL, 10, "and off"
    AIIS AI_HOMER, -1, "its home is to be set anew"
    PUT x19, W_AGE, 0
    bl young
    mov x0, x19
    CKCALL _hghast_still
    EQ w0, 0, "a ghastling is never solid"
    bl post
    IS x19, STILL, 0, "nor still"
    LEAVE

.macro HEALS age, want, name
    MOV32 w9, 0x40a00000                ; 5
    str w9, [x19, #EN_HEALTH]
    PUT x19, EN_AGE, \age
    bl post
    IS x19, EN_HEALTH, \want, "\name"
.endm
.set H5, 0x40a00000
.set H6, 0x40c00000
healing:                                ; continuousHeal
    ENTER
    GHAST
    HEALS 600, H6, "a point every 600 ticks"
    HEALS 601, H5, "and only then"
    HEALS 620, H5, "in dry air"
    SKY 0x41c00000, 0x3f800000, 0, 0    ; 24: its top
    HEALS 620, H6, "in the clouds every 20"
    SKY 0x41c10000, 0x3f800000, 0, 0
    HEALS 620, H5, "not below them"
    SKY 0x41800000, 0x3f800000, 0, 0    ; 16 to 20
    HEALS 620, H6, "their upper edge"
    SKY 0x417f0000, 0x3f800000, 0, 0
    HEALS 620, H5, "not above them"
    SKY 0x41c00000, 0, 0, 0
    HEALS 620, H5, "nor where there are none"
    SKY 0x43800000, 0x3f800000, 1, 1
    HEALS 620, H5, "no rain yet"
    ADR x9, _stub_level
    MOV32 w10, 0x3f800000
    str w10, [x9, #LVL_RAIN]
    HEALS 620, H6, "rain"
    SKY 0x43800000, 0x3f800000, 1, 2
    HEALS 640, H6, "snow too"
    SKY 0x43800000, 0x3f800000, 1, 0
    HEALS 620, H5, "not in a desert"
    SKY 0x43800000, 0x3f800000, 1, 1
    CSTR x0, "minecraft:stone"
    mov w1, #0
    mov w2, #30
    mov w3, #0
    bl block
    HEALS 620, H5, "nor under a roof"
    ADR x9, _stub_level
    str wzr, [x9, #LVL_RAIN]
    NOBITS x19, EF2_ALIVE
    HEALS 600, H5, "nor when it is dead"
    LEAVE

homes:                                  ; checkRestriction
    ENTER
    GHAST
    bl post
    AIIS AI_HOMER, 64, "64 blocks for a bare one"
    AIIS AI_HOME+4, 20, "around where it is"
    MOV64 x9, 0x4058c00000000000        ; 99: 79 higher
    str x9, [x19, #EN_POS+8]
    bl post
    AIIS AI_HOME+4, 20, "79 blocks away: still its home"
    MOV64 x9, 0x4059000000000000
    str x9, [x19, #EN_POS+8]
    ADR x9, led
    mov w10, #4
    str w10, [x9]
    bl post
    AIIS AI_HOME+4, 20, "80 on a lead: the holder says where"
    ADR x9, led
    str wzr, [x9]
    bl post
    AIIS AI_HOME+4, 100, "80: a new one"
    ADR x9, aboard
    mov w10, #1
    str w10, [x9]
    MOV64 x9, D10
    str x9, [x19, #EN_POS+8]
    bl post
    AIIS AI_HOME+4, 100, "not while somebody rides it"
    ADR x9, aboard
    str wzr, [x9]
    CSTR x0, "minecraft:red_harness"
    bl _item_find
    mov w1, w0
    add x0, x19, #EN_EQUIP+4*32
    mov w2, #1
    bl _item_set
    bl post
    AIIS AI_HOMER, 32, "32 with a harness"
    AIIS AI_HOME+4, 10, "from here"
    GHAST D20, 1
    bl post
    AIIS AI_HOMER, 32, "and for a ghastling"
    ; notifyLeashHolder sets 5, its tick takes one: isLeashHolder for four ticks after
    GHAST
    mov x0, x19
    CKCALL _hghast_holds
    EQ w0, 0, "nothing hangs on it"
    mov x0, x19
    CKCALL _lead_ghast
    mov w21, #4
1:  bl post
    mov x0, x19
    bl _hghast_holds
    EQ w0, 1, "it holds a lead with four ends"
    subs w21, w21, #1
    b.ne 1b
    bl post
    mov x0, x19
    bl _hghast_holds
    EQ w0, 0, "and four ticks later none"
    mov x0, #0
    bl _lead_ghast                      ; the holder is gone
    LEAVE

air:
    ENTER
    GHAST D20, 1
    PUT x19, EN_AIR, 100
    mov x0, x19
    bl _hg_tick
    PUT x19, EN_AIR, 99                 ; what the common tick makes of it
    bl post
    IS x19, EN_AIR, 104, "a ghastling breathes under water"
    PUT x19, EN_AIR, 299
    mov x0, x19
    bl _hg_tick
    bl post
    IS x19, EN_AIR, 300, "up to 300"
    GHAST
    PUT x19, EN_AIR, 100
    mov x0, x19
    bl _hg_tick
    PUT x19, EN_AIR, 99
    bl post
    IS x19, EN_AIR, 99, "a grown one does not"
    LEAVE

.macro LOUD vol, name
    bl lastpitch
    fmov w9, s0
    fmov w10, s1
    MOV32 w11, 0x3f800000
    MOV32 w12, \vol
    cmp w9, w11
    ccmp w10, w12, #0, eq
    cset w0, eq
    CHECK "\name", #0
.endm
.macro HIT amount=1
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:generic"
    bl _reg_find
    mov w1, w0
    mov x0, x19
    fmov s0, #\amount
    mov x2, #0
    bl _awater_hurt
.endm
voices:
    ENTER
    GHAST
    COPYRNG x19, #EN_RNG
    mov x0, x19
    bl _awater_call
    SND 1, happy_ghast.ambient, "a grown one's call"
    LOUD 0x40800000, "four times as loud, pitch 1"
    SAMERNG x19, #EN_RNG, "without a draw"
    ADR x9, aboard
    mov w10, #1
    str w10, [x9]
    mov x0, x19
    bl _awater_call
    IS x19, W_AMB, -720, "rarely with a rider"
    ADR x9, aboard
    str wzr, [x9]
    COPYRNG x19, #EN_RNG
    mov x0, x19
    CKCALL _ent_voice_pitch
    fmov w0, s0
    EQ w0, F1, "its voice has no random pitch"
    SAMERNG x19, #EN_RNG, "nor a draw for it"
    HIT
    SND 1, happy_ghast.hurt, "hurt"
    GHAST D20, 1
    mov x0, x19
    bl _awater_call
    SND 1, ghastling.ambient, "a ghastling's call"
    LOUD F1, "as loud as others"
    HIT
    SND 1, ghastling.hurt, "its cry"
    fmov s0, #1.0
    str s0, [x19, #EN_HEALTH]
    str wzr, [x19, #EN_HURTTIME]
    str wzr, [x19, #EN_INVUL]
    HIT 5
    SND 1, ghastling.death, "its death"
    LEAVE

clicks:
    ENTER
    GHAST
    HELD snowball
    CLICK PR_PASS, "a grown one takes no food"
    IS x19, W_LOVE, 0, "and never falls in love"
    HELD red_harness
    CLICK PR_PASS, "a harness is mount.s's"
    GHAST D20, 1
    HELD snowball
    CLICK PR_CONSUMED, "a ghastling eats"
    IS x19, W_AGE, -21600, "and is a tenth older"
    HELD stick
    CLICK PR_PASS, "no stick"
    LEAVE

.macro HATCH facing, yaw, name
    bl empty
    ADR x0, _stub_level
    mov w1, #4
    mov w2, #10
    mov w3, #-3
    mov w4, #\facing
    CKCALL _hghast_hatch
    mov x19, x0
    YAWIS EN_YAW, \yaw, "\name"
    YAWIS EN_HEADYAW, \yaw, "\name: its head"
    YAWIS EN_PYAW, \yaw, "\name: at once"
.endm
hatching:                               ; DriedGhastBlock.spawnGhastling
    ENTER
    HATCH 2, 0x43340000, "north"
    HATCH 3, 0, "south"
    HATCH 4, 0x42b40000, "west"
    HATCH 5, 0x43870000, "east"
    ldr d8, [x19, #EN_POS]
    NEAR d8, 0x4012000000000000, "in the middle of the block"
    ldr d8, [x19, #EN_POS+16]
    NEAR d8, 0xc004000000000000, "of both sides"
    IS x19, W_AGE, -24000, "a ghastling"
    BITIS EN_FLAGS, EF2_BABY, 1, "that looks like one"
    BITIS EN_FLAGS, EF2_PERSIST, 0, "nothing keeps it"
    SND 1, ghastling.spawn, "it is heard"
    LEAVE

keeping:
    ENTER
    GHAST
    PUT x19, STILL, 7
    mov x0, x19
    bl copy
    mov x19, x0
    IS x19, STILL, 7, "still_timeout is kept"
    CSTR x0, "still_timeout"
    bl savedint
    EQ w0, 7, "by its name"
    GHAST D20, 1
    PUT x19, W_AGE, -500
    mov x0, x19
    bl copy
    mov x19, x0
    IS x19, W_AGE, -500, "its age"
    mov x0, x19
    bl _hg_pre
    IS x19, SETUP, 1, "and it is a ghastling again"
    LEAVE

brainof:
    ldr x0, [x19, #EN_AI]
    mov w9, #AI_TARGETS
    add x20, x0, x9
    ret
.macro MEM m, want, name
    bl brainof
    ldr w0, [x20, #BR_HAVE]
    ubfx w0, w0, #\m, #1
    EQ w0, \want, "\name"
.endm
friends:                                ; AdultSensorAnyType
    ENTER
    mov w21, #0
1:  GHAST D8, 1
    cmp w21, #1
    b.eq 2f
    b.hi 3f
    SPAWN x22, cow, D5, D8, DHALF
    b 4f
2:  SPAWN x22, zombie, D5, D8, DHALF
    b 4f
3:  SPAWN x22, cow, D5, D8, DHALF
    BITS x22, EF2_BABY
4:  NOAI x22, 1
    mov w23, #42                        ; each has looked once after it knew who is there
5:  mov x0, x19
    bl _hg_pre
    subs w23, w23, #1
    b.ne 5b
    MEM M_VIS, 1, "it looked around"
    cmp w21, #0
    cset w24, eq
    bl brainof
    ldr w0, [x20, #BR_HAVE]
    ubfx w0, w0, #M_ADULT, #1
    cmp w0, w24
    cset w0, eq
    CHECK "it follows a cow, no zombie, no calf", x21
    add w21, w21, #1
    cmp w21, #3
    b.lo 1b
    LEAVE

brain:
    ENTER
    GHAST D8, 1
    COPYRNG x19, #EN_RNG
    ldr x1, [x19, #EN_AI]
    mov x0, x19
    ADR x1, _brain_ghastling
    bl _brain_init
    bl brainof
    mov w21, #0
1:  ADR x0, rngc
    mov w1, #20
    bl _lr_bound
    add x9, x20, #BR_SENS
    ldr w9, [x9, w21, uxtw #2]
    cmp w0, w9
    cset w0, eq
    CHECK "a draw for each sensor", x21
    add w21, w21, #1
    cmp w21, #5
    b.lo 1b
    SAMERNG x19, #EN_RNG, "and no more"
    ; it comes to a player with a snowball, to their eyes
    GHAST D8, 1
    CSTR x0, "minecraft:snowball"
    bl playerhas
    AT D10, D8, DHALF
    mov w0, #0
    bl playerat
    ALL 25
    MEM M_TPLAYER, 1, "it sees the food"
    ldr d8, [x19, #EN_POS]
    ALL 40
    ldr d0, [x19, #EN_POS]
    fmov d1, #1.5
    fadd d1, d8, d1
    fcmp d0, d1
    cset w0, gt
    CHECK "and flies to it", #0
    ALL 160
    ldr d0, [x19, #EN_POS]
    fmov d1, #5.0
    fcmp d0, d1
    cset w0, gt
    CHECK "until it is near", #0
    ; a player without one: BabyFollowAdult with a player
    GHAST D8, 1
    CSTR x0, "minecraft:stick"
    bl playerhas
    AT D10, D8, DHALF
    mov w0, #0
    bl playerat
    bl brainof
    mov w21, #4000                      ; a stroll begun before it saw them comes first
1:  ldp d0, d1, [x19, #EN_POS]        ; who goes along: it floats far
    ldr d2, [x19, #EN_POS+16]
    fmov d3, #6.0
    fadd d0, d0, d3
    mov w0, #0
    bl playerat
    bl tickall
    ldr w9, [x20, #BR_HAVE]
    tbz w9, #M_WALK, 2f
    add x0, x20, #BR_WALK
    ldr w9, [x0, #TR_FLAGS]
    tst w9, #TRF_ENT
    b.eq 2f
    bl _ai_who
    cmp x0, #1
    b.eq 3f
2:  subs w21, w21, #1
    b.ne 1b
3:  cmp w21, #0
    cset w0, ne
    CHECK "it follows a player anyway", #0
    ldr w0, [x20, #BR_WSPD]
    EQ w0, 0x3f8ccccd, "at 1.1"
    ; hurt: it panics through the air
    GHAST D8, 1
    SPAWN x22, zombie, D5, D8, DHALF
    NOAI x22, 1
    ALL 22
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:mob_attack"
    bl _reg_find
    mov w1, w0
    mov x0, x19
    fmov s0, #1.0
    mov x2, x22
    bl _awater_hurt
    ALL 21
    MEM M_PANIC, 1, "it panics"
    bl brainof
    IS x20, BR_ACT, ACT_PANIC, "with all it does"
    LEAVE

growing:                                ; grown_up
    ENTER
    GHAST D8, 1
    CSTR x0, "minecraft:snowball"
    bl playerhas
    AT D10, D8, DHALF
    mov w0, #0
    bl playerat
    ALL 40
    bl brainof
    ldr w21, [x20, #BR_SINKCD]
    PUT x19, W_AGE, -1
    ALL 1
    IS x19, W_AGE, 0, "it grows up"
    IS x19, SETUP, 2, "in the same tick"
    AIIS AI_NGOALS, 3, "it has goals now"
    AIIS AI_NKIND, NAV_GROUND, "another way of moving"
    AIIS AI_NPATHLEN, 0x41800000, "16 blocks"
    bl brainof
    ldr w0, [x20, #BR_HAVE]
    EQ w0, 0, "and remembers nothing"
    ldr x0, [x20]
    ADR x9, _brain_ghastling
    cmp x0, x9
    cset w0, eq
    CHECK "its brain stays, asleep", #0
    IS x19, EN_WIDTH, 0x40800000, "4 wide"
    ALL 30
    bl brainof
    ldr w0, [x20, #BR_HAVE]
    EQ w0, 0, "asleep for good"
    LEAVE

alive:
    ENTER
    bl empty
    bl plane
    SPAWN x19, happy_ghast, DHALF, D10, DHALF
    ldr w20, [x19, #EN_HEALTH]
    fmov d9, #0.0
    mov w21, #300
1:  ldr d8, [x19, #EN_POS]
    ALL 1
    ldr d0, [x19, #EN_POS]
    fabd d0, d0, d8
    fmaxnm d9, d9, d0
    subs w21, w21, #1
    b.ne 1b
    fcmp d9, #0.0
    cset w0, gt
    CHECK "it floats about", #0
    MOV64 x9, 0x3fe0000000000000
    fmov d0, x9
    fcmp d9, d0
    cset w0, mi
    CHECK "slowly", #0
    ldr w0, [x19, #EN_HEALTH]
    cmp w0, w20
    cset w0, eq
    CHECK "and is well", #0
    ldr d0, [x19, #EN_POS+8]
    fcmp d0, #0.0
    cset w0, gt
    CHECK "above the ground", #0
    PUT x19, STILL, 0                   ; on it, and off it
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fmov d3, #4.5                   ; it may still rise a little, and he must not end up below its top
    fadd d1, d1, d3
    mov w0, #0
    bl playerat
    ALL 2
    ldr d8, [x19, #EN_POS]
    ALL 20
    ldr d0, [x19, #EN_POS]
    fcmp d0, d8
    cset w0, eq
    CHECK "it holds still under the player", #0
    ADR x9, _ai_player
    str wzr, [x9, #PV_FLAGS]
    ALL 400                             ; it may rest for a while first
    ldr d0, [x19, #EN_POS]
    fcmp d0, d8
    cset w0, ne
    CHECK "and flies on afterwards", #0
    LEAVE
