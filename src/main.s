; Program start, the ownership gate, the frame loop and the 20 Hz game tick. Main thread.
;
; Three builds (docs/CONVENTIONS.md): the normal one needs a signed-in owner, LOCAL_INSTALL accepts the
; verified official client jar instead, HARNESS needs neither but only runs with --offscreen.
; The choice is made by the assembler. Nothing at run time can change it.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "ui.inc"
.include "sound.inc"
.include "score.inc"
.include "stats.inc"

.set TICK_NS, 50000000
.set AUTOSAVE_TICKS, 6000
.set NAME_TICKS, 40

; macOS virtual key codes
.set K_ESC, 53
.set K_CTRL, 59
.set K_CMD, 55

; Game state: V name, size gives the offset G_name into the zeroed block `g`
.set voff, 0
.macro V name, size
    .set G_\name, voff
    .set voff, voff+\size
.endm
    V PL, 144
    V IS, 128
    V HT, 48
    V AS, 512
    V FP, FP_SIZE
    V LD, 192
    V PROJ, 64
    V VIEW, 64
    V TMP, 64
    V PLANES, 96
    V EYE, 24           ; f64[3] camera
    V DIR, 24           ; f64[3] look direction
    V BOX, 48           ; f64[6] around the whole outline of the block under the crosshair
    V NBOX, 8           ; boxes in `outline`
    V PACK, 8           ; cstr, --pack
    V CLOCK, 8          ; u64 time of the last frame
    V ACC, 8            ; u64 nanoseconds not yet ticked
    V SNDACC, 8         ; u64 the same for the sound, which goes on in the menus
    V START, 8
    V FPSTIME, 8
    V TIME, 8           ; u64 world time in ticks
    V SEED, 8
    V WORLD, 8          ; cstr
    V HOME, 8
    V SCRIPT, 8
    V SPAWN, 24         ; f64[3]
    V HASHIT, 4
    V HITID, 4
    V W, 4
    V H, 4
    V RADIUS, 4
    V NOAUDIO, 4
    V CREATIVE, 4
    V SEEDSET, 4
    V OFFSCREEN, 4
    V PLAYING, 4        ; the chunk under the player is there
    V RADIUSSET, 4      ; --radius was given
    V STARTED, 4        ; the chunk stream runs
    V NEWWORLD, 4       ; the player still has to be put on top of trees and plants
    V SAVEBAD, 4       ; the last save failed: the title says so, and the program ends with 1
    V SAVING, 4         ; a save in the background is under way
    V LEVELBAD, 4       ; level.dat could not be written
    V GRABBED, 4        ; mouse look on; off while a screen is open
    V BLOCKED, 4        ; mouse buttons held since a screen was open: they do nothing until released
    V BUTTONS, 4        ; 1 attack, 2 use, 4 pick: held, by the player's own bindings
    V DIED, 4           ; the death screen was shown
    V FOCUSED, 4
    V STICKY, 4         ; IN_* bits pressed since the last tick
    V CLICKS, 4         ; mouse buttons pressed since the last tick
    V TICKS, 4
    V LASTJUMP, 4
    V LASTFWD, 4
    V SPRINT, 4         ; latched by a double tap
    V MINEX, 4
    V MINEY, 4
    V MINEZ, 4
    V MINE, 4           ; f32 progress 0..1
    V MINEWAIT, 4
    V PLACEWAIT, 4
    V SWALLOW, 4        ; left button went into a mob, ignore it until released
    V NAMETIMER, 4
    V DEBUG, 4
    V FPS, 4
    V FRAMES, 4
    V PRESENTS, 4
    V PRESENT_RATE, 4
    V FOV, 4            ; f32 multiplier
    V FOVPREV, 4
    V SCROLL, 4         ; f32 part of a wheel line
    V HELD, 4           ; IN_* bits held by the script
    .set voff, (voff+15) & ~15
    V STATS, 16
    V WORD, 64
    V ARGS, 32          ; f64[4] script arguments
    V TEXTARG, 256
    V LINEBUF, 8        ; getline owns the storage until the script closes
    V LINECAP, 8
    .set voff, (voff+63) & ~63
.zerofill __DATA,__bss,g,voff,6
.zerofill __DATA,__bss,outline,BOX_MAX*48,3         ; f64[6] boxes of the block under the crosshair
.zerofill __DATA,__bss,lines,BOX_MAX*24*LV_SIZE,4   ; their edges
.zerofill __DATA,__bss,home_path,1024,3
.zerofill __DATA,__bss,quit_asked,4,2
.zerofill __DATA,__bss,fps_log,24,3   ; enabled, previous process CPU ns, sum of completed GPU ms
; Where the player is: 0 the title screens, 1 a world of their own, 2 a server
.zerofill __DATA,__bss,play_at,4,2
; What a screen asked for; done at the start of the next frame
.set PD_LEAVE, 1
.set PD_OPEN, 2                     ; the world in G_WORLD
.set PD_CONNECT, 3                  ; the server in conn_addr
.zerofill __DATA,__bss,pend,4,2
.zerofill __DATA,__bss,conn_addr,512,3
; The world UA_CREATE asked for
.set NW_ON, 0
.set NW_MODE, 4                     ; GM_*
.set NW_DIFF, 8
.set NW_HARD, 12
.set NW_CHEATS, 16
.set NW_SEEDSET, 20
.set NW_SEED, 24
.set NW_NAME, 32                    ; 256
.zerofill __DATA,__bss,new_world,288,3
.zerofill __DATA,__bss,swings_seen,4,2
.set UI_NOTE, 152                   ; of lists.s: one red line on the world list
.zerofill __DATA,__bss,heard,8,3
.zerofill __DATA,__bss,snd_ids,16,3               ; splash, fast splash, button, bubble
.zerofill __DATA,__bss,bob_mat,64,4
.zerofill __DATA,__bss,bob_walk,8,3              ; f32 walked distance a tick ago and now, 0.6 per block
.zerofill __DATA,__bss,world_path,1024,3

.section __TEXT,__const
.p2align 3
.macro D v
    .double \v
.endm
c_ns:       D 1.0e-9
.p2align 4
identity: .float 1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1  ; for the sign-in screen
c_tick:     D 5.0e7
c_deg:      D 0.15              ; degrees per pixel at vanilla's default sensitivity
vol_names:
    .asciz "soundCategory_master"
    .asciz "soundCategory_music"
    .asciz "soundCategory_record"
    .asciz "soundCategory_weather"
    .asciz "soundCategory_block"
    .asciz "soundCategory_hostile"
    .asciz "soundCategory_neutral"
    .asciz "soundCategory_player"
    .asciz "soundCategory_ambient"
    .asciz "soundCategory_voice"
    .asciz "soundCategory_ui"

link_hosts:
    .asciz "https://www.microsoft.com/"
    .asciz "https://microsoft.com/"
    .asciz "https://login.microsoftonline.com/"
    .asciz "https://login.live.com/"
    .byte 0
hotbar0:    .byte OB_STONE, OB_COBBLESTONE, OB_OAK_PLANKS, OB_OAK_LOG, OB_GLASS, OB_TORCH, OB_STONE_BRICKS, OB_GLOWSTONE, OB_DIRT
; Outline edges as pairs of corner numbers, bit 0 x, bit 1 y, bit 2 z
edges:      .byte 0,1, 2,3, 4,5, 6,7, 0,2, 1,3, 4,6, 5,7, 0,4, 1,5, 2,6, 3,7
; Corners of each face, counter-clockwise from outside, starting top left as the player sees it
faces:      .byte 4,0,1,5, 2,6,7,3, 3,1,0,2, 6,4,5,7, 2,0,4,6, 7,5,1,3
face_uv:    .byte 0,0, 0,16, 16,16, 16,0
.p2align 2

.text
; ---- helpers ----

; Constants by their bits: FS an s register from 32 bits, FD a d register from 64. Clobber x16.
.macro FS r, bits
    MOV32 w16, \bits
    fmov \r, w16
.endm
.macro FD r, bits
    MOV64 x16, \bits
    fmov \r, x16
.endm

