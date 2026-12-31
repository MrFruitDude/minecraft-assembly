; Sound events: every sound of the game by its id in the data pack (_snd_find). Which files an event has, how
; loud, how high and how likely each one is comes from sounds.json of the player's own install. Files are read
; and decoded on a thread of their own the first time they are needed. Short ones stay in a bounded cache, long
; ones (music, songs, ambience) are decoded piece by piece while they play. Also here: sounds that can be moved
; and faded, the loops of entities, music, ambience, rain and jukeboxes. Playing, panning and distance are
; audio.s.
; After horizon-client-render/src/{sound_events,sound_engine,settings}.rs and process_level_events in
; horizon-client/src/game.rs, horizon-client/src/{music,ambience}.rs.
;
; Threads: everything here is for the game thread. The loader thread gets file numbers through one ring and gives
; samples back through another. It alone writes into the rings of the streams (SM_STATE says whose a slot is).
; The mixer never comes here.
; Without assets, without a pack or with the sound off every function does nothing.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "sound.inc"
.include "respack.inc"
.include "rules.inc"

.set MAX_INDEX, 0x1000000           ; bytes of the asset index
.set MAX_JSON, 0x400000             ; of sounds.json. The real one has 656 KB
.set MAX_OBJECT, 0x1800000          ; of a file in the index (streams)
.set MAX_ENCODED, 0x400000          ; of a file that is decoded whole. The largest used has 268 KB
.set MAX_SAMPLES, 0x400000          ; decoded, both channels counted
.set STREAM_FRAMES, 16384           ; ring of a stream: 0.34 s. A power of two
.set STREAM_PIECE, 2048             ; it is filled up when so much is free
.set STREAM_NS, 100000000           ; and looked at so often
.set MAX_SECONDS, 90
.set LATE_NS, 100000000             ; a sound that is ready later than this after its time is not played
.set CACHE_BYTES, 8<<20
.set CACHE_FILES, 1024              ; at most, also for _se_cache
.set RINGN, 64                      ; files being loaded at once
.set PENDN, 64                      ; sounds waiting for their file

; EV: an event
.set EV_FIRST, 0                    ; u32 its first VR
.set EV_COUNT, 4                    ; u32
.set EV_TOTAL, 8                    ; u32 sum of the weights, 0 = nothing to play
.set EV_CAT, 12                     ; u8 CAT_*
.set EV_MARK, 13                    ; u8 total: 0 unknown, 1 being worked out, 2 known
.set EV_SIZE, 16

; VR: one entry of an event's "sounds"
.set VR_REF, 0                      ; u32 file, or event with VRF_EVENT
.set VR_FLAGS, 4                    ; u32
.set VR_WEIGHT, 8                   ; u32
.set VR_ATT, 12                     ; i32 attenuation_distance
.set VR_VOL, 16                     ; f32
.set VR_PITCH, 20                   ; f32
.set VR_SIZE, 24
.set VRF_EVENT, 1
.set VRF_STREAM, 2
.set VRF_PRELOAD, 4

; LY: a sounds.json, the game's or a resource pack's
.set LY_TEXT, 0                     ; malloc'd, a 0 behind it
.set LY_LEN, 8
.set LY_NS, 16                      ; cstr name space of its events, malloc'd, or NULL for minecraft
.set LY_SIZE, 24
.set MAX_LAYERS, 64
.set MAX_VARIANTS, 0x100000         ; entries of all events with resource packs
; EV_TOTAL while sounds.json is read
.set EVR_HERE, 1                    ; this file has the event
.set EVR_NEW, 2                     ; and does away with what came before ("replace")

; FL: a sound file. The first two fields are what _sounds_index fills.
.set FL_HASH, 0                     ; SHA-1
.set FL_PATH, 0                     ; cstr with FL_BYTES = -1: a resource pack's file, malloc'd
.set FL_BYTES, 20                   ; u32 encoded size, 0 = not in the index
.set FL_STATE, 24                   ; u32 FS_*
.set FL_USED, 28                    ; u32 `tick` of the last use
.set FL_PCM, 32                     ; PCM* when FS_READY
.set FL_SIZE, 40
.set FS_EMPTY, 0
.set FS_LOADING, 1
.set FS_READY, 2
.set FS_FAILED, 3                   ; missing, damaged or too long: not tried again

; PD: a sound waiting for its file
.set PD_FILE, 48                    ; u32, after the AV
.set PD_TIME, 56                    ; u64 when it was asked for
.set PD_SIZE, 64

; Pitch of a level event, r = a new random number each time
.set P_1, 0
.set P_12, 1                        ; 1.2
.set P_A, 2                         ; 2.6 + (r - r) * 0.8
.set P_GATE, 3                      ; ((r - r) * 0.2 + 1) * 0.7
.set P_C, 4                         ; (r - r) * 0.2 + 1
.set P_B, 5                         ; r * 0.1 + 0.9
.set P_PORTAL, 6                    ; r * 0.4 + 0.8, without a place
.set P_WIND, 7                      ; 0.4 / (r * 0.4 + 0.8)
.set P_GROWL, 8                     ; r * 0.3 + 0.8
.set P_SHRIEK, 9                    ; r * 0.4 + 0.6

; What `pick` finds
.set PK_FILE, 0                     ; u32
.set PK_FLAGS, 4
.set PK_VOL, 8
.set PK_PITCH, 12
.set PK_ATT, 16
.set PK_SIZE, 32

; SM: a stream
.set SM_STATE, 0                    ; u32 SM_*. Written by the game from FREE, RUNS and FAILED, by the loader from
                                    ; OPEN and CLOSE
.set SM_GAME, 4                     ; u32 game thread: 0 not in use, 1 waits until it is open, 2 has its voice
.set SM_FILE, 8                     ; u32
.set SM_LOOP, 12                    ; u32
.set SM_HANDLE, 16                  ; u32 the sound it is for, or 0
.set SM_RESTART, 20                 ; u32 loader: nothing has come since the last start
.set SM_PCM, 24                     ; PCM*, the ring
.set SM_DS, 32                      ; DS of the loader
.set SM_AV, 96                      ; AV, for a sound without a handle
.set SM_SIZE, 144
.set SM_FREE, 0
.set SM_OPEN, 1                     ; to be opened
.set SM_RUNS, 2
.set SM_CLOSE, 3                    ; to be closed
.set SM_FAILED, 4

; HN: a sound that can be steered. Its number is that of its control block. Handle = count << 7 | number.
.set HN_AV, 0
.set HN_HANDLE, 48                  ; u32
.set HN_STATE, 52                   ; u32 HS_*
.set HN_EVENT, 56                   ; u32
.set HN_ID, 60                      ; i32 entity, or one of ID_*
.set HN_SVOL, 64                    ; f32 volume and pitch of the file
.set HN_SPITCH, 68
.set HN_VOL, 72                     ; f32 what was asked for
.set HN_PITCH, 76
.set HN_FADE, 80                    ; f32 factor on the volume, how much it changes in a tick and where to
.set HN_FSTEP, 84
.set HN_FTO, 88
.set HN_FILE, 92                    ; u32
.set HN_FLAGS, 96                   ; u32 HF_*
.set HN_QUIET, 100                  ; u32 ticks it could not be heard for
.set HN_SEEN, 104                   ; u32 seen_tick when it was last asked for
.set HN_SIZE, 112
.set HS_FREE, 0
.set HS_WAIT, 1                     ; for its file
.set HS_PLAY, 2                     ; it has or had a voice
.set HS_END, 3                      ; told to stop
.set HF_ENT, 1                      ; ends when nobody asks for it for a tick
.set HF_STREAM, 2
.set HF_MOVED, 4
.set HF_WET, 8                      ; ends when the player leaves the water
.set QUIET_TICKS, 20
.set ID_SELF, -1                    ; the player
.set ID_BIOME, -2
.set SEF_FORCE, 16                  ; also when it is silent, muted or out of hearing

; MU: a piece of music and when to play it
.set MU_EVENT, 0                    ; i32, -1 none
.set MU_MIN, 4                      ; i32 ticks between two tracks
.set MU_MAX, 8                      ; i32
.set MU_REPLACE, 12                 ; u32 1: ends what plays
.set MU_SIZE, 16

; MM: the music manager
.set MM_LR, 0                       ; LR
.set MM_DELAY, 32                   ; i32 ticks until the next track
.set MM_GAIN, 36                    ; f32
.set MM_EVENT, 40                   ; i32 what plays, -1 nothing
.set MM_HANDLE, 44                  ; u32
.set MM_SIZE, 48
.set FREQUENCY, 24000               ; MusicFrequency.DEFAULT

; BA: the audio attributes at the player's place
.set BA_MUSIC, 0                    ; MU[3] default, creative, under water
.set BA_VOLUME, 48                  ; f32 of the music
.set BA_LOOP, 52                    ; i32 event or -1
.set BA_MOOD, 56                    ; i32 event or -1
.set BA_DELAY, 60                   ; i32
.set BA_EXTENT, 64                  ; i32
.set BA_ADDS, 68                    ; u32 how many
.set BA_OFFSET, 72                  ; f64
.set BA_ADD, 80                     ; {f64 chance, i32 event}[MAX_ADDS]
.set MAX_ADDS, 4
.set BA_SIZE, BA_ADD+MAX_ADDS*16

.set BLOOPS, 4                      ; loops of biomes that fade into each other
.set SONGS, 16                      ; jukeboxes that play

; AM: the ambience around the player. The generator is the first field.
.set AM_LR, 0
.set AM_MOOD, 32                    ; f32 moodiness
.set AM_WAIT, 36                    ; i32 UnderwaterAmbientSoundHandler.tickDelay
.set AM_WET, 40                     ; u32 the eyes were under water
.set AM_BUBBLE, 44                  ; u32 the player was in a bubble column
.set AM_SEEN, 48                    ; u32 1 after the first tick
.set AM_WETLOOP, 52                 ; i32 fade of the loop under water + 1, 0 = none
.set AM_GLIDE, 56                   ; u32 ticks since the start with the elytra, 0 = none
.set AM_GLIDED, 60                  ; u32
.set AM_LOOP, 64                    ; i32 event + 1 of the biome's loop
.set AM_LOOPS, 72                   ; {i32 event + 1, i32 fade, i32 direction, 0}[BLOOPS]
.set AM_SIZE, AM_LOOPS+BLOOPS*16

; Events that have a rule here: X_<name> = place in fixed_ids
.set NFIXED, 0
.macro FIX name, text
.set X_\name, NFIXED
.set NFIXED, NFIXED+1
    .section __TEXT,__cstring,cstring_literals
Lfixed\@: .asciz "minecraft:\text"
    .section __DATA,__const
    .quad Lfixed\@
.endm
.section __DATA,__const
.p2align 3
fixed_rows:
    FIX MENU, "music.menu"
    FIX CREDITS, "music.credits"
    FIX DRAGON, "music.dragon"
    FIX CART, "entity.minecart.riding"
    FIX INSIDE, "entity.minecart.inside"
    FIX INSIDE_WET, "entity.minecart.inside.underwater"
    FIX BEE, "entity.bee.loop"
    FIX BEE_ANGRY, "entity.bee.loop_aggressive"
    FIX GUARDIAN, "entity.guardian.attack"
    FIX SNIFFER, "entity.sniffer.digging"
    FIX GHAST, "entity.happy_ghast.riding"
    FIX NAUTILUS, "entity.nautilus.riding"
    FIX ELYTRA, "item.elytra.flying"
    FIX ENTER, "ambient.underwater.enter"
    FIX EXIT, "ambient.underwater.exit"
    FIX WETLOOP, "ambient.underwater.loop"
    FIX ADDITION, "ambient.underwater.loop.additions"
    FIX RARE, "ambient.underwater.loop.additions.rare"
    FIX RAREST, "ambient.underwater.loop.additions.ultra_rare"
    FIX BUBBLE_UP, "block.bubble_column.upwards_inside"
    FIX BUBBLE_DOWN, "block.bubble_column.whirlpool_inside"
    FIX RAIN, "weather.rain"
    FIX RAIN_ABOVE, "weather.rain.above"
.text

.globl _se_particles_fn, _se_stats, _se_last
.zerofill __DATA,__common,_se_particles_fn,8,3  ; called for every level event with its arguments, or 0
; Counters for tests and the debug screen
.zerofill __DATA,__common,_se_stats,64,3
; The latest sound that was asked for, whether or not it was heard (for tests; subtitles could use it)
.zerofill __DATA,__common,_se_last,48,3
.set SL_EVENT, 0                    ; u32
.set SL_CAT, 4                      ; u32
.set SL_FLAGS, 8                    ; u32 AVF_*
.set SL_COUNT, 12                   ; u32 sounds asked for so far
.set SL_VOL, 16                     ; f32 volume and pitch, before those of the file
.set SL_POS, 24                     ; f64[3]
.set SS_STARTED, 0                  ; u32 given to the mixer
.set SS_LATE, 4                     ; dropped, their file came too late
.set SS_STREAM, 8                   ; streams started
.set SS_FULL, 12                    ; dropped, all voices or streams in use or 64 files on their way
.set SS_LOADED, 16                  ; files decoded
.set SS_FAILED, 20                  ; files that could not be
.set SS_EVICTED, 24                 ; files given up for others
.set SS_REFUSED, 28                 ; files that did not fit into the cache
.set SS_FILES, 32                   ; in the cache now
.set SS_FAR, 36                     ; dropped, out of hearing
.set SS_BYTES, 40                   ; u64 in the cache now

.zerofill __DATA,__bss,on,4,2                   ; everything below is ready
.zerofill __DATA,__bss,nevents,4,2
.zerofill __DATA,__bss,events,8,3               ; EV[nevents]
; Events that are not in the registry, only with resource packs. Their ids follow those of the registry
.zerofill __DATA,__bss,nreg,4,2                 ; events of the registry
.zerofill __DATA,__bss,ncustom,4,2
.zerofill __DATA,__bss,custom_room,4,2          ; 0 = none are kept
.zerofill __DATA,__bss,customs,8,3              ; cstr[custom_room], malloc'd each
.zerofill __DATA,__bss,custom_tab,8,3           ; u32[custom_mask + 1]: number + 1, 0 = empty
.zerofill __DATA,__bss,custom_mask,4,2
.zerofill __DATA,__bss,layers,MAX_LAYERS*LY_SIZE,3
.zerofill __DATA,__bss,nlayers,4,2
.zerofill __DATA,__bss,variants,8,3             ; VR[]
.zerofill __DATA,__bss,fls,8,3                  ; FL[]
.zerofill __DATA,__bss,nfiles,4,2
.zerofill __DATA,__bss,names,8,3                ; u32 file + 1 by hash of its name, while parsing
.zerofill __DATA,__bss,names_mask,4,2
.zerofill __DATA,__bss,nametab,8,3              ; {text, length} by file, while parsing
.zerofill __DATA,__bss,nvariants,4,2
.zerofill __DATA,__bss,playable,4,2             ; events with something to play
.zerofill __DATA,__bss,folder,1024,3            ; the install
.zerofill __DATA,__bss,blocks,8,3               ; BK[]
.zerofill __DATA,__bss,vault_type,4,2
.zerofill __DATA,__bss,sus_sand,4,2
.zerofill __DATA,__bss,sus_gravel,4,2
.zerofill __DATA,__bss,pick_lr,32,3             ; the sound engine's generator
.zerofill __DATA,__bss,level_lr,32,3            ; the client level's
.zerofill __DATA,__bss,ear,24,3
.zerofill __DATA,__bss,ear_known,4,2
; Cache
.zerofill __DATA,__bss,tick,4,2
.zerofill __DATA,__bss,cached,CACHE_FILES*4,3   ; u32 files, in no order
; Loader
.zerofill __DATA,__bss,loader_thread,8,3
.zerofill __DATA,__bss,wake,8,3                 ; dispatch semaphore
.zerofill __DATA,__bss,quit,4,2
.zerofill __DATA,__bss,inflight,4,2             ; files asked for and not back
.zerofill __DATA,__bss,ask,RINGN*4,3            ; u32 file. Never overtakes itself: inflight <= RINGN
.zerofill __DATA,__bss,ask_tail,8,3             ; written by the game
.zerofill __DATA,__bss,got,RINGN*16,3           ; {u32 file, PCM* or NULL}
.zerofill __DATA,__bss,got_tail,8,3             ; written by the loader
.zerofill __DATA,__bss,got_head,8,3
.zerofill __DATA,__bss,pend,PENDN*PD_SIZE,3
.zerofill __DATA,__bss,npend,4,2
; Streams and steered sounds
.zerofill __DATA,__bss,streams,STREAM_VOICES*SM_SIZE,3
.zerofill __DATA,__bss,nstreams,4,2             ; with SM_GAME
.zerofill __DATA,__bss,hns,NUM_CTLS*HN_SIZE,3
.zerofill __DATA,__bss,hn_top,4,2               ; those from here on are free
.zerofill __DATA,__bss,hn_wait,4,2              ; 1: some may wait for a file of the cache
.zerofill __DATA,__bss,seen_tick,4,2
; Music, ambience, songs
.zerofill __DATA,__bss,ba,BA_SIZE,3
.zerofill __DATA,__bss,ba_key,8,3               ; dimension and biome of `ba`, + 1, 0 = none
.zerofill __DATA,__bss,amb,AM_SIZE,3
.zerofill __DATA,__bss,songs,SONGS*16,3         ; {i32 x, y, z, u32 handle}
.zerofill __DATA,__bss,rain_time,4,2
.zerofill __DATA,__bss,fixed_ids,NFIXED*4,2     ; i32
.globl _se_worlds
.zerofill __DATA,__common,_se_worlds,4,2        ; u32 calls of _se_stop_all: sewalk.s begins anew
.globl _se_song_fn
.zerofill __DATA,__common,_se_song_fn,8,3       ; (w0 song number) -> cstr "minecraft:cat" or NULL. 0: the pack's order

.section __DATA,__data
.p2align 3
max_bytes: .quad CACHE_BYTES
max_files: .long CACHE_FILES
music:                                          ; MM
    .zero 32
    .long 100
    .float 1.0
    .long -1, 0
volumes:                                        ; the player's settings
.rept NUM_CATS
    .float 1.0
.endr
finals:                                         ; with master in them
.rept NUM_CATS
    .float 1.0
.endr

; f32 s\r = the constant with these bits
.macro FBITS r, bits
    MOV32 w16, \bits
    fmov s\r, w16
.endm
; x\d = record number w\n of \size bytes in the array x\base
.macro AT d, base, n, size
    mov w16, #\size
    umaddl x\d, w\n, w16, x\base
