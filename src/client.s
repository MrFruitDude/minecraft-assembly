; What the player sees around the world: models and their textures, entities, chests, screens, HUD, options and
; key bindings. main.s calls it; the screens answer through the function given to _cl_init. Main thread.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "ui.inc"
.include "score.inc"

.set QUADS, 16384                   ; entity quads of one frame, the last 64 for what main appends
.set HUD_QUADS, 8192
.set CHEST_CHUNKS, 4                ; chests are drawn this many chunks away
.set BIND_COUNT, 30

; ctx of the entity walk
.set C_FP, 0
.set C_N, 8
.set C_PART, 12                     ; f32
.set C_LVL, 16
.set C_PL, 24
.set C_EMC, 32                      ; f32 yaw, pitch, sky, block, u32 nether
.set C_SIZE, 64

.globl _cl_quads, _cl_tab, _cl_models, _cl_clock
.comm _hr_on, 4, 2                  ; rthw.s
.comm _hr_self, 4, 2
.zerofill __DATA,__common,_cl_clock,8,3         ; ns: a script's clock for the screens, 0 = the real one
.zerofill __DATA,__common,_cl_quads,QUADS*4*EV_SIZE,6
.zerofill __DATA,__common,_cl_tab,4,2           ; 1 while the key of the player list is held
.zerofill __DATA,__common,_cl_models,4,2        ; 1 when the player's models are there
.zerofill __DATA,__bss,cl_hv,HUD_QUADS*4*HV_SIZE,6
.zerofill __DATA,__bss,cl_ctx,C_SIZE,4
.set HAND_QUADS, 512
.zerofill __DATA,__bss,cl_hand,HAND_QUADS*4*EV_SIZE,6
.zerofill __DATA,__bss,cl_binds,BIND_COUNT*4,2
.zerofill __DATA,__bss,cl_optpath,1088,3
.zerofill __DATA,__bss,cl_closing,4,2
.zerofill __DATA,__bss,cl_cause,512,3
.zerofill __DATA,__bss,cl_eo,24,3               ; EO: options of name tags and shadows, docs/PARITY-entmodel.md
.set PI_NAME, 24                                ; play.s

.section __TEXT,__const
; In the order of BI_* in contract.inc
bind_names:
    .asciz "key_key.forward"
    .asciz "key_key.back"
    .asciz "key_key.left"
    .asciz "key_key.right"
    .asciz "key_key.jump"
    .asciz "key_key.sneak"
    .asciz "key_key.sprint"
    .asciz "key_key.attack"
    .asciz "key_key.use"
    .asciz "key_key.pickItem"
    .asciz "key_key.drop"
    .asciz "key_key.inventory"
    .asciz "key_key.chat"
    .asciz "key_key.command"
    .asciz "key_key.swapOffhand"
    .asciz "key_key.toggleGui"
    .asciz "key_key.togglePerspective"
    .asciz "key_key.debug.overlay"
    .asciz "key_key.playerlist"
    .asciz "key_key.screenshot"
    .asciz "key_key.hotbar.1"
    .asciz "key_key.hotbar.2"
    .asciz "key_key.hotbar.3"
    .asciz "key_key.hotbar.4"
    .asciz "key_key.hotbar.5"
    .asciz "key_key.hotbar.6"
    .asciz "key_key.hotbar.7"
    .asciz "key_key.hotbar.8"
    .asciz "key_key.hotbar.9"
    .asciz "key_key.advancements"
.text
.p2align 2

; ---- start ----

