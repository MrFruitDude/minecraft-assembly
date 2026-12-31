; soundev.s with resource packs, for "python3 -I test/respack_run.py sounds": the sound events with the chosen packs of
; RP_HOME, read as in the game: first without packs, then again. Nothing is played: the mixer runs offline. Lines of
; standard input:
;   NAME      id, category and weight of the event, then its entries: "id weight distance volume pitch flags file"
;   >NAME     loads the files of the event: how many came and how many failed
;   ~NAME     plays it once and lets the mixer run: how many voices started
;   !         reads everything again; ? prints the memory of the process in KB
.include "test.inc"
.include "sound.inc"
.include "test/stub_level.s"
.set SS_STARTED, 0
.set SS_LOADED, 16
.set SS_FAILED, 20
.zerofill __DATA,__bss,line,4096,3
.zerofill __DATA,__bss,mix,16384,4
.zerofill __DATA,__bss,took,8,3
.section __TEXT,__const
.p2align 3
eye: .double 0, 0, 0
.text
.macro PRINT fmt, a=xzr, b=xzr, c=xzr, d=xzr, e=xzr, f=xzr
    stp \e, \f, [sp, #-16]!
    stp \c, \d, [sp, #-16]!
    stp \a, \b, [sp, #-16]!
    CSTR x0, "\fmt"
    bl _printf
    add sp, sp, #48
.endm
.p2align 2
; settle(): until the loader has nothing left; the mixer runs as it would
settle:
    ENTER
    mov w19, #10000
1:  ADR x0, eye
    CKCALL _se_listener
    ADR x0, mix
    mov w1, #512
    mov w2, #44100
    bl _audio_mix
    bl _se_busy
    cbz w0, 2f
    mov w0, #500
    bl _usleep
    subs w19, w19, #1
    b.ne 1b
2:  LEAVE

show:                               ; w0 event
    ENTER 64
    mov w19, w0
    mov x1, sp
    bl _se_event
    cbz w0, 9f
    ldp w20, w21, [sp]
    ldp w22, w23, [sp, #8]
    PRINT "id %lld category %lld weight %lld", x19, x23, x22
1:  cbz w21, 9f
    mov w0, w20
    add x1, sp, #16
    bl _se_entry
    mov x24, x0
    ldp w22, w23, [sp, #16]
    ldp w25, w26, [sp, #24]
    sxtw x22, w22
    sxtw x26, w26
    PRINT " | %lld %lld %lld %llx", x22, x25, x26, x23
    ldp s0, s1, [sp, #32]
    fcvt d0, s0
    fcvt d1, s1
    fmov x9, d0
    fmov x10, d1
    PRINT " %.4f %.4f", x9, x10
    cbz x24, 3f
    ldr w9, [x24, #20]
    cmn w9, #1
    b.ne 2f
    ldr x9, [x24]
    PRINT " %s", x9
    b 3f
2:  ldr w10, [x24]
    rev w10, w10
    PRINT " %08llx.%lld", x10, x9
3:  add w20, w20, #1
    sub w21, w21, #1
    b 1b
9:  PRINT "\n"
    LEAVE

FN _main
    ENTER 32
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    bl _assets_open
    bl _audio_init_offline
    bl _rt_time_ns
    mov x20, x0
    bl _se_init
    mov w21, w0
    bl _rt_time_ns
    sub x20, x0, x20
    PRINT "start %lld us %lld\n", x21, x20
    bl _opt_new
    mov x19, x0
    CSTR x0, "RP_HOME"
    bl _getenv
    bl _chdir
    mov x0, x19
    CSTR x1, "options.txt"
    bl _opt_load
    CSTR x0, "."
    mov x1, x19
    bl _rp_init
    bl _rt_time_ns
    mov x20, x0
    CKCALL _se_reload
    bl _rt_time_ns
    sub x20, x0, x20
    PRINT "again us %lld\n", x20
1:  GOT x9, ___stdinp
    ldr x2, [x9]
    ADR x19, line
    mov x0, x19
    mov w1, #4096
    bl _fgets
    cbz x0, 9f
    mov x0, x19
    CSTR x1, "\n"
    bl _strcspn
    strb wzr, [x19, x0]
    ldrb w9, [x19]
    cmp w9, #'!'
    b.eq 5f
    cmp w9, #'?'
    b.eq 6f
    cmp w9, #'>'
    b.eq 3f
    cmp w9, #'~'
    b.eq 3f
    mov x0, x19
    CKCALL _se_find
    mov w20, w0
    PRINT "%s = ", x19
    mov w0, w20
    bl show
    b 1b
3:  mov w22, w9
    add x0, x19, #1
    bl _se_find
    mov w20, w0
    ADR x9, _se_stats
    ldp w23, w24, [x9, #SS_LOADED]
    ldr w25, [x9, #SS_STARTED]
    cmp w22, #'>'
    b.ne 4f
    mov w0, w20
    CKCALL _se_warm
    b 41f
4:  mov w0, w20
    mov w1, #CAT_AUTO
    movi d0, #0
    movi d1, #0
    movi d2, #0
    fmov s3, #1.0
    fmov s4, #1.0
    CKCALL _se_play
41: bl settle
    ADR x9, _se_stats
    ldp w10, w11, [x9, #SS_LOADED]
    ldr w12, [x9, #SS_STARTED]
    sub w10, w10, w23
    sub w11, w11, w24
    sub w12, w12, w25
    PRINT "%s = loaded %lld failed %lld started %lld\n", x19, x10, x11, x12
    b 1b
5:  bl _se_stop_all                 ; the game's mixer would let go of the samples by itself
    mov w22, #17                    ; voices fade out first
51: ADR x0, mix
    mov w1, #512
    mov w2, #44100
    bl _audio_mix
    subs w22, w22, #1
    b.ne 51b
    CKCALL _se_reload
    b 1b
6:  bl _malloc_zone_pressure_relief_all
    sub sp, sp, #512
    bl _getpid
    mov w1, #4
    mov x2, sp
    bl _proc_pid_rusage
    ldr x20, [sp, #72]
    lsr x20, x20, #10
    add sp, sp, #512
    PRINT "? = %lld\n", x20
    b 1b
9:  mov w0, #0
    LEAVE
.p2align 2
_malloc_zone_pressure_relief_all:
    mov x0, #0
    mov x1, #0
    b _malloc_zone_pressure_relief
