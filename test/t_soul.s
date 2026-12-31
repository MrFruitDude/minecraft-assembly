; glide.s _soul_tick and what _move_fx makes of it: when Soul Speed takes hold and lets go, wears the boots and shows, the slide down
; honey, and Swift Sneak. Row by row against test/fixtures/soul.bin, which test/soul_oracle.rs works out with Horizon's own
; tick_soul_speed; both randoms run through all rows, so one draw too many or too few shows in all that follow.
;   TN=soul tools/t.sh glide player rng feat_misc json ../test/stub_glide ../test/stub_piston world blocks pack jmath
.include "test.inc"
.include "contract.inc"
.include "parity.inc"

.set ROW, 144                       ; test/soul_oracle.rs
.set R_SCALE, 48
.set R_WHAT, 56
.set R_MODE, 60
.set R_BOOTS, 64
.set R_HOW, 68
.set R_SPEED, 72
.set R_EFF, 80
.set R_WORN, 88
.set R_PITCH, 92
.set R_SOUL, 96
.set T_BITS, 141                    ; player.s PL_GLIDEBITS: 4 honey, 16 soul, 32 landed
.set A_SCALE, 24                    ; _player_attr
.set A_SNEAK, 32
.set A_SOUL, 56
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,lvl,LVL_SIZE,4
.zerofill __DATA,__bss,wearer,LR_SIZE,3
.zerofill __DATA,__bss,lev,8,2      ; levels of Soul Speed and Swift Sneak
.zerofill __DATA,__bss,ids,16,2     ; sounds: slide, escape, break; state of honey
.zerofill __DATA,__bss,breaks,4,2   ; what _combat_durability answers
.zerofill __DATA,__bss,cap,96,3
.set C_HOW, 0
.set C_PITCH, 4
.set C_SOUL, 8                      ; f64[6]
.set C_CRUMBS, 56
.set C_WORN, 60                     ; times
.set C_BAD, 64                      ; a call that is not as it should be
.set C_BROKE, 68
.set C_BREAKS, 72                   ; sounds of a thing that breaks

.text
.globl _vit_random, _combat_durability, _stat_broke, _pt_add, _pt_land, _pt_type, _item_ench_level, _lvl_sound
_vit_random:
    ADR x0, wearer
    ret