.endm
; stat \f += 1
.macro COUNT f
    ADR x16, _se_stats
    ldr w17, [x16, #\f]
    add w17, w17, #1
    str w17, [x16, #\f]
.endm

; ---------------------------------------------------------------- start and stop

; _se_init() -> events with at least one file (also a streamed one), 0 = there is no sound. After _audio_init, _assets_open and
; _pack_open. Takes about 3 ms.
FN _se_init
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _assets_dir
    ldp x29, x30, [sp], #16
    ; falls through

; _se_init_dir(cstr minecraft_dir) -> the same, for this folder
FN _se_init_dir
    ENTER 1104
.set SI_REC, 1024                   ; {hash, size} of sounds.json
.set SI_LEN, 1056
    mov x19, x0
    ADR x9, on
    ldr w9, [x9]
    cbnz w9, 90f
    cbz x19, 80f
    bl _audio_enabled
    cbz w0, 80f
    mov x0, x19
    bl _strlen
    cmp x0, #900
    b.hs 80f
    add x2, x0, #1
    ADR x0, folder
    mov x1, x19
    bl _memmove                     ; _se_reload gives the same
    add x1, sp, #SI_LEN
    str xzr, [x1]
    mov w0, #SEC_SOUNDS
    bl _pack_sec
    cbz x0, 80f
    mov x26, x0                     ; the events' names
    ldr x27, [sp, #SI_LEN]
    lsr x27, x27, #2
    cbz x27, 80f
    ADR x9, nevents
    str w27, [x9]
    ADR x9, nreg
    str w27, [x9]

    ; The index, and in it sounds.json
    str x19, [sp]
    add x0, sp, #32
    mov x1, #992
    CSTR x2, "%s/assets/indexes/36.json"
    bl _snprintf
    add x0, sp, #32
    MOV32 x1, MAX_INDEX
    add x2, sp, #SI_LEN
    bl _sounds_file
    cbz x0, 80f
    mov x21, x0
    ldr x22, [sp, #SI_LEN]
    add x2, sp, #SI_REC
    stp xzr, xzr, [x2]
    str xzr, [x2, #16]
    mov x1, x22
    ADR x3, find_json
    MOV32 w4, MAX_JSON
    bl _sounds_index
    ldr w2, [sp, #SI_REC+FL_BYTES]
    cbz w2, 70f
    mov w24, w2
    mov x0, x19
    add x1, sp, #SI_REC
    bl _sounds_object
    cbz x0, 70f
    ADR x9, layers
    stp x0, x24, [x9]
    str xzr, [x9, #LY_NS]
    ADR x9, nlayers
    mov w10, #1
    str w10, [x9]
    bl _rp_active
    mov w23, w0                     ; are there resource packs?
    cbz w0, 1f
    bl pack_layers

    ; Every entry and every file has at least one string: that bounds the tables. Pages that stay
    ; untouched cost nothing.
1:  ADR x12, layers
    ADR x13, nlayers
    ldr w13, [x13]
    mov w25, #2
2:  ldp x9, x10, [x12], #LY_SIZE
1:  ldrb w11, [x9], #1
    cmp w11, #'"'
    cinc w25, w25, eq
    subs x10, x10, #1
    b.ne 1b
    subs w13, w13, #1
    b.ne 2b
    lsr w25, w25, #1
    mov x0, x27
    cbz w23, 1f
    mov w0, w25
    bl custom_open
    cbz w0, 60f
    add x0, x27, x25
1:  mov x1, #EV_SIZE
    bl _calloc
    ADR x9, events
    str x0, [x9]
    cbz x0, 60f
    mov x0, x25
    mov x1, #VR_SIZE
    bl _calloc
    ADR x9, variants
    str x0, [x9]
    cbz x0, 60f
    mov x0, x25
    mov x1, #FL_SIZE
    bl _calloc
    ADR x9, fls
    str x0, [x9]
    cbz x0, 60f
    mov x0, x25
    mov x1, #16
    bl _calloc
    ADR x9, nametab
    str x0, [x9]
    cbz x0, 60f
    clz w9, w25
    mov w10, #32+1
    sub w9, w10, w9
    mov x10, #1
    lsl x0, x10, x9                 ; the power of two at 2 to 4 times the files
    sub w9, w0, #1
    ADR x10, names_mask
    str w9, [x10]
    mov x1, #4
    bl _calloc
    ADR x9, names
    str x0, [x9]
    cbz x0, 60f

    ADR x9, layers
    ldp x0, x1, [x9]
    mov x2, #0
    bl parse_events
    cbz w0, 60f
    cbz w23, 1f
    mov w0, w25
    bl add_layers
    ADR x9, nevents
    ldr w27, [x9]
1:  mov x0, x21
    mov x1, x22
    mov x2, #0
    ADR x3, find_sound
    MOV32 w4, MAX_OBJECT
    bl _sounds_index
    cbz w23, 1f
    bl pack_files
1:  bl layers_free
    mov x0, x21
    bl _free
.irp v, names, nametab
    ADR x9, \v
    ldr x0, [x9]
    str xzr, [x9]
    bl _free
.endr
    ; Give back what the tables do not need
.macro TRIM table, count, size
    ADR x19, \table
    ADR x9, \count
    ldr w9, [x9]
    mov w10, #\size
    umull x1, w9, w10
    cbz x1, 1f
    ldr x0, [x19]
    bl _realloc
    cbz x0, 1f
    str x0, [x19]
1:
.endm
    TRIM variants, nvariants, VR_SIZE
    TRIM fls, nfiles, FL_SIZE

    ; Weights and categories
    mov w28, #0
    mov w20, #0
2:  mov w0, w20
    bl weigh
    cmp w0, #0
    cinc w28, w28, ne
    ADR x9, nreg
    ldr w9, [x9]
    subs w9, w20, w9
    b.hs 3f
    ldr w0, [x26, x20, lsl #2]
    bl _pack_str
    b 4f
3:  ADR x10, customs
    ldr x10, [x10]
    ldr x0, [x10, w9, uxtw #3]
4:  bl category
    ADR x9, events
    ldr x9, [x9]
    add x9, x9, x20, lsl #4
    strb w0, [x9, #EV_CAT]
    add w20, w20, #1
    cmp w20, w27
    b.lo 2b
    ADR x9, playable
    str w28, [x9]

    ; Ids for blocks and level events
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    ADR x9, blocks
    str x0, [x9]
    CSTR x0, "minecraft:block_entity_type"
    CSTR x1, "minecraft:vault"
    bl _reg_find
    ADR x9, vault_type
    str w0, [x9]
    CSTR x0, "minecraft:suspicious_sand"
    bl _blk_find
    ADR x9, sus_sand
    str w0, [x9]
    CSTR x0, "minecraft:suspicious_gravel"
    bl _blk_find
    ADR x9, sus_gravel
    str w0, [x9]
    ADR x19, level_rows
    ADR x20, level_ids
    ADR x21, level_end
3:  ldr x0, [x19, #8]
    bl _snd_find
    str w0, [x20], #4
    add x19, x19, #16
    cmp x19, x21
    b.lo 3b

    ADR x19, fixed_rows
    ADR x20, fixed_ids
    mov w21, #NFIXED
4:  ldr x0, [x19], #8
    bl _snd_find
    str w0, [x20], #4
    subs w21, w21, #1
    b.ne 4b

    bl _rt_time_ns
    bl _se_seed

    ; The loader
    mov x0, #0
    bl _dispatch_semaphore_create
    ADR x9, wake
    str x0, [x9]
    cbz x0, 65f
    ADR x9, quit
    str wzr, [x9]
    ADR x0, loader_thread
    mov x1, #0
    ADR x2, loader
    mov x3, #0
    bl _pthread_create
    cbnz w0, 65f
    ADR x9, on
    mov w10, #1
    str w10, [x9]
    ; "preload" entries, as far as they fit into the ring
    ADR x9, nevents
    ldr w20, [x9]
4:  sub w0, w20, #1
    mov w1, #VRF_PRELOAD
    bl warm
    subs w20, w20, #1
    b.ne 4b
    b 90f

60: bl layers_free
70: mov x0, x21
    bl _free
65: bl release
80: mov w0, #0
    b 99f
90: ADR x9, playable
    ldr w0, [x9]
99: LEAVE

; ---- Resource packs. A pack's sounds.json adds to the events below it or begins them anew, its files stand in for the
; game's or are new ones, and its name spaces bring events of their own: crates/horizon-client-render/src/sound_events.rs

; pack_layers(): the packs' sounds.json behind the game's in `layers`
.p2align 2
pack_layers:
    ENTER RP_SPACES*8+16
.set PL_LEN, RP_SPACES*8
    CSTR x0, "assets/minecraft/sounds.json"
    bl _rp_hides
    cbz w0, 1f
    ADR x9, layers                  ; the game's own is filtered out
    ldr x9, [x9]
    mov w10, #0x7d7b                ; {}. The real one is longer
    strh w10, [x9]
    strb wzr, [x9, #2]
    mov x10, #2
    ADR x9, layers
    str x10, [x9, #LY_LEN]
1:  CSTR x0, "sounds.json"
    mov x1, sp
    bl _rp_spaces
    mov w19, w0
    mov w20, #0
2:  cmp w20, w19
    b.hs 9f
    ldr x21, [sp, w20, uxtw #3]
    add w20, w20, #1
    mov x0, x21
    bl _rp_layers
    mov w22, w0
    mov w23, #1
3:  cmp w23, w22
    b.hs 7f
    ADR x24, nlayers
    ldr w25, [x24]
    cmp w25, #MAX_LAYERS
    b.hs 7f
    mov x0, x21
    mov w1, w23
    add x2, sp, #PL_LEN
    bl _rp_layer
    add w23, w23, #1
    cbz x0, 3b
    mov x26, x0
    ldr x27, [sp, #PL_LEN]
    cbz x27, 5f
    MOV32 w9, MAX_JSON
    cmp x27, x9
    b.hi 5f
    add x0, x21, #7                 ; "assets/"
    mov w1, #'/'
    bl _strchr
    sub x1, x0, x21
    sub x1, x1, #7
    add x0, x21, #7
    bl _strndup
    mov x28, x0
    cbz x0, 5f
    CSTR x1, "minecraft"
    bl _strcmp
    cbnz w0, 4f
    mov x0, x28
    bl _free
    mov x28, #0
4:  ADR x9, layers
    mov w10, #LY_SIZE
    umaddl x9, w25, w10, x9
    stp x26, x27, [x9]
    str x28, [x9, #LY_NS]
    add w25, w25, #1
    str w25, [x24]
    b 3b
5:  mov x0, x26
    bl _free
    b 3b
7:  mov x0, x21
    bl _free
    b 2b
9:  LEAVE

; layers_free()
.p2align 2
layers_free:
    ENTER
    ADR x19, layers
    ADR x20, nlayers
    ldr w21, [x20]
    str wzr, [x20]
1:  cbz w21, 9f
    ldr x0, [x19, #LY_TEXT]
    bl _free
    ldr x0, [x19, #LY_NS]
    bl _free
    add x19, x19, #LY_SIZE
    sub w21, w21, #1
    b 1b
9:  LEAVE

; custom_open(w0 how many events of their own the packs can have) -> 1, or 0 without memory
.p2align 2
custom_open:
    ENTER
    mov w19, w0
    mov w0, w0
    mov x1, #8
    bl _calloc
    ADR x9, customs
    str x0, [x9]
    cbz x0, 9f
    clz w9, w19
    mov w10, #32+1
    sub w9, w10, w9
    mov x10, #1
    lsl x0, x10, x9
    sub w9, w0, #1
    ADR x10, custom_mask
    str w9, [x10]
    mov x1, #4
    bl _calloc
    ADR x9, custom_tab
    str x0, [x9]
    cbz x0, 9f
    ADR x9, custom_room
    str w19, [x9]
    mov w0, #1
9:  LEAVE

; custom_find(cstr with its name space, w1 1 to add it) -> event id or -1
.p2align 2
custom_find:
    ENTER
    mov x19, x0
    mov w20, w1
    ADR x9, custom_room
    ldr w21, [x9]
    cbz w21, 8f
    bl _strlen
    mov x1, x0
    mov x0, x19
    bl _rt_hash64
    eor x22, x0, x0, lsr #32
    ADR x9, custom_mask
    ldr w23, [x9]
    ADR x9, custom_tab
    ldr x24, [x9]
    ADR x9, customs
    ldr x25, [x9]
1:  and w22, w22, w23
    ldr w26, [x24, w22, uxtw #2]
    cbz w26, 2f
    sub w26, w26, #1
    ldr x0, [x25, w26, uxtw #3]
    mov x1, x19
    bl _strcmp
    cbz w0, 7f
    add w22, w22, #1
    b 1b
2:  cbz w20, 8f
    ADR x27, ncustom
    ldr w26, [x27]
    cmp w26, w21
    b.hs 8f
    mov x0, x19
    bl _strdup
    cbz x0, 8f
    str x0, [x25, w26, uxtw #3]
    add w9, w26, #1
    str w9, [x27]
    str w9, [x24, w22, uxtw #2]
    ADR x10, nevents
    ldr w9, [x10]
    add w9, w9, #1
    str w9, [x10]
7:  ADR x9, nreg
    ldr w9, [x9]
    add w0, w9, w26
    b 9f
8:  mov w0, #-1
9:  LEAVE

; add_layers(w0 entries a file can have at most): the packs' files over the game's
.p2align 2
add_layers:
    ENTER
    mov w19, w0
    ADR x9, nreg
    ldr w9, [x9]
    add w20, w9, w19                ; room for events
    mov w21, #1
    ADR x22, layers+LY_SIZE
1:  ADR x9, nlayers
    ldr w9, [x9]
    cmp w21, w9
    b.hs 9f
    mov x0, x20
    mov x1, #EV_SIZE
    bl _calloc
    mov x23, x0
    mov x0, x19
    mov x1, #VR_SIZE
    bl _calloc
    mov x24, x0
    cbz x23, 5f
    cbz x24, 5f
    ; parse_events writes into `events` and `variants`
    ADR x25, events
    ldr x26, [x25]
    ADR x27, variants
    ldr x28, [x27]
    str x23, [x25]
    str x24, [x27]
    ldp x0, x1, [x22]
    ldr x2, [x22, #LY_NS]
    bl parse_events
    str x26, [x25]
    str x28, [x27]
    cbz w0, 5f                      ; broken: none of it counts
    mov x0, x23
    mov x1, x24
    bl merge
5:  mov x0, x23
    bl _free
    mov x0, x24
    bl _free
    add x22, x22, #LY_SIZE
    add w21, w21, #1
    b 1b
9:  LEAVE

; merge(EV *new, VR *new): one file's events into `events` and `variants`
.p2align 2
merge:
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x9, events
    ldr x21, [x9]
    ADR x9, nevents
    ldr w22, [x9]
    mov x23, #0                     ; first how many entries
    mov w9, #0
1:  add x10, x21, x9, lsl #4
    add x11, x19, x9, lsl #4
    ldr w12, [x10, #EV_COUNT]
    ldp w13, w14, [x11, #EV_COUNT]
    tst w14, #EVR_NEW
    csel w12, wzr, w12, ne
    add x23, x23, w12, uxtw
    add x23, x23, w13, uxtw
    add w9, w9, #1
    cmp w9, w22
    b.lo 1b
    MOV32 w9, MAX_VARIANTS
    cmp x23, x9
    b.hi 9f
    add x0, x23, #1
    mov x1, #VR_SIZE
    bl _calloc
    cbz x0, 9f
    mov x24, x0
    ADR x25, variants
    ldr x26, [x25]                  ; the old ones
    str x24, [x25]
    mov w27, #0                     ; next entry
    mov w28, #0
2:  add x9, x21, x28, lsl #4
    ldp w10, w23, [x9, #EV_FIRST]
    add x11, x19, x28, lsl #4
    ldr w12, [x11, #EV_TOTAL]
    tst w12, #EVR_NEW
    csel w23, wzr, w23, ne
    str w27, [x9, #EV_FIRST]
    mov w12, #VR_SIZE
    umaddl x1, w10, w12, x26
    umaddl x0, w27, w12, x24
    umull x2, w23, w12
    add w27, w27, w23
    bl _memcpy
    add x11, x19, x28, lsl #4
    ldp w10, w9, [x11, #EV_FIRST]
    add w23, w23, w9
    mov w12, #VR_SIZE
    umaddl x1, w10, w12, x20
    umaddl x0, w27, w12, x24
    umull x2, w9, w12
    add w27, w27, w9
    bl _memcpy
    add x9, x21, x28, lsl #4
    str w23, [x9, #EV_COUNT]
    add w28, w28, #1
    cmp w28, w22
    b.lo 2b
    ADR x9, nvariants
    str w27, [x9]
    mov x0, x26
    bl _free
9:  LEAVE

; pack_files(): which files the packs have. Before `nametab` goes
.p2align 2
pack_files:
    ENTER 1040
    ADR x9, nametab
    ldr x19, [x9]
    ADR x9, fls
    ldr x20, [x9]
    ADR x9, nfiles
    ldr w21, [x9]
1:  cbz w21, 9f
    ldp x22, x23, [x19], #16        ; "dig/stone1" or "space:dig/stone1", not ended
    cmp x23, #900
    b.hs 5f
    mov x0, x22
    mov w1, #':'
    mov x2, x23
    bl _memchr
    CSTR x24, "minecraft"
    mov x25, #9
    cbz x0, 2f
    mov x24, x22
    sub x25, x0, x22
    add x22, x0, #1
    sub x23, x23, x25
    sub x23, x23, #1
2:  stp x25, x24, [sp]
    stp x23, x22, [sp, #16]
    add x0, sp, #32
    mov x1, #1000
    CSTR x2, "assets/%.*s/sounds/%.*s.ogg"
    bl _snprintf
    add x0, sp, #32
    bl _rp_layers
    cmp w0, #1
    b.ls 3f
    add x0, sp, #32
    bl _strdup
    cbz x0, 5f
    str x0, [x20, #FL_PATH]
    mov w9, #-1
    str w9, [x20, #FL_BYTES]
    b 5f
3:  ldr w9, [x20, #FL_BYTES]
    cbz w9, 5f
    add x0, sp, #32
    bl _rp_hides
    cbz w0, 5f
    str wzr, [x20, #FL_BYTES]
5:  add x20, x20, #FL_SIZE
    sub w21, w21, #1
    b 1b
9:  LEAVE

; file_open(DS*, w1 file, w2 most bytes) -> as _sounds_open. Loader thread
.p2align 2
file_open:
    ENTER 16
    mov x19, x0
    mov w20, w2
    ADR x9, fls
    ldr x9, [x9]
    AT 2, 9, 1, FL_SIZE
    ldr w3, [x2, #FL_BYTES]
    cmn w3, #1
    b.eq 1f
    cmp w3, w20
    b.hi 8f
    ADR x1, folder
    bl _sounds_open
    b 9f
1:  ldr x0, [x2, #FL_PATH]
    mov x1, sp
    bl _rp_over
    cbz x0, 8f
    mov x1, x0
    mov x0, x19
    ldr x2, [sp]
    cmp x2, x20
    b.hi 2f
    bl _sounds_open_mem
    b 9f
2:  mov x0, x1
    bl _free
8:  mov w0, #0
9:  LEAVE

; _se_find(cstr event) -> its id, or -1: as _snd_find, and also the events that only resource packs have, which a server or
; /playsound can name. Good until the next _se_reload. Main thread
FN _se_find
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _strlen
    mov x1, x0
    ldr x0, [sp, #16]
    mov x2, #0
    mov w3, #0
    bl event_find
    tbz w0, #31, 1f
    ldr x0, [sp, #16]               ; without sound files too
    bl _snd_find
1:  ldp x29, x30, [sp], #32
    ret

; _se_reload(): after other resource packs came. Ends all sounds, as the game does then. Main thread
FN _se_reload
    ENTER
    ADR x9, on
    ldr w9, [x9]
    cbz w9, 9f
    bl _se_stop_all
    mov w19, #60                    ; the mixer fades them out before it lets go of what it reads
1:  bl being_read
    cbz w0, 2f
    mov w0, #5000
    bl _usleep
    subs w19, w19, #1
    b.ne 1b
2:  bl _se_shutdown
    ADR x0, folder
    bl _se_init_dir
9:  LEAVE

; being_read() -> w0 1 while a voice reads a sound. Leaf
.p2align 2
being_read:
    ADR x9, _se_stats
    ldr w9, [x9, #SS_FILES]
    ADR x10, cached
    ADR x11, fls
    ldr x11, [x11]
1:  cbz w9, 2f
    sub w9, w9, #1
    ldr w12, [x10, w9, uxtw #2]
    AT 12, 11, 12, FL_SIZE
    ldr x12, [x12, #FL_PCM]
    ldr w13, [x12, #PC_STARTED]
    add x12, x12, #PC_DONE
    ldar w12, [x12]
    cmp w12, w13
    b.eq 1b
    mov w0, #1
    ret
2:  ADR x9, streams
    mov w10, #STREAM_VOICES
3:  ldr w11, [x9, #SM_GAME]         ; its ring is there once it has a voice
    cmp w11, #2
    b.ne 4f
    ldr x12, [x9, #SM_PCM]
    ldr w13, [x12, #PC_STARTED]
    add x12, x12, #PC_DONE
    ldar w12, [x12]
    cmp w12, w13
    b.ne 5f
4:  add x9, x9, #SM_SIZE
    subs w10, w10, #1
    b.ne 3b
    mov w0, #0
    ret
5:  mov w0, #1
    ret

; Without respack.s there are no packs
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
se_filler:
    nop
.irp f, _rp_active, _rp_spaces, _rp_layers, _rp_layer, _rp_hides, _rp_over
.globl \f
.weak_definition \f
\f:
.endr
    mov x0, #0
    mov w1, #1
    ret
.text

; release(): frees the tables
.p2align 2
release:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl pack_release
.irp v, events, variants, fls, names, nametab, customs, custom_tab
    ADR x9, \v
    ldr x0, [x9]
    str xzr, [x9]
    bl _free
.endr
.irp v, custom_room, ncustom
    ADR x9, \v
    str wzr, [x9]
.endr
    ADR x9, wake
    ldr x0, [x9]
    str xzr, [x9]
    cbz x0, 1f
    bl _dispatch_release
1:  ADR x9, nevents
    str wzr, [x9]
    ADR x9, nfiles
    str wzr, [x9]
    ADR x9, playable
    str wzr, [x9]
    ldp x29, x30, [sp], #16
    ret

; pack_release(): what resource packs brought
.p2align 2
pack_release:
    ENTER
    ADR x9, custom_room
    ldr w9, [x9]
    cbz w9, 9f
    ADR x9, fls
    ldr x19, [x9]
    ADR x9, nfiles
    ldr w20, [x9]
    cbz x19, 3f
1:  cbz w20, 3f
    ldr w9, [x19, #FL_BYTES]
    cmn w9, #1
    b.ne 2f
    ldr x0, [x19, #FL_PATH]
    bl _free
2:  add x19, x19, #FL_SIZE
    sub w20, w20, #1
    b 1b
3:  ADR x9, customs
    ldr x19, [x9]
    ADR x9, ncustom
    ldr w20, [x9]
4:  cbz w20, 9f
    ldr x0, [x19], #8
    bl _free
    sub w20, w20, #1
    b 4b
9:  LEAVE

; _se_shutdown(): stops all sounds and the loader and forgets everything. Not needed before the game exits.
; Samples a voice still reads are left behind.
FN _se_shutdown
    ENTER
    ADR x19, on
    ldr w9, [x19]
    cbz w9, 9f
    str wzr, [x19]
    bl _se_stop_all
    ADR x9, quit
    mov w10, #1
    stlr w10, [x9]
    ADR x9, wake
    ldr x0, [x9]
    bl _dispatch_semaphore_signal
    ADR x9, loader_thread
    ldr x0, [x9]
    mov x1, #0
    bl _pthread_join
    ; What the loader finished
    ADR x19, got_head
    ADR x20, got_tail
1:  ldr x9, [x19]
    ldar x10, [x20]
    cmp x9, x10
    b.eq 2f
    add x10, x9, #1
    str x10, [x19]
    and x9, x9, #RINGN-1
    ADR x10, got
    add x10, x10, x9, lsl #4
    ldr x0, [x10, #8]
    bl _free
    b 1b
2:  bl evict
    cbnz w0, 2b
    bl streams_close
    ADR x9, _se_stats
    str wzr, [x9, #SS_FILES]
    str xzr, [x9, #SS_BYTES]
    ADR x9, inflight
    str wzr, [x9]
    str xzr, [x19]
    str xzr, [x20]
    ADR x9, ask_tail
    str xzr, [x9]
    bl release
9:  LEAVE

; _se_seed(x0): seeds the random choices, for tests
FN _se_seed
    ENTER
    mov x19, x0
    mov x1, x0
    ADR x0, pick_lr
    bl _lr_seed
.irp v, level_lr, music, amb        ; the generators are the first field of the last two
    mov x1, x19
    ADR x0, \v
    bl _lr_seed
.endr
    LEAVE

; _se_cache(x0 bytes, w1 files): limits of the cache, 8 MB and 1024 to begin with. More than 1024 files
; count as 1024. Applies when the next file comes in.
FN _se_cache
    mov w9, #CACHE_FILES
    cmp w1, w9
    csel w1, w1, w9, lo
    ADR x9, max_bytes
    str x0, [x9]
    ADR x9, max_files
    str w1, [x9]
    ret

; ---------------------------------------------------------------- sounds.json

; find_json(x0 key, x1 length, x2 record), for _sounds_index
.p2align 2
find_json:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x2, [sp, #16]
    cmp x1, #21
    b.ne 1f
    CSTR x1, "minecraft/sounds.json"
    mov x2, #21
    bl _memcmp
    cbnz w0, 1f
    ldr x0, [sp, #16]
    b 2f
1:  mov x0, #0
2:  ldp x29, x30, [sp], #32
    ret

; find_sound(x0 key, x1 length), for _sounds_index -> FL of minecraft/sounds/<name>.ogg or NULL
.p2align 2
find_sound:
    ENTER
    mov x19, x0
    subs x20, x1, #17+4
    b.ls 8f
    CSTR x1, "minecraft/sounds/"
    mov x2, #17
    bl _memcmp
    cbnz w0, 8f
    add x0, x19, #17
    ldr w9, [x0, x20]
    MOV32 w10, 0x67676f2e           ; ".ogg"
    cmp w9, w10
    b.ne 8f
    mov x1, x20
    mov w2, #0
    bl file_find
    tbnz w0, #31, 8f
    ADR x9, fls
    ldr x9, [x9]
    AT 0, 9, 0, FL_SIZE
    b 9f
8:  mov x0, #0
9:  LEAVE

; file_find(x0 name, x1 length, w2 1 to add it) -> file number or -1
.p2align 2
file_find:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    bl _rt_hash64
    eor x0, x0, x0, lsr #32
    ADR x9, names
    ldr x22, [x9]
    ADR x9, names_mask
    ldr w23, [x9]
    and w24, w0, w23
    ADR x9, nametab
    ldr x25, [x9]
1:  ldr w26, [x22, w24, uxtw #2]
    cbz w26, 3f
    sub w26, w26, #1
    add x9, x25, x26, lsl #4
    ldp x0, x10, [x9]
    cmp x10, x20
    b.ne 2f
    mov x1, x19
    mov x2, x20
    bl _memcmp
    cbz w0, 5f
2:  add w24, w24, #1
    and w24, w24, w23
    b 1b
3:  cbz w21, 8f
    ADR x9, nfiles
    ldr w26, [x9]
    add w10, w26, #1
    str w10, [x9]
    str w10, [x22, w24, uxtw #2]
    add x9, x25, x26, lsl #4
    stp x19, x20, [x9]
5:  mov w0, w26
    b 9f
8:  mov w0, #-1
9:  LEAVE

; event_find(x0 name, x1 length, x2 cstr name space or NULL, w3 1 to add it while packs are read) -> event id or -1. A name
; with a name space of its own keeps it; without one, and with x2 = NULL, it is minecraft's.
.p2align 2
event_find:
    ENTER 512
    cmp x1, #240
    b.hs 8f
    mov x19, x0
    mov x20, x1
    mov x22, x2
    mov w23, w3
    mov w1, #':'
    mov x2, x20
    bl _memchr
    mov x21, sp
    cbnz x0, 1f
    CSTR x9, "minecraft"
    cmp x22, #0
    csel x22, x9, x22, eq
    mov x0, x22
    bl _strlen
    cmp x0, #240
    b.hs 8f
    mov x24, x0
    mov x2, x0
    mov x1, x22
    mov x0, sp
    bl _memcpy
    add x21, sp, x24
    mov w9, #':'
    strb w9, [x21], #1
1:  mov x0, x21
    mov x1, x19
    mov x2, x20
    bl _memcpy
    strb wzr, [x21, x20]
    mov x0, sp
    bl _snd_find
    ADR x9, nreg
    ldr w9, [x9]
    cmp w0, w9
    b.lo 9f
    mov x0, sp
    mov w1, w23
    bl custom_find
    b 9f
8:  mov w0, #-1
9:  LEAVE

; parse_events(x0 text, x1 length, x2 cstr name space or NULL) -> 1, or 0 when something is wrong with it: then none of it counts, as in
; vanilla. The text has a 0 behind it. Reads
; {"<event>": {"sounds": ["<file>", {"name": "<file or event>", "volume": 0.5, ...}, ...], ...}, ...}
.p2align 2
parse_events:
.set PE_NAME, 0                     ; of one sound, and its length
.set PE_KEY, 16                     ; a key and its length
.set PE_SAVE, 32
.macro KEYIS text, len, target      ; the key at PE_KEY
    ldr x1, [sp, #PE_KEY+8]
    cmp x1, #\len
    b.ne 1f
    ldr x0, [sp, #PE_KEY]
    CSTR x1, "\text"
    mov x2, #\len
    bl _memcmp
    cbz w0, \target
1:
.endm
    ENTER 48
    mov x19, x0
    add x20, x0, x1
    mov x28, x2
    ADR x9, variants
    ldr x22, [x9]                   ; the next VR
    bl _sc_ws
    cmp w0, #'{'
    b.ne 80f
    add x19, x19, #1

10: bl _sc_key                      ; an event
    cbnz x0, 11f
    cbz x2, 80f
    ADR x9, variants
    ldr x9, [x9]
    sub x9, x22, x9
    mov x10, #VR_SIZE
    udiv x9, x9, x10
    ADR x10, nvariants
    str w9, [x10]
    mov w0, #1
    b 99f
11: mov x2, x28
    mov w3, #1
    bl event_find                   ; -1: checked, but not kept
    mov w21, w0
    mov w27, #EVR_HERE
    mov x23, x22                    ; its first VR
    bl _sc_ws
    cmp w0, #'{'
    b.ne 80f
    add x19, x19, #1

20: bl _sc_key                      ; a member of the event
    cbnz x0, 21f
    cbz x2, 80f
    tbnz w21, #31, 29f
    ADR x9, events
    ldr x9, [x9]
    add x9, x9, w21, uxtw #4
    ADR x10, variants
    ldr x10, [x10]
    mov w12, #VR_SIZE
    sub x11, x23, x10
    udiv x11, x11, x12
    sub x13, x22, x23
    udiv x13, x13, x12
    stp w11, w13, [x9, #EV_FIRST]
    str w27, [x9, #EV_TOTAL]        ; until `weigh`
    b 10b
29: mov x22, x23
    b 10b
21: stp x0, x1, [sp, #PE_KEY]
    KEYIS "sounds", 6, 30f
    KEYIS "subtitle", 8, 23f
    KEYIS "replace", 7, 24f
22: bl _sc_skip
    cbnz w0, 20b
    b 80f
23: bl _sc_ws
    mov w9, #'n'
    cmp w0, #'"'
    ccmp w0, w9, #4, ne
    b.eq 22b
    b 80f
24: bl _sc_ws                       ; true or "true"
    mov w27, #EVR_HERE
    ldrb w9, [x19, #1]              ; the text ends in a 0
    cmp w0, #'t'
    b.eq 25f
    cmp w0, #'"'
    b.ne 22b
    cmp w9, #'t'
    b.ne 22b
25: mov w27, #EVR_HERE|EVR_NEW
    b 22b

30: mov x22, x23                    ; the list. Of two the last counts.
    bl _sc_ws
    cmp w0, #'['
    b.ne 80f
    add x19, x19, #1
31: bl _sc_ws
    cmp w0, #']'
    b.eq 39f
    cmp w0, #','
    b.ne 32f
    add x19, x19, #1
    b 31b
39: add x19, x19, #1
    b 20b

32: str xzr, [sp, #PE_NAME]
    mov w9, #1
    mov w10, #16
    stp wzr, wzr, [x22]
    stp w9, w10, [x22, #VR_WEIGHT]
    fmov s0, #1.0
    stp s0, s0, [x22, #VR_VOL]
    cmp w0, #'"'
    b.ne 33f
    bl _sc_str
    cbz x0, 80f
    stp x0, x1, [sp, #PE_NAME]
    b 60f
33: cmp w0, #'{'
    b.ne 80f
    add x19, x19, #1
40: bl _sc_key                      ; a member of the sound
    cbnz x0, 41f
    cbz x2, 80f
    b 60f
41: stp x0, x1, [sp, #PE_KEY]
    bl _sc_ws
    mov w24, w0                     ; the value's first character
    mov x25, x19                    ; its text, up to x19
    bl _sc_skip
    cbz w0, 80f
    KEYIS "name", 4, 50f
    KEYIS "volume", 6, 51f
    KEYIS "pitch", 5, 52f
    KEYIS "weight", 6, 53f
    KEYIS "attenuation_distance", 20, 54f
    KEYIS "stream", 6, 55f
    KEYIS "preload", 7, 56f
    KEYIS "type", 4, 57f
    b 40b
50: cmp w24, #'"'
    b.ne 80f
    add x0, x25, #1
    sub x1, x19, x0
    sub x1, x1, #1
    stp x0, x1, [sp, #PE_NAME]
    b 40b
51: mov x26, #VR_VOL
    b 1f
52: mov x26, #VR_PITCH
1:  bl 70f
    cbz w0, 40b
    fcvt s0, d0
    str s0, [x22, x26]
    b 40b
53: mov x26, #VR_WEIGHT
    b 1f
54: mov x26, #VR_ATT
1:  bl 70f
    cbz w0, 40b
    fcvtzs w9, d0
    str w9, [x22, x26]
    b 40b
55: mov w9, #VRF_STREAM
    b 1f
56: mov w9, #VRF_PRELOAD
1:  ldr w10, [x22, #VR_FLAGS]
    bic w10, w10, w9
    orr w9, w10, w9
    cmp w24, #'t'
    csel w9, w9, w10, eq
    str w9, [x22, #VR_FLAGS]
    b 40b
57: sub x9, x19, x25
    ldr w10, [x25]                  ; the text ends in a 0 and more follows a value, so this is inside
    ldr w11, [x22, #VR_FLAGS]
    cmp x9, #6
    b.eq 58f
    cmp x9, #7
    b.ne 80f
    ldrb w12, [x25, #4]
    ldrh w13, [x25, #5]
    MOV32 w14, 0x65766522           ; "eve
    cmp w10, w14
    mov w14, #'n'
    ccmp w12, w14, #0, eq
    mov w14, #0x2274                ; t"
    ccmp w13, w14, #0, eq
    b.ne 80f
    orr w11, w11, #VRF_EVENT
    str w11, [x22, #VR_FLAGS]
    b 40b
58: ldrh w12, [x25, #4]
    MOV32 w14, 0x6c696622           ; "fil
    cmp w10, w14
    mov w14, #0x2265                ; e"
    ccmp w12, w14, #0, eq
    b.ne 80f
    and w11, w11, #~VRF_EVENT
    str w11, [x22, #VR_FLAGS]
    b 40b

60: ldp x0, x1, [sp, #PE_NAME]      ; the sound is complete
    cbz x0, 80f
    ldp s0, s1, [x22, #VR_VOL]
    movi d2, #0
    fcmp s0, s2
    fccmp s1, s2, #4, gt
    b.le 80f
    b.vs 80f
    ldr w9, [x22, #VR_WEIGHT]
    cmp w9, #0
    b.le 80f
    mov w10, #0x100000              ; keeps the sums far from an overflow
    cmp w9, w10
    csel w9, w9, w10, lo
    str w9, [x22, #VR_WEIGHT]
    ldr w9, [x22, #VR_FLAGS]
    tbz w9, #0, 61f
    mov x2, #0
    mov w3, #1
    bl event_find
    b 64f
61: cmp x1, #10                     ; a file. "minecraft:" may be left out, other namespaces have no files
    b.ls 62f
    stp x0, x1, [sp, #PE_SAVE]
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _memcmp
    mov w9, w0
    ldp x0, x1, [sp, #PE_SAVE]
    cbnz w9, 62f
    add x0, x0, #10
    sub x1, x1, #10
62: mov w2, #1
    cbz x1, 63f
    bl file_find                    ; another namespace keeps its colon, which no file has
    b 64f
63: mov w0, #-1
64: str w0, [x22, #VR_REF]
    add x22, x22, #VR_SIZE
    b 31b

70: mov w0, #0                      ; number at x25 -> d0, w0 = 1. Anything else: w0 = 0
    cmp w24, #'-'
    b.eq 71f
    sub w9, w24, #'0'
    cmp w9, #9
    b.hi 72f
71: str x30, [sp, #PE_SAVE]
    mov x0, x25
    mov x1, #0
    bl _strtod                      ; stops at the latest at the 0 behind the text
    ldr x30, [sp, #PE_SAVE]
    mov w0, #1
72: ret

80: mov w0, #0
99: LEAVE

; weigh(w0 event) -> its total weight. Files that are not there count nothing, a reference as much as its
; event, and one that leads back to where it came from nothing.
.p2align 2
weigh:
    ENTER
    ADR x9, events
    ldr x9, [x9]
    add x19, x9, w0, uxtw #4
    ldrb w9, [x19, #EV_MARK]
    cmp w9, #2
    b.eq 8f
    cbnz w9, 7f
    mov w9, #1
    strb w9, [x19, #EV_MARK]
    ldp w20, w21, [x19, #EV_FIRST]
    ADR x9, variants
    ldr x9, [x9]
    mov w10, #VR_SIZE
    umaddl x20, w20, w10, x9
    mov w22, #0
1:  cbz w21, 5f
    ldp w0, w9, [x20, #VR_REF]
    tbz w9, #0, 2f
    mov w9, #0
    tbnz w0, #31, 3f
    bl weigh
    mov w9, w0
    b 3f
2:  ldr w9, [x20, #VR_WEIGHT]
    tbnz w0, #31, 4f
    ADR x10, fls
    ldr x10, [x10]
    AT 10, 10, 0, FL_SIZE
    ldr w10, [x10, #FL_BYTES]
    cbnz w10, 3f
4:  mov w9, #0
3:  str w9, [x20, #VR_WEIGHT]
    MOV32 w10, 0x7fffffff
    adds w22, w22, w9
    csel w22, w10, w22, vs
    add x20, x20, #VR_SIZE
    sub w21, w21, #1
    b 1b
5:  str w22, [x19, #EV_TOTAL]
    mov w9, #2
    strb w9, [x19, #EV_MARK]
8:  ldr w0, [x19, #EV_TOTAL]
    b 9f
7:  mov w0, #0
9:  LEAVE

; ---- Categories: settings.rs sound_source ----

; category(cstr name) -> CAT_*: what an event belongs to when nobody says it. The first row that fits counts.
.p2align 2
category:
    ENTER 64
    mov x19, x0
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    cbnz w0, 1f
    add x19, x19, #10
1:  ADR x20, cat_rows
2:  ldp x1, x21, [x20], #16
    cbz x1, 5f
    ubfx x2, x21, #8, #8            ; with the final 0 when all of the name must fit
    mov x0, x19
    bl _strncmp
    cbnz w0, 2b
    and w0, w21, #0xff
    b 9f
5:  mov x0, x19
    CSTR x1, "entity."
    mov x2, #7
    bl _strncmp
    cbnz w0, 7f
    ; entity.<mob>.: is |<mob>| in the list?
    add x19, x19, #7
    mov x9, sp
    mov w10, #'|'
    strb w10, [x9], #1
    mov w11, #40
6:  ldrb w12, [x19], #1
    cmp w12, #'.'
    ccmp w12, #0, #4, ne
    csel w12, w12, w10, ne
    strb w12, [x9], #1
    cmp w12, w10
    b.eq 8f
    subs w11, w11, #1
    b.ne 6b
    mov w0, #CAT_NEUTRAL            ; longer than any in the list
    b 9f
7:  mov w0, #CAT_MASTER
    b 9f
8:  strb wzr, [x9]
    ADR x0, hostile
    mov x1, sp
    bl _strstr
    cmp x0, #0
    mov w9, #CAT_NEUTRAL
    mov w10, #CAT_HOSTILE
    csel w0, w9, w10, eq
9:  LEAVE

.section __TEXT,__cstring,cstring_literals
hostile:
    .ascii "|zombie|frostbite|shulker_bullet|skeleton|shulker|hoglin|zoglin|creaking|creeper|spider|cave_spider"
    .ascii "|enderman|ender_dragon|witch|slime|magma_cube|blaze|ghast|drowned|husk|stray|phantom|pillager"
    .ascii "|vindicator|evoker|illusioner|ravager|guardian|elder_guardian|silverfish|zombified_piglin|piglin"
    .ascii "|piglin_brute|wither_skeleton|bogged|breeze|endermite|parched|warden|zombie_villager|vex|wither"
    .asciz "|hostile|"

; {cstr, category | bytes to compare << 8}
.macro NAMED cat, text              ; exactly this name
    .section __TEXT,__cstring,cstring_literals
Lnamed\@: .asciz "\text"
Lnend\@:
    .section __DATA,__const
    .quad Lnamed\@
    .quad \cat | (Lnend\@ - Lnamed\@) << 8
.endm
.macro PREFIX cat, text             ; everything that starts with it
    .section __TEXT,__cstring,cstring_literals
Lnamed\@: .asciz "\text"
Lnend\@:
    .section __DATA,__const
    .quad Lnamed\@
    .quad \cat | (Lnend\@ - Lnamed\@ - 1) << 8
.endm
.section __DATA,__const
.p2align 3
cat_rows:
    NAMED CAT_AMBIENT, "block.potent_sulfur.noxious_gas"
.irp n, blast, blast_far, large_blast, large_blast_far, twinkle, twinkle_far
    NAMED CAT_AMBIENT, "entity.firework_rocket.\n"
.endr
    NAMED CAT_NEUTRAL, "item.bottle.fill_dragonbreath"
    NAMED CAT_BLOCKS, "item.bottle.empty"
    NAMED CAT_NEUTRAL, "item.llama_carpet.unequip"
    PREFIX CAT_RECORDS, "music_disc."
    PREFIX CAT_RECORDS, "item.goat_horn."
    NAMED CAT_BLOCKS, "item.honeycomb.wax_on"
    NAMED CAT_BLOCKS, "item.bone_meal.use"
    NAMED CAT_BLOCKS, "item.book.put"
    NAMED CAT_BLOCKS, "item.book.page_turn"
    PREFIX CAT_MUSIC, "music."
    PREFIX CAT_WEATHER, "weather."
    PREFIX CAT_WEATHER, "entity.lightning_bolt"
    PREFIX CAT_RECORDS, "block.note_block."
    PREFIX CAT_BLOCKS, "block."
    NAMED CAT_BLOCKS, "entity.generic.explode"
    PREFIX CAT_AMBIENT, "ambient."
    PREFIX CAT_UI, "ui."
    PREFIX CAT_PLAYERS, "entity.player."
    PREFIX CAT_PLAYERS, "item."
    PREFIX CAT_PLAYERS, "entity.item."
    PREFIX CAT_PLAYERS, "entity.experience_orb"
    PREFIX CAT_PLAYERS, "entity.arrow"
    .quad 0, 0
.text

; ---------------------------------------------------------------- playing

; _se_play(w0 event, w1 CAT_* or -1 for the event's usual one, d0-d2 position, s3 volume, s4 pitch) -> 1 if
; it plays or waits for its file, 0 if not: unknown, silent, muted or out of hearing. A file that is not in
; memory yet is loaded. The sound starts when that takes less than 100 ms.
FN _se_play
    mov w2, #0
    b start

; _se_play_ui(w0 event, s0 volume, s1 pitch) -> the same. At the listener, in the UI category.
.comm _srv_who, 4, 2                ; serve.s: 0 = the turn of the player at the screen, else of a guest, whose screen is elsewhere
FN _se_play_ui
    ADR x9, _srv_who
    ldr w9, [x9]
    cbz w9, 1f
    mov w0, #0
    ret
1:  fmov s3, s0
    fmov s4, s1
    mov w1, #CAT_UI
    ; falls through

; at_ear(w0 event, w1 category, s3 volume, s4 pitch): without a place
.p2align 2
at_ear:
    movi d0, #0
    movi d1, #0
    movi d2, #0
    mov w2, #SEF_RELATIVE
    b start

; prep(w0 event, w1 category, d0-d2 position, s3 volume, s4 pitch, w2 SEF_*, x3 out) -> 1, or 0 when there is
; nothing to play. Chooses the file. out gets the AV without its PCM, and behind PD_SIZE bytes the PK.
.p2align 2
prep:
    ADR x9, on
    ldr w9, [x9]
    cbz w9, 1f
    ADR x9, nevents
    ldr w9, [x9]
    cmp w0, w9
    b.lo 2f
1:  mov w0, #0
    ret
2:  ENTER
    mov x24, x3
    mov w20, w1
    mov w21, w2
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    fmov s11, s3
    fmov s12, s4
    mov w19, w0
    bl drain
    ADR x9, events
    ldr x9, [x9]
    add x9, x9, w19, uxtw #4
    ldrb w9, [x9, #EV_CAT]
    cmp w20, #NUM_CATS
    csel w20, w20, w9, lo
    ADR x9, _se_last
    stp w19, w20, [x9, #SL_EVENT]
    ldr w10, [x9, #SL_COUNT]
    add w10, w10, #1
    stp w21, w10, [x9, #SL_FLAGS]
    stp s11, s12, [x9, #SL_VOL]
    stp d8, d9, [x9, #SL_POS]
    str d10, [x9, #SL_POS+16]
    mov w0, w19
    add x1, x24, #PD_SIZE
    bl pick
    cbz w0, 80f

    ; Volume of the instance, and whether anything would be heard
    ldp s0, s1, [x24, #PD_SIZE+PK_VOL]
    fmul s11, s11, s0
    tbnz w21, #4, 1f                ; SEF_FORCE
    fcmp s11, #0.0
    b.le 80f
    b.vs 80f
    ADR x9, finals
    ldr s2, [x9, w20, uxtw #2]
    fcmp s2, #0.0
    b.eq 80f
1:  fmov s2, #1.0
    movi d3, #0
    fmaxnm s11, s11, s3
    fminnm s3, s11, s2
    str s3, [x24, #AV_VOL]
    fmul s1, s12, s1
    fmov s3, #0.5
    fmov s4, #2.0
    fmaxnm s1, s1, s3
    fminnm s1, s1, s4
    str s1, [x24, #AV_PITCH]
    fmaxnm s3, s11, s2
    ldr w9, [x24, #PD_SIZE+PK_ATT]
    scvtf s5, w9
    fmul s3, s3, s5                 ; where it falls silent
    fmov s5, #-1.0
    orr w9, w21, w21, lsr #3        ; SEF_RELATIVE or SEF_FLAT
    tst w9, #1
    fcsel s5, s5, s3, ne
    b.ne 1f
    movi d6, #0
    fmaxnm s5, s5, s6
1:  str s5, [x24, #AV_MAX]
    fcvt s0, d8
    fcvt s1, d9
    fcvt s2, d10
    fadd s4, s0, s1
    fadd s4, s4, s2
    fsub s4, s4, s4
    fcmp s4, #0.0
    b.ne 80f                        ; infinite or not a number
    stp s0, s1, [x24, #AV_POS]
    str s2, [x24, #AV_POS+8]
    and w9, w21, #AVF_RELATIVE|AVF_LOOP
    add w10, w19, #1
    orr w9, w9, w10, lsl #AVF_TAG   ; for _se_stop_sound
    stp w20, w9, [x24, #AV_CAT]
    stp wzr, wzr, [x24, #AV_GEN]

    ; Out of hearing: the server would not have sent it, or it would play in silence. The 8 blocks more
    ; are for someone who comes closer meanwhile.
    ADR x9, ear_known
    ldr w9, [x9]
    cbz w9, 2f
    tbnz w21, #0, 2f
    tbnz w21, #3, 2f
    tbnz w21, #4, 2f
    ADR x9, ear
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    fsub d0, d0, d8
    fsub d1, d1, d9
    fsub d2, d2, d10
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d0, d0
    fmov s1, #1.0
    ldr s2, [x24, #PD_SIZE+PK_VOL]
    fdiv s2, s11, s2                ; the volume asked for
    fmaxnm s1, s1, s2
    fmov s2, #16.0
    fmul s1, s1, s2
    fmaxnm s1, s1, s5
    fmov s2, #8.0
    fadd s1, s1, s2
    fcvt d1, s1
    fcmp d0, d1
    b.le 2f
    COUNT SS_FAR
    b 80f

2:  mov w0, #1
    b 99f
80: mov w0, #0
99: LEAVE

; start(w0 event, w1 category, d0-d2 position, s3 volume, s4 pitch, w2 SEF_*) -> 1 or 0
.p2align 2
start:
    ENTER PD_SIZE+PK_SIZE
    mov x3, sp
    bl prep
    cbz w0, 99f
    ldp w22, w9, [sp, #PD_SIZE+PK_FILE]
    tbz w9, #1, 3f
    mov w0, w22
    mov x1, sp
    mov w2, #0
    mov w3, #0
    bl stream_open
    b 99f
3:  ADR x9, fls
    ldr x9, [x9]
    AT 23, 9, 22, FL_SIZE
    ldr w9, [x23, #FL_STATE]
    cmp w9, #FS_READY
    b.eq 7f
    b.hi 80f                        ; failed before
    cmp w9, #FS_LOADING
    b.eq 5f
    mov w0, w22
    bl request
    cbz w0, 6f
5:  ADR x24, npend
    ldr w25, [x24]
    cmp w25, #PENDN
    b.hs 6f
    str w22, [sp, #PD_FILE]
    bl _rt_time_ns
    str x0, [sp, #PD_TIME]
    ADR x9, pend
    ubfiz x16, x25, #6, #32
    add x9, x9, x16
    ldp q0, q1, [sp]
    ldp q2, q3, [sp, #32]
    stp q0, q1, [x9]
    stp q2, q3, [x9, #32]
    add w25, w25, #1
    str w25, [x24]
    mov w0, #1
    b 99f
6:  COUNT SS_FULL
    b 80f
7:  mov x0, sp
    mov x1, x23
    bl launch
    b 99f
80: mov w0, #0
99: LEAVE

; launch(AV*, FL* that is ready) -> 1 or 0
.p2align 2
launch:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x9, [x1, #FL_PCM]
    str x9, [x0, #AV_PCM]
    ADR x9, tick
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    str w10, [x1, #FL_USED]
    bl _audio_voice
    ADR x9, _se_stats
    mov w10, #SS_FULL
    mov w11, #SS_STARTED
    cmp w0, #0
    csel w10, w10, w11, eq
    ldr w11, [x9, x10]
    add w11, w11, #1
    str w11, [x9, x10]
    ldp x29, x30, [sp], #16
    ret

; pick(w0 event, PK *out) -> 1, or 0 when it has nothing to play. WeighedSoundEvents.getSound with a
; generator of its own for every sound, seeded from the engine's.
.p2align 2
pick:
    ENTER 32
    mov w19, w0
    mov x20, x1
    ADR x0, pick_lr
    bl _lr_long
    mov x1, x0
    mov x0, sp
    bl _lr_seed
    fmov s8, #1.0
    fmov s9, #1.0
    mov w21, #0                     ; flags of the references
    mov w22, #64                    ; references followed at most
1:  ADR x9, events
    ldr x9, [x9]
    add x23, x9, w19, uxtw #4
    ldr w1, [x23, #EV_TOTAL]
    cbz w1, 8f
    mov x0, sp
    bl _lr_bound
    ldp w9, w10, [x23, #EV_FIRST]
    ADR x11, variants
    ldr x11, [x11]
    mov w12, #VR_SIZE
    umaddl x11, w9, w12, x11
2:  cbz w10, 8f
    ldr w12, [x11, #VR_WEIGHT]
    subs w0, w0, w12
    b.mi 3f
    add x11, x11, #VR_SIZE
    sub w10, w10, #1
    b 2b
3:  ldp w19, w9, [x11, #VR_REF]
    ldp s0, s1, [x11, #VR_VOL]
    fmul s8, s0, s8
    fmul s9, s1, s9
    orr w21, w21, w9
    tbz w9, #0, 4f
    subs w22, w22, #1
    b.ne 1b
    b 8f
4:  ldr w9, [x11, #VR_ATT]
    stp w19, w21, [x20, #PK_FILE]
    stp s8, s9, [x20, #PK_VOL]
    str w9, [x20, #PK_ATT]
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; _se_listener(const double eye[3], s0 yaw, s1 pitch in degrees): once a frame, in menus too, because it also
; starts the sounds whose files have come in
FN _se_listener
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, ear
    ldp d2, d3, [x0]
    ldr d4, [x0, #16]
    fadd d5, d2, d3
    fadd d5, d5, d4
    fsub d5, d5, d5
    fcmp d5, #0.0
    b.ne 1f
    stp d2, d3, [x9]
    str d4, [x9, #16]
    ADR x9, ear_known
    mov w10, #1
    str w10, [x9]
    bl _audio_listener
1:  bl drain
    ldp x29, x30, [sp], #16
    ret

; _se_volume(w0 CAT_*, s0 0..1): the player's setting, also for what plays now. CAT_MASTER counts for all of
; them. Works before _se_init.
FN _se_volume
    ENTER
    cmp w0, #NUM_CATS
    b.hs 9f
    fmov s1, #1.0
    movi d2, #0
    fminnm s0, s0, s1
    fcmp s0, s2
    fcsel s0, s0, s2, gt
    ADR x19, volumes
    ADR x20, finals
    str s0, [x19, w0, uxtw #2]
    mov w21, #0
1:  ldr s0, [x19]
    cbz w21, 2f
    ldr s1, [x19, x21, lsl #2]
    fmul s0, s1, s0
2:  str s0, [x20, x21, lsl #2]
    mov w0, w21
    bl push
    add w21, w21, #1
    cmp w21, #NUM_CATS
    b.lo 1b
9:  LEAVE

; push(w0 CAT_*): tells the mixer the gain of a category
.p2align 2
push:
    ADR x9, finals
    ldr s0, [x9, w0, uxtw #2]
    cmp w0, #CAT_MUSIC
    b.ne 1f
    ADR x9, music
    ldr s1, [x9, #MM_GAIN]
    fmul s0, s0, s1
1:  b _audio_category

; _se_stop_all(): ends everything that plays or waits, music too, for leaving a world
FN _se_stop_all
    ENTER
    ADR x9, _se_worlds
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ADR x9, npend
    str wzr, [x9]
    bl _audio_voices_stop
    ADR x19, hns
    mov w20, #NUM_CTLS
1:  ldr w0, [x19, #HN_HANDLE]
    cbz w0, 2f
    bl _se_stop
2:  add x19, x19, #HN_SIZE
    subs w20, w20, #1
    b.ne 1b
    ADR x19, streams                ; those without a handle that are not open yet
    mov w20, #STREAM_VOICES
    mov w9, #-1
3:  str w9, [x19, #SM_HANDLE]       ; nobody's
    add x19, x19, #SM_SIZE
    subs w20, w20, #1
    b.ne 3b
    ADR x0, songs
    mov x1, #SONGS*16
    bl _bzero
    ADR x9, rain_time
    str wzr, [x9]
    bl ambience_reset
    LEAVE

; _se_stop_sound(w0 event or -1 for any, w1 CAT_* or -1 for any) -> 1: ends what plays or waits of this event in this category, music
; too. SoundManager.stop(id, source), for /stopsound. Loops that the world asks for begin again when it asks next
FN _se_stop_sound
    ENTER
    mov w21, w0
    mov w22, w1
    ; those that wait for their file
    ADR x23, npend
    ldr w20, [x23]
    ADR x19, pend
    mov x24, x19                    ; where the next one that stays goes
    cbz w20, 3f
1:  ldp w1, w0, [x19, #AV_CAT]
    lsr w0, w0, #AVF_TAG
    sub w0, w0, #1
    bl stop_is
    b.eq 2f
    ldp q0, q1, [x19]
    ldp q2, q3, [x19, #32]
    stp q0, q1, [x24]
    stp q2, q3, [x24, #32]
    add x24, x24, #PD_SIZE
2:  add x19, x19, #PD_SIZE
    subs w20, w20, #1
    b.ne 1b
    ADR x9, pend
    sub x9, x24, x9
    lsr x9, x9, #6
    str w9, [x23]
3:  ; those with a handle
    ADR x19, hns
    mov w20, #NUM_CTLS
4:  ldr w0, [x19, #HN_HANDLE]
    ldr w9, [x19, #HN_STATE]
    cbz w0, 5f
    cbz w9, 5f
    cmp w9, #HS_END
    b.eq 5f
    ldr w0, [x19, #HN_EVENT]
    ldr w1, [x19, #AV_CAT]
    bl stop_is
    b.ne 5f
    ldr w0, [x19, #HN_HANDLE]
    bl _se_stop
5:  add x19, x19, #HN_SIZE
    subs w20, w20, #1
    b.ne 4b
    ; streams that are not open yet: nobody's
    ADR x19, streams
    mov w20, #STREAM_VOICES
6:  ldr w9, [x19, #SM_GAME]
    cmp w9, #1
    b.ne 7f
    ldr w9, [x19, #SM_HANDLE]
    cbnz w9, 7f
    ldp w1, w0, [x19, #SM_AV+AV_CAT]
    lsr w0, w0, #AVF_TAG
    sub w0, w0, #1
    bl stop_is
    b.ne 7f
    mov w9, #-1
    str w9, [x19, #SM_HANDLE]
7:  add x19, x19, #SM_SIZE
    subs w20, w20, #1
    b.ne 6b
    ; and what the mixer has
    add w0, w21, #1
    mov w1, w22
    bl _audio_voices_stop_if
    mov w0, #1
    LEAVE
; stop_is(w0 event, w1 category; w21, w22 what is asked for) -> eq when it is meant. Leaf
.p2align 2
stop_is:
    cmp w21, w0
    ccmn w21, #1, #4, ne
    b.ne 1f
    cmp w22, w1
    ccmn w22, #1, #4, ne
1:  ret

; _se_warm(w0 event): loads its files now, so that the first time is on time too
FN _se_warm
    mov w1, #0
    ; falls through

; warm(w0 event, w1 only entries with this flag, 0 = all): not into referenced events
.p2align 2
warm:
    ENTER
    ADR x9, on
    ldr w9, [x9]
    cbz w9, 9f
    ADR x9, nevents
    ldr w9, [x9]
    cmp w0, w9
    b.hs 9f
    mov w22, w1
    ADR x9, events
    ldr x9, [x9]
    add x9, x9, w0, uxtw #4
    ldp w19, w20, [x9, #EV_FIRST]
    ADR x9, variants
    ldr x9, [x9]
    mov w10, #VR_SIZE
    umaddl x19, w19, w10, x9
1:  cbz w20, 9f
    ldp w0, w9, [x19, #VR_REF]
    ldr w10, [x19, #VR_WEIGHT]
    and w11, w9, w22
    cmp w11, w22
    b.ne 2f
    cbz w10, 2f
    tst w9, #VRF_EVENT|VRF_STREAM
    b.ne 2f
    ADR x9, fls
    ldr x9, [x9]
    AT 9, 9, 0, FL_SIZE
    ldr w9, [x9, #FL_STATE]
    cbnz w9, 2f
    bl request
2:  add x19, x19, #VR_SIZE
    sub w20, w20, #1
    b 1b
9:  LEAVE

; ---------------------------------------------------------------- the cache and the loader

; request(w0 file that is FS_EMPTY) -> 1, or 0 when 64 are on their way
.p2align 2
request:
    ADR x9, inflight
    ldr w10, [x9]
    cmp w10, #RINGN
    b.hs 1f
    add w10, w10, #1
    str w10, [x9]
    ADR x9, fls
    ldr x9, [x9]
    AT 9, 9, 0, FL_SIZE
    mov w10, #FS_LOADING
    str w10, [x9, #FL_STATE]
    ADR x9, ask_tail
    ldr x10, [x9]
    ADR x11, ask
    and x12, x10, #RINGN-1
    str w0, [x11, x12, lsl #2]
    add x10, x10, #1
    stlr x10, [x9]
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, wake
    ldr x0, [x9]
    bl _dispatch_semaphore_signal
    mov w0, #1
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #0
    ret

; drain(): takes in what the loader has finished and starts or drops the sounds that waited for it
.p2align 2
drain:
    ADR x9, on
    ldr w9, [x9]
    cbz w9, 1f
    ADR x9, inflight
    ldr w9, [x9]
.irp v, npend, nstreams, hn_wait
    ADR x10, \v
    ldr w10, [x10]
    orr w9, w9, w10
.endr
    cbnz w9, 2f
1:  ret
2:  ENTER
3:  ADR x19, got_head
    ldr x9, [x19]
    ADR x10, got_tail
    ldar x10, [x10]
    cmp x9, x10
    b.eq 8f
    add x10, x9, #1
    str x10, [x19]
    and x9, x9, #RINGN-1
    ADR x10, got
    add x10, x10, x9, lsl #4
    ldr w20, [x10]
    ldr x21, [x10, #8]
    ADR x9, inflight
    ldr w10, [x9]
    sub w10, w10, #1
    str w10, [x9]
    ADR x9, fls
    ldr x9, [x9]
    AT 22, 9, 20, FL_SIZE
    cbnz x21, 4f
    mov w9, #FS_FAILED
    str w9, [x22, #FL_STATE]
    COUNT SS_FAILED
    b 7f
4:  COUNT SS_LOADED
    ; Make room. What a voice still reads stays.
    ldr w23, [x21, #PC_BYTES]
    ADR x24, _se_stats
5:  ldr x9, [x24, #SS_BYTES]
    add x9, x9, x23
    ADR x10, max_bytes
    ldr x10, [x10]
    ldr w11, [x24, #SS_FILES]
    ADR x12, max_files
    ldr w12, [x12]
    cmp x9, x10
    ccmp w11, w12, #2, ls           ; fits: bytes at most the limit and files below theirs
    b.lo 6f
    ADR x10, max_bytes              ; never worth emptying the cache for
    ldr x10, [x10]
    cmp x23, x10
    b.hi 51f
    bl evict
    cbnz w0, 5b
51: mov x0, x21
    bl _free
    str wzr, [x22, #FL_STATE]
    COUNT SS_REFUSED
    b 7f
6:  str x9, [x24, #SS_BYTES]
    ADR x10, cached
    str w20, [x10, w11, uxtw #2]
    add w11, w11, #1
    str w11, [x24, #SS_FILES]
    str x21, [x22, #FL_PCM]
    mov w9, #FS_READY
    str w9, [x22, #FL_STATE]
    ADR x9, tick
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    str w10, [x22, #FL_USED]
7:  bl waiting                      ; now, before the next file can push this one out
    b 3b
8:  bl waiting
    bl streams_run
    LEAVE

; waiting(): starts the waiting sounds whose file is there and drops those that are too late
.p2align 2
waiting:
    ENTER
    ADR x9, hn_wait
    ldr w9, [x9]
    cbz w9, 1f
    bl handles_waiting
1:  ADR x19, npend
    ldr w20, [x19]
    cbz w20, 9f
    bl _rt_time_ns
    MOV32 x9, LATE_NS
    sub x21, x0, x9                 ; asked for before this: too late
    ADR x22, pend
    mov x23, x22                    ; where the next one that stays goes
1:  ldr w9, [x22, #PD_FILE]
    ADR x10, fls
    ldr x10, [x10]
    AT 1, 10, 9, FL_SIZE
    ldr w9, [x1, #FL_STATE]
    ldr x10, [x22, #PD_TIME]
    cmp x10, x21
    cset w11, lt
    cmp w9, #FS_LOADING
    b.eq 3f
    cmp w9, #FS_READY
    b.ne 5f                         ; failed or refused
    cbnz w11, 4f
    mov x0, x22
    bl launch
    b 5f
3:  cbnz w11, 4f
    ldp q0, q1, [x22]
    ldp q2, q3, [x22, #32]
    stp q0, q1, [x23]
    stp q2, q3, [x23, #32]
    add x23, x23, #PD_SIZE
    b 5f
4:  COUNT SS_LATE
5:  add x22, x22, #PD_SIZE
    subs w20, w20, #1
    b.ne 1b
    ADR x9, pend
    sub x9, x23, x9
    lsr x9, x9, #6
    str w9, [x19]
9:  LEAVE

; evict() -> 1 after freeing the file that was not used for the longest time and that no voice reads, or 0
.p2align 2
evict:
    ENTER
    ADR x19, _se_stats
    ldr w20, [x19, #SS_FILES]
    ADR x21, cached
    ADR x9, fls
    ldr x22, [x9]
    mov x23, #-1                    ; oldest use
    mov w24, #-1                    ; its place
    mov w9, #0
1:  cmp w9, w20
    b.hs 2f
    ldr w10, [x21, w9, uxtw #2]
    AT 10, 22, 10, FL_SIZE
    ldr x11, [x10, #FL_PCM]
    ldr w12, [x11, #PC_STARTED]
    add x13, x11, #PC_DONE
    ldar w13, [x13]
    ldr w14, [x10, #FL_USED]
    cmp w12, w13
    ccmp x14, x23, #2, eq
    csel x23, x14, x23, lo
    csel w24, w9, w24, lo
    add w9, w9, #1
    b 1b
2:  mov w0, #0
    tbnz w24, #31, 9f
    sub w20, w20, #1
    str w20, [x19, #SS_FILES]
    ldr w9, [x21, w24, uxtw #2]
    ldr w10, [x21, w20, uxtw #2]
    str w10, [x21, w24, uxtw #2]
    AT 22, 22, 9, FL_SIZE
    ldr x0, [x22, #FL_PCM]
    str xzr, [x22, #FL_PCM]
    str wzr, [x22, #FL_STATE]
    ldr w9, [x0, #PC_BYTES]
    ldr x10, [x19, #SS_BYTES]
    sub x10, x10, x9
    str x10, [x19, #SS_BYTES]
    bl _free
    COUNT SS_EVICTED
    mov w0, #1
9:  LEAVE

; loader(unused): the thread. Hashes, sizes and the folder do not change while it runs.
.p2align 2
loader:
    ENTER
    mov x20, #0                     ; requests taken
    mov w25, #0                     ; streams that need more
1:  mov x1, #-1
    cbz w25, 2f
    mov x0, #0
    MOV32 x1, STREAM_NS
    bl _dispatch_time
    mov x1, x0
2:  ADR x9, wake
    ldr x0, [x9]
    bl _dispatch_semaphore_wait
    bl _objc_autoreleasePoolPush
    mov x23, x0
    ; One file at a time, the streams get theirs in between
3:  ADR x9, quit
    ldar w9, [x9]
    cbnz w9, 9f
    bl streams_serve
    mov w25, w0
    ADR x9, ask_tail
    ldar x9, [x9]
    cmp x9, x20
    b.eq 4f
    and x21, x20, #RINGN-1
    ADR x9, ask
    ldr w22, [x9, x21, lsl #2]
    add x20, x20, #1
    mov w0, w22
    bl load
    ADR x9, got
    add x9, x9, x21, lsl #4         ; every request has one answer, so both rings go together
    str w22, [x9]
    str x0, [x9, #8]
    ADR x9, got_tail
    stlr x20, [x9]
    b 3b
4:  mov x0, x23
    bl _objc_autoreleasePoolPop
    b 1b
9:  mov x0, x23
    bl _objc_autoreleasePoolPop
    mov x0, #0
    LEAVE

; load(w0 file) -> PCM* or NULL. Loader thread.
.p2align 2
load:
    ENTER DS_BYTES
    mov x22, #0
    mov w1, w0
    mov x0, sp
    MOV32 w2, MAX_ENCODED
    bl file_open
    cbz w0, 9f
    ; It never has more frames than it says, but often a few less
    ldr x19, [sp, #DS_FRAMES]
    ldp w20, w21, [sp, #DS_CH]      ; channels, rate
    cmp x19, #0
    b.le 8f
    mov w9, #MAX_SECONDS
    mul w9, w9, w21
    cmp x19, x9
    b.hi 8f
    mul x9, x19, x20
    MOV32 w10, MAX_SAMPLES
    cmp x9, x10
    b.hi 8f
    lsl w23, w20, #1                ; bytes per frame
    add w24, w19, #1                ; with the frame behind the last one
    umull x0, w24, w23
    add x0, x0, #PC_DATA
    bl _malloc
    cbz x0, 8f
    mov x22, x0
    mov x0, sp
    add x1, x22, #PC_DATA
    mov w2, w24
    bl _sounds_read
    cmp w0, #0
    b.le 7f
    cmp w0, w19
    csel w19, w0, w19, lo
    add x9, x22, #PC_DATA
    umaddl x10, w19, w23, x9
    ldrh w11, [x9]                  ; the first frame again
    strh w11, [x10]
    cmp w20, #2
    b.ne 1f
    ldrh w11, [x9, #2]
    strh w11, [x10, #2]
1:  add w9, w19, #1
    mul w24, w9, w23
    add w24, w24, #PC_DATA
    stp xzr, xzr, [x22]
    stp xzr, xzr, [x22, #16]
    stp xzr, xzr, [x22, #32]
    stp w19, w20, [x22, #PC_FRAMES]
    stp w21, w24, [x22, #PC_RATE]
    mov x0, x22
    mov x1, x24
    bl _realloc
    cmp x0, #0
    csel x22, x22, x0, eq
    b 8f
7:  mov x0, x22
    bl _free
    mov x22, #0
8:  mov x0, sp
    bl _sounds_close
9:  mov x0, x22
    LEAVE

; ---- Streams, loader thread ----

; streams_serve() -> streams that are not at their end: opens and closes those the game wants and fills all rings
.p2align 2
streams_serve:
    ENTER
1:  bl streams_fill                 ; before and after every file, since opening one can take 50 ms
    mov w21, w0
    ADR x19, streams
    mov w20, #STREAM_VOICES
2:  ldar w9, [x19]
    cmp w9, #SM_OPEN
    b.eq 3f
    cmp w9, #SM_CLOSE
    b.eq 4f
    add x19, x19, #SM_SIZE
    subs w20, w20, #1
    b.ne 2b
    mov w0, w21
    b 9f
3:  mov x0, x19
    bl stream_begin
    stlr w0, [x19]
    b 1b
4:  mov x0, x19
    bl stream_free
    stlr wzr, [x19]                 ; SM_FREE
    b 1b
9:  LEAVE

; streams_fill() -> streams that are not at their end
.p2align 2
streams_fill:
    ENTER
    ADR x19, streams
    mov w20, #STREAM_VOICES
    mov w21, #0
1:  ldar w9, [x19]
    cmp w9, #SM_RUNS
    b.ne 2f
    mov x0, x19
    bl stream_fill
    add w21, w21, w0
2:  add x19, x19, #SM_SIZE
    subs w20, w20, #1
    b.ne 1b
    mov w0, w21
    LEAVE

; stream_begin(SM*) -> SM_RUNS with a full ring, or SM_FAILED
.p2align 2
stream_begin:
    ENTER
    mov x19, x0
    str xzr, [x19, #SM_PCM]
    ldr w1, [x19, #SM_FILE]
    add x0, x19, #SM_DS
    MOV32 w2, MAX_OBJECT
    bl file_open
    cbz w0, 8f
    ldp w20, w21, [x19, #SM_DS+DS_CH]
    mov w9, #(STREAM_FRAMES+1)
    mul w9, w9, w20
    lsl w9, w9, #1
    add w22, w9, #PC_DATA
    mov x0, x22
    bl _malloc
    cbz x0, 7f
    str x0, [x19, #SM_PCM]
    stp xzr, xzr, [x0]
    stp xzr, xzr, [x0, #16]
    stp xzr, xzr, [x0, #32]
    mov w9, #STREAM_FRAMES
    stp w9, w20, [x0, #PC_FRAMES]
    stp w21, w22, [x0, #PC_RATE]
    mov w9, #1
    str w9, [x19, #SM_RESTART]
    mov x0, x19
    bl stream_fill
    ldr x9, [x19, #SM_PCM]
    ldr w9, [x9, #PC_WROTE]
    cbz w9, 7f                      ; empty
    mov w0, #SM_RUNS
    b 9f
7:  mov x0, x19
    bl stream_free
8:  mov w0, #SM_FAILED
9:  LEAVE

; stream_free(SM*)
.p2align 2
stream_free:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    add x0, x19, #SM_DS
    bl _sounds_close
    ldr x0, [x19, #SM_PCM]
    str xzr, [x19, #SM_PCM]
    bl _free
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; stream_fill(SM*) -> 1, or 0 when all of the file is in the ring or past it
.p2align 2
stream_fill:
    ENTER
    mov x19, x0
    ldr x20, [x19, #SM_PCM]
    ldr w9, [x20, #PC_EOF]
    cbnz w9, 8f
    ldr w21, [x20, #PC_CH]
    lsl w21, w21, #1                ; bytes per frame
    ldr w22, [x20, #PC_WROTE]
    add x23, x20, #PC_DATA
1:  add x9, x20, #PC_READ
    ldar w9, [x9]
    sub w9, w22, w9
    mov w10, #STREAM_FRAMES
    sub w9, w10, w9                 ; free
    cmp w9, #STREAM_PIECE
    b.lo 7f
    and w24, w22, #STREAM_FRAMES-1
    sub w2, w10, w24                ; up to the end of the ring
    cmp w2, w9
    csel w2, w2, w9, lo
    add x0, x19, #SM_DS
    umaddl x25, w24, w21, x23
    mov x1, x25
    bl _sounds_read
    cmp w0, #0
    b.le 4f
    str wzr, [x19, #SM_RESTART]
    cbnz w24, 2f
    ldrh w9, [x25]                  ; the first frame once more behind the last one
    mov w10, #STREAM_FRAMES
    umaddl x10, w10, w21, x23
    strh w9, [x10]
    cmp w21, #4
    b.ne 2f
    ldrh w9, [x25, #2]
    strh w9, [x10, #2]
2:  add w22, w22, w0
    add x9, x20, #PC_WROTE
    stlr w22, [x9]
    b 1b
4:  b.ne 5f                         ; damaged
    ldr w9, [x19, #SM_LOOP]
    cbz w9, 5f
    ldr w9, [x19, #SM_RESTART]
    cbnz w9, 5f
    mov w9, #1
    str w9, [x19, #SM_RESTART]
    add x0, x19, #SM_DS
    bl _sounds_rewind
    cbnz w0, 1b
5:  mov w9, #1
    add x10, x20, #PC_EOF
    stlr w9, [x10]
    b 8f
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

; ---- Streams, game thread ----

; stream_open(w0 file, const AV*, w2 1 = over and over, w3 handle or 0) -> 1, or 0 when all are in use. The voice
; starts as soon as the loader has the beginning, however long that takes.
.p2align 2
stream_open:
    ADR x9, fls
    ldr x9, [x9]
    AT 9, 9, 0, FL_SIZE
    ldr w9, [x9, #FL_STATE]
    cmp w9, #FS_FAILED
    b.eq 4f
    ADR x9, streams
    mov w10, #STREAM_VOICES
1:  ldr w11, [x9, #SM_GAME]
    cbnz w11, 2f
    ldar w11, [x9]
    cbz w11, 3f
2:  add x9, x9, #SM_SIZE
    subs w10, w10, #1
    b.ne 1b
    COUNT SS_FULL
4:  mov w0, #0
    ret
3:  mov w11, #1
    stp w11, w0, [x9, #SM_GAME]
    stp w2, w3, [x9, #SM_LOOP]
    ldp q0, q1, [x1]
    ldr q2, [x1, #32]
    stp q0, q1, [x9, #SM_AV]
    str q2, [x9, #SM_AV+32]
    ADR x10, nstreams
    ldr w12, [x10]
    add w12, w12, #1
    str w12, [x10]
    mov w11, #SM_OPEN
    stlr w11, [x9]
    COUNT SS_STREAM
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, wake
    ldr x0, [x9]
    bl _dispatch_semaphore_signal
    mov w0, #1
    ldp x29, x30, [sp], #16
    ret

; streams_run(): starts the voices of the streams that are open now and gives back those that are over
.p2align 2
streams_run:
    ENTER
    ADR x9, nstreams
    ldr w9, [x9]
    cbz w9, 99f
    ADR x19, streams
    mov w20, #STREAM_VOICES
1:  ldr w9, [x19, #SM_GAME]
    cbz w9, 8f
    ldar w10, [x19]
    ldr x21, [x19, #SM_PCM]
    ldr w22, [x19, #SM_HANDLE]
    cmp w9, #2
    b.eq 5f
    cmp w10, #SM_FAILED
    b.eq 4f
    cmp w10, #SM_RUNS
    b.ne 8f
    cbz w22, 2f
    mov w0, w22                     ; its sound may be over before it began
    bl hn_get
    cbz x9, 6f
    ldr w10, [x9, #HN_STATE]
    cmp w10, #HS_WAIT
    b.ne 6f
    mov x0, x9
    mov x1, x21
    bl hn_launch
    b 3f
2:  add x0, x19, #SM_AV
    str x21, [x0, #AV_PCM]
    ldr w9, [x0, #AV_FLAGS]
    mov w10, #AVF_RELATIVE
    and w9, w9, w10
    orr w9, w9, #AVF_STREAM
    str w9, [x0, #AV_FLAGS]
    bl _audio_voice
3:  cbz w0, 6f
    COUNT SS_STARTED
    mov w9, #2
    str w9, [x19, #SM_GAME]
    b 8f
4:  mov w0, w22                     ; no such file: not tried again
    bl hn_drop
    ldr w9, [x19, #SM_FILE]
    ADR x10, fls
    ldr x10, [x10]
    AT 10, 10, 9, FL_SIZE
    ldr w9, [x10, #FL_STATE]
    tbnz w9, #0, 41f                ; FS_LOADING or FS_FAILED: drain counts it or has done so
    cmp w9, #FS_EMPTY
    mov w11, #FS_FAILED
    csel w9, w9, w11, ne
    str w9, [x10, #FL_STATE]
    COUNT SS_FAILED
41: stlr wzr, [x19]
    b 7f
5:  ldr w9, [x21, #PC_STARTED]
    add x10, x21, #PC_DONE
    ldar w10, [x10]
    cmp w9, w10
    b.ne 8f
6:  mov w9, #SM_CLOSE
    stlr w9, [x19]
    ADR x9, wake
    ldr x0, [x9]
    bl _dispatch_semaphore_signal
7:  str wzr, [x19, #SM_GAME]
    ADR x9, nstreams
    ldr w10, [x9]
    sub w10, w10, #1
    str w10, [x9]
8:  add x19, x19, #SM_SIZE
    subs w20, w20, #1
    b.ne 1b
99: LEAVE

; streams_close(): after the loader has ended
.p2align 2
streams_close:
    ENTER
    ADR x19, streams
    mov w20, #STREAM_VOICES
1:  ldr w9, [x19]
    cmp w9, #SM_RUNS
    ccmp w9, #SM_CLOSE, #4, ne
    b.ne 3f
    ldr x9, [x19, #SM_PCM]          ; a voice still reads it: left behind
    ldr w10, [x9, #PC_STARTED]
    add x9, x9, #PC_DONE
    ldar w9, [x9]
    cmp w9, w10
    b.eq 2f
    str xzr, [x19, #SM_PCM]
2:  mov x0, x19
    bl stream_free
3:  stp xzr, xzr, [x19]
    add x19, x19, #SM_SIZE
    subs w20, w20, #1
    b.ne 1b
    ADR x9, nstreams
    str wzr, [x9]
    LEAVE

; ---------------------------------------------------------------- blocks

; _se_block(w0 state, w1 kind, d0-d2 position) -> as _se_play. Kind: 0 break, 1 step, 2 place, 3 hit, 4 fall,
; 5 step under water. The position is the middle of the block for 0, 2 and 3, the feet for the others.
FN _se_block
    ADR x9, on
    ldr w9, [x9]
    cbz w9, 1f
    cmp w1, #6
    b.lo 2f
1:  mov w0, #0
    ret
2:  ENTER
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    mov w19, w1
    bl _st_rec
    ADR x9, blocks
    ldr x9, [x9]
    cbz x0, 8f
    cbz x9, 8f
    ldr w10, [x0, #ST_FLAGS]
    mov w11, #SF_AIR
    tst w10, w11
    b.ne 8f
    ldrh w10, [x0, #ST_BLOCK]
    add x9, x9, x10, lsl #6
    ADR x11, block_kinds
    add x11, x11, w19, uxtw #4
    ldrh w10, [x11, #12]
    ldrh w0, [x9, x10]
    mov w10, #0xffff                ; intentionally empty
    cmp w0, w10
    b.eq 8f
    ldp s3, s4, [x9, #BK_VOLUME]
    ldp s0, s1, [x11]
    ldr s2, [x11, #8]
    fadd s3, s3, s0
    fmul s3, s3, s1
    fmul s4, s4, s2
    ldrh w1, [x11, #14]
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _se_play
    b 9f
8:  mov w0, #0
9:  LEAVE

; Volume = (v + a) * b, pitch = p * c, u16 field of BK, u16 category
.macro KIND a, b, c, field, cat
    .float \a, \b, \c
    .short \field, \cat
.endm
.section __TEXT,__const
.p2align 2
block_kinds:
    KIND 1.0, 0.5, 0.8, BK_SNDBREAK, CAT_BLOCKS
    KIND 0.0, 0.15, 1.0, BK_SNDSTEP, CAT_PLAYERS
    KIND 1.0, 0.5, 0.8, BK_SNDPLACE, CAT_BLOCKS
    KIND 1.0, 0.125, 0.5, BK_SNDHIT, CAT_BLOCKS
    KIND 0.0, 0.5, 0.75, BK_SNDFALL, CAT_PLAYERS
    KIND 0.0, 0.05, 0.8, BK_SNDSTEP, CAT_PLAYERS
.text

; ---------------------------------------------------------------- the volume of a mob

; _se_mob_volume(const EN*) -> s0: getSoundVolume, for hurt, death and ambient sounds (mobs/ai.rs sound_volume, mobs/
; happy_ghast.rs volume). 1.0 for what is not in the list. Game thread
.section __TEXT,__const
.p2align 2
mv_names:                               ; tenths, name
    .irp mob, squid, glow_squid, cow, mooshroom, bee, allay, wolf
    .byte 4
    .asciz "minecraft:\mob"
    .endr
    .irp mob, horse, donkey, mule, skeleton_horse, zombie_horse, camel, camel_husk, llama, trader_llama
    .byte 8
    .asciz "minecraft:\mob"
    .endr
    .byte 1
    .asciz "minecraft:bat"
    .byte 40
    .asciz "minecraft:warden"
    .byte 50
    .asciz "minecraft:ghast"
    .byte MV_CUBE
    .asciz "minecraft:slime"
    .byte MV_CUBE
    .asciz "minecraft:magma_cube"
    .byte MV_CUBE
    .asciz "minecraft:sulfur_cube"
    .byte MV_GHASTLING
    .asciz "minecraft:happy_ghast"
    .byte 0
.set MV_CUBE, 100                       ; 0.4 for each step of its size, which is in EN_DATA0
.set MV_GHASTLING, 101                  ; 4, a small one 1
.set MV_TYPES, 512
.zerofill __DATA,__bss,mv_tab,MV_TYPES,3        ; by entity type, 0 = 1.0
.zerofill __DATA,__bss,mv_ready,4,2
.text
.p2align 2

FN _se_mob_volume
    ENTER
    mov x19, x0
    ADR x20, mv_tab
    ADR x21, mv_ready
    ldr w9, [x21]
    cbnz w9, 3f
    mov w9, #1
    str w9, [x21]
    ADR x22, mv_names
1:  ldrb w23, [x22], #1
    cbz w23, 3f
    mov x0, x22
    bl _ent_find
    cmp w0, #MV_TYPES
    b.hs 2f                             ; not there
    strb w23, [x20, w0, uxtw]
2:  ldrb w9, [x22], #1
    cbnz w9, 2b
    b 1b
3:  fmov s0, #1.0
    ldr w9, [x19, #EN_TYPE]
    cmp w9, #MV_TYPES
    b.hs 9f
    ldrb w9, [x20, w9, uxtw]
    cbz w9, 9f
    cmp w9, #MV_CUBE
    b.lo 7f
    b.eq 5f
    ldr w10, [x19, #EN_FLAGS]
    mov w9, #40
    tst w10, #EF2_BABY
    mov w11, #10
    csel w9, w11, w9, ne
    b 7f
5:  ldr w9, [x19, #EN_DATA0]
    cmp w9, #127                        ; the largest there is
    mov w10, #127
    csel w9, w10, w9, gt
    cmp w9, #1
    csinc w9, w9, wzr, gt
    lsl w9, w9, #2
7:  ucvtf s0, w9
    fmov s1, #10.0
    fdiv s0, s0, s1
9:  LEAVE

; ---------------------------------------------------------------- hooks of the level

; _se_lvl_sound(LVL*, w1 event, d0-d2 position, s3 volume, s4 pitch): slot 7 of _lvl_hooks
FN _se_lvl_sound
    mov w0, w1
    mov w1, #CAT_AUTO
    b _se_play

; _se_lvl_event(LVL*, w1 event, w2 x, w3 y, w4 z, w5 data): slot 8 of _lvl_hooks. Plays the sound of the
; event, if it has one, then calls _se_particles_fn with the same arguments, whether or not there is sound.
FN _se_lvl_event
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp w2, w3, [sp, #32]
    stp w4, w5, [sp, #40]
    ADR x9, on
    ldr w9, [x9]
    cbz w9, 1f
    bl level_sound
1:  ldp x0, x1, [sp, #16]
    ldp w2, w3, [sp, #32]
    ldp w4, w5, [sp, #40]
    ldp x29, x30, [sp], #48
    ADR x9, _se_particles_fn
    ldr x9, [x9]
    cbz x9, 2f
    br x9
2:  ret

; level_sound(same arguments)
.p2align 2
level_sound:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    fmov d3, #0.5
    scvtf d8, w2
    scvtf d9, w3
    scvtf d10, w4
    fadd d8, d8, d3
    fadd d9, d9, d3
    fadd d10, d10, d3
    fmov s11, #1.0                  ; factor on the volume
.macro ON event, target
    mov w9, #\event
    cmp w20, w9
    b.eq \target
.endm
    ON 1010, 30f
    ON 1011, 31f
    ON 2001, 20f
    ON 2020, 21f
    ON 1500, 22f
    ON 2006, 23f
    ON 3006, 24f
    ON 3007, 25f
    ON 3008, 26f
    ON 3015, 27f
    ON 3020, 28f

    ; ---- From the table ----
10: ADR x25, level_rows
    ADR x26, level_ids
    ADR x9, level_end
11: ldrh w10, [x25]
    cmp w10, w20
    b.eq 12f
    add x25, x25, #16
    add x26, x26, #4
    cmp x25, x9
    b.lo 11b
    b 99f                           ; no sound
12: ldr s0, [x25, #4]
    fmul s11, s11, s0
    ldrb w27, [x25, #2]
    bl level_pitch
    fmov s12, s0
    ldr w0, [x26]
    ldrsb w1, [x25, #3]
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    fmov s3, s11
    fmov s4, s12
    cmp w27, #P_PORTAL
    b.eq 13f
    mov w9, #1023
    cmp w20, w9
    mov w9, #1028
    ccmp w20, w9, #4, ne
    mov w9, #1038
    ccmp w20, w9, #4, ne
    b.eq 14f
    bl _se_play
    b 99f
13: bl at_ear
    b 99f

    ; Heard everywhere: 2 blocks from the eye, in the direction of the event
14: RULE_OFF 9, RB_GLOBAL_SOUNDS, 99f    ; ServerLevel.globalLevelEvent: then a plain level event, and those three have no sound as one
    ADR x9, ear
    ldp d20, d21, [x9]
    ldr d22, [x9, #16]
    fsub d0, d0, d20
    fsub d1, d1, d21
    fsub d2, d2, d22
    fmul d7, d0, d0
    fmul d16, d1, d1
    fadd d7, d7, d16
    fmul d16, d2, d2
    fadd d7, d7, d16
    fsqrt d7, d7
    MOV64 x9, 0x3f1a36e2eb1c432d    ; 1e-4
    fmov d16, x9
    fcmp d7, d16
    fmov d17, #2.0
    fdiv d17, d17, d7
    movi d18, #0
    fcsel d17, d18, d17, lt
    fmul d0, d0, d17
    fmul d1, d1, d17
    fmul d2, d2, d17
    fcsel d0, d18, d0, lt
    fcsel d1, d18, d1, lt
    fcsel d2, d18, d2, lt
    fadd d0, d0, d20
    fadd d1, d1, d21
    fadd d2, d2, d22
    bl _se_play
    b 99f

    ; ---- With a condition or a rule of their own ----
20: mov w0, w24                     ; block broken
    mov w1, #0
    b 1f
21: mov x0, x19                     ; block being mined
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _lvl_get
    mov w1, #3
1:  fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _se_block
    b 99f
22: cmp w24, #1                     ; composter: 1 = one level higher
    b.ne 10b
    mov w20, #L_FILLED
    b 10b
23: cmp w24, #1                     ; dragon fireball
    b.eq 10b
    b 99f
24: asr w25, w24, #6                ; sculk charge
    cmp w25, #0
    b.le 10b
    ADR x26, level_lr
    mov x0, x26
    bl _lr_float
    scvtf s8, w25
    FBITS 1, 0x3dcccccd             ; 0.1
    fmul s1, s8, s1
    FBITS 2, 0x3e99999a             ; 0.3
    fadd s1, s2, s1
    fcmp s0, s1
    b.pl 99f
    mov x0, x26
    bl _lr_float
    mul w9, w25, w25
    scvtf s1, w9
    FBITS 2, 0x3ca3d70a             ; 0.02
    fmul s1, s2, s1
    fmul s1, s1, s0
    FBITS 2, 0x3e19999a             ; 0.15
    fadd s11, s2, s1
    mov x0, x26
    bl _lr_float
    FBITS 1, 0x3e99999a             ; 0.3
    fmul s1, s1, s8
    fmul s1, s1, s0
    FBITS 2, 0x3ecccccd             ; 0.4
    fadd s4, s2, s1
    ADR x9, level_ids
    ldr w0, [x9, #4*L_CHARGE]
    mov w1, #CAT_AUTO
    scvtf d0, w21
    fmov d3, #0.5
    fadd d0, d0, d3
    fmov d1, d9
    fmov d2, d10
    fmov s3, s11
    bl _se_play
    b 99f
25: mov x0, x19                     ; shrieker: not under water
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _lvl_get
    bl _st_rec
    cbz x0, 10b
    ldr w9, [x0, #ST_FLAGS]
    mov w10, #SF_WATERLOGGED
    tst w9, w10
    b.eq 10b
    b 99f
26: mov w0, w24                     ; brushed: the data is the state it was
    bl _st_rec
    cbz x0, 99f
    ldrh w9, [x0, #ST_BLOCK]
    ADR x10, sus_sand
    ldr w10, [x10]
    cmp w9, w10
    b.eq 10b
    ADR x10, sus_gravel
    ldr w10, [x10]
    cmp w9, w10
    b.ne 99f
    mov w20, #L_GRAVEL
    b 10b
27: mov x0, x19                     ; vault
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _lvl_be
    cbz x0, 99f
    ldr w9, [x0, #BE_TYPE]
    ADR x10, vault_type
    ldr w10, [x10]
    cmp w9, w10
    b.eq 10b
    b 99f
30: mov w0, w21                     ; jukebox
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl song_play
    b 99f
31: mov w0, w21
    mov w1, w22
    mov w2, w23
    bl song_stop
    b 99f
28: cbnz w24, 10b                   ; ominous trial spawner
    FBITS 11, 0x3e99999a            ; 0.3
    b 10b
99: LEAVE

; level_pitch(w27 P_*) -> s0. Draws from the client level's generator.
.p2align 2
level_pitch:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str d8, [sp, #16]
    fmov s0, #1.0
    cbz w27, 9f
    FBITS 0, 0x3f99999a             ; 1.2
    cmp w27, #P_12
    b.eq 9f
    ADR x0, level_lr
    bl _lr_float
    fmov s8, s0
    cmp w27, #P_C
    b.hi 2f
    ADR x0, level_lr                ; the rules with two draws
    bl _lr_float
    fsub s0, s8, s0
    cmp w27, #P_A
    b.eq 1f
    FBITS 1, 0x3e4ccccd             ; 0.2
    fmul s0, s0, s1
    fmov s1, #1.0
    fadd s0, s0, s1
    cmp w27, #P_C
    b.eq 9f
    FBITS 1, 0x3f333333             ; gateway: * 0.7
    fmul s0, s0, s1
    b 9f
1:  FBITS 1, 0x3f4ccccd             ; 2.6 + r * 0.8
    fmul s0, s0, s1
    FBITS 1, 0x40266666
    fadd s0, s1, s0
    b 9f
2:  ; r * a + b
    ADR x9, level_lines
    sub w10, w27, #P_B
    add x9, x9, w10, uxtw #3
    ldp s1, s2, [x9]
    fmul s0, s8, s1
    fadd s0, s0, s2
    cmp w27, #P_WIND
    b.ne 9f
    FBITS 1, 0x3ecccccd             ; 0.4 / that
    fdiv s0, s1, s0
9:  ldr d8, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

.section __TEXT,__const
.p2align 2
level_lines: .float 0.1, 0.9, 0.4, 0.8, 0.4, 0.8, 0.3, 0.8, 0.4, 0.6

; Level events with a sound: u16 event, u8 pitch rule, i8 category or -1, f32 volume, cstr
.set NLEVEL, 0
.macro LE event, name, volume, pitch, cat=CAT_AUTO
    .section __TEXT,__cstring,cstring_literals
Llevel\@: .asciz "minecraft:\name"
    .section __DATA,__const
    .short \event
    .byte \pitch, \cat
    .float \volume
    .quad Llevel\@
.set NLEVEL, NLEVEL+1
.endm
.section __DATA,__const
.p2align 3
level_rows:
.set L_CHARGE, 0                    ; row number
    LE 3006, "block.sculk.charge", 1.0, P_1
.set L_FILLED, 0xfff1               ; event numbers of our own
.set L_GRAVEL, 0xfff2
    LE L_FILLED, "block.composter.fill_success", 1.0, P_1
    LE L_GRAVEL, "item.brush.brushing.gravel.complete", 1.0, P_1
    LE 1000, "block.dispenser.dispense", 1.0, P_1
    LE 1001, "block.dispenser.fail", 1.0, P_12
    LE 1002, "block.dispenser.launch", 1.0, P_12
    LE 1004, "entity.firework_rocket.shoot", 1.0, P_12
    LE 1009, "block.fire.extinguish", 0.5, P_A
    LE 1015, "entity.ghast.warn", 10.0, P_C
    LE 1016, "entity.ghast.shoot", 10.0, P_C
    LE 1017, "entity.ender_dragon.shoot", 10.0, P_C
    LE 1018, "entity.blaze.shoot", 2.0, P_C
    LE 1019, "entity.zombie.attack_wooden_door", 2.0, P_C
    LE 1020, "entity.zombie.attack_iron_door", 2.0, P_C
    LE 1021, "entity.zombie.break_wooden_door", 2.0, P_C
    LE 1022, "entity.wither.break_block", 2.0, P_C
    LE 1023, "entity.wither.spawn", 1.0, P_1, CAT_HOSTILE
    LE 1024, "entity.wither.shoot", 2.0, P_C
    LE 1025, "entity.bat.takeoff", 0.05, P_C
    LE 1026, "entity.zombie.infect", 2.0, P_C
    LE 1027, "entity.zombie_villager.converted", 2.0, P_C
    LE 1028, "entity.ender_dragon.death", 5.0, P_1, CAT_HOSTILE
    LE 1029, "block.anvil.destroy", 1.0, P_B
    LE 1030, "block.anvil.use", 1.0, P_B
    LE 1031, "block.anvil.land", 0.3, P_1
    LE 1032, "block.portal.travel", 0.25, P_PORTAL, CAT_AMBIENT
    LE 1033, "block.chorus_flower.grow", 1.0, P_1
    LE 1034, "block.chorus_flower.death", 1.0, P_1
    LE 1035, "block.brewing_stand.brew", 1.0, P_1
    LE 1038, "block.end_portal.spawn", 1.0, P_1, CAT_HOSTILE
    LE 1039, "entity.phantom.bite", 0.3, P_B
    LE 1040, "entity.zombie.converted_to_drowned", 2.0, P_C
    LE 1041, "entity.husk.converted_to_zombie", 2.0, P_C
    LE 1042, "block.grindstone.use", 1.0, P_B
    LE 1043, "item.book.page_turn", 1.0, P_B
    LE 1044, "block.smithing_table.use", 1.0, P_B
    LE 1045, "block.pointed_dripstone.land", 2.0, P_B
    LE 1046, "block.pointed_dripstone.drip_lava_into_cauldron", 2.0, P_B
    LE 1047, "block.pointed_dripstone.drip_water_into_cauldron", 2.0, P_B
    LE 1048, "entity.skeleton.converted_to_stray", 2.0, P_C
    LE 1049, "block.crafter.craft", 1.0, P_1
    LE 1050, "block.crafter.fail", 1.0, P_1
    LE 1051, "entity.wind_charge.throw", 0.5, P_WIND, CAT_BLOCKS
    LE 1052, "block.sulfur_spike.land", 2.0, P_B
    LE 1053, "entity.splash_potion.break", 1.0, P_B
    LE 1054, "entity.splash_potion.break", 1.0, P_B
    LE 1055, "block.icicle.land", 2.0, P_B
    LE 1056, "entity.zombie.converted_to_frostbite", 2.0, P_B
    LE 1057, "entity.frostbite.converted_to_zombie", 2.0, P_B
    LE 1058, "entity.drowned.converted_to_zombie", 2.0, P_C
    LE 1500, "block.composter.fill", 1.0, P_1
    LE 1501, "block.lava.extinguish", 0.5, P_A
    LE 1502, "block.redstone_torch.burnout", 0.5, P_A
    LE 1503, "block.end_portal_frame.fill", 1.0, P_1
    LE 1505, "item.bone_meal.use", 1.0, P_1
    LE 2006, "entity.dragon_fireball.explode", 1.0, P_B, CAT_HOSTILE
    LE 3000, "block.end_gateway.spawn", 10.0, P_GATE
    LE 3001, "entity.ender_dragon.growl", 64.0, P_GROWL
    LE 3007, "block.sculk_shrieker.shriek", 2.0, P_SHRIEK
    LE 3008, "item.brush.brushing.sand.complete", 1.0, P_1
    LE 3012, "block.trial_spawner.spawn_mob", 1.0, P_C
    LE 3013, "block.trial_spawner.detect_player", 1.0, P_C
    LE 3014, "block.trial_spawner.eject_item", 1.0, P_C
    LE 3015, "block.vault.activate", 1.0, P_C
    LE 3016, "block.vault.deactivate", 1.0, P_C
    LE 3018, "block.cobweb.place", 1.0, P_C
    LE 3019, "block.trial_spawner.detect_player", 1.0, P_C
    LE 3020, "block.trial_spawner.ominous_activate", 1.0, P_C
    LE 3021, "block.trial_spawner.spawn_item", 1.0, P_C
level_end:
.zerofill __DATA,__bss,level_ids,NLEVEL*4,2     ; i32 event ids of the rows
.text

; ---------------------------------------------------------------- sounds that can be steered

; hn_get(w0 handle) -> x9 its HN, or 0 when it is over. Leaf, clobbers x16, x17.
.p2align 2
hn_get:
    and w9, w0, #NUM_CTLS-1
    ADR x17, hns
    AT 9, 17, 9, HN_SIZE
    ldr w16, [x9, #HN_HANDLE]
    ldr w17, [x9, #HN_STATE]
    cmp w16, w0
    ccmp w0, #0, #4, eq
    b.eq 1f
    cmp w17, #HS_WAIT
    ccmp w17, #HS_PLAY, #4, ne
    b.eq 2f
1:  mov x9, #0
2:  ret

; hn_drop(w0 handle or 0): its file cannot be played
.p2align 2
hn_drop:
    str x30, [sp, #-16]!
    bl hn_get
    ldr x30, [sp], #16
    cbz x9, 1f
    str wzr, [x9, #HN_STATE]
1:  ret

; hn_values(x0 HN): volume and pitch of its AV from what was asked for. Leaf.
.p2align 2
hn_values:
    ldp s0, s1, [x0, #HN_SVOL]
    ldp s2, s3, [x0, #HN_VOL]
    ldr s4, [x0, #HN_FADE]
    fmul s0, s0, s2
    fmul s0, s0, s4
    fmul s1, s1, s3
    movi d2, #0
    fmaxnm s0, s0, s2               ; not a number: 0
    fmov s2, #1.0
    fminnm s0, s0, s2
    fmov s2, #0.5
    fmaxnm s1, s1, s2
    fmov s2, #2.0
    fminnm s1, s1, s2
    ret

; hn_apply(x0 HN): hands on what has changed
.p2align 2
hn_apply:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl hn_values
    ldp s5, s6, [x0, #AV_VOL]
    stp s0, s1, [x0, #AV_VOL]
    ldr w9, [x0, #HN_FLAGS]
    fcmp s0, s5
    fccmp s1, s6, #0, eq
    and w10, w9, #HF_MOVED
    ccmp w10, #0, #0, eq
    b.eq 1f
    and w9, w9, #~HF_MOVED
    str w9, [x0, #HN_FLAGS]
    ldr w9, [x0, #HN_STATE]
    cmp w9, #HS_PLAY
    b.ne 1f
    ldr s2, [x0, #AV_POS]
    ldp s3, s4, [x0, #AV_POS+4]
    ldr w0, [x0, #AV_CTL]
    bl _audio_ctl_set
1:  ldp x29, x30, [sp], #16
    ret

; hn_launch(x0 HN, x1 PCM*) -> 1, or 0 and it is over: all voices are in use
.p2align 2
hn_launch:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    str x1, [x19, #AV_PCM]
    bl hn_values
    stp s0, s1, [x19, #AV_VOL]
    ldr s2, [x19, #AV_POS]
    ldp s3, s4, [x19, #AV_POS+4]
    ldr w0, [x19, #AV_CTL]
    bl _audio_ctl_set
    mov x0, x19
    bl _audio_voice
    mov w9, #HS_PLAY
    cmp w0, #0
    csel w9, w9, wzr, ne
    str w9, [x19, #HN_STATE]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; handles_waiting(): starts those whose file is in the cache now
.p2align 2
handles_waiting:
    ENTER
    ADR x19, hns
    ADR x9, hn_top
    ldr w20, [x9]
    mov w21, #0                     ; that still wait
1:  cbz w20, 9f
    ldr w9, [x19, #HN_STATE]
    ldr w10, [x19, #HN_FLAGS]
    cmp w9, #HS_WAIT
    b.ne 3f
    tbnz w10, #1, 3f                ; HF_STREAM: streams_run
    ldr w9, [x19, #HN_FILE]
    ADR x10, fls
    ldr x10, [x10]
    AT 1, 10, 9, FL_SIZE
    ldr w9, [x1, #FL_STATE]
    cmp w9, #FS_READY
    b.eq 2f
    cmp w9, #FS_LOADING
    cinc w21, w21, eq
    b.eq 3f
    str wzr, [x19, #HN_STATE]       ; damaged, or it did not fit
    b 3f
2:  ADR x9, tick
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    str w10, [x1, #FL_USED]
    ldr x1, [x1, #FL_PCM]
    mov x0, x19
    bl hn_launch
    ADR x9, _se_stats
    mov w10, #SS_FULL
    mov w11, #SS_STARTED
    cmp w0, #0
    csel w10, w10, w11, eq
    ldr w11, [x9, x10]
    add w11, w11, #1
    str w11, [x9, x10]
3:  add x19, x19, #HN_SIZE
    sub w20, w20, #1
    b 1b
9:  ADR x9, hn_wait
    str w21, [x9]
    LEAVE

; _se_start(w0 event, w1 CAT_* or -1, d0-d2 position, s3 volume, s4 pitch, w2 SEF_*) -> handle, or 0 when there is
; nothing to play or nothing left to play it with. As _se_play, but it can be moved, faded and stopped, may
; begin silent, and starts when its file is there, however late. How far it is heard comes from the volume now.
FN _se_start
    orr w2, w2, #SEF_FORCE
    ; falls through

; hstart(the same) -> the same
.p2align 2
hstart:
    ENTER PD_SIZE+PK_SIZE
    fmov s8, s3
    fmov s9, s4
    mov w20, w0
    mov w21, w2
    mov x3, sp
    bl prep
    cbz w0, 99f
    ; A free number: never used, or its voice is over
    mov w22, #1
    ADR x19, hns+HN_SIZE
1:  ldr w9, [x19, #HN_STATE]
    cbz w9, 3f
    cmp w9, #HS_WAIT
    b.eq 2f
    ldr w10, [x19, #HN_FLAGS]
    cmp w9, #HS_END
    b.eq 11f
    tbnz w10, #0, 2f                ; HF_ENT: over only when nobody asks for it
11: mov w0, w22
    bl _audio_ctl_done
    cbnz w0, 3f
2:  add x19, x19, #HN_SIZE
    add w22, w22, #1
    cmp w22, #NUM_CTLS
    b.lo 1b
    b 80f
3:  ldp q0, q1, [sp]
    ldr q2, [sp, #32]
    stp q0, q1, [x19]
    str q2, [x19, #32]
    str w22, [x19, #AV_CTL]
    ldr w9, [x19, #HN_HANDLE]
    bic w9, w9, #NUM_CTLS-1
    add w9, w9, #NUM_CTLS
    orr w23, w9, w22
    mov w9, #HS_WAIT
    stp w23, w9, [x19, #HN_HANDLE]
    stp w20, wzr, [x19, #HN_EVENT]
    ldp s0, s1, [sp, #PD_SIZE+PK_VOL]
    stp s0, s1, [x19, #HN_SVOL]
    stp s8, s9, [x19, #HN_VOL]
    fmov s0, #1.0
    movi d1, #0
    stp s0, s1, [x19, #HN_FADE]
    str s0, [x19, #HN_FTO]
    ldp w24, w25, [sp, #PD_SIZE+PK_FILE]
    str w24, [x19, #HN_FILE]
    and w9, w25, #VRF_STREAM
    stp w9, wzr, [x19, #HN_FLAGS]
    str wzr, [x19, #HN_SEEN]
    ADR x9, hn_top
    ldr w10, [x9]
    add w11, w22, #1
    cmp w10, w11
    csel w10, w10, w11, hi
    str w10, [x9]

    tbz w25, #1, 4f
    ldr w9, [x19, #AV_FLAGS]        ; its loader starts it over, not the mixer
    and w9, w9, #~AVF_LOOP
    orr w9, w9, #AVF_STREAM
    str w9, [x19, #AV_FLAGS]
    mov w0, w24
    mov x1, x19
    ubfx w2, w21, #1, #1            ; SEF_LOOP
    mov w3, w23
    bl stream_open
    cbz w0, 7f
    b 6f
4:  ADR x9, fls
    ldr x9, [x9]
    AT 9, 9, 24, FL_SIZE
    ldr w9, [x9, #FL_STATE]
    cmp w9, #FS_FAILED
    b.eq 7f
    cbnz w9, 5f
    mov w0, w24
    bl request
    cbz w0, 70f
5:  ADR x9, hn_wait
    mov w10, #1
    str w10, [x9]
    bl waiting                      ; at once when it is in the cache
    ldr w9, [x19, #HN_STATE]
    cbz w9, 80f
6:  mov w0, w23
    b 99f
70: COUNT SS_FULL
7:  str wzr, [x19, #HN_STATE]
80: mov w0, #0
99: LEAVE

; _se_playing(w0 handle) -> 1 until it has ended or was told to stop, also while it waits for its file
FN _se_playing
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl hn_get
    mov w0, #0
    cbz x9, 1f
    mov w0, #1
    ldr w10, [x9, #HN_STATE]
    cmp w10, #HS_PLAY
    b.ne 1f
    ldr w0, [x9, #AV_CTL]
    bl _audio_ctl_done
    eor w0, w0, #1
1:  ldp x29, x30, [sp], #16
    ret

; _se_stop(w0 handle): it fades out within 35 ms. The handle is void from now on.
FN _se_stop
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl hn_get
    cbz x9, 1f
    ldr w10, [x9, #HN_STATE]
    cmp w10, #HS_PLAY
    mov w10, #HS_END
    csel w10, w10, wzr, eq
    str w10, [x9, #HN_STATE]
    b.ne 1f
    ldr w0, [x9, #AV_CTL]
    bl _audio_ctl_stop
1:  ldp x29, x30, [sp], #16
    ret

; _se_set(w0 handle, s0 volume, s1 pitch): glides there within 40 and 125 ms
FN _se_set
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl hn_get
    cbz x9, 1f
    stp s0, s1, [x9, #HN_VOL]
    mov x0, x9
    bl hn_apply
1:  ldp x29, x30, [sp], #16
    ret

; _se_move(w0 handle, d0-d2 position)
FN _se_move
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl hn_get
    cbz x9, 1f
    bl hn_place
    mov x0, x9
    bl hn_apply
1:  ldp x29, x30, [sp], #16
    ret

; hn_place(x9 HN, d0-d2): stores the position, unless it is infinite or not a number. Leaf, keeps x9.
.p2align 2
hn_place:
    fcvt s0, d0
    fcvt s1, d1
    fcvt s2, d2
    fadd s3, s0, s1
    fadd s3, s3, s2
    fsub s3, s3, s3
    fcmp s3, #0.0
    b.ne 1f
    ldr s3, [x9, #AV_POS]
    ldp s4, s5, [x9, #AV_POS+4]
    fcmp s0, s3
    fccmp s1, s4, #0, eq
    fccmp s2, s5, #0, eq
    b.eq 1f
    str s0, [x9, #AV_POS]
    stp s1, s2, [x9, #AV_POS+4]
    ldr w10, [x9, #HN_FLAGS]
    orr w10, w10, #HF_MOVED
    str w10, [x9, #HN_FLAGS]
1:  ret

; _se_fade(w0 handle, s0 factor 0..1, w1 ticks): moves a factor on its volume there evenly, 1 to begin with. At 0 it ends.
FN _se_fade
    str x30, [sp, #-16]!
    bl hn_get
    ldr x30, [sp], #16
    cbz x9, 1f
    movi d1, #0
    fmaxnm s0, s0, s1
    fmov s1, #1.0
    fminnm s0, s0, s1
    cmp w1, #1
    csinc w1, w1, wzr, gt
    ldr s1, [x9, #HN_FADE]
    fsub s1, s0, s1
    scvtf s2, w1
    fdiv s1, s1, s2
    stp s1, s0, [x9, #HN_FSTEP]
1:  ret

; handles_tick(w0 1 = also ends the sounds of entities nobody asked for in this tick): fades
.p2align 2
handles_tick:
    ENTER
    mov w22, w0
    ADR x19, hns
    ADR x9, hn_top
    ldr w20, [x9]
    ADR x9, seen_tick
    ldr w21, [x9]
    mov w23, #0
    mov w24, #0                     ; one past the last in use
1:  cmp w23, w20
    b.hs 9f
    ldr w9, [x19, #HN_STATE]
    cbz w9, 5f
    ldr w0, [x19, #HN_HANDLE]
    cmp w9, #HS_END
    b.eq 3f
    ldr w10, [x19, #HN_FLAGS]
    tbz w10, #0, 2f                 ; HF_ENT
    cbz w22, 4f
    ldr w11, [x19, #HN_SEEN]
    cmp w11, w21
    b.eq 4f
    bl _se_stop
    b 4f
2:  tbz w10, #3, 23f                ; HF_WET
    ADR x11, amb
    ldr w11, [x11, #AM_WET]
    cbnz w11, 23f
    bl _se_stop
    b 4f
23: cmp w9, #HS_PLAY
    b.ne 20f
3:  ldr w0, [x19, #AV_CTL]          ; over?
    bl _audio_ctl_done
    cbz w0, 20f
    str wzr, [x19, #HN_STATE]
    b 5f
20: ldp s0, s1, [x19, #HN_FADE]
    ldr s2, [x19, #HN_FTO]
    fcmp s1, #0.0
    b.eq 4f
    fadd s0, s0, s1
    fsub s3, s2, s0                 ; there when less than half a step is left
    fdiv s3, s3, s1
    fmov s4, #0.5
    fcmp s3, s4
    b.gt 21f
    fmov s0, s2
    str wzr, [x19, #HN_FSTEP]
21: str s0, [x19, #HN_FADE]
    fcmp s0, #0.0
    b.eq 22f
    mov x0, x19
    bl hn_apply
    b 4f
22: ldr w0, [x19, #HN_HANDLE]
    bl _se_stop
4:  add w24, w23, #1
5:  add x19, x19, #HN_SIZE
    add w23, w23, #1
    b 1b
9:  ADR x9, hn_top
    str w24, [x9]
    cbz w22, 99f
    ADR x9, seen_tick
    add w21, w21, #1
    str w21, [x9]
99: LEAVE

; ---------------------------------------------------------------- loops of entities

; ent_loop(w0 event, w1 id, w2 SEF_*, w3 CAT_*, d0-d2 position, s3 volume, s4 pitch): the sound an entity makes in
; this tick. Begins it when it can be heard, and ends it when it could not be for a second. When this is not
; called in a tick it ends.
.p2align 2
ent_loop:
    ENTER
    mov w20, w0
    mov w21, w1
    mov w22, w2
    mov w23, w3
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    fmov s11, s3
    fmov s12, s4
    ; Can it be heard? x24 = 1. The distance in d13
    ADR x9, finals
    ldr s0, [x9, w23, uxtw #2]
    movi d13, #0
    fcmp s0, #0.0
    fccmp s11, s13, #4, gt
    cset w24, gt
    orr w9, w22, w22, lsr #3
    tbnz w9, #0, 1f
    ADR x9, ear_known
    ldr w9, [x9]
    cbz w9, 1f
    ADR x9, ear
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    fsub d0, d0, d8
    fsub d1, d1, d9
    fsub d2, d2, d10
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d13, d0
1:  ADR x19, hns
    ADR x9, hn_top
    ldr w25, [x9]
    ADR x9, seen_tick
    ldr w26, [x9]
2:  cbz w25, 5f
    ldr w9, [x19, #HN_FLAGS]
    ldr w10, [x19, #HN_STATE]
    ldp w11, w12, [x19, #HN_EVENT]
    and w9, w9, #HF_ENT
    cmp w11, w20
    ccmp w12, w21, #0, eq
    ccmp w9, #0, #4, eq
    b.eq 3f
    sub w10, w10, #HS_WAIT
    cmp w10, #HS_PLAY-HS_WAIT
    b.ls 4f
3:  add x19, x19, #HN_SIZE
    sub w25, w25, #1
    b 2b

4:  str w26, [x19, #HN_SEEN]        ; it is there already
    stp s11, s12, [x19, #HN_VOL]
    mov x9, x19
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl hn_place
    mov x0, x19
    bl hn_apply
    tbz w22, #1, 9f                 ; one that plays once goes on
    ldr s0, [x19, #AV_MAX]
    fmov s1, #8.0
    fcmp s0, #0.0
    fadd s0, s0, s1
    fcvt d0, s0
    fccmp d13, d0, #4, ge
    cset w9, gt                     ; out of hearing
    bics w9, w24, w9
    ldr w10, [x19, #HN_QUIET]
    csinc w10, wzr, w10, ne
    str w10, [x19, #HN_QUIET]
    cmp w10, #QUIET_TICKS
    b.ls 9f
    ldr w0, [x19, #HN_HANDLE]
    bl _se_stop
    b 9f

5:  cbz w24, 9f
    fmov d0, #31.0
    fadd d0, d0, d0
    fcmp d13, d0
    b.gt 9f                         ; prep asks more precisely
    mov w0, w20
    mov w1, w23
    mov w2, w22
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    fmov s3, s11
    fmov s4, s12
    bl hstart
    cbz w0, 9f
    bl hn_get
    cbz x9, 9f
    ldr w10, [x9, #HN_FLAGS]
    orr w10, w10, #HF_ENT
    stp w10, wzr, [x9, #HN_FLAGS]
    str w21, [x9, #HN_ID]
    str w26, [x9, #HN_SEEN]
9:  LEAVE

; _se_ent(w0 SK_*, w1 entity id, w2 SKF_*, d0-d2 position, s3 speed): every tick before _se_tick, for each cart and
; bee and what else sound.inc lists. One that is not named in a tick falls silent.
FN _se_ent
    ADR x9, on
    ldr w9, [x9]
    cbz w9, 1f
    sub w9, w0, #1
    cmp w9, #SK_NAUTILUS
    b.lo 2f
1:  ret
2:  ENTER
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    movi d0, #0
    fmaxnm s11, s3, s0              ; also when it is not a number
    mov w19, w1
    mov w20, w2
    ADR x21, fixed_ids
    FBITS 12, 0x3c23d70a            ; 0.01, the least speed that is heard
    fmov s4, #1.0
    fmov s13, #1.0
    cmp w0, #SK_BEE
    b.eq 20f
    cmp w0, #SK_GUARDIAN
    b.eq 30f
    cmp w0, #SK_SNIFFER
    b.eq 40f
    b.hi 50f

    ; MinecartSoundInstance and, for who sits in it, RidingMinecartSoundInstance
    movi d3, #0
    fcmp s11, s12
    b.lt 1f
    fmov s3, #0.5
    fminnm s3, s11, s3
    FBITS 0, 0x3f333333             ; 0.7
    fmul s3, s3, s0
1:  ldr w0, [x21, #4*X_CART]
    mov w2, #SEF_LOOP
    bl 90f
    tbz w20, #2, 99f
    movi d3, #0
    fcmp s11, s12
    b.lt 1f
    fminnm s3, s11, s13
    fmov s0, #0.75
    fmul s3, s3, s0
1:  fmov s4, #1.0
    ADR x9, amb                     ; the player's eyes, not the cart
    ldr w9, [x9, #AM_WET]
    cmp w9, #0
    mov w9, #4*X_INSIDE
    mov w10, #4*X_INSIDE_WET
    csel w9, w9, w10, eq
    ldr w0, [x21, x9]
    mov w2, #SEF_LOOP|SEF_FLAT
    b 80f

20: tst w20, #SKF_BABY              ; BeeSoundInstance
    FBITS 0, 0x3f333333             ; 0.7
    FBITS 1, 0x3f8ccccd             ; 1.1
    FBITS 2, 0x3f8ccccd             ; 1.1
    FBITS 3, 0x3fc00000             ; 1.5
    fcsel s0, s2, s0, ne
    fcsel s1, s3, s1, ne
    movi d3, #0
    movi d4, #0
    fcmp s11, s12
    b.lt 1f
    fmaxnm s4, s11, s0
    fminnm s4, s4, s1
    fsub s1, s1, s0
    fmul s4, s4, s1
    fadd s4, s4, s0
    fmov s3, #0.5
    fminnm s3, s11, s3
    FBITS 0, 0x3f99999a             ; 1.2
    fmul s3, s3, s0
1:  tst w20, #SKF_ANGRY
    mov w9, #4*X_BEE
    mov w10, #4*X_BEE_ANGRY
    csel w9, w9, w10, eq
    ldr w0, [x21, x9]
    mov w2, #SEF_LOOP
    b 80f

30: fmul s3, s11, s11               ; GuardianAttackSoundInstance
    fmov s4, #0.5
    fmul s4, s11, s4
    FBITS 0, 0x3f333333             ; 0.7
    fadd s4, s4, s0
    ldr w0, [x21, #4*X_GUARDIAN]
    mov w2, #SEF_LOOP|SEF_FLAT
    mov w3, #CAT_HOSTILE
    b 81f

40: fmov s3, #1.0                   ; SnifferSoundInstance
    ldr w0, [x21, #4*X_SNIFFER]
    mov w2, #0
    b 80f

50: ubfx w9, w20, #3, #1            ; RidingEntitySoundInstance: the ghast in the air, the nautilus under water
    cmp w0, #SK_NAUTILUS
    cset w10, eq
    cmp w9, w10
    movi d3, #0
    b.ne 1f
    fcmp s11, s12
    b.lt 1f
    fminnm s3, s11, s13
    fmov s0, #5.0
    fmul s3, s3, s0
1:  cmp w10, #0
    mov w9, #4*X_GHAST
    mov w10, #4*X_NAUTILUS
    csel w9, w9, w10, eq
    ldr w0, [x21, x9]
    mov w2, #SEF_LOOP|SEF_FLAT
80: mov w3, #CAT_NEUTRAL
81: bl 91f
99: LEAVE
90: mov w3, #CAT_NEUTRAL
91: mov w1, w19
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    b ent_loop

; ---------------------------------------------------------------- the tick

; _se_tick(const TK*): once a client tick, 20 times a second, also on the title screen and while the game stands
; still. After the calls of _se_ent.
FN _se_tick
    ADR x9, on
    ldr w9, [x9]
    cbnz w9, 1f
    ret
1:  ENTER
    mov x19, x0
    ldr w20, [x19, #TK_FLAGS]
    mov w0, #0
    mov w9, #((1<<NUM_CATS)-1) & ~(1<<CAT_MUSIC | 1<<CAT_UI)
    tst w20, #TKF_PAUSED
    csel w0, w9, w0, ne
    bl _audio_hold
    bl drain
    tbz w20, #0, 2f                 ; TKF_WORLD
    ldp w0, w1, [x19, #TK_DIM]
    bl attributes
2:  mov x0, x19
    bl music_tick
    tst w20, #TKF_PAUSED
    b.ne 9f
    tbnz w20, #0, 3f
    bl ambience_reset
    b 4f
3:  mov x0, x19
    bl ambience
    mov x0, x19
    bl elytra
4:  mov w0, #1
    bl handles_tick
9:  LEAVE

; elytra(TK*): ElytraOnPlayerSoundInstance
.p2align 2
elytra:
    ENTER
    mov x19, x0
    ADR x20, amb
    ldr w9, [x19, #TK_FLAGS]
    ubfx w9, w9, #2, #1             ; TKF_GLIDING
    ldp w10, w11, [x20, #AM_GLIDE]  ; and AM_GLIDED
    str w9, [x20, #AM_GLIDED]
    cbnz w10, 1f
    bics wzr, w9, w11
    b.eq 9f                         ; not taking off
1:  add w10, w10, #1
    cmp w10, #20
    ccmp w9, #0, #0, gt
    csel w10, wzr, w10, eq          ; landed
    str w10, [x20, #AM_GLIDE]
    subs w10, w10, #20
    b.lt 9f                         ; nothing in the first second
    ldr d0, [x19, #TK_SPEED2]
    fcvt s0, d0
    FBITS 1, 0x33d6bf95             ; 1e-7
    fcmp s0, s1
    b.lt 9f
    b.vs 9f
    fmov s1, #0.25
    fmul s0, s0, s1
    fmov s1, #1.0
    fminnm s3, s0, s1
    cmp w10, #20
    b.ge 2f
    scvtf s0, w10
    fmov s2, #20.0
    fdiv s0, s0, s2
    fmul s3, s3, s0
2:  FBITS 0, 0x3f4ccccd             ; 0.8
    fsub s4, s3, s0
    fadd s4, s4, s1
    fcmp s3, s0
    fcsel s4, s4, s1, gt
    ADR x9, fixed_ids
    ldr w0, [x9, #4*X_ELYTRA]
    mov w1, #ID_SELF
    mov w2, #SEF_LOOP
    mov w3, #CAT_PLAYERS
    ldp d0, d1, [x19]
    ldr d2, [x19, #16]
    bl ent_loop
9:  LEAVE

; ---------------------------------------------------------------- attributes of the place

; attributes(w0 dimension, w1 biome or -1): brings `ba` up to date. A biome's attribute replaces its dimension's as
; a whole. Reads the pack only when one of the two has changed.
.p2align 2
attributes:
.set AT_TEXT, 16
    ENTER AT_TEXT+256
    add w9, w1, #1
    add w10, w0, #1
    orr x21, x9, x10, lsl #32
    ADR x9, ba_key
    ldr x10, [x9]
    cmp x10, x21
    b.eq 9f
    str x21, [x9]
    mov w20, w1
    ADR x19, ba
    bl attributes_clear
    ADR x9, dimensions
    cmp w0, #3
    b.hs 1f
    ldr x0, [x9, w0, uxtw #3]
    bl attributes_read
1:  tbnz w20, #31, 9f
    mov w0, #SEC_BIOMES
    mov x1, sp
    bl _pack_sec
    cbz x0, 9f
    ldr x9, [sp]
    lsr x9, x9, #6
    cmp x9, w20, uxtw
    b.ls 9f
    add x9, x0, x20, lsl #6
    ldr w0, [x9, #BI_NAME]
    bl _pack_str
    mov x21, x0
    mov w1, #':'
    bl _strchr
    cmp x0, #0
    csinc x21, x21, x0, eq
    str x21, [sp]
    add x0, sp, #AT_TEXT
    mov x1, #256
    CSTR x2, "worldgen/biome/%s"
    bl _snprintf
    add x0, sp, #AT_TEXT
    bl attributes_read
9:  LEAVE

; attributes_clear(): `ba` without anything. Keeps w0 and w1.
.p2align 2
attributes_clear:
    ADR x9, ba
    fmov s0, #1.0
    mov w10, #-1
    str w10, [x9, #BA_MUSIC]
    str w10, [x9, #BA_MUSIC+MU_SIZE]
    str w10, [x9, #BA_MUSIC+2*MU_SIZE]
    str s0, [x9, #BA_VOLUME]
    stp w10, w10, [x9, #BA_LOOP]
    str wzr, [x9, #BA_ADDS]
    ret

; attributes_read(cstr file): lays its audio attributes over `ba`
.p2align 2
attributes_read:
.set AR_LEN, 24                     ; after a JV
.set AR_PATH, 32
    ENTER 64
    ADR x19, ba
    add x1, sp, #AR_LEN
    bl _json_file
    cbz x0, 9f
    mov x20, x0
    ldr x21, [sp, #AR_LEN]

    CSTR x2, "attributes|minecraft:audio/background_music"
    bl 80f
    cbz w0, 3f
    ldp x22, x23, [sp]
    ADR x24, music_kinds
    mov w25, #0
1:  add x26, x19, w25, uxtw #4      ; its MU
    mov w9, #-1
    str w9, [x26, #MU_EVENT]
    mov x0, x22
    mov x1, x23
    ldr x2, [x24, w25, uxtw #3]
    mov x3, sp
    bl _json_find
    cmp w0, #1
    b.ne 2f
    ldp x27, x28, [sp]
    mov x0, x27
    mov x1, x28
    CSTR x2, "sound"
    bl event_at
    str w0, [x26, #MU_EVENT]
    mov x0, x27
    mov x1, x28
    CSTR x2, "min_delay"
    movi d0, #0
    bl number_at
    fcvtzs w9, d0
    str w9, [x26, #MU_MIN]
    mov x0, x27
    mov x1, x28
    CSTR x2, "max_delay"
    movi d0, #0
    bl number_at
    fcvtzs w9, d0
    str w9, [x26, #MU_MAX]
    mov x0, x27
    mov x1, x28
    CSTR x2, "replace_current_music"
    mov x3, sp
    bl _json_find
    ldr w9, [sp, #JV_TYPE]
    cmp w0, #1
    mov w10, #'t'
    ccmp w9, w10, #0, eq
    cset w9, eq
    str w9, [x26, #MU_REPLACE]
2:  add w25, w25, #1
    cmp w25, #3
    b.lo 1b

3:  mov x0, x20
    mov x1, x21
    CSTR x2, "attributes|minecraft:audio/music_volume"
    ldr s0, [x19, #BA_VOLUME]
    fcvt d0, s0
    bl number_at
    fcvt s0, d0
    movi d1, #0
    fmaxnm s0, s0, s1
    fmov s1, #1.0
    fminnm s0, s0, s1
    str s0, [x19, #BA_VOLUME]

    CSTR x2, "attributes|minecraft:audio/ambient_sounds"
    bl 80f
    cbz w0, 9f
    ldp x22, x23, [sp]
    mov x0, x22
    mov x1, x23
    CSTR x2, "loop"
    bl event_at
    str w0, [x19, #BA_LOOP]
    mov x0, x22
    mov x1, x23
    CSTR x2, "mood|sound"
    bl event_at
    str w0, [x19, #BA_MOOD]
    mov x0, x22
    mov x1, x23
    CSTR x2, "mood|tick_delay"
    mov w9, #6000
    scvtf d0, w9
    bl number_at
    fcvtzs w9, d0
    cmp w9, #1
    csinc w9, w9, wzr, gt
    str w9, [x19, #BA_DELAY]
    mov x0, x22
    mov x1, x23
    CSTR x2, "mood|block_search_extent"
    fmov d0, #8.0
    bl number_at
    fcvtzs w9, d0
    mov w10, #1000
    cmp w9, #0
    csel w9, w9, wzr, gt
    cmp w9, w10
    csel w9, w9, w10, lt
    str w9, [x19, #BA_EXTENT]
    mov x0, x22
    mov x1, x23
    CSTR x2, "mood|offset"
    fmov d0, #2.0
    bl number_at
    str d0, [x19, #BA_OFFSET]

    ; One addition or a list of them
    str wzr, [x19, #BA_ADDS]
    mov x0, x22
    mov x1, x23
    CSTR x2, "additions"
    mov x3, sp
    bl _json_find
    cmp w0, #1
    b.ne 9f
    ldp x22, x23, [sp]
    ldr w9, [sp, #JV_TYPE]
    mov w25, #0
    cmp w9, #'a'
    b.eq 5f
    mov x27, x22
    mov x28, x23
    mov w25, #MAX_ADDS
    b 6f
5:  mov w9, #'0'                    ; the path of an element is its number
    add w9, w9, w25
    str w9, [sp, #AR_PATH]
    add w25, w25, #1
    mov x0, x22
    mov x1, x23
    add x2, sp, #AR_PATH
    mov x3, sp
    bl _json_find
    cmp w0, #1
    b.ne 9f
    ldp x27, x28, [sp]
6:  ldr w26, [x19, #BA_ADDS]
    add x26, x19, w26, uxtw #4
    mov x0, x27
    mov x1, x28
    CSTR x2, "sound"
    bl event_at
    str w0, [x26, #BA_ADD+8]
    tbnz w0, #31, 7f
    mov x0, x27
    mov x1, x28
    CSTR x2, "tick_chance"
    movi d0, #0
    bl number_at
    str d0, [x26, #BA_ADD]
    ldr w9, [x19, #BA_ADDS]
    add w9, w9, #1
    str w9, [x19, #BA_ADDS]
7:  cmp w25, #MAX_ADDS
    b.lo 5b
9:  LEAVE
80: str x30, [sp, #AR_PATH+16]      ; is there such an object (path x2)? JV at sp
    mov x0, x20
    mov x1, x21
    mov x3, sp
    bl _json_find
    ldr w9, [sp, #JV_TYPE]
    cmp w0, #1
    mov w10, #'o'
    ccmp w9, w10, #0, eq
    cset w0, eq
    ldr x30, [sp, #AR_PATH+16]
    ret

; number_at(text, length, path, d0 otherwise) -> d0. Not a number or too large for an i32: otherwise.
.p2align 2
number_at:
    ENTER 32
    fmov d8, d0
    mov x3, sp
    bl _json_find
    ldr w9, [sp, #JV_TYPE]
    cmp w0, #1
    mov w10, #'n'
    ccmp w9, w10, #0, eq
    b.ne 9f
    ldr x0, [sp, #JV_PTR]
    mov x1, #0
    bl _strtod
    MOV32 w9, 0x7fffffff
    scvtf d1, w9
    fabs d2, d0
    fcmp d2, d1
    fcsel d8, d0, d8, ls
9:  fmov d0, d8
    LEAVE

; event_at(text, length, path) -> event or -1. The value is its name or {"sound_id": its name}.
.p2align 2
event_at:
    ENTER 32+128
    mov x3, sp
    bl _json_find
    cmp w0, #1
    b.ne 8f
    ldr w9, [sp, #JV_TYPE]
    cmp w9, #'o'
    b.ne 1f
    ldp x0, x1, [sp]
    CSTR x2, "sound_id"
    mov x3, sp
    bl _json_find
    cmp w0, #1
    b.ne 8f
1:  mov x0, sp
    add x1, sp, #32
    mov w2, #128
    bl _json_str
    tbnz w0, #31, 8f
    mov w1, w0
    add x0, sp, #32
    mov x2, #0
    mov w3, #0
    bl event_find
    b 9f
8:  mov w0, #-1
9:  LEAVE

; ---------------------------------------------------------------- music

; music_tick(TK*): Minecraft.getSituationalMusic and MusicManager.tick
.p2align 2
music_tick:
    ENTER
    mov x19, x0
    ADR x20, music
    ldr w9, [x19, #TK_FLAGS]
    fmov s8, #1.0
    ADR x21, screen_music
    tst w9, #TKF_CREDITS
    b.ne 1f
    add x21, x21, #MU_SIZE
    tbz w9, #0, 1f                  ; TKF_WORLD
    ADR x10, ba
    ldr s8, [x10, #BA_VOLUME]
    add x21, x21, #MU_SIZE          ; the dragon
    ldr w11, [x19, #TK_DIM]
    tst w9, #TKF_BOSS
    ccmp w11, #2, #0, ne
    b.eq 1f
    add x21, x10, #BA_MUSIC+2*MU_SIZE
    ldr w11, [x21, #MU_EVENT]
    tst w9, #TKF_UNDERWATER
    ccmp w11, #0, #8, ne
    b.ge 2f
    add x21, x10, #BA_MUSIC+MU_SIZE
    ldr w11, [x21, #MU_EVENT]
    tst w9, #TKF_CREATIVE
    ccmp w11, #0, #8, ne
    b.ge 2f
    add x21, x10, #BA_MUSIC
    ldr w11, [x21, #MU_EVENT]
    tbz w11, #31, 2f
    mov x1, #0                      ; quiet here
    b 3f
1:  ldr w9, [x21]                   ; a fixed one: its number in fixed_ids first
    ADR x10, fixed_ids
    ldr w9, [x10, w9, uxtw #2]
    ldp w10, w11, [x21, #4]
    ldr w12, [x21, #12]
    ADR x21, screen_mu
    stp w9, w10, [x21]
    stp w11, w12, [x21, #8]
2:  mov x1, x21
3:  mov x22, x1
    ldr w0, [x20, #MM_HANDLE]
    bl _se_playing
    mov w3, w0
    ldr w9, [x19, #TK_FLAGS]
    ubfx w2, w9, #7, #1             ; TKF_LOADING
    mov x0, x20
    mov x1, x22
    fmov s0, s8
    bl _se_music_step
    mov w23, w0
    tbz w23, #0, 4f
    ldr w0, [x20, #MM_HANDLE]
    bl _se_stop
4:  tbz w23, #2, 5f
    mov w0, #CAT_MUSIC
    bl push
5:  tbz w23, #1, 9f
    ldr w0, [x22, #MU_EVENT]
    mov w1, #CAT_MUSIC
    movi d0, #0
    movi d1, #0
    movi d2, #0
    fmov s3, #1.0
    fmov s4, #1.0
    mov w2, #SEF_RELATIVE
    bl _se_start
    str w0, [x20, #MM_HANDLE]
    cbnz w0, 9f
    mov w9, #-1
    str w9, [x20, #MM_EVENT]
9:  LEAVE

; _se_music_step(MM*, const MU* or NULL, s0 volume, w2 1 = loading, w3 1 = its track still plays) -> what to do: 1 stop
; the track, 2 then start that of the MU, 4 its gain has changed. MusicManager.tick without the sound engine.
FN _se_music_step
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    mov w23, #0
    ldr w24, [x19, #MM_EVENT]
    ldr s1, [x19, #MM_GAIN]
    tbnz w24, #31, 3f
    fcmp s1, s0
    b.eq 3f
    b.gt 1f
    FBITS 2, 0x3a03126f             ; louder: 0.0005 to 0.005 a tick
    FBITS 3, 0x3ba3d70a
    fmaxnm s2, s1, s2
    fminnm s2, s2, s3
    fadd s1, s1, s2
    fminnm s1, s1, s0
    b 2f
1:  FBITS 2, 0x3cf5c28f             ; quieter: 0.03 and 0.97
    fmul s2, s2, s0
    FBITS 3, 0x3f7851ec
    fmul s3, s3, s1
    fadd s1, s2, s3
    fsub s2, s1, s0
    fabs s2, s2
    FBITS 3, 0x38d1b717             ; 0.0001
    fcmp s2, s3
    fccmp s1, s0, #8, pl
    fcsel s1, s0, s1, mi
2:  movi d2, #0
    fmaxnm s1, s1, s2
    fmov s2, #1.0
    fminnm s1, s1, s2
    str s1, [x19, #MM_GAIN]
    FBITS 2, 0x38d1b717
    fcmp s1, s2
    b.hi 20f
    mov w9, #-1                     ; faded out
    str w9, [x19, #MM_EVENT]
    bl 80f
    add w0, w0, #100
    str w0, [x19, #MM_DELAY]
    mov w0, #1
    b 99f
20: mov w23, #4

3:  ldr w9, [x19, #MM_DELAY]
    cbnz x20, 4f
    cmp w9, #100
    mov w10, #100
    csel w9, w9, w10, gt
    str w9, [x19, #MM_DELAY]
    b 9f
4:  tbnz w24, #31, 6f
    ldr w9, [x20, #MU_REPLACE]
    ldr w10, [x20, #MU_EVENT]
    cbz w9, 5f
    cmp w10, w24
    b.eq 5f
    orr w23, w23, #1
    mov w22, #0
    ldr w9, [x20, #MU_MIN]
    mov w1, #0
    add w2, w9, w9, lsr #31
    asr w2, w2, #1
    bl 90f
    str w0, [x19, #MM_DELAY]
5:  cbnz w22, 6f
    mov w24, #-1
    str w24, [x19, #MM_EVENT]
    bl 80f
    ldr w9, [x19, #MM_DELAY]
    cmp w9, w0
    csel w9, w9, w0, lt
    str w9, [x19, #MM_DELAY]
6:  ldr w9, [x19, #MM_DELAY]
    ldr w10, [x20, #MU_MAX]
    cmp w9, w10
    csel w9, w9, w10, lt
    tbz w24, #31, 7f
    cbnz w21, 7f
    sub w9, w9, #1
    cmp w9, #0
    b.gt 7f
    orr w23, w23, #2
    ldr w10, [x20, #MU_EVENT]
    str w10, [x19, #MM_EVENT]
    MOV32 w9, 0x7fffffff
7:  str w9, [x19, #MM_DELAY]
9:  mov w0, w23
99: LEAVE
80: mov w0, #FREQUENCY              ; nextSongDelay -> w0
    cbnz x20, 81f
    ret
81: ldp w1, w2, [x20, #MU_MIN]
    cmp w1, w0
    csel w1, w1, w0, lt
    cmp w2, w0
    csel w2, w2, w0, lt
90: cmp w1, w2                      ; a random number from w1 to w2 -> w0
    b.lt 91f
    mov w0, w1
    ret
91: stp x25, x30, [sp, #-16]!
    mov w25, w1
    mov x0, x19
    sub w1, w2, w1
    add w1, w1, #1
    bl _lr_bound
    add w0, w0, w25
    ldp x25, x30, [sp], #16
    ret

; ---------------------------------------------------------------- ambience

; ambience_reset(): a new player
.p2align 2
ambience_reset:
    ADR x0, amb+AM_MOOD
    mov x1, #AM_SIZE-AM_MOOD
    b _bzero

; ambience(TK*): LocalPlayer.updateIsUnderwater and its ambientSoundHandlers. ambience.rs tick
.p2align 2
ambience:
    ENTER
    mov x19, x0
    ADR x20, amb
    ADR x21, fixed_ids
    ldr w22, [x19, #TK_FLAGS]
    ubfx w23, w22, #1, #1           ; TKF_UNDERWATER
    ldr w24, [x20, #AM_WET]
    str w23, [x20, #AM_WET]
    tbnz w22, #3, 2f                ; TKF_SPECTATOR
    cmp w23, w24
    b.eq 2f
    b.lo 1f
    ldr w9, [x20, #AM_WETLOOP]      ; one that still fades out turns round
    cmp w9, #0
    csinc w9, w9, wzr, ne
    str w9, [x20, #AM_WETLOOP]
    ldr w0, [x21, #4*X_ENTER]
    b 11f
1:  ldr w0, [x21, #4*X_EXIT]
11: mov w1, #CAT_AMBIENT
    bl 90f

2:  ; UnderLiquidAmbientSoundInstance
    ldr w9, [x20, #AM_WETLOOP]
    cbz w9, 3f
    sub w9, w9, #1
    add w10, w9, #1
    sub w11, w9, #2
    cmp w23, #0
    csel w9, w10, w11, ne
    mov w10, #40
    cmp w9, w10
    csel w9, w9, w10, lt
    adds w10, w9, #1
    csel w10, w10, wzr, gt          ; below 0: over
    str w10, [x20, #AM_WETLOOP]
    cmp w9, #0
    b.le 3f
    ldr w0, [x21, #4*X_WETLOOP]
    mov w1, #ID_SELF
    bl 80f

3:  ; UnderwaterAmbientSoundHandler
    ldr w9, [x20, #AM_WAIT]
    sub w9, w9, #1
    str w9, [x20, #AM_WAIT]
    cmp w9, #0
    ccmp w23, #0, #4, le
    b.eq 4f
    mov x0, x20
    bl _lr_float
    FBITS 1, 0x38d1b717             ; 0.0001
    mov w9, #X_RAREST
    fcmp s0, s1
    b.lt 31f
    FBITS 1, 0x3a83126f             ; 0.001
    mov w9, #X_RARE
    fcmp s0, s1
    b.lt 31f
    FBITS 1, 0x3c23d70a             ; 0.01
    mov w9, #X_ADDITION
    fcmp s0, s1
    b.ge 4f
31: str wzr, [x20, #AM_WAIT]
    ldr w0, [x21, w9, uxtw #2]
    mov w1, #CAT_AMBIENT
    mov w2, #SEF_RELATIVE
    movi d0, #0
    movi d1, #0
    movi d2, #0
    fmov s3, #1.0
    fmov s4, #1.0
    bl hstart
    cbz w0, 4f
    bl hn_get
    cbz x9, 4f
    ldr w10, [x9, #HN_FLAGS]
    orr w10, w10, #HF_WET
    str w10, [x9, #HN_FLAGS]

4:  ; BubbleColumnAmbientSoundHandler
    ldr w9, [x19, #TK_BUBBLE]
    ldp w10, w11, [x20, #AM_BUBBLE] ; and AM_SEEN
    cmp w9, #0
    cset w12, ne
    mov w13, #1
    stp w12, w13, [x20, #AM_BUBBLE]
    bic w12, w12, w10
    and w12, w12, w11
    tst w22, #TKF_SPECTATOR
    ccmp w12, #0, #4, eq
    b.eq 5f
    cmp w9, #1
    mov w9, #4*X_BUBBLE_UP
    mov w10, #4*X_BUBBLE_DOWN
    csel w9, w9, w10, eq
    ldr w0, [x21, x9]
    mov w1, #CAT_PLAYERS
    bl 90f

5:  ; BiomeAmbientSoundsHandler: the loop
    ADR x24, ba
    ldr w9, [x24, #BA_LOOP]
    add w9, w9, #1
    ldr w10, [x20, #AM_LOOP]
    cmp w9, w10
    b.eq 57f
    str w9, [x20, #AM_LOOP]
    add x10, x20, #AM_LOOPS
    mov w11, #BLOOPS
    mov x12, #0                     ; the one for the new loop
    mov w15, #0x10000               ; its fade
51: ldp w13, w14, [x10]
    cbz w13, 52f
    cmp w14, #40                    ; all others fade out
    mov w16, #40
    csel w14, w14, w16, lt
    mov w16, #-1
    stp w14, w16, [x10, #4]
    cmp w13, w9
    b.ne 53f
    mov x12, x10
    mov w15, #-2
    b 54f
52: mov w14, #-1
53: cmp w14, w15                    ; else a free one, or the faintest
    b.ge 54f
    mov x12, x10
    mov w15, w14
54: add x10, x10, #16
    subs w11, w11, #1
    b.ne 51b
    cbz w9, 57f
    ldp w13, w14, [x12]
    cmp w13, w9
    csel w14, w14, wzr, eq
    cmp w14, #0
    csel w14, w14, wzr, gt
    mov w15, #1
    stp w9, w14, [x12]
    str w15, [x12, #8]
57: add x25, x20, #AM_LOOPS
    mov w26, #BLOOPS
58: ldp w0, w9, [x25]
    cbz w0, 59f
    ldr w10, [x25, #8]
    tbz w9, #31, 581f
    stp wzr, wzr, [x25]             ; over
    b 59f
581:add w9, w9, w10
    MOV32 w10, 0x100000             ; far from an overflow
    cmp w9, w10
    csel w9, w9, w10, lt
    str w9, [x25, #4]
    cmp w9, #0
    b.le 59f
    sub w0, w0, #1
    mov w1, #ID_BIOME
    bl 80f
59: add x25, x25, #16
    subs w26, w26, #1
    b.ne 58b

    ; Its additions
    ldr w25, [x24, #BA_ADDS]
    add x26, x24, #BA_ADD
6:  cbz w25, 7f
    mov x0, x20
    bl _lr_double
    ldr d1, [x26]
    fcmp d0, d1
    b.ge 61f
    ldr w0, [x26, #8]
    mov w1, #CAT_AMBIENT
    fmov s3, #1.0
    fmov s4, #1.0
    bl at_ear
61: add x26, x26, #16
    sub w25, w25, #1
    b 6b

7:  ; The mood: gets worse in the dark until a sound comes from there
    ldr w9, [x24, #BA_MOOD]
    ldr x10, [x19, #TK_LIGHT]
    tbnz w9, #31, 99f
    cbz x10, 99f
    ldr w25, [x24, #BA_EXTENT]
    scvtf d11, w25
    lsl w26, w25, #1
    add w26, w26, #1
    ldr d8, [x19]
    ldr d9, [x19, #TK_EYEY]
    ldr d10, [x19, #16]
.irp n, 12, 13, 14
    mov x0, x20
    mov w1, w26
    bl _lr_bound
    scvtf d\n, w0
.endr
    fadd d12, d8, d12
    fsub d12, d12, d11
    fadd d13, d9, d13
    fsub d13, d13, d11
    fadd d14, d10, d14
    fsub d14, d14, d11
    frintm d12, d12
    frintm d13, d13
    frintm d14, d14
    ldr x0, [x19, #TK_LVL]
    fcvtzs w1, d12
    fcvtzs w2, d13
    fcvtzs w3, d14
    ldr x9, [x19, #TK_LIGHT]
    blr x9
    ldr s0, [x20, #AM_MOOD]
    ubfx w9, w0, #4, #4
    cbz w9, 71f
    scvtf s1, w9
    fmov s2, #15.0
    fdiv s1, s1, s2
    FBITS 2, 0x3a83126f             ; 0.001
    fmul s1, s1, s2
    b 72f
71: and w9, w0, #15
    sub w9, w9, #1
    scvtf s1, w9
    ldr w9, [x24, #BA_DELAY]
    scvtf s2, w9
    fdiv s1, s1, s2
72: fsub s0, s0, s1
    fmov s1, #1.0
    fcmp s0, s1
    b.ge 73f
    movi d1, #0
    fmaxnm s0, s0, s1
    str s0, [x20, #AM_MOOD]
    b 99f
73: str wzr, [x20, #AM_MOOD]
    fmov d0, #0.5
    fadd d12, d12, d0
    fadd d13, d13, d0
    fadd d14, d14, d0
    fsub d12, d12, d8
    fsub d13, d13, d9
    fsub d14, d14, d10
    fmul d0, d12, d12
    fmul d1, d13, d13
    fadd d0, d0, d1
    fmul d1, d14, d14
    fadd d0, d0, d1
    fsqrt d0, d0
    ldr d1, [x24, #BA_OFFSET]
    fadd d1, d0, d1
    fdiv d12, d12, d0
    fmul d12, d12, d1
    fdiv d13, d13, d0
    fmul d13, d13, d1
    fdiv d14, d14, d0
    fmul d14, d14, d1
    fadd d0, d8, d12
    fadd d1, d9, d13
    fadd d2, d10, d14
    ldr w0, [x24, #BA_MOOD]
    mov w1, #CAT_AMBIENT
    fmov s3, #1.0
    fmov s4, #1.0
    bl _se_play
99: LEAVE

80: ; loop w0 of w1 at the listener, at the volume of fade w9 > 0
    scvtf s3, w9
    mov w10, #40
    scvtf s0, w10
    fdiv s3, s3, s0
    fmov s4, #1.0
    fminnm s3, s3, s4
    mov w2, #SEF_LOOP|SEF_RELATIVE
    mov w3, #CAT_AMBIENT
    movi d0, #0
    movi d1, #0
    movi d2, #0
    b ent_loop
90: ; sound w0 of category w1 at the feet
    ldp d0, d1, [x19]
    ldr d2, [x19, #16]
    fmov s3, #1.0
    fmov s4, #1.0
    b _se_play

; _se_rain(LR*, w1 x, w2 y, w3 z, w4 y of the block the camera is in, w5 height of the first block without anything above
; it in the camera's column): when it rains, once a tick, after the splashes, with the last block they fell on
; and their generator. WeatherEffectRenderer.tickRainParticles
FN _se_rain
    ADR x9, on
    ldr w9, [x9]
    cbnz w9, 1f
    ret
1:  ENTER
    scvtf d8, w1
    scvtf d9, w2
    scvtf d10, w3
    fmov d0, #0.5
    fadd d8, d8, d0
    fadd d9, d9, d0
    fadd d10, d10, d0
    add w9, w4, #1
    cmp w2, w9
    ccmp w5, w4, #4, gt
    cset w19, gt                    ; it falls onto a roof above
    ADR x20, rain_time
    ldr w21, [x20]
    add w9, w21, #1
    str w9, [x20]
    mov w1, #3
    bl _lr_bound
    cmp w0, w21
    b.ge 9f
    str wzr, [x20]
    ADR x9, fixed_ids
    FBITS 3, 0x3e4ccccd             ; 0.2
    fmov s4, #1.0
    ldr w0, [x9, #4*X_RAIN]
    cbz w19, 2f
    ldr w0, [x9, #4*X_RAIN_ABOVE]
    FBITS 3, 0x3dcccccd             ; 0.1
    fmov s4, #0.5
2:  mov w1, #CAT_WEATHER
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _se_play
9:  LEAVE

; ---------------------------------------------------------------- jukeboxes

; song_stop(w0 x, w1 y, w2 z)
.p2align 2
song_stop:
    ENTER
    ADR x19, songs
    mov w20, #SONGS
    mov w21, w0
    mov w22, w1
    mov w23, w2
1:  ldp w9, w10, [x19]
    ldp w11, w0, [x19, #8]
    cmp w9, w21
    ccmp w10, w22, #0, eq
    ccmp w11, w23, #0, eq
    ccmp w0, #0, #4, eq
    b.eq 2f
    str wzr, [x19, #12]
    bl _se_stop
2:  add x19, x19, #16
    subs w20, w20, #1
    b.ne 1b
    LEAVE

; song_play(w0 x, w1 y, w2 z, w3 song): the one before at this place ends. The song is its number in the registry
; jukebox_song, as servers send it, or past the end of that the number of a sound event music_disc.*, as blkgame.s
; sends it.
.p2align 2
song_play:
.set SO_TEXT, 48
    ENTER SO_TEXT+144
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    bl song_stop
    ADR x9, _se_song_fn
    ldr x9, [x9]
    cbz x9, 1f
    mov w0, w22
    blr x9
    b 2f
1:  CSTR x0, "minecraft:jukebox_song"
    mov w1, w22
    bl _reg_name
2:  cbz x0, song_event
    mov x23, x0
    mov w1, #':'
    bl _strchr
    cmp x0, #0
    csinc x23, x23, x0, eq
    str x23, [sp]
    add x0, sp, #SO_TEXT
    mov x1, #144
    CSTR x2, "jukebox_song/%s"
    bl _snprintf
    cmp w0, #144
    b.hs 9f
    add x0, sp, #SO_TEXT
    add x1, sp, #SO_TEXT-8
    bl _json_file
    cbz x0, 9f
    ldr x1, [sp, #SO_TEXT-8]
    CSTR x2, "sound_event"
    bl event_at
    tbnz w0, #31, 9f
song_start:
    fmov d3, #0.5
    scvtf d0, w19
    scvtf d1, w20
    scvtf d2, w21
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    fmov s3, #4.0
    fmov s4, #1.0
    mov w1, #CAT_RECORDS
    mov w2, #0
    bl _se_start
    cbz w0, 9f
    mov w22, w0
    ADR x23, songs                  ; streams run out before places do
    mov w24, #SONGS
3:  ldr w0, [x23, #12]
    bl _se_playing
    cbz w0, 4f
    add x23, x23, #16
    subs w24, w24, #1
    b.ne 3b
    b 9f
4:  stp w19, w20, [x23]
    stp w21, w22, [x23, #8]
9:  LEAVE
song_event:
    ADR x9, nevents
    ldr w9, [x9]
    cmp w22, w9
    b.hs 9b
    mov w0, #SEC_SOUNDS
    mov x1, #0
    bl _pack_sec
    cbz x0, 9b
    ldr w0, [x0, w22, uxtw #2]
    bl _pack_str
    CSTR x1, "minecraft:music_disc."
    mov x2, #21
    bl _strncmp
    cbnz w0, 9b
    mov w0, w22
    b song_start

.section __DATA,__const
.p2align 3
dimensions: .quad Ldim0, Ldim1, Ldim2
music_kinds: .quad Lkind0, Lkind1, Lkind2
.section __TEXT,__cstring,cstring_literals
Ldim0: .asciz "dimension_type/overworld"
Ldim1: .asciz "dimension_type/the_nether"
Ldim2: .asciz "dimension_type/the_end"
Lkind0: .asciz "default"
Lkind1: .asciz "creative"
Lkind2: .asciz "underwater"
.section __TEXT,__const
.p2align 2
; Music.java: {place in fixed_ids, least and most ticks between, replaces}
screen_music:
    .long X_CREDITS, 0, 0, 1
    .long X_MENU, 20, 600, 1
    .long X_DRAGON, 0, 0, 1
.zerofill __DATA,__bss,screen_mu,MU_SIZE,2
.text

; ---------------------------------------------------------------- for tests

; _se_event(w0 event, u32 out[4]) -> 1, or 0 for no such event: first entry, entries, total weight, category
FN _se_event
    ADR x9, nevents
    ldr w9, [x9]
    cmp w0, w9
    b.hs 1f
    ADR x9, events
    ldr x9, [x9]
    add x9, x9, w0, uxtw #4
    ldr q0, [x9]
    str q0, [x1]
    ldrb w9, [x9, #EV_CAT]
    str w9, [x1, #12]
    mov w0, #1
    ret
1:  mov w0, #0
    ret

; _se_entry(w0 entry, u32 out[6]) -> the file's {SHA-1, size}, or NULL for a reference or an unknown file. out
; gets the VR.
FN _se_entry
    ADR x9, variants
    ldr x9, [x9]
    mov w10, #VR_SIZE
    umaddl x9, w0, w10, x9
    ldr q0, [x9]
    str q0, [x1]
    ldr d0, [x9, #16]
    str d0, [x1, #16]
    ldp w10, w11, [x9]
    mov x0, #0
    tbnz w11, #0, 1f
    tbnz w10, #31, 1f
    ADR x9, fls
    ldr x9, [x9]
    AT 0, 9, 10, FL_SIZE
1:  ret

; _se_pick(w0 event, PK *out) -> 1 or 0: the choice _se_play would make
FN _se_pick
    b pick

; _se_file(w0 file) -> its FL: SHA-1, u32 size, at 24 u32 state (0 not loaded, 1 loading, 2 ready, 3 failed),
; at 32 the PCM
FN _se_file
    ADR x9, fls
    ldr x9, [x9]
    AT 0, 9, 0, FL_SIZE
    ret

; _se_busy() -> files being loaded + sounds waiting for one + streams that are being opened or closed
FN _se_busy
    ADR x9, inflight
    ldr w0, [x9]
    ADR x9, npend
    ldr w9, [x9]
    add w0, w0, w9
    ADR x9, hn_wait
    ldr w9, [x9]
    add w0, w0, w9
    ADR x9, streams
    mov w10, #STREAM_VOICES
1:  ldar w11, [x9]
    cmp w11, #SM_RUNS
    ccmp w11, #SM_FREE, #4, ne
    cinc w0, w0, ne
    ldr w12, [x9, #SM_GAME]
    cmp w12, #1
    ccmp w11, #SM_RUNS, #0, eq
    cinc w0, w0, eq
    add x9, x9, #SM_SIZE
    subs w10, w10, #1
    b.ne 1b
    ret

; _se_stream(w0 0..7) -> its SM: u32 state (2 = runs), at 24 the ring
FN _se_stream
    ADR x9, streams
    and w0, w0, #STREAM_VOICES-1
    AT 0, 9, 0, SM_SIZE
    ret

; _se_handle(w0 number, below NUM_CTLS) -> its HN
FN _se_handle
    ADR x9, hns
    AT 0, 9, 0, HN_SIZE
    ret

; _se_music() -> the MM: LR, i32 delay, f32 gain, i32 event or -1, u32 handle
FN _se_music
    ADR x0, music
    ret

; _se_ambience() -> the AM, _se_attributes() -> the BA of the last _se_tick
FN _se_ambience
    ADR x0, amb
    ret
FN _se_attributes
    ADR x0, ba
    ret
