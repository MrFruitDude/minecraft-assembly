; Tests for soundev.s and for the voices in the world of audio.s. Everything is mixed offline: no output
; device is opened and nothing is played. Run: tools/t.sh soundev audio jobs sounds pack rng json
; What goes on from tick to tick (loops, streams, music, ambience, rain, songs) is checked by test/sound_run.py, which
; this runs at the end.
; Expected values come from test/soundev_ref.py, which reads the same sounds.json with its own code and
; Horizon's tables. The sounds are the player's own (MCASM_MINECRAFT_DIR, else the default folder). They are
; ASFLAGS="-Wa,-defsym,ALLFILES=1" decodes every file that is not streamed instead of the rest (about 5,000).
; read in place. What is written below build/t_soundev are names, hashes and numbers.
.include "test.inc"
.include "parity.inc"
.include "sound.inc"
.include "test/stub_level.s"

.set PATHS, 2048
.set ROOM, 65536                    ; frames
; Of soundev.s
.set FL_STATE, 24
.set FL_PCM, 32
.set FS_READY, 2
.set FS_FAILED, 3
.set SS_STARTED, 0
.set SS_LATE, 4
.set SS_STREAM, 8
.set SS_FULL, 12
.set SS_LOADED, 16
.set SS_FAILED, 20
.set SS_EVICTED, 24
.set SS_REFUSED, 28
.set SS_FILES, 32
.set SS_FAR, 36
.set SS_BYTES, 40
.set SL_COUNT, 12
.set SL_VOL, 16
.set SL_POS, 24
; Records of the reference
.set RE_EVENT, 108                  ; char name[96], entries, total, category
.set RE_ENTRY, 48                   ; is event, SHA-1, size, volume, pitch, weight, distance, flags
.set RE_PICK, 40                    ; found, SHA-1, volume, pitch, distance, stream
.set RE_LEVEL, 160
.set RE_PAN, 72

.zerofill __DATA,__bss,dir,PATHS,3
.zerofill __DATA,__bss,path,PATHS,3
.zerofill __DATA,__bss,cmd,2*PATHS,3
.zerofill __DATA,__bss,out,ROOM*4+64,4
.zerofill __DATA,__bss,given_dir,8,3        ; what _assets_dir says
.zerofill __DATA,__bss,stop,8,3
.zerofill __DATA,__bss,seen,64,3            ; arguments the particle hook got
.zerofill __DATA,__bss,tk,TK_SIZE,3
.zerofill __DATA,__bss,failed,4,2           ; SS_FAILED after the made-up sounds
.zerofill __DATA,__bss,raw,0x1000,4
.zerofill __DATA,__bss,flat,8,3             ; PCM of 10000s, 44100 Hz, mono
.zerofill __DATA,__bss,both,8,3             ; the same in stereo: 5000 and -3000
.text

FN _assets_dir
    ADR x9, given_dir
    ldr x0, [x9]
    ret

; ---- Helpers ----

