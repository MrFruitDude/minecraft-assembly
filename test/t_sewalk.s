; Tests for sewalk.s. Run: tools/t.sh sewalk blocks pack rng json
; Here: the registers of the caller and silence when sound is off. The rules are checked by test/sound_run.py walk, which
; this runs.
.include "test.inc"
.include "contract.inc"
.set PLAY_DEFS_ONLY, 1
.include "../play.s"
.globl _play_me
.zerofill __DATA,__common,_play_me,PM_SIZE,4

.zerofill __DATA,__bss,pl,PL_SIZE,3
.zerofill __DATA,__bss,sounds,4,2
.zerofill __DATA,__bss,enabled,4,2
.globl _se_worlds
.zerofill __DATA,__common,_se_worlds,4,2
.text

FN _world_get_block                 ; stone everywhere below 1
    cmp w1, #0
    cset w0, le
    ret
FN _se_play
    ADR x9, sounds
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
FN _se_block
    b _se_play
FN _audio_enabled
    ADR x9, enabled
    ldr w0, [x9]
    ret

; walk() -> sounds of 100 ticks along x, 0.2 a tick
.p2align 2
walk:
    ENTER
    ADR x9, _se_worlds
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ADR x9, sounds
    str wzr, [x9]
    ADR x19, pl
    fmov d0, #0.5
    fmov d1, #1.0
    stp d0, d1, [x19, #PL_POS]
    str d0, [x19, #PL_POS+16]
    mov w9, #PF_GROUND
    str w9, [x19, #PL_FLAGS]
    mov w20, #100
1:  ldp d0, d1, [x19, #PL_POS]
    ldr d2, [x19, #PL_POS+16]
    MOV64 x9, 0x3fc999999999999a    ; 0.2
    fmov d3, x9
    fadd d3, d0, d3
    str d3, [x19, #PL_POS]
    mov x0, x19
    mov w1, #PF_GROUND
    CKCALL _se_walk
    subs w20, w20, #1
    b.ne 1b
    ADR x9, sounds
    ldr w0, [x9]
    LEAVE

FN _main
    ENTER
    CSTR x0, "mkdir -p build/t_sewalk"
    bl _system
    bl walk
    cmp w0, #0
    cset x0, eq
    CHECK "sound is off", #0
    CSTR x0, "build/pack/26.4.1.pack"
    CKCALL _blocks_init
    cbz w0, 1f
    CSTR x0, "SKIP: no build/pack/26.4.1.pack\n"
    bl _printf
    b 9f
1:  ADR x9, enabled
    mov w10, #1
    str w10, [x9]
    bl walk
    mov x19, x0
    cmp w0, #11
    cset x0, eq
    CHECK "steps of 20 blocks", x19
    ADR x20, _play_me
    mov w9, #PMF_WORLD              ; on a server, in a cart
    str w9, [x20, #PM_FLAGS]
    mov w9, #7
    str w9, [x20, #PM_VEHICLE]
    bl walk
    mov x19, x0
    cmp w0, #0
    cset x0, eq
    CHECK "no steps while riding", x19
    mov w9, #-1
    str w9, [x20, #PM_VEHICLE]
    bl walk
    mov x19, x0
    cmp w0, #11
    cset x0, eq
    CHECK "on foot on a server", x19
    str xzr, [x20, #PM_FLAGS]       ; the number of a server left behind
    str wzr, [x20, #PM_VEHICLE]
    bl walk
    mov x19, x0
    cmp w0, #11
    cset x0, eq
    CHECK "in an own world", x19
    CSTR x0, "python3 -I test/sound_run.py walk"
    bl _system
    cmp w0, #0
    cset x0, eq
    CHECK "sound_run.py walk", #0
9:  CSTR x0, "sewalk"
    bl _t_done
    LEAVE
