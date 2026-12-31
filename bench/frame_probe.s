; bench/frame_probe.s: the clocks of bench/frame.py. Only its measuring build links this; the game never does.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "sky.inc"

; WRAP name, number: _fp_<name> calls _<name> and adds its time to fp_spent[number]. Arguments and results go through untouched
.macro WRAP name, number
.globl _fp_\name
.p2align 2
_fp_\name:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    mrs x16, CNTVCT_EL0
    str x16, [sp, #16]
    bl _\name
    mrs x16, CNTVCT_EL0
    ldr x17, [sp, #16]
    sub x16, x16, x17
    adrp x17, _fp_spent@PAGE
    add x17, x17, _fp_spent@PAGEOFF
    str x0, [sp, #24]
    ldr x0, [x17, #8*\number]
    add x0, x0, x16
    str x0, [x17, #8*\number]
    ldr x0, [sp, #24]
    ldp x29, x30, [sp], #48
    ret
.endm
.text
    WRAP skinui_frame, 0
    WRAP rl_step, 0
    WRAP stream_update, 1
    WRAP sky_frame, 2
    WRAP bolt_frame, 3
    WRAP beam_frame, 3
    WRAP stream_draws, 4
    WRAP cl_ents, 5
    WRAP pw_quads, 6
    WRAP cl_hud, 7

.section __DATA,__const
.p2align 2
.globl _fp_off                      ; where frame_probe.m finds the counts of a frame
_fp_off:
    .long FP_NDRAWS, FP_NTDRAWS, FP_DRAWS, FP_TDRAWS, DR_QUADS, DR_SIZE, FP_SKY, SK_DRAW, DRAW_CLOUDS-1, FP_CLOUD, CD_NQUADS
    .long FP_ENTQUADS, FP_FLATQUADS, FP_TAGQUADS, FP_HANDQUADS, FP_HUDQUADS, FP_PARTQUADS, FP_GLASSQUADS, FP_NLINES
.zerofill __DATA,__common,_fp_spent,64,3
.zerofill __DATA,__common,_fp_t,128,3
.globl _fp_spent
.globl _fp_t
