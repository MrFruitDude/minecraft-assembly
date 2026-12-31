; Resource packs into the running game: what is read again, in which order, and what is on the screen meanwhile.
; respack.s knows the packs and their files; this file tells everyone who keeps pictures of them.
.include "macros.inc"
.include "contract.inc"
.include "respack.inc"

.set RL_IDLE, 0
.set RL_SHOW, 1                     ; the overlay comes with the next picture
.set RL_WORK, 2                     ; it is on the screen: read
.set RL_WAIT, 3                     ; read; the overlay stays until the world has its new meshes
.set WAIT_NS, 20000000000           ; no longer than this
.zerofill __DATA,__bss,rl_state,4,2
.zerofill __DATA,__bss,rl_fail,4,2
.zerofill __DATA,__bss,rl_sfail,4,2
.zerofill __DATA,__bss,rl_until,8,3
.globl _rl_ms
.zerofill __DATA,__bss,_rl_ms,4,2               ; u32 how long the last reload stood still, in ms

; Those that are not in the build, or do not know packs yet
.macro WEAKRET f
.globl \f
.weak_definition \f
\f: ret
.endm
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
rl_filler:
    nop
    WEAKRET _entm_reload
    WEAKRET _pw_reload
    WEAKRET _sky_reload
    WEAKRET _beam_reload
    WEAKRET _bd_reload
    WEAKRET _gui_reload
    WEAKRET _loc_reload
    WEAKRET _skinui_reload
    WEAKRET _text_reload
    WEAKRET _se_reload
    WEAKRET _lang_reload
    WEAKRET _lng_reload
    WEAKRET _srp_tick
    WEAKRET _lod_stop
.text
.p2align 2

; _rl_open(cstr data folder, OPT*) -> w0 active packs: at the start, after _assets_open and _opt_load, before
; _rl_models. Main thread
FN _rl_open
    ENTER
    bl _rp_init
    mov w19, w0
    cbz w0, 9f
    bl _lang_reload
    bl _se_reload                   ; the sounds were opened before the options
    bl atlas
9:  mov w0, w19
    LEAVE

; _rl_models() -> w0 as _model_init, 0 when there are models: the models and their tiles, into the graphics card too.
; When the packs cannot be used, all are put away and the game's own are read. Main thread, no mesh job may run
FN _rl_models
    ENTER
1:  bl _model_init
    cbnz w0, 2f
    bl _tiles_upload
    cbnz w0, 2f
    CSTR x0, "block/water_still"
    bl _model_tile_find
    mov w19, w0
    CSTR x0, "block/lava_still"
    bl _model_tile_find
    mov w1, w0
    mov w0, w19
    orr w9, w0, w1
    tbnz w9, #31, 8f
    bl _mesh_set_fluids
8:  mov w0, #0
    LEAVE
2:  mov w19, w0
    bl _rp_servers
    cbz w0, 3f
    bl drop_server                  ; those of the server first: the player did not choose them
    b 4f
3:  bl _rp_active
    cbz w0, 9f
    CSTR x0, "the resource packs cannot be used, all are off now\n"
    bl _rt_log
    bl _rp_clear
    bl _rp_apply
    ADR x9, rl_fail
    mov w10, #1
    str w10, [x9]
4:  bl _lang_reload
    bl _lng_reload
    bl _se_reload
    bl atlas
    b 1b
9:  mov w0, w19
    LEAVE

; drop_server(): a server's packs are of no use
drop_server:
    ENTER
    CSTR x0, "the server's resource packs cannot be used\n"
    bl _rt_log
    mov x0, #0
    mov w1, #0
    bl _rp_server
    bl _rp_apply
    ADR x9, rl_sfail
    mov w10, #1
    str w10, [x9]
    LEAVE

; atlas(): the few tiles that are drawn from the old atlas, such as the cracks of a block being broken, and the
; simple font
atlas:
    ENTER
    MOV32 x0, NUM_TILES*1024
    bl _rt_alloc
    mov x19, x0
    bl _tex_build
    mov x0, x19
    bl _assets_tiles
    mov x0, x19
    mov w1, #NUM_TILES
    bl _gfx_set_atlas
    mov x0, x19
    bl _rt_free
    mov x0, #128*48
    bl _rt_alloc
    mov x19, x0
    bl _font_build
    mov x0, x19
    bl _assets_font
    mov x0, x19
    mov w1, #128
    mov w2, #48
    bl _gfx_set_font
    mov x0, x19
    bl _rt_free
    LEAVE

; _rl_start(): the packs chosen with _rp_commit are to be used. Main thread. The work comes with the next frames
FN _rl_start
    ADR x9, rl_state
    mov w10, #RL_SHOW
    str w10, [x9]
    ret

; _rl_state() -> w0: not 0 while packs are being read: the loading overlay covers the whole picture
FN _rl_state
    ADR x9, rl_state
    ldr w0, [x9]
    ret