; _cl_init(cstr data folder, UI_ACTION function): after _pack_open, _assets_open, _gfx_init and _sv_init,
; before the first chunk is meshed. Works without the player's assets, with plainer looks.
FN _cl_init
    ENTER 48
    mov x19, x0
    mov x20, x1
    ; Options
    bl _opt_new
    mov x21, x0
    str x19, [sp]
    ADR x0, cl_optpath
    mov x1, #1088
    CSTR x2, "%s/options.txt"
    bl _snprintf
    mov x0, x21
    ADR x1, cl_optpath
    bl _opt_load
    ADR x22, _ui
    str x21, [x22, #UI_OPT]
    ADR x23, bind_names
    ADR x24, cl_binds
    mov w25, #BIND_COUNT
4:  mov x0, x23
    bl _opt_find
    str w0, [x24], #4
    mov x0, x23
    bl _strlen
    add x23, x23, x0
    add x23, x23, #1
    subs w25, w25, #1
    b.ne 4b
    mov x0, x19                     ; the player's resource packs, before anything reads a picture
    mov x1, x21
    bl _rl_open
    bl _rl_models                   ; models, their tiles on the graphics card, the fluids
    cbnz w0, Lno_models
    ADR x9, _cl_models
    mov w10, #1
    str w10, [x9]
    ADR x0, _model_quads
    mov w1, #2
    bl _mesh_set_models
    bl _entm_init
    cbnz w0, Lno_models
    ADR x0, _model_item
    ADR x1, _model_quads
    ADR x2, _model_tint_rgb
    bl _entm_set_models
    ADR x0, _gui_item_query
    bl _entm_set_query
    ADR x0, Lname                   ; names of players and entities
    bl _entm_set_names
    ADR x0, Lmagic                  ; Dinnerbone, Grumm, jeb_
    bl _entm_set_magic
    ADR x0, Lsees
    bl _entm_set_sees
    ADR x0, _blk_piston_nth         ; blocks that pistons move
    ADR x1, _stream_pending
    ADR x2, _bc_tint
    bl _entm_set_pistons
    CSTR x0, "minecraft:glowing"    ; the outline of what glows
    bl _eff_find
    mov w21, w0
    CSTR x0, "minecraft:entity.illusioner.mirror_move"
    bl _snd_find
    mov w22, w0
    CSTR x0, "minecraft:particle_type"
    CSTR x1, "minecraft:cloud"
    bl _reg_find
    bl _pt_type
    ADR x9, cl_glow
    stp w21, w22, [x9]
    str w0, [x9, #8]
    ADR x0, Lglows
    bl _entm_set_glow
    ADR x0, Lpuff
    bl _entm_set_puff
Lno_models:
    bl _bc_init                     ; biome colours; without them the plains' everywhere
    ADR x22, _ui
    ; Screens
    str x20, [x22, #UI_ACTION]
    bl _gui_open
    bl _text_open
    bl _ui_open
    bl _lng_open                    ; the option "lang"
    ADR x9, _sv_inv
    ADR x10, _sv_vit
    stp x9, x10, [x22, #UI_INV]
    CSTR x9, "Player"               ; without an account
    ldr x10, [x22, #UI_NAME]
    cmp x10, #0
    csel x9, x9, x10, eq
    str x9, [x22, #UI_NAME]
    CSTR x9, "Minecraft in Assembly 26.4.1"
    str x9, [x22, #UI_VERSION]
    ADR x9, cl_cause
    str x9, [x22, #UI_CAUSE]
    fmov s0, #20.0
    str s0, [x22, #UI_MAXHP]
    bl _pku_open                    ; the list of resource packs
    fmov s0, #1.0
    str s0, [x22, #UI_ATTACK]
    fmov s0, #-1.0
    str s0, [x22, #UI_PROGRESS]
    ADR x9, _sv_menu_fn
    ADR x10, _cl_menu
    str x10, [x9]
    LEAVE

; _cl_opt_i(cstr name) -> x0, _cl_opt_d(cstr name) -> d0
FN _cl_opt_i
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _opt_find
    mov w1, w0
    ADR x9, _ui
    ldr x0, [x9, #UI_OPT]
    bl _opt_i
    ldp x29, x30, [sp], #16
    ret
FN _cl_opt_d
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _opt_find
    mov w1, w0
    ADR x9, _ui
    ldr x0, [x9, #UI_OPT]
    bl _opt_d
    ldp x29, x30, [sp], #16
    ret
; _cl_save_options() -> 0 or -1
FN _cl_save_options
    ADR x9, _ui
    ldr x0, [x9, #UI_OPT]
    ADR x1, cl_optpath
    b _opt_save

; ---- input ----

; _cl_bind(const IS*, w1 BI_*) -> w0 1 while it is held, w1 1 when it went down
FN _cl_bind
    ENTER 0
    mov x19, x0
    ADR x9, cl_binds
    ldr w1, [x9, w1, uxtw #2]
    ADR x9, _ui
    ldr x0, [x9, #UI_OPT]
    bl _opt_key
    mov w9, w0
    mov w0, #0
    mov w1, #0
    tbnz w9, #31, 9f
    cmp w9, #256
    b.hs 1f
    lsr w10, w9, #3
    and w9, w9, #7
    add x11, x19, #IS_KEYS
    ldrb w0, [x11, w10, uxtw]
    add x11, x19, #IS_PRESSED
    ldrb w1, [x11, w10, uxtw]
    b 2f
1:  and w9, w9, #31
    ldp w0, w1, [x19, #IS_BUTTONS]
2:  lsr w0, w0, w9
    lsr w1, w1, w9
    and w0, w0, #1
    and w1, w1, #1
9:  LEAVE

; _cl_begin(w0 width, w1 height in pixels, w2 mouse x, w3 mouse y): before events and drawing of a frame
FN _cl_begin
    ENTER 0
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    CSTR x0, "forceUnicodeFont"
    bl _cl_opt_i
    mov w23, w0
    CSTR x0, "guiScale"
    bl _cl_opt_i
    mov w2, w0
    mov w3, w23
    mov w0, w19
    mov w1, w20
    bl _gui_scale
    mov w23, w0
    bl _rt_time_ns
    ADR x9, _cl_clock
    ldr x9, [x9]
    cmp x9, #0
    csel x7, x9, x0, ne
    ADR x0, cl_hv
    mov w1, #HUD_QUADS
    mov w2, w19
    mov w3, w20
    mov w4, w23
    mov w5, w21
    mov w6, w22
    bl _gui_begin
    LEAVE

; _cl_events(IS*): what happened since the last poll goes to the open screen; what it does not take becomes
; IS_PRESSED, IS_BPRESSED and IS_SCROLL, so one key press never counts twice
; _cl_keep(): what the last _win_poll brought waits for the next _cl_events. Repeated keys are not kept, nor more than fit
.set KEPT, 512
.zerofill __DATA,__bss,cl_kept,KEPT*IE_SIZE,3
.zerofill __DATA,__bss,cl_nkept,4,2
.zerofill __DATA,__bss,cl_ikept,4,2         ; the next one to hand out
FN _cl_keep
    ENTER 32
    ADR x19, cl_nkept
    ADR x20, cl_kept
1:  mov x0, sp
    bl _win_event
    cbz w0, 9f
    ldr w9, [sp, #IE_TYPE]
    cmp w9, #IE_REPEAT
    b.eq 1b
    ldr w9, [x19]
    cmp w9, #KEPT
    b.hs 1b
    mov w10, #IE_SIZE
    umaddl x10, w9, w10, x20
    ldp x11, x12, [sp]
    ldr x13, [sp, #16]
    stp x11, x12, [x10]
    str x13, [x10, #16]
    add w9, w9, #1
    str w9, [x19]
    b 1b
9:  LEAVE

; Levent(IE *out) -> w0 1, or 0 when there are no more: the kept ones first. Leaf up to _win_event
Levent:
    ADR x9, cl_ikept
    ldr w10, [x9]
    ADR x11, cl_nkept
    ldr w12, [x11]
    cmp w10, w12
    b.hs 1f
    ADR x13, cl_kept
    mov w12, #IE_SIZE
    umaddl x13, w10, w12, x13
    add w10, w10, #1
    str w10, [x9]
    ldp x12, x14, [x13]
    ldr x15, [x13, #16]
    stp x12, x14, [x0]
    str x15, [x0, #16]
    mov w0, #1
    ret
1:  str wzr, [x9]
    str wzr, [x11]
    b _win_event

FN _cl_events
    ENTER 32
    mov x19, x0
    stp xzr, xzr, [x19, #IS_PRESSED]
    stp xzr, xzr, [x19, #IS_PRESSED+16]
    str wzr, [x19, #IS_BPRESSED]
    str wzr, [x19, #IS_SCROLL]
1:  mov x0, sp
    bl Levent
    cbz w0, 9f
    ldp w20, w21, [sp, #IE_TYPE]    ; type, code
    ldp w2, w3, [sp, #IE_MODS]      ; mods, x
    ldr w4, [sp, #IE_Y]
    cmp w20, #IE_REPEAT
    b.hi 2f
    mov w0, w21                     ; key down
    mov w1, w2
    bl _ui_key
    cbnz w0, 1b
    cmp w20, #IE_KEY
    b.ne 1b
    lsr w9, w21, #3
    add x10, x19, #IS_PRESSED
    and w11, w21, #7
    mov w12, #1
    lsl w12, w12, w11
    ldrb w11, [x10, w9, uxtw]
    orr w11, w11, w12
    strb w11, [x10, w9, uxtw]
    b 1b
2:  cmp w20, #IE_CHAR
    b.ne 3f
    mov w0, w21
    bl _ui_char
    b 1b
3:  cmp w20, #IE_DOWN
    b.lo 1b                         ; key up
    cmp w20, #IE_SCROLL
    b.eq 4f
    mov w0, w21                     ; mouse button
    cmp w20, #IE_DOWN
    cset w1, eq
    bl _ui_mouse
    cbnz w0, 1b
    cmp w20, #IE_DOWN
    b.ne 1b
    mov w9, #1
    lsl w9, w9, w21
    ldr w10, [x19, #IS_BPRESSED]
    orr w10, w10, w9
    str w10, [x19, #IS_BPRESSED]
    b 1b
4:  ldr s0, [sp, #IE_LINES]
    bl _ui_scroll
    cbnz w0, 1b
    ldr s0, [sp, #IE_LINES]
    ldr s1, [x19, #IS_SCROLL]
    fadd s0, s0, s1
    str s0, [x19, #IS_SCROLL]
    b 1b
9:  LEAVE

; ---- menus and death ----

; _cl_menu(MN* or 0, cstr translation key of its title or 0): _sv_menu_fn. A menu of the game opened or closed
FN _cl_menu
    ENTER 0
    mov x19, x0
    mov x20, x1
    cbz x0, 5f
    cbz x1, 1f
    mov x0, x20
    bl _gui_tr
    mov x20, x0
1:  mov x0, x19
    mov x1, x20
    bl _ui_container
    b 9f
5:  ADR x9, cl_closing
    ldr w9, [x9]
    cbnz w9, 9f
    bl _ui_top
    cmp w0, #SC_CONTAINER
    ccmp w0, #SC_CREATIVE, #4, ne
    b.eq 51f
    bl _ui_reading                  ; a lectern's book, also behind a question about a link in it
    cbz w0, 9f
51: ADR x9, cl_closing
    mov w10, #1
    str w10, [x9]
    mov w0, #0
    bl _ui_only
    ADR x9, cl_closing
    str wzr, [x9]
9:  LEAVE

; _cl_closed(): UA_CLOSED, the container screen is gone
FN _cl_closed
    ENTER 0
    ADR x19, cl_closing
    ldr w20, [x19]
    mov w9, #1
    str w9, [x19]
    bl _sv_close
    str w20, [x19]
    LEAVE

; Ldeathrule -> w0 the game rule showDeathMessages
Ldeathrule:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    CSTR x0, "show_death_messages"
    bl _rule_find
    mov w9, #1
    tbnz w0, #31, 1f
    ADR x9, _sv_rules
    ldr w9, [x9, w0, uxtw #2]
1:  cmp w9, #0
    cset w0, ne
    ldp x29, x30, [sp], #16
    ret

; _cl_told(cstr): how a pet of the player died, for _dm_say_fn: TamableAnimal.die
FN _cl_told
    ENTER
    mov x19, x0
    bl Ldeathrule
    cbz w0, 9f
    mov x0, x19
    mov w1, #1
    bl _ui_chat
9:  LEAVE

; _cl_death(): shows why the player died and the way back
FN _cl_death
    ENTER
    ADR x19, cl_cause
    strb wzr, [x19]
    bl _dm_known
    cbz w0, 2f                      ; opened with a dead player: no line, and nothing in the chat
    ADR x0, _sb_me
    ADR x9, _ui
    ldr x1, [x9, #UI_NAME]
    bl _sb_name                     ; in the style of its team
    mov x2, x0
    mov x0, x19
    mov x1, #512
    bl _dm_message
    bl Ldeathrule
    cbnz w0, 1f
    strb wzr, [x19]                 ; ServerPlayer.die: an empty line without the rule
    b 2f
1:  ADR x0, _sb_me                  ; the chat asks the team who may hear of it, the screen does not
    mov x1, x0
    bl _sb_hears_death
    cbz w0, 2f
    mov x0, x19
    mov w1, #1
    bl _dm_say                      ; with its colors and links
    cbnz w0, 2f
    mov x0, x19
    mov w1, #1
    bl _ui_chat
2:
    mov w0, #0
    bl _ui_only
    mov w0, #SC_DEATH
    bl _ui_show
    LEAVE

; ---- the tick ----

; _cl_tick(const PL*, w1 tick)
FN _cl_tick
    ENTER 16
    mov x19, x0
    mov w20, w1
    bl _entm_be_tick
    mov x0, x19
    bl _view_tick                   ; the player's own body
    ADR x21, _ui
    str w20, [x21, #UI_TICK]
    mov w22, #UF_WORLD
    ldr w9, [x19, #PL_MODE]
    cmp w9, #GM_CREATIVE
    b.ne 1f
    orr w22, w22, #UF_CREATIVE
1:  cmp w9, #GM_ADVENTURE
    b.lt 11f
    orr w22, w22, #UF_NOBUILD
    b.eq 11f
    orr w22, w22, #UF_SPECTATOR
11: ldr w9, [x19, #PL_FLAGS]
    tst w9, #PF_EYEWATER
    b.eq 2f
    orr w22, w22, #UF_WATER
2:  ldr w9, [x21, #UI_FLAGS]
    mov w10, #(UF_NOHUD | UF_SERVER | UF_HARDCORE | UF_OP | UF_THIRD | UF_NOCROSS)
    and w9, w9, w10
    orr w22, w22, w9
    str w22, [x21, #UI_FLAGS]
    ADR x0, _sv_vit
    mov w1, #8                      ; armor
    bl _vit_attr
    fcvtms w9, d0
    str w9, [x21, #UI_ARMOR]
    ADR x0, _sv_vit
    mov w1, #3                      ; max health
    bl _vit_attr
    fcvt s0, d0
    str s0, [x21, #UI_MAXHP]
    bl _ui_tick
    mov x0, x19
    bl _ov_tick                     ; vignette, portal, nausea
    ADR x9, _cl_models
    ldr w9, [x9]
    cbz w9, 9f
    mov w0, w20
    ADR x1, Lanim
    mov x2, #0
    bl _model_animate
9:  LEAVE
; Lanim(ctx, w1 id, x2 rgba, w3 side): a tile has a new picture
Lanim:
    ENTER 0
    mov w19, w1
    mov x20, x2
    mov w21, w3
    bl _tiles_update
    mov x0, #0
    mov w1, w19
    mov x2, x20
    mov w3, w21
    bl _gui_anim
    LEAVE

; ---- entities ----

; _cl_ents(FP*, const PL*, LVL*, s0 partial tick): entities and chests into _cl_quads, FP_ENT and FP_ENTQUADS.
; What FP_ENT holds already comes first. After the camera is set.
FN _cl_ents
    ENTER 16
    ADR x19, cl_ctx
    str x0, [x19, #C_FP]
    str s0, [x19, #C_PART]
    stp x2, x1, [x19, #C_LVL]
    ADR x9, _view_pl                ; as the camera looks
    ldp s0, s1, [x9, #PL_YAW]
    stp s0, s1, [x19, #C_EMC]
    ldr w9, [x2, #LVL_FLAGS]
    ubfx w9, w9, #3, #1             ; the Nether's light on models, a server's dimension may have it too
    str w9, [x19, #C_EMC+16]
    ldr w2, [x0, #FP_ENTQUADS]
    ldr x1, [x0, #FP_ENT]
    ADR x20, _cl_quads
    str x20, [x0, #FP_ENT]
    str w2, [x19, #C_N]
    cbz w2, 1f
    lsl x2, x2, #7
    mov x0, x20
    bl _memcpy
1:  ADR x9, _cl_models
    ldr w9, [x9]
    cbz w9, 9f
    bl Ltags
    bl Lsight
    ADR x9, _hr_on
    ldr w9, [x9]
    cbz w9, 2f
    bl Lself_rays
2:
    ldr x0, [x19, #C_LVL]
    ADR x1, Lent
    mov x2, x19
    bl _ent_each
    ldr s0, [x19, #C_PART]
    bl _view_body
    cbz x0, 1f
    mov x20, x0
    mov x1, x0
    bl Lself
1:  ; Chests, signs and bells
    ldr x9, [x19, #C_FP]
    ldr d0, [x9, #FP_CAMX]
    ldr d1, [x9, #FP_CAMZ]
    fcvtms w21, d0
    fcvtms w22, d1
    asr w21, w21, #4
    asr w22, w22, #4
    mov w23, #0
2:  mov w9, #(2*CHEST_CHUNKS + 1)
    udiv w10, w23, w9
    msub w11, w10, w9, w23
    add w0, w21, w11
    sub w0, w0, #CHEST_CHUNKS
    add w1, w22, w10
    sub w1, w1, #CHEST_CHUNKS
    bl _world_get_chunk
    cbz x0, 5f
    ldr w9, [x0, #CH_STATE]
    cmp w9, #CS_LIT
    b.lo 5f
    ldr x24, [x0, #CH_BE]
3:  cbz x24, 5f
    ldp w0, w1, [x24, #BE_POS]
    ldr w2, [x24, #BE_POS+8]
    bl Llight
    bl Lroom
    cbz w2, 5f
    mov x1, x0
    ldr x0, [x19, #C_FP]
    mov x3, x24
    ldr s0, [x19, #C_PART]
    add x4, x19, #C_EMC
    bl _entm_build_be
    ldr w9, [x19, #C_N]
    add w9, w9, w0
    str w9, [x19, #C_N]
4:  ldr x24, [x24, #BE_NEXT]
    b 3b
5:  add w23, w23, #1
    cmp w23, #(2*CHEST_CHUNKS + 1)*(2*CHEST_CHUNKS + 1)
    b.lo 2b
    bl Lroom                        ; what pistons move
    mov x1, x0
    ldr x0, [x19, #C_FP]
    ldr x3, [x19, #C_LVL]
    ldr s0, [x19, #C_PART]
    bl _entm_build_pistons
    ldr w9, [x19, #C_N]
    add w9, w9, w0
    str w9, [x19, #C_N]
    ; The hands, not in third person
    ADR x9, _view_mode
    ldr w10, [x9]
    ADR x9, _sv_dead
    ldr w9, [x9]
    orr w9, w9, w10
    ADR x10, _ui
    ldr w10, [x10, #UI_FLAGS]
    and w10, w10, #UF_NOHUD
    orr w9, w9, w10
    bl _gm_spectator                ; has none
    orr w9, w9, w0
    ADR x10, _bg_sleeping           ; frame_geometry.rs: no hands in bed either
    ldr w10, [x10]
    orr w20, w9, w10
    bl _ov_scoping                  ; nor behind a spyglass
    orr w9, w20, w0
    cbnz w9, 6f
    ldr x20, [x19, #C_FP]
    ldp d0, d1, [x20, #FP_CAMX]
    ldr d2, [x20, #FP_CAMZ]
    fcvtms w0, d0
    fcvtms w1, d1
    fcvtms w2, d2
    bl Llight
    add x0, x19, #C_EMC+8
    bl _whx_light                   ; just out of a wormhole it changes little by little
    mov x0, x20
    ADR x1, cl_hand
    mov w2, #HAND_QUADS
    ADR x3, _sv_hand
    add x4, x19, #C_EMC
    ldr x5, [x19, #C_LVL+8]
    ADR x6, _sv_vit
    ldr s0, [x19, #C_PART]
    bl _entm_build_hand
    ADR x9, cl_hand
    str x9, [x20, #FP_HAND]
    str w0, [x20, #FP_HANDQUADS]
6:  ldr x20, [x19, #C_FP]           ; a burning player sees the flames, also with the HUD off, but not from outside
    ADR x9, _view_mode
    ldr w9, [x9]
    cbnz w9, 61f
    ADR x9, _sv_vit
    ldr w9, [x9, #VT_FIRE]
    cmp w9, #0
    b.le 61f
    ldr w21, [x20, #FP_HANDQUADS]
    ADR x9, cl_hand
    str x9, [x20, #FP_HAND]
    add x1, x9, x21, lsl #7         ; 4 * EV_SIZE
    mov w2, #HAND_QUADS
    sub w2, w2, w21
    mov x0, x20
    bl _entm_build_fire
    add w21, w21, w0
    str w21, [x20, #FP_HANDQUADS]
61: mov x0, x20                     ; the totem that saved the player
    ADR x1, cl_hand
    mov w2, #HAND_QUADS
    ldr s0, [x19, #C_PART]
    bl _ov_shown
    mov x0, x20
    bl _entm_frame_end
    ADR x0, _gfx_skin_upload
    bl _entm_uploads
9:  ldr x9, [x19, #C_FP]
    ldr w10, [x19, #C_N]
    str w10, [x9, #FP_ENTQUADS]
    LEAVE

; ---- names ----
; Who is named and who is seen: the functions of _entm_set_names and _entm_set_sees, on a server and in a world of our
; own. game/interface/names.rs, horizon-client-core/src/scoreboard.rs
.zerofill __DATA,__bss,cl_aimed,16,3            ; EN* under the crosshair, u32 1 = looked for in this frame
.set NAME_AIMED, 16                             ; w1 of _entm_set_names' function, docs/PARITY-entmodel.md

.zerofill __DATA,__bss,cl_framed,1024,3

; Lname(const EN*) -> x0 cstr or 0, w1 flags, x2 cstr or 0
Lname:
    ENTER
    mov x19, x0
    bl _hang_framed
    cbz w0, 3f
    bl Laimed                       ; an item frame: what is in it, in white, and only for who looks at it
    cmp x0, x19
    b.ne 4f
    add x0, x19, #EN_STACK
    ADR x1, cl_framed
    mov x2, #1024
    bl _name_item
    cbz x0, 4f
    ADR x20, cl_framed
    mov w21, #NAME_AIMED
    mov x22, #0
    b 9f
4:  mov x20, #0
    mov w21, #0
    mov x22, #0
    b 9f
3:  mov x0, x19
    ADR x9, _rm_active
    ldr w9, [x9]
    cbz w9, 1f
    bl _rm_name
    b 2f
1:  bl Lownname
2:  mov x20, x0
    mov w21, w1
    mov x22, x2
    cbz x20, 9f
    tst w21, #3                     ; shown anyway: a player, CustomNameVisible
    b.ne 9f
    bl Laimed
    cmp x0, x19
    b.ne 9f
    orr w21, w21, #NAME_AIMED
9:  mov x0, x20
    mov w1, w21
    mov x2, x22
    LEAVE

; Lmagic(const EN*) -> x0 cstr or 0: the custom name alone, for _entm_set_magic. A name in colours is none of those that
; do something on a server; in a world of our own colours do not count
.zerofill __DATA,__bss,cl_magic,64,3
Lmagic:
    ADR x9, _rm_active
    ldr w9, [x9]
    cbz w9, 2f
    b _rm_custom
2:  ldr w9, [x0, #EN_FLAGS]
    tbz w9, #16, 1f                 ; entsave.s EF2_NAMED
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x1, cl_magic
    mov x2, #64
    bl _name_plain
    ldp x29, x30, [sp], #16
    cbz x0, 1f
    ADR x0, cl_magic
    ret
1:  mov x0, #0
    ret

; Laimed -> x0 EN* under the crosshair and nearer than the block there, or 0. Once per frame, only when a name asks
Laimed:
    ENTER 112
    ADR x20, cl_aimed
    ldr w9, [x20, #8]
    cbnz w9, 9f
    mov w9, #1
    str xzr, [x20]
    str w9, [x20, #8]
    ADR x19, cl_ctx
    ldr x21, [x19, #C_PL]
    ldp d0, d1, [x21, #PL_POS]
    ldr d2, [x21, #PL_POS+16]
    ldr s3, [x21, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    stp d0, d1, [sp]
    str d2, [sp, #16]
    add x0, sp, #24
    ldr s0, [x21, #PL_PITCH]
    ldr s1, [x21, #PL_YAW]
    bl _jm_look
    mov x0, x21
    bl _combat_reach
    fmov d8, d0
    mov x0, sp
    add x1, sp, #24
    add x2, sp, #48
    bl _ray_pick
    cbz w0, 1f
    ldp d0, d1, [sp]                ; as far as the block
    ldr d2, [sp, #16]
    ldp d3, d4, [sp, #48+HT_POINT]
    ldr d5, [sp, #48+HT_POINT+16]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    fmul d3, d3, d3
    fmadd d3, d4, d4, d3
    fmadd d3, d5, d5, d3
    fsqrt d3, d3
    fminnm d8, d8, d3
1:  fmov d0, d8
    ldr x0, [x19, #C_LVL]
    mov x1, sp
    add x2, sp, #24
    mov x3, x20
    bl _combat_pick
    cbnz w0, 9f
    str xzr, [x20]
9:  ldr x0, [x20]
    LEAVE

; Lspectates -> w0 1 when the player is a spectator
Lspectates:
    ADR x9, cl_ctx
    ldr x9, [x9, #C_PL]
    ldr w9, [x9, #PL_MODE]
    cmp w9, #3
    cset w0, eq
    ret

; Lownname(const EN*): the same for a world of our own. entname.s; without a name it costs one test
Lownname:
    ldr w9, [x0, #EN_FLAGS]
    tbnz w9, #16, 1f                ; entsave.s EF2_NAMED
    mov x0, #0
    mov w1, #0
    mov x2, #0
    ret
1:  ENTER
    mov x19, x0
    bl _name_get
    cbz x0, 8f
    ldr x25, [x0]                   ; CT_TEXT
    ldrb w9, [x25]
    cbz w9, 8f
    mov x0, x19
    bl _name_shown
    lsl w23, w0, #1                 ; 2 CustomNameVisible
    mov x0, x19
    bl _sb_who
    mov x21, x0
    CSTR x0, "minecraft:entity_type"
    ldr w1, [x19, #EN_TYPE]
    bl _reg_name
    cbz x0, 3f
    CSTR x1, "minecraft:armor_stand"
    bl _strcmp
    cbz w0, 5f                      ; ArmorStandRenderer.shouldShowName asks no team
3:  bl Lspectates
    mov w2, w0
    mov x0, x21
    ADR x1, _sb_me
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INVISIBLE
    cset w3, ne
    bl _sb_invisible
    eor w2, w0, #1
    mov x0, x21
    ADR x1, _sb_me
    bl _sb_shows_name
    cbz w0, 8f
    cmp w0, #1
    b.ne 5f                         ; -1: no team
    orr w23, w23, #8
5:  mov x0, x21
    bl _sb_below
    mov x22, x0
    mov x0, x21
    mov x1, x25
    bl _sb_name
    mov w1, w23
    mov x2, x22
    LEAVE
8:  mov x0, #0
    mov w1, #0
    mov x2, #0
    LEAVE

; Lonboard(const EN*) -> x0 cstr: what the board knows it by. A server's players are there by name
Lonboard:
    ENTER
    mov x19, x0
    ADR x9, _rm_active
    ldr w9, [x9]
    cbz w9, 1f
    add x0, x19, #EN_UUID
    bl _play_info
    cbz x0, 1f
    add x0, x0, #PI_NAME
    b 9f
1:  mov x0, x19
    bl _sb_who
9:  LEAVE

; What glows and in which colour: game/entities/glowing.rs mob_outline, thing_outline, team_color. The spectator's key
; that makes players glow is not bound by default and missing here
.zerofill __DATA,__bss,cl_glow,16,3             ; i32 effect, sound, particle
.zerofill __DATA,__bss,cl_puffrng,16,3
.section __TEXT,__const
.p2align 2
cl_teamrgb:                                     ; text.rs COLORS
    .long 0x000000, 0x0000AA, 0x00AA00, 0x00AAAA, 0xAA0000, 0xAA00AA, 0xFFAA00, 0xAAAAAA
    .long 0x555555, 0x5555FF, 0x55FF55, 0x55FFFF, 0xFF5555, 0xFF55FF, 0xFFFF55, 0xFFFFFF
.text
; Lglows(const EN*) -> w0 0xRRGGBB, or -1
Lglows:
    ENTER
    mov x19, x0
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GLOWING
    b.ne 1f
    ldr s0, [x19, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 8f
    ADR x9, cl_glow
    ldr w1, [x9]
    bl _ent_effect
    tbnz w0, #31, 8f
1:  mov x0, x19
    bl Lonboard
    bl _sb_team_of
    mov w9, #15                     ; no team, or one without a colour: white
    cbz x0, 2f
    ldr w10, [x0, #TM_COLOR]
    cmp w10, #15
    csel w9, w10, w9, ls
2:  ADR x10, cl_teamrgb
    ldr w0, [x10, w9, uxtw #2]
    b 9f
8:  mov w0, #-1
9:  LEAVE

; Lpuff(const EN*): the images of an illusioner jump. mobs/illusioner.rs client_tick
Lpuff:
    ENTER
    mov x19, x0
    ADR x20, cl_puffrng
    ldr x9, [x20]
    cbnz x9, 1f
    mov x0, x20
    mov x1, #1
    bl _xr_seed
1:  ldr s8, [x19, #EN_WIDTH]
    ldr s9, [x19, #EN_HEIGHT]
    fcvt d8, s8
    fcvt d9, s9
    ldp d10, d11, [x19, #EN_POS]
    ldr d12, [x19, #EN_POS+16]
    fmov d13, #0.5
    ADR x22, cl_glow
    mov w21, #16
2:  mov x0, x20
    bl _xr_double
    fmov d14, d0
    mov x0, x20
    bl _xr_double
    fmadd d1, d9, d0, d11
    fsub d0, d14, d13               ; w * (2 r - 1) * 0.5
    fmadd d0, d8, d0, d10
    fmadd d2, d8, d13, d12
    movi d3, #0
    movi d4, #0
    movi d5, #0
    ldr w0, [x22, #8]
    mov x1, #0
    tbnz w0, #31, 3f
    bl _pt_add
3:  subs w21, w21, #1
    b.ne 2b
    ldr w1, [x22, #4]
    tbnz w1, #31, 9f
    ADR x9, cl_ctx
    ldr x0, [x9, #C_LVL]
    fmov d0, d10
    fmadd d1, d9, d13, d11
    fmov d2, d12
    fmov s3, #1.0
    fmov s4, #1.0
    bl _lvl_sound
9:  LEAVE

; Lsees(const EN*) -> w0 1: the player sees it although it is invisible, as a spectator or as a member of its team
Lsees:
    ENTER
    bl Lonboard
    mov x20, x0
    bl Lspectates
    mov w2, w0
    mov x0, x20
    ADR x1, _sb_me
    mov w3, #1
    bl _sb_invisible
    eor w0, w0, #1
    LEAVE
; ---- end of names ----

; Ltags: how name tags and shadows look in this frame. x19 = ctx
Ltags:
    ENTER 0
    ADR x20, cl_eo
    CSTR x0, "entityShadows"
    bl _cl_opt_i
    cmp w0, #0
    cset w21, ne
    ADR x9, _ui
    ldr w9, [x9, #UI_FLAGS]
    tst w9, #UF_NOHUD
    orr w10, w21, #2
    csel w21, w10, w21, ne
    CSTR x0, "backgroundForChatOnly"
    bl _cl_opt_i
    mov w22, #63
    cbnz w0, 1f
    CSTR x0, "textBackgroundOpacity"
    bl _cl_opt_d
    mov w9, #255
    scvtf d1, w9
    fmul d0, d0, d1
    fcvtzs w22, d0
1:  stp w21, w22, [x20]
    str xzr, [x20, #8]              ; what is under the crosshair: Lname says so itself, when a name asks
    ADR x9, cl_aimed
    str wzr, [x9, #8]
    ldr x0, [x19, #C_LVL]
    bl _al_darken
    str w0, [x20, #16]
    ldr x9, [x19, #C_LVL]
    ldr w9, [x9, #LVL_DIM]
    movi d0, #0
    MOV32 w10, 0x3dcccccd           ; 0.1, the nether's ambient light
    fmov s1, w10
    fmov s2, #0.25
    cmp w9, #1
    fcsel s0, s1, s0, eq
    cmp w9, #2
    fcsel s0, s2, s0, eq
    str s0, [x20, #20]
    mov x0, x20
    bl _entm_frame
    CSTR x0, "glintSpeed"           ; the shine of enchanted things
    bl _cl_opt_d
    fcvt s0, d0
    fmov w22, s0
    CSTR x0, "glintStrength"
    bl _cl_opt_d
    fcvt s1, d0
    fmov s0, w22
    bl _entm_set_glint
    LEAVE

; Lroom -> x0 where the next quad goes, w2 how many fit. x19 = ctx
Lroom:
    ldr w9, [x19, #C_N]
    ADR x0, _cl_quads
    add x0, x0, x9, lsl #7
    mov w2, #(QUADS - 64)
    subs w2, w2, w9
    csel w2, w2, wzr, hi
    ret
; Llight(w0 x, w1 y, w2 z): the light there into the EMC. x19 = ctx
Llight:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _world_get_light
    ubfx w9, w0, #4, #4
    and w10, w0, #15
    scvtf s0, w9
    scvtf s1, w10
    stp s0, s1, [x19, #C_EMC+8]
    ldp x29, x30, [sp], #16
    ret
; Lself_rays: the player's own body also when one looks out of it, for its shadow and mirrors (rthw.s): the first quads of the frame,
; as from outside. gfx.s leaves them out. x19 = ctx
Lself_rays:
    ENTER 0
    ADR x20, _hr_self
    str wzr, [x20]
    ldr w9, [x19, #C_N]
    cbnz w9, 9f
    ADR x21, _view_mode
    ldr w22, [x21]
    cbnz w22, 9f
    bl _gm_spectator
    cbnz w0, 9f
    mov w9, #1
    str w9, [x21]
    ldr s0, [x19, #C_PART]
    bl _view_body
    cbz x0, 1f
    mov x23, x0
    mov w0, #0
    bl _entm_aside
    mov x0, x23                     ; Lself wants it in both
    mov x1, x23
    bl Lself
    mov w0, #1
    bl _entm_aside
1:  str w22, [x21]
    ldr w9, [x19, #C_N]
    str w9, [x20]
9:  LEAVE
; Lself(EN *_view_body): the player's own body, lit where its eyes are: entity_light.rs entity_light_block. x19 = ctx
Lself:
    ENTER 0
    mov x20, x0
    ldr x9, [x19, #C_PL]
    ldp d0, d1, [x1, #EN_POS]
    ldr d2, [x1, #EN_POS+16]
    add x10, x1, #EN_PREV
    ldp d4, d5, [x10]
    ldr d6, [x10, #16]
    ldr s7, [x19, #C_PART]
    fcvt d7, s7
    fsub d0, d0, d4
    fsub d1, d1, d5
    fsub d2, d2, d6
    fmadd d0, d0, d7, d4
    fmadd d1, d1, d7, d5
    fmadd d2, d2, d7, d6
    ldr s3, [x9, #PL_EYE]
    fcvt d3, s3
    fadd d1, d1, d3
    b Lent_lit
; ---- mobs out of sight ----
; What is wholly outside the picture is not posed. Only the kinds in t_plain: all that _entm_build does for them is quads
; around the body, nothing it keeps for a later frame and no random numbers. Left alone are the named (tags reach far), the
; leashed (the lead does), those that glow, the invisible, and everything on a server.
.set SIGHT_TYPES, 1024                          ; as em_species of entmodel.s
.zerofill __DATA,__bss,cl_planes,96,4           ; of this frame, as _frustum_extract has them
.zerofill __DATA,__bss,cl_plain,SIGHT_TYPES,3   ; u8 by entity type, 1: may be left out
.zerofill __DATA,__bss,cl_plainok,4,2           ; the table is filled
.ifdef HARNESS
.globl _cl_sight
.section __DATA,__data
.p2align 2
_cl_sight: .float 4                             ; the script's `sight N`
.endif
.section __TEXT,__const
t_plain:
.irp n, pig, cow, sheep, chicken, zombie, husk, skeleton, stray, creeper, spider, cave_spider
    .asciz "minecraft:\n"
.endr
    .byte 0
.text
.p2align 2
; Lsight: the planes of this frame's camera, and once the table. x19 = ctx
Lsight:
    ENTER
    ldr x1, [x19, #C_FP]
    add x1, x1, #FP_VIEWPROJ
    ADR x0, cl_planes
    bl _frustum_extract
    ADR x20, cl_plainok
    ldr w9, [x20]
    cbnz w9, 9f
    mov w9, #1
    str w9, [x20]
    ADR x21, t_plain
    ADR x22, cl_plain
1:  ldrb w9, [x21]
    cbz w9, 9f
    mov x0, x21
    bl _ent_find
    cmp w0, #SIGHT_TYPES            ; -1: the pack has none
    b.hs 2f
    mov w9, #1
    strb w9, [x22, w0, uxtw]
2:  mov x0, x21
    bl _strlen
    add x21, x21, x0
    add x21, x21, #1
    b 1b
9:  LEAVE
; Lunseen(EN*) -> w0 1: nothing of it is in this picture. x19 = ctx
Lunseen:
    ENTER 32
    mov x20, x0
    ADR x9, _rm_active
    ldr w9, [x9]
    ADR x10, _hr_on                 ; its shadow or its mirror image may be
    ldr w10, [x10]
    orr w9, w9, w10
    cbnz w9, 8f
    ldr w9, [x20, #EN_TYPE]
    cmp w9, #SIGHT_TYPES
    b.hs 8f
    ADR x10, cl_plain
    ldrb w9, [x10, w9, uxtw]
    cbz w9, 8f
    ldr w9, [x20, #EN_FLAGS]
    MOV32 w10, (EF2_GLOWING | EF2_INVISIBLE | EF2_NAMED | EF2_NAMESHOWN)
    tst w9, w10
    b.ne 8f
    ; The box of both ends of this tick's way, from the camera. Around it as much as the mob is large, for one that falls
    ; over, and 4 blocks for its shadow, flames and what it holds
    ldr x9, [x19, #C_FP]
    ldp d4, d5, [x9, #FP_CAMX]
    ldr d6, [x9, #FP_CAMZ]
    ldp d0, d1, [x20, #EN_POS]
    ldr d2, [x20, #EN_POS+16]
    ldp d16, d17, [x20, #EN_PREV]
    ldr d18, [x20, #EN_PREV+16]
    ldp s20, s21, [x20, #EN_WIDTH]  ; and EN_HEIGHT
    fmax s20, s20, s21
.ifdef HARNESS
    ADR x9, _cl_sight
    ldr s21, [x9]
.else
    fmov s21, #4.0
.endif
    fadd s20, s20, s21
.macro SIDE at, prev, cam, off          ; min[] at sp, max[] at sp + 16
    fmin d21, \at, \prev
    fmax d22, \at, \prev
    fsub d21, d21, \cam
    fsub d22, d22, \cam
    fcvt s21, d21
    fcvt s22, d22
    fsub s21, s21, s20
    fadd s22, s22, s20
    str s21, [sp, #\off]
    str s22, [sp, #\off + 16]
.endm
    SIDE d0, d16, d4, 0
    SIDE d1, d17, d5, 4
    SIDE d2, d18, d6, 8
    ADR x0, cl_planes
    mov x1, sp
    add x2, sp, #16
    bl _frustum_box
    cbnz w0, 8f
    mov x0, x20                     ; the outline of one that glows is not for the box to say
    bl Lglows
    tbz w0, #31, 8f
    mov x0, x20
    bl _entm_leashed
    cmp w0, #0
    cset w0, eq
    b 9f
8:  mov w0, #0
9:  LEAVE
; Lent(EN*, ctx)
Lent:
    ENTER 0
    mov x20, x0
    mov x19, x1
    ADR x9, _gm_cam                 ; whose eyes the player looks through
    ldr w9, [x9]
    ldr w10, [x20, #EN_ID]
    cbz w9, 1f
    ADR x11, _view_mode
    ldr w11, [x11]
    cbnz w11, 1f                    ; from outside it is there
    cmp w9, w10
    b.eq 9f
1:
    ldp d0, d1, [x20, #EN_POS]
    ldr d2, [x20, #EN_POS+16]
    ldr x9, [x19, #C_FP]            ; more than 128 blocks away nothing is drawn
    ldr d3, [x9, #FP_CAMX]
    ldr d4, [x9, #FP_CAMZ]
    fabd d3, d3, d0
    fabd d4, d4, d2
    fmaxnm d3, d3, d4
    mov w9, #128
    scvtf d4, w9
    fcmp d3, d4
    b.gt 9f
    mov x0, x20
    bl Lunseen
    cbnz w0, 9f
    ldp d0, d1, [x20, #EN_POS]
    ldr d2, [x20, #EN_POS+16]
    ldr s3, [x20, #EN_HEIGHT]
    fcvt d3, s3
    fmov d4, #0.75
    fmadd d1, d3, d4, d1
Lent_lit:
    fcvtms w0, d0
    fcvtms w1, d1
    fcvtms w2, d2
    bl Llight
    bl Lroom
    cbz w2, 9f
    mov x1, x0
    ldr x0, [x19, #C_FP]
    mov x3, x20
    ldr s0, [x19, #C_PART]
    add x4, x19, #C_EMC
    bl _entm_build
    ldr w9, [x19, #C_N]
    add w9, w9, w0
    str w9, [x19, #C_N]
9:  LEAVE

; ---- the end of a frame ----

; _cl_hud(FP*, s0 partial tick, x1 fn or 0): HUD, then fn() for lines of the caller, then the open screen
FN _cl_hud
    ENTER 0
    mov x19, x0
    mov x20, x1
    ADR x21, _ui
    str s0, [x21, #UI_PART]
    mov v1.16b, v0.16b
    ADR x0, _sv_vit
    bl _combat_scale
    str s0, [x21, #UI_ATTACK]
    ldr w9, [x21, #UI_FLAGS]
    tbz w9, #0, 1f                  ; UF_WORLD
    bl _ui_hud
    ADR x9, _cl_tab
    ldr w0, [x9]
    bl _tab_draw
    ldr w9, [x21, #UI_FLAGS]
    tst w9, #UF_NOHUD
    cset w0, eq
    bl _gm_draw
1:  cbz x20, 2f
    blr x20
2:  bl _ui_draw
    bl _toast_draw                  ; over every screen
    bl _gui_end
    ADR x9, cl_hv
    str x9, [x19, #FP_HUD]
    str w0, [x19, #FP_HUDQUADS]
    LEAVE