; w0 = 1 when key code k went down (PRESSED) or is held (KEYS). Clobbers x9.
.macro KEY field, k
    ldrb w0, [x19, #G_IS+\field+(\k >> 3)]
    ubfx w0, w0, #(\k & 7), #1
.endm

; Lfail(cstr): message on stderr, exit 1
Lfail:
    mov x20, x0
    CSTR x0, "minecraft-asm: "
    bl Lerr
    mov x0, x20
    bl Lerr
    CSTR x0, "\n"
    bl Lerr
    mov w0, #1
    bl _exit

Lerr:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _strlen
    mov x2, x0
    ldr x1, [sp, #16]
    mov w0, #2
    bl _write
    ldp x29, x30, [sp], #32
    ret

; Lsounds_open(): the sound events of the player's Minecraft
Lsounds_open:
    ENTER
    bl _se_init
    CSTR x0, "minecraft:entity.player.splash"
    bl _snd_find
    mov w20, w0
    CSTR x0, "minecraft:entity.player.splash.high_speed"
    bl _snd_find
    mov w21, w0
    CSTR x0, "minecraft:ui.button.click"
    bl _snd_find
    mov w22, w0
    CSTR x0, "minecraft:ui.hud.bubble_pop"
    bl _snd_find
    ADR x9, snd_ids
    stp w20, w21, [x9]
    stp w22, w0, [x9, #8]
    mov w0, w22
    bl _se_warm
    bl Lvolumes
    LEAVE

; Apply the saved video settings once at startup and again on a live edit.
Lvideo_options:
    ldr w9, [x19, #G_OFFSCREEN]
    cbnz w9, 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    CSTR x0, "enableVsync"
    bl _cl_opt_i
    str w0, [sp, #16]
    CSTR x0, "maxFps"
    bl _cl_opt_i
    mov w1, w0
    ldr w0, [sp, #16]
    ldp x29, x30, [sp], #32
    b _win_video
9:  ret

; Lvolumes(): the volume options, in the order of CAT_*
Lvolumes:
    ENTER
    ADR x20, vol_names
    mov w21, #0
1:  mov x0, x20
    bl _cl_opt_d
    fcvt s0, d0
    mov w0, w21
    bl _se_volume
    mov x0, x20
    bl _strlen
    add x20, x20, x0
    add x20, x20, #1
    add w21, w21, #1
    cmp w21, #11
    b.lo 1b
    LEAVE

; Lsplash(): into the water: volume and pitch after the speed, Entity.doWaterSplashEffect
Lsplash:
    ENTER 16
    ldp d0, d1, [x19, #G_PL+PL_VEL]
    ldr d2, [x19, #G_PL+PL_VEL+16]
    fmul d0, d0, d0
    fmadd d0, d2, d2, d0
    FD d3, 0x3fc99999a0000000       ; 0.2f
    fmul d0, d0, d3
    fmadd d0, d1, d1, d0
    fsqrt d0, d0
    fmul d0, d0, d3
    fcvt s8, d0
    fmov s1, #1.0
    fmin s8, s8, s1
    ADR x0, _lvl_main
    add x0, x0, #LVL_RNG
    bl _lr_float
    fmov s9, s0
    ADR x0, _lvl_main
    add x0, x0, #LVL_RNG
    bl _lr_float
    fsub s9, s9, s0
    FS s1, 0x3ecccccd               ; 0.4
    fmov s2, #1.0
    fmadd s4, s9, s1, s2
    fmov s3, s8
    fmov s1, #0.25
    fcmp s8, s1
    ADR x9, snd_ids
    ldp w0, w10, [x9]
    csel w0, w0, w10, mi
    mov w1, #CAT_AUTO
    ldp d0, d1, [x19, #G_PL+PL_POS]
    ldr d2, [x19, #G_PL+PL_POS+16]
    bl _se_play
    LEAVE

; ---- start ----

; Compares the argument in x22 with a name and jumps to l when equal
.macro ARG text, l
    mov x0, x22
    CSTR x1, "\text"
    bl _strcmp
    cbz w0, \l
.endm

FN _main
    ENTER 32
    ADR x19, g
    mov w20, w0
    mov x21, x1
    mov w9, #12
    str w9, [x19, #G_RADIUS]
    fmov s0, #1.0
    str s0, [x19, #G_FOV]
    str s0, [x19, #G_FOVPREV]
    mov w9, #1280
    str w9, [x19, #G_W]
    mov w9, #720
    str w9, [x19, #G_H]

    ; Arguments
Larg_next:
    subs w20, w20, #1
    b.le Larg_done
    ldr x22, [x21, #8]!
    ARG "--creative", Larg_creative
    ARG "--no-audio", Larg_noaudio
    ARG "--help", Lusage
    ; the others take a value
    subs w20, w20, #1
    b.le Lusage
    ldr x23, [x21, #8]!
    ARG "--world", Larg_world
    ARG "--connect", Larg_connect
    ARG "--pack", Larg_pack
    ARG "--seed", Larg_seed
    ARG "--radius", Larg_radius
    ARG "--offscreen", Larg_offscreen
    ARG "--script", Larg_script
Lusage:
    CSTR x0, "Usage: minecraft-asm [--world DIR | --connect ADDRESS] [--pack FILE] [--seed N] [--radius 2..24] [--creative] [--no-audio] [--offscreen WxH --script FILE]\n"
    bl Lerr
    mov w0, #2
    bl _exit
Larg_creative:
    mov w9, #1
    str w9, [x19, #G_CREATIVE]
Larg_own:                           ; both ask for a world of one's own
    ADR x10, pend
    ldr w9, [x10]
    cbnz w9, Larg_next
    mov w9, #PD_OPEN
    str w9, [x10]
    b Larg_next
Larg_noaudio:
    mov w9, #1
    str w9, [x19, #G_NOAUDIO]
    b Larg_next
Larg_world:
    str x23, [x19, #G_WORLD]
    mov w9, #PD_OPEN
2:  ADR x10, pend
    str w9, [x10]
    b Larg_next
Larg_connect:
    ADR x0, conn_addr
    mov x1, x23
    mov x2, #512
    bl _strlcpy
    mov w9, #PD_CONNECT
    b 2b
Larg_pack:
    str x23, [x19, #G_PACK]
    b Larg_next
Larg_script:
    str x23, [x19, #G_SCRIPT]
    b Larg_next
Larg_seed:
    mov x0, x23
    mov x1, sp
    mov w2, #10
    bl _strtoll
    str x0, [x19, #G_SEED]
    ldr x9, [sp]
    ldrb w10, [x9]
    cbnz w10, Lusage
    cmp x9, x23
    b.eq Lusage
    mov w9, #1
    str w9, [x19, #G_SEEDSET]
    b Larg_own
Larg_radius:
    mov x0, x23
    mov x1, sp
    mov w2, #10
    bl _strtoll
    ldr x9, [sp]
    ldrb w9, [x9]
    cbnz w9, Lusage
    sub x9, x0, #2
    cmp x9, #22
    b.hi Lusage
    str w0, [x19, #G_RADIUS]
    mov w9, #1
    str w9, [x19, #G_RADIUSSET]
    b Larg_next
Larg_offscreen:
    add x9, x19, #G_W
    add x10, x19, #G_H
    stp x9, x10, [sp]
    mov x0, x23
    CSTR x1, "%ux%u"
    bl _sscanf
    cmp w0, #2
    b.ne Lusage
    ldr w9, [x19, #G_W]
    ldr w10, [x19, #G_H]
    sub w9, w9, #16
    sub w10, w10, #16
    mov w11, #8176
    cmp w9, w11
    ccmp w10, w11, #2, ls
    b.hi Lusage
    mov w9, #1
    str w9, [x19, #G_OFFSCREEN]
    b Larg_next
Larg_done:
    ; --offscreen and --script go together
    ldr w9, [x19, #G_OFFSCREEN]
    ldr x10, [x19, #G_SCRIPT]
    cmp x10, #0
    cset w10, ne
    cmp w9, w10
    b.ne Lusage
.ifdef HARNESS
    cbnz w9, 1f
    CSTR x0, "this is the test build, it only runs with --offscreen"
    b Lfail
1:
.endif

    ; Ctrl-C and a normal kill save and quit. A second one ends the program at once.
    mov w0, #2
    ADR x1, Lsignal
    bl _signal
    mov w0, #15
    ADR x1, Lsignal
    bl _signal
    bl Lpaths
    bl Lpack
    bl _jm_init
    bl _dm_init
    ADR x9, _dm_say_fn              ; how a pet died
    ADR x10, _cl_told
    str x10, [x9]
    ADR x9, _ent_hit_fn
    ADR x10, _dm_mob_hit
    str x10, [x9]
    bl _name_init
    bl _sv_init
    cbz w0, 1f
    CSTR x0, "the data pack is not complete. Build it again with tools/pack/build.sh"
    b Lfail
1:  ADR x0, _spawn_biome_fn
    bl _gen_biome_hook              ; before others copy the pointer
    ADR x9, _ui
    ADR x10, _work_wv
    str x10, [x9, #UI_WORK]
    bl _al_init
    cbz w0, 1f
    CSTR x0, "the data pack is not complete. Build it again with tools/pack/build.sh"
    b Lfail
1:  bl _bolt_init                   ; lightning; after _al_init
    bl _amb_init
    bl _stand_init
    bl _display_init
    bl _hang_init
    bl _view_init
    ADR x9, _lvl_hooks
    ADR x10, _se_lvl_sound
    ADR x11, _se_lvl_event
    stp x10, x11, [x9, #8*7]

    ; The player's own Minecraft. Only the test build runs without one.
    bl _assets_open
    mov w24, w0
    cbz w0, 2f
.ifdef HARNESS
    CSTR x0, "test build: no Minecraft install found, using generated textures\n"
    bl _rt_log
.else
    bl _assets_error
    b Lfail
.endif
2:
    ; Renderer
    mov x0, #0
    ldr w9, [x19, #G_OFFSCREEN]
    cbnz w9, 3f
    ldr w0, [x19, #G_W]
    ldr w1, [x19, #G_H]
    CSTR x2, "Minecraft in Assembly"
    bl _win_init
    mov x23, x0
    add x0, x19, #G_IS
    bl _win_poll
    ldr w9, [x19, #G_IS+IS_WIDTH]
    str w9, [x19, #G_W]
    ldr w9, [x19, #G_IS+IS_HEIGHT]
    str w9, [x19, #G_H]
    mov x0, x23
3:  ldr w1, [x19, #G_W]
    ldr w2, [x19, #G_H]
    bl _gfx_init
    cbz w0, 4f
    CSTR x0, "Metal could not start"
    b Lfail
4:
    ; Tiles and font: ours first, then the player's over them
    MOV32 x0, NUM_TILES*1024
    bl _rt_alloc
    mov x25, x0
    bl _tex_build
    mov x0, #128*48
    bl _rt_alloc
    mov x26, x0
    bl _font_build
    cbnz w24, 5f
    mov x0, x25
    bl _assets_tiles
    mov x0, x26
    bl _assets_font
    ; the jar stays mapped: screens read their pictures from it when first shown
5:  mov x0, x25
    mov w1, #NUM_TILES
    bl _gfx_set_atlas
    mov x0, x26
    mov w1, #128
    mov w2, #48
    bl _gfx_set_font
    mov x0, x25
    bl _rt_free
    mov x0, x26
    bl _rt_free

    ; No world is opened before the gate lets the player in
    bl Lgate
    ldr x0, [x19, #G_HOME]
    ADR x10, _ui_trades             ; what the merchant's screen shows
    ADR x11, _vil_ts
    ADR x12, _vil_cost_a
    stp x11, x12, [x10]
    ADR x9, _mw_frame_fn            ; mapfind.s
    ADR x10, Lwait_frame
    str x10, [x9]
    ADR x1, Lui_action
    bl _cl_init
    bl Lvideo_options
    ADR x9, _ui
    ADR x10, _iu_cooldown           ; the white cover over an item that rests
    str x10, [x9, #UI_COOLDOWN]
    bl _sky_init                    ; after _pack_open, _assets_open, _gfx_init and _cl_init, which calls _bc_init
    cbz w0, Lsky_ok
    CSTR x0, "the data pack has no timelines"
    bl _rt_panic
Lsky_ok:
    bl _beam_init                   ; after the blocks, the assets and the renderer
    bl _bd_init                     ; the world border: after those and _veh_init
    bl _gc_init
    bl _sb_init
    bl _stat_init                   ; after _gc_init and _sb_init
    ADR x9, _ui_stats               ; the statistics screen: where its numbers and names are
    ADR x10, _stat_get
    ADR x11, _sb_custom_names
    stp x10, x11, [x9]
    ADR x9, _play_stat_fn           ; and what a server says of them
    ADR x10, _stat_received
    str x10, [x9]
    ADR x9, _itement_taken
    ADR x10, _stat_taken
    str x10, [x9]
    ADR x9, _ent_gone_fn
    ADR x10, _sb_gone
    str x10, [x9]
    ADR x9, _vit_died_fn
    ADR x10, _stat_died             ; tells the scoreboard too
    str x10, [x9]
    ADR x9, _gc_say_fn
    ADR x10, _gc_chat
    str x10, [x9]

    mov w0, #0
    bl _jobs_init
    ldr w9, [x19, #G_NOAUDIO]
    ldr w10, [x19, #G_OFFSCREEN]
    orr w9, w9, w10
    eor w0, w9, #1
    mov w27, w0
    bl _audio_init
    cbz w27, 6f
    cbnz w24, 6f
    bl Lsounds_open
6:
    ldr w9, [x19, #G_RADIUSSET]
    cbnz w9, 61f
    bl Lradius_option
61: bl _rm_init
    ldr x0, [x19, #G_HOME]
    bl _lists_init
    bl _book_init                   ; after _ui_open and _recipe_init
    bl _adv_init                    ; after _loot_init and _recipe_init
    bl _ui_chat_field
    bl _sugg_init                   ; after _gc_init and _ui_open
    bl _chl_init                    ; links in the chat
    bl _side_init                   ; the sidebar; after _sb_init
    bl _pw_init                     ; the particles; after _cl_init and what sets _ent_gone_fn
    bl _skinui_init                 ; skins; after _cl_init, _ui_open and _rm_init
    bl _av_open                     ; the advancements screen; after _ui_open and _adv_init
    bl _ao_open                     ; it asks advance.s in a world of our own
    bl _aw_open                     ; and what a server sent on that one
    ldr w9, [x19, #G_OFFSCREEN]
    ADR x10, pend
    ldr w11, [x10]
    cbnz w11, 62f
    cbz w9, 63f
    mov w11, #PD_OPEN               ; scripts start in a world
62: str wzr, [x10]
    cmp w11, #PD_CONNECT
    b.eq 64f
    bl Lworld_open
    cbnz x0, Lfail                  ; asked for by name: say it where it was asked
    b 65f
64: bl Lconnect
    b 65f
63: mov w0, #SC_TITLE
    bl _ui_only
65: mov w9, #1
    str w9, [x19, #G_STARTED]
    bl _rt_time_ns
    str x0, [x19, #G_CLOCK]
    str x0, [x19, #G_START]
    str x0, [x19, #G_FPSTIME]
    str wzr, [x19, #G_FRAMES]       ; discard frames drawn by the sign-in gate
    str wzr, [x19, #G_PRESENTS]
    ldr w9, [x19, #G_OFFSCREEN]
    cbz w9, 7f
    bl Lscript
    b 8f
7:  bl Lplay
8:  mov w20, w0
    ADR x9, play_at
    ldr w9, [x9]
    cbz w9, 9f
    cmp w9, #2
    b.ne 81f
    bl _rm_leave
    b 9f
81: bl Lsaid                        ; typed just before
    bl _srv_close                   ; guests leave before the world is saved
    bl _sv_close                    ; what the menu holds goes back before it is saved
    mov w0, #STC_LEAVE_GAME
    mov w1, #1
    bl _stat_custom
    bl Lsave
    bl _stream_shutdown
    mov w21, w0
    bl _gen_free
    mov w0, w21
    ldr w9, [x19, #G_SAVEBAD]
    orr w0, w0, w9
    cbz w0, 9f
    CSTR x0, "some changes could not be saved\n"
    bl _rt_log
    cmp w20, #0
    csinc w20, w20, wzr, ne
9:
    bl _jobs_shutdown
    bl _set_close
    mov x0, #0
    bl _fflush
    mov w0, w20
    bl __exit                       ; a sound may still be decoding

Lsignal:
    mov w9, #1
    ADR x10, quit_asked
    str w9, [x10]
    mov x1, #0                      ; SIG_DFL
    b _signal

; Lpaths: G_HOME is the data folder, G_WORLD the world folder
Lpaths:
    ENTER 32
    CSTR x0, "MCASM_HOME"
    bl _getenv
    cbz x0, 1f
    ldrb w9, [x0]
    cbz w9, 1f
    str x0, [x19, #G_HOME]
    b 2f
1:  CSTR x0, "HOME"
    bl _getenv
    cbnz x0, 3f
    CSTR x0, "HOME is not set"
    b Lfail
3:  str x0, [sp]
    ADR x0, home_path
    str x0, [x19, #G_HOME]
    mov x1, #1024
    CSTR x2, "%s/Library/Application Support/minecraft-asm"
    bl _snprintf
    cmp w0, #1000
    b.hi Lpath_long
2:  ldr x9, [x19, #G_WORLD]
    cbnz x9, 4f
    ldr x9, [x19, #G_HOME]
    str x9, [sp]
    ADR x0, world_path
    str x0, [x19, #G_WORLD]
    mov x1, #1024
    CSTR x2, "%s/saves/World"
    bl _snprintf
    cmp w0, #1000
    b.hi Lpath_long
4:  LEAVE
Lpath_long:
    CSTR x0, "the path of the data folder is too long"
    b Lfail

; Lpack: opens the data pack made from the player's own install: --pack, or 26.4.1.pack in the data
; folder, or the one tools/pack/build.sh left in build/
Lpack:
    ENTER 1040
    ldr x0, [x19, #G_PACK]
    cbnz x0, 1f
    ldr x9, [x19, #G_HOME]
    str x9, [sp]
    add x0, sp, #16
    mov x1, #1024
    CSTR x2, "%s/26.4.1.pack"
    bl _snprintf
    add x0, sp, #16
    mov w1, #4                      ; R_OK
    bl _access
    mov w9, w0
    add x0, sp, #16
    cbz w9, 1f
    CSTR x0, "build/pack/26.4.1.pack"
1:  bl _blocks_init
    cbz w0, 9f
    CSTR x0, "the data pack 26.4.1.pack is missing or damaged. Make it with tools/pack/build.sh"
    b Lfail
9:  LEAVE

; ---- the gate ----

; Lgate: returns only when this player may play
Lgate:
.ifdef HARNESS
    ret
.else
.ifdef LOCAL_INSTALL
    ; _assets_open has checked the client jar's SHA-1 before we get here
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    CSTR x0, "personal local build: the verified Minecraft install on this Mac stands in for sign-in\n"
    bl _rt_log
    ldp x29, x30, [sp], #16
    ret
.else
    ENTER 0
    ldr x0, [x19, #G_HOME]
    bl _auth_start
    ldr w9, [x19, #G_OFFSCREEN]
    cbz w9, 2f
    ; Without a window only a saved sign-in counts
1:  mov w0, #20000
    bl _usleep
    add x0, x19, #G_AS
    bl _auth_state
    ldr w9, [x19, #G_AS+AS_STATE]
    cbz w9, 1b
    bl _auth_is_owner
    cbnz w0, 9f
    CSTR x0, "sign in with a Microsoft account that owns Minecraft: Java Edition first (start the game without --offscreen)"
    b Lfail

2:  bl _rt_time_ns
    mov x20, x0                     ; start of the animation
    mov x21, #0                     ; when the owner was confirmed
Lgate_loop:
    bl Lpoll
    ldr w9, [x19, #G_IS+IS_CLOSED]
    cbnz w9, Lgate_quit
    add x0, x19, #G_AS
    bl _auth_state
    bl _rt_time_ns
    mov x22, x0
    bl _auth_is_owner
    cbz w0, 3f
    cmp x21, #0
    csel x21, x22, x21, eq
    sub x9, x22, x21
    MOV64 x10, 1200000000           ; long enough to read the welcome
    cmp x9, x10
    b.hi 9f
    b 4f
3:  mov x21, #0
4:  add x0, x19, #G_FP
    mov x1, #FP_SIZE
    bl _bzero
    ; A camera is needed even though the screen covers the sky
    ADR x9, identity
    ldp q0, q1, [x9]
    ldp q2, q3, [x9, #32]
    add x17, x19, #G_FP+FP_VIEWPROJ
    stp q0, q1, [x17]
    add x17, x19, #G_FP+FP_VIEWPROJ+32
    stp q2, q3, [x17]
    add x9, x19, #G_FP+FP_INVVP
    stp q0, q1, [x9]
    stp q2, q3, [x9, #32]
    fmov s0, #1.0
    str s0, [x19, #G_FP+FP_DAY]
    str s0, [x19, #G_FP+FP_FOGEND]
    str s0, [x19, #G_FP+FP_SUNDIR+4]
    sub x9, x22, x20
    ucvtf d0, x9
    ADR x9, c_ns
    ldr d1, [x9]
    fmul d0, d0, d1
    fcvt s0, d0
    add x0, x19, #G_FP
    add x1, x19, #G_AS
    add x2, x19, #G_IS
    ldr w3, [x19, #G_W]
    ldr w4, [x19, #G_H]
    bl _gate_build
    mov w23, w0
    bl Lpresent
    cmp w23, #1
    b.eq Lgate_signin
    cmp w23, #2
    b.eq Lgate_open
    cmp w23, #3
    b.eq Lgate_copy
    cmp w23, #4
    b.eq Lgate_cancel
    cmp w23, #5
    b.eq Lgate_quit
    cmp w23, #6
    b.ne Lgate_loop
    bl _auth_sign_out
    b Lgate_loop
Lgate_signin:
    bl _auth_sign_in
    b Lgate_loop
Lgate_cancel:
    bl _auth_cancel
    b Lgate_loop
Lgate_open:
    ; The address came from the server's answer. Only Microsoft's own https pages go to the browser.
    ADR x25, link_hosts
1:  ldrb w9, [x25]
    cbz w9, Lgate_loop
    mov x0, x25
    bl _strlen
    mov x26, x0
    add x0, x19, #G_AS+AS_URI
    mov x1, x25
    mov x2, x26
    bl _strncmp
    add x25, x25, x26
    add x25, x25, #1
    cbnz w0, 1b
    bl _objc_autoreleasePoolPush
    mov x24, x0
    CLS x0, NSString
    add x2, x19, #G_AS+AS_URI
    MSG "stringWithUTF8String:"
    cbz x0, 5f
    mov x2, x0
    CLS x0, NSURL
    MSG "URLWithString:"
    cbz x0, 5f
    mov x25, x0
    CLS x0, NSWorkspace
    MSG "sharedWorkspace"
    mov x2, x25
    MSG "openURL:"
5:  mov x0, x24
    bl _objc_autoreleasePoolPop
    b Lgate_loop
Lgate_copy:
    bl _objc_autoreleasePoolPush
    mov x24, x0
    CLS x0, NSString
    add x2, x19, #G_AS+AS_CODE
    MSG "stringWithUTF8String:"
    cbz x0, 5b
    mov x25, x0
    CLS x0, NSPasteboard
    MSG "generalPasteboard"
    mov x26, x0
    MSG "clearContents"
    mov x0, x26
    mov x2, x25
    GOT x3, _NSPasteboardTypeString
    ldr x3, [x3]
    MSG "setString:forType:"
    b 5b
Lgate_quit:
    mov w0, #0
    bl _exit
9:  ADR x9, _ui                     ; the account's name is the player's
    add x10, x19, #G_AS+AS_NAME
    ldrb w11, [x10]
    cbz w11, 91f
    str x10, [x9, #UI_NAME]
91: LEAVE
.endif
.endif

; Lpoll: window events, and the renderer follows the window's size
Lpoll:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x19, #G_IS
    bl _win_poll
    ldr w9, [x19, #G_IS+IS_RESIZED]
    cbz w9, 1f
    ldr w0, [x19, #G_IS+IS_WIDTH]
    ldr w1, [x19, #G_IS+IS_HEIGHT]
    str w0, [x19, #G_W]
    str w1, [x19, #G_H]
    bl _gfx_resize
1:  ADR x9, quit_asked
    ldr w9, [x9]
    cbz w9, 2f
    str w9, [x19, #G_IS+IS_CLOSED]
2:  ldp x29, x30, [sp], #16
    ret

; Lpresent: submit the frame and apply the optional limiter. If the window
; has no drawable, always back off, even with both frame limits disabled.
Lpresent:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x19, #G_FP
    bl _gfx_frame
    cbnz w0, 2f
    ldr w9, [x19, #G_OFFSCREEN]
    cbnz w9, 1f
    ldr w9, [x19, #G_FRAMES]        ; count full renders, including map-search frames
    add w9, w9, #1
    str w9, [x19, #G_FRAMES]
    ADR x9, _gfx_presented
    ldr w10, [x9]
    ldr w9, [x19, #G_PRESENTS]
    add w9, w9, w10
    str w9, [x19, #G_PRESENTS]
    ADR x9, fps_log
    ldr x10, [x9]
    cbz x10, Lpaced
    ADR x10, _gfx_gpu_ms
    ldr d0, [x10]
    ldr d1, [x9, #16]
    fadd d1, d1, d0
    str d1, [x9, #16]
Lpaced:
    bl _win_pace
    b 1f
2:
    mov w0, #8000
    bl _usleep
1:  ldp x29, x30, [sp], #16
    ret

; ---- world ----

; Lplace_reset: nothing of the last world stays
Lplace_reset:
    ENTER
    add x0, x19, #G_PL
    mov x1, #PL_SIZE
    bl _bzero
    add x0, x19, #G_LD
    mov x1, #LD_SIZE
    bl _bzero
    bl _pw_leave
    bl _dim_left
    bl _disp_clear
    str wzr, [x19, #G_PLAYING]
    str wzr, [x19, #G_NEWWORLD]
    str wzr, [x19, #G_DIED]
    str wzr, [x19, #G_HASHIT]
    str wzr, [x19, #G_MINE]
    str wzr, [x19, #G_MINEWAIT]
    str wzr, [x19, #G_SWALLOW]
    str wzr, [x19, #G_PLACEWAIT]
    str wzr, [x19, #G_SAVING]
    str wzr, [x19, #G_SAVEBAD]
    str wzr, [x19, #G_LEVELBAD]
    str wzr, [x19, #G_CLICKS]
    str wzr, [x19, #G_STICKY]
    str xzr, [x19, #G_ACC]
    ADR x9, bob_walk
    str xzr, [x9]
    fmov s0, #1.0
    str s0, [x19, #G_FOV]
    str s0, [x19, #G_FOVPREV]
    ADR x9, _ui
    ldr w10, [x9, #UI_FLAGS]
    mov w11, #(UF_WORLD | UF_CREATIVE | UF_HARDCORE | UF_WATER)
    bic w10, w10, w11
    str w10, [x9, #UI_FLAGS]
    LEAVE

; Lleave -> w0 where the player was: 1 or 2, now at the title. 0: the world could not be saved, so it stays open
Lleave:
    ENTER
    ADR x20, play_at
    ldr w21, [x20]
    cbz w21, 9f
    cmp w21, #2
    b.ne 1f
    bl _rm_leave
    bl _skin_reset
    b 3f
1:  bl Lsaid                        ; typed just before
    bl _srv_close                   ; guests leave before the world is saved
    bl _sv_close                    ; what the menu holds goes back before it is saved
    mov w0, #1
    bl _bg_wake                     ; nobody is saved in bed
    mov w0, #STC_LEAVE_GAME
    mov w1, #1
    bl _stat_custom
    bl Lsave
    ldr w9, [x19, #G_SAVEBAD]
    cbnz w9, 8f
    bl _stream_shutdown
    cbnz w0, 7f
    bl Lleft
    b 9f
3:  bl Lleft_all
9:  mov w0, w21
    LEAVE
7:  ldr w0, [x19, #G_RADIUS]
    bl _stream_init
8:  CSTR x0, "This world could not be saved, so it stays open. Check the disk and the world folder"
    mov w1, #1
    bl _ui_chat
    mov w0, #0
    LEAVE

; Lleft: forgets the world, which is saved and whose chunks are gone. Lleft_all: what a server's world needs too
Lleft:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _srv_close                   ; still open when a change of dimension has failed
    bl _srp_disconnect              ; the world's resource pack goes with it
    bl _gen_free
    bl _gc_leave
    ADR x0, _lvl_main
    bl _bg_leave
    bl _sv_leave
    bl _bd_reset
    bl _sb_reset
    bl _stat_close
    bl _adv_close
    bl _skin_reset
    bl _save_close
    bl _ui_chat_clear
    b 1f
Lleft_all:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
1:  bl _lvl_reset                   ; block events still to come would happen in the next world
    ADR x9, play_at
    str wzr, [x9]
    bl Lplace_reset
    ldp x29, x30, [sp], #16
    ret

.zerofill __DATA,__bss,dim_left,32,3    ; f64[3] where the player left the last dimension, i32 which one that was
; Ldim_there: he stands in the other dimension: changed_dimension, but not for a new life
Ldim_there:
    ADR x9, _dim_to
    ldr w9, [x9, #DT_KIND]
    cmp w9, #DTK_PLACE
    ccmp w9, #3, #4, ne             ; DTK_PORTAL
    b.ne 1f
    ADR x2, dim_left
    ldr w0, [x2, #24]
    ADR x9, _lvl_main
    ldr w1, [x9, #LVL_DIM]
    cmp w0, w1                      ; an End gateway stays in the dimension
    b.eq 1f
    b _adv_dimension
1:  ret

; Lworld_dim: the player goes to another dimension (dimension.s, _dim_go), between two ticks -> x0 0, or a cstr: no world is open now.
; Everything is saved first, with the player where he was. When that fails nothing happens
Lworld_dim:
    ENTER
    ADR x9, _dim_to
    ldr w0, [x9, #DT_KIND]
    bl _srv_dim                     ; not while others play here
    cbnz w0, 10f
    bl _dim_forget
    b 9f
10: add x0, x19, #G_PL              ; dimension.s: who plays along hears of it, and of the end
    bl _dim_leaving
    bl _sv_close
    mov w0, #1
    bl _bg_wake
    ADR x9, _dim_to
    ldr w9, [x9, #DT_KIND]
    cmp w9, #DTK_HOME               ; until he is there his file says dead, at the place where that was
    b.eq 1f
    bl Lsave
    b 11f
1:  bl Lsave_chunks
11: ldr w9, [x19, #G_SAVEBAD]
    cbnz w9, 8f
    bl _stream_shutdown
    cbnz w0, 7f
    bl _pw_leave
    str wzr, [x19, #G_PLAYING]
    str wzr, [x19, #G_HASHIT]
    str wzr, [x19, #G_HITID]
    str wzr, [x19, #G_MINE]
    str wzr, [x19, #G_MINEWAIT]
    str wzr, [x19, #G_PLACEWAIT]
    str wzr, [x19, #G_CLICKS]
    ADR x9, _lvl_main
    ldr w21, [x9, #LVL_DIM]
    ADR x9, dim_left                ; for _adv_dimension, when he is there
    ldp x10, x11, [x19, #G_PL+PL_POS]
    ldr x12, [x19, #G_PL+PL_POS+16]
    stp x10, x11, [x9]
    stp x12, x21, [x9, #16]
    ldr x0, [x19, #G_SEED]
    add x1, x19, #G_PL
    bl _dim_change
    mov w20, w0
    cmn w0, #2
    b.eq 6f
    cbnz w0, 2f
    ADR x9, _dim_to
    ldr w9, [x9, #DT_KIND]
    cmp w9, #DTK_RESPAWN
    b.ne 2f
    ADR x9, _dim_to
    ldp d0, d1, [x9, #DT_POS]
    ldr d2, [x9, #DT_POS+16]
    bl Lnewlife
2:  ldr w0, [x19, #G_RADIUS]
    bl _stream_init
    ADR x9, _dim_to                 ; the loading screen shows where he comes from or goes to
    ldp w9, w10, [x9]
    cmp w9, #1
    ccmp w21, #1, #4, ne
    cset w0, eq
    cbnz w0, 21f
    cmp w9, #2
    ccmp w21, #2, #4, ne
    mov w11, #2
    csel w0, w11, wzr, eq
21: cmp w10, #0                     ; DTK_PLACE and DTK_PORTAL; not a new life, not a way that failed
    ccmp w10, #3, #4, ne
    ccmp w20, #0, #0, eq
    csel w0, w0, wzr, eq
    bl _ui_travel
    cbz w20, 9f
    CSTR x0, "The other dimension could not be opened. You are where you were"
    b 81f
6:  bl Lleft
    CSTR x0, "neither the other dimension nor the one you were in could be opened. Everything is saved. Check the disk"
    LEAVE
7:  ldr w0, [x19, #G_RADIUS]
    bl _stream_init
8:  bl _dim_forget
    CSTR x0, "This dimension could not be saved, so you stay in it. Check the disk and the world folder"
81: mov w1, #1
    bl _ui_chat
9:  mov x0, #0
    LEAVE

; Lconnect: to the server in conn_addr
Lconnect:
    ENTER 48
    ldr w0, [x19, #G_RADIUS]
    bl _rm_radius
    bl Lplace_reset
    mov x0, sp
    bl _auth_join                   ; servers that check accounts want the token; it stays here no longer than this call
    mov x20, x0
    mov x10, sp
    cmp x0, #0
    csel x10, x10, xzr, ne
    ADR x9, _net_join_token
    str x0, [x9]
    ADR x9, _net_join_uuid
    str x10, [x9]
    ADR x0, conn_addr
    ADR x9, _ui
    ldr x1, [x9, #UI_NAME]
    bl _rm_connect
    mov w21, w0
    ADR x9, _net_join_token
    str xzr, [x9]
    ADR x9, _net_join_uuid
    str xzr, [x9]
    mov x0, x20
    bl _auth_join_done
    cbnz w21, 1f
    ADR x9, play_at
    mov w10, #2
    str w10, [x9]
    b 9f
1:  mov x0, #0
    ADR x1, _rm_error
    bl _ui_lost
9:  LEAVE

; Lpending: what the screens asked for
Lpending:
    ENTER
    ADR x20, pend
    ldr w21, [x20]
    cbnz w21, 1f
    bl _dim_wanted
    cbz w0, 9f
    bl Lworld_dim
    mov x23, x0
    cbz x0, 9f
    b 22f
1:  str wzr, [x20]
    bl Lleave                       ; whatever is open
    mov w22, w0
    ADR x9, play_at
    ldr w9, [x9]
    cbnz w9, 9f
    cmp w21, #PD_OPEN
    b.eq 2f
    cmp w21, #PD_CONNECT
    b.eq 3f
    mov w0, #SC_TITLE
    bl _ui_only
    cmp w22, #2
    b.ne 9f
    mov w0, #SC_SERVERS
    bl _ui_show
    b 9f
2:  bl Lplace_reset
    bl Lworld_open
    mov x23, x0
    cbz x0, 21f
22: mov w0, #SC_TITLE
    bl _ui_only
    mov w0, #SC_WORLDS
    bl _ui_show
    ADR x9, _ui
    str x23, [x9, #UI_NOTE]
    b 9f
21: mov x0, #0
    bl _ui_loading
    b 9f
3:  bl Lconnect
9:  ADR x9, new_world
    str wzr, [x9, #NW_ON]
    LEAVE

; _world_share(w0 port or 0 for any, w1 GM_* of new players) -> w0 the port, or -1 with the reason in _srv_error: opens the own
; world that is being played for others. Only when the player asks for it. _srv_close ends it. Between two ticks
FN _world_share
    ADR x9, play_at
    ldr w9, [x9]
    cmp w9, #1
    b.ne 1f
    ADR x9, g
    add x2, x9, #G_PL
    add x3, x9, #G_SPAWN
    b _srv_share
1:  CSTR x9, "no world of this game is open"
    ADR x10, _srv_error
    str x9, [x10]
    mov w0, #-1
    ret

; Lworld_open -> x0 0, or a cstr that says why not: reads or creates the world in G_WORLD and puts the player in it
Lworld_open:
    ENTER 1056
    ldr x0, [x19, #G_WORLD]
    bl _rt_mkdirs
    mov x0, sp                      ; the account's UUID; a build or a run without an account has none
    bl _auth_uuid
    cmp w0, #0
    mov x0, sp
    csel x0, xzr, x0, eq
    CSTR x1, "Player"
    ADR x9, _ui
    ldr x9, [x9, #UI_NAME]
    cmp x9, #0
    csel x1, x1, x9, eq
    bl _save_owner                  ; whose player file is read and written
    ldr x0, [x19, #G_WORLD]
    bl _save_init
    cbz w0, 1f
    mov w20, w0
    CSTR x0, "this world is already open in another game. Close that one first"
    cmn w20, #2
    b.eq Lworld_bad
    CSTR x0, "the world folder cannot be written. Check its permissions and the disk"
    cmn w20, #3
    b.eq Lworld_bad
    CSTR x0, "this world has chunks in both the old and the new folder. Nothing was changed"
    cmn w20, #4
    b.eq Lworld_bad
    CSTR x0, "the disk has no room to finish the last save of this world. Nothing is lost: free some space and open it again"
    cmn w20, #5
    b.eq Lworld_bad
    CSTR x0, "the last save of this world, in its folder horizon_asm_set, cannot be read. Nothing was changed or thrown away"
    cmn w20, #6
    b.eq Lworld_bad
    CSTR x0, "the path of the world folder is too long"
Lworld_bad:
    LEAVE
1:  bl _save_foreign                ; saving over another game's world would lose what this one does not know
    cmp w0, #0                      ; 1 this version's, 2 another version's, 3 flat, amplified and the like
    b.le 11f                        ; -1 is damaged: _save_load_level fails and the message below says so
    mov w20, w0
    bl _save_close
    CSTR x0, "this type of world (flat, amplified, ...) cannot be opened yet"
    cmp w20, #3
    b.eq Lworld_bad
    CSTR x0, "this world was saved by another version of Minecraft and cannot be opened yet"
    b Lworld_bad
11: add x0, x19, #G_PL
    ADR x1, _lvl_main
    bl _sv_enter
    ADR x9, _ew_rest                ; the player's file may say another
    str wzr, [x9]
    add x0, x19, #G_LD
    bl _save_load_level
    mov w20, w0
    mov w0, #0                      ; which dimension the player is in: only a player who was here before has one
    cmp w20, #1
    b.ne 13f
    ADR x9, _save_pldim
    ldr w0, [x9]
13: bl _dim_open                    ; its folders, entities/ and asm_chunks/, and a save that was cut short
    cbz w0, 12f
    ADR x0, _lvl_main
    bl _bg_leave
    bl _sv_leave
    bl _save_close
    CSTR x0, "the world folder cannot be written. Check its permissions and the disk"
    b Lworld_bad
12: cbz w20, Lworld_new
    cmp w20, #2
    b.eq Lworld_guest
    ldr x9, [x19, #G_LD+LD_SEED]
    str x9, [x19, #G_SEED]
    ldr x9, [x19, #G_LD+LD_TIME]
    str x9, [x19, #G_TIME]
    add x0, x19, #G_PL
    add x1, x19, #G_LD+LD_PLAYER
    mov x2, #PL_SIZE
    bl _memcpy
    ldp d0, d1, [x19, #G_PL+PL_POS]
    ldr d2, [x19, #G_PL+PL_POS+16]
    stp d0, d1, [x19, #G_PL+PL_PREV]
    str d2, [x19, #G_PL+PL_PREV+16]
    ADR x9, _lvl_main
    ldr w9, [x9, #LVL_DIM]
    cbz w9, 1f
    ADR x9, _save_ws                ; the spawn is in the overworld. If the save has none, that one's generator looks for it
    ldr w9, [x9, #WS_HASSPAWN]
    cbnz w9, 1f
    ldr x0, [x19, #G_SEED]
    bl _gen_init
    bl Lspawn_point
    bl _gen_free
    mov w0, #0
    bl Lgen_world
    b 2f
1:  mov w0, #0
    bl Lgen_world
    mov w20, w0
    bl Lspawn_point
    mov w0, w20
2:  cbz w0, 3f
    bl _gen_free
    ADR x0, _lvl_main
    bl _bg_leave
    bl _sv_leave
    bl _save_close
    CSTR x0, "the dimension your player is in could not be opened. Nothing was changed"
    b Lworld_bad
3:  bl Lsanitize
    b Lworld_start

Lworld_guest:                       ; the world is there, this player is new in it
    ldr x9, [x19, #G_LD+LD_SEED]
    str x9, [x19, #G_SEED]
    ldr x9, [x19, #G_LD+LD_TIME]
    str x9, [x19, #G_TIME]
    mov w0, #0
    bl Lgen_world
    bl Lspawn_point
    ADR x9, _save_ws                ; the world's own spawn point goes first
    add x17, x19, #G_SPAWN
    ldr w10, [x9, #WS_HASSPAWN]
    cbz w10, 1f
    ldp w0, w1, [x9, #WS_SPAWN]
    ldr w2, [x9, #WS_SPAWN+8]
    fmov d3, #0.5
    scvtf d0, w0
    scvtf d1, w1
    scvtf d2, w2
    fadd d0, d0, d3
    fadd d2, d2, d3
    stp d0, d1, [x17]
    str d2, [x17, #16]
1:  add x0, x19, #G_PL
    ldp d0, d1, [x17]
    ldr d2, [x17, #16]
    bl _player_init
    bl _view_unstick
    ldr w9, [x19, #G_LD+LD_PLAYER+PL_MODE]
    str w9, [x19, #G_PL+PL_MODE]
    b Lworld_start

Lworld_new:
    ; level.dat that exists but does not load must not be replaced by a new world
    ldr x9, [x19, #G_WORLD]
    str x9, [sp]
    add x0, sp, #16
    mov x1, #1024                   ; _save_init took the path, so this is enough
    CSTR x2, "%s/level.dat"
    bl _snprintf
    add x0, sp, #16
    mov w1, #0
    bl _access
    cbnz w0, 2f
    ADR x0, _lvl_main
    bl _bg_leave
    bl _sv_leave
    bl _save_close
    ADR x9, _save_elsewhere
    ldr w9, [x9]
    CSTR x0, "your player was saved in the Nether, which this version cannot open yet. Nothing was changed"
    cmp w9, #1
    b.eq Lworld_bad
    CSTR x0, "your player was saved in the End, which this version cannot open yet. Nothing was changed"
    cmp w9, #2
    b.eq Lworld_bad
    CSTR x0, "your player was saved in a dimension that this version does not know. Nothing was changed"
    cbnz w9, Lworld_bad
    CSTR x0, "this world's level.dat is damaged. Nothing was changed; restore it or use another world"
    b Lworld_bad
2:  ADR x20, new_world
    ldr w9, [x20, #NW_ON]
    cbz w9, 21f
    str wzr, [x19, #G_CREATIVE]
    ldr w9, [x20, #NW_SEEDSET]
    ldr x10, [x20, #NW_SEED]
    str w9, [x19, #G_SEEDSET]
    str x10, [x19, #G_SEED]
21: ldr w9, [x19, #G_SEEDSET]
    cbnz w9, 3f
    add x0, x19, #G_SEED
    mov x1, #8
    bl _arc4random_buf
3:  mov w0, #1
    bl Lgen_world
    bl Lspawn_point
    add x0, x19, #G_PL
    add x17, x19, #G_SPAWN
    ldp d0, d1, [x17]
    ldr d2, [x19, #G_SPAWN+16]
    bl _player_init
    bl _view_unstick
    ldr w9, [x20, #NW_ON]
    cbz w9, 4f
    add x0, x19, #G_PL
    add x1, x20, #NW_NAME
    ldp w2, w3, [x20, #NW_MODE]
    ldp w4, w5, [x20, #NW_HARD]
    bl _save_new
    ldr w9, [x20, #NW_DIFF]
    ADR x10, _lvl_main
    str w9, [x10, #LVL_DIFFICULTY]
    b 6f
4:  add x0, x19, #G_PL              ; from the command line
    mov x1, #0
    ldr w5, [x19, #G_CREATIVE]
    mov w2, #GM_CREATIVE
    cmp w5, #0
    csel w2, w2, wzr, ne
    mov w3, #2
    mov w4, #0                      ; w5: a creative world has cheats, as in the game's own screen
    bl _save_new
    ldr w9, [x19, #G_CREATIVE]
    cbz w9, 6f
    ADR x20, hotbar0                ; a survival player starts with nothing
    mov w21, #9
5:  ldrb w9, [x20], #1
    ADR x10, _old_state
    ldrh w0, [x10, w9, uxtw #1]
    bl _st_rec
    ldrh w0, [x0, #ST_ITEM]
    mov w1, #1
    bl _sv_give
    subs w21, w21, #1
    b.ne 5b
6:
    str xzr, [x19, #G_TIME]
    ADR x9, _save_ws
    mov x10, #1000                  ; vanilla's /time set day
    str x10, [x9, #WS_DAYTIME]
    mov w9, #1
    str w9, [x19, #G_NEWWORLD]
Lworld_start:
    ADR x9, _save_ws
    ldr w9, [x9, #WS_HARDCORE]
    cbz w9, 3f
    ADR x9, _ui
    ldr w10, [x9, #UI_FLAGS]
    orr w10, w10, #UF_HARDCORE
    str w10, [x9, #UI_FLAGS]
3:
    ldr w9, [x19, #G_CREATIVE]
    cbz w9, 4f
    mov w9, #GM_CREATIVE
    str w9, [x19, #G_PL+PL_MODE]
4:  ldr x0, [x19, #G_SEED]
    bl _sv_seed
    ADR x9, _lvl_main
    ldr x10, [x19, #G_TIME]
    str x10, [x9, #LVL_TIME]
    bl _sv_world_load               ; after _al_enter, which has its own idea of the difficulty
    ldr x0, [x19, #G_WORLD]         ; the world's own resources.zip, when it has one
    cbz x0, 5f
    bl _srp_world
5:
    ; The save's spawn point, or ours for the save
    ADR x9, _save_ws
    add x17, x19, #G_SPAWN
    ldr w10, [x9, #WS_HASSPAWN]
    cbz w10, 1f
    ldp w0, w1, [x9, #WS_SPAWN]
    ldr w2, [x9, #WS_SPAWN+8]
    fmov d3, #0.5
    scvtf d0, w0
    scvtf d1, w1
    scvtf d2, w2
    fadd d0, d0, d3
    fadd d2, d2, d3
    stp d0, d1, [x17]
    str d2, [x17, #16]
    b 2f
1:  ldp d0, d1, [x17]
    ldr d2, [x17, #16]
    fcvtms w0, d0
    fcvtms w1, d1
    fcvtms w2, d2
    stp w0, w1, [x9, #WS_SPAWN]
    str w2, [x9, #WS_SPAWN+8]
    mov w10, #1
    str w10, [x9, #WS_HASSPAWN]
2:  add x17, x19, #G_SPAWN
    ldp d0, d1, [x17]
    ldr d2, [x17, #16]
    fcvtms w0, d0
    fcvtms w1, d1
    fcvtms w2, d2
    bl _al_spawn_point
    add x0, x19, #G_PL
    ADR x1, _lvl_main
    bl _gc_enter                    ; the rules of the save go to the modules
    bl _sb_open                     ; scoreboard and teams
    ADR x0, _sb_me
    bl _stat_open
    ADR x0, _sb_me
    bl _adv_open
    mov w0, #SBT_CUSTOM             ; phantoms go by it: another game may have counted on
    mov w1, #STC_TIME_SINCE_REST
    bl _stat_get
    cbz w1, 37f
    ADR x9, _ew_rest
    str w0, [x9]
37:
    ldr w0, [x19, #G_RADIUS]
    bl _stream_init
    str wzr, [x19, #G_CREATIVE]     ; both were for this world only
    str wzr, [x19, #G_SEEDSET]
    ADR x9, play_at
    mov w10, #1
    str w10, [x9]
    mov x0, #0
    LEAVE

; Lsanitize: level.dat may hold anything. Positions get Horizon's limits, the rest its valid range.
; A position that is no number sends the player to the spawn point.
Lsanitize:
    ENTER 0
    ldr d0, [x19, #G_PL+PL_POS]
    ldr d1, [x19, #G_PL+PL_POS+8]
    ldr d2, [x19, #G_PL+PL_POS+16]
    fadd d3, d0, d1
    fadd d3, d3, d2
    fcmp d3, d3
    cset w20, vs
    MOV32 w9, 30000512
    scvtf d3, w9
    fneg d4, d3
    MOV32 w9, 20000000
    scvtf d5, w9
    fneg d6, d5
    fmin d0, d0, d3
    fmax d0, d0, d4
    fmin d2, d2, d3
    fmax d2, d2, d4
    fmin d1, d1, d5
    fmax d1, d1, d6
    stp d0, d1, [x19, #G_PL+PL_POS]
    str d2, [x19, #G_PL+PL_POS+16]
    stp d0, d1, [x19, #G_PL+PL_PREV]
    str d2, [x19, #G_PL+PL_PREV+16]
.macro FIELD off, lo, hi, other     ; f32 outside lo..hi, or NaN, becomes other
    ldr s0, [x19, #G_PL+\off]
    FS s1, \lo
    FS s2, \hi
    FS s3, \other
    fcmp s0, s1
    fcsel s0, s0, s3, ge
    fcmp s0, s2
    fcsel s0, s0, s3, ls
    str s0, [x19, #G_PL+\off]
.endm
    ; Speeds must be numbers. Flying is for creative.
    add x10, x19, #G_PL+PL_VEL
    mov w11, #3
3:  ldr x9, [x10]
    ubfx x12, x9, #52, #11
    cmp x12, #0x7ff
    csel x9, x9, xzr, ne
    str x9, [x10], #8
    subs w11, w11, #1
    b.ne 3b
    FIELD PL_YAW, 0xc9742400, 0x49742400, 0             ; one million degrees
    FIELD PL_PITCH, 0xc2b40000, 0x42b40000, 0           ; 90
    FIELD PL_HEALTH, 0, 0x41a00000, 0x41a00000          ; 20
    FIELD PL_EYE, 0, 0x40000000, 0x3fcf5c29             ; 1.62
    FIELD PL_EYEPREV, 0, 0x40000000, 0x3fcf5c29
    FIELD PL_FALL, 0, 0x49742400, 0
    FIELD PL_BOB, 0, 0x3f800000, 0
    FIELD PL_BOBPREV, 0, 0x3f800000, 0
    ldr w9, [x19, #G_PL+PL_SLOT]
    cmp w9, #8
    csel w9, w9, wzr, ls
    str w9, [x19, #G_PL+PL_SLOT]
    bl Lmode                        ; an unknown one is survival; who may not fly does not
    add x10, x19, #G_PL+PL_HOTBAR
    mov w11, #9
    ADR x12, _st_count
    ldr w12, [x12]
1:  ldrh w9, [x10]
    cmp w9, w12
    csel w9, w9, wzr, lo
    strh w9, [x10], #2
    subs w11, w11, #1
    b.ne 1b
    cbz w20, 2f
    bl Lrespawn
2:  LEAVE

; Lgen_world(w0 1 for a new world) -> 0, or -1: the player's dimension has no ground. Starts its generator with G_SEED
Lgen_world:
    mov w1, w0
    ldr x0, [x19, #G_SEED]
    b _dim_ground

; Lspawn_point: G_SPAWN = the spawn point of the save, else the one vanilla would choose (worldgen.s). After _gen_init.
Lspawn_point:
    ENTER 16
    ADR x9, _save_ws
    ldr w10, [x9, #WS_HASSPAWN]
    ldp w11, w12, [x9, #WS_SPAWN]
    ldr w13, [x9, #WS_SPAWN+8]
    cbnz w10, 1f
    mov x0, sp
    ldr w1, [x19, #G_RADIUS]
    bl _gen_spawn
    ldp w11, w12, [sp]
    ldr w13, [sp, #8]
1:  scvtf d0, w11
    scvtf d1, w12
    scvtf d2, w13
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    add x17, x19, #G_SPAWN
    stp d0, d1, [x17]
    str d2, [x17, #16]
    LEAVE

; Lblocked(w0 x, w1 y, w2 z) -> nonzero if the block there collides or holds a fluid
Lblocked:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _world_get_block
    STATEREC 9, 0, 10
    ldrb w0, [x9, #ST_FLUID]
    ldr w9, [x9, #ST_FLAGS]
    and w9, w9, #SF_COLLIDES
    orr w0, w0, w9
    ldp x29, x30, [sp], #16
    ret

; Lfree_spot: moves the player up until feet and head are out of blocks and water
Lfree_spot:
    ENTER 0
    ldr d0, [x19, #G_PL+PL_POS]
    fcvtms w20, d0
    ldr d0, [x19, #G_PL+PL_POS+8]
    fcvtms w21, d0
    ldr d0, [x19, #G_PL+PL_POS+16]
    fcvtms w22, d0
1:  mov w0, w20
    mov w1, w21
    mov w2, w22
    bl Lblocked
    mov w25, w0
    mov w0, w20
    add w1, w21, #1
    mov w2, w22
    bl Lblocked
    orr w25, w25, w0
    cbz w25, 2f
    add w21, w21, #1
    cmp w21, #MAX_Y
    b.lt 1b
2:  scvtf d0, w21
    str d0, [x19, #G_PL+PL_POS+8]
    str d0, [x19, #G_PL+PL_PREV+8]
    str d0, [x19, #G_SPAWN+8]
    LEAVE

; Lautosave: the same as Lsave without waiting. Lsaved, once per frame, takes in how it went.
Lautosave:
    ADR x9, _set_on                 ; as one set, of one moment (saveset.s)
    ldr w9, [x9]
    cbz w9, 1f
    mov w9, #1
    str w9, [x19, #G_SAVING]
    b _sset_want
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _stream_save_async
    ADR x0, _lvl_main
    mov w1, #0
    bl _ew_save
    mov w9, #1
    str w9, [x19, #G_SAVING]
    ldp x29, x30, [sp], #16
    b Llevel
Lsaved:
    ADR x9, _set_on
    ldr w9, [x9]
    cbz w9, 2f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _sset_frame
    cbz w0, 3f
    bl Llevel
    ldr w0, [x19, #G_LEVELBAD]
    bl _sset_player
3:  bl _sset_status
    ldp x29, x30, [sp], #16
    ldr w9, [x19, #G_SAVING]
    ADR x10, _ui_saving
    str w9, [x10]
    cbz w9, 1f
    cmp w0, #1
    b.eq 1f
    str wzr, [x19, #G_SAVING]
    cmp w0, #0
    cset w9, ne
    str w9, [x19, #G_SAVEBAD]
    ret
2:  ldr w9, [x19, #G_SAVING]
    ADR x10, _ui_saving             ; the word in the corner
    str w9, [x10]
    cbz w9, 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _ew_status
    str w0, [sp, #-16]!
    bl _stream_save_status
    ldr w9, [sp], #16
    ldp x29, x30, [sp], #16
    cmp w0, #1                      ; either still writes
    ccmp w9, #1, #4, ne
    b.eq 1f
    orr w0, w0, w9
    str wzr, [x19, #G_SAVING]
    ldr w9, [x19, #G_LEVELBAD]
    orr w9, w9, w0
    cmp w9, #0
    cset w9, ne
    str w9, [x19, #G_SAVEBAD]
1:  ret

; Lsave: modified chunks and level.dat. G_SAVEBAD says whether something failed.
Lsave:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lsave_chunks
    bl Llevel
    bl _sset_synced
    cbz w0, 1f
    mov w9, #1
    str w9, [x19, #G_SAVEBAD]
1:  ldp x29, x30, [sp], #16
    ret
Lsave_chunks:                       ; without the player and what belongs to the whole world
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    str wzr, [x19, #G_SAVING]
    bl _sset_sync
    bl _stream_flush
    cmp w0, #0
    cset w9, ne
    str w9, [x19, #G_SAVEBAD]
    ADR x0, _lvl_main
    mov w1, #1
    bl _ew_save
    cbz w0, 1f
    mov w9, #1
    str w9, [x19, #G_SAVEBAD]
1:  ldp x29, x30, [sp], #16
    ret
Llevel:                             ; level.dat and the world's state
    ENTER 0
    bl _sv_world_save
    mov w20, w0
    ldr x9, [x19, #G_SEED]
    str x9, [x19, #G_LD+LD_SEED]
    ldr x9, [x19, #G_TIME]
    str x9, [x19, #G_LD+LD_TIME]
    add x0, x19, #G_LD+LD_PLAYER
    add x1, x19, #G_PL
    mov x2, #PL_SIZE
    bl _memcpy
    add x0, x19, #G_LD+LD_PLAYER
    bl _whx_saved                   ; out of a wormhole's throat
    add x0, x19, #G_LD
    bl _save_level
    orr w20, w0, w20
    bl _sb_save
    orr w20, w0, w20
    bl _stat_save
    orr w20, w0, w20
    bl _adv_save
    orr w20, w0, w20
    bl _gc_save                     ; the storages of /data
    orr w20, w0, w20
    bl _rdr_save
    orr w20, w0, w20
    bl _drg_save                    ; the fight in the End
    orr w20, w0, w20
    bl _bd_save
    orr w0, w0, w20
    cmp w0, #0
    cset w9, ne
    str w9, [x19, #G_LEVELBAD]
    cbz w9, 1f
    str w9, [x19, #G_SAVEBAD]
    CSTR x0, "level.dat could not be written\n"
    bl _rt_log
1:  LEAVE

; ---- the tick ----

; Lpick(d0 x, d1 y, d2 z of the eye): what the crosshair points at, into G_HT, G_HASHIT, G_HITID, G_BOX.
; Also refreshes G_DIR.
Lpick:
    ENTER 32
    stp d0, d1, [sp]
    str d2, [sp, #16]
    add x0, x19, #G_DIR
    ldr s0, [x19, #G_PL+PL_PITCH]
    ldr s1, [x19, #G_PL+PL_YAW]
    bl _jm_look
    str wzr, [x19, #G_HITID]
    add x0, x19, #G_PL
    bl _combat_block_reach
    mov x0, sp
    add x1, x19, #G_DIR
    add x2, x19, #G_HT
    bl _ray_pick
    str w0, [x19, #G_HASHIT]
    cbz w0, 1f
    add x17, x19, #G_HT+HT_X
    ldp w0, w1, [x17]
    ldr w2, [x19, #G_HT+HT_Z]
    bl _world_get_block
    str w0, [x19, #G_HITID]
    mov w1, w0
    ADR x0, outline
    add x17, x19, #G_HT+HT_X
    ldp w2, w3, [x17]
    ldr w4, [x19, #G_HT+HT_Z]
    bl _block_outline
    str w0, [x19, #G_NBOX]
    cmp w0, #0
    cset w9, ne
    str w9, [x19, #G_HASHIT]
    cbz w0, 1f
    ; The box around all of them
    ADR x9, outline
    ldp q0, q1, [x9]
    ldr q2, [x9, #32]
    ext v3.16b, v1.16b, v2.16b, #8  ; max x, y
    dup v4.2d, v2.d[1]              ; max z
2:  subs w0, w0, #1
    b.eq 3f
    add x9, x9, #48
    ldp q5, q6, [x9]
    ldr q7, [x9, #32]
    ext v16.16b, v6.16b, v7.16b, #8
    fmin v0.2d, v0.2d, v5.2d
    fmin v1.2d, v1.2d, v6.2d
    fmax v3.2d, v3.2d, v16.2d
    fmax v4.2d, v4.2d, v7.2d
    dup v4.2d, v4.d[1]
    b 2b
3:  str q0, [x19, #G_BOX]
    str d1, [x19, #G_BOX+16]
    add x9, x19, #G_BOX+24
    str q3, [x9]
    str d4, [x19, #G_BOX+40]
1:  LEAVE

; Lpick_now: the same from the player's position after the last tick
Lpick_now:
    ldp d0, d1, [x19, #G_PL+PL_POS]
    ldr d2, [x19, #G_PL+PL_POS+16]
    ldr s3, [x19, #G_PL+PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    b Lpick

; Lbreak -> w0 state broken or 0, with its sound
Lbreak:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov w0, #0
    ldr w9, [x19, #G_HASHIT]
    cbz w9, 1f
    bl _bu_keeps                    ; blkuse.s: a debug stick breaks nothing
    cmp w0, #0
    mov w0, #0
    b.ne 1f
    add x17, x19, #G_HT+HT_X
    ldp w0, w1, [x17]
    ldr w2, [x19, #G_HT+HT_Z]
    bl _sv_break                    ; its sound comes with level event 2001
    cbz w0, 1f
    str wzr, [x19, #G_HASHIT]
1:  ldp x29, x30, [sp], #32
    ret

; Lplace(w0 state) -> 1 if placed, with its sound
Lplace:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov w1, w0
    mov w0, #0
    ldr w9, [x19, #G_HASHIT]
    cbz w9, 1f
    cbz w1, 1f
    str w1, [sp, #16]
    add x0, x19, #G_HT
    add x2, x19, #G_PL
    bl _edit_place
    cbz w0, 1f
    str wzr, [x19, #G_HASHIT]
    mov w0, #1
1:  ldp x29, x30, [sp], #32
    ret

; Laim_one(EN*, {type, squared distance, EN*}*)
Laim_one:
    ADR x11, g                      ; x19 is the walker's here
    ldr w9, [x0, #EN_TYPE]
    ldr w10, [x1]
    cmp w9, w10
    b.ne 1f
    ldr s0, [x0, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 1f
    ldr d0, [x0, #EN_POS]
    ldr d1, [x0, #EN_POS+16]
    ldr d2, [x11, #G_PL+PL_POS]
    ldr d3, [x11, #G_PL+PL_POS+16]
    fsub d0, d0, d2
    fsub d1, d1, d3
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    ldr d1, [x0, #EN_POS+8]
    ldr d2, [x11, #G_PL+PL_POS+8]
    fsub d1, d1, d2
    fmadd d0, d1, d1, d0
    ldr d1, [x1, #8]
    fcmp d0, d1
    b.ge 1f
    str d0, [x1, #8]
    str x0, [x1, #16]
1:  ret

; Lprint_ent(EN*, ctx): a line for the script command ents
Lprint_ent:
    ENTER 64
    mov x20, x0
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    ldr w9, [x20, #EN_TYPE]
    mov w10, #ET_SIZE
    umaddl x9, w9, w10, x0
    ldr w0, [x9, #ET_NAME]
    bl _pack_str
    ldr w9, [x20, #EN_ID]
    stp x9, x0, [sp]
    ldp d0, d1, [x20, #EN_POS]
    ldr d2, [x20, #EN_POS+16]
    stp d0, d1, [sp, #16]
    ldr s3, [x20, #EN_HEALTH]
    fcvt d3, s3
    stp d2, d3, [sp, #32]
    ldr x9, [x20, #EN_TARGET]
    cmp x9, #0
    cset w9, ne
    ldr w10, [x20, #EN_FIRE]
    stp x9, x10, [sp, #48]
    CSTR x0, "ent %d %s %.2f %.2f %.2f health %.1f target %d fire %d\n"
    bl _printf
    LEAVE

; Luse: the right button: the block in front, the held item on it, or the item by itself
Luse:
    ENTER 32
    ADR x0, _sv_vit                 ; the button is still down for what is in use: no new click, on mobs neither
    bl _vit_using
    cbnz w0, 1f
    bl _gm_spectator                ; a spectator has nothing to give to animals
    cbnz w0, 2f
    bl Lfront
    stp d0, d1, [sp]
    str d2, [sp, #16]
    fmov d8, d3
    add x0, x19, #G_PL
    bl _combat_reach
    fmin d0, d0, d8
    mov x0, sp
    add x1, x19, #G_DIR
    bl _al_interact
    cmp w0, #1
    b.eq 1f
2:  ldr w9, [x19, #G_HASHIT]
    cmp w0, #2                      ; a mob is in front of the block
    csel w9, wzr, w9, eq
    cmp w9, #0
    add x0, x19, #G_HT
    csel x0, x0, xzr, ne
    cbz x0, 21f
    ldr w1, [x0, #HT_Z]
    ldr w0, [x0, #HT_X]
    bl _bd_in                       ; not beyond the world's border
    cbz w0, 1f
    add x0, x19, #G_HT
21: mov x1, sp
    add x2, x19, #G_DIR
    bl _sv_use
1:  str wzr, [x19, #G_HASHIT]
    LEAVE

; Lfront -> d0-d2 the eyes, d3 how far away the block in front is, 64 without one
Lfront:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Leye
    mov w9, #64
    scvtf d3, w9
    ldr w9, [x19, #G_HASHIT]
    cbz w9, 1f
    add x17, x19, #G_HT+HT_POINT
    ldp d4, d5, [x17]
    ldr d6, [x19, #G_HT+HT_POINT+16]
    fsub d4, d4, d0
    fsub d5, d5, d1
    fsub d6, d6, d2
    fmul d4, d4, d4
    fmadd d4, d5, d5, d4
    fmadd d4, d6, d6, d4
    fsqrt d3, d4
1:  ldp x29, x30, [sp], #16
    ret

; Lmine: the left button for one tick. x20 = 1 while it is held, x21 = 1 when it was just pressed.
Lmine:
    ENTER 16
    ldr w9, [x19, #G_MINEWAIT]
    cbz w9, 1f
    sub w9, w9, #1
    str w9, [x19, #G_MINEWAIT]
1:  orr w9, w20, w21
    cbnz w9, 2f
    ldr w9, [x19, #G_MINE]
    cbz w9, 12f
    bl _sv_miss                     ; given up
12: str wzr, [x19, #G_MINE]
    str wzr, [x19, #G_SWALLOW]
    b 9f
2:  cbz w21, 4f
    ; A spear jabs, whatever is in front. Any other click hits a mob first, unless a block is in front of it
    str wzr, [x19, #G_MINEWAIT]
    bl _iu_jab
    cbz w0, 22f
    mov w9, #1
    str w9, [x19, #G_SWALLOW]
    cmp w0, #1
    b.ne 8f
    mov w0, #2
    bl _sv_swing
    b 8f
22:
    bl Lfront
    stp d0, d1, [sp, #-32]!
    str d2, [sp, #16]
    mov x0, sp
    add x1, x19, #G_DIR
    fmov d0, d3
    bl _sv_attack
    add sp, sp, #32
    str w0, [x19, #G_SWALLOW]
    ldr w9, [x19, #G_HASHIT]
    orr w9, w9, w0
    cbnz w9, 3f
    bl _sv_miss
3:  mov w0, #2                      ; an attack: with a spear a jab (_hand_swing)
    bl _sv_swing
4:  ldr w9, [x19, #G_SWALLOW]
    cbnz w9, 8f
    bl _iu_spear                    ; it breaks nothing
    cbnz w0, 8f
    ldr w9, [x19, #G_HASHIT]
    cbnz w9, 41f
    ldr w9, [x19, #G_MINE]
    cbz w9, 8f
    bl _sv_miss                     ; looked away from it
    b 8f
41: ldr w0, [x19, #G_HITID]
    bl _gm_may_break
    cbz w0, 79f                     ; adventure
    mov w0, #2
    bl _sv_swing
    ldr w9, [x19, #G_MINEWAIT]
    cbnz w9, 8f
    ldr w0, [x19, #G_HT+HT_X]
    ldr w1, [x19, #G_HT+HT_Z]
    bl _bd_in                       ; not beyond the world's border
    cbz w0, 8f
    ldr w9, [x19, #G_PL+PL_MODE]
    cmp w9, #GM_CREATIVE
    b.ne 44f
    add x17, x19, #G_HT+HT_X
    ldp w0, w1, [x17]
    ldr w2, [x19, #G_HT+HT_Z]
    bl _bg_mine_start
    b 7f
44: ; Survival: progress starts again on another block
    add x17, x19, #G_HT+HT_X
    ldp w10, w11, [x17]
    ldr w12, [x19, #G_HT+HT_Z]
    add x17, x19, #G_MINEX
    ldp w13, w14, [x17]
    ldr w15, [x19, #G_MINEZ]
    cmp w10, w13
    ccmp w11, w14, #0, eq
    ccmp w12, w15, #0, eq
    b.eq 42f
    add x17, x19, #G_MINEX
    stp w10, w11, [x17]
    str w12, [x19, #G_MINEZ]
    str wzr, [x19, #G_MINE]
    b 43f
42: cbz w21, 5f                     ; a new click on the same block
43: mov w0, w10
    mov w1, w11
    mov w2, w12
    bl _bg_mine_start               ; note blocks, ore that lights up, dragon eggs
5:  ldr w9, [x19, #G_PL+PL_FLAGS]
    ubfx w1, w9, #6, #1             ; PF_EYEWATER
    bfi w1, w9, #1, #1              ; PF_GROUND
    ldr w0, [x19, #G_HITID]
    bl _sv_dig
    fmov s1, #1.0
    fcmp s0, s1
    b.ge 7f
    fcmp s0, #0.0
    b.ls 8f                         ; unbreakable
    ldr s2, [x19, #G_MINE]
    fadd s2, s2, s0
    str s2, [x19, #G_MINE]
    ; a quiet hit every fourth tick
    ldr w9, [x19, #G_TICKS]
    tst w9, #3
    b.ne 6f
    ldr w0, [x19, #G_HITID]
    mov w1, #3
    add x17, x19, #G_MINEX
    ldp w9, w10, [x17]
    ldr w11, [x19, #G_MINEZ]
    bl Lblock_sound
6:  ldr s2, [x19, #G_MINE]
    fmov s1, #1.0
    fcmp s2, s1
    b.lt 9f
7:  bl Lbreak
    ; Blocks that break at once in survival do not make the player wait
    mov w9, #5
    ldr w10, [x19, #G_PL+PL_MODE]
    cmp w10, #GM_CREATIVE
    b.eq 71f
    ldr s0, [x19, #G_MINE]
    fcmp s0, #0.0
    csel w9, w9, wzr, ne
71: str w9, [x19, #G_MINEWAIT]
79:
8:  str wzr, [x19, #G_MINE]
9:  LEAVE

; Lwatch(w25 buttons clicked) -> w0 1 for a spectator, whose clicks these were: left looks through the eyes of what is
; in front, right opens it. play_input.rs
Lwatch:
    ENTER 32
    bl _gm_spectator
    cbz w0, 9f
    str wzr, [x19, #G_MINE]
    tbz w25, #0, 1f
    bl Lfront
    stp d0, d1, [sp]
    str d2, [sp, #16]
    fmov d0, d3
    mov x0, sp
    add x1, x19, #G_DIR
    ADR x2, _lvl_main
    bl _gm_click
1:  tbz w25, #1, 2f
    bl Luse
2:  mov w0, #1
9:  LEAVE

; Lcross: whether this frame has a crosshair: always, but for a spectator only over what opens
Lcross:
    ENTER
    bl _gm_spectator
    mov w9, #0
    cbz w0, 2f
    mov w9, #64
    scvtf d0, w9
    ldr w9, [x19, #G_HASHIT]
    mov x3, #0
    cbz w9, 1f
    add x3, x19, #G_HT
    ldp d1, d2, [x3, #HT_POINT]
    ldr d3, [x3, #HT_POINT+16]
    ldr d4, [x19, #G_EYE]
    ldr d5, [x19, #G_EYE+8]
    ldr d6, [x19, #G_EYE+16]
    fsub d1, d1, d4
    fsub d2, d2, d5
    fsub d3, d3, d6
    fmul d1, d1, d1
    fmadd d1, d2, d2, d1
    fmadd d1, d3, d3, d1
    fsqrt d0, d1
1:  add x0, x19, #G_EYE
    add x1, x19, #G_DIR
    ADR x2, _lvl_main
    ldr w4, [x19, #G_HITID]
    bl _gm_crosshair
    cmp w0, #0
    mov w9, #UF_NOCROSS
    csel w9, w9, wzr, eq
2:  ADR x10, _ui
    ldr w11, [x10, #UI_FLAGS]
    and w11, w11, #~UF_NOCROSS
    orr w11, w11, w9
    str w11, [x10, #UI_FLAGS]
    LEAVE

; Lblock_sound(w0 state, w1 kind, w9 x, w10 y, w11 z)
Lblock_sound:
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    b _se_block

; Leye -> d0, d1, d2 of the player's eye after the last tick
Leye:
    ldp d0, d1, [x19, #G_PL+PL_POS]
    ldr d2, [x19, #G_PL+PL_POS+16]
    ldr s3, [x19, #G_PL+PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    ret

; Lwalk: after the player has moved. d10-d12 where they were, w23 their flags then -> w24 their flags now
Lwalk:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ; Distance walked drives the bobbing and the step sounds
    ldp d0, d1, [x19, #G_PL+PL_POS]
    ldr d2, [x19, #G_PL+PL_POS+16]
    fsub d0, d0, d10
    fsub d2, d2, d12
    fmul d0, d0, d0
    fmadd d0, d2, d2, d0
    fsqrt d0, d0
    FD d2, 0x3fe3333333333333   ; 0.6
    fmul d1, d0, d2
    fcvt s1, d1
    ADR x9, bob_walk
    ldr s2, [x9, #4]
    fadd s1, s2, s1
    stp s2, s1, [x9]
    ldr w24, [x19, #G_PL+PL_FLAGS]
    add x0, x19, #G_PL
    fmov d0, d10
    fmov d1, d11
    fmov d2, d12
    mov w1, w23
    bl _se_walk
    ; Splash on the way into water
    bic w9, w24, w23
    tst w9, #PF_INWATER
    b.eq 4f
    bl _gm_spectator
    cbnz w0, 4f
    bl Lsplash
4:
    ; Field of view follows sprinting and flying
    ldr s0, [x19, #G_FOV]
    str s0, [x19, #G_FOVPREV]
    fmov s1, #1.0
    FS s2, 0x3f933333           ; 1.15
    tst w24, #PF_SPRINT
    fcsel s1, s2, s1, ne
    bl _ov_scoped                   ; a leaf. camera.rs field_of_view_modifier
    ldr s0, [x19, #G_FOV]
    FS s2, 0x3dcccccd           ; 0.1
    cmp w0, #0
    fcsel s1, s2, s1, ne
    fsub s1, s1, s0
    fmov s2, #0.5
    fmul s1, s1, s2
    fadd s0, s0, s1
    str s0, [x19, #G_FOV]

    ldp x29, x30, [sp], #16
    ret

; Lhit -> x0 the block in front, or 0
Lhit:
    ldr w9, [x19, #G_HASHIT]
    cmp w9, #0
    add x0, x19, #G_HT
    csel x0, x0, xzr, ne
    ret

; Lrtick(w0 mouse buttons held): Ltick on a server, which decides about everything
Lrtick:
    ENTER 32
    mov w22, w0
    ldr w9, [x19, #G_TICKS]
    add w9, w9, #1
    str w9, [x19, #G_TICKS]
    ldr w9, [x19, #G_NAMETIMER]
    cbz w9, 1f
    sub w9, w9, #1
    str w9, [x19, #G_NAMETIMER]
1:
    ldr w23, [x19, #G_PL+PL_FLAGS]
    ldp d10, d11, [x19, #G_PL+PL_POS]
    ldr d12, [x19, #G_PL+PL_POS+16]
    add x0, x19, #G_PL
    bl _rm_tick
    str w0, [x19, #G_PLAYING]
    cbz w0, 9f
    ADR x9, _lvl_main
    ldr x9, [x9, #LVL_TIME]
    str x9, [x19, #G_TIME]
    bl Lwalk
    ADR x9, _sv_dead
    ldr w9, [x9]
    cbnz w9, 8f
    bl _gm_tick
    bl Lpick_now
    ldr w25, [x19, #G_CLICKS]
    bl Lhit
    mov x2, x0
    and w0, w22, #1
    and w1, w25, #1
    bl _rm_mine
    str s0, [x19, #G_MINE]
    ldr w9, [x19, #G_PLACEWAIT]
    cbz w9, 2f
    sub w9, w9, #1
    str w9, [x19, #G_PLACEWAIT]
2:  ADR x10, _sv_vit
    ldr w10, [x10, #VT_USETICKS]
    cbnz w10, 4f
    tbnz w25, #1, 3f
    tbz w22, #1, 4f
    cbnz w9, 4f
3:  bl Lpick_now
    bl Lhit
    bl _rm_use
    mov w9, #4
    str w9, [x19, #G_PLACEWAIT]
4:  tbz w25, #2, 5f
    bl Lpick_now
    bl Lhit
    cbz x0, 5f
    bl _rm_pick
5:  tbnz w22, #1, 6f
    bl _rm_use_end
6:  bl _sv_hotbar
8:  ADR x9, _rm_swings
    ldr w9, [x9]
    ADR x10, swings_seen
    ldr w11, [x10]
    str w9, [x10]
    cmp w9, w11
    b.eq 81f
    orr w9, w22, w25
    ubfiz w0, w9, #1, #1            ; the left button attacks
    bl _sv_swing
81: bl _sv_hand_tick
    ldr s0, [x19, #G_MINE]
    fcmp s0, #0.0
    cset w9, gt
    bl Lparts
9:  add x0, x19, #G_PL
    ldr w1, [x19, #G_TICKS]
    bl _cl_tick
    str wzr, [x19, #G_CLICKS]
    str wzr, [x19, #G_STICKY]
    LEAVE

; Lparts(w9 bit 0: the left button works on the block in front): the particles' tick
Lparts:
    ENTER 16
    str w9, [sp]
    CSTR x0, "particles"
    bl _cl_opt_i
    bl _pt_level
    ldr w9, [sp]
    ldr w10, [x19, #G_HASHIT]
    and w9, w9, w10
    tbz w9, #0, 1f
    ldr w0, [x19, #G_HITID]         ; no dust from what the mode does not let one break
    bl _gm_may_break
    mov w9, w0
1:  tst w9, #1
    add x1, x19, #G_HT
    csel x1, x1, xzr, ne
    add x0, x19, #G_PL
    bl _pw_tick
    LEAVE

; Ltick(w0 mouse buttons held): one 20 Hz step. PL_INPUT is set by the caller.
Ltick:
    ENTER 32
    mov w22, w0
    mov w25, #0
    add x0, x19, #G_PL
    bl _whx_begin                   ; he has passed a wormhole's plane: the tick is the other level's
    bl Lcrossed
    bl _srv_tick_begin              ; what guests have sent
    ldr w9, [x19, #G_TICKS]
    add w9, w9, #1
    str w9, [x19, #G_TICKS]
    ldr x9, [x19, #G_TIME]
    add x9, x9, #1
    str x9, [x19, #G_TIME]
    ldr w9, [x19, #G_NAMETIMER]
    cbz w9, 1f
    sub w9, w9, #1
    str w9, [x19, #G_NAMETIMER]
1:
    ; Falling through a chunk that is not there yet would be unkind
    ldp d0, d1, [x19, #G_PL+PL_POS]
    ldr d2, [x19, #G_PL+PL_POS+16]
    fcvtms w0, d0
    fcvtms w1, d2
    asr w0, w0, #4
    asr w1, w1, #4
    bl _world_get_chunk
    cbz x0, Ltick_end
    ldr s8, [x19, #G_PL+PL_HEALTH]
    ldr w23, [x19, #G_PL+PL_FLAGS]
    ldp d10, d11, [x19, #G_PL+PL_POS]
    ldr d12, [x19, #G_PL+PL_POS+16]
    bl _bg_sleep_tick               ; asleep: the bed says where he is
    cbnz w0, 2f
    bl _veh_ride_tick               ; in a boat: the boat does
    cbnz w0, 2f
    add x0, x19, #G_PL
    bl _whx_lift                    ; in a wormhole's throat there is nothing around him
    add x0, x19, #G_PL
    bl _player_tick
    bl Lwalk
2:  add x0, x19, #G_PL
    bl _whx_tick                    ; does he pass a wormhole's plane
    add x0, x19, #G_PL
    bl _port_tick                   ; standing in a Nether portal
    add x0, x19, #G_PL
    bl _bd_tick                     ; the world border, and who stands outside
    ADR x0, _lvl_main
    bl _pe_tick                     ; the animals and things too
    bl _sv_tick
    bl _gm_tick
    ADR x0, _lvl_main
    add x1, x19, #G_PL
    ldr w2, [x19, #G_RADIUS]
    bl _boss_tick
    ADR x0, _lvl_main               ; omens, raids and their raiders
    add x1, x19, #G_PL
    bl _rdr_tick
    ADR x0, _lvl_main               ; mobs take what lies around them
    bl _gear_tick
    ADR x0, _lvl_main               ; parrots come to the player's shoulders and leave them
    add x1, x19, #G_PL
    bl _land_player_tick
    ADR x0, _sv_vit
    bl _sb_tick
    ADR x9, _sv_dead
    ldr w9, [x9]
    cmp w9, #0
    cset w1, eq                     ; STT_ALIVE
    ADR x9, _bg_sleeping
    ldr w9, [x9]
    orr w10, w1, #STT_ASLEEP
    cmp w9, #0
    csel w1, w10, w1, ne
    ldr w9, [x19, #G_PL+PL_INPUT]
    orr w10, w1, #STT_SNEAKKEY
    tst w9, #IN_SNEAK
    csel w1, w10, w1, ne
    add x0, x19, #G_PL
    bl _stat_tick

    ; Hands. The dead have none.
    ADR x9, _sv_dead
    ldr w9, [x9]
    cbz w9, 61f
    ldr w9, [x19, #G_DIED]
    cbnz w9, 13f
    mov w9, #1
    str w9, [x19, #G_DIED]
    bl _sv_hotbar
    bl _cl_death
    b 13f
61: ADR x9, _bg_sleeping
    ldr w9, [x9]
    cbnz w9, 13f
    bl _veh_busy                    ; at the oars: the hands do nothing else
    ADR x9, _sv_hand
    ldr w10, [x9, #72]              ; HS_FLAGS
    bfi w10, w0, #3, #1             ; HF_BUSY
    str w10, [x9, #72]
    cbz w0, 62f
    mov w20, #0
    mov w21, #0
    bl Lmine
    b 12f
62: bl Lpick_now
    ldr w25, [x19, #G_CLICKS]
    bl Lwatch
    cbnz w0, 14f
    and w20, w22, #1
    and w21, w25, #1
    bl Lmine
    ldr w9, [x19, #G_PLACEWAIT]
    cbz w9, 8f
    sub w9, w9, #1
    str w9, [x19, #G_PLACEWAIT]
8:  ADR x10, _sv_vit                ; eating, drawing or blocking goes on until it ends
    ldr w10, [x10, #VT_USETICKS]
    cbnz w10, 11f
    tbnz w25, #1, 10f
    tbz w22, #1, 11f
    cbnz w9, 11f
10: bl Lpick_now                    ; mining may have changed what is in front
    bl Luse
    mov w9, #4
    str w9, [x19, #G_PLACEWAIT]
11: ; Middle button takes the block in front into the hand
    tbz w25, #2, 12f
    bl Lpick_now
    bl Lfront
    stp d0, d1, [sp, #-32]!
    str d2, [sp, #16]
    fmov d0, d3
    mov x0, sp
    add x1, x19, #G_DIR
    bl _sv_pick_entity              ; what is closer than the block
    add sp, sp, #32
    cbnz w0, 15f
    ldr w9, [x19, #G_HITID]
    cbz w9, 12f
    mov w0, w9
    bl _sv_pick
15: mov w9, #NAME_TICKS
    str w9, [x19, #G_NAMETIMER]
12: ; The right button let go ends eating and drawing
    tbnz w22, #1, 14f
    bl _sv_use_end
14: bl _sv_hotbar
13:
Ltick_end:
    bl _sv_hand_tick
    add x0, x19, #G_PL
    ldr w1, [x19, #G_TICKS]
    bl _cl_tick
    ADR x0, _lvl_main
    ldr x9, [x19, #G_TIME]
    str x9, [x0, #LVL_TIME]
    bl _gc_tick                     ; the clock of the day and the weather
    ; blocks and fluids tick within the simulation distance only: further out all springs of a new landscape would run
    CSTR x0, "simulationDistance"
    bl _cl_opt_i
    ldr d0, [x19, #G_PL+PL_POS]
    ldr d1, [x19, #G_PL+PL_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    asr w9, w9, #4
    asr w10, w10, #4
    ADR x11, _lvl_sim
    stp w9, w10, [x11]
    str w0, [x11, #8]
    ADR x0, _lvl_main
    bl _lvl_tick
    ADR x0, _lvl_main
    bl _bg_tick
    bl _dim_tick                    ; the levels the player is not in
    bl _srv_tick_end                ; what they get to know
    orr w9, w22, w25                ; the left button on a block
    ldr w10, [x19, #G_SWALLOW]
    bic w9, w9, w10
    bl Lparts
    str wzr, [x19, #G_CLICKS]
    str wzr, [x19, #G_STICKY]
    LEAVE

; Lrespawn: a new life at the spawn point, keeping mode and slot. vitals.s decides about the rest.
Lrespawn:
    ENTER DT_SIZE
    movi v0.2d, #0
    stp q0, q0, [sp]
    stp q0, q0, [sp, #32]
    add x0, x19, #G_SPAWN
    add x1, sp, #DT_POS
    bl _gc_respawn_point            ; /spawnpoint, /setworldspawn
    ADR x9, _sv_vit+VT_SPAWNDIM     ; the world's own spawn is in the overworld
    ldr w9, [x9]
    cmp w0, #0
    csel w9, w9, wzr, ne
    mov w10, #DTK_RESPAWN
    stp w9, w10, [sp]
    ADR x10, _lvl_main
    ldr w10, [x10, #LVL_DIM]
    cmp w9, w10
    b.eq 1f
    mov x0, sp                      ; he stays dead until the other dimension is there
    bl _dim_go
    str wzr, [x19, #G_DIED]         ; if it does not work out, the death screen shows again
    cbz w0, 9f
1:  ADR x10, _lvl_main              ; the anchor may turn out to be gone, and then he goes on from here (Lhome)
    ldr w10, [x10, #LVL_DIM]
    cbz w10, 2f
    bl Lsave
2:  ldp d0, d1, [sp, #DT_POS]
    ldr d2, [sp, #DT_POS+16]
    bl Lnewlife
9:  LEAVE

; Lnewlife(d0 x, d1 y, d2 z): the dead player lives again there, once the chunks have come
Lnewlife:
    ENTER 32
    stp d0, d1, [sp]
    str d2, [sp, #16]
    ldr w20, [x19, #G_PL+PL_MODE]
    ldr w21, [x19, #G_PL+PL_SLOT]
    bl _sv_respawn
    bl _view_unstick                ; no arrows in the new body
    str wzr, [x19, #G_DIED]
    add x0, x19, #G_PL
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    bl _player_init
    str w20, [x19, #G_PL+PL_MODE]
    str w21, [x19, #G_PL+PL_SLOT]
    bl Lmode
    ADR x9, _ui                     ; one life only: from now on the player watches. lan_actions/respawn.rs
    ldr w9, [x9, #UI_FLAGS]
    tst w9, #UF_HARDCORE
    b.eq 1f
    mov w0, #GM_SPECTATOR
    bl _sv_set_mode
1:
    bl _sv_hotbar
    str wzr, [x19, #G_PLAYING]
    mov w9, #1
    str w9, [x19, #G_NEWWORLD]
    LEAVE

; Lready: starts play once the chunk under the player is lit
Lready:
    ldr w9, [x19, #G_PLAYING]
    cbnz w9, 9f
    ADR x9, play_at
    ldr w9, [x9]
    cmp w9, #1
    b.ne 9f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr d0, [x19, #G_PL+PL_POS]
    ldr d2, [x19, #G_PL+PL_POS+16]
    fcvtms w0, d0
    fcvtms w1, d2
    asr w0, w0, #4
    asr w1, w1, #4
    stp w0, w1, [sp, #-16]!
    add x0, x19, #G_PL
    bl _ov_loading                  ; the loading screen's map and bar
    ldp w0, w1, [sp], #16
    bl _world_get_chunk
    cbz x0, 1f
    ldr w9, [x0, #CH_STATE]
    cmp w9, #CS_LIT
    b.lt 1f
    add x0, x19, #G_PL
    bl _dim_arrive
    cbz w0, 1f
    str w0, [sp, #-16]!
    mov w9, #1
    str w9, [x19, #G_PLAYING]
    bl _ui_top
    cmp w0, #SC_LOADING
    b.ne 2f
    mov w0, #0
    bl _ui_only
2:  ldr w10, [sp], #16
    ldr w9, [x19, #G_NEWWORLD]
    cbnz w9, 5f
    cmp w10, #2                     ; just arrived in another dimension
    b.ne 1f
    bl Ldim_there
    ADR x9, _dim_to
    ldr w9, [x9, #DT_KIND]
    cmp w9, #3                      ; DTK_PORTAL: his place and the portal there are saved together
    b.ne 3f
    bl Lsave
    b 1f
5:  str wzr, [x19, #G_NEWWORLD]
    add x0, x19, #G_PL
    add x1, x19, #G_SPAWN
    bl _bg_respawn                  ; beside the bed or the anchor, if it still stands
    cmp w0, #1
    b.eq 3f
    b.lt 4f
    str wzr, [x19, #G_PLAYING]      ; gone: now the chunks of the world's spawn
    mov w9, #1
    str w9, [x19, #G_NEWWORLD]
    ADR x9, _lvl_main               ; the world's spawn is in the overworld
    ldr w9, [x9, #LVL_DIM]
    cbz w9, 1f
    bl Lhome
    b 1f
4:  add x0, x19, #G_PL              ; a free column near the world's spawn, as far as respawn_radius says
    add x1, x19, #G_SPAWN
    mov x2, #0
    bl _spf_step
    cbnz w0, 3f
    str wzr, [x19, #G_PLAYING]      ; the chunk of that column first
    mov w9, #1
    str w9, [x19, #G_NEWWORLD]
    b 1f
3:  bl Llevel                       ; the seed is on disk before the first edit
    bl _set_first
    cbz w0, 1f
    mov w0, #1
    bl _set_commit
1:  ldp x29, x30, [sp], #16
9:  ret

; Lhome: from a dimension where the bed or anchor is gone, on to the world's spawn. He lives already
Lhome:
    ENTER DT_SIZE
    movi v0.2d, #0
    stp q0, q0, [sp]
    stp q0, q0, [sp, #32]
    ldp x9, x10, [x19, #G_PL+PL_POS]
    ldr x11, [x19, #G_PL+PL_POS+16]
    stp x9, x10, [sp, #DT_POS]
    str x11, [sp, #DT_POS+16]
    mov w9, #DTK_HOME
    str w9, [sp, #DT_KIND]
    mov x0, sp
    bl _dim_go
    LEAVE

; ---- the frame ----

; Ltitle: a frame without a world: only the screen
Ltitle:
    ENTER
    bl _skinui_frame
    mov w0, #0
    bl _rl_step                     ; other resource packs
    bl _lists_poll
    add x0, x19, #G_EYE             ; starts sounds whose file has just come
    movi d0, #0
    movi d1, #0
    bl _se_listener
    add x0, x19, #G_FP
    mov x1, #FP_SIZE
    bl _bzero
    fmov s0, #1.0
    add x9, x19, #G_FP+FP_VIEWPROJ
    add x10, x19, #G_FP+FP_INVVP
    mov w11, #4
1:  str s0, [x9], #20
    str s0, [x10], #20
    subs w11, w11, #1
    b.ne 1b
    add x0, x19, #G_FP
    mov x1, #0
    bl _cl_hud
    bl Lpresent
    LEAVE

; Lview -> w0 1 when there is a world to look at
Lview:
    ADR x9, play_at
    ldr w9, [x9]
    mov w0, w9
    cmp w9, #2
    b.ne 1f
    ADR x9, _rm_active
    ldr w9, [x9]
    cmp w9, #3
    cset w0, eq
1:  ret

; Lviewdist() -> w0 the render distance in chunks. x19 = G. Leaf, uses x9, x10
Lviewdist:
    ldr w0, [x19, #G_RADIUS]
    ADR x9, play_at
    ldr w9, [x9]
    ADR x10, _rm_view
    ldr w10, [x10]
    cmp w9, #2
    csel w0, w10, w0, eq
    ADR x9, _whx_view               ; just out of a wormhole
    ldr w9, [x9]
    cmp w9, #0
    ccmp w9, w0, #0, ne
    csel w0, w9, w0, lt
    ret

.zerofill __DATA,__bss,waiting,4,2          ; 1 while Lwait_frame draws
.zerofill __DATA,__bss,waited,4,2           ; frames drawn inside this tick
.zerofill __DATA,__bss,wait_from,8,3        ; f32 yaw, pitch as the tick has them
.zerofill __DATA,__bss,wait_look,8,3        ; and where the player looks by now
.zerofill __DATA,__bss,wait_is,IS_SIZE,3    ; the input of these frames: the tick may still read G_IS
.ifdef HARNESS
.zerofill __DATA,__bss,wait_script,4,2      ; `waits`: ticks of a script draw such frames too
.zerofill __DATA,__bss,wait_turn,8,3        ; f32 mouse motion of each of them
.zerofill __DATA,__bss,wait_all,4,2         ; all since `waits`
.endif

; Lwait_frame(): _mw_frame_fn of mapfind.s. The tick waits for a search and the window goes on: the picture, looking around,
; the window's size. Nothing the tick reads may change, so no chunk comes or goes and the block in front stays the one it was.
; Keys and clicks are kept for after the tick. Closing the window stays on record in win.s until the next Lpoll
Lwait_frame:
    ENTER
    ADR x19, g
    ADR x20, waited
    ADR x21, wait_look
    ldr w9, [x20]
    cbnz w9, 1f
    ldr x10, [x19, #G_PL+PL_YAW]
    str x10, [x21]
    ADR x11, wait_from
    str x10, [x11]
1:  add w9, w9, #1
    str w9, [x20]
.ifdef HARNESS
    ADR x9, wait_script
    ldr w24, [x9]
    cbz w24, 1f
    add x0, x19, #G_PL
    bl _mw_before
1:
.endif
    ADR x22, wait_is
.ifdef HARNESS
    cbnz w24, 2f                    ; no window
.endif
    mov x0, x22
    bl _win_poll
    bl _cl_keep
    ldr w9, [x22, #IS_RESIZED]
    cbz w9, 2f
    ldp w0, w1, [x22, #IS_WIDTH]
    str w0, [x19, #G_W]
    str w1, [x19, #G_H]
    bl _gfx_resize
2:  ldp s0, s1, [x22, #IS_MDX]
    ldr w9, [x19, #G_GRABBED]
    ldr w10, [x22, #IS_FOCUS]
.ifdef HARNESS
    cbz w24, 1f
    ADR x11, wait_turn
    ldp s0, s1, [x11]
    mov w9, #1
    mov w10, #1
    ADR x11, wait_all
    ldr w12, [x11]
    add w12, w12, #1
    str w12, [x11]
1:
.endif
    cmp w9, #0
    ccmp w10, #0, #4, ne
    b.eq 3f
    mov x0, x21
    bl Llook
3:  ldr x23, [x19, #G_PL+PL_YAW]
    ldr x9, [x21]
    str x9, [x19, #G_PL+PL_YAW]
    ldr w0, [x19, #G_W]
    ldr w1, [x19, #G_H]
    ldp s0, s1, [x22, #IS_MX]
    fcvtzs w2, s0
    fcvtzs w3, s1
    bl _cl_begin
    ADR x25, waiting
    mov w9, #1
    str w9, [x25]
    bl _rt_time_ns
    ldr x9, [x19, #G_START]
    sub x0, x0, x9
    ucvtf d1, x0
    ADR x10, c_ns
    ldr d2, [x10]
    fmul d1, d1, d2
    fcvt s1, d1
    fmov s0, #1.0
    bl Lshow
    str wzr, [x25]
    str x23, [x19, #G_PL+PL_YAW]
.ifdef HARNESS
    cbz w24, 1f
    add x0, x19, #G_PL
    bl _mw_after
1:
.endif
    LEAVE

; Lwait_end(): after a tick. Where the player looked meanwhile, and the GUI's list again, which those frames have used
Lwait_end:
    ADR x9, waited
    ldr w10, [x9]
    cbnz w10, 1f
    ret
1:  str wzr, [x9]
    ADR x9, wait_look
    ldp s0, s1, [x9]
    ADR x9, wait_from
    ldp s2, s3, [x9]
    ldp s4, s5, [x19, #G_PL+PL_YAW]
    fcmp s2, s4                     ; the tick may have turned the player: then by as much
    fccmp s3, s5, #0, eq
    b.eq 2f
    fsub s0, s0, s2
    fsub s1, s1, s3
    fadd s0, s0, s4
    fadd s1, s1, s5
    FS s2, 0x42b40000               ; 90
    fminnm s1, s1, s2
    fneg s2, s2
    fmaxnm s1, s1, s2
2:  stp s0, s1, [x19, #G_PL+PL_YAW]
    b Lbegin

; Lcrossed(w0 of _whx_frame or _whx_begin): he is in another level since just now, and nothing of it is in his hands yet; and what is due
Lcrossed:
    tbz w0, #0, 1f
    str wzr, [x19, #G_HASHIT]
    str wzr, [x19, #G_HITID]
    str wzr, [x19, #G_MINE]
    str wzr, [x19, #G_MINEWAIT]
1:  tbz w0, #1, 2f
    b Lautosave
2:  ret

; Lframe(s0 partial tick 0..1, s1 seconds): fills G_FP and draws it
Lframe:
    ENTER 64
    fmov s8, s0
    fmov s9, s1
    ADR x9, waiting
    ldr w9, [x9]
    cbnz w9, 2f                     ; inside a tick: Lwait_frame
    bl _skinui_frame
    mov w0, #1
    bl _rl_step                     ; other resource packs
    fmov s0, s8
    add x0, x19, #G_PL
    bl _whx_frame                   ; through a wormhole, in the frame in which his eyes pass its plane
    bl Lcrossed
    ldp d0, d1, [x19, #G_PL+PL_POS]
    ldr d2, [x19, #G_PL+PL_POS+16]
    fmov d1, d2
    bl _stream_update
    bl Lready
    add x0, x19, #G_PL
    bl _wh_update                   ; an optional mod: nothing without MCASM_WORMHOLES=1
2:
    add x0, x19, #G_FP
    mov x1, #FP_SIZE
    bl _bzero

    ; Camera between the last two ticks
    fmov s0, s8
    bl _gm_frame                    ; the eyes of a watched entity
    fcvt d8, s8                     ; partial as f64 from here on
    ldp d0, d1, [x19, #G_PL+PL_POS]
    ldr d2, [x19, #G_PL+PL_POS+16]
    ldp d3, d4, [x19, #G_PL+PL_PREV]
    ldr d5, [x19, #G_PL+PL_PREV+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmadd d0, d0, d8, d3
    fmadd d1, d1, d8, d4
    fmadd d2, d2, d8, d5
    ldp s3, s4, [x19, #G_PL+PL_EYE]     ; PL_EYE, PL_EYEPREV
    fcvt d3, s3
    fcvt d4, s4
    fsub d3, d3, d4
    fmadd d3, d3, d8, d4
    fadd d1, d1, d3
    add x17, x19, #G_EYE
    stp d0, d1, [x17]
    str d2, [x19, #G_EYE+16]
    add x17, x19, #G_FP+FP_CAMX
    stp d0, d1, [x17]
    str d2, [x19, #G_FP+FP_CAMZ]
    ADR x9, _wh_in
    ldr w9, [x9]
    cbz w9, 3f
    add x0, x19, #G_PL              ; in a wormhole's throat they are elsewhere
    add x1, x19, #G_EYE
    fcvt s0, d8
    bl _whx_eye
    add x17, x19, #G_EYE
    ldp d0, d1, [x17]
    ldr d2, [x17, #16]
    add x17, x19, #G_FP+FP_CAMX
    stp d0, d1, [x17]
    str d2, [x17, #16]
3:  ADR x9, waiting
    ldr w9, [x9]
    cbnz w9, 1f
    ldp d0, d1, [x17]
    ldr d2, [x17, #16]
    bl Lpick
    ADR x9, _wh_in                  ; and nothing is in reach
    ldr w9, [x9]
    cbz w9, 4f
    str wzr, [x19, #G_HASHIT]
    str wzr, [x19, #G_HITID]
4:  bl Lcross

    ; Projection: the player's field of view, wider while sprinting, narrower under water
    CSTR x0, "biomeBlendRadius"
    bl _cl_opt_i
    bl _bc_set_blend
    cbz w0, 1f
    bl _stream_remesh_all
1:  CSTR x0, "fov"
    bl _cl_opt_i
    scvtf s10, w0
    FS s1, 0x3c8efa35           ; pi / 180
    fmul s10, s10, s1
    ldr s0, [x19, #G_FOV]
    ldr s1, [x19, #G_FOVPREV]
    fcvt s2, d8
    fsub s0, s0, s1
    fmadd s0, s0, s2, s1
    fmul s0, s0, s10
    ldr w20, [x19, #G_PL+PL_FLAGS]
    tst w20, #PF_EYEWATER
    FS s1, 0x3f5b6db7           ; 60/70
    fmul s1, s0, s1
    fcsel s0, s1, s0, ne
    ldr w9, [x19, #G_W]
    ldr w10, [x19, #G_H]
    ucvtf s1, w9
    ucvtf s2, w10
    fdiv s1, s1, s2
    fmov s10, s1
    fmov s2, s1
    fmov s1, s0
    add x0, x19, #G_FP
    add x1, x19, #G_PL
    fcvt s0, d8
    bl _view_camera                 ; F5: from the eyes to where the camera stands. G_EYE stays with the eyes
    fmov s11, s0
    mov w20, w0
    ADR x0, _view_pl
    add x0, x0, #PL_YAW
    fcvt s0, d8
    bl _whx_look                    ; and which way they look there
    fmov s0, s11
    fmov s2, s0
    add x0, x19, #G_FP+FP_CAMX
    bl _loc_camera                  ; locator.s: where the dots of the locator bar are. Leaves w20 and s11
    add x0, x19, #G_FP+FP_CAMX
    ADR x9, _view_pl
    ldp s0, s1, [x9, #PL_YAW]
    bl _se_listener
    bl Lviewdist
    bl _sky_far                 ; past the terrain and the clouds
    bl _lod_far
    fmov s3, s0
    fmov s0, s11
    fmov s1, s10
    FS s2, 0x3d4ccccd           ; near 0.05
    add x0, x19, #G_PROJ
    bl _mat_perspective
    ADR x9, _view_pl
    ldp s1, s0, [x9, #PL_YAW]
    add x0, x19, #G_VIEW
    bl _mat_view

    ; The sway of walking and the tilt of a hit, for the world and the hands alike
    CSTR x0, "bobView"
    bl _cl_opt_i
    movi d2, #0
    movi d3, #0
    cbz w0, 1f
    ldp s3, s2, [x19, #G_PL+PL_BOB] ; PL_BOB, PL_BOBPREV
1:  ADR x9, bob_walk
    ldp s0, s1, [x9]
    fcvt s4, d8
    ADR x1, _sv_vit
    ldr s5, [x1, #VT_HURTDIR]
    ADR x0, bob_mat
    bl _entm_bob
    add x0, x19, #G_TMP
    add x1, x19, #G_PROJ
    ADR x2, bob_mat
    bl _mat_mul
    ldr w9, [x19, #G_W]
    ldr w10, [x19, #G_H]
    ucvtf s0, w9
    ucvtf s1, w10
    fdiv s0, s0, s1
    FS s1, 0x44c00000
    FS s2, 0x428c0000               ; 70 degrees, 60 in water
    FS s3, 0x42700000
    tst w20, #PF_EYEWATER
    fcsel s2, s3, s2, ne
    add x0, x19, #G_FP+FP_HANDVP
    ADR x1, bob_mat
    add x2, x19, #G_VIEW
    bl _entm_hand_view
    add x0, x19, #G_VIEW
    bl _whx_roll
    add x0, x19, #G_FP+FP_VIEWPROJ
    add x1, x19, #G_TMP
    add x2, x19, #G_VIEW
    bl _mat_mul
    add x0, x19, #G_PLANES
    add x1, x19, #G_FP+FP_VIEWPROJ
    bl _frustum_extract

    add x0, x19, #G_FP
    ADR x1, _view_pl
    ADR x2, _lvl_main
    bl Lviewdist
    mov w4, w0
    add x0, x19, #G_FP
    ldr w3, [x19, #G_TICKS]
    fmov s0, s9
    fcvt s1, d8
    bl _sky_frame
    add x0, x19, #G_FP
    ADR x1, _lvl_main
    ldr x2, [x19, #G_SEED]
    ADR x9, play_at
    ldr w3, [x9]
    bl _lod_frame                   ; distant terrain, off by default
    bl Lviewdist
    mov w3, w0
    add x0, x19, #G_FP
    ADR x1, _lvl_main
    ldr w2, [x19, #G_TICKS]
    bl _bolt_frame                  ; after the camera is set
    bl Lviewdist
    mov w3, w0
    add x0, x19, #G_FP
    ADR x1, _lvl_main
    ldr w2, [x19, #G_TICKS]
    fcvt s0, d8
    bl _beam_frame
    bl Lviewdist
    mov w2, w0
    add x0, x19, #G_FP
    ADR x1, _view_pl
    fcvt s0, d8
    bl _bd_frame                    ; the world border, and how red the edge of the screen is

    add x0, x19, #G_FP
    add x1, x19, #G_PLANES
    bl _stream_draws
.ifdef HARNESS
    ADR x9, _dim_place
    ldr w9, [x9]
    mov w10, #1
    lsl w10, w10, w9
    ADR x11, _drawn                 ; lod.s
    ldp w12, w13, [x11]
    orr w12, w12, w10
    ldr w9, [x19, #G_FP+FP_NDRAWS]
    add w13, w13, w9
    stp w12, w13, [x11]
.endif
    ADR x9, _cl_quads
    str x9, [x19, #G_FP+FP_ENT]
    str wzr, [x19, #G_FP+FP_ENTQUADS]
    add x0, x19, #G_FP
    add x1, x19, #G_PL
    ADR x2, _lvl_main
    fcvt s0, d8
    bl _cl_ents
    ldr w9, [x19, #G_HASHIT]
    cbz w9, 1f
    add x0, x19, #G_HT
    ldr w1, [x19, #G_HITID]
    bl _gm_outline
    cbz w0, 1f
    ADR x9, _ui                     ; no outline with the HUD hidden, F1: hud_render.rs block_outline_drawn. Cracks stay
    ldr w9, [x9, #UI_FLAGS]
    tst w9, #UF_NOHUD
    b.ne 11f
    bl Lahead                       ; nor of the block behind an entity
    cbnz w0, 11f
    add x17, x19, #G_HT+HT_X        ; nor of one that is not seen
    ldp w0, w1, [x17]
    ldr w2, [x19, #G_HT+HT_Z]
    ldr w3, [x19, #G_HITID]
    GOT x9, _wh_unseen
    blr x9
    cbnz w0, 11f
    bl Loutline
11: bl Lcracks
1:  CSTR x0, "fov"                  ; the lines of fishing rods, behind the outline's
    bl _cl_opt_i
    scvtf s0, w0
    ldr w9, [x19, #G_W]
    ldr w10, [x19, #G_H]
    ucvtf s1, w9
    ucvtf s2, w10
    fdiv s1, s1, s2
    add x0, x19, #G_FP
    bl _entm_lines
    ldr s0, [x19, #G_MINE]          ; and what others mine
    fcmp s0, #0.0
    add x1, x19, #G_HT+HT_X
    csel x1, x1, xzr, hi
    add x0, x19, #G_FP
    bl _crk_frame
    add x0, x19, #G_FP
    ADR x1, _view_pl
    fcvt s0, d8
    bl _pw_quads
    add x0, x19, #G_IS
    mov w1, #BI_PLAYERS
    bl _cl_bind
    ADR x9, _cl_tab
    str w0, [x9]
    add x0, x19, #G_FP
    fcvt s0, d8
    ADR x1, Ldebug
    bl _cl_hud
    bl Lpresent
    LEAVE

; Lcorner(w0 corner number, x1 f64[6] box, d0 growth) -> s0, s1, s2: that corner relative to the camera.
; Clobbers d3-d5.
Lcorner:
    fneg d5, d0
    ldp d3, d4, [x1]
    ldr d1, [x1, #24]
    tst w0, #1
    fcsel d3, d1, d3, ne
    ldr d1, [x1, #32]
    tst w0, #2
    fcsel d4, d1, d4, ne
    ldr d2, [x1, #16]
    ldr d1, [x1, #40]
    tst w0, #4
    fcsel d2, d1, d2, ne
    fcsel d1, d0, d5, ne
    fadd d2, d2, d1
    tst w0, #2
    fcsel d1, d0, d5, ne
    fadd d4, d4, d1
    tst w0, #1
    fcsel d1, d0, d5, ne
    fadd d3, d3, d1
    add x17, x19, #G_FP+FP_CAMX
    ldp d0, d1, [x17]
    ldr d5, [x17, #16]
    fsub d0, d3, d0
    fsub d1, d4, d1
    fsub d2, d2, d5
    fcvt s0, d0
    fcvt s1, d1
    fcvt s2, d2
    ret

; Lahead -> w0 1: an entity is under the crosshair and nearer than the block. hand.rs entity_targeted, which looks as far as the block
Lahead:
    ENTER 16
    add x9, x19, #G_EYE
    add x10, x19, #G_HT+HT_POINT
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    ldp d3, d4, [x10]
    ldr d5, [x10, #16]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fmul d3, d3, d3
    fmadd d3, d4, d4, d3
    fmadd d3, d5, d5, d3
    fsqrt d0, d3
    ADR x0, _lvl_main
    mov x1, x9
    add x2, x19, #G_DIR
    mov x3, sp
    bl _combat_pick
    LEAVE

; Loutline: thin dark lines around the boxes of the block under the crosshair
Loutline:
    ENTER 0
    ADR x20, lines
    str x20, [x19, #G_FP+FP_LINES]
    ADR x24, outline
    ldr w25, [x19, #G_NBOX]
    mov w22, #24
    mul w9, w25, w22
    str w9, [x19, #G_FP+FP_NLINES]
    MOV32 w23, 0x66000000
2:  ADR x21, edges
    mov w22, #24
1:  ldrb w0, [x21], #1
    mov x1, x24
    FD d0, 0x3f60624dd2f1a9fc   ; 0.002
    bl Lcorner
    stp s0, s1, [x20]
    str s2, [x20, #LV_Z]
    str w23, [x20, #LV_COLOR]
    add x20, x20, #LV_SIZE
    subs w22, w22, #1
    b.ne 1b
    add x24, x24, #48
    subs w25, w25, #1
    b.ne 2b
    LEAVE

; Lcracks: six quads over the block being mined, after the mobs' quads in the same buffer
Lcracks:
    ENTER 0
    ldr s0, [x19, #G_MINE]
    fcmp s0, #0.0
    b.ls 9f
    fmov s1, #10.0
    fmul s0, s0, s1
    fcvtzu w24, s0
    mov w9, #9
    cmp w24, w9
    csel w24, w24, w9, lo
    add w24, w24, #T_BREAK_0
    ldr w22, [x19, #G_FP+FP_ENTQUADS]
    ldr x9, [x19, #G_FP+FP_ENT]
    add w10, w22, #6
    str w10, [x19, #G_FP+FP_ENTQUADS]
    mov w10, #EV_SIZE*4
    umaddl x20, w22, w10, x9
    ; lit like the brightest neighbour
    mov w26, #0
    ADR x23, crack_dirs
    mov w25, #6
1:  add x17, x19, #G_HT+HT_X
    ldp w0, w1, [x17]
    ldr w2, [x19, #G_HT+HT_Z]
    ldrsb w9, [x23], #1
    ldrsb w10, [x23], #1
    ldrsb w11, [x23], #1
    add w0, w0, w9
    add w1, w1, w10
    add w2, w2, w11
    bl _world_get_light
    and w9, w0, #0xf0
    and w10, w0, #0x0f
    and w11, w26, #0xf0
    and w12, w26, #0x0f
    cmp w9, w11
    csel w9, w9, w11, hi
    cmp w10, w12
    csel w10, w10, w12, hi
    orr w26, w9, w10
    subs w25, w25, #1
    b.ne 1b
    ADR x21, faces
    ADR x23, face_uv
    mov w25, #0
2:  ldrb w0, [x21, w25, uxtw]
    add x1, x19, #G_BOX
    FD d0, 0x3f50624dd2f1a9fc   ; 0.001
    bl Lcorner
    stp s0, s1, [x20]
    str s2, [x20, #EV_Z]
    and w9, w25, #3
    add x9, x23, w9, uxtw #1
    ldrb w10, [x9]
    ldrb w11, [x9, #1]
    ucvtf s0, w10
    ucvtf s1, w11
    stp s0, s1, [x20, #EV_U]
    mov w9, #-1
    stp w24, w9, [x20, #EV_LAYER]
    str w26, [x20, #EV_LIGHT]
    add x20, x20, #EV_SIZE
    add w25, w25, #1
    cmp w25, #24
    b.lt 2b
9:  LEAVE
.section __TEXT,__const
crack_dirs: .byte 0,-1,0, 0,1,0, 0,0,-1, 0,0,1, -1,0,0, 1,0,0
.p2align 2
.text

; Ldebug: F3, drawn between the HUD and the open screen
Ldebug:
    ENTER 176
    ADR x19, g
    ldr w9, [x19, #G_DEBUG]
    cbz w9, 9f
    mov w28, #2
    ; Every line: the values at sp, then DLINE format
.macro DLINE text
    add x0, sp, #80
    mov x1, #96
    CSTR x2, "\text"
    bl _snprintf
    bl Ldebug_line
.endm
    ldr w9, [x19, #G_FPS]
    ldr w10, [x19, #G_PRESENT_RATE]
    stp x9, x10, [sp]
    DLINE "Minecraft in Assembly 26.4.1, %d render fps, %d presents/s"
    add x0, x19, #G_STATS
    bl _stream_stats
    add x17, x19, #G_STATS
    ldp w9, w10, [x17]
    ldp w11, w12, [x17, #8]
    ldr w13, [x19, #G_FP+FP_ENTQUADS]
    stp x9, x10, [sp]
    stp x11, x12, [sp, #16]
    str x13, [sp, #32]
    DLINE "chunks %u, jobs %u, sections %u, quads %u, entity quads %u"
    ldp d0, d1, [x19, #G_PL+PL_POS]
    ldr d2, [x19, #G_PL+PL_POS+16]
    fcvtms w20, d0
    fcvtms w21, d1
    fcvtms w22, d2
    stp d0, d1, [sp]
    str d2, [sp, #16]
    DLINE "XYZ: %.3f / %.5f / %.3f"
    stp x20, x21, [sp]
    asr w9, w20, #4
    asr w10, w22, #4
    stp x22, x9, [sp, #16]
    str x10, [sp, #32]
    DLINE "Block: %d %d %d  Chunk: %d %d"
    ldp s0, s1, [x19, #G_PL+PL_YAW]
    fcvt d0, s0
    fcvt d1, s1
    stp d0, d1, [sp]
    DLINE "Facing: %.1f / %.1f"
    mov w0, w20
    mov w1, w21
    mov w2, w22
    bl _world_get_light
    ubfx w9, w0, #4, #4
    and w10, w0, #15
    stp x9, x10, [sp]
    DLINE "Light: %d sky, %d block"
    ldr x9, [x19, #G_SEED]
    ADR x10, _lvl_main
    ldr x10, [x10, #LVL_DAYTIME]
    stp x9, x10, [sp]
    DLINE "Seed: %lld  Time: %lld"
    ldr w9, [x19, #G_HASHIT]
    cbz w9, 9f
    ldr w0, [x19, #G_HITID]
    bl _st_rec
    ldrh w23, [x0, #ST_BLOCK]
    mov w0, #SEC_BLOCKS
    add x1, sp, #72
    bl _pack_sec
    mov w9, #BK_SIZE
    umull x9, w23, w9
    ldr w0, [x0, x9]                ; BK_NAME
    bl _pack_str
    str x0, [sp]
    add x17, x19, #G_HT+HT_X
    ldp w9, w10, [x17]
    ldr w11, [x19, #G_HT+HT_Z]
    stp x9, x10, [sp, #8]
    str x11, [sp, #24]
    DLINE "Looking at %s, %d %d %d"
9:  LEAVE
; the text at [caller's sp, 80]
Ldebug_line:
    add x0, sp, #80
    ENTER 0
    mov x20, x0
    bl _text_width
    add w2, w0, #2
    mov w0, #1
    sub w1, w28, #1
    mov w3, #9
    MOV32 w4, 0x90505050
    bl _gui_fill
    mov x0, x20
    mov w1, #2
    mov w2, w28
    MOV32 w3, 0xffe0e0e0
    mov w4, #0
    bl _text_draw
    add w28, w28, #9
    str w28, [x29, #88]             ; the caller's x28
    LEAVE
; ---- playing in the window ----

; One line a second when requested. Process CPU includes all workers. Completed
; GPU samples lag submissions by the three frames in flight. Neither is wall time.
Lfps_report:
    ENTER 256
    mov w20, w9                     ; submitted frames in this interval
    mov w0, #12                     ; CLOCK_PROCESS_CPUTIME_ID
    bl _clock_gettime_nsec_np
    ADR x9, fps_log
    ldr x10, [x9, #8]
    str x0, [x9, #8]
    ldr d0, [x9, #16]
    str xzr, [x9, #16]
    cbz w20, 1f
    sub x10, x0, x10
    mov w11, #1000
    umull x11, w20, w11
    udiv x10, x10, x11              ; CPU microseconds per frame
    mov w11, #1000
    ucvtf d1, w11
    ucvtf d2, w20
    fmul d0, d0, d1
    fdiv d0, d0, d2
    fcvtzu x11, d0
    stp x10, x11, [sp, #8]
    bl _win_limits
    stp x0, x1, [sp, #24]
    ldr w9, [x19, #G_FPS]
    str x9, [sp]
    ldr w9, [x19, #G_W]
    ldr w10, [x19, #G_H]
    stp x9, x10, [sp, #40]
    ldr w9, [x19, #G_RADIUS]
    ldr w10, [x19, #G_PRESENT_RATE]
    stp x9, x10, [sp, #56]
    add x0, sp, #128
    bl _stream_stats
    ldp w9, w10, [sp, #128]
    stp x9, x10, [sp, #72]
    ldr w9, [sp, #136]
    ldr w10, [x19, #G_TICKS]
    stp x9, x10, [sp, #88]
    bl _stream_ready
    str x0, [sp, #104]
    bl _getpid
    mov w1, #0                      ; RUSAGE_INFO_V0
    add x2, sp, #128
    bl _proc_pid_rusage
    ldr x9, [sp, #128+72]           ; ri_phys_footprint
    cmp w0, #0
    csel x9, x9, xzr, eq
    lsr x9, x9, #10
    str x9, [sp, #112]
    mov w0, #2
    CSTR x1, "Window FPS %u  CPU %lu us  GPU %lu us  VSync %u  period %lu  %ux%u  radius %u  presents/s %u  chunks %u  jobs %u  sections %u  tick %u  ready %u  footprint %lu KiB\n"
    bl _dprintf
1:  LEAVE

; Lplay -> 0 when the player quits
Lplay:
    ENTER 16
    CSTR x0, "MCASM_LOG_FPS"
    bl _getenv
    mov x25, x0
    cbz x25, Lplay_start
    mov w0, #12
    bl _clock_gettime_nsec_np
    ADR x9, fps_log
    stp x25, x0, [x9]
Lplay_start:
    ADR x9, said_keep
    mov w10, #1
    str w10, [x9]
    mov w20, #-1                    ; what the title says: 0 playing, 1 paused, 2 loading, 3 saving fails
Lplay_loop:
    bl Lpoll
    ldr w9, [x19, #G_IS+IS_CLOSED]
    cbnz w9, Lplay_done
    bl Lpending
    ; Time since the last frame. After a stall the world does not race to catch up.
    bl _rt_time_ns
    ldr x9, [x19, #G_CLOCK]
    str x0, [x19, #G_CLOCK]
    sub x21, x0, x9
    MOV64 x10, 250000000
    cmp x21, x10
    csel x21, x21, x10, lo
    ldr x10, [x19, #G_FPSTIME]
    sub x10, x0, x10
    MOV64 x11, 1000000000
    cmp x10, x11
    b.lo 1f
    str x0, [x19, #G_FPSTIME]
    ldr w9, [x19, #G_FRAMES]
    str wzr, [x19, #G_FRAMES]
    ldr w12, [x19, #G_PRESENTS]
    str wzr, [x19, #G_PRESENTS]
    mul x12, x12, x11
    udiv x12, x12, x10
    str w12, [x19, #G_PRESENT_RATE]
    mul x11, x9, x11
    udiv x11, x11, x10
    str w11, [x19, #G_FPS]
    cbz x25, 1f
    bl Lfps_report
1:
    bl Lsaved
    bl Lserver
    bl Lbegin
    add x0, x19, #G_IS
    bl _cl_events
    bl Linput
    mov w22, w0                     ; 1 = the world runs
    ldr w9, [x19, #G_PLAYING]
    eor w10, w22, #1
    mov w11, #2
    cmp w9, #0
    csel w10, w11, w10, eq
    ldr w9, [x19, #G_SAVEBAD]
    cmp w9, #0
    mov w11, #3
    csel w10, w11, w10, ne
    ADR x9, play_at
    ldr w23, [x9]
    cmp w23, #0
    csel w10, w10, wzr, ne
    cmp w10, w20
    b.eq 2f
    mov w20, w10
    CSTR x0, "Minecraft in Assembly - YOUR CHANGES ARE NOT BEING SAVED: check the disk and the world folder"
    cmp w20, #3
    b.eq 3f
    CSTR x0, "Minecraft in Assembly"
    cbz w20, 3f
    CSTR x0, "Minecraft in Assembly - loading"
    cmp w20, #2
    b.eq 3f
    CSTR x0, "Minecraft in Assembly - paused"
3:  bl _win_title
2:
    ldr x9, [x19, #G_SNDACC]        ; music and what hums, 20 times a second wherever the player is
    add x9, x9, x21
    MOV64 x10, TICK_NS
    udiv x24, x9, x10
    msub x9, x24, x10, x9
    str x9, [x19, #G_SNDACC]
7:  cbz x24, 8f
    eor w0, w22, #1
    bl Lsound
    sub x24, x24, #1
    b 7b
8:  ldr w9, [x19, #G_PLAYING]
    and w22, w22, w9
    cmp w23, #1                     ; a server's clock runs from the first moment
    cset w9, hi
    orr w22, w22, w9
    ldr x9, [x19, #G_ACC]
    cbz w22, 5f
    add x9, x9, x21
4:  MOV64 x10, TICK_NS
    cmp x9, x10
    b.lo 5f
    sub x9, x9, x10
    str x9, [x19, #G_ACC]
    cmp w23, #2
    b.ne 41f
    ldr w0, [x19, #G_BUTTONS]
    bl Lrtick
    b 6f
41: ADR x9, _mw_on                  ; a search for a map in here draws frames
    mov w10, #1
    str w10, [x9]
    bl Lsaid
    ldr w0, [x19, #G_BUTTONS]       ; a command can clobber w0
    bl Ltick
    ADR x9, _mw_on
    str wzr, [x9]
    bl Lwait_end
    ldr w9, [x19, #G_TICKS]
    mov w10, #AUTOSAVE_TICKS
    udiv w11, w9, w10
    msub w9, w11, w10, w9
    cbnz w9, 6f
    bl Lautosave
6:  ldr x9, [x19, #G_ACC]
    b 4b
5:  str x9, [x19, #G_ACC]
    ucvtf d0, x9
    ADR x10, c_tick
    ldr d1, [x10]
    fdiv d0, d0, d1
    fcvt s0, d0
    ldr x9, [x19, #G_CLOCK]
    ldr x10, [x19, #G_START]
    sub x9, x9, x10
    ucvtf d1, x9
    ADR x10, c_ns
    ldr d2, [x10]
    fmul d1, d1, d2
    fcvt s1, d1
    bl Lshow
    b Lplay_loop
Lplay_done:
    mov w0, #0
    bl _win_grab
    mov w0, #0
    LEAVE

; Lshow(s0, s1 as Lframe): the world, or only the screen
Lshow:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp s0, s1, [sp, #16]
    bl Lview
    ldp s0, s1, [sp, #16]
    ldp x29, x30, [sp], #32
    cbz w0, Ltitle
    b Lframe

; Lserver: what the server sent since the last frame
Lserver:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, play_at
    ldr w9, [x9]
    cmp w9, #2
    b.ne 1f
    add x0, x19, #G_PL
    mov w1, #200
    bl _rm_frame
    tbz w0, #31, 1f
    ADR x9, play_at                 ; it is over; the screen says why
    str wzr, [x9]
    bl Lplace_reset
1:  ldp x29, x30, [sp], #16
    ret

; Lsound(w0 1 = the world stands still): one tick of the sound
Lsound:
    ENTER
    mov w20, w0
    ADR x9, play_at
    ldr w21, [x9]
    mov w22, #0
    cbz w21, 9f                     ; the title screens
    mov w22, #TKF_LOADING
    ldr w9, [x19, #G_PLAYING]
    cbz w9, 9f
    mov w22, #TKF_WORLD
    cmp w21, #2
    b.eq 1f
    bfi w22, w20, #6, #1            ; TKF_PAUSED
    cbz w20, 3f
    bl _stat_paused
    b 9f
3:  bl _boss_flags                  ; this world's bosses
    b 2f
1:  bl _rm_boss_flags
2:  mov w21, w0
    bl _boss_sky
    tst w21, #2
    mov w9, #TKF_BOSS
    csel w9, w9, wzr, ne
    orr w22, w22, w9
9:  add x0, x19, #G_PL
    mov w1, w22
    bl _amb_tick
    LEAVE

; Lselect(w0 slot 0..8)
Lselect:
    str w0, [x19, #G_PL+PL_SLOT]
    mov w9, #NAME_TICKS
    str w9, [x19, #G_NAMETIMER]
    str wzr, [x19, #G_MINE]
    ret

; Sets bit b in w20 while the key bound to k is held and in w21 when it was pressed
.macro HOLD k, b
    add x0, x19, #G_IS
    mov w1, #\k
    bl _cl_bind
    cmp w0, #0
    orr w9, w20, #\b
    csel w20, w9, w20, ne
    cmp w1, #0
    orr w9, w21, #\b
    csel w21, w9, w21, ne
.endm
; Jumps to l when the key bound to k was not pressed
.macro UNLESS k, l
    add x0, x19, #G_IS
    mov w1, #\k
    bl _cl_bind
    cbz w1, \l
.endm

; Lbegin: the GUI of this frame, which its events need too
Lbegin:
    ldr w0, [x19, #G_W]
    ldr w1, [x19, #G_H]
    ldp s0, s1, [x19, #G_IS+IS_MX]
    fcvtzs w2, s0
    fcvtzs w3, s1
    b _cl_begin

; Lui_action(w0 UA_*, x1, x2, x3) -> x0: what the screens ask for
Lui_action:
    ENTER 0
    ADR x19, g
    cmp w0, #UA_CLICK
    b.ne 1f
    ADR x9, snd_ids
    ldr w0, [x9, #8]
    fmov s0, #0.25
    fmov s1, #1.0
    bl _se_play_ui
    b 9f
1:  cmp w0, #UA_BUBBLE
    b.ne 1f
    ADR x9, snd_ids
    ldr w0, [x9, #12]
    scvtf s0, w1
    scvtf s1, w2
    fmov s2, #10.0
    fdiv s0, s0, s2
    fdiv s1, s1, s2
    fmov s2, #0.5
    fadd s0, s0, s2
    fmov s2, #1.0
    fadd s1, s1, s2
    bl _se_play_ui
    b 9f
1:  cmp w0, #UA_QUIT
    b.ne 11f
    mov w9, #1
    ADR x10, quit_asked
    str w9, [x10]
    b 9f
11: cmp w0, #UA_LEAVE
    mov w9, #PD_LEAVE
    b.eq Lask
    cmp w0, #UA_PLAY
    b.eq Lask_play
    cmp w0, #UA_CREATE
    b.eq Lask_create
    cmp w0, #UA_JOIN
    b.eq Lask_join
    cmp w0, #UA_CONNECT
    b.eq Lask_connect
    ADR x9, play_at
    ldr w9, [x9]
    cmp w9, #2
    b.eq Lui_server
2:  cmp w0, #UA_SLOT
    b.ne 3f
    mov w0, w1
    mov w1, w2
    mov w2, w3
    bl _sv_click                    ; with all that follows from it
    bl _sv_hotbar
    mov x0, #1
    LEAVE
3:  cmp w0, #UA_CLOSED
    b.ne 4f
    bl _cl_closed
    bl _sv_hotbar
    b 9f
4:  cmp w0, #UA_TRADE
    b.ne 45f
    mov w1, w1
    ADR x0, _sv_menu
    bl _vil_select
    bl _sv_hotbar
    b 9f
45: cmp w0, #UA_RESPAWN
    b.ne 5f
    bl Lrespawn
    b 9f
5:
Lui_options:
    cmp w0, #UA_SAVE
    b.ne 6f
    bl _cl_save_options
    b 9f
6:  cmp w0, #UA_OPTION
    b.ne 7f
    mov w20, w1
    bl Lvolumes
    bl Lvideo_options
    CSTR x0, "renderDistance"
    bl _opt_find
    cmp w0, w20
    b.ne 9f
    bl Lradius_option
    b 9f
7:  cmp w0, #UA_CHAT
    b.ne 8f
    mov x0, x1
    bl Lchat
    b 9f
8:  cmp w0, #UA_PICK
    b.ne 81f
    bl _sv_hotbar
    b 9f
81: sub w9, w0, #UA_BUTTON          ; a station's button, name field or powers
    cmp w9, #UA_BEACON-UA_BUTTON
    b.hi 83f
    ADR x9, _sv_open
    ldr w9, [x9]
    cbz w9, 9f
    ADR x9, _sv_menu
    ldr w9, [x9, #MN_KIND]
    cmp w9, #MK_LECTERN
    b.ne 84f
    mov w0, w1
    bl _sv_lectern
    b 85f
84: mov x3, x2
    mov x2, x1
    mov w1, w0
    ADR x0, _sv_menu
    bl _work_action
85: mov w20, w0
    bl _sv_hotbar
    mov w0, w20
    LEAVE
83: cmp w0, #UA_PLACED              ; the recipe book filled the grid or the furnace
    b.ne 82f
    mov x20, x1
    cbz x20, 811f
    mov x0, x1
    mov x1, x2
    bl _be_input_changed
    mov x0, x20
    bl _lvl_be_changed
811: bl _sv_hotbar
    b 9f
82: cmp w0, #UA_RECIPE              ; 0: the book does it itself
    b.eq 9f
    bl _lists_action
9:  mov x0, #0
    LEAVE

; Things for the start of the next frame. w9 PD_*
Lask:
    ADR x10, pend
    str w9, [x10]
    b 9b
Lask_play:
    mov x0, x1
    bl _lists_world_path
    cbz x0, 9b                      ; the list says why
    ADR x20, world_path
    mov x1, x0
    mov x0, x20
    mov x2, #1024
    bl _strlcpy
    str x20, [x19, #G_WORLD]
    mov w9, #PD_OPEN
    b Lask
Lask_create:
    mov x21, x1
    mov x0, x1
    ADR x1, world_path
    str x1, [x19, #G_WORLD]
    mov x2, #1024
    bl _lists_create
    cbnz w0, Lask_failed
    ADR x20, new_world
    mov w9, #1
    str w9, [x20, #NW_ON]
    ldr w9, [x21, #CW_MODE]
    cmp w9, #2
    cset w10, eq                    ; GM_CREATIVE
    str w10, [x20, #NW_MODE]
    cmp w9, #1
    cset w10, eq
    str w10, [x20, #NW_HARD]
    ldr w11, [x20, #NW_HARD]        ; hardcore is hard and without cheats
    ldp w9, w10, [x21, #CW_DIFF]
    cmp w11, #0
    mov w12, #3
    csel w9, w9, w12, eq
    csel w10, w10, wzr, eq
    str w9, [x20, #NW_DIFF]
    str w10, [x20, #NW_CHEATS]
    ldr x0, [x21, #CW_NAME]
    add x1, x20, #NW_NAME
    mov x2, #256
    bl _lists_name                  ; trimmed, never empty
    ldr x0, [x21, #CW_SEED]
    str wzr, [x20, #NW_SEEDSET]
    cbz x0, 1f
    add x1, x20, #NW_SEED
    bl _lists_seed
    str w0, [x20, #NW_SEEDSET]
1:  mov w9, #PD_OPEN
    b Lask
Lask_failed:
    bl _ui_back                     ; the world list says why
    b 9b
Lask_join:
    mov x0, x1
    bl _lists_server_addr
    cbz x0, 9b
    mov x1, x0
Lask_connect:
    ADR x0, conn_addr
    mov x2, #512
    bl _strlcpy
    mov w9, #PD_CONNECT
    b Lask

; On a server
Lui_server:
    sub w9, w0, #UA_BUTTON          ; workstations and merchants
    cmp w9, #UA_TRADE-UA_BUTTON
    b.hi 10f
    bl _rm_station
    mov w20, w0
    bl _sv_hotbar
    mov w0, w20
    LEAVE
10: cmp w0, #UA_STATS
    b.ne 11f
    mov w0, #1                      ; ServerboundClientCommandPacket.REQUEST_STATS
    bl _play_client_command
    b 9b
11: cmp w0, #UA_SLOT
    b.ne 1f
    mov w0, w1
    mov w1, w2
    mov w2, w3
    bl _rm_click
    bl _sv_hotbar
    mov x0, #1
    LEAVE
1:  cmp w0, #UA_CLOSED
    b.ne 2f
    bl _rm_close
    bl _sv_hotbar
    b 9b
2:  cmp w0, #UA_RESPAWN
    b.ne 3f
    bl _rm_respawn
    b 9b
3:  cmp w0, #UA_CHAT
    b.ne 4f
    mov x0, x1
    bl _rm_chat
    b 9b
4:  cmp w0, #UA_PICK
    b.ne 5f
    mov w0, w1
    mov x1, x2
    bl _rm_picked
    bl _sv_hotbar
    b 9b
5:  cmp w0, #UA_RECIPE
    b.ne 6f
    mov w0, w1
    mov w1, w2
    bl _bw_place
    mov x0, #1
    LEAVE
6:  cmp w0, #UA_BOOK
    b.ne 7f
    mov w0, w1
    mov w1, w2
    mov w2, w3
    bl _bw_changed
    b 9b
7:  cmp w0, #UA_CANCEL
    b.ne Lui_options                ; the same everywhere
    bl _rm_cancel
    ADR x9, _rm_active
    ldr w9, [x9]
    cbnz w9, 9b
    ADR x9, play_at
    str wzr, [x9]
    bl Lplace_reset
    b 9b

; Lradius_option: the view distance from the options, as far as the world store goes
Lradius_option:
    ENTER 0
    CSTR x0, "renderDistance"
    bl _cl_opt_i
    mov w9, #2
    cmp w0, w9
    csel w0, w0, w9, gt
    mov w9, #24
    cmp w0, w9
    csel w0, w0, w9, lt
    ldr w9, [x19, #G_RADIUS]
    cmp w9, w0
    b.eq 9f
    str w0, [x19, #G_RADIUS]
    ADR x9, play_at
    ldr w9, [x9]
    cbz w9, 9f
    cmp w9, #2
    b.eq 1f
    bl _stream_radius
    b 9f
1:  bl _rm_radius
9:  LEAVE

; Lchat(cstr): what the player typed. In the window it is kept for the start of the next tick: there a search for a map or a
; place may draw frames. Horizon's line goes to the server's tick too. A script says it at once, but for `waits`
.set SAID_MAX, 8
.set SAID_SIZE, 1032            ; SENT_SIZE of screens.s
.zerofill __DATA,__bss,said,SAID_MAX*SAID_SIZE,3
.zerofill __DATA,__bss,said_n,4,2
.zerofill __DATA,__bss,said_keep,4,2            ; 1 while the window is played in
Lchat:
    ADR x9, said_keep
    ldr w10, [x9]
.ifdef HARNESS
    ADR x9, wait_script
    ldr w9, [x9]
    orr w10, w10, w9
.endif
    cbz w10, Lsay
    ADR x9, said_n
    ldr w10, [x9]
    cmp w10, #SAID_MAX
    b.hs Lsay_all                   ; so many in one tick: now, in their order
    add w11, w10, #1
    str w11, [x9]
    mov x1, x0
    ADR x0, said
    mov w11, #SAID_SIZE
    umaddl x0, w10, w11, x0
    mov x2, #SAID_SIZE
    b _strlcpy
Lsay_all:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl Lsaid
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    b Lsay

; Lsaid(): the lines kept
Lsaid:
    ENTER
    ADR x20, said_n
    ldr w21, [x20]
    cbz w21, 9f
    ADR x22, said
1:  mov x0, x22
    bl Lsay
    add x22, x22, #SAID_SIZE
    subs w21, w21, #1
    b.ne 1b
    str wzr, [x20]
9:  LEAVE

Lsay:
    ENTER 0
    mov x20, x0
    ldrb w9, [x20]
    cbz w9, 1f
    cmp w9, #'/'
    b.eq 1f
    bl _srv_chat                    ; to the guests
1:  mov x0, x20
    bl _whx_command                 ; /wormhole, only with that mod
    cbnz w0, 2f
    mov x0, x20
    bl _gc_line
2:  bl _sv_hotbar                   ; it may have changed what the player holds
    LEAVE

; Llook(f32 *yaw and pitch, s0 x, s1 y): turns by a motion of the mouse
Llook:
    ENTER
    mov x20, x0
    fcvt d0, s0
    fcvt d1, s1
    fmov d8, d0
    fmov d9, d1
    CSTR x0, "mouseSensitivity"
    bl _cl_opt_d
    FD d2, 0x3fe3333333333333   ; 0.6
    FD d3, 0x3fc999999999999a   ; 0.2
    fmadd d0, d0, d2, d3
    fmul d1, d0, d0
    fmul d0, d1, d0
    fmov d10, d0
    bl _ov_scoped                   ; the look is 8 times slower through a spyglass: mouse.rs turnPlayer
    fmov d1, #8.0
    fmul d1, d10, d1
    cmp w0, #0
    fcsel d0, d10, d1, ne
    ADR x9, c_deg
    ldr d2, [x9]
    fmul d2, d2, d0
    fmul d0, d8, d2
    fmul d1, d9, d2
    ldp s3, s4, [x20]
    fcvt d3, s3
    fcvt d4, s4
    fadd d3, d3, d0
    fadd d4, d4, d1
    ; yaw stays within one turn so that it never loses precision
    FD d5, 0x4076800000000000   ; 360
    fdiv d6, d3, d5
    frintn d6, d6
    fmsub d3, d6, d5, d3
    FD d5, 0x4056800000000000   ; 90
    fminnm d4, d4, d5
    fneg d5, d5
    fmaxnm d4, d4, d5
    fcvt s3, d3
    fcvt s4, d4
    stp s3, s4, [x20]
    LEAVE

; Linput -> 1 while the world runs. Turns the snapshot into looking, moving, slots and screens.
Linput:
    ENTER 0
    ; A button that went down in a screen does nothing in the world until it is released
    bl _ui_top
    cmp w0, #0
    cset w1, ne
    add x0, x19, #G_IS
    bl _gm_keys                     ; F3 and what goes with it
    mov w24, w0
    mov w23, w1                     ; a screen or the mode switcher is open
    ldr w9, [x19, #G_IS+IS_BUTTONS]
    ldr w10, [x19, #G_BLOCKED]
    cmp w23, #0
    csel w11, w9, wzr, ne
    orr w10, w10, w11
    and w10, w10, w9
    str w10, [x19, #G_BLOCKED]
    bic w9, w9, w10
    str w9, [x19, #G_IS+IS_BUTTONS]
    cbz w24, 1f
    ldr w9, [x19, #G_DEBUG]
    eor w9, w9, #1
    str w9, [x19, #G_DEBUG]
1:  cbnz w23, 8f
    ; Losing the window's focus pauses
    ldr w9, [x19, #G_IS+IS_FOCUS]
    ldr w10, [x19, #G_FOCUSED]
    str w9, [x19, #G_FOCUSED]
    cbnz w9, 2f
    cbnz w10, 3f
2:  ADR x9, _bg_sleeping            ; in bed: Escape or sneaking gets up, the chat and F1 work, nothing else
    ldr w9, [x9]
    cbz w9, 25f
    KEY IS_PRESSED, K_ESC
    cbz w0, 21f
    mov w0, #0
    bl _bg_wake
21: UNLESS BI_CHAT, 22f
    CSTR x0, ""
    bl _ui_chat_open
22: UNLESS BI_COMMAND, 23f
    CSTR x0, "/"
    bl _ui_chat_open
23: UNLESS BI_HIDEGUI, 24f
    ADR x9, _ui
    ldr w10, [x9, #UI_FLAGS]
    eor w10, w10, #UF_NOHUD
    str w10, [x9, #UI_FLAGS]
24: mov w20, #0
    mov w21, #0
    HOLD BI_SNEAK, IN_SNEAK         ; _bg_sleep_tick looks for it
    str w20, [x19, #G_PL+PL_INPUT]
    str wzr, [x19, #G_SPRINT]
    str wzr, [x19, #G_STICKY]
    str wzr, [x19, #G_BUTTONS]
    str wzr, [x19, #G_CLICKS]
    mov w24, #1
    b Linput_end
25: KEY IS_PRESSED, K_ESC
    cbz w0, 4f
3:  mov w0, #SC_PAUSE
    bl _ui_show
    ADR x9, play_at
    ldr w9, [x9]
    cmp w9, #1
    b.ne 8f
    bl Lautosave
    b 8f
4:  ADR x9, _sv_dead
    ldr w9, [x9]
    cbnz w9, 8f
    bl _gm_spectator
    mov w25, w0                     ; no inventory, no hands: the number keys and the wheel are the menu's
    cbnz w25, 5f
    UNLESS BI_INVENTORY, 5f
    bl Lserved
    b.eq 1001f
    bl _veh_open_own                ; on a chest boat: its chest
    cbnz w0, 1002f
    bl _sv_open_inventory
    b 1002f
1001:
    bl _mmenu_ridden                ; on an animal or a chest boat: the server opens theirs
    cbnz w0, 1002f
    bl _rm_open_inventory
1002:
5:  UNLESS BI_CHAT, 51f
    CSTR x0, ""
    bl _ui_chat_open
51: UNLESS BI_COMMAND, 52f
    CSTR x0, "/"
    bl _ui_chat_open
52: UNLESS BI_HIDEGUI, 53f
    ADR x9, _ui
    ldr w10, [x9, #UI_FLAGS]
    eor w10, w10, #UF_NOHUD
    str w10, [x9, #UI_FLAGS]
53: UNLESS BI_VIEW, 57f
    bl _view_cycle
57: UNLESS BI_ADVANCEMENTS, 58f
    bl _ui_advancements
58: cbnz w25, 55f
    UNLESS BI_DROP, 54f
    KEY IS_KEYS, K_CTRL             ; with Control or Command the whole stack
    mov w20, w0
    KEY IS_KEYS, K_CMD
    orr w0, w0, w20
    bl Lserved
    b.eq 1001f
    bl _sv_throw
    b 1002f
1001:
    bl _rm_drop
1002:
54: UNLESS BI_SWAP, 55f
    bl Lserved
    b.eq 1001f
    bl _sv_swap
    b 1002f
1001:
    bl _rm_swap
1002:
55: mov w22, #0
6:  add x0, x19, #G_IS
    add w1, w22, #BI_HOTBAR
    bl _cl_bind
    cbz w1, 7f
    mov w0, w22
    cbz w25, 61f
    bl _gm_hotbar
    b 7f
61: bl Lselect
7:  add w22, w22, #1
    cmp w22, #9
    b.lt 6b
    cbz w25, 62f
    add x0, x19, #G_IS
    bl _gm_menu_key
62:
    ldr s0, [x19, #G_IS+IS_SCROLL]
    ldr s1, [x19, #G_SCROLL]
    fadd s0, s0, s1
    fcvtzs w9, s0                   ; whole lines; the rest waits
    scvtf s1, w9
    fsub s0, s0, s1
    str s0, [x19, #G_SCROLL]
    cbz w9, 71f
    cbz w25, 70f
    mov w0, w9
    bl _gm_scroll
    b 71f
70:
    ldr w10, [x19, #G_PL+PL_SLOT]
    sub w10, w10, w9
    mov w11, #9
    sdiv w12, w10, w11
    msub w10, w12, w11, w10
    add w12, w10, #9
    cmp w10, #0
    csel w0, w12, w10, lt
    bl Lselect
71: bl _sv_hotbar
8:  ; The mouse belongs to the world only without a screen
    bl _ui_top
    ADR x9, _gm_switching
    ldr w9, [x9]
    orr w0, w0, w9
    ldr w9, [x19, #G_IS+IS_FOCUS]
    cmp w0, #0
    ccmp w9, #0, #4, eq
    cset w0, ne
    str w0, [x19, #G_GRABBED]
    bl _win_grab
    ldr w9, [x19, #G_GRABBED]
    cbnz w9, 10f
    str wzr, [x19, #G_PL+PL_INPUT]  ; the world may go on, without input
    str wzr, [x19, #G_SPRINT]
    str wzr, [x19, #G_STICKY]
    str wzr, [x19, #G_BUTTONS]
    str wzr, [x19, #G_CLICKS]
    bl _ui_paused
    eor w24, w0, #1
    ADR x9, _srv_active             ; for guests the world goes on
    ldr w9, [x9]
    orr w24, w24, w9
    b Linput_end

10: ; Looking around
    add x17, x19, #G_IS+IS_MDX
    ldp s0, s1, [x17]
    add x0, x19, #G_PL+PL_YAW
    bl Llook
    mov w20, #0
    mov w21, #0
    HOLD BI_ATTACK, 1
    HOLD BI_USE, 2
    HOLD BI_PICK, 4
    str w20, [x19, #G_BUTTONS]
    ldr w10, [x19, #G_CLICKS]
    orr w9, w21, w10
    str w9, [x19, #G_CLICKS]

    ; Moving
    mov w20, #0
    mov w21, #0
    HOLD BI_FWD, IN_FWD
    HOLD BI_BACK, IN_BACK
    HOLD BI_LEFT, IN_LEFT
    HOLD BI_RIGHT, IN_RIGHT
    HOLD BI_JUMP, IN_JUMP
    HOLD BI_SNEAK, IN_SNEAK
    HOLD BI_SPRINT, IN_SPRINT
    ldr w22, [x19, #G_TICKS]
    ; Double tap forward: sprint until forward is released
    tbz w21, #0, 11f
    ldr w9, [x19, #G_LASTFWD]
    str w22, [x19, #G_LASTFWD]
    cbz w9, 11f
    sub w9, w22, w9
    cmp w9, #7
    b.hi 11f
    mov w9, #IN_SPRINT
    str w9, [x19, #G_SPRINT]
11: tbnz w20, #0, 12f
    str wzr, [x19, #G_SPRINT]
12: ; Double tap jump: fly in creative
    tbz w21, #4, 13f
    ldr w9, [x19, #G_LASTJUMP]
    str w22, [x19, #G_LASTJUMP]
    cbz w9, 13f
    sub w9, w22, w9
    cmp w9, #7
    b.hi 13f
    str wzr, [x19, #G_LASTJUMP]
    ldr w9, [x19, #G_PL+PL_MODE]
    cmp w9, #GM_CREATIVE
    b.ne 13f
    ldr w9, [x19, #G_PL+PL_FLAGS]
    tst w9, #PF_SWIM                ; player_init.rs creative_flight_toggle
    b.ne 13f
    eor w9, w9, #PF_FLY
    str w9, [x19, #G_PL+PL_FLAGS]
13: ; A key tapped between two ticks still counts for one
    ldr w9, [x19, #G_STICKY]
    orr w9, w9, w21
    str w9, [x19, #G_STICKY]
    orr w20, w20, w9
    ldr w9, [x19, #G_SPRINT]
    orr w20, w20, w9
    str w20, [x19, #G_PL+PL_INPUT]

    mov w24, #1
Linput_end:
    mov w0, w24
    LEAVE

; Lserved: eq when the player is on a server. Keeps w0
Lserved:
    ADR x9, play_at
    ldr w9, [x9]
    cmp w9, #2
    ret

; Lmode: the player comes with G_PL's mode: from the save, or into a new life
Lmode:
    ldr w0, [x19, #G_PL+PL_MODE]
    ADR x9, _gm_prev
    ldr w1, [x9]
    b _gm_load

; ---- scripts, for tests without a window ----
;
; One command per line, # starts a comment. Every tick also draws one frame, so a run is repeatable.
;   ready            ticks stop until everything in view is loaded and meshed (fails after 120 s),
;                    then prints how many ms that took
;   wait N           N ticks with the current input
;   run NAME N K     the same with K frames a tick, as a player sees them: what each of them took. NAME other than -: a picture of each, NAME
;                    and its number; and of the plane of a wormhole just before (b) and just after (a) he goes through. Test builds
;   levelrng N       reset the level's random stream for repeatable rolls (test build only)
;   lightjobs        total chunk lighting jobs submitted since launch (test build only)
;   sight N          blocks around a mob that must be out of the picture before it is not drawn: 4 as in the game, 100000
;                    draws them all (test build only)
;   input MASK       IN_* bits to hold
;   buttons MASK     mouse buttons to hold (1 left, 2 right)
;   tap CODE MODS    a key goes down, on the way a key in the window takes: the open screen first, then the world
;   mdown/mup B MODS a mouse button goes down or up where the mouse is, in a screen
;   clock            prints the world's time, the time of day and the day
;   hold CODE 0/1    a key of the world, by its virtual key code (48 Tab), up or down
;   scroll N, mbutton N    the wheel or a mouse button in the world, as a frame of the game reads it
;   gm               prints the game mode and what goes with it
;   look YAW PITCH   tp X Y Z   time N   slot N   mode N   fly N   debug N
;   mouse X Y, press BUTTON MODS, key CODE MODS, type TEXT    input for the open screen, X and Y in pixels
;   screen           prints which one is open (SC_*)
;   break            breaks the block in front at once        place ID    places against it
;                    (IDs are OB_* numbers here and in block and hit; other states print as 255)
;   setstate X Y Z S sets a block state with updates          state X Y Z prints the state there
;   shot FILE        saves the frame as BMP                   save
;   packs ID,ID      chooses resource packs, waits until they are in the picture, prints how long it stood still
;   pos, block X Y Z, hit, hash, stats, health               print a line. hash is of OB_* ids and light.
;   give ITEM N, inv, menu, vit                              items and menus: give and three printers
;   use, drop N                                              right button once; Q, N = 1 the whole stack
;   openinv, close, click SLOT BUTTON MODE                   the menu, past its screen
;   hurt N, respawn
;   parts            prints how many particles are alive
;   flight X Y Z X2 Y2 Z2 SECONDS PITCH                      flies a line in real time, as fast as frames
;                    can be drawn, and prints the frame times. For benchmarks.
.macro CMD text, l
    add x0, x19, #G_WORD
    CSTR x1, "\text"
    bl _strcmp
    cbz w0, \l
.endm
; w = argument n as integer
.macro IARG w, n
    ldr d0, [x19, #G_ARGS+\n*8]
    fcvtzs \w, d0
.endm

Lscript:
    ENTER 80
    ldr x0, [x19, #G_SCRIPT]
    CSTR x1, "r"
    bl _fopen
    mov x20, x0
    cbnz x0, 1f
    CSTR x0, "the script cannot be opened"
    b Lfail
1:  mov w21, #0                     ; buttons held
Lscript_next:
    mov x0, #0                      ; a test may be waiting for the answer
    bl _fflush
    add x0, x19, #G_LINEBUF
    add x1, x19, #G_LINECAP
    mov x2, x20
    bl _getline                     ; a command with components can span many hundreds of bytes
    tbnz x0, #63, Lscript_done
    add x9, x19, #G_ARGS
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    strb wzr, [x19, #G_WORD]
    strb wzr, [x19, #G_TEXTARG]
    add x10, x19, #G_WORD
    add x11, x19, #G_TEXTARG
    stp x10, x11, [sp]
    ldr x0, [x19, #G_LINEBUF]
    CSTR x1, "%63s %255s"
    bl _sscanf
    cmp w0, #1
    b.lt Lscript_next
    ldrb w9, [x19, #G_WORD]
    cmp w9, #'#'
    b.eq Lscript_next
    add x9, x19, #G_ARGS
    add x10, x9, #8
    stp x9, x10, [sp]
    add x10, x9, #16
    add x11, x9, #24
    stp x10, x11, [sp, #16]
    ldr x0, [x19, #G_LINEBUF]
    CSTR x1, "%*s %lf %lf %lf %lf"
    bl _sscanf
    CMD "ready", Ls_ready
    CMD "wait", Ls_wait
    CMD "input", Ls_input
    CMD "buttons", Ls_buttons
    CMD "look", Ls_look
    CMD "tp", Ls_tp
    CMD "time", Ls_time
    CMD "slot", Ls_slot
    CMD "mode", Ls_mode
    CMD "scroll", Ls_scroll
    CMD "mbutton", Ls_mbutton
    CMD "gm", Ls_gm
    CMD "fly", Ls_fly
    CMD "debug", Ls_debug
    CMD "view", Ls_view
    CMD "mouse", Ls_mouse
    CMD "press", Ls_press
    CMD "key", Ls_key
    CMD "hold", Ls_hold
    CMD "tap", Ls_tap
    CMD "mdown", Ls_mdown
    CMD "mup", Ls_mup
    CMD "clock", Ls_clock
    CMD "type", Ls_type
    CMD "pause", Ls_pause
    CMD "screen", Ls_screen
    CMD "break", Ls_break
    CMD "place", Ls_place
    CMD "shot", Ls_shot
    CMD "packs", Ls_packs
    CMD "save", Ls_save
    CMD "pos", Ls_pos
    CMD "cam", Ls_cam
    CMD "block", Ls_block
    CMD "state", Ls_state
    CMD "setstate", Ls_setstate
    CMD "hit", Ls_hit
    CMD "hash", Ls_hash
    CMD "stats", Ls_stats
    CMD "health", Ls_health
    CMD "parts", Ls_parts
    CMD "flight", Ls_flight
    CMD "give", Ls_give
    CMD "summon", Ls_summon
    CMD "ents", Ls_ents
    CMD "attack", Ls_attack
    CMD "aim", Ls_aim
    CMD "spawning", Ls_spawning
    CMD "difficulty", Ls_difficulty
    CMD "inv", Ls_inv
    CMD "menu", Ls_menu
    CMD "vit", Ls_vit
    CMD "use", Ls_use
    CMD "drop", Ls_drop
    CMD "openinv", Ls_openinv
    CMD "close", Ls_close
    CMD "click", Ls_click
    CMD "hurt", Ls_hurt
    CMD "respawn", Ls_respawn
    CMD "sounds", Ls_sounds
    CMD "music", Ls_music
    CMD "connect", Ls_connect
    CMD "leave", Ls_leave
    CMD "chat", Ls_chat
.ifdef HARNESS                      ; a normal build opens the world only when its owner says so on the screen
    CMD "share", Ls_share
    CMD "unshare", Ls_unshare
    CMD "levelrng", Ls_levelrng
    CMD "lightjobs", Ls_lightjobs
    CMD "sight", Ls_sight
    CMD "waits", Ls_waits
    CMD "waitmap", Ls_waitmap
    CMD "run", Ls_run
.endif
    add x0, x19, #G_WORD
    bl Lerr
    CSTR x0, " is not a script command\n"
    bl Lerr
    mov w22, #2
    b Lscript_end
Lscript_done:
    mov x0, x20
    bl _ferror
    cmp w0, #0
    cset w22, ne
Lscript_end:
    ldr x0, [x19, #G_LINEBUF]
    bl _free
    str xzr, [x19, #G_LINEBUF]
    str xzr, [x19, #G_LINECAP]
    mov x0, x20
    bl _fclose
    mov w0, w22
    LEAVE

; one frame at the end of a tick, with a clock that counts ticks
Ls_frame:
    ldr w9, [x19, #G_TICKS]
    ucvtf s1, w9
    fmov s2, #20.0
    fdiv s1, s1, s2
    fmov s0, #1.0
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str s1, [sp, #16]
    bl Lsaved                       ; as Lplay_loop does before every frame: a save under way goes on
    bl Lbegin
    ldr s1, [sp, #16]
    fmov s0, #1.0
    ldp x29, x30, [sp], #32
    b Lshow

Ls_give:                            ; the count is the second number of the line, after a word
    ldr x0, [x19, #G_LINEBUF]
    CSTR x1, "%*s %*s %lf"
    add x9, x19, #G_ARGS
    str x9, [sp]
    bl _sscanf
    add x0, x19, #G_TEXTARG
    bl _item_find
    tbnz w0, #31, Lscript_next
    IARG w1, 0
    bl _sv_give
    bl _sv_hotbar
    b Lscript_next
Ls_summon:                          ; NAME DISTANCE: in front of the player, at the player's height
    ldr x0, [x19, #G_LINEBUF]
    CSTR x1, "%*s %*s %lf"
    add x9, x19, #G_ARGS
    str x9, [sp]
    bl _sscanf
    add x0, x19, #G_TEXTARG
    bl _ent_find
    mov w23, w0
    tbnz w0, #31, Lscript_next
    ldr s0, [x19, #G_PL+PL_YAW]
    fcvt d0, s0
    FD d1, 0x3f91df46a2529d39       ; degrees to radians
    fmul d0, d0, d1
    fmov d8, d0
    bl _sin
    fmov d9, d0
    fmov d0, d8
    bl _cos
    ldr d3, [x19, #G_ARGS]
    ldr d4, [x19, #G_PL+PL_POS]
    ldr d1, [x19, #G_PL+PL_POS+8]
    ldr d5, [x19, #G_PL+PL_POS+16]
    fmsub d6, d9, d3, d4
    fmadd d2, d0, d3, d5
    fmov d8, d6                     ; on the ground there
    fmov d9, d2
    ADR x0, _lvl_main
    fcvtms w1, d8
    fcvtms w2, d9
    bl _lvl_height
    scvtf d1, w0
    fmov d0, d8
    fmov d2, d9
    ADR x0, _lvl_main
    mov w1, w23
    bl _ent_spawn
    cbz x0, Lscript_next
    mov x24, x0
    ldr w9, [x24, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x24, #EN_FLAGS]
    ADR x1, _lvl_main
    mov w2, #8                      ; by a command
    mov x3, #0
    bl _spawn_finalize_any
    ldr w0, [x24, #EN_ID]
    b Ls_number
Ls_ents:                            ; how many, then one line each
    ADR x0, _lvl_main
    ADR x1, Lprint_ent
    mov x2, #0
    bl _ent_each
    ADR x9, _lvl_main
    ldr x9, [x9, #LVL_ENTS]
    mov w0, #0
    cbz x9, Ls_number
    ldr w0, [x9, #16]               ; LE_COUNT
    b Ls_number
Ls_parts:
    bl _pt_count
    b Ls_number
Ls_attack:                          ; one click of the left button
    bl Lpick_now
    mov w9, #1
    str w9, [x19, #G_CLICKS]
    b Lscript_next
Ls_aim:                             ; NAME: looks at the middle of the nearest one -> its id or -1
    add x0, x19, #G_TEXTARG
    bl _ent_find
    str x0, [sp]                    ; type; best squared distance; best EN
    MOV64 x9, 0x7fefffffffffffff
    stp x9, xzr, [sp, #8]
    ADR x0, _lvl_main
    ADR x1, Laim_one
    mov x2, sp
    bl _ent_each
    ldr x23, [sp, #16]
    mov w0, #-1
    cbz x23, Ls_number
    bl Leye
    ldp d3, d4, [x23, #EN_POS]
    ldr d5, [x23, #EN_POS+16]
    ldr s6, [x23, #EN_HEIGHT]
    fcvt d6, s6
    fmov d7, #0.5
    fmadd d4, d6, d7, d4
    fsub d8, d3, d0
    fsub d9, d4, d1
    fsub d10, d5, d2
    fneg d0, d8
    fmov d1, d10
    bl _atan2
    FD d11, 0x404ca5dc1a63c1f8       ; radians to degrees
    fmul d0, d0, d11
    fcvt s0, d0
    str s0, [x19, #G_PL+PL_YAW]
    fmul d1, d8, d8
    fmadd d1, d10, d10, d1
    fsqrt d1, d1
    fneg d0, d9
    bl _atan2
    fmul d0, d0, d11
    fcvt s0, d0
    str s0, [x19, #G_PL+PL_PITCH]
    ldr w0, [x23, #EN_ID]
    b Ls_number
Ls_spawning:
    IARG w9, 0
    ADR x10, _al_spawning
    str w9, [x10]
    b Lscript_next
Ls_difficulty:
    IARG w9, 0
    ADR x10, _lvl_main
    str w9, [x10, #LVL_DIFFICULTY]
    b Lscript_next
Ls_inv:
    CSTR x0, "inv"
    ADR x1, _sv_inv
    mov w2, #IV_N
    bl Lstacks
    b Lscript_next
Ls_menu:
    ADR x23, _sv_open
    ldr w9, [x23]
    ADR x23, _sv_menu
    ldr w10, [x23, #MN_KIND]
    ldr w11, [x23, #MN_CARRIED+SK_ITEM]
    ldr w12, [x23, #MN_CARRIED+SK_COUNT]
    stp x9, x10, [sp]
    stp x11, x12, [sp, #16]
    add x13, x23, #MN_DATA
    ldpsw x14, x15, [x13]
    stp x14, x15, [sp, #32]
    ldpsw x14, x15, [x13, #8]
    stp x14, x15, [sp, #48]
    CSTR x0, "menu open %d kind %d carried %d x%d data %d %d %d %d :"
    bl _printf
    mov w24, #0
1:  ADR x9, _sv_open
    ldr w9, [x9]
    cbz w9, 3f
    ldr w9, [x23, #MN_NSLOTS]
    cmp w24, w9
    b.hs 3f
    add x9, x23, w24, uxtw #4
    ldr x0, [x9, #MN_SLOTS+MS_STACK]
    mov w1, w24
    bl Lstack
    add w24, w24, #1
    b 1b
3:  mov w0, #10
    bl _putchar
    b Lscript_next
Ls_vit:
    ADR x9, _sv_vit
    ldp s0, s1, [x9, #VT_HEALTH]
    ldr s2, [x9, #VT_SAT]
    ldr s3, [x9, #VT_XPPROG]
    fcvt d0, s0
    fcvt d2, s2
    fcvt d3, s3
    ldr w10, [x9, #VT_FOOD]
    ldr w11, [x9, #VT_XPLEVEL]
    ADR x12, _sv_dead
    ldr w12, [x12]
    str d0, [sp]
    str x10, [sp, #8]
    str d2, [sp, #16]
    str x11, [sp, #24]
    str d3, [sp, #32]
    str x12, [sp, #40]
    CSTR x0, "vit health %.2f food %d sat %.2f level %d xp %.3f dead %d\n"
    bl _printf
    b Lscript_next
Ls_use:
    bl Lpick_now
    bl Luse
    bl _sv_hotbar
    b Lscript_next
Ls_drop:
    IARG w0, 0
    bl _sv_throw
    bl _sv_hotbar
    b Lscript_next
Ls_openinv:
    bl _sv_open_inventory
    b Lscript_next
Ls_close:
    bl _sv_close
    b Lscript_next
Ls_click:
    IARG w0, 0
    IARG w1, 1
    IARG w2, 2
    bl _sv_click
    b Lscript_next
Ls_hurt:
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:generic"
    bl _reg_find
    ldr d0, [x19, #G_ARGS]
    fcvt s0, d0
    bl _sv_hurt
    b Lscript_next
Ls_respawn:
    ADR x9, _sv_dead
    ldr w9, [x9]
    cbz w9, Lscript_next
    mov w0, #UA_RESPAWN
    bl Lui_action
    mov w0, #0                      ; as the button does
    bl _ui_only
    b Lscript_next

; Lstack(const SK*, w1 slot): " slot:name*count", with "/damage" when it has some
Lstack:
    ENTER 32
    mov x20, x0
    mov w21, w1
    bl _item_empty
    cbnz w0, 9f
    ldr w0, [x20, #SK_ITEM]
    bl _item_rec
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    add x0, x0, #10                 ; minecraft:
    ldp w9, w10, [x20, #SK_COUNT]
    stp x21, x0, [sp]
    stp x9, x10, [sp, #16]
    CSTR x0, " %d:%s*%d/%d"
    bl _printf
9:  LEAVE
; Lstacks(cstr word, const SK*, w2 n): a line of them
Lstacks:
    ENTER 16
    mov x20, x1
    mov w22, w2
    str x0, [sp]
    CSTR x0, "%s"
    bl _printf
    mov w21, #0
1:  mov x0, x20
    mov w1, w21
    bl Lstack
    add x20, x20, #SK_SIZE
    add w21, w21, #1
    cmp w21, w22
    b.lo 1b
    mov w0, #10
    bl _putchar
    LEAVE

Ls_ready:
    bl _rt_time_ns
    mov x23, x0
1:  bl Lpending                     ; a click just before may have opened a world
    bl Ls_frame
    bl _stream_ready
    ldr w9, [x19, #G_PLAYING]
    and w0, w0, w9
    cbz w0, 4f
    bl _rt_time_ns
    sub x0, x0, x23
    ucvtf d0, x0
    MOV32 w9, 1000000
    ucvtf d1, w9
    fdiv d0, d0, d1
    str d0, [sp]
    CSTR x0, "ready %.1f\n"
    bl _printf
    mov x0, #0
    bl _fflush
    b Lscript_next
4:  mov w0, #1000
    bl _usleep
    bl _rt_time_ns
    sub x9, x0, x23
    MOV64 x10, 120000000000
    cmp x9, x10
    b.lo 1b
    CSTR x0, "the world was not ready after 120 s\n"
    bl Lerr
    mov w22, #3
    b Lscript_end
Ls_wait:
    IARG w23, 0
2:  cmp w23, #0
    b.le Lscript_next
    ldr w9, [x19, #G_HELD]
    str w9, [x19, #G_PL+PL_INPUT]
    ADR x9, _cl_clock               ; the screens' time follows the ticks
    ldr x10, [x9]
    MOV32 x11, 50000000
    add x10, x10, x11
    str x10, [x9]
    mov w0, w21
    bl Lstep
    bl Ls_frame
    sub w23, w23, #1
    b 2b
.ifdef HARNESS
.set RN_NAME, 64                        ; char[256] after what printf takes
.set RN_TICKS, 320
.set RN_FRAMES, 324
.set RN_SIZE, 336
; Lrun_show(s0 partial, w0 a letter or 0, w1 0 no picture): one frame and its picture -> d0 its milliseconds. x26 the frame's number, x28 RN*
Lrun_show:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp w0, w1, [sp, #16]
    str s0, [sp, #24]
    bl _rt_time_ns
    str x0, [sp, #32]
    bl Lsaved                       ; Lplay_loop, too
    bl Lbegin
    ldr s0, [sp, #24]
    ldr w9, [x19, #G_TICKS]
    ucvtf s1, w9
    fadd s1, s1, s0
    fmov s2, #20.0
    fdiv s1, s1, s2
    bl Lshow
    bl _rt_time_ns
    ldr x9, [sp, #32]
    sub x0, x0, x9
    ucvtf d0, x0
    MOV32 w9, 1000000
    ucvtf d1, w9
    fdiv d0, d0, d1
    str d0, [sp, #40]
    ldp w9, w10, [sp, #16]
    cbz w10, 1f
    sub sp, sp, #32
    add x10, x19, #G_TEXTARG
    str x10, [sp]
    str x26, [sp, #8]
    str x9, [sp, #16]
    add x0, x28, #RN_NAME
    mov x1, #256
    CSTR x2, "%s%04d%c.bmp"
    cbnz w9, 2f
    CSTR x2, "%s%04d.bmp"
2:  bl _snprintf
    add sp, sp, #32
    add x0, x28, #RN_NAME
    bl _gfx_capture
1:  ldr d0, [sp, #40]
    ldp x29, x30, [sp], #64
    ret
Ls_run:
    sub sp, sp, #RN_SIZE
    mov x28, sp
    add x9, sp, #RN_TICKS
    add x10, sp, #RN_FRAMES
    stp xzr, xzr, [x9]
    stp x9, x10, [sp]
    ldr x0, [x19, #G_LINEBUF]
    CSTR x1, "%*s %*s %d %d"
    bl _sscanf
    ldrb w9, [x19, #G_TEXTARG]
    cmp w9, #'-'
    cset w27, ne                        ; pictures
    mov w26, #0
1:  ldr w9, [sp, #RN_TICKS]
    subs w9, w9, #1
    str w9, [sp, #RN_TICKS]
    b.lt 9f
    ldr w9, [x19, #G_HELD]
    str w9, [x19, #G_PL+PL_INPUT]
    ADR x9, _cl_clock
    ldr x10, [x9]
    MOV32 x11, 50000000
    add x10, x10, x11
    str x10, [x9]
    bl _rt_time_ns
    mov x24, x0
    mov w0, w21
    bl Lstep
    bl _rt_time_ns
    sub x0, x0, x24
    ucvtf d9, x0
    MOV32 w9, 1000000
    ucvtf d1, w9
    fdiv d9, d9, d1                     ; the tick
    mov w23, #1
2:  ucvtf s8, w23
    ldr w9, [sp, #RN_FRAMES]
    ucvtf s1, w9
    fdiv s8, s8, s1
    cbz w27, 3f
    ADR x9, _whx_part
    ldr s10, [x9]
    fcmp s10, #0.0
    b.eq 3f
    fcmp s10, s8
    b.gt 3f
    str wzr, [x9]
    MOV32 w10, 0x38d1b717               ; 0.0001: just before and just beyond
    fmov s1, w10
    fsub s0, s10, s1
    fadd s10, s10, s1
    mov w0, #'b'
    mov w1, #1
    bl Lrun_show
    fmov s0, s10
    mov w0, #'a'
    mov w1, #1
    bl Lrun_show
3:  fmov s0, s8
    mov w0, #0
    mov w1, w27
    bl Lrun_show
    ADR x9, _dim_player
    ldr w9, [x9]
    str x26, [sp]
    str x9, [sp, #8]
    stp d9, d0, [sp, #16]
    add x9, x19, #G_FP
    ldr d0, [x9, #FP_CAMX]
    ldr d1, [x9, #FP_CAMY]
    ldr d2, [x9, #FP_CAMZ]
    stp d0, d1, [sp, #32]
    str d2, [sp, #48]
    bl Lsay_drawn
    bl Lsay_within
    CSTR x0, "frame %d dim %d tick %.3f ms %.3f at %.6f %.6f %.6f\n"
    bl _printf
    movi d9, #0
    add w26, w26, #1
    add w23, w23, #1
    ldr w9, [sp, #RN_FRAMES]
    cmp w23, w9
    b.ls 2b
    b 1b
9:  add sp, sp, #RN_SIZE
    str x26, [sp]
    CSTR x0, "run %d frames\n"
    bl _printf
    b Lscript_next
.endif
; Lstep(w0 buttons): one tick wherever the player is. A server's take their time
Lstep:
    ENTER
    mov w20, w0
    bl Lpending
    bl _rt_time_ns
    mov x21, x0
    bl Lserver
    ADR x9, play_at
    ldr w9, [x9]
    cbnz w9, 2f
    mov w0, #0
    bl Lsound                       ; music, and clicks on the title screens
    bl Lheard
    b 9f
2:
    mov w0, w20
    cmp w9, #2
    b.eq 1f
.ifdef HARNESS
    ADR x9, wait_script
    ldr w9, [x9]
    ADR x10, _mw_on
    str w9, [x10]
    bl Lsaid
    mov w0, w20                     ; held buttons, as in the window
.endif
    bl Ltick
.ifdef HARNESS
    ADR x9, _mw_on
    str wzr, [x9]
    bl Lwait_end
.endif
    mov w0, #0
    bl Lsound
    bl Lheard
    b 9f
1:  bl Lrtick
    mov w0, #0
    bl Lsound
    bl Lheard
    bl _rt_time_ns
    sub x0, x0, x21
    mov x9, #1000
    udiv x0, x0, x9
    mov w9, #49000
    subs w0, w9, w0
    b.ls 9f
    bl _usleep
9:  LEAVE
Ls_connect:                         ; ADDRESS: until the world is there or the connection is over
    ADR x0, conn_addr
    add x1, x19, #G_TEXTARG
    mov x2, #512
    bl _strlcpy
    mov w9, #PD_CONNECT
    ADR x10, pend
    str w9, [x10]
    bl _rt_time_ns
    MOV64 x23, 60000000000          ; a minute from now
    add x23, x23, x0
1:  mov w0, #5000                   ; the server needs its time
    bl _usleep
    mov w0, #0
    bl Lstep
    bl Ls_frame
    ADR x9, play_at
    ldr w9, [x9]
    cbz w9, 2f
    bl _stream_ready
    ldr w9, [x19, #G_PLAYING]
    and w0, w0, w9
    cbnz w0, 3f
    bl _rt_time_ns
    cmp x0, x23
    b.lo 1b
2:  ADR x9, _rm_error
    str x9, [sp]
    CSTR x0, "not connected: %s\n"
    bl _printf
    b Lscript_next
3:  CSTR x0, "connected\n"
    bl _printf
    b Lscript_next
Ls_leave:
    mov w9, #PD_LEAVE
    ADR x10, pend
    str w9, [x10]
    mov w0, #0
    bl Lstep
    bl Ls_frame
    ADR x9, play_at
    ldr w0, [x9]
    b Ls_number
.ifdef HARNESS
Ls_share:                           ; PORT MODE: opens the world, prints the port or -1
    IARG w0, 0
    IARG w1, 1
    bl _world_share
    b Ls_number
Ls_unshare:
    bl _srv_close
    b Lscript_next
Ls_lightjobs:
    ADR x9, _stream_light_jobs
    ldr w0, [x9]
    b Ls_number
Ls_sight:
    ldr d0, [x19, #G_ARGS]
    fcvt s0, d0
    ADR x9, _cl_sight
    str s0, [x9]
    b Lscript_next
Ls_levelrng:
    ADR x0, _lvl_main
    add x0, x0, #LVL_RNG
    IARG x1, 0
    bl _lr_seed
    b Lscript_next
Ls_waits:                           ; ON X Y MS: 1 = ticks of this script draw frames while a map is searched for, at once and with
    IARG w10, 3                     ; this motion of the mouse each; a search takes MS longer. Prints how many frames there were
    mov w11, #1000                  ; and how many changed the world
    mul w10, w10, w11
    ADR x11, _mw_slow
    str w10, [x11]
    IARG w9, 0
    ADR x10, wait_script
    str w9, [x10]
    ADR x10, _mw_grace
    MOV32 x11, 50000000
    cmp w9, #0
    csel x11, x11, xzr, eq
    str x11, [x10]
    ldr d0, [x19, #G_ARGS+8]
    ldr d1, [x19, #G_ARGS+16]
    fcvt s0, d0
    fcvt s1, d1
    ADR x10, wait_turn
    stp s0, s1, [x10]
    ADR x10, wait_all
    ldr w9, [x10]
    str wzr, [x10]
    ADR x10, _mw_bad
    ldr w11, [x10]
    str wzr, [x10]
    stp x9, x11, [sp, #-16]!
    CSTR x0, "waits: %d frames, %d changed something\n"
    bl _printf
    add sp, sp, #16
    b Lscript_next
Ls_waitmap:                         ; FILE: which of the program's bytes such frames have changed
    add x0, x19, #G_TEXTARG
    bl _mw_map
    b Lscript_next
.endif
Ls_chat:                            ; the rest of the line
    ldr x1, [x19, #G_LINEBUF]
1:  ldrb w9, [x1], #1
    cbz w9, Lscript_next
    cmp w9, #' '
    b.ne 1b
    mov x23, x1
    mov x0, x1
    CSTR x1, "\n"
    bl _strcspn
    strb wzr, [x23, x0]
    mov w0, #UA_CHAT
    mov x1, x23
    bl Lui_action
    b Lscript_next
; Lheard(): after `sounds`, the latest sound event of this tick and how many there were
Lheard:
    ENTER 48
    ADR x20, heard
    ldp w9, w10, [x20]
    cbz w9, 9f
    ADR x21, _se_last
    ldr w22, [x21, #12]             ; SL_COUNT
    subs w23, w22, w10
    b.eq 9f
    str w22, [x20, #4]
    ldr w1, [x21]
    CSTR x0, "minecraft:sound_event"
    bl _reg_name
    ldp s0, s1, [x21, #16]          ; SL_VOL
    fcvt d0, s0
    fcvt d1, s1
    str x0, [sp]
    str d0, [sp, #8]
    str d1, [sp, #16]
    str x23, [sp, #24]
    CSTR x0, "heard %s volume %.2f pitch %.2f of %d\n"
    bl _printf
9:  LEAVE
Ls_sounds:                          ; without a device: nothing comes out of the speakers
    bl _audio_init_offline
    bl Lsounds_open
    ADR x9, heard
    mov w10, #1
    str w10, [x9]
    b Lscript_next
Ls_input:
    IARG w9, 0
    str w9, [x19, #G_HELD]
    b Lscript_next
Ls_buttons:
    IARG w9, 0
    bic w10, w9, w21
    str w10, [x19, #G_CLICKS]
    mov w21, w9
    b Lscript_next
Ls_look:
    add x17, x19, #G_ARGS
    ldp d0, d1, [x17]
    fcvt s0, d0
    fcvt s1, d1
    stp s0, s1, [x19, #G_PL+PL_YAW]
    b Lscript_next
Ls_tp:
    add x17, x19, #G_ARGS
    ldp d0, d1, [x17]
    ldr d2, [x19, #G_ARGS+16]
    stp d0, d1, [x19, #G_PL+PL_POS]
    str d2, [x19, #G_PL+PL_POS+16]
    stp d0, d1, [x19, #G_PL+PL_PREV]
    str d2, [x19, #G_PL+PL_PREV+16]
    stp xzr, xzr, [x19, #G_PL+PL_VEL]
    str xzr, [x19, #G_PL+PL_VEL+16]
    str wzr, [x19, #G_PL+PL_FALL]
    str wzr, [x19, #G_PLAYING]
    b Lscript_next
Ls_time:
    IARG x9, 0
    ADR x10, _lvl_main
    str x9, [x10, #LVL_DAYTIME]
    b Lscript_next
Ls_slot:
    IARG w0, 0
    cmp w0, #8
    b.hi Lscript_next
    bl Lselect
    b Lscript_next
Ls_mode:
    IARG w9, 0
    mov w0, w9
    bl _sv_set_mode
    b Lscript_next
Ls_scroll:                          ; lines, up positive
    ldr d0, [x19, #G_ARGS]
    fcvt s0, d0
    str s0, [x19, #G_IS+IS_SCROLL]
    b 1f
Ls_mbutton:                         ; mouse button in the world
    IARG w9, 0
    mov w10, #1
    lsl w10, w10, w9
    str w10, [x19, #G_IS+IS_BPRESSED]
1:  mov w9, #1
    str w9, [x19, #G_IS+IS_FOCUS]
    bl Lbegin
    bl Linput
    stp xzr, xzr, [x19, #G_IS+IS_PRESSED]
    stp xzr, xzr, [x19, #G_IS+IS_PRESSED+16]
    str wzr, [x19, #G_IS+IS_BPRESSED]
    str wzr, [x19, #G_IS+IS_SCROLL]
    b Lscript_next
Ls_gm:                              ; mode, the one before, flying, speed, crosshair, watched entity, switcher
    ldr w9, [x19, #G_PL+PL_MODE]
    ADR x10, _gm_prev
    ldrsw x10, [x10]
    stp x9, x10, [sp]
    ldr w9, [x19, #G_PL+PL_FLAGS]
    ubfx w9, w9, #1, #1
    ADR x10, _player_fly_speed
    ldr s0, [x10]
    fcvt d0, s0
    str x9, [sp, #16]
    str d0, [sp, #24]
    ADR x9, _ui
    ldr w9, [x9, #UI_FLAGS]
    tst w9, #UF_NOCROSS
    cset w9, eq
    ADR x10, _gm_cam
    ldr w10, [x10]
    stp x9, x10, [sp, #32]
    ADR x9, _gm_switching
    ldr w9, [x9]
    str x9, [sp, #48]
    CSTR x0, "gm mode %d before %d flies %d speed %.4f cross %d watches %d switcher %d\n"
    bl _printf
    b Lscript_next
Ls_fly:
    IARG w9, 0
    ldr w10, [x19, #G_PL+PL_FLAGS]
    bic w10, w10, #PF_FLY
    orr w11, w10, #PF_FLY
    cmp w9, #0
    csel w10, w11, w10, ne
    str w10, [x19, #G_PL+PL_FLAGS]
    b Lscript_next
Ls_view:                            ; 0 through the eyes, 1 from behind, 2 from the front
    IARG w0, 0
    bl _view_set
    b Lscript_next
Ls_debug:
    IARG w9, 0
    str w9, [x19, #G_DEBUG]
    b Lscript_next
Ls_mouse:                           ; in pixels
    ldr d0, [x19, #G_ARGS]
    ldr d1, [x19, #G_ARGS+8]
    fcvt s0, d0
    fcvt s1, d1
    stp s0, s1, [x19, #G_IS+IS_MX]
    b Lscript_next
Ls_press:                           ; button and modifiers: down and up where the mouse is
    IARG w23, 0
    bl Lbegin
    mov w24, #1
1:  mov w0, w23
    mov w1, w24
    IARG w2, 1
    ldp s0, s1, [x19, #G_IS+IS_MX]
    fcvtzs w3, s0
    fcvtzs w4, s1
    bl _ui_mouse
    subs w24, w24, #1
    b.eq 1b
    b Lscript_next
Ls_key:                             ; virtual key code and modifiers, as if typed into a screen
    bl Lbegin
    IARG w0, 0
    IARG w1, 1
    bl _ui_key
    b Ls_number
Ls_tap:
    bl Lbegin
    IARG w0, 0
    IARG w1, 1
    bl _ui_key
    cbnz w0, Lscript_next
    IARG w9, 0
    ubfx w11, w9, #3, #5
    and w9, w9, #7
    mov w12, #1
    lsl w12, w12, w9
    add x13, x19, #G_IS+IS_PRESSED
    strb w12, [x13, w11, uxtw]
    mov w9, #1
    str w9, [x19, #G_IS+IS_FOCUS]
    str w9, [x19, #G_FOCUSED]
    bl Linput
    stp xzr, xzr, [x19, #G_IS+IS_PRESSED]
    stp xzr, xzr, [x19, #G_IS+IS_PRESSED+16]
    b Lscript_next
Ls_mdown:
    mov w24, #1
    b 1f
Ls_mup:
    mov w24, #0
1:  bl Lbegin
    IARG w0, 0
    mov w1, w24
    IARG w2, 1
    ldp s0, s1, [x19, #G_IS+IS_MX]
    fcvtzs w3, s0
    fcvtzs w4, s1
    bl _ui_mouse
    b Lscript_next
Ls_music:                           ; what plays, and what the sound was told. With a number: the next track in so many ticks
    IARG w23, 0
    bl _se_music
    cmp w23, #0
    b.le 1f
    str w23, [x0, #32]              ; MM_DELAY
1:  ldrsw x9, [x0, #32]
    ldrsw x10, [x0, #40]            ; MM_EVENT
    stp x9, x10, [sp]
    ADR x11, _amb_tk
    ldr w9, [x11, #TK_FLAGS]
    ldrsw x10, [x11, #TK_BIOME]
    stp x9, x10, [sp, #16]
    ldr w9, [x11, #TK_BUBBLE]
    ldr x10, [x11, #TK_EYEY]
    stp x9, x10, [sp, #32]
    ldr w9, [x19, #G_PL+PL_SLOT]
    str x9, [sp, #48]
    ldr x23, [sp, #8]
    CSTR x0, "music next %lld event %lld flags %lld biome %lld bubble %lld eyes %.3f slot %lld\n"
    bl _printf
    tbnz x23, #63, Lscript_next
    CSTR x0, "minecraft:sound_event"
    mov w1, w23
    bl _reg_name
    cbz x0, Lscript_next
    str x0, [sp]
    CSTR x0, "music plays %s\n"
    bl _printf
    b Lscript_next
Ls_clock:
    ADR x9, _lvl_main
    ldr x10, [x9, #LVL_TIME]
    ldr x11, [x9, #LVL_DAYTIME]
    mov x12, #24000
    udiv x13, x11, x12
    msub x12, x13, x12, x11
    stp x10, x12, [sp]
    str x13, [sp, #16]
    CSTR x0, "clock %lld of day %lld day %lld\n"
    bl _printf
    b Lscript_next
Ls_hold:                            ; virtual key code and 0 or 1: held in the world, as the bindings see it
    IARG w9, 0
    IARG w10, 1
    lsr w11, w9, #3
    and w11, w11, #15
    and w9, w9, #7
    mov w12, #1
    lsl w12, w12, w9
    add x13, x19, #G_IS+IS_KEYS
    ldrb w14, [x13, w11, uxtw]
    bic w15, w14, w12
    orr w14, w14, w12
    cmp w10, #0
    csel w14, w14, w15, ne
    strb w14, [x13, w11, uxtw]
    b Lscript_next
Ls_pause:
    mov w0, #SC_PAUSE
    bl _ui_show
    b Lscript_next
Ls_type:
    bl Lbegin
    add x23, x19, #G_TEXTARG
1:  ldrb w24, [x23], #1
    cbz w24, Lscript_next
    mov w0, #0x7f                   ; a key goes down before its character comes
    mov w1, #0
    bl _ui_key
    mov w0, w24
    bl _ui_char
    b 1b
Ls_screen:
    bl _ui_top
    b Ls_number
Ls_break:
    bl Lpick_now
    bl Lbreak
    cbz w0, Ls_number
    STFAST 16, 0, FS_OLD
    mov w0, w16
    b Ls_number
Ls_place:
    bl Lpick_now
    IARG w0, 0
    cmp w0, #NUM_OLD
    csel w0, w0, wzr, lo
    ADR x9, _old_state
    ldrh w0, [x9, w0, uxtw #1]
    bl Lplace
    b Ls_number
Ls_state:
    IARG w0, 0
    IARG w1, 1
    IARG w2, 2
    bl _world_get_block
    b Ls_number
Ls_setstate:
    IARG w1, 0
    IARG w2, 1
    IARG w3, 2
    IARG w4, 3
    mov w5, #UPD_ALL
    ADR x0, _lvl_main
    bl _lvl_set
    b Ls_number
Ls_block:
    IARG w0, 0
    IARG w1, 1
    IARG w2, 2
    bl _world_get_block
    STFAST 16, 0, FS_OLD
    mov w0, w16
Ls_number:
    mov w9, w0
    stp xzr, xzr, [sp]
    add x10, x19, #G_WORD
    stp x10, x9, [sp]
    CSTR x0, "%s %d\n"
    bl _printf
    b Lscript_next
Ls_hit:
    bl Lpick_now
    ldr w9, [x19, #G_HASHIT]
    ldr w10, [x19, #G_HITID]
    STFAST 16, 10, FS_OLD
    mov w10, w16
    add x17, x19, #G_HT+HT_X
    ldp w11, w12, [x17]
    add x17, x19, #G_HT+HT_Z
    ldp w13, w14, [x17]
    stp x9, x10, [sp]
    stp x11, x12, [sp, #16]
    stp x13, x14, [sp, #32]
    CSTR x0, "hit %d id %d at %d %d %d face %d\n"
    bl _printf
    b Lscript_next
Ls_shot:
    bl Ls_frame
    add x0, x19, #G_TEXTARG
    bl _gfx_capture
    cbz w0, Lscript_next
    CSTR x0, "the picture could not be written\n"
    bl Lerr
    mov w22, #4
    b Lscript_end
Ls_packs:                           ; ID,ID,...: these resource packs from now on, the lowest first; none without an ID
    add x0, x19, #G_TEXTARG
    bl _rl_choose
1:  bl Ls_frame
    bl _rl_state
    cbnz w0, 1b
    ADR x9, _rl_ms
    ldr w9, [x9]
    str x9, [sp]
    CSTR x0, "packs %lld ms\n"
    bl _printf
    b Lscript_next
Ls_save:
    bl Lsave
    b Lscript_next
Ls_pos:
    ldp d0, d1, [x19, #G_PL+PL_POS]
    ldr d2, [x19, #G_PL+PL_POS+16]
    stp d0, d1, [sp]
    str d2, [sp, #16]
    ldr w9, [x19, #G_PL+PL_FLAGS]
    str x9, [sp, #24]
    CSTR x0, "pos %.5f %.5f %.5f flags %x\n"
    bl _printf
    b Lscript_next
; Lsay_within(): the roll, n and l of the last frame, if he was within a wormhole's throat
.ifdef HARNESS
; what has been drawn since the last time
.comm _drawn, 48, 3
Lsay_drawn:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    sub sp, sp, #80
    ADR x9, _drawn
    mov x10, sp
    mov w11, #3
1:  ldp w12, w13, [x9]
    ldr w14, [x9, #8]
    stp xzr, xzr, [x9], #16
    stp x12, x13, [x10], #16
    str x14, [x10], #8
    subs w11, w11, #1
    b.ne 1b
    CSTR x0, "drawn: frame %d %d %d own %d %d %d far %d %d %d\n"
    bl _printf
    add sp, sp, #80
    ldp x29, x30, [sp], #16
    ret
.endif
Lsay_within:
    ADR x9, _wh_in
    ldr w9, [x9]
    cbnz w9, 1f
    ret
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    sub sp, sp, #48
    ADR x9, _whx_rolled
    ldr s0, [x9]
    ADR x9, _wh_at
    ldp s1, s2, [x9]
    ldp s3, s4, [x9, #8]
.irp r, 0, 1, 2, 3, 4
    fcvt d\r, s\r
.endr
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    str d4, [sp, #32]
    CSTR x0, "within: roll %.4f n %.9f %.9f %.9f l %.9f\n"
    bl _printf
    add sp, sp, #48
    ldp x29, x30, [sp], #16
    ret
Ls_cam:                             ; how the last frame was seen: _view_mode, the place, yaw and pitch
    ADR x9, _view_mode
    ldr w9, [x9]
    str x9, [sp]
    ldr d0, [x19, #G_FP+FP_CAMX]
    ldr d1, [x19, #G_FP+FP_CAMY]
    stp d0, d1, [sp, #8]
    ldr d0, [x19, #G_FP+FP_CAMZ]
    str d0, [sp, #24]
    ADR x9, _view_pl
    ldp s0, s1, [x9, #PL_YAW]
    fcvt d0, s0
    fcvt d1, s1
    stp d0, d1, [sp, #32]
    bl Lsay_within
    CSTR x0, "cam %d %.5f %.5f %.5f %.3f %.3f\n"
    bl _printf
    b Lscript_next
Ls_health:
    ldr s0, [x19, #G_PL+PL_HEALTH]
    fcvt d0, s0
    str d0, [sp]
    CSTR x0, "health %.2f\n"
    bl _printf
    b Lscript_next
Ls_stats:
    add x0, x19, #G_STATS
    bl _stream_stats
    add x17, x19, #G_STATS
    ldp w9, w10, [x17]
    add x17, x19, #G_STATS+8
    ldp w11, w12, [x17]
    stp x9, x10, [sp]
    stp x11, x12, [sp, #16]
    ldr w9, [x19, #G_FP+FP_ENTQUADS]
    str x9, [sp, #32]
    CSTR x0, "stats chunks %u jobs %u sections %u quads %u mobquads %u\n"
    bl _printf
    b Lscript_next
; hash of blocks and light of the 3x3 chunks around the player. The blocks count as u8 OB_* ids, so the
; number is the same as in the first version.
Ls_hash:
    MOV32 x0, WORLD_H*512
    bl _rt_alloc
    mov x27, x0
    ldr d0, [x19, #G_PL+PL_POS]
    ldr d2, [x19, #G_PL+PL_POS+16]
    fcvtms w23, d0
    fcvtms w24, d2
    asr w23, w23, #4
    asr w24, w24, #4
    mov x25, #0
    mov w26, #0
1:  mov w9, #3
    udiv w10, w26, w9
    msub w11, w10, w9, w26
    add w0, w23, w11
    sub w0, w0, #1
    add w1, w24, w10
    sub w1, w1, #1
    bl _world_get_chunk
    cbz x0, 2f
    ADR x9, _st_fast
    ldr x9, [x9]
    add x10, x0, #CH_BLOCKS
    mov x11, x27
    MOV32 w12, WORLD_H*256
3:  ldrh w13, [x10], #2
    add x13, x9, x13, lsl #2
    ldrb w13, [x13, #FS_OLD]
    strb w13, [x11], #1
    subs w12, w12, #1
    b.ne 3b
    MOV32 x1, CH_LIGHT
    add x1, x0, x1
    mov x0, x11
    MOV32 x2, WORLD_H*256
    bl _memcpy
    mov x0, x27
    MOV32 x1, WORLD_H*512
    bl _rt_hash64
2:  ror x25, x25, #7
    eor x25, x25, x0
    add w26, w26, #1
    cmp w26, #9
    b.lt 1b
    mov x0, x27
    bl _rt_free
    str x25, [sp]
    CSTR x0, "hash %016llx\n"
    bl _printf
    b Lscript_next

.set FLIGHT_MAX, 200000
.zerofill __DATA,__bss,flight_ms,FLIGHT_MAX*8,3
Lf64_order:                         ; qsort comparison of f64
    ldr d0, [x0]
    ldr d1, [x1]
    fcmp d0, d1
    cset w0, gt
    csinv w0, w0, wzr, ge
    ret
Ls_flight:
    ; eight numbers at [sp,#80-64..]: too many for G_ARGS
    sub sp, sp, #144
    add x9, sp, #64
    mov w10, #0
1:  add x11, x9, w10, uxtw #3
    str xzr, [x11]
    str x11, [sp, w10, uxtw #3]
    add w10, w10, #1
    cmp w10, #8
    b.lt 1b
    ldr x0, [x19, #G_LINEBUF]
    CSTR x1, "%*s %lf %lf %lf %lf %lf %lf %lf %lf"
    bl _sscanf
    cmp w0, #8
    b.ne 8f
    ldp d8, d9, [sp, #64]           ; from
    ldr d10, [sp, #80]
    ldp d11, d12, [sp, #88]         ; to, as the way to go
    ldr d13, [sp, #104]
    fsub d11, d11, d8
    fsub d12, d12, d9
    fsub d13, d13, d10
    ; look along the path: yaw = atan2(-dx, dz)
    fneg d0, d11
    fmov d1, d13
    bl _atan2
    FD d1, 0x404ca5dc1a63c1f8       ; 180/pi
    fmul d0, d0, d1
    fcvt s0, d0
    str s0, [x19, #G_PL+PL_YAW]
    ldr d0, [sp, #120]
    fcvt s0, d0
    str s0, [x19, #G_PL+PL_PITCH]
    ldr d14, [sp, #112]             ; seconds
    ADR x24, flight_ms
    mov w23, #0                     ; frames
    bl _rt_time_ns
    mov x25, x0                     ; start
    mov x26, x0                     ; start of this frame
2:  sub x9, x26, x25
    ucvtf d15, x9
    ADR x9, c_ns
    ldr d0, [x9]
    fmul d15, d15, d0
    fdiv d0, d15, d14
    fmov d1, #1.0
    fcmp d0, d1
    b.ge 3f
    fmul d1, d11, d0
    fmul d2, d12, d0
    fmul d3, d13, d0
    fadd d1, d1, d8
    fadd d2, d2, d9
    fadd d3, d3, d10
    stp d1, d2, [x19, #G_PL+PL_POS]
    str d3, [x19, #G_PL+PL_POS+16]
    stp d1, d2, [x19, #G_PL+PL_PREV]
    str d3, [x19, #G_PL+PL_PREV+16]
    bl Lbegin                       ; or the HUD of every frame before is drawn again
    fmov s0, #1.0
    fcvt s1, d15
    bl Lframe
    bl _rt_time_ns
    sub x9, x0, x26
    mov x26, x0
    ucvtf d0, x9
    MOV32 w9, 1000000
    ucvtf d1, w9
    fdiv d0, d0, d1
    str d0, [x24, w23, uxtw #3]
    add w23, w23, #1
    MOV32 w9, FLIGHT_MAX
    cmp w23, w9
    b.lo 2b
3:  cbz w23, 8f
    ucvtf d0, w23
    fdiv d8, d0, d15                ; average frames per second
    mov x0, x24
    mov w1, w23
    mov x2, #8
    ADR x3, Lf64_order
    bl _qsort
    lsr w9, w23, #1
    ldr d9, [x24, w9, uxtw #3]      ; median
    mov w10, #99
    umull x9, w23, w10
    mov w10, #100
    udiv x9, x9, x10
    ldr d10, [x24, x9, lsl #3]      ; 99th percentile
    ; the slowest hundredth of the frames, at least one, averaged and turned into frames per second
    add w10, w23, #99
    mov w11, #100
    udiv w10, w10, w11
    sub w11, w23, w10
    ucvtf d1, w10
    movi d0, #0
4:  ldr d2, [x24, w11, uxtw #3]
    fadd d0, d0, d2
    add w11, w11, #1
    cmp w11, w23
    b.lo 4b
    fdiv d0, d0, d1
    mov w9, #1000
    ucvtf d1, w9
    fdiv d11, d1, d0
    sub w9, w23, #1
    ldr d12, [x24, w9, uxtw #3]     ; slowest
    str x23, [sp]
    stp d8, d9, [sp, #8]
    stp d10, d11, [sp, #24]
    str d12, [sp, #40]
    CSTR x0, "flight frames %d avg_fps %.1f p50_ms %.3f p99_ms %.3f low1_fps %.1f max_ms %.3f\n"
    bl _printf
    mov x0, #0
    bl _fflush
    add sp, sp, #144
    b Lscript_next
8:  add sp, sp, #144
    CSTR x0, "flight needs X Y Z X2 Y2 Z2 SECONDS PITCH\n"
    bl Lerr
    mov w22, #2
    b Lscript_end
