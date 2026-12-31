; Records shared by audio.s (mixer), sounds.s (files), soundev.s (sound events), main.s and their tests.
.ifndef SOUND_INC
.set SOUND_INC, 1

; PCM: decoded samples in one malloc block. The game thread counts the voices it starts in PC_STARTED, the
; mixer counts those it is done with in PC_DONE. Equal: nobody reads it, it may be freed.
; A whole sound has one more frame behind the last one, a copy of the first, for loops.
; A stream is a ring of PC_FRAMES (a power of two) frames, and the frame behind it is the first one again. The
; loader writes PC_WROTE and PC_EOF, the mixer PC_READ. Both count all frames since the start.
.set PC_STARTED, 0      ; u32
.set PC_DONE, 4         ; u32
.set PC_FRAMES, 8       ; u32
.set PC_CH, 12          ; u32 1 or 2 (interleaved)
.set PC_RATE, 16        ; u32 Hz
.set PC_BYTES, 20       ; u32 size of the block
.set PC_WROTE, 24       ; u32 frames written
.set PC_EOF, 28         ; u32 1: nothing comes after PC_WROTE
.set PC_READ, 32        ; u32 frames that may be overwritten
.set PC_DATA, 48        ; i16[]

; AV: a sound to start
.set AV_PCM, 0          ; PCM*
.set AV_VOL, 8          ; f32 0..1
.set AV_PITCH, 12       ; f32
.set AV_MAX, 16         ; f32 distance where it falls silent, negative: no attenuation
.set AV_POS, 20         ; f32[3], in the world, or right, up, back of the listener with AVF_RELATIVE
.set AV_CAT, 32         ; u32 CAT_*
.set AV_FLAGS, 36       ; u32
.set AV_GEN, 40         ; u32 filled by _audio_voice
.set AV_CTL, 44         ; u32 control block that steers it from now on, 1..NUM_CTLS-1, or 0
.set AV_SIZE, 48
.set AVF_RELATIVE, 1
.set AVF_LOOP, 2        ; whole sounds only. A stream repeats when its loader does.
.set AVF_STREAM, 4      ; the PCM is a ring
.set AVF_TAG, 8         ; from this bit on: the event + 1, for _audio_voices_stop_if

; Sound categories, vanilla's SoundSource order (horizon-client-core/src/sound_source.rs)
.set CAT_MASTER, 0
.set CAT_MUSIC, 1
.set CAT_RECORDS, 2
.set CAT_WEATHER, 3
.set CAT_BLOCKS, 4
.set CAT_HOSTILE, 5
.set CAT_NEUTRAL, 6
.set CAT_PLAYERS, 7
.set CAT_AMBIENT, 8
.set CAT_VOICE, 9
.set CAT_UI, 10
.set NUM_CATS, 11
.set CAT_AUTO, -1       ; the event's usual one

.set STATIC_VOICES, 247 ; horizon-client-render/src/sound_engine.rs STATIC_CHANNELS
.set STREAM_VOICES, 8   ; STREAMING_CHANNELS
.set NUM_CTLS, 128      ; control blocks and handles, 0 is not used. A power of two

; DS: a sound file being decoded (_sounds_open)
.set DS_FD, 0           ; i32
.set DS_CH, 4           ; u32 channels, 1 or 2
.set DS_RATE, 8         ; u32 Hz
.set DS_SIZE, 16        ; u64 bytes of the file
.set DS_FILE, 24        ; AudioFileID
.set DS_EXT, 32         ; ExtAudioFileRef
.set DS_FRAMES, 40      ; i64 frames it says it has. It never has more.
.set DS_MEM, 48          ; the file itself, malloc'd, instead of DS_FD
.set DS_BYTES, 64

; Flags of _se_start. The first two are those of the AV.
.set SEF_RELATIVE, 1    ; at the listener
.set SEF_LOOP, 2
.set SEF_FLAT, 8         ; equally loud at any distance

; Kinds of _se_ent and its flags
.set SK_CART, 1         ; speed = length of the horizontal velocity
.set SK_BEE, 2          ; the same
.set SK_GUARDIAN, 3     ; only while its beam is on. speed = attack scale, 0..1
.set SK_SNIFFER, 4      ; only while it digs
.set SK_GHAST, 5        ; the happy ghast the player rides. speed = length of the velocity
.set SK_NAUTILUS, 6     ; the nautilus the player rides, the same
.set SKF_ANGRY, 1       ; bee
.set SKF_BABY, 2        ; bee
.set SKF_RIDDEN, 4      ; cart: the player sits in it
.set SKF_UNDERWATER, 8  ; ghast, nautilus: its eyes are under water

; TK: what _se_tick has to know, once a client tick (20 a second), also on the title screen
.set TK_POS, 0          ; f64[3] the player's feet
.set TK_EYEY, 24        ; f64 height of the eyes in the world
.set TK_SPEED2, 32      ; f64 velocity squared, blocks per tick
.set TK_LIGHT, 40       ; u8 light(x0 = TK_LVL, w1 x, w2 y, w3 z) -> sky << 4 | block: _lvl_light. 0: no cave sounds
.set TK_LVL, 48         ; LVL*
.set TK_FLAGS, 56       ; u32 TKF_*
.set TK_DIM, 60         ; u32 0 overworld, 1 nether, 2 end
.set TK_BIOME, 64       ; i32 biome of the pack at the eyes, -1 = none
.set TK_BUBBLE, 68      ; u32 the bubble column the player is in: 0 none, 1 upwards, 2 dragging down
.set TK_SIZE, 72
.set TKF_WORLD, 1       ; there are a world and a player. 0: title screen
.set TKF_UNDERWATER, 2  ; the eyes are in water
.set TKF_GLIDING, 4     ; elytra
.set TKF_SPECTATOR, 8
.set TKF_CREATIVE, 16   ; may fly and builds without using up blocks
.set TKF_BOSS, 32       ; a boss bar asks for music
.set TKF_PAUSED, 64     ; the game stands still: only music and the interface are heard
.set TKF_LOADING, 128   ; the screen while a world loads
.set TKF_CREDITS, 256   ; the end credits
.endif
