; Audio: the mixer. Stereo, 44.1 kHz. Up to 247 voices with whole sounds and 8 that read from a stream, each with
; a place, distance, panning and a category. What they play is soundev.s.
; After horizon-client-render/src/audio.rs (mix_block, mix_gliding, stereo_gains).
;
; Threads: the game thread queues voices in a lock-free ring, the CoreAudio thread takes them out and mixes. Voices
; belong to the mixer alone. A voice with a control block follows what the game writes there: volume, pitch,
; place, stop. Samples (PCM, sound.inc) may be freed when PC_STARTED and PC_DONE are equal. A stream's samples
; come from a third thread, through its ring. Nothing here locks, waits or allocates.
.include "macros.inc"
.include "contract.inc"
.include "sound.inc"

.set RATE, 44100
.set BLOCK, 1024                    ; frames mixed at a time. A voice keeps its target gains that long
                                    ; (horizon-client-render/src/audio/reverb.rs SEND_BLOCK_FRAMES)
.set GLIDE_RUN, 64                  ; frames between steps of a gliding pitch

; Voice: the AV, free when AV_PCM is 0, then the mixer's own state
.set SV_POS, 48                     ; position in frames, 32.32. Of a stream: in its ring
.set SV_STEP, 56                    ; 32.32
.set SV_TSTEP, 64                   ; the step it glides to
.set SV_GL, 72                      ; f32[2] gains reached so far, left and right
.set SV_NEW, 80                     ; u32 1 before its first block
.set SV_PITCH, 84                   ; f32 the pitch of SV_TSTEP
.set SV_SEQ, 88                     ; u32 CT_SEQ when it was read
.set SV_BASE, 92                    ; u32 stream: frames before the ring's first one
.set SV_SIZE, 96
.set VOICES, STATIC_VOICES+STREAM_VOICES
.set SVRING, 512                    ; a power of two above VOICES + STOPS, so it never fills up
.set STOPS, 128                     ; requests to stop some voices that may wait in it

; Control block, 32 bytes
.set CT_SEQ, 0                      ; u32, odd while the values are being written
.set CT_VOL, 4                      ; f32
.set CT_PITCH, 8                    ; f32
.set CT_POS, 12                     ; f32[3]
.set CT_STOP, 24                    ; u32 1: fade out and end
.set CT_DONE, 28                    ; u32 1: no voice reads it. Written by the mixer, cleared by _audio_voice

; The listener: f64 eye[3], forward[3], up[3], right[3]
.set EAR_EYE, 0
.set EAR_FWD, 24
.set EAR_UP, 48
.set EAR_RIGHT, 72
.set EAR_SIZE, 96

.section __TEXT,__const
.p2align 3
stream_format:                      ; AudioStreamBasicDescription: stereo i16, native endian, packed
    .double 44100
    .long 0x6c70636d, 12, 4, 1, 4, 2, 16, 0     ; 'lpcm', signed | packed

.zerofill __DATA,__bss,_audio_unit,8,3      ; AudioUnit or NULL
.globl _audio_unit
.zerofill __DATA,__bss,enabled,4,2          ; game thread only
.zerofill __DATA,__bss,_audio_underruns,4,2 ; u32 blocks in which a stream had nothing left. Mixer
.globl _audio_underruns

; Game thread to mixer: svring, sv_tail, sv_gen, cat_gain, held, ctls, ear_seq and ear_new
.section __DATA,__data
.p2align 3
cat_gain:
.rept NUM_CATS
    .float 1.0
.endr
limit_peak: .float 32768.0                  ; mixer only: the limiter's level, 32768 = idle
.p2align 3
ears:       .double 0,0,0, 0,0,1, 0,1,0, -1,0,0 ; mixer only: the listener it uses, looking south
ear_new:    .double 0,0,0, 0,0,1, 0,1,0, -1,0,0 ; guarded by ear_seq
.zerofill __DATA,__bss,ear_seq,4,2          ; u32, odd while ear_new is being written
.zerofill __DATA,__bss,sv_gen,4,2           ; u32, voices of an older one fade out at once
.zerofill __DATA,__bss,held,4,2             ; u32, bit per category: its voices stand still
.zerofill __DATA,__bss,ctls,NUM_CTLS*32,5
.zerofill __DATA,__bss,svring,SVRING*AV_SIZE,7
.zerofill __DATA,__bss,sv_tail,128,7        ; u64 voices queued so far, game thread
.zerofill __DATA,__bss,sv_used,16,3         ; u64[2] the same, whole sounds and streams apart
.zerofill __DATA,__bss,sv_ended,128,7       ; u64[2] voices that are done, the same way. Mixer
.zerofill __DATA,__bss,stops_sent,4,2       ; u32 _audio_voices_stop_if so far, game thread
.zerofill __DATA,__bss,stops_done,4,2       ; u32 those the mixer has seen
.zerofill __DATA,__bss,sv_head,8,3          ; mixer only: u64 voices taken so far
.zerofill __DATA,__bss,sv_live,4,2          ; mixer only: voices in use
.zerofill __DATA,__bss,svoices,VOICES*SV_SIZE,4 ; mixer only
.zerofill __DATA,__bss,bus,BLOCK*8,4        ; mixer only: sum of the voices, f32 stereo

; ---- Game thread ----

