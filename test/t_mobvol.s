; Test of _se_mob_volume (soundev.s) against mobs/ai.rs sound_volume and mobs/happy_ghast.rs volume, written down here.
; TN=mobvol tools/t.sh soundev audio jobs sounds pack rng json respack assets font options
.include "test.inc"
.include "parity.inc"

.zerofill __DATA,__bss,mob,EN_SIZE,4
.section __TEXT,__const
.p2align 3
; a name of 32 bytes, EN_DATA0, EN_FLAGS, the volume in tenths
.macro ROW name, data, flags, want
9:  .asciz "minecraft:\name"
    .space 32 - (. - 9b)
    .long \data, \flags, \want, 0
.endm
rows:
    .irp who, squid, glow_squid, cow, mooshroom, bee, allay, wolf
    ROW \who, 7, 0, 4
    .endr
    .irp who, horse, donkey, mule, skeleton_horse, zombie_horse, camel, camel_husk, llama, trader_llama
    ROW \who, 7, 0, 8
    .endr
    ROW bat, 0, 0, 1
    ROW warden, 0, 0, 40
    ROW ghast, 0, 0, 50
    ROW happy_ghast, 0, 0, 40
    ROW happy_ghast, 0, EF2_BABY, 10
    .irp who, slime, magma_cube, sulfur_cube
    ROW \who, -5, 0, 4
    ROW \who, 0, 0, 4
    ROW \who, 1, 0, 4
    ROW \who, 2, 0, 8
    ROW \who, 4, 0, 16
    ROW \who, 127, 0, 508
    ROW \who, 1000000, 0, 508
    .endr
    .irp who, zombie, pig, sheep, chicken, cat, dolphin, axolotl, tadpole, item, player, elder_guardian
    ROW \who, 7, EF2_BABY, 10
    .endr
rows_end:
.text

FN _lvl_get                         ; for the sounds of blocks, not used here
FN _lvl_be
    mov x0, #0
    ret

FN _main
    ENTER 16
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cmp w0, #0
    cset w1, eq
    mov w0, w1
    CHECK "the pack is there", #0
    ADR x20, rows
    mov w21, #0
1:  mov x0, x20
    bl _ent_find
    mvn w0, w0
    lsr w0, w0, #31
    CHECK "the game knows this mob", x21
    mov x0, x20
    bl _ent_find
    ADR x22, mob
    str w0, [x22, #EN_TYPE]
    ldp w9, w10, [x20, #32]
    str w9, [x22, #EN_DATA0]
    str w10, [x22, #EN_FLAGS]
    mov x0, x22
    CKCALL _se_mob_volume
    ldr s1, [x20, #40]
    ucvtf s1, s1
    fmov s2, #10.0
    fdiv s1, s1, s2
    fcmp s0, s1
    cset w0, eq
    CHECK "its volume", x21
    add w21, w21, #1
    add x20, x20, #48
    ADR x9, rows_end
    cmp x20, x9
    b.lo 1b
    mov w9, #MV_NONE                ; a type that cannot be
    str w9, [x22, #EN_TYPE]
    mov x0, x22
    CKCALL _se_mob_volume
    fmov s1, #1.0
    fcmp s0, s1
    cset w0, eq
    CHECK "an unknown type", #0
    CSTR x0, "mobvol"
    bl _t_done
    LEAVE
.set MV_NONE, 60000