; stat \r = counter \f
.macro STAT r, f
    ADR x17, _se_stats
    ldr w\r, [x17, #\f]
.endm
.macro F32 r, bits
    MOV32 w16, \bits
    fmov s\r, w16
.endm

; particles(...): the hook
.p2align 2
particles:
    ADR x9, seen
    stp x0, x1, [x9]
    stp w2, w3, [x9, #16]
    stp w4, w5, [x9, #24]
    ldr w10, [x9, #32]
    add w10, w10, #1
    str w10, [x9, #32]
    ret

; mix(w0 frames) into `out`
.p2align 2
mix:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, w0
    ADR x0, out
    CKCALL _audio_mix
    ldp x29, x30, [sp], #16
    ret

; hush(): ends all voices
.p2align 2
hush:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    CKCALL _se_stop_all
    mov w0, #8192
    bl mix
    CKCALL _audio_voices_used
    cmp x0, #0
    cset x0, eq
    CHECK "no voice after a stop", #0
    ldp x29, x30, [sp], #16
    ret

; settle(): waits until the loader has nothing left to do, 10 s at most
.p2align 2
settle:
    ENTER
    mov w19, #10000
1:  ADR x0, eye
    movi d0, #0
    movi d1, #0
    CKCALL _se_listener
    bl _se_busy
    cbz w0, 2f
    mov w0, #1000
    bl _usleep
    subs w19, w19, #1
    b.ne 1b
2:  cmp w19, #0
    cset x0, ne
    CHECK "the loader answers", #0
    LEAVE
.section __TEXT,__const
.p2align 3
eye: .double 0, 0, 0
eye2: .double 10.5, 65.62, -3.25    ; as in soundev_ref.py
far: .double 5000, 0, 5000
.text

; make_pcm(w0 frames, w1 channels, w2 left, w3 right) -> PCM*
.p2align 2
make_pcm:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mul w9, w0, w1
    lsl w23, w9, #1
    add w0, w23, #PC_DATA
    bl _rt_alloc
    stp w19, w20, [x0, #PC_FRAMES]
    MOV32 w9, 44100
    add w10, w23, #PC_DATA
    stp w9, w10, [x0, #PC_RATE]
    add x9, x0, #PC_DATA
1:  strh w21, [x9], #2
    cmp w20, #2
    b.ne 2f
    strh w22, [x9], #2
2:  subs w19, w19, #1
    b.ne 1b
    LEAVE

; voice(x0 PCM, d0-d2 position, s3 max distance, w1 flags) -> as _audio_voice. Volume 1, pitch 1, blocks.
.p2align 2
voice:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    str x0, [sp, #16]
    fmov s4, #1.0
    stp s4, s4, [sp, #16+AV_VOL]
    fcvt s0, d0
    fcvt s1, d1
    fcvt s2, d2
    str s3, [sp, #16+AV_MAX]
    stp s0, s1, [sp, #16+AV_POS]
    str s2, [sp, #16+AV_POS+8]
    mov w9, #CAT_BLOCKS
    stp w9, w1, [sp, #16+AV_CAT]
    str wzr, [sp, #16+AV_CTL]
    add x0, sp, #16
    CKCALL _audio_voice
    ldp x29, x30, [sp], #64
    ret

; near(w0 a, w1 b, w2 most) -> 1 if they differ by at most w2
.p2align 2
near:
    subs w0, w0, w1
    cneg w0, w0, mi
    cmp w0, w2
    cset x0, ls
    ret

; check_table(x0 file from soundev_ref.py) -> x0 behind the events. The install must be loaded.
.p2align 2
check_table:
    ENTER 64
    ldr w20, [x0]                   ; events
    add x19, x0, #16
    mov w21, #0                     ; number, the seed of its picks
    mov w28, #0                     ; mistakes
1:  mov x0, x19
    CKCALL _snd_find
    mov w22, w0
    ldp w23, w24, [x19, #96]        ; entries, total
    tbnz w0, #31, 8f                ; only in the made-up file
    mov x1, sp
    CKCALL _se_event
    ldp w9, w10, [sp, #4]
    ldr w11, [sp, #12]
    ldr w12, [x19, #104]
    cmp w0, #1
    ccmp w9, w23, #0, eq
    ccmp w10, w24, #0, eq
    ccmp w11, w12, #0, eq
    cset x0, eq
    CHECK "entries, weight and category", x21
    ldr w25, [sp]                   ; first entry
    add x26, x19, #RE_EVENT
    mov w27, w23
2:  cbz w27, 4f
    mov w0, w25
    mov x1, sp
    CKCALL _se_entry
    ldp w9, w10, [sp, #4]           ; flags, weight
    ldr w11, [sp, #12]
    ldr x12, [sp, #16]
    ldr x13, [x26, #28]             ; volume and pitch
    ldp w14, w15, [x26, #36]
    ldr w16, [x26, #44]
    cmp w9, w16
    ccmp w10, w14, #0, eq
    ccmp w11, w15, #0, eq
    ccmp x12, x13, #0, eq
    cinc w28, w28, ne
    ldr w9, [x26, #24]
    cbz w9, 3f                      ; a reference or no such file: weighs what the reference says
    cbz x0, 31f
    add x1, x26, #4
    mov x2, #24
    bl _memcmp
    cbz w0, 3f
31: add w28, w28, #1
3:  add x26, x26, #RE_ENTRY
    add w25, w25, #1
    sub w27, w27, #1
    b 2b
    ; The choices
4:  mov x0, x21
    CKCALL _se_seed
    mov w27, #4
5:  mov w0, w22
    mov x1, sp
    CKCALL _se_pick
    ldr w9, [x26]
    cmp w0, w9
    cinc w28, w28, ne
    b.ne 6f
    cbz w0, 6f
    ldr x9, [sp, #8]
    ldr x10, [x26, #24]
    ldr w11, [sp, #16]
    ldr w12, [x26, #32]
    ldr w13, [sp, #4]
    ubfx w13, w13, #1, #1
    ldr w14, [x26, #36]
    cmp x9, x10
    ccmp w11, w12, #0, eq
    ccmp w13, w14, #0, eq
    cinc w28, w28, ne
    ldr w0, [sp]
    CKCALL _se_file
    add x1, x26, #4
    mov x2, #20
    bl _memcmp
    cmp w0, #0
    cinc w28, w28, ne
6:  add x26, x26, #RE_PICK
    subs w27, w27, #1
    b.ne 5b
    mov x19, x26
    b 9f
8:  mov w9, #RE_ENTRY
    umull x9, w9, w23
    add x9, x9, #RE_EVENT+4*RE_PICK
    add x19, x19, x9
9:  add w21, w21, #1
    cmp w21, w20
    b.lo 1b
    cmp w28, #0
    cset x0, eq
    CHECK "entries and choices", x28
    mov x0, x19
    LEAVE

; consumer(unused): mixes without pause until `stop`, like the device thread
.p2align 2
consumer:
    ENTER 2048
1:  mov x0, sp
    mov w1, #512
    bl _audio_mix
    mov w0, #200
    bl _usleep
    ADR x9, stop
    ldar x9, [x9]
    cbz x9, 1b
    mov x0, #0
    LEAVE

.section __TEXT,__const
.p2align 2
odd: .long 0, 1, 127, 128, 0x7fffffff, 0xffffffff
.text
; quiet_all(): every function without sound or data: nothing happens
.p2align 2
quiet_all:
    ENTER
    mov w0, #5
    mov w1, #CAT_AUTO
    movi d0, #0
    movi d1, #0
    movi d2, #0
    fmov s3, #1.0
    fmov s4, #1.0
    CKCALL _se_play
    mov w19, w0
    mov w0, #5
    fmov s0, #1.0
    fmov s1, #1.0
    CKCALL _se_play_ui
    orr w19, w19, w0
    mov w0, #1
    mov w1, #0
    movi d0, #0
    movi d1, #0
    movi d2, #0
    CKCALL _se_block
    orr w19, w19, w0
    mov x0, #0
    mov w1, #5
    fmov s3, #1.0
    fmov s4, #1.0
    CKCALL _se_lvl_sound
    ADR x0, eye
    movi d0, #0
    movi d1, #0
    CKCALL _se_listener
    mov w0, #5
    CKCALL _se_warm
    mov w0, #5
    mov w1, #CAT_AUTO
    mov w2, #SEF_LOOP
    movi d0, #0
    movi d1, #0
    movi d2, #0
    fmov s3, #1.0
    fmov s4, #1.0
    CKCALL _se_start
    orr w19, w19, w0
    mov w20, #0                     ; handles that are none
5:  ADR x9, odd
    ldr w0, [x9, w20, uxtw #2]
    CKCALL _se_playing
    orr w19, w19, w0
    ADR x9, odd
    ldr w0, [x9, w20, uxtw #2]
    fmov s0, #1.0
    fmov s1, #1.0
    CKCALL _se_set
    ADR x9, odd
    ldr w0, [x9, w20, uxtw #2]
    CKCALL _se_move
    ADR x9, odd
    ldr w0, [x9, w20, uxtw #2]
    mov w1, #4
    movi d0, #0
    CKCALL _se_fade
    ADR x9, odd
    ldr w0, [x9, w20, uxtw #2]
    CKCALL _se_stop
    add w20, w20, #1
    cmp w20, #6
    b.lo 5b
    mov w20, #0                     ; kinds of entities, also some that there are not
6:  mov w0, w20
    mov w1, #7
    mov w2, #0
    movi d0, #0
    movi d1, #0
    movi d2, #0
    fmov s3, #0.5
    CKCALL _se_ent
    add w20, w20, #1
    cmp w20, #9
    b.lo 6b
    mov w20, #0                     ; every flag
7:  ADR x0, tk
    mov w9, #1
    lsl w9, w9, w20
    orr w9, w9, #TKF_WORLD
    str w9, [x0, #TK_FLAGS]
    mov w9, #-1
    str w9, [x0, #TK_BIOME]
    CKCALL _se_tick
    add w20, w20, #1
    cmp w20, #9
    b.lo 7b
    ADR x0, tk                      ; as the random numbers: any will do
    mov w1, #0
    mov w2, #0
    mov w3, #0
    mov w4, #0
    mov w5, #0
    CKCALL _se_rain
    CKCALL _se_stop_all
    CKCALL _se_shutdown
    cmp w19, #0
    cset x0, eq
    CHECK "silent and safe", #0
    ADR x9, seen
    str wzr, [x9, #32]
    mov x0, #77
    mov w1, #2001
    mov w2, #1
    mov w3, #2
    mov w4, #3
    mov w5, #4
    CKCALL _se_lvl_event
    ADR x9, seen
    ldr w10, [x9, #32]
    ldp x11, x12, [x9]
    ldp x13, x14, [x9, #16]
    MOV64 x15, 0x0000000200000001
    MOV64 x16, 0x0000000400000003
    cmp w10, #1
    mov x17, #77
    ccmp x11, x17, #0, eq
    mov x17, #2001
    ccmp x12, x17, #0, eq
    ccmp x13, x15, #0, eq
    ccmp x14, x16, #0, eq
    cset x0, eq
    CHECK "particles without sound", #0
    LEAVE

FN _main
    ENTER 256
    CSTR x0, "mkdir -p build/t_soundev && rm -rf build/t_soundev/fake"
    bl _system
    ADR x9, _se_particles_fn
    ADR x10, particles
    str x10, [x9]

    ; ---- No sound, no pack, no install ----
    mov w0, #0
    CKCALL _audio_init
    ADR x9, given_dir
    CSTR x10, "build/t_soundev/fake/good"
    str x10, [x9]
    CKCALL _se_init
    cmp w0, #0
    cset x0, eq
    CHECK "sound is off", #0
    bl quiet_all
    CKCALL _audio_init_offline
    CKCALL _se_init
    cmp w0, #0
    cset x0, eq
    CHECK "no pack", #0
    bl quiet_all
    CSTR x0, "build/pack/26.4.1.pack"
    CKCALL _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP: no build/pack/26.4.1.pack\n"
    bl _printf
    b 99f
1:  ADR x9, given_dir
    str xzr, [x9]
    CKCALL _se_init
    mov w19, w0
    CSTR x0, "build/t_soundev/nowhere"
    CKCALL _se_init_dir
    orr w19, w19, w0
    CSTR x0, ""
    CKCALL _se_init_dir
    orr w0, w19, w0
    cmp w0, #0
    cset x0, eq
    CHECK "no install", #0
    bl quiet_all

    ; ---- Made-up sounds.json: what counts, and what makes all of it void ----
    CSTR x0, "python3 -I test/soundev_ref.py fakes build/t_soundev/fake > build/t_soundev/bad.txt && python3 -I test/soundev_ref.py ref build/t_soundev/fake/good build/t_soundev/good.bin"
    bl _system
    cmp w0, #0
    cset x0, eq
    CHECK "soundev_ref.py", #0
    mov w19, #0
1:  str x19, [sp]
    ADR x0, path
    mov x1, #PATHS
    CSTR x2, "build/t_soundev/fake/bad%d"
    bl _snprintf
    ADR x0, path
    CKCALL _se_init_dir
    cmp w0, #0
    cset x0, eq
    CHECK "malformed sounds.json", x19
    add w19, w19, #1
    cmp w19, #15
    b.lo 1b
    CSTR x0, "build/t_soundev/fake/good"
    CKCALL _se_init_dir
    cmp w0, #5
    cset x0, eq
    CHECK "events of the made-up install", x0
    CSTR x0, "build/t_soundev/good.bin"
    add x1, sp, #8
    bl _rt_read_file
    bl check_table
    ; Their files are not there: tried once, then given up
    CSTR x0, "minecraft:block.stone.step"
    bl _snd_find
    mov w19, w0
    mov w20, #40                    ; both of its files get chosen
2:  mov w0, w19
    mov w1, #CAT_AUTO
    movi d0, #0
    movi d1, #0
    movi d2, #0
    fmov s3, #1.0
    fmov s4, #1.0
    CKCALL _se_play
    mov w21, w0
    bl settle
    subs w20, w20, #1
    b.ne 2b
    STAT 9, SS_FAILED
    STAT 10, SS_STARTED
    sub w9, w9, #1
    cmp w9, #3
    ccmp w10, #0, #0, lo
    ccmp w21, #0, #0, eq
    cset x0, eq
    CHECK "missing files", x9
    CKCALL _se_shutdown
    ; The same with every start at once: one of them is still being preloaded when it is wanted as a stream
    mov w22, #0
3:  CSTR x0, "build/t_soundev/fake/good"
    bl _se_init_dir
    STAT 23, SS_FAILED
    mov x0, x22
    bl _se_seed
    mov w20, #40
4:  mov w0, w19
    mov w1, #CAT_AUTO
    movi d0, #0
    movi d1, #0
    movi d2, #0
    fmov s3, #1.0
    fmov s4, #1.0
    bl _se_play
    bl settle
    subs w20, w20, #1
    b.ne 4b
    STAT 9, SS_FAILED
    sub w9, w9, w23
    sub w9, w9, #1
    cmp w9, #3
    cset x0, lo
    CHECK "a missing file counts once", x22
    bl _se_shutdown
    add w22, w22, #1
    cmp w22, #40
    b.lo 3b

    ; ---- The mixer: made-up samples ----
    mov w0, #44100
    mov w1, #1
    mov w2, #10000
    bl make_pcm
    ADR x9, flat
    str x0, [x9]
    mov w0, #44100
    mov w1, #2
    mov w2, #5000
    mov w3, #-3000
    bl make_pcm
    ADR x9, both
    str x0, [x9]

    ; Where a voice is heard
    CSTR x0, "build/t_soundev/good.bin"
    add x1, sp, #8
    bl _rt_read_file
    ldr w20, [x0, #8]
    ldr x9, [sp, #8]
    add x19, x0, x9
    mov w9, #RE_PAN
    umsubl x19, w20, w9, x19
    mov w21, #0
1:  add x0, x19, #24
    ldp s0, s1, [x19, #48]
    CKCALL _audio_listener
    ADR x9, flat
    ldr x0, [x9]
    ldp d0, d1, [x19]
    ldr d2, [x19, #16]
    ldr s3, [x19, #56]
    mov w1, #0
    bl voice
    mov w0, #600
    bl mix
    ADR x9, out
    ldrsh w22, [x9]
    ldrsh w23, [x9, #2]
    ldrsh w24, [x9, #599*4]
    ldrsh w25, [x9, #599*4+2]
    ldp s0, s1, [x19, #60]
    mov w9, #10000
    scvtf s2, w9
    fmul s0, s0, s2
    fmul s1, s1, s2
    fcvtns w26, s0
    fcvtns w27, s1
    mov w0, w22
    mov w1, w26
    mov w2, #1
    bl near
    mov w28, w0
    mov w0, w23
    mov w1, w27
    bl near
    and w28, w28, w0
    cmp w28, #1
    cset x0, eq
    CHECK "panning", x21
    cmp w22, w24
    ccmp w23, w25, #0, eq
    cset x0, eq
    CHECK "a voice at rest keeps its gains", x21
    bl hush
    add x19, x19, #RE_PAN
    add w21, w21, #1
    cmp w21, w20
    b.lo 1b
    ADR x9, flat
    ldr x9, [x9]
    ldp w10, w11, [x9]
    cmp w10, w11
    ccmp w10, w20, #0, eq
    cset x0, eq
    CHECK "the samples are given back", x10

    ; Stereo files: as they are, wherever they come from
    ADR x0, eye
    movi d0, #0
    movi d1, #0
    CKCALL _audio_listener
    ADR x9, both
    ldr x0, [x9]
    MOV32 w9, 90000
    scvtf d0, w9
    movi d1, #0
    movi d2, #0
    fmov s3, #16.0
    mov w1, #0
    bl voice
    mov w0, #100
    bl mix
    ADR x9, out
    ldrsh w10, [x9, #396]
    ldrsh w11, [x9, #398]
    mov w12, #5000
    mov w13, #-3000
    cmp w10, w12
    ccmp w11, w13, #0, eq
    cset x0, eq
    CHECK "stereo is direct", #0
    bl hush

    ; At the listener's, in no direction; a category turned down
    ADR x9, flat
    ldr x0, [x9]
    movi d0, #0
    movi d1, #0
    movi d2, #0
    fmov s3, #-1.0
    mov w1, #AVF_RELATIVE
    bl voice
    mov w0, #10
    bl mix
    ADR x9, out
    ldrsh w0, [x9, #36]
    mov w1, #5957
    mov w2, #1
    bl near
    CHECK "relative", #0
    mov w0, #CAT_BLOCKS
    fmov s0, #0.5
    CKCALL _se_volume
    mov w0, #353                    ; 8 ms: 1/e of the way is left
    bl mix
    ADR x9, out
    ldrsh w0, [x9, #352*4]
    mov w1, #2978+1096
    mov w2, #8
    bl near
    CHECK "gains glide", #0
    mov w0, #8192
    bl mix
    ADR x9, out
    mov w10, #8000*4
    ldrsh w0, [x9, w10, uxtw]
    mov w1, #2978
    mov w2, #1
    bl near
    CHECK "category volume", #0
    mov w0, #CAT_MASTER
    fmov s0, #0.5
    CKCALL _se_volume
    mov w0, #8192
    bl mix
    ADR x9, out
    mov w10, #8000*4
    ldrsh w0, [x9, w10, uxtw]
    mov w1, #1489
    mov w2, #1
    bl near
    CHECK "master counts for all", #0
.irp c, CAT_MASTER, CAT_BLOCKS
    mov w0, #\c
    fmov s0, #7.0                   ; counts as 1
    CKCALL _se_volume
.endr
    mov w0, #8192
    bl mix
    ADR x9, out
    mov w10, #8000*4
    ldrsh w0, [x9, w10, uxtw]
    mov w1, #5957
    mov w2, #1
    bl near
    CHECK "and back up", #0
    bl hush

    ; 247 voices, no more, and they do not clip
    mov w19, #0
    mov w20, #0
1:  ADR x9, flat
    ldr x0, [x9]
    movi d0, #0
    movi d1, #0
    fmov d2, #1.0
    fmov s3, #-1.0
    mov w1, #0
    bl voice
    add w20, w20, w0
    add w19, w19, #1
    mov w9, #300
    cmp w19, w9
    b.lo 1b
    CKCALL _audio_voices_used
    mov w9, #STATIC_VOICES
    cmp w20, w9
    ccmp w0, w9, #0, eq
    cset x0, eq
    CHECK "247 voices", x20
    mov w0, #8192
    bl mix
    ADR x9, out
    mov w10, #8192*2
    mov w11, #32767
    mov w12, #0
2:  ldrsh w13, [x9], #2
    cmp w13, w11
    csel w11, w13, w11, lt
    cmp w13, w12
    csel w12, w13, w12, gt
    subs w10, w10, #1
    b.ne 2b
    mov w13, #32700
    cmp w11, w13
    cset x0, gt
    CHECK "limited, not clipped or wrapped", x11
    bl hush
    ADR x9, flat                    ; the limiter lets go within a second
    ldr x0, [x9]
    fmov d0, #1.0
    movi d1, #0
    movi d2, #0
    fmov s3, #-1.0
    mov w1, #0
    bl voice
    mov w0, #1
    bl mix
    ADR x9, out
    ldrsh w19, [x9]
    MOV32 w0, 40000
    bl mix
    ADR x9, out
    MOV32 w10, 39999*4
    ldrsh w20, [x9, w10, uxtw]
    mov w9, #10000
    cmp w19, w9
    ccmp w20, w9, #0, lt
    cset x0, eq
    CHECK "the limiter lets go", x20
    MOV32 w0, 5000                  ; and the sound is at its end
    bl mix
    CKCALL _audio_voices_used
    cmp x0, #0
    cset x0, eq
    CHECK "a voice ends with its samples", x0

    ; ---- The real install ----
    CSTR x0, "MCASM_MINECRAFT_DIR"
    bl _getenv
    CSTR x2, "%s"
    cbnz x0, 1f
    CSTR x0, "HOME"
    bl _getenv
    CSTR x2, "%s/Library/Application Support/minecraft"
1:  str x0, [sp]
    ADR x0, dir
    mov x1, #PATHS
    bl _snprintf
    ADR x9, dir
    str x9, [sp]
    ADR x0, path
    mov x1, #PATHS
    CSTR x2, "%s/assets/indexes/36.json"
    bl _snprintf
    ADR x0, path
    mov w1, #4                      ; R_OK
    bl _access
    cbz w0, 2f
    CSTR x0, "SKIP: no Minecraft install with asset index 36\n"
    bl _printf
    b 99f
2:  STAT 9, SS_FAILED
    ADR x10, failed
    str w9, [x10]
    ADR x9, dir
    str x9, [sp]
    ADR x0, cmd
    mov x1, #2*PATHS
    CSTR x2, "python3 -I test/soundev_ref.py ref \"%s\" build/t_soundev/ref.bin"
    bl _snprintf
    ADR x0, cmd
    bl _system
    cmp w0, #0
    cset x0, eq
    CHECK "soundev_ref.py on the install", #0
    ADR x9, given_dir
    ADR x10, dir
    str x10, [x9]
    bl _rt_time_ns
    mov x19, x0
    CKCALL _se_init
    mov w20, w0
    bl _rt_time_ns
    sub x0, x0, x19
    mov x9, #1000
    udiv x0, x0, x9
    stp x0, x20, [sp]
    CSTR x0, "init: %ld us, %ld events with sounds\n"
    bl _printf
    mov w9, #2042
    cmp w20, w9
    cset x0, eq
    CHECK "events with sounds", x20
.ifdef ALLFILES
    STAT 21, SS_FAILED
    STAT 22, SS_LOADED
    bl _rt_time_ns
    mov x23, x0
    mov w19, #0
1:  mov w0, w19
    CKCALL _se_warm
2:  bl _se_busy
    cbz w0, 3f
    mov w0, #100
    bl _usleep
    ADR x0, eye
    movi d0, #0
    movi d1, #0
    bl _se_listener
    b 2b
3:  add w19, w19, #1
    mov w9, #2049
    cmp w19, w9
    b.lo 1b
    bl _rt_time_ns
    sub x23, x0, x23
    STAT 9, SS_FAILED
    sub w21, w9, w21
    STAT 9, SS_LOADED
    sub w22, w9, w22
    mov x9, #1000
    udiv x23, x23, x9
    STAT 9, SS_REFUSED
    stp x22, x21, [sp]
    stp x9, x23, [sp, #16]
    CSTR x0, "all files: %ld decoded, %ld failed, %ld refused, %ld us\n"
    bl _printf
    cmp w21, #0
    cset x0, eq
    CHECK "every file decodes", x21
    b 99f
.endif
    CSTR x0, "build/t_soundev/ref.bin"
    add x1, sp, #8
    bl _rt_read_file
    mov x19, x0
    mov w0, #SEC_SOUNDS
    add x1, sp, #8
    bl _pack_sec
    ldr x9, [sp, #8]
    ldr w10, [x19]
    cmp x10, x9, lsr #2
    cset x0, eq
    CHECK "every event of the pack is in sounds.json", x10
    ldr w20, [x19, #4]              ; level events
    mov x0, x19
    bl check_table
    mov x19, x0

    ; ---- Level events ----
    ADR x0, eye2
    movi d0, #0
    movi d1, #0
    CKCALL _se_listener
    mov w21, #0
1:  ldr w0, [x19]
    sxtw x0, w0
    CKCALL _se_seed
    ADR x9, _se_last
    ldr w22, [x9, #SL_COUNT]
    ADR x9, seen
    ldr w23, [x9, #32]
    mov x0, #77
    ldp w1, w2, [x19]
    ldp w3, w4, [x19, #8]
    ldr w5, [x19, #16]
    CKCALL _se_lvl_event
    ADR x9, seen
    ldr w9, [x9, #32]
    sub w9, w9, w23
    cmp w9, #1
    cset x0, eq
    CHECK "particle hook called", x21
    ADR x24, _se_last
    ldr w9, [x24, #SL_COUNT]
    sub w9, w9, w22
    ldr w10, [x19, #20]
    cmp w9, w10
    cset x0, eq
    ldr w9, [x19]
    CHECK "level event makes a sound", x9
    ldr w10, [x19, #20]
    cbz w10, 2f
    add x0, x19, #24
    bl _snd_find
    ldr w9, [x24]
    cmp w0, w9
    cset x0, eq
    ldr w9, [x19]
    CHECK "its event", x9
    ldr x10, [x19, #120]            ; category, flags
    ldr x11, [x24, #4]
    ldr x12, [x19, #128]            ; volume, pitch
    ldr x13, [x24, #SL_VOL]
    cmp x10, x11
    ccmp x12, x13, #0, eq
    cset x0, eq
    ldr w9, [x19]
    CHECK "its category, volume and pitch", x9
    mov w25, #0
    mov w26, #1
3:  add x9, x19, #136
    ldr d0, [x9, w25, uxtw #3]
    add x9, x24, #SL_POS
    ldr d1, [x9, w25, uxtw #3]
    fabd d0, d0, d1
    MOV64 x9, 0x3ddb7cdfd9d7bdbb    ; 1e-10
    fmov d1, x9
    fcmp d0, d1
    csel w26, w26, wzr, lt
    add w25, w25, #1
    cmp w25, #3
    b.lo 3b
    mov w0, w26
    ldr w9, [x19]
    CHECK "its place", x9
2:  add x19, x19, #RE_LEVEL
    add w21, w21, #1
    cmp w21, w20
    b.lo 1b
    cmp w21, #100
    cset x0, hi
    CHECK "level events looked at", x21

    ; Events that depend on the block or block entity there
.macro EVENT ev, data               ; at 1 2 3 -> w0 sounds asked for
    ADR x9, _se_last
    ldr w22, [x9, #SL_COUNT]
    mov x0, #0
    mov w1, #\ev
    mov w2, #1
    mov w3, #2
    mov w4, #3
    mov w5, \data
    CKCALL _se_lvl_event
    ADR x9, _se_last
    ldr w0, [x9, #SL_COUNT]
    sub w0, w0, w22
.endm
.macro PUT text                     ; the block at 1 2 3 -> w19 its state
    CSTR x0, "\text"
    bl _st_find
    mov w19, w0
    mov w4, w0
    mov w1, #1
    mov w2, #2
    mov w3, #3
    mov w5, #0
    bl _lvl_set
.endm
.macro HEARD name, what             ; the latest sound asked for
    CSTR x0, "minecraft:\name"
    bl _snd_find
    ADR x9, _se_last
    ldr w9, [x9]
    cmp w0, w9
    cset x0, eq
    CHECK "\what", #0
.endm
.macro NONE what
    cmp w0, #0
    cset x0, eq
    CHECK "\what", #0
.endm
    PUT "minecraft:sculk_shrieker[waterlogged=true]"
    EVENT 3007, #0
    NONE "shrieker under water"
    PUT "minecraft:sculk_shrieker[waterlogged=false]"
    EVENT 3007, #0
    HEARD "block.sculk_shrieker.shriek", "shrieker"
    EVENT 3015, #0
    NONE "no vault there"
    ADR x20, raw
    CSTR x0, "minecraft:block_entity_type"
    CSTR x1, "minecraft:vault"
    bl _reg_find
    str w0, [x20, #BE_TYPE]
    ADR x9, _stub_be
    str x20, [x9]
    EVENT 3015, #0
    HEARD "block.vault.activate", "vault"
    ldr w9, [x20, #BE_TYPE]
    add w9, w9, #1
    str w9, [x20, #BE_TYPE]
    EVENT 3015, #0
    NONE "another block entity"
    CSTR x0, "minecraft:suspicious_sand"
    bl _st_find
    mov w20, w0
    EVENT 3008, w20
    HEARD "item.brush.brushing.sand.complete", "sand brushed"
    CSTR x0, "minecraft:suspicious_gravel"
    bl _st_find
    mov w20, w0
    EVENT 3008, w20
    HEARD "item.brush.brushing.gravel.complete", "gravel brushed"
    EVENT 3008, #1
    NONE "stone brushed"
    EVENT 2001, #0
    NONE "air broken"
    PUT "minecraft:oak_log"
    EVENT 2020, #1
    HEARD "block.wood.hit", "block being mined"
    EVENT 2001, w19
    HEARD "block.wood.break", "block broken"
    ADR x9, _se_last                ; (1 + 1) / 2 and 1 * 0.8, in the middle of the block
    ldr x10, [x9, #SL_VOL]
    ldp d0, d1, [x9, #SL_POS]
    ldr d2, [x9, #SL_POS+16]
    MOV64 x11, 0x3f4ccccd3f800000
    fmov d3, #1.5
    fmov d4, #2.5
    fmov d5, #3.5
    fcmp d0, d3
    fccmp d1, d4, #0, eq
    fccmp d2, d5, #0, eq
    ccmp x10, x11, #0, eq
    cset x0, eq
    CHECK "volume, pitch and place", #0

    ; ---- Blocks: every kind on every block, against the formulas ----
    mov w0, #SEC_BLOCKS
    add x1, sp, #8
    bl _pack_sec
    mov x19, x0
    ldr x20, [sp, #8]
    lsr x20, x20, #6
    mov w21, #0
    mov w28, #0
1:  mov w23, #0
2:  ADR x9, _se_last
    ldr w22, [x9, #SL_COUNT]
    ldr w0, [x19, #BK_DEFAULT]
    mov w1, w23
    fmov d0, #1.0
    fmov d1, #2.0
    fmov d2, #3.0
    CKCALL _se_block
    ADR x24, _se_last
    ldr w9, [x24, #SL_COUNT]
    sub w22, w9, w22
    ADR x9, kinds
    add x9, x9, w23, uxtw #4
    ldrh w10, [x9, #12]
    ldrh w10, [x19, x10]            ; the sound it should be
    ldr w0, [x19, #BK_DEFAULT]
    stp x9, x10, [sp]
    bl _st_rec
    ldr w11, [x0, #ST_FLAGS]
    ldp x9, x10, [sp]
    mov w12, #SF_AIR
    tst w11, w12
    mov w11, #0xffff
    ccmp w10, w11, #4, eq
    cset w11, ne                    ; 1: there is one
    cmp w22, w11
    b.ne 3f
    cbz w11, 4f
    ldr s0, [x19, #BK_VOLUME]
    ldr s1, [x19, #BK_PITCH]
    ldp s2, s3, [x9]
    ldr s4, [x9, #8]
    fadd s0, s0, s2
    fdiv s0, s0, s3
    fmul s1, s1, s4
    ldp s5, s6, [x24, #SL_VOL]
    fabd s5, s5, s0
    fcmp s1, s6
    F32 7, 0x34000000               ; the division may differ in the last bit from the product
    fccmp s5, s7, #0, eq
    cset w12, le
    ldrh w11, [x9, #14]
    ldp w13, w14, [x24]
    cmp w13, w10
    ccmp w14, w11, #0, eq
    ccmp w12, #1, #0, eq
    b.eq 4f
3:  add w28, w28, #1
4:  add w23, w23, #1
    cmp w23, #6
    b.lo 2b
    add x19, x19, #BK_SIZE
    add w21, w21, #1
    cmp w21, w20
    b.lo 1b
    cmp w28, #0
    cset x0, eq
    CHECK "block sounds", x28
    cmp w20, #1000
    cset x0, hi
    CHECK "blocks looked at", x20
    mov w0, #1
    mov w1, #6
    CKCALL _se_block
    NONE "no such kind"
    MOV32 w0, 0x7fffffff
    mov w1, #0
    CKCALL _se_block
    NONE "no such state"
    bl settle
    bl hush

    ; ---- A real sound from the left ----
.macro PLAY name, x, y, z, volume=1.0
    CSTR x0, "minecraft:\name"
    bl _snd_find
    mov w1, #CAT_AUTO
    fmov d0, #\x
    fmov d1, #\y
    fmov d2, #\z
    fmov s3, #\volume
    fmov s4, #1.0
    CKCALL _se_play
.endm
    ; _se_stop_sound: only this event in this category. Loaded, so that both are voices at once
.macro PIGS cat, event, scat, n, what
    CSTR x0, "minecraft:entity.pig.ambient"
    bl _snd_find
    mov w1, #\cat
    fmov d0, #2.0
    movi d1, #0
    movi d2, #0
    fmov s3, #1.0
    fmov s4, #1.0
    CKCALL _se_play
    bl settle
    CSTR x0, "minecraft:\event"
    bl _snd_find
    mov w1, #\scat
    CKCALL _se_stop_sound
    mov w0, #4096
    bl mix
    bl _audio_voices_used
    cmp x0, #\n
    cset x0, eq
    CHECK "\what", #0
    mov w0, #-1
    mov w1, #-1
    CKCALL _se_stop_sound
    mov w0, #4096
    bl mix
    bl _audio_voices_used
    cmp x0, #0
    cset x0, eq
    CHECK "\what: then all", #0
.endm
    PIGS CAT_NEUTRAL, "entity.cow.ambient", -1, 1, "another sound is not stopped"
    PIGS CAT_NEUTRAL, "entity.pig.ambient", CAT_HOSTILE, 1, "nor in another category"
    PIGS CAT_NEUTRAL, "entity.pig.ambient", CAT_NEUTRAL, 0, "this one in this category"
    PIGS CAT_RECORDS, "entity.pig.ambient", -1, 0, "this one in any"
    fmov d9, #4.0
    mov w19, #0
1:  CSTR x0, "minecraft:entity.pig.ambient"
    bl _snd_find
    mov w1, #CAT_AUTO
    fmov d0, d9
    movi d1, #0
    movi d2, #0
    fmov s3, #1.0
    fmov s4, #1.0
    CKCALL _se_play
    cmp w0, #1
    cset x0, eq
    CHECK "a pig is accepted", #0
    bl settle
    MOV32 w0, 40000
    bl mix
    ADR x9, out
    MOV32 w10, 40000
    mov x11, #0
    mov x12, #0
2:  ldrsh w13, [x9], #2
    ldrsh w14, [x9], #2
    smaddl x11, w13, w13, x11
    smaddl x12, w14, w14, x12
    subs w10, w10, #1
    b.ne 2b
    cmp w19, #0
    csel x13, x11, x12, eq          ; the side it is on
    csel x14, x12, x11, eq
    MOV64 x15, 1000000000
    cmp x13, x15
    ccmp x14, #0, #0, hi
    cset x0, eq
    CHECK "a pig on one side", x19
    bl hush
    fneg d9, d9
    add w19, w19, #1
    cmp w19, #2
    b.lo 1b

    ; Too far away, muted, too quiet, not a number, unknown
    STAT 19, SS_FAR
    CSTR x0, "minecraft:entity.pig.ambient"
    bl _snd_find
    mov w20, w0
    mov w1, #CAT_AUTO
    fmov d0, #25.0
    movi d1, #0
    movi d2, #0
    fmov s3, #1.0
    fmov s4, #1.0
    CKCALL _se_play
    STAT 9, SS_FAR
    sub w9, w9, w19
    cmp w9, #1
    ccmp w0, #0, #0, eq
    cset x0, eq
    CHECK "out of hearing", #0
.macro REFUSED what, id, x, volume
    mov w0, \id
    mov w1, #CAT_AUTO
    MOV64 x9, \x
    fmov d0, x9
    movi d1, #0
    movi d2, #0
    F32 3, \volume
    fmov s4, #1.0
    CKCALL _se_play
    NONE "\what"
.endm
    REFUSED "volume 0", w20, 0, 0
    REFUSED "volume -1", w20, 0, 0xbf800000
    REFUSED "volume NaN", w20, 0, 0x7fc00000
    REFUSED "place NaN", w20, 0x7ff8000000000000, 0x3f800000
    REFUSED "place infinite", w20, 0x7ff0000000000000, 0x3f800000
    REFUSED "event -1", #-1, 0, 0x3f800000
    REFUSED "event 2049", #2049, 0, 0x3f800000
    mov w0, #CAT_NEUTRAL
    movi d0, #0
    CKCALL _se_volume
    REFUSED "muted", w20, 0, 0x3f800000
    mov w0, #CAT_NEUTRAL
    fmov s0, #1.0
    CKCALL _se_volume

    ; The button: stereo or not, it does not depend on where one is
    ADR x0, far
    F32 0, 0x42f60000
    fmov s1, #30.0
    CKCALL _se_listener
    ; In a guest's turn (serve.s) the click is for the guest's screen: nothing is heard here
    CSTR x0, "minecraft:ui.button.click"
    bl _snd_find
    ADR x9, _srv_who
    mov w10, #7
    str w10, [x9]
    fmov s0, #0.25
    fmov s1, #1.0
    CKCALL _se_play_ui
    ADR x9, _srv_who
    str wzr, [x9]
    cmp w0, #0
    cset x0, eq
    CHECK "no interface sound in a guest's turn", xzr
    CSTR x0, "minecraft:ui.button.click"
    bl _snd_find
    fmov s0, #0.25
    fmov s1, #1.0
    CKCALL _se_play_ui
    mov w19, w0
    bl settle
    mov w0, #20000
    bl mix
    ADR x9, out
    mov w10, #40000
    mov w11, #0
1:  ldrsh w12, [x9], #2
    orr w11, w11, w12
    subs w10, w10, #1
    b.ne 1b
    cmp w11, #0
    ccmp w19, #1, #0, ne
    cset x0, eq
    CHECK "click", #0
    bl hush

    ; ---- Late files, and the cache ----
    CKCALL _se_shutdown
    CKCALL _se_init
    ADR x0, eye
    movi d0, #0
    movi d1, #0
    CKCALL _se_listener
    STAT 19, SS_LATE
    STAT 20, SS_STARTED
    PLAY "entity.creeper.death", 1.0, 1.0, 1.0
    MOV32 w0, 160000
    bl _usleep
    bl settle
    STAT 9, SS_LATE
    STAT 10, SS_STARTED
    sub w9, w9, w19
    sub w10, w10, w20
    cmp w9, #1
    ccmp w10, #0, #0, eq
    cset x0, eq
    CHECK "too late", x9
    PLAY "entity.creeper.death", 1.0, 1.0, 1.0      ; it has one file
    STAT 10, SS_STARTED
    sub w10, w10, w20
    cmp w10, #1
    ccmp w0, #1, #0, eq
    cset x0, eq
    CHECK "but there the next time", x10
    ; It is being read now, since nobody mixes. With room for one file nothing else gets in.
    mov x0, #1<<30
    mov w1, #1
    CKCALL _se_cache
    STAT 19, SS_REFUSED
    PLAY "entity.ghast.warn", 1.0, 1.0, 1.0
    bl settle
    STAT 9, SS_REFUSED
    STAT 10, SS_FILES
    sub w9, w9, w19
    cmp w9, #1
    ccmp w10, #1, #0, eq
    cset x0, eq
    CHECK "a file in use stays", x9
    bl hush
    PLAY "entity.ghast.warn", 1.0, 1.0, 1.0
    bl settle
    STAT 9, SS_EVICTED
    STAT 10, SS_FILES
    STAT 11, SS_STARTED
    sub w11, w11, w20
    cmp w9, #0
    ccmp w10, #1, #0, ne
    ccmp w11, #2, #0, eq
    cset x0, eq
    CHECK "the unused one goes", x11
    bl hush
    ; By size: 300 KB hold a few of the 60 files of these events
    MOV32 x0, 300000
    mov w1, #1024
    CKCALL _se_cache
    mov w19, #0
1:  add w0, w19, #40
    CKCALL _se_warm
    bl settle
    ADR x9, _se_stats
    ldr x10, [x9, #SS_BYTES]
    MOV32 w11, 300000
    cmp x10, x11
    cset x0, ls
    CHECK "cache within its size", x10
    add w19, w19, #1
    cmp w19, #20
    b.lo 1b
    STAT 9, SS_FILES
    cmp w9, #1
    cset x0, hs
    CHECK "and in use", x9
    mov x0, #10                     ; nothing fits
    mov w1, #1024
    CKCALL _se_cache
    STAT 19, SS_REFUSED
    PLAY "entity.creeper.death", 1.0, 1.0, 1.0
    bl settle
    STAT 9, SS_REFUSED
    cmp w9, w19
    cset x0, hi
    CHECK "no room at all", x9

    ; ---- Everything at once: random sounds, a small cache, another thread mixing ----
    MOV32 x0, 6000000
    mov w1, #40
    CKCALL _se_cache
    ADR x9, stop
    str xzr, [x9]
    add x0, sp, #8
    mov x1, #0
    ADR x2, consumer
    mov x3, #0
    bl _pthread_create
    STAT 25, SS_STARTED
    add x0, sp, #32
    mov x1, #7
    bl _lr_seed
    mov w19, #6000
1:  add x0, sp, #32
    mov w1, #2049
    bl _lr_bound
    mov w20, w0
    add x0, sp, #32
    mov w1, #20
    bl _lr_bound
    scvtf d8, w0
    mov w0, w20
    mov w1, #CAT_AUTO
    fmov d0, d8
    movi d1, #0
    fmov d2, #-3.0
    fmov s3, #1.0
    fmov s4, #2.0
    CKCALL _se_play
    and w9, w19, #7
    cbnz w9, 2f
    ADR x0, eye
    ucvtf s0, w19
    movi d1, #0
    CKCALL _se_listener
    mov w0, #1000
    bl _usleep
2:  and w9, w19, #1023
    cbnz w9, 3f
    CKCALL _se_stop_all
3:  STAT 9, SS_FILES
    cmp w9, #40
    ccmp w9, #0, #8, ls
    cset x0, ge
    cbnz x0, 4f
    CHECK "cache limit under load", x9
4:  subs w19, w19, #1
    b.ne 1b
    bl settle
    ADR x9, stop
    mov x10, #1
    stlr x10, [x9]
    ldr x0, [sp, #8]
    mov x1, #0
    bl _pthread_join
    bl hush
    STAT 9, SS_STARTED
    sub w9, w9, w25
    STAT 10, SS_EVICTED
    STAT 11, SS_REFUSED
    STAT 12, SS_LATE
    stp x9, x10, [sp]
    stp x11, x12, [sp, #16]
    STAT 9, SS_STREAM
    STAT 10, SS_FULL
    STAT 11, SS_LOADED
    STAT 12, SS_FAILED
    stp x9, x10, [sp, #32]
    stp x11, x12, [sp, #48]
    CSTR x0, "load: %d started, evicted %d, refused %d, late %d, streams %d, full %d, loaded %d, failed %d\n"
    bl _printf
    STAT 9, SS_STARTED
    sub w9, w9, w25
    cmp w9, #100
    cset x0, hi
    CHECK "many of them play", x9
    STAT 9, SS_FAILED
    ADR x10, failed
    ldr w10, [x10]
    sub w9, w9, w10
    cmp w9, #0
    cset x0, eq
    CHECK "no real file fails", x9
    ; Nothing is in use any more, so all of it can go
    mov x0, #10
    mov w1, #0
    CKCALL _se_cache
    CKCALL _se_shutdown
    bl quiet_all
    ADR x9, dir
    str x9, [sp]
    ADR x0, cmd
    mov x1, #2*PATHS
    CSTR x2, "python3 -I test/sound_run.py soundev \"%s\""
    bl _snprintf
    ADR x0, cmd
    bl _system
    cmp w0, #0
    cset x0, eq
    CHECK "sound_run.py soundev", #0
    mov w0, #64
    bl mix

99: CSTR x0, "soundev"
    bl _t_done
    LEAVE

.section __TEXT,__const
.p2align 2
kinds:                              ; volume = (v + a) / b, pitch = p * c, field, category
    .float 1.0, 2.0, 0.8
    .short BK_SNDBREAK, CAT_BLOCKS
    .float 0.0, 6.6666665, 1.0
    .short BK_SNDSTEP, CAT_PLAYERS
    .float 1.0, 2.0, 0.8
    .short BK_SNDPLACE, CAT_BLOCKS
    .float 1.0, 8.0, 0.5
    .short BK_SNDHIT, CAT_BLOCKS
    .float 0.0, 2.0, 0.75
    .short BK_SNDFALL, CAT_PLAYERS
    .float 0.0, 20.0, 0.8
    .short BK_SNDSTEP, CAT_PLAYERS
.comm _srv_who, 4, 2