; _audio_voice(const AV*) -> 1 if queued, 0 when all voices of its sort are playing already or the sound is off.
; Copies the AV. The values must be finite, the volume 0..1, the pitch above 0 and at most 8. The control
; block, if it has one, must be done and hold the same values (_audio_ctl_set).
FN _audio_voice
    ADR x9, enabled
    ldr w9, [x9]
    cbz w9, 9f
    ldr w14, [x0, #AV_FLAGS]
    ubfx x14, x14, #2, #1           ; AVF_STREAM
    mov w15, #STATIC_VOICES
    mov w16, #STREAM_VOICES
    cmp w14, #0
    csel w15, w15, w16, eq
    ADR x9, sv_used
    add x9, x9, x14, lsl #3
    ldr x10, [x9]
    ADR x11, sv_ended
    add x11, x11, x14, lsl #3
    ldar x11, [x11]
    sub x11, x10, x11
    cmp x11, x15
    b.hs 9f
    add x10, x10, #1
    str x10, [x9]
    ldr w9, [x0, #AV_CTL]
    cbz w9, 1f
    ADR x10, ctls
    add x10, x10, x9, lsl #5
    str xzr, [x10, #CT_STOP]        ; and CT_DONE
1:  ADR x9, sv_tail
    ldr x10, [x9]
    ADR x12, svring
    and x11, x10, #SVRING-1
    mov w13, #AV_SIZE
    madd x12, x11, x13, x12
    ldp q0, q1, [x0]
    ldr q2, [x0, #32]
    stp q0, q1, [x12]
    str q2, [x12, #32]
    ADR x13, sv_gen
    ldr w13, [x13]
    str w13, [x12, #AV_GEN]
    ldr x13, [x0, #AV_PCM]
    ldr w14, [x13, #PC_STARTED]
    add w14, w14, #1
    str w14, [x13, #PC_STARTED]
    add x10, x10, #1
    stlr x10, [x9]                  ; publishes the slot
    mov w0, #1
    ret
9:  mov w0, #0
    ret

; _audio_ctl_set(w0 control block 1..NUM_CTLS-1, s0 volume, s1 pitch, s2-s4 position): for the voice that has it, from
; its next block on. Volume and pitch glide there. The same limits as for _audio_voice.
FN _audio_ctl_set
    ADR x9, ctls
    ubfiz x10, x0, #5, #32
    add x9, x9, x10
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    dmb ish
    stp s0, s1, [x9, #CT_VOL]
    stp s2, s3, [x9, #CT_POS]
    str s4, [x9, #CT_POS+8]
    add w11, w10, #2
    stlr w11, [x9]
    ret

; _audio_ctl_stop(w0): its voice fades out within 35 ms and ends
FN _audio_ctl_stop
    ADR x9, ctls
    ubfiz x10, x0, #5, #32
    add x9, x9, x10
    add x9, x9, #CT_STOP
    mov w10, #1
    stlr w10, [x9]
    ret

; _audio_ctl_done(w0) -> 1 when its voice has ended
FN _audio_ctl_done
    ADR x9, ctls
    ubfiz x10, x0, #5, #32
    add x9, x9, x10
    add x9, x9, #CT_DONE
    ldar w0, [x9]
    ret

; _audio_voices_used() -> voices that are queued or playing
FN _audio_voices_used
    ADR x9, sv_used
    ldp x9, x10, [x9]
    ADR x11, sv_ended
    ldar x12, [x11]
    add x11, x11, #8
    ldar x11, [x11]
    add x9, x9, x10
    sub x9, x9, x12
    sub x0, x9, x11
    ret

; _audio_voices_stop(): every voice queued so far fades out within 35 ms
FN _audio_voices_stop
    ADR x9, sv_gen
    ldr w10, [x9]
    add w10, w10, #1
    stlr w10, [x9]
    ret

; _audio_voices_stop_if(w0 tag or 0 for any, w1 CAT_* or -1 for any) -> 1: the voices queued before this whose AVF_TAG bits and
; category are these fade out within 35 ms. It goes through the same ring as they do, so none after it is meant. 0: too many
; of these at once
FN _audio_voices_stop_if
    ADR x9, enabled
    ldr w9, [x9]
    cbz w9, 1f                      ; nothing plays
    ADR x9, stops_sent
    ldr w10, [x9]
    ADR x11, stops_done
    ldar w11, [x11]
    sub w11, w10, w11
    cmp w11, #STOPS
    b.hs 2f
    add w10, w10, #1
    str w10, [x9]
    ADR x9, sv_tail
    ldr x10, [x9]
    ADR x12, svring
    and x11, x10, #SVRING-1
    mov w13, #AV_SIZE
    madd x12, x11, x13, x12
    str xzr, [x12, #AV_PCM]         ; no samples: a request
    lsl w0, w0, #AVF_TAG
    stp w1, w0, [x12, #AV_CAT]
    add x10, x10, #1
    stlr x10, [x9]
1:  mov w0, #1
    ret
2:  mov w0, #0
    ret

; _audio_hold(w0 one bit per CAT_*): the voices of these categories fade out and stand still until their bit is
; 0 again. A voice that has not begun waits.
FN _audio_hold
    ADR x9, held
    stlr w0, [x9]
    ret

; _audio_enabled() -> 1 after a successful _audio_init(1) or _audio_init_offline
FN _audio_enabled
    ADR x9, enabled
    ldr w0, [x9]
    ret

; _audio_category(w0 CAT_*, s0 gain 0..1): the final gain of a category, also for what plays now
FN _audio_category
    cmp w0, #NUM_CATS
    b.hs 9f
    ADR x9, cat_gain
    str s0, [x9, w0, uxtw #2]
9:  ret

; _audio_listener(const double eye[3], s0 yaw, s1 pitch in degrees): where the player hears from. Yaw 0
; looks along +z, pitch 90 down. Values that are not finite are ignored. Game thread.
FN _audio_listener
    stp x29, x30, [sp, #-144]!
    mov x29, sp
    stp d8, d9, [sp, #16]
    stp d10, d11, [sp, #32]
    ldp d2, d3, [x0]
    ldr d4, [x0, #16]
    fcvt d5, s0
    fcvt d6, s1
    fadd d7, d2, d3
    fadd d7, d7, d4
    fadd d7, d7, d5
    fadd d7, d7, d6
    fsub d7, d7, d7                 ; 0 unless something is infinite or NaN
    fcmp d7, #0.0
    b.ne 9f
    stp d2, d3, [sp, #48+EAR_EYE]
    str d4, [sp, #48+EAR_EYE+16]
    MOV32 w9, 0x3c8efa35            ; pi / 180, to radians in f32
    fmov s2, w9
    fmul s0, s0, s2
    fmul s1, s1, s2
    fcvt d8, s0
    fcvt d9, s1
    fmov d0, d8
    bl _sin
    fmov d10, d0                    ; sin yaw
    fmov d0, d8
    bl _cos
    fmov d11, d0                    ; cos yaw
    fmov d0, d9
    bl _sin
    fmov d8, d0                     ; sin pitch
    fmov d0, d9
    bl _cos                         ; cos pitch
    ; forward = (-sin yaw cos pitch, -sin pitch, cos yaw cos pitch)
    fneg d1, d10
    fmul d2, d1, d0
    fneg d3, d8
    fmul d4, d11, d0
    ; up = (-sin yaw sin pitch, cos pitch, cos yaw sin pitch)
    fmul d5, d1, d8
    fmov d6, d0
    fmul d7, d11, d8
    stp d2, d3, [sp, #48+EAR_FWD]
    stp d4, d5, [sp, #48+EAR_FWD+16]
    stp d6, d7, [sp, #48+EAR_UP+8]
    ; right = forward x up
    fmul d16, d3, d7
    fmul d17, d4, d6
    fsub d16, d16, d17
    fmul d17, d4, d5
    fmul d18, d2, d7
    fsub d17, d17, d18
    fmul d18, d2, d6
    fmul d19, d3, d5
    fsub d18, d18, d19
    stp d16, d17, [sp, #48+EAR_RIGHT]
    str d18, [sp, #48+EAR_RIGHT+16]
    ; Publish. The odd number is visible before any of the new values, the even one after all of them.
    ADR x9, ear_seq
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    dmb ish
    ADR x12, ear_new
    add x13, sp, #48
    ldp q0, q1, [x13]
    ldp q2, q3, [x13, #32]
    ldp q4, q5, [x13, #64]
    stp q0, q1, [x12]
    stp q2, q3, [x12, #32]
    stp q4, q5, [x12, #64]
    add w11, w10, #2
    stlr w11, [x9]
9:  ldp d8, d9, [sp, #16]
    ldp d10, d11, [sp, #32]
    ldp x29, x30, [sp], #144
    ret

; ---- Mixer ----

; x\d = the step for the pitch in s\p of the PCM x\pcm: rate / 44100 * pitch, 32.32, at least 1. Clobbers d16, d17.
.macro STEP d, pcm, p
    ldr w\d, [x\pcm, #PC_RATE]
    ucvtf d16, w\d
    MOV32 w\d, RATE
    ucvtf d17, w\d
    fdiv d16, d16, d17
    fcvt d17, s\p
    fmul d16, d16, d17
    fcvtzu x\d, d16, #32
    cmp x\d, #0
    cinc x\d, x\d, eq
.endm

; sv_take(): the newest listener, and the queued voices. Leaf.
.p2align 2
sv_take:
    ; A read that overlaps a write is tried again a few times, then the listener of last time stays
    ADR x9, ear_seq
    ADR x10, ear_new
    mov w11, #4
1:  ldar w12, [x9]
    tbnz w12, #0, 2f
    ldp q0, q1, [x10]
    ldp q2, q3, [x10, #32]
    ldp q4, q5, [x10, #64]
    dmb ishld
    ldr w13, [x9]
    cmp w12, w13
    b.ne 2f
    ADR x10, ears
    stp q0, q1, [x10]
    stp q2, q3, [x10, #32]
    stp q4, q5, [x10, #64]
    b 3f
2:  subs w11, w11, #1
    b.ne 1b

3:  ADR x9, sv_head
    ldr x10, [x9]
    ADR x11, sv_tail
    ldar x11, [x11]
    cmp x10, x11
    b.eq 9f
    ADR x12, svring
    ADR x13, svoices                ; only moves forward: a slot passed is taken
    ADR x16, svoices + VOICES*SV_SIZE
    ADR x17, sv_live
    mov w8, #AV_SIZE
40: and x14, x10, #SVRING-1
    madd x14, x14, x8, x12
    ldr x15, [x14, #AV_PCM]
    cbnz x15, 4f
    ldp w0, w1, [x14, #AV_CAT]      ; stop some of those before it
    ADR x15, svoices
41: ldr x2, [x15, #AV_PCM]
    cbz x2, 42f
    ldp w2, w3, [x15, #AV_CAT]
    cmp w0, w2
    ccmn w0, #1, #4, ne             ; -1: any
    b.ne 42f
    lsr w3, w3, #AVF_TAG
    cmp w3, w1, lsr #AVF_TAG
    ccmp w1, #0, #4, ne
    b.ne 42f
    ldr w2, [x15, #AV_GEN]          ; as if it were from before _audio_voices_stop
    sub w2, w2, #1
    str w2, [x15, #AV_GEN]
42: add x15, x15, #SV_SIZE
    cmp x15, x16
    b.lo 41b
    ADR x15, stops_done
    ldr w2, [x15]
    add w2, w2, #1
    stlr w2, [x15]
    add x10, x10, #1
    cmp x10, x11
    b.ne 40b
    b 8f
4:  cmp x13, x16                    ; cannot happen: at most 255 are queued and playing
    b.hs 8f
    ldr x14, [x13, #AV_PCM]
    cbz x14, 5f
    add x13, x13, #SV_SIZE
    b 4b
5:  and x14, x10, #SVRING-1
    madd x14, x14, x8, x12
    ldp q0, q1, [x14]
    ldr q2, [x14, #32]
    stp q0, q1, [x13]
    str q2, [x13, #32]
    ldr x15, [x14, #AV_PCM]
    ldr s4, [x13, #AV_PITCH]
    STEP 14, 15, 4
    stp xzr, x14, [x13, #SV_POS]
    str x14, [x13, #SV_TSTEP]
    str xzr, [x13, #SV_GL]
    mov w14, #1
    str w14, [x13, #SV_NEW]
    str s4, [x13, #SV_PITCH]
    stp w14, wzr, [x13, #SV_SEQ]    ; odd: never a number that was read
    add x13, x13, #SV_SIZE
    ldr w14, [x17]
    add w14, w14, #1
    str w14, [x17]
    add x10, x10, #1
    cmp x10, x11
    b.ne 40b
8:  str x10, [x9]
9:  ret

; _audio_mix(i16 *out, w1 frames) -> 1, or 0 when all of it is silence. Starts queued voices
; and mixes the next frames, left and right interleaved. Realtime safe: no locks, no allocation, no system
; calls. One caller at a time: the device callback, or a test without a device.
.set MX_VOICES, 0                   ; u32 voices left to visit in this block
.set MX_LEFT, 4                     ; u32 frames
.set MX_OUT, 8
FN _audio_mix
    ENTER 16
    str w1, [sp, #MX_LEFT]
    str x0, [sp, #MX_OUT]
    bl sv_take
    ADR x27, sv_live
    ldr w9, [x27]
    cbnz w9, 1f
    ADR x9, limit_peak
    ldr w9, [x9]
    MOV32 w10, 0x47000000           ; 32768.0
    cmp w9, w10
    b.ne 1f
    ldr x0, [sp, #MX_OUT]
    ldr w1, [sp, #MX_LEFT]
    lsl x1, x1, #2
    bl _bzero
    mov w0, #0
    b 99f

1:  mov w28, #0                     ; bit 0: this block has sound, bit 1: some block had
Lmx_block:
    and w28, w28, #2
    ldr w22, [sp, #MX_LEFT]         ; block by block
    cbz w22, 98f
    mov w9, #BLOCK
    cmp w22, w9
    csel w22, w22, w9, lo
    ADR x21, bus
    mov x0, x21
    ubfiz x1, x22, #3, #32
    bl _bzero
    ldr w9, [x27]
    str w9, [sp, #MX_VOICES]
    ADR x19, svoices
    sub x19, x19, #SV_SIZE

Lmx_voice:                           ; the next voice
    ldr w9, [sp, #MX_VOICES]
    cbz w9, 80f
4:  add x19, x19, #SV_SIZE
    ldr x24, [x19, #AV_PCM]
    cbz x24, 4b
    sub w9, w9, #1
    str w9, [sp, #MX_VOICES]
    ldr w26, [x19, #AV_FLAGS]
    ADR x9, sv_gen
    ldar w9, [x9]
    ldr w10, [x19, #AV_GEN]
    cmp w9, w10
    cset w25, ne                    ; stopped: fades to 0 and ends

    ; What the game wrote into its control block since the last time
    ldr w9, [x19, #AV_CTL]
    cbz w9, 8f
    ADR x20, ctls
    add x20, x20, x9, lsl #5
    add x9, x20, #CT_STOP
    ldar w9, [x9]
    orr w25, w25, w9
    mov w11, #4                     ; as for the listener
5:  ldar w12, [x20]
    ldr w13, [x19, #SV_SEQ]
    cmp w12, w13
    b.eq 8f
    tbnz w12, #0, 6f
    ldp s0, s1, [x20, #CT_VOL]
    ldr s2, [x20, #CT_POS]
    ldp s3, s4, [x20, #CT_POS+4]
    dmb ishld
    ldr w13, [x20]
    cmp w12, w13
    b.eq 7f
6:  subs w11, w11, #1
    b.ne 5b
    b 8f
7:  str w12, [x19, #SV_SEQ]
    stp s0, s1, [x19, #AV_VOL]
    stp s2, s3, [x19, #AV_POS]
    str s4, [x19, #AV_POS+8]
    ldr s2, [x19, #SV_PITCH]
    fcmp s1, s2
    b.eq 8f
    str s1, [x19, #SV_PITCH]
    STEP 9, 24, 1
    str x9, [x19, #SV_TSTEP]
    ldr w10, [x19, #SV_NEW]
    cbz w10, 8f
    str x9, [x19, #SV_STEP]
8:
    ; Target gains s8, s9
    movi d8, #0
    movi d9, #0
    mov w23, #0                     ; held
    cbnz w25, 20f
    ldr w10, [x19, #AV_CAT]
    ADR x9, held
    ldar w9, [x9]
    lsr w9, w9, w10
    tbz w9, #0, 9f
    ldr w9, [x19, #SV_NEW]
    ldr x11, [x19, #SV_GL]
    cbnz w9, Lmx_voice
    cbz x11, Lmx_voice                     ; faded out: stands still
    mov w23, #1
    b 20f
9:  ADR x9, cat_gain
    ldr s10, [x9, w10, uxtw #2]
    ldr s0, [x19, #AV_VOL]
    fmul s10, s10, s0
    fcmp s10, #0.0
    b.eq 20f
    ; Stereo files play as they are, without distance or direction
    ldr w9, [x24, #PC_CH]
    cmp w9, #1
    b.ne 13f
    ldp s0, s1, [x19, #AV_POS]
    ldr s2, [x19, #AV_POS+8]
    fcvt d0, s0
    fcvt d1, s1
    fcvt d2, s2
    ADR x9, ears
    tbnz w26, #0, 11f
    ldp d3, d4, [x9, #EAR_EYE]
    ldr d5, [x9, #EAR_EYE+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
11: fmul d3, d0, d0
    fmul d4, d1, d1
    fadd d3, d3, d4
    fmul d4, d2, d2
    fadd d6, d3, d4
    fsqrt d3, d6
    fcvt s11, d3                    ; distance
    ldr s7, [x19, #AV_MAX]
    fcmp s7, #0.0
    b.mi 12f
    b.eq 20f
    fcvt d5, s7
    fmul d5, d5, d5
    and w10, w26, #AVF_RELATIVE
    fcmp d6, d5
    ccmp w10, #0, #0, ge
    b.eq 20f                        ; out of reach
    fminnm s4, s11, s7              ; 1 - distance / max
    fdiv s4, s4, s7
    fmov s5, #1.0
    fsub s4, s5, s4
    movi d5, #0
    fmaxnm s4, s4, s5
    fmul s10, s10, s4
12: tbnz w26, #0, 14f
.macro EARDOT s, field              ; s\s = d . listener's \field
    ldp d3, d4, [x9, #\field]
    ldr d5, [x9, #\field+16]
    fmul d3, d0, d3
    fmul d4, d1, d4
    fadd d3, d3, d4
    fmul d5, d2, d5
    fadd d3, d3, d5
    fcvt s\s, d3
.endm
    EARDOT 16, EAR_RIGHT
    EARDOT 17, EAR_UP
    EARDOT 18, EAR_FWD
    b 15f
14: fcvt s16, d0
    fcvt s17, d1
    fcvt s18, d2
    fneg s18, s18
15: fmov s0, s16
    fmov s1, s17
    fmov s2, s18
    fmov s3, s11
    bl _audio_pan
    fmul s8, s0, s10
    fmul s9, s1, s10
    b 20f
13: fmov s8, s10
    fmov s9, s10

    ; The gains glide from where they were to the target, 8 ms time constant. A new voice starts there.
20: ldr w9, [x19, #SV_NEW]
    cbz w9, 21f
    str wzr, [x19, #SV_NEW]
    stp s8, s9, [x19, #SV_GL]
21: ldp s0, s1, [x19, #SV_GL]
    fmov w13, s0
    fmov w14, s1
    fmov w15, s8
    fmov w16, s9
    eor w10, w13, w15
    eor w11, w14, w16
    orr w10, w10, w11
    orr w13, w13, w14
    orr w13, w13, w15
    orr w13, w13, w16
    cmp w10, #0
    cset w8, ne                     ; how to mix: 0 with these gains, 1 while they glide, 2 not at all
    cmp w13, #0
    mov w9, #2
    csel w8, w9, w8, eq
    cbnz w13, 22f
    cbnz w25, 60f                   ; stopped and silent
22: cmp w8, #2
    orr w9, w28, #3
    csel w28, w28, w9, eq
    MOV32 w13, 0x3b397f23           ; 1 - exp(-1 / (0.008 * 44100))
    MOV32 w14, 0x3bf6beee           ; 1 - exp(-1 / (0.003 * 44100)) for a voice that stops
    orr w9, w25, w23
    cmp w9, #0
    csel w13, w13, w14, eq
    fmov s5, w13
    dup v30.4s, v0.s[0]
    dup v31.4s, v1.s[0]
    zip1 v29.4s, v30.4s, v31.4s     ; left, right, left, right

    ; The voice runs in pieces up to the end of its samples, to x10. At x2 it starts over, 0 = never.
    add x9, x24, #PC_DATA
    ldp x11, x12, [x19, #SV_POS]
    ldr x1, [x19, #SV_TSTEP]
    mov x13, x21
    mov w14, w22
    ldr w4, [x24, #PC_CH]
    ldr w3, [x19, #SV_BASE]
    ldr w10, [x24, #PC_FRAMES]
    lsl x2, x10, #32
    mov x10, x2
    tbnz w26, #2, 23f
    tbnz w26, #1, 24f
    mov w5, #1
    sub x10, x10, x5, lsl #32       ; ends when there is no next frame to interpolate to
    mov x2, #0
    b 24f
23: add x5, x24, #PC_EOF            ; before PC_WROTE, so that 1 means that that is all
    ldar w6, [x5]
    add x5, x24, #PC_WROTE
    ldar w7, [x5]
27: sub w5, w7, w3                  ; frames that are there, from the start of the ring on
    subs w5, w5, #1
    csel w5, w5, wzr, gt
    lsl x5, x5, #32
    cmp x5, x2
    csel x10, x5, x2, lo
24: cbz w14, 50f
    cmp x11, x10
    b.lo 30f
    cbz x2, 60f
    cmp x11, x2
    b.lo 26f
    sub x11, x11, x2
    tbz w26, #2, 24b
    lsr x5, x2, #32
    add w3, w3, w5
    b 27b
26: orr w5, w6, w25                 ; a stream that has run dry
    cbnz w5, 60f
    ADR x5, _audio_underruns
    ldr w6, [x5]
    add w6, w6, #1
    str w6, [x5]
    b 50f

30: sub x15, x10, x11               ; frames until x10
    add x15, x15, x12
    sub x15, x15, #1
    udiv x15, x15, x12
    cmp x15, x14
    csel w15, w15, w14, lo
    cmp x12, x1
    b.eq 31f
    mov w16, #GLIDE_RUN
    cmp w15, w16
    csel w15, w15, w16, lo
31: sub w14, w14, w15
    cmp w8, #1
    b.eq 40f
    b.hi 38f
    cmp w4, #1
    b.ne 35f
    eor x16, x12, #0x100000000
    orr x16, x16, x11, lsl #32
    cbz x16, 34f

    ; Mono at steady gains, 4 frames at a time
    subs w15, w15, #4
    b.lo 33f
32:
.irp i, 0, 1, 2, 3
    lsr x16, x11, #32
    add x16, x9, x16, lsl #1
    ld1 {v2.s}[\i], [x16]           ; a sample and the next one
    mov v3.s[\i], w11
    add x11, x11, x12
.endr
    uzp1 v4.8h, v2.8h, v2.8h
    uzp2 v5.8h, v2.8h, v2.8h
    ssubl v5.4s, v5.4h, v4.4h
    sxtl v4.4s, v4.4h
    scvtf v4.4s, v4.4s
    scvtf v5.4s, v5.4s
    ucvtf v3.4s, v3.4s, #32
    fmla v4.4s, v5.4s, v3.4s
    ld2 {v6.4s, v7.4s}, [x13]
    fmla v6.4s, v4.4s, v30.4s
    fmla v7.4s, v4.4s, v31.4s
    st2 {v6.4s, v7.4s}, [x13], #32
    subs w15, w15, #4
    b.hs 32b
33: adds w15, w15, #4
    b.eq 45f
1:  lsr x16, x11, #32
    add x16, x9, x16, lsl #1
    ldrsh w17, [x16]
    ldrsh w16, [x16, #2]
    sub w16, w16, w17
    scvtf s2, w17
    scvtf s3, w16
    ucvtf s4, w11, #32
    fmadd s2, s3, s4, s2
    ldp s6, s7, [x13]
    fmadd s6, s2, s30, s6
    fmadd s7, s2, s31, s7
    stp s6, s7, [x13], #8
    add x11, x11, x12
    subs w15, w15, #1
    b.ne 1b
    b 45f

    ; The same, sample by sample as they are in the file
34: lsr x16, x11, #32
    add x16, x9, x16, lsl #1
    add x11, x11, x15, lsl #32
    subs w15, w15, #4
    b.lo 2f
1:  ldr d2, [x16], #8
    sxtl v2.4s, v2.4h
    scvtf v2.4s, v2.4s
    ld2 {v6.4s, v7.4s}, [x13]
    fmla v6.4s, v2.4s, v30.4s
    fmla v7.4s, v2.4s, v31.4s
    st2 {v6.4s, v7.4s}, [x13], #32
    subs w15, w15, #4
    b.hs 1b
2:  adds w15, w15, #4
    b.eq 45f
3:  ldrsh w17, [x16], #2
    scvtf s2, w17
    ldp s6, s7, [x13]
    fmadd s6, s2, s30, s6
    fmadd s7, s2, s31, s7
    stp s6, s7, [x13], #8
    subs w15, w15, #1
    b.ne 3b
    b 45f

35: eor x16, x12, #0x100000000      ; stereo
    orr x16, x16, x11, lsl #32
    cbz x16, 36f
1:  lsr x16, x11, #32
    add x16, x9, x16, lsl #2
    ldr d2, [x16]                   ; left, right, next left, next right
    sxtl v2.4s, v2.4h
    scvtf v2.4s, v2.4s
    ext v3.16b, v2.16b, v2.16b, #8
    fsub v3.2s, v3.2s, v2.2s
    ucvtf s4, w11, #32
    fmla v2.2s, v3.2s, v4.s[0]
    ldr d6, [x13]
    fmla v6.2s, v2.2s, v29.2s
    str d6, [x13], #8
    add x11, x11, x12
    subs w15, w15, #1
    b.ne 1b
    b 45f
36: lsr x16, x11, #32
    add x16, x9, x16, lsl #2
    add x11, x11, x15, lsl #32
    subs w15, w15, #4
    b.lo 2f
1:  ldr q2, [x16], #16
    sxtl v3.4s, v2.4h
    sxtl2 v4.4s, v2.8h
    scvtf v3.4s, v3.4s
    scvtf v4.4s, v4.4s
    ldp q6, q7, [x13]
    fmla v6.4s, v3.4s, v29.4s
    fmla v7.4s, v4.4s, v29.4s
    stp q6, q7, [x13], #32
    subs w15, w15, #4
    b.hs 1b
2:  adds w15, w15, #4
    b.eq 45f
3:  ldr s2, [x16], #4
    sxtl v2.4s, v2.4h
    scvtf v2.2s, v2.2s
    ldr d6, [x13]
    fmla v6.2s, v2.2s, v29.2s
    str d6, [x13], #8
    subs w15, w15, #1
    b.ne 3b
    b 45f

38: madd x11, x12, x15, x11         ; silent: only the position moves
    b 45f

.macro GLIDE
    fsub s16, s8, s0
    fmul s16, s16, s5
    fadd s0, s0, s16
    fsub s16, s9, s1
    fmul s16, s16, s5
    fadd s1, s1, s16
.endm
40: cmp w4, #1
    b.ne 42f
41: GLIDE                           ; mono
    lsr x16, x11, #32
    add x16, x9, x16, lsl #1
    ldrsh w17, [x16]
    ldrsh w16, [x16, #2]
    sub w16, w16, w17
    scvtf s2, w17
    scvtf s3, w16
    ucvtf s4, w11, #32
    fmadd s2, s3, s4, s2
    ldp s6, s7, [x13]
    fmadd s6, s2, s0, s6
    fmadd s7, s2, s1, s7
    stp s6, s7, [x13], #8
    add x11, x11, x12
    subs w15, w15, #1
    b.ne 41b
    b 45f
42: GLIDE                           ; stereo
    lsr x16, x11, #32
    add x16, x9, x16, lsl #2
    ldr d2, [x16]
    sxtl v2.4s, v2.4h
    scvtf v2.4s, v2.4s
    ext v3.16b, v2.16b, v2.16b, #8
    fsub v3.2s, v3.2s, v2.2s
    ucvtf s4, w11, #32
    fmla v2.2s, v3.2s, v4.s[0]
    mov v4.s[0], v0.s[0]
    mov v4.s[1], v1.s[0]
    ldr d6, [x13]
    fmla v6.2s, v2.2s, v4.2s
    str d6, [x13], #8
    add x11, x11, x12
    subs w15, w15, #1
    b.ne 42b

    ; A new pitch is reached with a time constant of 25 ms, in steps of 64 frames
45: subs x16, x1, x12
    b.eq 24b
    mov w17, #3696                  ; (1 - exp(-64 / (0.025 * 44100))) * 65536
    mul x17, x16, x17
    add x12, x12, x17, asr #16
    cmp x16, #0
    cneg x16, x16, mi
    cmp x16, #0x10, lsl #12         ; closer than 2^-16
    csel x12, x1, x12, lo
    b 24b

50: stp x11, x12, [x19, #SV_POS]
    str w3, [x19, #SV_BASE]
    tbz w26, #2, 52f
    lsr x5, x11, #32
    add w5, w5, w3
    add x6, x24, #PC_READ
    stlr w5, [x6]                   ; the loader may write over what came before
52: ; Within 1e-5 of the target counts as there
    MOV32 w13, 0x3727c5ac
    fmov s4, w13
    fabd s2, s0, s8
    fabd s3, s1, s9
    fcmp s2, s4
    fccmp s3, s4, #0, mi
    b.pl 51f
    fmov s0, s8
    fmov s1, s9
51: stp s0, s1, [x19, #SV_GL]
    cbz w25, Lmx_voice
    fmov w13, s0
    fmov w14, s1
    orr w13, w13, w14
    cbnz w13, Lmx_voice
    ; Over. After the count goes up its samples may be gone.
60: str xzr, [x19, #AV_PCM]
    add x9, x24, #PC_DONE
    ldr w10, [x9]
    add w10, w10, #1
    stlr w10, [x9]
    ldr w9, [x19, #AV_CTL]
    cbz w9, 61f
    ADR x10, ctls
    add x10, x10, x9, lsl #5
    add x10, x10, #CT_DONE
    mov w9, #1
    stlr w9, [x10]
61: ADR x9, sv_ended
    ubfx x10, x26, #2, #1
    add x9, x9, x10, lsl #3
    ldr x10, [x9]
    add x10, x10, #1
    stlr x10, [x9]
    ldr w9, [x27]
    sub w9, w9, #1
    str w9, [x27]
    b Lmx_voice

    ; Limiter over the block: turns the volume down at once where it would clip and back up over 200 ms. Full
    ; scale is 32768.
80: tbnz w28, #0, 88f
    ADR x9, limit_peak
    ldr w9, [x9]
    MOV32 w10, 0x47000000
    cmp w9, w10
    b.ne 88f
    ldr x0, [sp, #MX_OUT]           ; silent
    ubfiz x1, x22, #2, #32
    add x9, x0, x1
    str x9, [sp, #MX_OUT]
    ldr w9, [sp, #MX_LEFT]
    sub w9, w9, w22
    str w9, [sp, #MX_LEFT]
    bl _bzero
    b Lmx_block
88: MOV32 w9, 0x47000000
    fmov s7, w9                     ; full scale
    dup v0.4s, w9                   ; peak
    mov x9, x21
    add w10, w22, #1
    lsr w10, w10, #1
    tbz w22, #0, 81f
    str xzr, [x21, w22, uxtw #3]    ; an odd count is padded; an odd count is below BLOCK
81: ldr q1, [x9], #16
    fabs v1.4s, v1.4s
    fmaxnm v0.4s, v0.4s, v1.4s
    subs w10, w10, #1
    b.ne 81b
    fmaxnmv s0, v0.4s
    ADR x11, limit_peak
    ldr s1, [x11]
    fmaxnm s1, s1, s0
    fcmp s1, s7
    b.ls 83f
    MOV32 w9, 0x3f7ff892            ; exp(-1 / (0.2 * 44100))
    fmov s2, w9
    mov x9, x21
    mov w10, w22
82: fdiv s3, s7, s1
    ldr d4, [x9]
    fmul v4.2s, v4.2s, v3.s[0]
    str d4, [x9], #8
    fmul s1, s1, s2
    fmaxnm s1, s1, s0
    subs w10, w10, #1
    b.ne 82b
83: str s1, [x11]

    ; Round and clamp to i16
    ldr x9, [sp, #MX_OUT]
    ldr w10, [sp, #MX_LEFT]
    sub w10, w10, w22
    str w10, [sp, #MX_LEFT]
    subs w22, w22, #4
    b.lo 85f
84: ldp q0, q1, [x21], #32
    fcvtns v0.4s, v0.4s
    fcvtns v1.4s, v1.4s
    sqxtn v0.4h, v0.4s
    sqxtn2 v0.8h, v1.4s
    str q0, [x9], #16
    subs w22, w22, #4
    b.hs 84b
85: adds w22, w22, #4
    b.eq 87f
86: ldr d0, [x21], #8
    fcvtns v0.2s, v0.2s
    sqxtn v0.4h, v0.4s
    str s0, [x9], #4
    subs w22, w22, #1
    b.ne 86b
87: str x9, [sp, #MX_OUT]
    b Lmx_block
98: ubfx w0, w28, #1, #1
99: LEAVE

; _audio_pan(s0 right, s1 up, s2 forward, s3 length of that) -> s0 left gain, s1 right gain. OpenAL Soft's
; stereo gains for a mono source (stereo_gains_with_length): front angles are stretched by 1.5, so 60
; degrees to a side is all the way there. In front 0.596 each, behind 0.404.
FN _audio_pan
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp d8, d9, [sp, #16]
    str d10, [sp, #32]
    mov w9, #0x34000000             ; f32 epsilon
    fmov s4, w9
    fcmp s3, s4
    b.gt 1f
    movi d0, #0                     ; at the ear: as if in front
    movi d1, #0
    fmov s2, #1.0
    fmov s3, #1.0
1:  fdiv s1, s1, s3
    fmov s4, #1.0
    fmov s5, #-1.0
    fminnm s1, s1, s4
    fmaxnm s1, s1, s5
    fmul s1, s1, s1
    fsub s1, s4, s1
    movi d5, #0
    fmaxnm s1, s1, s5
    fsqrt s8, s1                    ; cosine of the elevation
    fmov s1, s2
    bl _atan2f
    MOV32 w9, 0x3fc90fdb            ; pi / 2
    fmov s2, w9
    fabs s1, s0
    fcmp s1, s2
    b.pl 2f
    fmov s3, #1.5
    fmul s1, s1, s3
    fminnm s1, s1, s2
    fcmp s0, #0.0
    fneg s3, s1
    fcsel s0, s3, s1, mi
2:  fmov s9, s0
    bl _sinf
    fmul s10, s0, s8                ; to the side
    fmov s0, s9
    bl _cosf
    fmul s0, s0, s8
    MOV32 w9, 0x3dc3e9cf            ; 0.0956608
    fmov s1, w9
    fmul s2, s0, s1                 ; to the front
    fmov s3, #0.5
    fmul s4, s10, s3
    fsub s0, s3, s4
    fadd s0, s0, s2
    fadd s1, s3, s4
    fadd s1, s1, s2
    ldp d8, d9, [sp, #16]
    ldr d10, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; render(refCon, u32 *flags, time, bus, w4 frames, AudioBufferList *x5): the AURenderCallback
.p2align 2
render:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    ldr x0, [x5, #16]               ; mBuffers[0].mData
    ldr w1, [x5, #12]               ; mDataByteSize
    lsr w1, w1, #2
    cmp w1, w4
    csel w1, w1, w4, lo
    cbz x0, 1f
    bl _audio_mix
    cbnz w0, 1f
    ldr x9, [sp, #16]
    cbz x9, 1f
    ldr w10, [x9]
    orr w10, w10, #16               ; kAudioUnitRenderAction_OutputIsSilence: the system may skip its part
    str w10, [x9]
1:  mov w0, #0
    ldp x29, x30, [sp], #32
    ret

; ---- Setup ----

; _audio_init(w0 enabled): starts the default output device. With 0, or without a working device, every other
; call does nothing. Main thread.
FN _audio_init
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    ADR x19, enabled
    str wzr, [x19]
    cbz w0, 9f
    ADR x9, _audio_unit
    ldr x9, [x9]
    cbnz x9, 1f                     ; the device already runs
    MOV32 w0, 0x64656620            ; 'def ', the default output device
    bl _audio_open
    cbnz w0, 9f
    ADR x9, _audio_unit
    ldr x0, [x9]
    bl _AudioOutputUnitStart
    cbz w0, 1f
    bl close_unit
    b 9f
1:  mov w9, #1
    str w9, [x19]
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _audio_init_offline(): the mixer without a device, for tests
FN _audio_init_offline
    ADR x9, enabled
    mov w10, #1
    str w10, [x9]
    ret

; _audio_open(w0 output unit subtype) -> 0 and _audio_unit ready to start, or an error
FN _audio_open
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    str x19, [sp, #16]
    ADR x19, _audio_unit
    ; AudioComponentDescription: type 'auou', subtype, maker 'appl', no flags
    MOV32 w9, 0x61756f75
    stp w9, w0, [sp, #32]
    MOV32 w9, 0x6170706c
    stp w9, wzr, [sp, #40]
    str wzr, [sp, #48]
    mov x0, #0
    add x1, sp, #32
    bl _AudioComponentFindNext
    cbz x0, 8f
    mov x1, x19
    bl _AudioComponentInstanceNew
    cbnz w0, 8f
    ldr x0, [x19]
    mov w1, #8                      ; StreamFormat of the input scope
    mov w2, #1
    mov w3, #0
    ADR x4, stream_format
    mov w5, #40
    bl _AudioUnitSetProperty
    cbnz w0, 7f
    ADR x9, render                  ; AURenderCallbackStruct
    stp x9, xzr, [sp, #32]
    ldr x0, [x19]
    mov w1, #23                     ; SetRenderCallback
    mov w2, #1
    mov w3, #0
    add x4, sp, #32
    mov w5, #16
    bl _AudioUnitSetProperty
    cbnz w0, 7f
    ldr x0, [x19]
    bl _AudioUnitInitialize
    cbz w0, 9f
7:  bl close_unit
8:  str xzr, [x19]
    mov w0, #-1
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #64
    ret

.p2align 2
close_unit:
    ADR x9, _audio_unit
    ldr x0, [x9]
    str xzr, [x9]
    b _AudioComponentInstanceDispose