_item_ench_level:
    ldrb w9, [x1, #11]              ; minecraft:sOul, minecraft:sWift
    ADR x10, lev
    ldp w11, w12, [x10]
    cmp w9, #'o'
    csel w0, w11, wzr, eq
    cmp w9, #'w'
    csel w0, w12, w0, eq
    ret
bad:
    ADR x9, cap
    ldr w10, [x9, #C_BAD]
    add w10, w10, #1
    str w10, [x9, #C_BAD]
    ret
_combat_durability:
    ADR x9, _sv_inv
    add x9, x9, #36*SK_SIZE
    cmp x0, x9
    ccmp w1, #1, #0, eq
    ccmp w3, #0, #0, eq
    b.ne bad
    ADR x9, cap
    ldr w10, [x9, #C_WORN]
    add w10, w10, #1
    str w10, [x9, #C_WORN]
    ADR x9, breaks
    ldr w0, [x9]
    ret
_stat_broke:
    ADR x9, cap
    str w0, [x9, #C_BROKE]
    ret
_pt_type:
    mov w0, #77
    ret
_pt_add:
    cmp w0, #77
    ccmp x1, #0, #0, eq
    b.ne bad
    ADR x9, cap
    stp d0, d1, [x9, #C_SOUL]
    stp d2, d3, [x9, #C_SOUL+16]
    stp d4, d5, [x9, #C_SOUL+32]
    ldr w10, [x9, #C_HOW]
    orr w10, w10, #1
    str w10, [x9, #C_HOW]
    ret
; at_feet(d0-d2) -> eq when that is where the player is
at_feet:
    ADR x9, pl
    ldp d16, d17, [x9, #PL_POS]
    ldr d18, [x9, #PL_POS+16]
    fcmp d0, d16
    fccmp d1, d17, #0, eq
    fccmp d2, d18, #0, eq
    ret
_pt_land:
    mov x15, x30
    bl at_feet
    mov x30, x15
    b.ne bad
    ADR x9, ids
    ldr w9, [x9, #12]
    cmp w0, w9
    ccmp w1, #0, #0, eq
    b.ne bad
    ADR x9, cap
    ldr w10, [x9, #C_CRUMBS]
    add w10, w10, #1
    str w10, [x9, #C_CRUMBS]
    ret
_lvl_sound:
    mov x15, x30
    bl at_feet
    mov x30, x15
    b.ne bad
    ADR x9, lvl
    cmp x0, x9
    b.ne bad
    ADR x9, ids
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    ADR x9, cap
    fmov s5, #1.0
    cmp w1, w10
    b.ne 1f
    fcmp s3, s5
    fccmp s4, s5, #0, eq
    b.ne bad
    mov w11, #4
    b 2f
1:  cmp w1, w12
    b.ne 3f
    ldr w10, [x9, #C_BREAKS]
    add w10, w10, #1
    str w10, [x9, #C_BREAKS]
    ret
3:  cmp w1, w11
    b.ne bad
    MOV32 w11, 0x3f19999a           ; 0.6f
    fmov w12, s3
    cmp w11, w12
    b.ne bad
    str s4, [x9, #C_PITCH]
    mov w11, #2
2:  ldr w10, [x9, #C_HOW]
    orr w10, w10, w11
    str w10, [x9, #C_HOW]
    ret

; SAME name, at: 8 bytes of the capture x22 and of the row x21 are the same
.macro SAME name, mine, theirs
    ldr x9, [x22, #\mine]
    ldr x10, [x21, #\theirs]
    cmp x9, x10
    cset x0, eq
    CHECK "\name", x23
.endm
.macro ID at, name
    CSTR x0, "minecraft:\name"
    bl _snd_find
    str w0, [x19, #\at]
.endm

; step(x21 row): what a tick of the game would leave, then the end of the tick, then the start of the next
step:
    ENTER
    ADR x19, pl
    ADR x20, _player_attr
    ADR x22, cap
    ldp q0, q1, [x21]
    ldr q2, [x21, #32]
    str q0, [x19, #PL_POS]
    str d1, [x19, #PL_POS+16]
    mov d3, v1.d[1]
    str d3, [x19, #PL_PREV]
    stur q2, [x19, #PL_PREV+8]
    ldr x9, [x21, #R_SCALE]
    str x9, [x20, #A_SCALE]
    ldp w9, w10, [x21, #R_WHAT]
    str w10, [x19, #PL_MODE]
    and w10, w9, #3
    str w10, [x19, #PL_FLAGS]
    ubfx w10, w9, #2, #2
    lsl w10, w10, #4
    ubfx w11, w9, #4, #1
    orr w10, w10, w11, lsl #2
    strb w10, [x19, #T_BITS]
    ldr w9, [x21, #R_BOOTS]
    ADR x10, lev
    str w9, [x10]
    ADR x10, _sv_inv
    str w9, [x10, #36*SK_SIZE+SK_COUNT]     ; without boots there is no stack
    str xzr, [x22, #C_HOW]
    str wzr, [x22, #C_CRUMBS]
    stp xzr, xzr, [x22, #C_SOUL]
    stp xzr, xzr, [x22, #C_SOUL+16]
    stp xzr, xzr, [x22, #C_SOUL+32]
    mov x0, x19
    CKCALL _soul_tick
    mov x0, x19
    CKCALL _move_fx
    LEAVE

FN _main
    ENTER 32
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    cbz w0, 1f
    CSTR x0, "SKIP no pack\n"
    bl _printf
    b 9f
1:  bl _jm_init
    CSTR x0, "test/fixtures/soul.bin"
    mov x1, #0
    bl _rt_read_file
    cbnz x0, 1f
    CSTR x0, "SKIP soul.bin\n"
    bl _printf
    b 9f
1:  mov x24, x0
    ldr w25, [x24]
    ADR x19, ids
    ID 0, "block.honey_block.slide"
    ID 4, "particle.soul_escape"
    ID 8, "entity.item.break"
    CSTR x0, "minecraft:honey_block"
    bl _st_find
    str w0, [x19, #12]
    ADR x0, lvl
    ADR x1, pl
    CKCALL _glide_enter
    ADR x9, _player_end_fn
    ldr x9, [x9]
    ADR x10, _soul_tick
    cmp x9, x10
    cset x0, eq
    CHECK "the hook at the end of a tick", #0
    ADR x0, lvl+LVL_RNG
    mov x1, #1234
    bl _lr_seed
    ADR x0, wearer
    mov x1, #987
    bl _lr_seed
    ADR x22, cap
    ADR x26, _player_fx
    ADR x27, _player_attr
    add x21, x24, #56
    mov w23, #0
2:  bl step
    ldr w9, [x22, #C_HOW]               ; crumbs come in fives
    ldr w10, [x22, #C_CRUMBS]
    cbz w10, 3f
    cmp w10, #5
    mov w11, #8
    csinv w11, w11, wzr, eq
    orr w9, w9, w11
3:  ldr w10, [x21, #R_HOW]
    cmp w9, w10
    cset x0, eq
    CHECK "a soul, its sound, a slide's sound and crumbs", x23
    ldr w9, [x22, #C_PITCH]
    ldr w10, [x21, #R_PITCH]
    cmp w9, w10
    cset x0, eq
    CHECK "pitch", x23
    SAME "the soul's x", C_SOUL, R_SOUL
    SAME "the soul's y", C_SOUL+8, R_SOUL+8
    SAME "the soul's z", C_SOUL+16, R_SOUL+16
    SAME "the soul's speed x", C_SOUL+24, R_SOUL+24
    SAME "the soul's speed y", C_SOUL+32, R_SOUL+32
    SAME "the soul's speed z", C_SOUL+40, R_SOUL+40
    ldr w9, [x22, #C_WORN]
    ldr w10, [x21, #R_WORN]
    cmp w9, w10
    cset x0, eq
    CHECK "times the boots wore", x23
    ldr x9, [x26, #8]                   ; MV_ADD
    ldr x10, [x21, #R_SPEED]
    cmp x9, x10
    cset x0, eq
    CHECK "added to the speed", x23
    ldr x9, [x27, #A_SOUL]
    ldr x10, [x21, #R_EFF]
    cmp x9, x10
    cset x0, eq
    CHECK "movement efficiency", x23
    add x21, x21, #ROW
    add w23, w23, #1
    cmp w23, w25
    b.lo 2b
    ldr w9, [x22, #C_BAD]
    cmp w9, #0
    cset x0, eq
    CHECK "every call as it should be", x9

    ; Swift Sneak 0 to 5
    mov w23, #0
4:  ADR x9, lev
    str w23, [x9, #4]
    ADR x9, _sv_inv
    str w23, [x9, #37*SK_SIZE+SK_COUNT]
    ADR x0, pl
    CKCALL _move_fx
    add x9, x24, #8
    ldr x9, [x9, w23, uxtw #3]
    ldr x10, [x27, #A_SNEAK]
    cmp x9, x10
    cset x0, eq
    CHECK "sneaking speed with Swift Sneak", x23
    add w23, w23, #1
    cmp w23, #6
    b.lo 4b

    ; boots that break: counted, and heard once
    ADR x9, breaks
    mov w10, #1
    str w10, [x9]
    mov w10, #4242
    ADR x9, _sv_inv
    str w10, [x9, #36*SK_SIZE+SK_ITEM]
    add x21, x24, #56
    str wzr, [x22, #C_BREAKS]
    ldr w28, [x22, #C_WORN]
5:  bl step
    add x21, x21, #ROW
    ldr w9, [x22, #C_WORN]
    cmp w9, w28
    b.eq 5b
    ldp w9, w10, [x22, #C_BROKE]
    mov w11, #4242
    cmp w9, w11
    ccmp w10, #1, #0, eq
    cset x0, eq
    CHECK "boots that break", #0

    ; on a server only the slide is heard: it gives the attributes, the wear and the crumbs
    ADR x9, _rm_active
    mov w10, #1
    str w10, [x9]
    mov x9, #0x4010000000000000         ; what the server said
    str x9, [x27, #A_SOUL]
    str x9, [x27, #A_SNEAK]
    ldr w28, [x22, #C_WORN]
    add x21, x24, #56
    mov w23, #0
    mov w24, #0                         ; all that happened
6:  bl step
    ldp w9, w10, [x22, #C_HOW]
    ldr w11, [x22, #C_CRUMBS]
    orr w24, w24, w9
    cmp w11, #0
    csinv w24, w24, wzr, eq
    ldr d0, [x26, #8]
    fcmp d0, #0.0
    csinv w24, w24, wzr, eq
    add x21, x21, #ROW
    add w23, w23, #1
    cmp w23, w25
    b.lo 6b
    cmp w24, #4
    ldr w9, [x22, #C_WORN]
    ccmp w9, w28, #0, eq
    cset x0, eq
    CHECK "a server: the slide's sound alone", x24
    ldr x9, [x27, #A_SOUL]
    ldr x10, [x27, #A_SNEAK]
    mov x11, #0x4010000000000000
    cmp x9, x11
    ccmp x10, x11, #0, eq
    cset x0, eq
    CHECK "a server's attributes stay", #0
9:  CSTR x0, "soul"
    bl _t_done
    LEAVE
