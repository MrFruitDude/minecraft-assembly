; remote.s against a real server, without a window: the real chunk store, mesher, entities, menus and screens.
; Build: build/t_remote/build.sh. Run: test/remote_live.py inside of tools/mpserver/start.sh, which gives the commands
; and asks the server. One command a line on stdin; each ends with a line "ok" or "fail" on stdout.
;   local DIR SEED      makes or opens a world of our own in DIR, puts a gold block under the sky, saves and leaves it
;   connect ADDR NAME   join | play: until the player is in the world | leave
;   settle              until no chunk has come and nothing was meshed for a second
;   wait N | input MASK | look YAW PITCH | lookat X Y Z | fly N
;   shot FILE           what the player sees, as BMP
; names |   pos | block X Y Z | light X Y Z | stats | holes | ents | inv | menu | hit | clock
;   mine N              holds the left button for up to N ticks, until the block in front is another one
;   use | useend | attack | select N | drop N | swap | pick | chat TEXT | respawn
;   openinv | click SLOT BUTTON MODE | close
.include "test.inc"
.include "parity.inc"
.include "ui.inc"
.include "maps.inc"
.set HS_UUID, 160                   ; entmodel.s
.set NV_SIZE, 48
.zerofill __DATA,__bss,hasty,4,2                ; no server: ticks do not wait
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,frame,FP_SIZE,6
.zerofill __DATA,__bss,ht,HT_SIZE,3
.zerofill __DATA,__bss,ld,LD_SIZE,4
.zerofill __DATA,__bss,mats,64*4,4
.zerofill __DATA,__bss,planes,96,4
.zerofill __DATA,__bss,inbuf,65536,4
.zerofill __DATA,__bss,word,64,3
.zerofill __DATA,__bss,text,512,3
.zerofill __DATA,__bss,bytes,32768,3
.zerofill __DATA,__bss,text2,512,3
.zerofill __DATA,__bss,said,512,3
.zerofill __DATA,__bss,said_next,8,3
.zerofill __DATA,__bss,arg,64,3                 ; f64[8]
.zerofill __DATA,__bss,home,1024,3
.zerofill __DATA,__bss,rest,65536,3               ; the line behind the command
.zerofill __DATA,__bss,iw,512,3                  ; the stacks and buffers of "wire"
.zerofill __DATA,__bss,s,128,4
.set S_NIN, 0
.set S_ACT, 4                   ; 0 idle, 1 waiting ticks, 2 for play, 3 settling, 4 mining
.set S_WAIT, 8
.set S_NEXT, 16                 ; ns
.set S_TICKS, 24
.set S_LAST, 28                 ; chunks + quads when they last changed
.set S_QUIET, 32
.set S_MINED, 36                ; state before mining
.set S_PRESSED, 40
.set S_LOCAL, 44                ; a world of our own is open
.set S_HAVEHT, 48
.set S_ENDED, 52
.set S_FRAMENS, 56              ; longest _rm_frame
.set W, 854
.set H, 480

.set DISPLAY_DEFS_ONLY, 1
.include "display.s"
.macro SAY text                 ; variadic arguments are on the stack already
    CSTR x0, "\text"
    bl _printf
.endm
.macro FD r, bits
    MOV64 x16, \bits
    fmov \r, x16
.endm
.macro FS r, bits
    MOV32 w16, \bits
    fmov \r, w16
.endm
.text
.p2align 2

; what main.s does with the screens' wishes
action:
    ENTER
    cmp w0, #UA_SLOT
    b.ne 1f
    mov w0, w1
    mov w1, w2
    mov w2, w3
    bl _rm_click
    mov x0, #1
    LEAVE
1:  cmp w0, #UA_CLOSED
    b.ne 2f
    bl _rm_close
    b 9f
2:  cmp w0, #UA_CANCEL
    b.ne 3f
    bl _rm_cancel
    b 9f
3:  cmp w0, #UA_PICK
    b.ne 9f
    mov w0, w1
    mov x1, x2
    bl _rm_picked
9:  mov x0, #0
    LEAVE

FN _main
    ENTER 32
    CSTR x0, "T_REMOTE_HOME"
    bl _getenv
    cbz x0, Lbad
    mov x1, x0
    ADR x0, home
    mov x2, #1024
    bl _strlcpy
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    cbnz w0, Lbad
    bl _jm_init
    bl _sv_init
    bl _al_init                     ; as main.s: Mth.atan2's tables and the mobs
    cbnz w0, Lbad
    CKCALL _rm_init
    bl _assets_open
    mov w24, w0
    mov x0, #0
    mov w1, #W
    mov w2, #H
    bl _gfx_init
    cbnz w0, Lbad
    MOV32 x0, NUM_TILES*1024
    bl _rt_alloc
    mov x25, x0
    bl _tex_build
    mov x0, #128*48
    bl _rt_alloc
    mov x26, x0
    bl _font_build
    cbnz w24, 1f
    mov x0, x25
    bl _assets_tiles
    mov x0, x26
    bl _assets_font
1:  mov x0, x25
    mov w1, #NUM_TILES
    bl _gfx_set_atlas
    mov x0, x26
    mov w1, #128
    mov w2, #48
    bl _gfx_set_font
    ADR x0, home
    ADR x1, action
    bl _cl_init
    bl _sb_init                     ; as main.s
    bl _book_init
    bl _hang_init
    bl _entsave_init
    bl _display_init
    bl _fish_init
    ADR x0, _rm_name                ; as main.s's client.s will ask
    bl _entm_set_names
    mov w0, #0
    bl _jobs_init
    mov w0, #0
    bl _audio_init
    mov w0, #0                      ; commands are read without waiting
    mov w1, #4                      ; F_SETFL
    mov x9, #4                      ; O_NONBLOCK
    str x9, [sp]
    bl _fcntl
    mov w0, #7
    CKCALL _rm_radius
    SAY "ready\n"
    mov x0, #0
    bl _fflush
    ADR x19, s