; _rl_failed() -> w0 1 once after the packs could not be used: the toast resourcePack.load_fail
FN _rl_failed
    ADR x9, rl_fail
    ldr w0, [x9]
    str wzr, [x9]
    ret

; _rl_server_failed() -> w0 1 once after a server's packs could not be used and were taken off. For srvpack.s
FN _rl_server_failed
    ADR x9, rl_sfail
    ldr w0, [x9]
    str wzr, [x9]
    ret

; _rl_step(w0 1 = a world is drawn): once a frame before anything of it is made, on the main thread
FN _rl_step
    ENTER
    mov w20, w0
    bl _srp_tick                    ; may start a reload
    ADR x19, rl_state
    ldr w9, [x19]
    cbz w9, 9f
    cmp w9, #RL_WORK
    b.eq 2f
    b.hi 3f
    mov w9, #RL_WORK                ; this frame shows the overlay, the next one reads
    str w9, [x19]
    b 9f
2:  mov w9, #RL_WAIT
    str w9, [x19]
    bl _rl_now
    bl _rt_time_ns
    MOV64 x9, WAIT_NS
    add x0, x0, x9
    ADR x9, rl_until
    str x0, [x9]
    b 9f
3:  cbz w20, 4f
    bl _stream_ready
    cbnz w0, 4f
    bl _rt_time_ns
    ADR x9, rl_until
    ldr x9, [x9]
    cmp x0, x9
    b.lo 9f
4:  str wzr, [x19]
9:  LEAVE

; _rl_now(): reads everything again. Main thread, between two frames. What fails falls back to the game's own
FN _rl_now
    ENTER 96
    bl _rt_time_ns
    mov x19, x0
    bl _stream_settle               ; no mesh job may read what goes away now
    bl _lod_stop                    ; nor those who paint distant terrain
    bl _rp_apply
    ADR x9, _rp_server_bad
    ldr w9, [x9]
    cbz w9, 0f
    bl drop_server
0:  bl _lang_reload                 ; words before what writes them
    bl _lng_reload                  ; and those of the player's language
    bl atlas
    ADR x9, _cl_models
    ldr w9, [x9]
    cbz w9, 1f                      ; a game without models never had them
    bl _rl_models
1:  bl _bc_init
    bl _entm_reload
    bl _pw_reload
    bl _sky_reload
    bl _beam_reload
    bl _bd_reload
    bl _gui_reload
    bl _loc_reload                  ; the dots of the locator bar, styles too
    bl _text_reload                 ; its letters are in the GUI's picture
    bl _skinui_reload               ; the faces in the GUI's picture
    bl _se_reload
    bl _stream_remesh_all
    bl _rp_active                   ; packs that were of no use are gone by now
    mov w20, w0
    bl _rt_time_ns
    sub x0, x0, x19
    MOV32 w9, 1000000
    udiv x0, x0, x9
    ADR x9, _rl_ms
    str w0, [x9]
    stp x20, x0, [sp]
    add x0, sp, #16
    mov x1, #80
    CSTR x2, "resource packs: %lld active, read in %lld ms\n"
    bl _snprintf
    add x0, sp, #16
    bl _rt_log
    LEAVE

; _rl_choose(char *ids) -> w0 1 when that is another choice than before: the packs with these ids, separated by commas,
; the lowest first, and nothing else; they come with the next frames. For test scripts; the text is changed
FN _rl_choose
    ENTER
    mov x19, x0
    bl _rp_scan
    mov w20, #0                     ; everything that can go away
1:  mov w0, #1
    bl _rp_count
    cmp w20, w0
    b.hs 3f
    mov w0, #1
    mov w1, w20
    bl _rp_info
    ldr w9, [x0, #RI_FLAGS]
    tbnz w9, #0, 2f                 ; RIF_REQUIRED
    mov w0, w20
    bl _rp_unselect
    b 1b
2:  add w20, w20, #1
    b 1b
3:  cbz x19, 9f
    ldrb w9, [x19]
    cbz w9, 9f
    mov x21, x19
    mov x0, x19
    mov w1, #','
    bl _strchr
    mov x19, x0
    cbz x0, 4f
    strb wzr, [x19], #1
4:  mov w20, #0
5:  mov w0, #0
    bl _rp_count
    cmp w20, w0
    b.hs 3b
    mov w0, #0
    mov w1, w20
    bl _rp_info
    ldr x0, [x0, #RI_ID]
    mov x1, x21
    bl _strcmp
    cbz w0, 6f
    add w20, w20, #1
    b 5b
6:  mov w0, w20
    bl _rp_select
    b 3b
9:  bl _rp_commit
    mov w19, w0
    cbz w0, 91f
    bl _rl_start
91: mov w0, w19
    LEAVE
