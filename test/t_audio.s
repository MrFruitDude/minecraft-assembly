; Tests for audio.s. Everything is mixed offline: no output device is opened and nothing is played.
; Run: tools/t.sh audio
; Here: that it is silent and harmless when off, keeps the registers of its callers, and that CoreAudio gets what the
; mixer makes. What it makes is checked by test/sound_run.py, which this runs: loops, streams, steering, pause.
.include "test.inc"
.include "sound.inc"

.set FRAMES, 512*40
.zerofill __DATA,__bss,pcm,PC_DATA+FRAMES*2+2,4
.zerofill __DATA,__bss,out,FRAMES*4+64,4
.zerofill __DATA,__bss,stereo,FRAMES*4+64,4
.data
.p2align 3
eye: .double 1.0, 2.0, 3.0
.text

; start() -> what _audio_voice says to the sound `pcm`, in the middle, at volume 0.75
.p2align 2
start:
    ENTER 64
    ADR x9, pcm
    MOV32 w10, 0x3f400000
    fmov s0, w10
    fmov s1, #1.0
    str x9, [sp, #AV_PCM]
    stp s0, s1, [sp, #AV_VOL]
    fmov s0, #-1.0
    str s0, [sp, #AV_MAX]
    stp wzr, wzr, [sp, #AV_POS]
    str wzr, [sp, #AV_POS+8]
    mov w9, #CAT_BLOCKS
    mov w10, #AVF_RELATIVE
    stp w9, w10, [sp, #AV_CAT]
    stp wzr, wzr, [sp, #AV_GEN]
    mov x0, sp
    CKCALL _audio_voice
    LEAVE

; every(): calls everything once
.p2align 2
every:
    ENTER
    bl start
    mov w19, w0
    mov w0, #1
    fmov s0, #1.0
    fmov s1, #1.0
    fmov s2, #1.0
    fmov s3, #1.0
    fmov s4, #1.0
    CKCALL _audio_ctl_set
    mov w0, #1
    CKCALL _audio_ctl_stop
    mov w0, #1
    CKCALL _audio_ctl_done
    mov w0, #0x7ff
    CKCALL _audio_hold
    mov w0, #0
    CKCALL _audio_hold
    mov w0, #CAT_MASTER
    fmov s0, #1.0
    CKCALL _audio_category
    mov w0, #NUM_CATS
    fmov s0, #1.0
    CKCALL _audio_category
    mov w0, #-1
    fmov s0, #1.0
    CKCALL _audio_category
    ADR x0, eye
    movi d0, #0
    movi d1, #0
    CKCALL _audio_listener
    CKCALL _audio_voices_stop
    CKCALL _audio_voices_used
    mov w0, w19
    LEAVE

; silent(): the mixer has nothing: it says so and writes zeros
.p2align 2
silent:
    ENTER
    ADR x0, out
    mov w1, #0x5a
    MOV32 x2, FRAMES*4
    bl _memset
    ADR x0, out
    mov w1, #1500
    CKCALL _audio_mix
    ADR x9, out
    mov w10, #1500
1:  ldr w11, [x9], #4
    orr w0, w0, w11
    subs w10, w10, #1
    b.ne 1b
    ldr w11, [x9]
    MOV32 w12, 0x5a5a5a5a
    cmp w0, #0
    ccmp w11, w12, #0, eq
    cset x0, eq
    CHECK "silence", #0
    LEAVE

FN _main
    ENTER 176
    CSTR x0, "mkdir -p build/t_audio"
    bl _system
    ; Noise
    ADR x9, pcm
    mov w10, #FRAMES
    mov w11, #1
    stp w10, w11, [x9, #PC_FRAMES]
    mov w10, #44100
    MOV32 w11, PC_DATA+FRAMES*2+2
    stp w10, w11, [x9, #PC_RATE]
    add x9, x9, #PC_DATA
    MOV32 w10, 12345
    MOV32 w12, 1103515245
    MOV32 w13, FRAMES
1:  mul w10, w10, w12
    add w10, w10, #57
    asr w11, w10, #18
    strh w11, [x9], #2
    subs w13, w13, #1
    b.ne 1b
    ADR x10, pcm
    ldrh w11, [x10, #PC_DATA]
    strh w11, [x9]

    ; ---- Off ----
    mov w0, #0
    CKCALL _audio_init
    CKCALL _audio_enabled
    mov w19, w0
    bl every
    orr w19, w19, w0
    cmp w19, #0
    cset x0, eq
    CHECK "off", #0
    bl silent
    MOV32 w0, 0x7a7a7a7a            ; no such output unit
    CKCALL _audio_open
    ADR x9, _audio_unit
    ldr x9, [x9]
    cmp w0, #0
    ccmp x9, #0, #0, ne
    cset x0, eq
    CHECK "missing output unit", #0

    ; ---- On, without a device ----
    CKCALL _audio_init_offline
    CKCALL _audio_enabled
    cmp w0, #1
    cset x0, eq
    CHECK "on", #0
    bl silent
    bl every
    cmp w0, #1
    cset x0, eq
    CHECK "voice", #0
    ADR x0, out
    mov w1, #4096
    CKCALL _audio_mix
    bl silent

    ; ---- The render callback, driven by CoreAudio's offline output unit ('genr') ----
    bl start
    ADR x0, out
    MOV32 w1, FRAMES
    CKCALL _audio_mix
    cmp w0, #1
    cset x0, eq
    CHECK "something plays", #0
    bl silent_rest
    MOV32 w0, 0x67656e72
    CKCALL _audio_open
    cmp w0, #0
    cset x19, eq
    mov x0, x19
    CHECK "offline output unit", #0
    cbz x19, 5f
    ; Same format on its output: lpcm, 44100, stereo i16
    MOV64 x9, 0x40e5888000000000    ; 44100.0
    str x9, [sp, #16]
    MOV32 w9, 0x6c70636d
    mov w10, #12
    stp w9, w10, [sp, #24]
    mov w9, #4
    mov w10, #1
    stp w9, w10, [sp, #32]
    mov w10, #2
    stp w9, w10, [sp, #40]
    mov w9, #16
    stp w9, wzr, [sp, #48]
    ADR x9, _audio_unit
    ldr x0, [x9]
    bl _AudioUnitUninitialize
    ADR x9, _audio_unit
    ldr x0, [x9]
    mov w1, #8
    mov w2, #2
    mov w3, #0
    add x4, sp, #16
    mov w5, #40
    bl _AudioUnitSetProperty
    mov w20, w0
    ADR x9, _audio_unit
    ldr x0, [x9]
    bl _AudioUnitInitialize
    orr w0, w0, w20
    cmp w0, #0
    cset x0, eq
    CHECK "offline unit format", #0
    bl start
    ADR x0, stereo
    mov w1, #0x5a
    MOV32 x2, FRAMES*4
    bl _memset
    ; AudioTimeStamp at 64 (64 bytes, sample time valid), AudioBufferList at 128
    add x9, sp, #64
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    stp xzr, xzr, [x9, #32]
    mov w10, #1
    str w10, [x9, #56]
    str wzr, [x9, #60]
    str xzr, [x9, #48]
    mov w19, #0
4:  mov w9, #1
    str x9, [sp, #128]
    mov w9, #2                      ; channels
    mov w10, #2048
    stp w9, w10, [sp, #136]
    ADR x9, stereo
    add x9, x9, x19, lsl #2
    str x9, [sp, #144]
    str wzr, [sp, #160]             ; action flags
    ucvtf d0, w19
    str d0, [sp, #64]
    ADR x9, _audio_unit
    ldr x0, [x9]
    add x1, sp, #160
    add x2, sp, #64
    mov w3, #0
    mov w4, #512
    add x5, sp, #128
    bl _AudioUnitRender
    mov w20, w0
    cmp w0, #0
    cset x0, eq
    CHECK "AudioUnitRender", x20
    add w19, w19, #512
    mov w9, #FRAMES
    cmp w19, w9
    b.lo 4b
    ADR x0, stereo
    ADR x1, out
    MOV32 x2, FRAMES*4
    bl _memcmp
    cmp w0, #0
    cset x0, eq
    CHECK "CoreAudio gets the mix", #0
    ADR x9, _audio_unit
    ldr x0, [x9]
    bl _AudioComponentInstanceDispose
    ADR x9, _audio_unit
    str xzr, [x9]

5:  CSTR x0, "python3 -I test/sound_run.py audio"
    bl _system
    cmp w0, #0
    cset x0, eq
    CHECK "sound_run.py audio", #0
    CSTR x0, "audio"
    bl _t_done
    LEAVE

; silent_rest(): lets the voice end; `out` stays
.p2align 2
silent_rest:
    ENTER
    ADR x0, stereo
    mov w1, #64
    CKCALL _audio_mix
    ADR x0, stereo
    mov w1, #64
    CKCALL _audio_mix
    mov w19, w0
    CKCALL _audio_voices_used
    orr w0, w0, w19
    cmp w0, #0
    cset x0, eq
    CHECK "over at the end of the file", #0
    LEAVE