loop:
    bl _rt_time_ns
    ldr x9, [x19, #S_NEXT]
    cmp x0, x9
    b.hs 1f
    sub x0, x9, x0
    mov x10, #1000
    udiv x0, x0, x10
    bl _usleep
    b 2f
1:  mov x9, x0
2:  MOV64 x10, 50000000
    ADR x11, hasty
    ldr w11, [x11]
    MOV64 x12, 1000000              ; without a server nothing is there to keep pace with
    cmp w11, #0
    csel x10, x10, x12, eq
    add x9, x9, x10
    str x9, [x19, #S_NEXT]
    bl step
4:  ldr w9, [x19, #S_ACT]
    cbnz w9, 3f
    ldr w20, [x19, #S_NIN]
    bl command
    cbnz w0, 9f
    ldr w9, [x19, #S_ACT]
    ldr w10, [x19, #S_NIN]
    cmp w9, #0
    ccmp w10, #0, #4, eq            ; more lines are there already: in the same tick
    b.eq 3f
    cmp w10, w20
    b.ne 4b
3:  mov x0, #0
    bl _fflush
    b loop
9:  bl _rm_leave
    bl _stream_shutdown
    bl _jobs_shutdown
    mov x0, #0
    bl _fflush
    mov w0, #0
    bl __exit
Lbad:
    CSTR x0, "the test could not start"
    bl _rt_panic

; one tick with everything the game does in it
step:
    ENTER 32
    ADR x19, s
    ADR x20, pl
    ldr w9, [x19, #S_TICKS]
    add w9, w9, #1
    str w9, [x19, #S_TICKS]
    ADR x9, _rm_active
    ldr w21, [x9]
    cbz w21, 5f
    bl _rt_time_ns
    mov x22, x0
    mov x0, x20
    mov w1, #400
    CKCALL _rm_frame
    mov w23, w0
    bl _rt_time_ns
    sub x0, x0, x22
    ldr x9, [x19, #S_FRAMENS]
    cmp x0, x9
    csel x9, x0, x9, hi
    str x9, [x19, #S_FRAMENS]
    tbz w23, #31, 1f
    ADR x9, _rm_error
    str x9, [sp]
    SAY "ended: %s\n"
    mov w9, #1
    str w9, [x19, #S_ENDED]
    b 5f
1:  mov x0, x20
    CKCALL _rm_tick
    cbz w0, 11f
    CKCALL _gm_tick
11: bl pick
    mov w0, #0
    mov w1, #0
    ldr w9, [x19, #S_ACT]
    ldr w1, [x19, #S_PRESSED]
    str wzr, [x19, #S_PRESSED]
    cmp w9, #4
    cset w0, eq
2:  ADR x2, ht
    ldr w9, [x19, #S_HAVEHT]
    cmp w9, #0
    csel x2, x2, xzr, ne
    CKCALL _rm_mine
    mov x0, x20
    ldr w1, [x19, #S_TICKS]
    bl _cl_tick
5:  ldr d0, [x20, #PL_POS]
    ldr d1, [x20, #PL_POS+16]
    bl _stream_update
    ; what is being waited for
    ldr w9, [x19, #S_ACT]
    cbz w9, 9f
    ldr w10, [x19, #S_ENDED]
    cbnz w10, 7f
    ldr w10, [x19, #S_WAIT]
    subs w10, w10, #1
    str w10, [x19, #S_WAIT]
    cmp w9, #1
    b.ne 51f
    cbz w10, 6f
    b 9f
51: cbz w10, 7f                     ; too long
    cmp w9, #2
    b.ne 52f
    ADR x9, _rm_active
    ldr w9, [x9]
    cmp w9, #3
    b.eq 6f
    b 9f
52: cmp w9, #3
    b.ne 53f
    mov x0, sp
    bl _stream_stats
    ldp w9, w10, [sp]
    ldr w11, [sp, #12]
    add w11, w11, w9
    ldr w12, [x19, #S_LAST]
    str w11, [x19, #S_LAST]
    ldr w13, [x19, #S_QUIET]
    add w13, w13, #1
    cmp w11, w12
    ccmp w10, #0, #0, eq
    csel w13, w13, wzr, eq
    str w13, [x19, #S_QUIET]
    cmp w13, #20
    b.hs 6f
    b 9f
53: ; mining
    ldr w9, [x19, #S_HAVEHT]
    cbz w9, 6f
    bl hitstate
    ldr w9, [x19, #S_MINED]
    cmp w0, w9
    b.eq 9f
6:  str wzr, [x19, #S_ACT]
    SAY "ok\n"
    LEAVE
7:  str wzr, [x19, #S_ACT]
    SAY "fail\n"
9:  LEAVE

; pick(): the block in front into ht
pick:
    ENTER 48
    ADR x20, pl
    ldp d0, d1, [x20, #PL_POS]
    ldr d2, [x20, #PL_POS+16]
    ldr s3, [x20, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    stp d0, d1, [sp]
    str d2, [sp, #16]
    add x0, sp, #24
    ldr s0, [x20, #PL_PITCH]
    ldr s1, [x20, #PL_YAW]
    bl _jm_look
    mov x0, sp
    add x1, sp, #24
    fmov d0, #4.5
    ADR x2, ht
    bl _ray_pick
    ADR x9, s
    str w0, [x9, #S_HAVEHT]
    LEAVE
hitstate: ; -> w0
    ADR x9, ht
    ADR x0, _lvl_main
    ldp w1, w2, [x9]
    ldr w3, [x9, #8]
    b _lvl_get

; ---------------------------------------------------------------- commands
.macro CMD text, l
    ADR x0, word
    CSTR x1, "\text"
    bl _strcmp
    cbz w0, \l
.endm
.macro IARG w, n
    ldr d0, [x21, #\n*8]
    fcvtzs \w, d0
.endm
; command() -> 1 to stop. Reads one line if there is one and does it
command:
    ENTER 96
    ADR x19, s
    ADR x20, pl
    ADR x21, arg
    ADR x22, inbuf
1:  ldr w9, [x19, #S_NIN]
    mov w10, #0
2:  cmp w10, w9
    b.hs 3f
    ldrb w11, [x22, w10, uxtw]
    cmp w11, #10
    b.eq 4f
    add w10, w10, #1
    b 2b
3:  mov w0, #0
    add x1, x22, x9
    MOV32 x2, 65535
    sub x2, x2, x9
    bl _read
    cbz x0, Lquit                   ; the driver is gone
    tbnz x0, #63, Lnone
    ldr w9, [x19, #S_NIN]
    add w9, w9, w0
    str w9, [x19, #S_NIN]
    b 1b
4:  strb wzr, [x22, w10, uxtw]
    mov w23, w10
    stp xzr, xzr, [x21]
    stp xzr, xzr, [x21, #16]
    stp xzr, xzr, [x21, #32]
    stp xzr, xzr, [x21, #48]
    ADR x9, word
    strb wzr, [x9]
    ADR x10, text
    strb wzr, [x10]
    ADR x11, text2
    strb wzr, [x11]
    stp x9, x10, [sp]
    str x11, [sp, #16]
    mov x0, x22
    CSTR x1, "%63s %511s %511[^\n]"
    bl _sscanf
    ADR x9, word
    add x10, x21, #0
    add x11, x21, #8
    stp x9, x10, [sp]
    add x10, x21, #16
    add x12, x21, #24
    stp x11, x10, [sp, #16]
    add x9, x21, #32
    add x10, x21, #40
    stp x12, x9, [sp, #32]
    add x11, x21, #48
    add x12, x21, #56
    stp x10, x11, [sp, #48]
    str x12, [sp, #64]
    mov x0, x22
    CSTR x1, "%63s %lf %lf %lf %lf %lf %lf %lf %lf"
    bl _sscanf
    ; the rest of the line for chat
    ADR x0, word
    bl _strlen
    add x24, x22, x0
    ldrb w9, [x24]
    cmp w9, #' '
    cinc x24, x24, eq
    mov x1, x24
    ADR x0, home+512                ; free half of that buffer
    mov x2, #512
    bl _strlcpy
    mov x1, x24
    ADR x0, rest
    MOV32 x2, 65536
    bl _strlcpy
    ldr w9, [x19, #S_NIN]
    add w10, w23, #1
    sub w2, w9, w10
    str w2, [x19, #S_NIN]
    mov x0, x22
    add x1, x22, x10
    bl _memmove
    CMD "local", c_local
    CMD "connect", c_connect
    CMD "play", c_play
    CMD "leave", c_leave
    CMD "settle", c_settle
    CMD "wait", c_wait
    CMD "input", c_input
    CMD "look", c_look
    CMD "lookat", c_lookat
    CMD "fly", c_fly
    CMD "shot", c_shot
    CMD "pos", c_pos
    CMD "block", c_block
    CMD "light", c_light
    CMD "stats", c_stats
    CMD "holes", c_holes
    CMD "ents", c_ents
    CMD "names", c_names
    CMD "packet", c_packet
    CMD "bare", c_bare
    CMD "type", c_type
    CMD "error", c_error
    CMD "data", c_data
    CMD "words", c_words
    CMD "said", c_said
    CMD "boxes", c_boxes
    CMD "pick6", c_pick6
    CMD "extra", c_extra
    CMD "disp", c_disp
    CMD "leads", c_leads
    CMD "grules", c_grules
    CMD "setrule", c_setrule
    CMD "difficulty", c_difficulty
    CMD "map", c_map
    CMD "tick", c_tick
    CMD "tagquads", c_tagquads
    CMD "inv", c_inv
    CMD "blob", c_blob
    CMD "attrs", c_attrs
    CMD "cool", c_cool
    CMD "wire", c_wire
    CMD "fuzz", c_fuzz
    CMD "menu", c_menu
    CMD "hit", c_hit
    CMD "clock", c_clock
    CMD "mine", c_mine
    CMD "use", c_use
    CMD "useend", c_useend
    CMD "button", c_button
    CMD "wheel", c_wheel
    CMD "attack", c_attack
    CMD "select", c_select
    CMD "drop", c_drop
    CMD "swap", c_swap
    CMD "pick", c_pick
    CMD "chat", c_chat
    CMD "respawn", c_respawn
    CMD "openinv", c_openinv
    CMD "click", c_click
    CMD "close", c_close
    CMD "gm", c_gm
    CMD "ask", c_ask
    CMD "goto", c_goto
    CMD "spectate", c_spectate
    CMD "camera", c_camera
    CMD "rules", c_rules
    CMD "gate", c_gate
    CMD "ends", c_ends
    CMD "body", c_body
    CMD "heard", c_heard
    CMD "made", c_made
    CMD "biomes", c_biomes
    CMD "places", c_places
    CMD "biomeid", c_biomeid
    CMD "blockid", c_blockid
    CMD "itemid", c_itemid
    CMD "rtick", c_rtick
    CMD "ride", c_ride
    CMD "hearts", c_hearts
    CMD "where", c_where
    CMD "angler", c_angler
    CMD "border", c_border
    CMD "btick", c_btick
    CMD "bboxes", c_bboxes
    CMD "bframe", c_bframe
    CMD "quit", Lquit
    SAY "no such command\n"
Lfailed:
    SAY "fail\n"
Lnone:
    mov w0, #0
    LEAVE
Lok:
    SAY "ok\n"
    b Lnone
Lquit:
    mov w0, #1
    LEAVE

; Until: act \a for at most \n ticks
.macro UNTIL a, n
    mov w9, #\a
    MOV32 w10, \n
    stp w9, w10, [x19, #S_ACT]
    str wzr, [x19, #S_QUIET]
    str wzr, [x19, #S_ENDED]
    b Lnone
.endm
c_local: ; as main.s opens, saves and leaves one
    ADR x0, text
    bl _rt_mkdirs
    ADR x0, text
    bl _save_init
    cbnz w0, Lfailed
    mov x0, x20
    ADR x1, _lvl_main
    bl _sv_enter
    ADR x0, ld
    bl _save_load_level
    mov w24, w0                     ; 0 = a new one
    IARG x25, 1
    mov x0, x25
    bl _gen_init
    cbnz w24, 1f
    mov x0, x20
    fmov d0, #8.0
    FD d1, 0x4064000000000000       ; 160
    fmov d2, #8.0
    bl _player_init
    b 2f
1:  mov x0, x20
    ADR x1, ld+LD_PLAYER
    mov x2, #PL_SIZE
    bl _memcpy
2:  mov x0, x25
    bl _sv_seed
    mov w0, #3
    bl _stream_init
    mov w26, #1200
3:  fmov d0, #8.0
    fmov d1, #8.0
    bl _stream_update
    mov w0, #10000
    bl _usleep
    bl _stream_ready
    cbnz w0, 4f
    subs w26, w26, #1
    b.ne 3b
    b Lfailed
4:  ADR x0, _lvl_main
    mov w1, #8
    mov w2, #200
    mov w3, #8
    bl _lvl_get
    mov w27, w0
    str x27, [sp]
    SAY "local block %d\n"
    CSTR x0, "minecraft:gold_block"
    bl _st_find
    mov w4, w0
    ADR x0, _lvl_main
    mov w1, #8
    mov w2, #200
    mov w3, #8
    mov w5, #UPD_ALL
    bl _lvl_set
    bl _sv_close
    bl _stream_flush
    cbnz w0, Lfailed
    ADR x9, ld
    str x25, [x9, #LD_SEED]
    add x0, x9, #LD_PLAYER
    mov x1, x20
    mov x2, #PL_SIZE
    bl _memcpy
    ADR x0, ld
    bl _save_level
    cbnz w0, Lfailed
    bl _stream_shutdown
    cbnz w0, Lfailed
    bl _sv_leave
    bl _save_close
    b Lok
c_connect:
    ADR x0, text
    ADR x1, text2
    CKCALL _rm_connect
    cbz w0, Lok
    ADR x9, _rm_error
    str x9, [sp]
    SAY "refused: %s\n"
    b Lfailed
c_play:
    UNTIL 2, 1200
c_settle:
    UNTIL 3, 1200
c_leave:
    ADR x9, hasty                   ; without a server _rm_leave has nothing to leave
    ldr w9, [x9]
    ADR x10, _rm_active
    ldr w11, [x10]
    orr w9, w9, w11
    str w9, [x10]
    CKCALL _rm_leave
    b Lok
c_wait:
    IARG w10, 0
    mov w9, #1
    stp w9, w10, [x19, #S_ACT]
    str wzr, [x19, #S_ENDED]
    b Lnone
c_input:
    IARG w9, 0
    str w9, [x20, #PL_INPUT]
    b Lok
c_look:
    ldp d0, d1, [x21]
    fcvt s0, d0
    fcvt s1, d1
    stp s0, s1, [x20, #PL_YAW]
    b Lok
c_lookat:
    ldp d0, d1, [x21]
    ldr d2, [x21, #16]
    ldp d3, d4, [x20, #PL_POS]
    ldr d5, [x20, #PL_POS+16]
    ldr s6, [x20, #PL_EYE]
    fcvt d6, s6
    fadd d4, d4, d6
    fsub d8, d0, d3
    fsub d9, d1, d4
    fsub d10, d2, d5
    fneg d0, d8
    fmov d1, d10
    bl _atan2
    FD d11, 0x404ca5dc1a63c1f8      ; 180/pi
    fmul d0, d0, d11
    fcvt s0, d0
    str s0, [x20, #PL_YAW]
    fmul d1, d8, d8
    fmadd d1, d10, d10, d1
    fsqrt d1, d1
    fneg d0, d9
    bl _atan2
    fmul d0, d0, d11
    fcvt s0, d0
    str s0, [x20, #PL_PITCH]
    b Lok
c_fly:
    IARG w10, 0
    ldr w9, [x20, #PL_FLAGS]
    bfi w9, w10, #1, #1
    str w9, [x20, #PL_FLAGS]
    b Lok
c_shot:
    ADR x10, _rm_active
    ldr w26, [x10]
    mov w9, #3                      ; "bare" is without a connection, its names are to be seen
    cmp w26, #0
    csel w9, w9, w26, eq
    str w9, [x10]
    bl render
    ADR x10, _rm_active
    str w26, [x10]
    ADR x0, text
    bl _gfx_capture
    cbnz w0, Lfailed
    b Lok
c_pos:
    ldp d0, d1, [x20, #PL_POS]
    ldr d2, [x20, #PL_POS+16]
    stp d0, d1, [sp]
    str d2, [sp, #16]
    ldp s0, s1, [x20, #PL_YAW]
    fcvt d0, s0
    fcvt d1, s1
    stp d0, d1, [sp, #24]
    ldr w9, [x20, #PL_FLAGS]
    and w9, w9, #1
    ldr w10, [x20, #PL_MODE]
    stp x9, x10, [sp, #40]
    SAY "pos %.4f %.4f %.4f %.2f %.2f ground %d mode %d\n"
    b Lok
c_block:
    ADR x0, _lvl_main
    IARG w1, 0
    IARG w2, 1
    IARG w3, 2
    bl _lvl_get
    mov w24, w0
    bl _st_rec
    ldrh w0, [x0, #ST_BLOCK]
    mov w25, w0
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    add x0, x0, x25, lsl #6
    ldr w0, [x0, #BK_NAME]
    bl _pack_str
    stp x0, x24, [sp]
    SAY "block %s %d\n"
    b Lok
c_light:
    IARG w1, 0
    IARG w2, 1
    IARG w3, 2
    mov w0, w1
    mov w1, w2
    mov w2, w3
    bl _world_get_light
    and w9, w0, #15
    ubfx w10, w0, #4, #4
    stp x10, x9, [sp]
    SAY "light sky %d block %d\n"
    b Lok
c_stats:
    add x0, sp, #48
    bl _stream_stats
    ldp w9, w10, [sp, #48]
    ldp w11, w12, [sp, #56]
    stp x9, x10, [sp]
    stp x11, x12, [sp, #16]
    ldr x9, [x19, #S_FRAMENS]
    str xzr, [x19, #S_FRAMENS]
    mov x10, #1000
    udiv x9, x9, x10
    str x9, [sp, #32]
    SAY "stats chunks %d jobs %d sections %d quads %d slowest_poll_us %ld\n"
    b Lok
c_holes: ; chunks within the drawn radius that are missing, and those without any mesh though all nine are there
    ldr d0, [x20, #PL_POS]
    ldr d1, [x20, #PL_POS+16]
    fcvtms w24, d0
    fcvtms w25, d1
    asr w24, w24, #4
    asr w25, w25, #4
    ADR x9, _rm_view
    ldr w26, [x9]
    sub w26, w26, #1
    mov w27, #0                     ; missing
    mov w28, #0                     ; no mesh
    neg w23, w26
1:  neg w22, w26
2:  mul w9, w23, w23
    madd w9, w22, w22, w9
    mul w10, w26, w26
    cmp w9, w10
    b.gt 5f
    add w0, w24, w22
    add w1, w25, w23
    bl _world_get_chunk
    cbnz x0, 3f
    add w27, w27, #1
    b 5f
3:  add x9, x0, #CH_MESH
    mov w10, #NSECT
4:  ldr x11, [x9, #MH_OBUF]
    cbnz x11, 5f
    add x9, x9, #MH_SIZE
    subs w10, w10, #1
    b.ne 4b
    add w28, w28, #1
5:  add w22, w22, #1
    cmp w22, w26
    b.le 2b
    add w23, w23, #1
    cmp w23, w26
    b.le 1b
    stp x26, x27, [sp]
    str x28, [sp, #16]
    SAY "holes radius %d missing %d unmeshed %d\n"
    b Lok
c_bare: ; a level without chunks, for "packet"
    ADR x9, hasty
    mov w10, #1
    str w10, [x9]
    mov x0, x20
    movi d0, #0
    movi d1, #0
    movi d2, #0
    bl _player_init
    mov x0, x20
    ADR x1, _lvl_main
    bl _sv_enter
    ADR x9, _play_me
    ADR x10, _lvl_main
    str wzr, [x10, #LVL_AUTH]       ; not ours, as after a login
    str x10, [x9, #232]             ; PM_LVL of play.s
c_tick: ; one tick of what needs no server: entities, ages, anger
    ADR x10, _rm_active             ; remote.s hears of the PL with a tick, which does nothing else at 1
    mov w9, #1
    str w9, [x10]
    mov x0, x20
    bl _rm_tick
    ADR x10, _rm_active
    str wzr, [x10]
    b Lok
border_ready: ; as main.s sets the world border up
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, border_on
    ldr w10, [x9]
    cbnz w10, 1f
    mov w10, #1
    str w10, [x9]
    CKCALL _bd_init
1:  ldp x29, x30, [sp], #16
    ret
c_border: ; X Z: its packet's fields; how far that place is from it, its block is inside
    bl border_ready
    mov x0, sp
    CKCALL _bd_fields
    ldp d0, d1, [x21]
    CKCALL _bd_distance
    str d0, [sp, #64]
    IARG w0, 0
    IARG w1, 1
    CKCALL _bd_in
    str x0, [sp, #72]
    SAY "border %.17g %.17g %.17g %.17g %ld %ld %ld %ld %.17g %ld\n"
    b Lok
c_btick: ; N: its ticks, as on a server
    bl border_ready
    IARG w24, 0
1:  cbz w24, Lok
    mov x0, #0
    CKCALL _bd_tick
    sub w24, w24, #1
    b 1b
c_bboxes: ; six bounds, x and z of the player: what stands in the way there
    bl border_ready
    ldp d0, d1, [x21, #48]
    str d0, [x20]                   ; PL_POS
    str d1, [x20, #16]
    ADR x9, _ent_g
    str x20, [x9, #240]             ; G_PLAYER
    ADR x25, _player_boxes_fn
    ldr x25, [x25]
    mov x0, x21
    mov x1, #0
    mov w2, #8
    blr x25
    mov w26, w0
    mov x0, x21
    ADR x1, border_boxes
    mov w2, #8
    blr x25
    str x26, [sp]
    str x0, [sp, #8]
    mov w24, w0
    SAY "boxes %ld %ld\n"
    ADR x25, border_boxes
1:  cbz w24, Lok
    ldp q0, q1, [x25], #32
    ldr q2, [x25], #16
    stp q0, q1, [sp]
    str q2, [sp, #32]
    SAY "box %.17g %.17g %.17g %.17g %.17g %.17g\n"
    sub w24, w24, #1
    b 1b
c_bframe: ; CHUNKS PARTIAL, x y z of the camera, x z of the player: the wall and the warning
    bl border_ready
    ldp d0, d1, [x21, #40]
    str d0, [x20]
    str d1, [x20, #16]
    ADR x0, border_fp
    ldp q0, q1, [x21, #16]
    str q0, [x0, #FP_CAMX]
    str d1, [x0, #FP_CAMZ]
    mov x1, x20
    IARG w2, 0
    ldr d0, [x21, #8]
    fcvt s0, d0
    CKCALL _bd_frame
    ADR x25, _gfx_border
    ldrsw x9, [x25]
    ldr s0, [x25, #4]
    ldp s1, s2, [x25, #16]
    ldp s3, s4, [x25, #24]
    ADR x10, _ov_border
    ldr s5, [x10]
    fcvt d0, s0
    fcvt d1, s1
    fcvt d2, s2
    fcvt d3, s3
    fcvt d4, s4
    fcvt d5, s5
    str x9, [sp]
    stp d0, d1, [sp, #8]
    stp d2, d3, [sp, #24]
    stp d4, d5, [sp, #40]
    mov w24, w9
    lsl w24, w24, #2
    SAY "wall %ld %.9g %.9g %.9g %.9g %.9g %.9g\n"
    add x25, x25, #32
1:  cbz w24, Lok
    ldp s0, s1, [x25], #8
    ldp s2, s3, [x25], #8
    ldr s4, [x25], #4
    fcvt d0, s0
    fcvt d1, s1
    fcvt d2, s2
    fcvt d3, s3
    fcvt d4, s4
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    str d4, [sp, #32]
    SAY "at %.9g %.9g %.9g %.9g %.9g\n"
    sub w24, w24, #1
    b 1b
.zerofill __DATA,__bss,border_on,4,2
.zerofill __DATA,__bss,border_boxes,48*8,3
.zerofill __DATA,__bss,border_fp,FP_SIZE,4
c_rtick: ; N: ticks of riding as remote.s has them, without a server
    IARG w24, 0
    mov w25, #0
1:  cbz w24, 2f
    mov x0, x20
    CKCALL _ride_tick
    mov w25, w0
    bl _play_tick_entities
    mov x0, x20
    CKCALL _ride_seat
    sub w24, w24, #1
    b 1b
2:  str x25, [sp]
    SAY "rides %ld\n"
    b Lok
c_ride: ; vehicle, driven, paddles of play.s; id, jump bar in 1/1000, there is one, busy hands; then who sits on what
    ADR x9, _play_me
    ldrsw x10, [x9, #124]           ; PM_VEHICLE, PM_DRIVING, PM_PADDLES
    ldrsw x11, [x9, #128]
    ldrsw x12, [x9, #132]
    stp x10, x11, [sp]
    ADR x9, _veh_ride
    ldrsw x10, [x9]                 ; VR_ID
    stp x12, x10, [sp, #16]
    ldr s0, [x9, #16]               ; VR_JUMP
    mov w10, #1000
    scvtf s1, w10
    fmul s0, s0, s1
    fcvtas x10, s0
    ldrsw x11, [x9, #20]            ; VR_JUMPS
    ldrsw x12, [x9, #32]            ; VR_BUSY
    stp x10, x11, [sp, #32]
    str x12, [sp, #48]
    SAY "ride %ld %ld %ld %ld %ld %ld %ld\n"
    adrp x24, _ride_list@PAGE
    ldr x24, [x24, _ride_list@PAGEOFF]
1:  cbz x24, Lok
    ldrsw x9, [x24, #8]
    ldrsw x10, [x24, #12]
    stp x9, x10, [sp]
    SAY "sits %ld %ld\n"
    ldr x24, [x24]
    b 1b
c_hearts: ; of the mount, in 1/1000: health, most
    ADR x9, _veh_ride
    ldp s0, s1, [x9, #8]            ; VR_HEALTH, VR_MAXHP
    mov w10, #1000
    scvtf s2, w10
    fmul s0, s0, s2
    fmul s1, s1, s2
    fcvtas x10, s0
    fcvtas x11, s1
    stp x10, x11, [sp]
    SAY "hearts %ld %ld\n"
    b Lok
c_where: ; ID: place, yaw, pitch, body, motion
    IARG w0, 0
    bl _play_ent
    cbz x0, Lfailed
    ldp q0, q1, [x0, #EN_POS]
    stp q0, q1, [sp]
    ldr s2, [x0, #EN_YAW]
    fcvt d2, s2
    str d2, [sp, #24]
    ldr s2, [x0, #EN_PITCH]
    fcvt d2, s2
    ldr s3, [x0, #EN_BODYYAW]
    fcvt d3, s3
    stp d2, d3, [sp, #32]
    ldr q0, [x0, #EN_VEL]
    ldr d1, [x0, #EN_VEL+16]
    str q0, [sp, #48]
    str d1, [sp, #64]
    SAY "where %.6f %.6f %.6f %.4f %.4f %.4f %.6f %.6f %.6f\n"
    b Lok
c_packet: ; ID HEX: as if the server had sent it, without a server
    IARG w22, 0
    ADR x0, rest
    mov w1, #' '
    bl _strchr
    mov x25, #0
    cbz x0, 2f
    add x23, x0, #1
    ADR x26, bytes
1:  ldrb w9, [x23], #1
    cbz w9, 2f
    ldrb w10, [x23], #1
    sub w9, w9, #'0'
    sub w10, w10, #'0'
    cmp w9, #9
    sub w11, w9, #('a' - '0' - 10)
    csel w9, w11, w9, hi
    cmp w10, #9
    sub w11, w10, #('a' - '0' - 10)
    csel w10, w11, w10, hi
    orr w9, w10, w9, lsl #4
    strb w9, [x26, x25]
    add x25, x25, #1
    b 1b
2:  ADR x10, _rm_active
    ldr w26, [x10]
    mov w9, #1
    str w9, [x10]
    mov w0, w22
    ADR x1, bytes
    mov x2, x25
    bl _play_packet
    ADR x10, _rm_active
    str w26, [x10]
    sxtw x0, w0
    str x0, [sp]
    SAY "packet %ld\n"
    b Lok
c_names: ; what _rm_name says and what the pose did
    ADR x10, _rm_active
    ldr w26, [x10]
    mov w9, #1
    str w9, [x10]
    ADR x0, _lvl_main
    ADR x1, one_name
    mov x2, #0
    bl _ent_each
    ADR x10, _rm_active
    str w26, [x10]
    b Lok
c_ends: ; NAME: whether using that item ends the click, on foot and while gliding
    ADR x0, home+512
    bl _item_find
    mov w22, w0
    tbnz w0, #31, Lfailed
    mov w1, #0
    CKCALL _rm_ends_click
    mov w23, w0
    mov w0, w22
    mov w1, #1 << 27
    CKCALL _rm_ends_click
    sxtw x0, w0
    sxtw x23, w23
    stp x23, x0, [sp]
    SAY "ends %ld %ld\n"
    b Lok
c_type: ; NAME: an entity type's id
    ADR x0, home+512
    bl _ent_find
    sxtw x0, w0
    str x0, [sp]
    SAY "type %ld\n"
    b Lok
c_tagquads: ; of the last picture: names through walls, everything else of entities
    ADR x9, frame
    ldr w10, [x9, #FP_TAGQUADS]
    ldr w11, [x9, #FP_FLATQUADS]
    ldr w12, [x9, #FP_ENTQUADS]
    stp x10, x11, [sp]
    str x12, [sp, #16]
    SAY "tagquads %ld flat %ld ent %ld\n"
    b Lok
c_map: ; NUMBER: what maps.s knows: scale, flags, how many decorations, a sum of the pixels, then each decoration, then FILE of pixels
    IARG w0, 0
    bl _maps_get
    mov x26, x0
    cbz x0, 9f
    ldr x9, [x26, #MD_COLORS]
    mov w10, #0
    mov w11, #0
    mov w13, #1
1:  ldrb w12, [x9, x11]
    madd w10, w12, w13, w10         ; each byte counts by its place
    add w13, w13, #1
    add w11, w11, #1
    cmp w11, #16384
    b.lo 1b
    ldr w12, [x26, #MD_SCALE]
    ldr w13, [x26, #MD_FLAGS]
    ldr w14, [x26, #MD_NDECO]
    stp x12, x13, [sp]
    stp x14, x10, [sp, #16]
    SAY "map %d %d %d %u\n"
    mov w25, #0
2:  ldr w9, [x26, #MD_NDECO]
    cmp w25, w9
    b.hs 9f
    ldr x9, [x26, #MD_DECO]
    add x24, x9, x25, lsl #5
    ADR x10, bytes
    strb wzr, [x10]
    mov x0, x24
    ADR x1, map_nv
    bl _maps_name
    mov w23, w0
    cbz w0, 3f
    ADR x0, map_nv
    ADR x1, bytes
    mov x2, #200
    bl _nbtr_str
3:  ldrb w0, [x24, #DC_TYPE]
    bl _maps_sprite
    ldrsb x9, [x24, #DC_X]
    ldrsb x10, [x24, #DC_Z]
    ldrb w11, [x24, #DC_ROT]
    ADR x12, bytes
    stp x0, x9, [sp]
    stp x10, x11, [sp, #16]
    stp x23, x12, [sp, #32]
    SAY "deco %s %d %d %d %d %s\n"
    add w25, w25, #1
    b 2b
9:  b Lok
.zerofill __DATA,__bss,map_nv,48,3
c_grules: ; what the server said last: how many, then each. "grules 1" asks for them
    IARG w9, 0
    cbz w9, 1f
    ADR x9, _rm_rules_fn
    ADR x10, got_rules
    str x10, [x9]
    mov w0, #2
    bl _play_client_command
    b Lok
1:  ADR x9, rules_text
    str x9, [sp]
    SAY "%s\n"
    b Lok
got_rules: ; (pairs, count)
    ENTER 48
    mov x19, x0
    mov w20, w1
    ADR x21, rules_text
    strb wzr, [x21]
1:  cbz w20, 2f
    ldp x9, x10, [x19], #16
    stp x9, x10, [sp]
    mov x0, x21
    mov x1, #4096
    CSTR x2, "%s=%s;"
    bl _snprintf
    add x21, x21, w0, sxtw
    sub w20, w20, #1
    b 1b
2:  LEAVE
.zerofill __DATA,__bss,rules_text,65536,3
c_setrule: ; NAME VALUE, and a second one the game does not know
    ADR x9, text
    ADR x10, text2
    stp x9, x10, [sp]
    CSTR x9, "mymod:rule"
    CSTR x10, "1"
    stp x9, x10, [sp, #16]
    mov x0, sp
    mov w1, #2
    bl _play_rules_set
    b Lok
    .set PM_DIFF, 228               ; play.s
    .set PM_DIFFLOCK, 312
c_difficulty: ; N: ask for it, and for the lock when N is 3. Says what the server has
    IARG w0, 0
    tbnz w0, #31, 1f
    mov w23, w0
    bl _play_difficulty
    cmp w23, #3
    b.ne 1f
    bl _play_difficulty_lock
1:  ADR x9, _play_me
    ldr w10, [x9, #PM_DIFF]
    ldr w11, [x9, #PM_DIFFLOCK]
    stp x10, x11, [sp]
    SAY "difficulty %d %d\n"
    b Lok
c_leads: ; who holds each entity's lead: 0 nobody, -1 the player
    ADR x0, _lvl_main
    ADR x1, one_lead
    mov x2, #0
    bl _ent_each
    b Lok
one_lead:
    ENTER 16
    ldr w19, [x0, #EN_ID]
    bl _entm_leashed
    sxtw x0, w0
    stp x19, x0, [sp]
    SAY "lead %ld %ld\n"
    LEAVE
c_data: ; what entmodel.s finds in the entities: EN_DATA0 as i32[5], EN_TARGET as an entity id, EN_STACK
    ADR x0, _lvl_main
    ADR x1, one_data
    mov x2, #0
    bl _ent_each
    b Lok
one_data:
    ENTER 96
    mov x19, x0
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    ldr w9, [x19, #EN_TYPE]
    mov w10, #ET_SIZE
    umaddl x0, w9, w10, x0
    ldr w0, [x0, #ET_NAME]
    bl _pack_str
    mov x20, x0
    ldrsw x9, [x19, #EN_ID]
    stp x0, x9, [sp]
    add x10, x19, #EN_DATA0
.irp i, 0, 1, 2, 3, 4
    ldrsw x9, [x10, #\i*4]
    str x9, [sp, #16+\i*8]
.endr
    ldr x9, [x19, #EN_TARGET]
    cmp x9, #1
    b.ls 1f
    ldrsw x9, [x9, #EN_ID]
1:  ldr w10, [x19, #EN_FLAGS]
    stp x9, x10, [sp, #56]
    CSTR x21, "-"
    add x0, x19, #EN_STACK
    bl _item_empty
    cbnz w0, 2f
    ldr w0, [x19, #EN_STACK+SK_ITEM]
    bl _item_rec
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    mov x21, x0
2:  mov x0, x20
    CSTR x1, "minecraft:painting"
    bl _strcmp
    cbnz w0, 3f
    ldr x21, [x19, #EN_DATA0+16]
3:  str x21, [sp, #72]
    SAY "data %s %ld %ld %ld %ld %ld %ld %ld %ld %s\n"
    LEAVE
c_boxes: ; of item frames and paintings: id, box in 1/100000, 1 for a frame, the plain name of what is in it
    ADR x0, _lvl_main
    ADR x1, one_box
    mov x2, #0
    bl _ent_each
    b Lok
one_box:
    ENTER 336
    mov x19, x0
    add x1, sp, #80
    bl _ent_box
    ldrsw x9, [x19, #EN_ID]
    str x9, [sp]
    MOV32 w9, 100000
    scvtf d1, w9
.irp i, 0, 1, 2, 3, 4, 5
    ldr d0, [sp, #80+\i*8]
    fmul d0, d0, d1
    fcvtas x9, d0
    str x9, [sp, #8+\i*8]
.endr
    mov x0, x19
    bl _hang_framed
    mov w0, w0
    str x0, [sp, #56]
    add x0, x19, #EN_STACK
    add x1, sp, #136
    mov x2, #200
    bl _name_item
    add x9, sp, #136
    str x9, [sp, #64]
    SAY "box %ld %ld %ld %ld %ld %ld %ld %ld |%s\n"
    LEAVE
c_pick6: ; X Y Z D: the entity that a look from there finds, along down up north south west east, 3 blocks far; or 0
    ldp d0, d1, [x21]
    ldp d2, d3, [x21, #16]
    fcvtzs w22, d3
    stp d0, d1, [sp]
    str d2, [sp, #16]
    stp xzr, xzr, [sp, #24]
    stp xzr, xzr, [sp, #40]
    fmov d4, #1.0
    fmov d5, #-1.0
    tst w22, #1
    fcsel d4, d5, d4, eq
    lsr w9, w22, #1                 ; y z x
    mov w10, #0x021                 ; which of x y z that is
    lsl w9, w9, #2
    lsr w10, w10, w9
    and w10, w10, #3
    add x11, sp, #24
    str d4, [x11, w10, uxtw #3]
    fmov d0, #3.0
    ADR x0, _lvl_main
    mov x1, sp
    add x2, sp, #24
    add x3, sp, #48
    bl _combat_pick
    ldr x9, [sp, #48]
    cbz x9, 1f
    ldrsw x9, [x9, #EN_ID]
1:  str x9, [sp]
    SAY "pick6 %ld\n"
    b Lok
c_words: ; id, EN_AGE, EN_FLAGS, E_PF, width, height, eyes in 1/10000, then EN_DATA0 as i32[10]
    ADR x0, _lvl_main
    ADR x1, one_words
    mov x2, #0
    bl _ent_each
    b Lok
one_words:
    ENTER 144
    mov x19, x0
    ldrsw x9, [x19, #EN_ID]
    ldrsw x10, [x19, #EN_AGE]
    stp x9, x10, [sp]
    ldr w9, [x19, #EN_FLAGS]
    ldr w10, [x19, #EN_SIZE+56]     ; entity.s E_PF
    stp x9, x10, [sp, #16]
    mov w9, #10000
    scvtf s3, w9
    ldp s0, s1, [x19, #EN_WIDTH]
    fmul s0, s0, s3
    fmul s1, s1, s3
    fcvtas x9, s0
    fcvtas x10, s1
    stp x9, x10, [sp, #32]
    mov x0, x19
    bl _ent_eye_y
    ldr d1, [x19, #EN_POS+8]
    fsub d0, d0, d1
    mov w9, #10000
    scvtf d3, w9
    fmul d0, d0, d3
    fcvtas x9, d0
    str x9, [sp, #48]
    add x10, x19, #EN_DATA0
.irp i, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9
    ldrsw x9, [x10, #\i*4]
    str x9, [sp, #56+\i*8]
.endr
    SAY "words %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld\n"
    LEAVE
c_said: ; the last chat line since the call before; the first call begins to listen
    ADR x0, said
    str x0, [sp]
    SAY "said %s\n"
    ADR x0, said
    strb wzr, [x0]
    .comm _ui_link, 8, 3
    ADR x9, _ui_link
    ldr x10, [x9]
    ADR x11, said_hook
    cmp x10, x11
    b.eq 1f
    ADR x12, said_next
    str x10, [x12]
    str x11, [x9]
1:  b Lok
said_hook: ; what _ui_link is called with: w0 LQ_*, x1 cstr, w2, x3
    cmp w0, #2                      ; LQ_SAY
    b.ne 2f
    ADR x9, said
    mov x10, #0
1:  ldrb w11, [x1, x10]
    strb w11, [x9, x10]
    add x10, x10, #1
    cmp x10, #511
    b.hs 3f
    cbnz w11, 1b
3:  strb wzr, [x9, #511]
2:  ADR x9, said_next
    ldr x9, [x9]
    cbz x9, 4f
    br x9
4:  cmp w0, #2
    mov x0, #0                      ; nobody there: no links
    b.ne 5f
    mov x0, x1
    mov w1, w2
    b _ui_chat
5:  ret
c_error:
    ADR x0, _rm_error
    str x0, [sp]
    SAY "error %s\n"
    b Lok
c_extra: ; id, yaw, body yaw, head yaw, pitch in 1/1000, then EN_EXTRA as i32[20]
    ADR x0, _lvl_main
    ADR x1, one_extra
    mov x2, #0
    bl _ent_each
    b Lok
one_extra:
    ENTER 208
    mov x19, x0
    ldrsw x9, [x19, #EN_ID]
    str x9, [sp]
    mov w9, #1000
    scvtf s3, w9
.irp i, 1, 2, 3, 4
    .if \i == 1
    ldr s0, [x19, #EN_YAW]
    .elseif \i == 2
    ldr s0, [x19, #EN_BODYYAW]
    .elseif \i == 3
    ldr s0, [x19, #EN_HEADYAW]
    .else
    ldr s0, [x19, #EN_PITCH]
    .endif
    fmul s0, s0, s3
    fcvtas x9, s0
    str x9, [sp, #\i*8]
.endr
    add x10, x19, #EN_EXTRA
.irp i, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19
    ldrsw x9, [x10, #\i*4]
    str x9, [sp, #40+\i*8]
.endr
    SAY "extra %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld\n"
    LEAVE
c_disp: ; displays at the end of the tick, seen by a camera with yaw and pitch 0: id, kind, bright, state, context, line
    ; width, background, opacity, flags, glow, stack item, stack count, then in 1/10000 the place, the matrix by columns,
    ; shadow radius, shadow strength, range, width, height, then the text
    ADR x0, _lvl_main
    ADR x1, one_disp
    mov x2, #0
    bl _ent_each
    b Lok
one_disp:
    ENTER 512
    mov x19, x0
    add x1, sp, #320
    fmov s0, #1.0
    movi d1, #0
    movi d2, #0
    bl _disp_shown
    cbz w0, 9f
    add x20, sp, #320
    ldrsw x9, [x19, #EN_ID]
    str x9, [sp]
    mov x11, #8
.irp f, DSH_KIND, DSH_BRIGHT, DSH_STATE, DSH_CTX, DSH_LINEW, DSH_BACK, DSH_OPAC, DSH_FLAGS, DSH_GLOW
    ldrsw x9, [x20, #\f]
    str x9, [sp, x11]
    add x11, x11, #8
.endr
    ldrsw x9, [x19, #EN_STACK]
    ldrsw x10, [x19, #EN_STACK+4]
    stp x9, x10, [sp, #80]
    mov w9, #10000
    scvtf d3, w9
    mov x11, #96
.irp i, 0, 8, 16
    ldr d0, [x20, #DSH_POS+\i]
    fmul d0, d0, d3
    fcvtas x9, d0
    str x9, [sp, x11]
    add x11, x11, #8
.endr
.irp f, 0, 4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44, 48, 52, 56, 60, DSH_SRAD, DSH_SSTR, DSH_RANGE, DSH_WIDTH, DSH_HEIGHT
    ldr s0, [x20, #\f]
    fcvt d0, s0
    fmul d0, d0, d3
    fcvtas x9, d0
    str x9, [sp, x11]
    add x11, x11, #8
.endr
    CSTR x9, "-"
    ldr x10, [x20, #DSH_TEXT]
    cbz x10, 1f
    ldr x9, [x10]
1:  str x9, [sp, x11]
    SAY "disp %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %s\n"
9:  LEAVE
one_name:
    ENTER 64
    mov x19, x0
    bl _rm_name
    mov x20, x0
    mov w21, w1
    mov x22, x2
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    ldr w9, [x19, #EN_TYPE]
    mov w10, #ET_SIZE
    umaddl x0, w9, w10, x0
    ldr w0, [x0, #ET_NAME]
    bl _pack_str
    CSTR x9, "-"
    cmp x20, #0
    csel x20, x20, x9, ne
    cmp x22, #0
    csel x22, x22, x9, ne
    stp x0, x21, [sp]
    ldr s0, [x19, #EN_HEIGHT]
    fcvt d0, s0
    ldr s1, [x19, #EN_DATA0+16]
    fcvt d1, s1
    stp d0, d1, [sp, #16]
    ldr w9, [x19, #EN_FLAGS]
    str x9, [sp, #32]
    stp x20, x22, [sp, #40]
    SAY "name %s %ld %.3f %.2f %lu|%s|%s\n"
    LEAVE
c_ents:
    ADR x0, _lvl_main
    ADR x1, one_ent
    mov x2, #0
    bl _ent_each
    b Lok
one_ent:
    ENTER 48
    mov x19, x0
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    ldr w9, [x19, #EN_TYPE]
    mov w10, #ET_SIZE
    umaddl x0, w9, w10, x0
    ldr w0, [x0, #ET_NAME]
    bl _pack_str
    ldrsw x9, [x19, #EN_ID]
    stp x0, x9, [sp]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    stp d0, d1, [sp, #16]
    str d2, [sp, #32]
    SAY "ent %s %ld %.3f %.3f %.3f\n"
    LEAVE
; stack(w0 number, SK*)
stack:
    ENTER 32
    mov w19, w0
    mov x20, x1
    mov x0, x20
    bl _item_empty
    cbnz w0, 9f
    ldr w0, [x20, #SK_ITEM]
    bl _item_rec
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    ldrsw x9, [x20, #SK_COUNT]
    stp x19, x0, [sp]
    str x9, [sp, #16]
    SAY "slot %d %s %ld\n"
9:  LEAVE
; wire ITEM[COMPONENTS]: made as /give does it here, to the wire and back. Lines: as made, as it came back, and whether the
; creative form gives the same
.set IWA, 0                             ; SK: made here, with its wire bytes, back, back from the creative form
.set IWB, 32
.set IWC, 64
.set IWD, 96
.set IWW, 128                           ; WB: the plain form, the creative one, what the fuzz sends
.set IWX, 160
.set IWZ, 192
.set IWR, 224                           ; RB
.set IWN, 256                           ; NW
.set IWV, 288                           ; NV
c_attrs: ; the numbers attrwire.s hands out: _player_attr, _vit_attr 0 to 10, both reaches, mining without a tool
    mov w24, #0
1:  ADR x9, _player_attr
    ldr d0, [x9, w24, uxtw #3]
    str d0, [sp]
    SAY "%.9g "
    add w24, w24, #1
    cmp w24, #9
    b.lo 1b
    mov w24, #0
2:  ADR x0, _sv_vit
    mov w1, w24
    bl _vit_attr
    str d0, [sp]
    SAY "%.9g "
    add w24, w24, #1
    cmp w24, #11
    b.lo 2b
    mov x0, x20
    bl _combat_reach
    str d0, [sp]
    mov x0, x20
    bl _combat_block_reach
    str d0, [sp, #8]
    ADR x9, _mine_server
    ldp s0, s1, [x9]
    ldr s2, [x9, #8]
    fcvt d0, s0
    fcvt d1, s1
    fcvt d2, s2
    stp d0, d1, [sp, #16]
    str d2, [sp, #32]
    SAY "%.9g %.9g %.9g %.9g %.9g\n"
    b Lok
c_cool: ; SLOT: what is left of the cooldown of the item there, 1 to 0
    IARG w9, 0
    ADR x0, _sv_inv
    add x0, x0, x9, lsl #5
    movi d0, #0
    bl _iu_cooldown
    fcvt d0, s0
    str d0, [sp]
    SAY "%.6f\n"
    b Lok
c_wire:
    ADR x26, iw
    ADR x9, _iw_dropped
    str wzr, [x9]
    mov w25, #4
    mov x24, x26
1:  mov x0, x24
    bl _item_clear
    add x24, x24, #SK_SIZE
    subs w25, w25, #1
    b.ne 1b
    ADR x0, rest
    mov w1, #'['
    bl _strchr
    mov x25, x0
    cbz x0, 2f
    add x0, x26, #IWN
    bl _nbtw_init
    mov x0, x25
    add x1, x26, #IWN
    bl _snbt_comps
    cbz w0, Lfailed
    strb wzr, [x25]
2:  ADR x0, rest
    bl _item_find
    tbnz w0, #31, Lfailed
    mov w1, w0
    mov x0, x26
    mov w2, #3
    bl _item_set
    cbz x25, 3f
    add x0, x26, #IWV
    ldp x1, x2, [x26, #IWN]
    bl _nbtr_root
    cbz w0, Lfailed
    mov x0, x26
    add x1, x26, #IWV
    bl _item_comp_set
    add x0, x26, #IWN
    bl _nbtw_free
3:  mov x24, x26
    bl hexsay
    add x0, x26, #IWB
    mov x1, x26
    bl _item_copy
    add x0, x26, #IWB
    CKCALL _iw_net
    add x0, x26, #IWW
    bl _nw_reset
    add x0, x26, #IWW
    add x1, x26, #IWB
    bl _nw_slot
    add x0, x26, #IWX
    bl _nw_reset
    add x0, x26, #IWX
    add x1, x26, #IWB
    bl _nw_slot_delim
    add x0, x26, #IWR
    ldp x1, x2, [x26, #IWW]
    bl _nb_init
    add x0, x26, #IWR
    add x1, x26, #IWC
    bl _nb_slot
    add x0, x26, #IWR
    bl _nb_done
    mov w27, w0                         ; 0: understood to its last byte
    add x0, x26, #IWC
    CKCALL _iw_item
    add x24, x26, #IWC
    bl hexsay
    add x0, x26, #IWR
    ldp x1, x2, [x26, #IWX]
    bl _nb_init
    add x0, x26, #IWR
    add x1, x26, #IWD
    bl _nb_slot_delim
    add x0, x26, #IWR
    bl _nb_done
    orr w27, w27, w0
    add x0, x26, #IWD
    CKCALL _iw_item
    add x0, x26, #IWC
    add x1, x26, #IWD
    bl _item_same
    ldr x9, [x26, #IWW+8]
    sxtw x27, w27
    sxtw x0, w0
    stp x27, x0, [sp]
    str x9, [sp, #16]
    SAY "read %ld creative %ld bytes %ld\n"
    b Lok
hexsay:                                 ; the saved components of SK x24
    ENTER 16
    ldr x24, [x24, #SK_COMP]
    ADR x9, _iw_dropped
    ldr w9, [x9]
    str x9, [sp]
    SAY "dropped %d "
    cbz x24, 2f
    ldr w25, [x24, #CM_LEN]
    add x24, x24, #CM_BYTES
1:  cbz w25, 2f
    sub w25, w25, #1
    ldrb w9, [x24], #1
    str x9, [sp]
    SAY "%02x"
    b 1b
2:  SAY "\n"
    LEAVE
; fuzz N: the last stack of "wire" N times with some of its bytes changed or cut off. Whatever is left must be sound NBT, and
; must go to the wire again
c_fuzz:
    IARG w25, 0
    ADR x26, iw
    ADR x9, _iw_dropped
    str wzr, [x9]
    mov w27, #0                         ; read as a stack
    mov w28, #0                         ; unsound
1:  cbz w25, 9f
    sub w25, w25, #1
    add x0, x26, #IWZ
    bl _nw_reset
    add x0, x26, #IWZ
    ldp x1, x2, [x26, #IWW]
    bl _nw_bytes
    mov w24, #3
2:  bl _arc4random
    mov w23, w0
    ldr x1, [x26, #IWW+8]
    subs w1, w1, #2                     ; the count and the item stay
    b.ls 9f
    udiv w9, w23, w1
    msub w9, w9, w1, w23
    add w9, w9, #2
    ldr x10, [x26, #IWZ]
    lsr w11, w23, #24
    tst w11, #1                         ; a small number or any
    and w12, w11, #15
    csel w11, w11, w12, ne
    strb w11, [x10, w9, uxtw]
    tst w23, #0x60000
    b.eq 3f
    subs w24, w24, #1
    b.ne 2b
3:  add x0, x26, #IWR
    ldp x1, x2, [x26, #IWZ]
    bl _nb_init
    add x0, x26, #IWC
    bl _item_clear
    add x0, x26, #IWR
    add x1, x26, #IWC
    bl _nb_slot
    cbz w0, 1b
    add w27, w27, #1
    add x0, x26, #IWC
    bl _iw_item
    ldr x9, [x26, #IWC+SK_COMP]
    cbz x9, 1b
    add x0, x26, #IWV
    add x1, x9, #CM_BYTES
    ldr w2, [x9, #CM_LEN]
    bl _nbtr_root
    cbz w0, 8f
    add x0, x26, #IWB                   ; without the bytes of the server
    bl _item_clear
    ldp w1, w2, [x26, #IWC]
    add x0, x26, #IWB
    bl _item_set
    add x0, x26, #IWB
    add x1, x26, #IWV
    bl _item_comp_set
    add x0, x26, #IWB
    bl _iw_net
    b 1b
8:  add w28, w28, #1
    cmp w28, #1                         ; the first one to look at
    b.ne 1b
    add x24, x26, #IWC
    bl hexsay
    b 1b
9:  sxtw x27, w27
    sxtw x28, w28
    stp x27, x28, [sp]
    ADR x9, _iw_dropped
    ldr w9, [x9]
    str x9, [sp, #16]
    SAY "read %ld unsound %ld dropped %d\n"
    b Lok
c_blob:                                 ; blob SLOT: the saved components of a slot, and what itemwire.s left out so far
    IARG w9, 0
    ADR x24, _sv_inv
    sxtw x9, w9
    add x24, x24, x9, lsl #5
    bl hexsay
    b Lok
c_inv:
    ADR x24, _sv_inv
    mov w25, #0
1:  mov w0, w25
    mov x1, x24
    bl stack
    add x24, x24, #SK_SIZE
    add w25, w25, #1
    cmp w25, #IV_N
    b.lo 1b
    ADR x9, _sv_vit
    ldr s0, [x9, #VT_HEALTH]
    fcvt d0, s0
    str d0, [sp]
    ldrsw x10, [x9, #VT_FOOD]
    ldr w11, [x20, #PL_SLOT]
    stp x10, x11, [sp, #8]
    ADR x9, _sv_dead
    ldr w9, [x9]
    str x9, [sp, #24]
    SAY "health %.2f food %ld selected %d dead %d\n"
    b Lok
c_menu:
    bl _ui_top
    mov w9, w0
    ADR x24, _sv_menu
    ADR x10, _sv_open
    ldr w10, [x10]
    ldp w11, w12, [x24, #MN_KIND]
    stp x9, x10, [sp]
    stp x11, x12, [sp, #16]
    mov w23, w10
    SAY "screen %d open %d kind %d id %d\n"
    cbz w23, Lok
    mov w25, #0
1:  ldr w9, [x24, #MN_NSLOTS]
    cmp w25, w9
    b.hs 2f
    add x9, x24, #MN_SLOTS
    add x9, x9, x25, lsl #4
    ldr x1, [x9]
    mov w0, w25
    bl stack
    add w25, w25, #1
    b 1b
2:  mov w0, #999
    add x1, x24, #MN_CARRIED
    bl stack
    b Lok
c_hit:
    ldr w9, [x19, #S_HAVEHT]
    cbz w9, Lfailed
    ADR x9, ht
    ldpsw x10, x11, [x9]
    ldpsw x12, x13, [x9, #8]
    stp x10, x11, [sp]
    stp x12, x13, [sp, #16]
    SAY "hit %ld %ld %ld face %ld\n"
    b Lok
c_clock:
    ADR x9, _lvl_main
    ldp x10, x11, [x9, #LVL_TIME]
    ldp w12, w13, [x9]
    ldp w14, w15, [x9, #LVL_DIM]
    stp x10, x11, [sp]
    sxtw x12, w12
    stp x12, x13, [sp, #16]
    stp x14, x15, [sp, #32]
    ldrsw x10, [x9, #LVL_DMINY]     ; the dimension's own; miny and height are the store's
    ldrsw x11, [x9, #LVL_DHEIGHT]
    stp x10, x11, [sp, #56]
    ldr w9, [x9, #LVL_FLAGS]
    str x9, [sp, #48]
    SAY "time %ld day %ld miny %ld height %ld dim %ld auth %ld flags %ld low %ld high %ld\n"
    b Lok
c_gm: ; mode, the one before, flying, whether it may change, the watched entity, play.s's camera or 0 for the player
    ldr w9, [x20, #PL_MODE]
    ADR x10, _gm_prev
    ldrsw x10, [x10]
    stp x9, x10, [sp]
    ldr w9, [x20, #PL_FLAGS]
    ubfx x9, x9, #1, #1
    str x9, [sp, #16]
    bl _gm_allowed
    ADR x10, _gm_cam
    ldr w10, [x10]
    stp x0, x10, [sp, #24]
    ADR x9, _play_me
    ldr w10, [x9]                   ; PM_ID
    ldr w11, [x9, #196]             ; PM_CAMERA
    cmp w10, w11
    csel w11, wzr, w11, eq
    str x11, [sp, #40]
    SAY "gm %ld %ld flies %ld may %ld watches %ld camera %ld\n"
    b Lok
c_ask: ; MODE: as the F3+F4 switcher does
    IARG w0, 0
    CKCALL _gm_request
    b Lok
c_goto: ; NAME: as the spectator's menu does
    ADR x0, going
    ADR x1, home+512
    CKCALL _play_info_each
    b Lok
going: ; (ctx name, PI*)
    ENTER
    mov x19, x1
    add x0, x1, #24                 ; PI_NAME
    ADR x1, home+512
    bl _strcmp
    cbnz w0, 1f
    add x1, x19, #8                 ; PI_UUID
    mov w0, #1
    ADR x9, _gm_remote_fn
    ldr x9, [x9]
    cbz x9, 1f
    blr x9
1:  LEAVE
c_camera: ; the camera's tick
    CKCALL _gm_tick
    b Lok
c_gate: ; X Y Z: whether there is a block entity, and how long a gateway shows its beam yet
    IARG w1, 0
    IARG w2, 1
    IARG w3, 2
    ADR x0, _lvl_main
    CKCALL _lvl_be
    cmp x0, #0
    cset w9, ne
    str x9, [sp]
    mov x10, #0
    cbz x0, 1f
    ldrsw x10, [x0, #BE_DATA+8]     ; GW_COOL of beams.s
1:  str x10, [sp, #8]
    SAY "gate %ld %ld\n"
    b Lok
c_made: ; NAME: how many particles of this type were made since the call before; the first call starts them
    ADR x20, made_on
    ldr w9, [x20]
    cbnz w9, 1f
    mov w9, #1
    str w9, [x20]
    bl _pt_init
1:  bl _pt_clear
    CSTR x0, "minecraft:particle_type"
    ADR x1, home+512
    bl _reg_find
    sxtw x9, w0
    str x9, [sp, #8]                ; and its id
    bl _pt_type
    mov w10, #0
    tbnz w0, #31, 2f
    ADR x9, _pt_made
    ldr w10, [x9, w0, uxtw #2]
    str wzr, [x9, w0, uxtw #2]
2:  str x10, [sp]
    SAY "made %ld %ld\n"
    b Lok
.zerofill __DATA,__bss,made_on,4,2
c_heard: ; NAME: its id, and the last sound that came through _lvl_sound since the call before (-1 none)
    ADR x0, home+512
    bl _snd_find
    sxtw x0, w0
    ADR x9, last_sound
    ldrsw x10, [x9]
    mov w11, #-1
    str w11, [x9]
    stp x0, x10, [sp]
    ADR x9, hear
    ADR x10, _lvl_hooks
    str x9, [x10, #7*8]
    SAY "heard %ld %ld\n"
    b Lok
hear:
    ADR x9, last_sound
    str w1, [x9]
    ret
.section __DATA,__data
.p2align 2
last_sound: .long -1
.text
.p2align 2
c_body: ; glides, what play.s was told of it, height of the body, speed in 1/1000 blocks a tick, y of the speed
    ldr w9, [x20, #PL_FLAGS]
    ubfx x9, x9, #27, #1
    ADR x10, _play_me
    ldr w10, [x10, #120]            ; PM_GLIDING
    stp x9, x10, [sp]
    mov x0, x20
    bl _player_height
    mov w9, #1000
    scvtf s2, w9
    scvtf d3, w9
    fmul s0, s0, s2
    fcvtas x9, s0
    ldp d0, d1, [x20, #PL_VEL]
    ldr d2, [x20, #PL_VEL+16]
    fmul d4, d1, d3
    fcvtas x11, d4
    fmul d0, d0, d0
    fmadd d0, d1, d1, d0
    fmadd d0, d2, d2, d0
    fsqrt d0, d0
    fmul d0, d0, d3
    fcvtas x10, d0
    stp x9, x10, [sp, #16]
    str x11, [sp, #32]
    SAY "body %ld %ld %ld %ld %ld\n"
    b Lok
c_places: ; of the locator bar: how many, its clock
    ADR x9, _loc_n
    ldr w9, [x9]
    ADR x10, _loc_ticks
    ldr x10, [x10]
    stp x9, x10, [sp]
    SAY "places %ld %ld\n"
    b Lok
c_biomes: ; CX CZ: the smallest and the largest biome of its 256 columns
    IARG w0, 0
    IARG w1, 1
    bl _world_get_chunk
    cbz x0, Lfailed
    add x9, x0, #CH_BIOME
    mov w10, #256
    mov w11, #255
    mov w12, #0
1:  ldrb w13, [x9], #1
    cmp w13, w11
    csel w11, w13, w11, lo
    cmp w13, w12
    csel w12, w13, w12, hi
    subs w10, w10, #1
    b.ne 1b
    stp x11, x12, [sp]
    SAY "biomes %ld %ld\n"
    b Lok
c_biomeid: ; NAME: what CH_BIOME has for it on a server
    ADR x0, home+512
    bl _biome_find
    add w0, w0, #10                 ; BIOME_PACK
    b 1f
c_blockid: ; NAME, in the registry a server counts by
    CSTR x0, "minecraft:block"
    ADR x1, home+512
    bl _reg_find
    b 1f
c_angler: ; ID of a player: the id of their hook as _fish_of has it, 0 none
    IARG w0, 0
    bl _fish_of
    cbz x0, 1f
    ldr w0, [x0, #EN_ID]
1:  str x0, [sp]
    SAY "hook %ld\n"
    b Lok
c_itemid:
    ADR x0, home+512
    bl _item_find
1:  sxtw x0, w0
    str x0, [sp]
    SAY "id %ld\n"
    b Lok
c_rules: ; STATE: whether what slot 0 holds may break it, and be used on it, in the player's mode
    ADR x0, home+512
    bl _st_find
    mov w22, w0
    ADR x23, _sv_inv
    mov x0, x23
    mov w1, w22
    CKCALL _gm_can_break
    sxtw x24, w0
    mov x0, x23
    mov w1, w22
    CKCALL _gm_can_use_state
    sxtw x0, w0
    sxtw x22, w22
    stp x22, x24, [sp]
    str x0, [sp, #16]
    SAY "rules %ld break %ld use %ld\n"
    b Lok
c_spectate: ; a spectator's left button
    mov w9, #1
    str w9, [x19, #S_PRESSED]
    b Lok
c_mine:
    bl pick
    ldr w9, [x19, #S_HAVEHT]
    cbz w9, Lfailed
    bl hitstate
    str w0, [x19, #S_MINED]
    mov w9, #1
    str w9, [x19, #S_PRESSED]
    IARG w10, 0
    mov w9, #4
    stp w9, w10, [x19, #S_ACT]
    str wzr, [x19, #S_ENDED]
    b Lnone
c_use:
    bl pick
    ldr w9, [x19, #S_HAVEHT]
    ADR x0, ht
    cmp w9, #0
    csel x0, x0, xzr, ne
    CKCALL _rm_use
1:  str x0, [sp]
    SAY "did %d\n"
    b Lok
c_button: ; N: a button of the open menu; whether it was sent, and the choice shown
    mov w0, #UA_BUTTON
    IARG x1, 0
    mov x2, #0
    CKCALL _rm_station
    ADR x9, _work_wv
    ldrsw x9, [x9, #WV_SEL]
    stp x0, x9, [sp]
    SAY "button %d %ld\n"
    b Lok
c_wheel: ; SLOT DY: the wheel over that slot of the open menu
    ADR x0, _sv_menu
    IARG w1, 0
    ldr d1, [x21, #8]
    movi d0, #0
    CKCALL _bdl_scroll
    str x0, [sp]
    SAY "wheel %d\n"
    b Lok
c_useend:
    CKCALL _rm_use_end
    b Lok
c_attack:
    bl pick
    ldr w9, [x19, #S_HAVEHT]
    ADR x0, ht
    cmp w9, #0
    csel x0, x0, xzr, ne
    CKCALL _rm_attack
    b 1b
c_select:
    IARG w0, 0
    CKCALL _rm_select
    b Lok
c_drop:
    IARG w0, 0
    CKCALL _rm_drop
    b Lok
c_swap:
    CKCALL _rm_swap
    b Lok
c_pick:
    bl pick
    ADR x0, ht
    CKCALL _rm_pick
    b Lok
c_chat:
    ADR x0, home+512
    CKCALL _rm_chat
    b Lok
c_respawn:
    CKCALL _rm_respawn
    b Lok
c_openinv:
    CKCALL _rm_open_inventory
    cbz x0, Lfailed
    b Lok
c_click:
    IARG w0, 0
    IARG w1, 1
    IARG w2, 2
    CKCALL _rm_click
    sxtw x0, w0
    str x0, [sp]
    SAY "click %ld\n"
    b Lok
c_close: ; as Escape does
    bl _ui_back
    b Lok

; ---------------------------------------------------------------- the picture, after Lframe of main.s
render:
    ENTER 16
    ADR x20, pl
    ADR x21, frame
    ADR x22, mats
    ADR x23, planes
    mov x0, x21
    mov x1, #FP_SIZE
    bl _bzero
    fmov s0, #1.0
    bl _gm_frame
    ldp d0, d1, [x20, #PL_POS]
    ldr d2, [x20, #PL_POS+16]
    ldr s3, [x20, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    stp d0, d1, [x21, #FP_CAMX]
    str d2, [x21, #FP_CAMZ]
    ADR x0, _view_pl                ; view.s has no part in this: the camera is the eyes
    mov x1, x20
    mov x2, #PL_SIZE
    bl _memcpy
    add x0, x21, #FP_CAMX
    FS s2, 0x3f9c61aa
    bl _loc_camera                  ; as main.s
    mov x0, sp                      ; who we are: _skinui_frame's work, which would ask for skins too
    bl _net_uuid
    ldp x9, x10, [sp]
    rev x9, x9
    rev x10, x10
    ADR x11, _sv_hand
    stp x9, x10, [x11, #HS_UUID]
    FS s0, 0x3f9c61aa               ; 70 degrees
    FS s1, 0x3fe3bbbb               ; 854/480
    FS s2, 0x3d4ccccd
    FS s3, 0x44c00000
    mov x0, x22
    bl _mat_perspective
    add x0, x22, #64
    ldr s0, [x20, #PL_PITCH]
    ldr s1, [x20, #PL_YAW]
    bl _mat_view
    add x0, x21, #FP_VIEWPROJ
    mov x1, x22
    add x2, x22, #64
    bl _mat_mul
    add x0, x21, #FP_INVVP
    add x1, x21, #FP_VIEWPROJ
    bl _mat_inverse
    mov x0, x23
    add x1, x21, #FP_VIEWPROJ
    bl _frustum_extract
    ; noon
    FS s0, 0x3f40bfb1
    FS s1, 0x3f58dab9
    fmov s2, #1.0
    stp s0, s1, [x21, #FP_FOG]
    str s2, [x21, #FP_FOG+8]
    FS s0, 0x3ef0f0f1
    FS s1, 0x3f27a7a8
    stp s0, s1, [x21, #FP_SKYTOP]
    str s2, [x21, #FP_SKYTOP+8]
    str s2, [x21, #FP_SUNDIR+4]
    str s2, [x21, #FP_DAY]
    ADR x9, _rm_view
    ldr w9, [x9]
    cmp w9, #2
    mov w10, #2
    csel w9, w9, w10, hi
    lsl w9, w9, #4
    sub w9, w9, #8
    ucvtf s0, w9
    str s0, [x21, #FP_FOGEND]
    fmov s1, #0.75
    fmul s0, s0, s1
    str s0, [x21, #FP_FOGSTART]
    mov w0, #W
    mov w1, #H
    mov w2, #0
    mov w3, #0
    bl _cl_begin
    mov x0, x21
    mov x1, x23
    bl _stream_draws
    ADR x9, _cl_quads
    str x9, [x21, #FP_ENT]
    mov x0, x21
    mov x1, x20
    ADR x2, _lvl_main
    fmov s0, #1.0
    bl _cl_ents
    mov x0, x21
    fmov s0, #1.0
    mov x1, #0
    bl _cl_hud
    mov x0, x21
    bl _gfx_frame
    LEAVE

; ridewire.s, while a tree has it not (WEAKRIDE): these give way to the real ones
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                         ; the linker takes the first label of a section as a strong one, weak or not
.globl _ride_tick, _ride_seat
.weak_definition _ride_tick
.weak_definition _ride_seat
_ride_tick:
    mov w0, #0
    ret
_ride_seat:
    ret
; and border.s
.irp f, _bd_init, _bd_fields, _bd_distance, _bd_in, _bd_tick, _bd_frame
.globl \f
.weak_definition \f
\f: ret
.endr
; and fishing.s
.irp f, _fish_init, _fish_of
.globl \f
.weak_definition \f
\f:
    mov x0, #0
    ret
.endr
.section __DATA,__fallback
.p2align 3
    .quad 0
.globl _ride_list
.weak_definition _ride_list
_ride_list: .quad 0
.globl _gfx_border
.weak_definition _gfx_border
.p2align 4
_gfx_border: .space 352
