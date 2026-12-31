; Tests for gamemode.s and for a spectator's movement in player.s.
;   build:  tools/t.sh gamemode player ../test/stub_piston blocks jmath world pack nbt item
; Values: "gm.rs" is crates/horizon-client/src/game/interface/game_mode.rs and its tests, "adv" is
; interface/tests/adventure_gate_tests.rs, "mouse" is crates/horizon-client-input/src/mouse.rs. Speeds of flight are the
; formula of motion.rs: v += input*speed, move by v, v *= 0.91 (0.6 up and down).
.include "test.inc"
.include "testold.inc"
.include "ui.inc"
.set G_PFLAGS, 272
.set TAG_STRING, 8
.set TAG_COMPOUND, 10
.set CX0, -1
.set CX1, 1
.set CZ0, -1
.set CZ1, 3

; r = the u32 at s
.macro LDWT r, s
    adrp x9, \s@PAGE
    ldr \r, [x9, \s@PAGEOFF]
.endm

; ---- what the rest of the game would give
.globl _sv_vit, _ent_g, _sv_open, _sv_menu, _save_ws, _sv_inv, _ui
.zerofill __DATA,__bss,_sv_vit,4096,4
.zerofill __DATA,__bss,_ent_g,1024,4
.zerofill __DATA,__bss,_sv_open,8,3
.zerofill __DATA,__bss,_sv_menu,4096,4
.zerofill __DATA,__bss,_save_ws,128,4
.zerofill __DATA,__bss,_sv_inv,2048,4
.zerofill __DATA,__bss,_ui,4096,4
.zerofill __DATA,__bss,leave_flags,4,2
.zerofill __DATA,__bss,calls,64,3       ; u32: use_stop, open_inventory, chat, remote, its what, its value, veh_leave; +32 chat line
.zerofill __DATA,__bss,blocked,4,2
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,nw,64,3
.zerofill __DATA,__bss,nv,64,3
.macro COUNT i
    ADR x9, calls
    ldr w10, [x9, #4*\i]
    add w10, w10, #1
    str w10, [x9, #4*\i]
.endm
; postfx.s: whose eyes, and that it is asked in each frame
.section __DATA,__data
.p2align 2
eyes: .long 0x7777, 0
.text
FN _pfx_watch
    ADR x9, eyes
    str w0, [x9]
    ret
FN _pfx_frame
    ADR x9, eyes
    ldr w10, [x9, #4]
    add w10, w10, #1
    str w10, [x9, #4]
    ret
FN _vit_use_stop
    COUNT 0
    ret
FN _sv_open_inventory
    COUNT 1
    ret
FN _veh_leave                           ; gets off on the ground
    COUNT 6
    ADR x9, pl
    ldr w10, [x9, #PL_FLAGS]
    ADR x11, leave_flags
    ldr w11, [x11]
    orr w10, w10, w11
    str w10, [x9, #PL_FLAGS]
    mov w0, #1
    ret
FN _ui_action                           ; the line over the hotbar: its text is not looked at here
    COUNT 7
    ret
.zerofill __DATA,__bss,guest,8,3        ; lines a guest got: chat, over the hotbar
.zerofill __DATA,__bss,seat,256,3
guest_chat:
    ADR x9, guest
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
.zerofill __DATA,__bss,noitem,32,3
other_item:                             ; from the held one, which it gets, to one without anything
    ADR x9, _sv_inv
    sub x9, x0, x9
    cmp x9, #(9*32)
    b.hs 1f
    ADR x0, noitem
1:  ret
guest_action:
    ADR x9, guest
    ldr w10, [x9, #4]
    add w10, w10, #1
    str w10, [x9, #4]
    ret
; seat_swap(): the variables of _gm_seat and the seat change places
seat_swap:
    ADR x9, _gm_seat
    ADR x10, seat
1:  ldp x11, x12, [x9], #16
    cbz x11, 3f
2:  ldrb w13, [x11]
    ldrb w14, [x10]
    strb w13, [x10], #1
    strb w14, [x11], #1
    subs x12, x12, #1
    b.ne 2b
    b 1b
3:  ret
FN _ui_chat
    COUNT 2
    ADR x9, calls
    ldp x10, x11, [x0]
    stp x10, x11, [x9, #32]
    ldr x10, [x0, #16]
    str x10, [x9, #48]
    ret
FN _gui_tr
    ret
FN _gui_fmt                             ; the first argument is all this test looks at
    ldr x1, [x3]
    b _strcpy
FN _lvl_be
    ADR x0, _lvl_main
    ret
FN _be_blocked
    LDWT w0, blocked
    ret
remote:
    ADR x9, calls
    ldr w10, [x9, #12]
    add w10, w10, #1
    stp w10, w0, [x9, #12]
    str w1, [x9, #20]
    ret
yes:
    mov w0, #1
    ret


.macro PUSH
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.endm
.macro POP
    ldp x29, x30, [sp], #16
    ret
.endm

; ---- options, drawing, players and entities, for the menu, the switcher and the camera
.set GU_W, 32
.set GU_MX, 40
.set GU_NOW, 48
.set P_UUID, 8
.set P_NAME, 24
.set P_MODE, 80
.set P_LISTED, 88
.set K_F3, 99
.set K_N, 45
.set K_F4, 118
.set K_ESC, 53
.globl _gui
.zerofill __DATA,__bss,_gui,256,4
.zerofill __DATA,__bss,log,64*128,4     ; i32 kind, x, y, w, h, color; +24 text[104]
.zerofill __DATA,__bss,log_n,4,2
.zerofill __DATA,__bss,is,IS_SIZE,4
.zerofill __DATA,__bss,players,4*128,4
.zerofill __DATA,__bss,ent,EN_SIZE,4
.zerofill __DATA,__bss,ent_on,4,2
.zerofill __DATA,__bss,ht,128,4
.section __TEXT,__const
.macro OPT code, name, key
    .long \code
    .asciz "\name"
    .asciz "\key"
.endm
opts:                                   ; numbers are the places in this list
    OPT K_F3, "key_key.debug.modifier", "key.keyboard.f3"
    OPT K_F3, "key_key.debug.overlay", "key.keyboard.f3"
    OPT K_N, "key_key.debug.spectate", "key.keyboard.n"
    OPT K_F4, "key_key.debug.switchGameMode", "F4"
    OPT 258, "key_key.spectatorHotbar", "key.mouse.middle"
    OPT 18, "key_key.hotbar.1", "key.keyboard.1"
    OPT 19, "key_key.hotbar.2", "key.keyboard.2"
    OPT 28, "key_key.hotbar.8", "key.keyboard.q"
    OPT 25, "key_key.hotbar.9", "key.keyboard.9"
    OPT 0, "textBackgroundOpacity", ""
    OPT 0, "backgroundForChatOnly", ""
    .long -1
.text
.p2align 2
; opt(w0 number) -> x0 its entry, NULL after the last
opt:
    ENTER
    mov w19, w0
    ADR x20, opts
1:  ldr w9, [x20]
    tbnz w9, #31, 8f
    cbz w19, 7f
    sub w19, w19, #1
    add x0, x20, #4
    bl _strlen
    add x20, x20, x0
    add x0, x20, #5
    bl _strlen
    add x20, x20, x0
    add x20, x20, #6
    b 1b
7:  mov x0, x20
    LEAVE
8:  mov x0, #0
    LEAVE
FN _opt_find
    ENTER
    mov x19, x0
    mov w20, #0
1:  mov w0, w20
    bl opt
    cbz x0, 8f
    add x0, x0, #4
    mov x1, x19
    bl _strcmp
    cbz w0, 7f
    add w20, w20, #1
    b 1b
7:  mov x0, x20
    LEAVE
8:  mov x0, #-1
    LEAVE
FN _opt_key
    ENTER
    mov w0, w1
    bl opt
    ldr w0, [x0]
    LEAVE
FN _opt_s
    ENTER
    mov w0, w1
    bl opt
    add x19, x0, #4
    mov x0, x19
    bl _strlen
    add x0, x19, x0
    add x0, x0, #1
    LEAVE
FN _opt_i
    mov x0, #0
    ret
FN _opt_d
    fmov d0, #0.5
    ret
FN _gui_tr_or0
    mov x0, #0
    ret
FN _gui_tex
    ret
; add(w0 kind, w1-w5, x6 text)
add:
    ADR x9, log_n
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    ADR x9, log
    add x9, x9, x10, lsl #7
    stp w0, w1, [x9]
    stp w2, w3, [x9, #8]
    stp w4, w5, [x9, #16]
    add x0, x9, #24
    mov x1, x6
    mov x2, #104
    b _strlcpy
FN _gui_sprite
    mov x6, x0
    mov w0, #1
    b add
FN _tab_face                            ; the player's name: the uuid is the menu's entry
    add x6, x0, #16
    mov w5, w4
    mov w4, w3
    mov w0, #2
    b add
FN _text_draw
    mov x6, x0
    mov w5, w3
    mov w3, #0
    mov w4, #0
    mov w0, #3
    b add
FN _gui_fill
    mov w5, w4
    mov w4, w3
    mov w3, w2
    mov w2, w1
    mov w1, w0
    CSTR x6, ""
    mov w0, #4
    b add
FN _gui_item
    CSTR x6, ""
    mov w3, #0
    mov w4, #0
    mov w5, #0
    mov w0, #5
    b add
FN _gui_part
FN _gui_region
    mov x6, x0
    fcvtzs w9, s0
    fcvtzs w10, s1
    fcvtzs w3, s2
    fcvtzs w4, s3
    mov w5, w1
    mov w1, w9
    mov w2, w10
    mov w0, #6
    b add
FN _text_width
    PUSH
    bl _strlen
    mov w9, #6
    mul w0, w0, w9
    POP
FN _play_info_each
    ENTER
    mov x19, x0
    mov w20, #0
1:  ADR x1, players
    add x1, x1, x20, lsl #7
    mov x0, #0
    ldr x9, [x1, #P_UUID+8]
    cbz x9, 2f
    blr x19
2:  add w20, w20, #1
    cmp w20, #4
    b.lo 1b
    LEAVE
FN _play_info
    ADR x9, players
    mov w10, #4
    ldp x11, x12, [x0]
1:  ldp x13, x14, [x9, #P_UUID]
    cmp x11, x13
    ccmp x12, x14, #0, eq
    b.eq 2f
    add x9, x9, #128
    subs w10, w10, #1
    b.ne 1b
    mov x9, #0
2:  mov x0, x9
    ret
FN _ent_by_id
    ADR x9, ent
    ldr w10, [x9, #EN_ID]
    LDWT w11, ent_on
    cmp w10, w0
    ccmp w11, #0, #4, eq
    ADR x9, ent
    csel x0, x9, xzr, ne
    ret
FN _ent_eye_y
    ldr d0, [x0, #EN_POS+8]
    fmov d1, #2.5
    fadd d0, d0, d1
    ret
FN _combat_reach
    fmov d0, #3.0
    ret
FN _combat_pick
    LDWT w0, ent_on
    ADR x9, ent
    str x9, [x3]
    ret

; player(w0 place, x1 uuid high, x2 low, w3 mode, x4 name)
player:
    ENTER
    ADR x19, players
    ubfiz x9, x0, #7, #32
    add x19, x19, x9
    stp x1, x2, [x19, #P_UUID]
    str w3, [x19, #P_MODE]
    mov w9, #1
    str w9, [x19, #P_LISTED]
    add x0, x19, #P_NAME
    mov x1, x4
    bl _strcpy
    LEAVE
; clock(w0 ms)
clock:
    MOV32 w9, 1000000
    umull x9, w0, w9
    ADR x10, _gui
    str x9, [x10, #GU_NOW]
    ret
; drew(w0 kind, w1 x, w2 y, w3 w, w4 h, w5 color, x6 text) -> w0 1 if that was drawn
drew:
    ENTER 32
    stp w0, w1, [sp]
    stp w2, w3, [sp, #8]
    stp w4, w5, [sp, #16]
    mov x19, x6
    LDWT w20, log_n
    ADR x21, log
1:  cbz w20, 8f
    ldp x9, x10, [sp]
    ldp x11, x12, [x21]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    ldr x9, [sp, #16]
    ldr x11, [x21, #16]
    ccmp x9, x11, #0, eq
    b.ne 2f
    add x0, x21, #24
    mov x1, x19
    bl _strcmp
    cbz w0, 7f
2:  add x21, x21, #128
    sub w20, w20, #1
    b 1b
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
.macro DREW what, kind, x, y, w, h, color, text, want=1
    mov w0, #\kind
    mov w1, #\x
    mov w2, #\y
    mov w3, #\w
    mov w4, #\h
    MOV32 w5, \color
    CSTR x6, "\text"
    bl drew
    IS "\what", \want
.endm
.macro ERASE
    ADR x9, log_n
    str wzr, [x9]
.endm
; keys(w0 held F3, w1 key that went down or 0, w2 1 = F3 went down now, w3 a screen is open) -> as _gm_keys
keys:
    ENTER
    ADR x19, is
    mov w20, w0
    mov w21, w1
    mov w22, w2
    mov w23, w3
    mov x0, x19
    mov x1, #IS_SIZE
    bl _bzero
    mov w9, #1
    str w9, [x19, #IS_FOCUS]
    mov w9, #(1 << (K_F3 & 7))
    cbz w20, 1f
    strb w9, [x19, #IS_KEYS + (K_F3 >> 3)]
1:  cbz w22, 2f
    strb w9, [x19, #IS_PRESSED + (K_F3 >> 3)]
2:  cbz w21, 3f
    lsr w10, w21, #3
    and w11, w21, #7
    mov w9, #1
    lsl w9, w9, w11
    add x12, x19, #IS_PRESSED
    strb w9, [x12, w10, uxtw]
3:  mov x0, x19
    mov w1, w23
    CKCALL _gm_keys
    LEAVE
.macro KEYS held, key, down, screen=0
    mov w0, #\held
    mov w1, #\key
    mov w2, #\down
    mov w3, #\screen
    bl keys
.endm
; as KEYS, and what comes back: overlay, taken
.macro KEYSIS what, held, key, down, overlay, taken, screen=0
    KEYS \held, \key, \down, \screen
    add w0, w0, w1, lsl #1
    IS "\what", (\overlay + 2*\taken)
.endm
.macro HOVER what, x, y, want
    mov w0, #320
    mov w1, #240
    mov w2, #\x
    mov w3, #\y
    CKCALL _gm_sw_hover
    IS "\what", \want
.endm
.macro SLOT what, slot, kind, usable
    mov w0, #\slot
    CKCALL _gm_item
    add w0, w0, w1, lsl #8
    MOV32 w9, (\kind + (\usable << 8))
    cmp w0, w9
    cset x0, eq
    CHECK "\what", #0
.endm
.macro PRESS slot
    mov w0, #\slot
    CKCALL _gm_hotbar
.endm
.macro NAMED what, slot, name
    mov w0, #\slot
    CKCALL _gm_item
    add x0, x2, #16
    CSTR x1, "\name"
    bl _strcmp
    IS "\what", 0
.endm
.macro CLOCK ms
    MOV32 w0, \ms
    bl clock
.endm
.macro SBITS what, reg, bits
    MOV32 w9, \bits
    fmov w10, \reg
    cmp w9, w10
    cset x0, eq
    CHECK "\what", #0
.endm

; reset(): every chunk empty but for stone at y = 63, so the ground is at 64
reset:
    ENTER
    mov w19, #CX0
1:  mov w20, #CZ0
2:  mov w0, w19
    mov w1, w20
    bl _world_get_chunk
    cbnz x0, 3f
    mov w0, w19
    mov w1, w20
    bl _chunk_new
    mov x21, x0
    bl _world_insert
    mov x0, x21
3:  mov x21, x0
    mov w9, #CS_GENERATED
    str w9, [x21, #CH_STATE]
    add x0, x21, #CH_BLOCKS
    mov w1, #0
    MOV32 w2, 2*98304
    bl _memset
    mov x0, x21
    mov x1, #127 << 8
    mov x2, #256
    mov w3, #B_STONE
    bl _o_fill
    add w20, w20, #1
    cmp w20, #CZ1
    b.le 2b
    add w19, w19, #1
    cmp w19, #CX1
    b.le 1b
    LEAVE

; fill(w0 x0, w1 x1, w2 y0, w3 y1, w4 z0, w5 z1, w6 id), inclusive
fill:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    mov w25, w6
1:  mov w26, w21
2:  mov w27, w23
3:  mov w0, w19
    mov w1, w26
    mov w2, w27
    mov w3, w25
    bl _o_set
    add w27, w27, #1
    cmp w27, w24
    b.le 3b
    add w26, w26, #1
    cmp w26, w22
    b.le 2b
    add w19, w19, #1
    cmp w19, w20
    b.le 1b
    LEAVE
.macro FILL x0, x1, y0, y1, z0, z1, id
    mov w0, #\x0
    mov w1, #\x1
    mov w2, #\y0
    mov w3, #\y1
    mov w4, #\z0
    mov w5, #\z1
    mov w6, #\id
    bl fill
.endm

; r = a double constant
.macro DBL r, v
    .section __TEXT,__literal8,8byte_literals
    .p2align 3
Ldbl\@: .double \v
    .text
    adrp x9, Ldbl\@@PAGE
    ldr \r, [x9, Ldbl\@@PAGEOFF]
.endm
; x19 = the player throughout main. A fresh player at x, y, z looking along yaw
.macro SPAWN x, y, z, yaw=0
    mov x0, x19
    DBL d0, \x
    DBL d1, \y
    DBL d2, \z
    CKCALL _player_init
    DBL d0, \yaw
    fcvt s0, d0
    str s0, [x19, #PL_YAW]
.endm
.macro TICKS n, input
    mov w0, #\n
    mov w1, #(\input)
    bl ticks
.endm
; |d0 - want| <= tol
.macro NEAR what, want, tol
    DBL d1, \want
    DBL d2, \tol
    fabd d0, d0, d1
    fcmp d0, d2
    cset x0, ls
    CHECK "\what", #0
.endm
.macro POSNEAR what, axis, want, tol
    ldr d0, [x19, #PL_POS+8*\axis]
    NEAR "\what", \want, \tol
.endm
.macro HEALTH what, want
    ldr s0, [x19, #PL_HEALTH]
    fcvt d0, s0
    NEAR "\what", \want, 0
.endm
; flag bit set or clear
.macro FLAG what, bit, want
    ldr w0, [x19, #PL_FLAGS]
    tst w0, #\bit
    cset w0, ne
    cmp w0, #\want
    cset x0, eq
    CHECK "\what", #0
.endm
.macro SETFLY
    ldr w9, [x19, #PL_FLAGS]
    orr w9, w9, #PF_FLY
    str w9, [x19, #PL_FLAGS]
.endm
; ticks(w0 n, w1 input)
ticks:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x20, [sp, #16]
    mov w20, w0
    str w1, [x19, #PL_INPUT]
1:  mov x0, x19
    CKCALL _player_tick
    subs w20, w20, #1
    b.ne 1b
    ldr x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; travelled(axis offset in x0, w1 input) -> d0 how far the next 20 ticks go
travelled:
    ENTER
    ADR x19, pl
    add x21, x19, x0
    ldr d8, [x21]
    mov w0, #20
    bl ticks
    ldr d0, [x21]
    fsub d0, d0, d8
    LEAVE
.macro MODE m
    mov w0, #\m
    CKCALL _sv_set_mode
.endm
.macro ISMODE what, m, prev
    ldr w0, [x19, #PL_MODE]
    cmp w0, #\m
    cset w0, eq
    LDWT w10, _gm_prev
    mov w11, #\prev
    cmp w10, w11
    csel w0, w0, wzr, eq
    CHECK "\what", #0
.endm
.macro CALLS what, i, want
    ADR x9, calls
    ldr w0, [x9, #4*\i]
    cmp w0, #\want
    cset x0, eq
    CHECK "\what", #0
.endm
; w0 == want
.macro IS what, want
    cmp w0, #\want
    cset x0, eq
    CHECK "\what", #0
.endm

; state(cstr block) -> w0 its default state
state:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _blk_find
    sub sp, sp, #16
    str w0, [sp]
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    ldr w9, [sp]
    mov w10, #BK_SIZE
    umaddl x9, w9, w10, x0
    ldr w0, [x9, #BK_DEFAULT]
    mov sp, x29
    ldp x29, x30, [sp], #16
    ret

; give(x0 component, x1 fn(NW*) that writes the predicate's keys, w2 1 = in a list): _sv_inv[0] = a stone with only that
give:
    ENTER
    mov x20, x0
    mov x21, x1
    mov w22, w2
    ADR x19, _sv_inv
    mov x0, x19
    bl _item_clear
    CSTR x0, "minecraft:stone"
    bl _item_find
    mov w1, w0
    mov x0, x19
    mov w2, #1
    bl _item_set
    cbz x20, 9f
    ADR x19, nw
    mov x0, x19
    bl _nbtw_init
    mov x0, x19
    CSTR x1, ""
    bl _nbtw_begin
    cbz w22, 1f
    mov x0, x19
    mov x1, x20
    mov w2, #TAG_COMPOUND
    mov w3, #2
    bl _nbtw_list
    mov x0, x19                         ; the first of two never holds
    CSTR x1, "blocks"
    CSTR x2, "minecraft:bedrock"
    bl _nbtw_string
    mov x0, x19
    bl _nbtw_end
    b 2f
1:  mov x0, x19
    mov x1, x20
    bl _nbtw_begin
2:  mov x0, x19
    blr x21
    mov x0, x19
    bl _nbtw_end
    mov x0, x19
    bl _nbtw_end
    ADR x0, nv
    ldr x1, [x19]                       ; NW: bytes, length
    ldr x2, [x19, #8]
    bl _nbtr_root
    CHECK "component is NBT", #0
    ADR x0, _sv_inv
    ADR x1, nv
    bl _item_comp_set
9:  LEAVE

.macro WRITER name
\name:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
.endm
.macro DONE
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
.endm
.macro STR k, v
    mov x0, x19
    CSTR x1, "\k"
    CSTR x2, "\v"
    bl _nbtw_string
.endm
.macro OPEN k
    mov x0, x19
    CSTR x1, "\k"
    bl _nbtw_begin
.endm
.macro SHUT
    mov x0, x19
    bl _nbtw_end
.endm
.macro ITEMS2 a, b                      ; "blocks": two strings
    mov x0, x19
    CSTR x1, "blocks"
    mov w2, #TAG_STRING
    mov w3, #2
    bl _nbtw_list
    mov x0, x19
    CSTR x1, "\a"
    bl rawstr
    mov x0, x19
    CSTR x1, "\b"
    bl rawstr
.endm
; rawstr(NW*, cstr): a string of a list, 2 bytes of length in front
rawstr:
    ENTER 80
    mov x19, x0
    mov x20, x1
    mov x0, x20
    bl _strlen
    mov w21, w0
    strb wzr, [sp]
    strb w0, [sp, #1]
    add x0, sp, #2
    mov x1, x20
    bl _strcpy
    mov x0, x19
    mov x1, sp
    add x2, x21, #2
    bl _nbtw_raw
    LEAVE
    WRITER wdirt
    STR "blocks", "minecraft:dirt"
    DONE
    WRITER wstone
    STR "blocks", "minecraft:stone"
    DONE
    WRITER wbare
    STR "blocks", "stone"
    DONE
    WRITER wtag
    STR "blocks", "#minecraft:logs"
    DONE
    WRITER wtag2
    STR "blocks", "#logs"
    DONE
    WRITER wlist
    ITEMS2 "minecraft:dirt", "minecraft:stone"
    DONE
    WRITER wnone
    DONE
    WRITER waxis
    OPEN "state"
    STR "axis", "y"
    SHUT
    DONE
    WRITER waxisx
    OPEN "state"
    STR "axis", "x"
    SHUT
    DONE
    WRITER wnoprop
    OPEN "state"
    STR "nosuch", "y"
    SHUT
    DONE
    WRITER wrange
    OPEN "state"
    OPEN "distance"
    STR "min", "7"
    STR "max", "9"
    SHUT
    SHUT
    DONE
    WRITER wrange2
    OPEN "state"
    OPEN "distance"
    STR "max", "6"
    SHUT
    SHUT
    DONE
    WRITER wword
    OPEN "state"
    OPEN "axis"
    STR "min", "a"
    SHUT
    SHUT
    DONE
    WRITER wnbt
    STR "nbt", "{}"
    DONE
; may the hand break (0) or be used on (1) the block?
.macro RULE what, comp, writer, inlist, block, fn, want
    CSTR x0, "minecraft:\comp"
    ADR x1, \writer
    mov w2, #\inlist
    bl give
    CSTR x0, "minecraft:\block"
    bl state
    mov w1, w0
    ADR x0, _sv_inv
    CKCALL \fn
    IS "\what", \want
.endm
.macro OPENS what, block, want
    CSTR x0, "minecraft:\block"
    bl state
    mov w1, #0
    mov w2, #64
    mov w3, #0
    CKCALL _gm_opens
    IS "\what", \want
.endm

FN _main
    ENTER 80
    bl _o_init
    bl _jm_init
    ADR x19, pl
    bl reset
    mov x0, x19
    CKCALL _gm_enter

    ; ---- gm.rs entering_spectator_on_ground_clears_residual_gravity_velocity and ..._preserves_y_position
    SPAWN 0.5, 64, 0.5
    TICKS 3, 0
    FLAG "stands", PF_GROUND, 1
    DBL d0, -0.0784
    str d0, [x19, #PL_VEL+8]
    MODE 3
    IS "survival to spectator is a change", 1
    ISMODE "spectator after survival", 3, 0
    ldr d0, [x19, #PL_VEL+8]
    NEAR "gravity's rest is gone on the ground", 0, 0
    FLAG "a spectator flies", PF_FLY, 1
    CALLS "item use stops", 0, 1
    TICKS 5, 0
    POSNEAR "y stays 64", 1, 64, 0
    ldr d0, [x19, #PL_VEL+8]
    NEAR "speed stays 0", 0, 0
    FLAG "never on the ground", PF_GROUND, 0
    LDWT w0, _ent_g+G_PFLAGS
    IS "entities see a spectator", 1
    MODE 3
    IS "no change", 0
    ISMODE "the mode before stays", 3, 0
    MODE 0
    SPAWN 0.5, 64, 0.5
    TICKS 3, 0
    DBL d0, 0.42
    str d0, [x19, #PL_VEL+8]
    MODE 3
    ldr d0, [x19, #PL_VEL+8]
    NEAR "a jump goes on", 0.42, 0
    MODE 0
    SPAWN 0.5, 80, 0.5
    DBL d0, -0.35
    str d0, [x19, #PL_VEL+8]
    MODE 3
    ldr d0, [x19, #PL_VEL+8]
    NEAR "a fall goes on in the air", -0.35, 0
    ; a rider gets off first, and where that leaves it decides: gi/game_mode.rs set_mode, dismount_for_spectator
    MODE 0
    SPAWN 0.5, 80, 0.5
    DBL d0, -0.35
    str d0, [x19, #PL_VEL+8]
    mov w9, #PF_GROUND
    ADR x10, leave_flags
    str w9, [x10]
    ADR x10, calls
    str wzr, [x10, #24]
    MODE 3
    CALLS "gets off", 6, 1
    ldr d0, [x19, #PL_VEL+8]
    NEAR "off onto the ground: no speed left", 0, 0
    ADR x10, leave_flags
    str wzr, [x10]

    ; ---- leaving spectator: gm.rs set_mode, world_movement.rs in_range_of_ground
    SPAWN 0.5, 80, 0.5
    MODE 3
    MODE 1
    ISMODE "creative after spectator", 1, 3
    FLAG "flies on in the air", PF_FLY, 1
    LDWT w0, _ent_g+G_PFLAGS
    IS "entities see a creative player", 4
    SPAWN 0.5, 64.5, 0.5
    MODE 3
    MODE 1
    FLAG "lands half a block above the ground", PF_FLY, 0
    SPAWN 0.5, 65, 0.5
    MODE 3
    MODE 1
    FLAG "flies a whole block above it", PF_FLY, 1
    FILL -2, 2, 60, 70, -2, 2, B_STONE
    SPAWN 0.5, 64, 0.5
    MODE 3
    MODE 1
    FLAG "flies on inside a block", PF_FLY, 1
    bl reset
    SPAWN 0.5, 80, 0.5
    MODE 3
    MODE 2
    ISMODE "adventure after spectator", 2, 3
    FLAG "adventure does not fly", PF_FLY, 0
    LDWT w0, _ent_g+G_PFLAGS
    IS "adventure is nothing special to entities", 0
    MODE 9
    ISMODE "an unknown mode is survival", 0, 2

    ; ---- flight through everything
    FILL -14, 14, 60, 90, -14, 46, B_STONE
    SPAWN 0.5, 70, 0.5
    MODE 3
    TICKS 100, 0                        ; nothing pushes or crushes
    POSNEAR "hangs in stone", 1, 70, 0
    FLAG "hangs, not on the ground", PF_GROUND, 0
    SPAWN 0.5, 70, 0.5
    MODE 3
    TICKS 40, IN_FWD
    mov x0, #PL_POS+16
    mov w1, #IN_FWD
    bl travelled
    NEAR "through stone as fast as in air", 10.781493, 0.0001
    POSNEAR "straight on", 1, 70, 0
    FLAG "no wall", PF_HCOLLIDE, 0
    SPAWN 0.5, 70, 0.5
    MODE 3
    TICKS 20, IN_JUMP
    mov x0, #PL_POS+8
    mov w1, #IN_JUMP
    bl travelled
    NEAR "up at 0.15/(1-0.6) a tick", 7.5, 0.001
    TICKS 20, IN_SNEAK
    mov x0, #PL_POS+8
    mov w1, #IN_SNEAK
    bl travelled
    NEAR "down as fast", -7.5, 0.001
    FLAG "does not crouch", PF_SNEAK, 0
    ldr s0, [x19, #PL_EYE]
    fcvt d0, s0
    NEAR "eyes stay up", 1.62, 0.0001

    ; ---- the wheel (mouse: clamp(speed + steps * 0.005, 0, 0.2))
    mov w0, #6
    CKCALL _gm_wheel
    LDWT w0, _player_fly_speed
    fmov s0, w0
    fcvt d0, s0
    NEAR "six steps up", 0.08, 0.000001
    mov w0, #1000
    CKCALL _gm_wheel
    SPAWN 0.5, 70, -10.5
    MODE 3
    TICKS 1, 0
    TICKS 20, IN_FWD
    SPAWN 0.5, 70, -10.5
    MODE 3
    LDWT w0, _player_fly_speed
    fmov s0, w0
    fcvt d0, s0
    NEAR "at most 0.2", 0.2, 0.000001
    TICKS 1, IN_FWD
    POSNEAR "0.2 is four times as fast", 2, -10.304, 0.0001
    mov w0, #-1000
    CKCALL _gm_wheel
    LDWT w0, _player_fly_speed
    IS "never backwards", 0
    MODE 1
    LDWT w0, _player_fly_speed
    MOV32 w9, 0x3d4ccccd
    cmp w0, w9
    cset x0, eq
    CHECK "0.05 again afterwards", #0
    bl reset

    ; ---- coming with a mode: a save or a server
    mov w0, #3
    mov w1, #1
    CKCALL _gm_load
    ISMODE "loaded", 3, 1
    FLAG "loaded spectator flies", PF_FLY, 1
    mov w0, #2
    mov w1, #-1
    CKCALL _gm_load
    ISMODE "loaded without one before", 2, -1
    FLAG "loaded adventure player does not", PF_FLY, 0
    ADR x20, nw
    mov x0, x20
    bl _nbtw_init
    mov x0, x20
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x20
    CKCALL _gm_nbt_write
    ldr x0, [x20, #8]
    IS "no mode before, nothing written", 3
    MODE 1
    mov x0, x20
    CKCALL _gm_nbt_write
    mov x0, x20
    bl _nbtw_end
    ADR x0, nv
    ldp x1, x2, [x20]
    bl _nbtr_root
    mov x0, x19
    CKCALL _gm_enter
    LDWT w0, _gm_prev
    cmn w0, #1
    cset x0, eq
    CHECK "a new world knows none", #0
    ADR x0, nv
    CKCALL _gm_nbt_read
    ISMODE "previousPlayerGameType comes back", 1, 2

    ; ---- the open inventory follows creative, others stay
    ADR x9, calls
    str wzr, [x9, #4]
    MODE 0
    CALLS "nothing open", 1, 0
    ADR x9, _sv_open
    mov w10, #1
    str w10, [x9]
    MODE 1
    CALLS "opened anew for creative", 1, 1
    MODE 0
    CALLS "and for survival", 1, 2
    MODE 2
    CALLS "adventure has the same", 1, 2
    ADR x9, _sv_open
    str wzr, [x9]

    ; ---- asking for a mode
    CKCALL _gm_allowed
    IS "no cheats", 0
    mov w0, #1
    ADR x9, _save_ws
    str w0, [x9, #WS_COMMANDS]
    CKCALL _gm_allowed
    IS "cheats", 1
    mov w0, #3
    CKCALL _gm_request
    ISMODE "asked for spectator", 3, 2
    CALLS "said so", 2, 1
    ADR x0, calls+32
    CSTR x1, "gameMode.spectator"
    bl _strcmp
    IS "with its name", 0
    ADR x9, _gm_remote_fn
    ADR x10, remote
    str x10, [x9]
    mov w0, #1
    CKCALL _gm_request
    ISMODE "a server decides", 3, 2
    CALLS "the server was asked", 3, 1
    CALLS "for a mode", 4, 0
    CALLS "for creative", 5, 1
    ADR x9, _gm_remote_fn
    str xzr, [x9]

    ; ---- adventure (adv; gm.rs adventure_predicate_at)
    MODE 0
    RULE "survival breaks", can_break, wdirt, 0, stone, _gm_can_break, 1
    MODE 3
    RULE "a spectator breaks nothing", can_break, wstone, 0, stone, _gm_can_break, 0
    RULE "a spectator places nothing", can_place_on, wstone, 0, stone, _gm_can_use_state, 0
    MODE 2
    RULE "other block", can_break, wdirt, 0, stone, _gm_can_break, 0
    RULE "that block", can_break, wstone, 0, stone, _gm_can_break, 1
    RULE "no namespace", can_break, wbare, 0, stone, _gm_can_break, 1
    RULE "breaking is not placing", can_break, wstone, 0, stone, _gm_can_use_state, 0
    RULE "placing is not breaking", can_place_on, wstone, 0, stone, _gm_can_break, 0
    RULE "placing on it", can_place_on, wstone, 0, stone, _gm_can_use_state, 1
    RULE "placing on another", can_place_on, wdirt, 0, stone, _gm_can_use_state, 0
    RULE "a tag", can_break, wtag, 0, oak_log, _gm_can_break, 1
    RULE "a tag without a namespace", can_break, wtag2, 0, oak_log, _gm_can_break, 1
    RULE "not in the tag", can_break, wtag, 0, stone, _gm_can_break, 0
    RULE "one of a list", can_break, wlist, 0, stone, _gm_can_break, 1
    RULE "none of a list", can_break, wlist, 0, oak_log, _gm_can_break, 0
    RULE "the second predicate", can_break, wstone, 1, stone, _gm_can_break, 1
    RULE "neither predicate", can_break, wstone, 1, dirt, _gm_can_break, 0
    RULE "no blocks named: all", can_break, wnone, 0, dirt, _gm_can_break, 1
    RULE "state", can_break, waxis, 0, oak_log, _gm_can_break, 1
    RULE "other state", can_break, waxisx, 0, oak_log, _gm_can_break, 0
    RULE "no such property", can_break, wnoprop, 0, oak_log, _gm_can_break, 0
    RULE "range", can_break, wrange, 0, oak_leaves, _gm_can_break, 1
    RULE "out of range", can_break, wrange2, 0, oak_leaves, _gm_can_break, 0
    RULE "a range of words", can_break, wword, 0, oak_log, _gm_can_break, 0
    RULE "nbt is not compared", can_break, wnbt, 0, stone, _gm_can_break, 0
    mov x0, #0
    mov x1, #0
    bl give
    CSTR x0, "minecraft:stone"
    bl state
    mov w1, w0
    ADR x0, _sv_inv
    CKCALL _gm_can_break
    IS "a plain stack", 0
    ADR x0, _sv_inv
    bl _item_clear
    ADR x0, _sv_inv
    mov w1, #1
    CKCALL _gm_can_break
    IS "an empty hand", 0

    ; ---- what a spectator may look into (hand.rs block_opens_menu_at, block_interactable_for_spectator)
    OPENS "stone", stone, 0
    OPENS "crafting table", crafting_table, 1
    OPENS "furnace", furnace, 1
    OPENS "red shulker box", red_shulker_box, 1
    OPENS "chest", chest, 1
    OPENS "copper chest", copper_chest, 1
    OPENS "lectern without a book", lectern, 0
    OPENS "ender chest", ender_chest, 0
    OPENS "door", oak_door, 0
    OPENS "nether portal", nether_portal, 2
    ADR x9, blocked
    mov w10, #1
    str w10, [x9]
    OPENS "blocked chest", chest, 0
    OPENS "a barrel has no lid", barrel, 1
    ; outline: survival always, adventure by the item, a spectator by the block
    CSTR x0, "minecraft:stone"
    bl state
    mov w20, w0
.macro OUTLINE what, want
    stp xzr, xzr, [sp]
    mov x0, sp
    mov w1, w20
    CKCALL _gm_outline
    IS "\what", \want
.endm
    MODE 0
    OUTLINE "outline in survival", 1
    MODE 2
    OUTLINE "no outline in adventure", 0
    CSTR x0, "minecraft:can_place_on"
    ADR x1, wstone
    mov w2, #0
    bl give
    OUTLINE "outline where it can be placed", 1
    ADR x9, _gm_item_fn                 ; a server's item is read by somebody else: here one that knows no block
    ADR x10, other_item
    str x10, [x9]
    OUTLINE "the item as the hook has it", 0
    mov w0, w20
    CKCALL _gm_may_break
    IS "and for breaking", 0
    ADR x9, _gm_item_fn
    str xzr, [x9]
    OUTLINE "without it as before", 1
    MODE 3
    OUTLINE "no outline for a spectator", 0
    CSTR x0, "minecraft:crafting_table"
    bl state
    mov w20, w0
    OUTLINE "outline of a menu", 1
    ; ---------------- the menu bar (spectator_menu.rs; players A, B, C and what happens to them are its tests')
    ADR x9, _gm_remote_fn
    str xzr, [x9]
    ADR x9, _ui
    ADR x10, opts
    str x10, [x9, #UI_OPT]
    ADR x9, _gui
    mov w10, #320
    mov w11, #240
    stp w10, w11, [x9, #GU_W]
    MODE 0
    MODE 3
    CLOCK 100000
    ERASE
    mov w0, #1
    CKCALL _gm_draw
    LDWT w0, log_n
    IS "no menu, nothing drawn", 0
    PRESS 3                             ; opens only
    SLOT "own world: nobody to go to", 0, 4, 0
    SLOT "own world: no teams", 1, 5, 0
    SLOT "empty", 2, 0, 0
    SLOT "no next page", 7, 3, 0
    SLOT "close", 8, 1, 1
    CKCALL _gm_alpha
    SBITS "all there", s0, 0x3f800000
    mov w0, #1
    CKCALL _gm_draw
    DREW "bar", 1, 69, 218, 182, 22, 0xffffffff, "gui/sprites/hud/hotbar"
    DREW "dimmed player item", 1, 72, 221, 16, 16, 0xff3f3f3f, "gui/sprites/spectator/teleport_to_player"
    DREW "dimmed team item", 1, 92, 221, 16, 16, 0xff3f3f3f, "gui/sprites/spectator/teleport_to_team"
    DREW "dimmed arrow", 1, 212, 221, 16, 16, 0xff3f3f3f, "gui/sprites/spectator/scroll_right"
    DREW "cross", 1, 232, 221, 16, 16, 0xffffffff, "gui/sprites/spectator/close"
    DREW "its key", 3, 243, 230, 0, 0, 0xffffffff, "9"
    ; 25 letters of 6 pixels: (320 - 150) / 2
    DREW "prompt", 3, 85, 205, 0, 0, 0xffffffff, "spectatorMenu.root.prompt"
    DREW "behind it", 4, 83, 203, 154, 13, 0x7f000000, ""
    LDWT w0, log_n
    IS "that is all", 8
    ; a wheel step down goes to the first usable slot: only Close is
    mov w0, #-1
    CKCALL _gm_scroll
    ERASE
    mov w0, #1
    CKCALL _gm_draw
    DREW "frame around close", 1, 228, 217, 24, 23, 0xffffffff, "gui/sprites/hud/hotbar_selection"
    DREW "its name", 3, 103, 205, 0, 0, 0xffffffff, "spectatorMenu.close"
    CLOCK 104000                        ; a second into the fade: half
    CKCALL _gm_alpha
    SBITS "half gone", s0, 0x3f000000
    ERASE
    mov w0, #1
    CKCALL _gm_draw
    DREW "sinks", 1, 69, 229, 182, 22, 0x7fffffff, "gui/sprites/hud/hotbar"
    CLOCK 105000
    CKCALL _gm_alpha
    SBITS "gone", s0, 0
    PRESS -1                            ; the middle button opens a new one
    PRESS -1                            ; nothing is picked
    SLOT "still open", 8, 1, 1
    PRESS 8
    PRESS 8
    CKCALL _gm_alpha
    SBITS "closed", s0, 0
    ; the wheel without a menu is the speed
    mov w0, #1
    CKCALL _gm_scroll
    ADR x9, _player_fly_speed
    ldr s0, [x9]
    SBITS "speed 0.055", s0, 0x3d6147ae

    ; players of a server
    ADR x9, _gm_remote_fn
    ADR x10, remote
    str x10, [x9]
    mov w0, #0
    mov x1, #0
    mov x2, #2
    mov w3, #0
    CSTR x4, "Bob"
    bl player
    mov w0, #1
    mov x1, #0
    mov x2, #1
    mov w3, #1
    CSTR x4, "Ann"
    bl player
    mov w0, #2
    mov x1, #0
    mov x2, #3
    mov w3, #3
    CSTR x4, "Cat"
    bl player
    PRESS 0
    SLOT "somebody to go to", 0, 4, 1
    PRESS 0
    PRESS 0
    NAMED "Ann is first", 0, "Ann"
    NAMED "then Bob", 1, "Bob"
    SLOT "a spectator is not listed", 2, 0, 0
    ERASE
    mov w0, #1
    CKCALL _gm_draw
    DREW "Ann's face", 2, 74, 223, 12, 12, 0xffffffff, "Ann"
    DREW "prompt for players", 3, 73, 205, 0, 0, 0xffffffff, "spectatorMenu.teleport.prompt"
    ; Ann spectates, Bob leaves, Cat plays
    ADR x9, players
    str xzr, [x9, #P_UUID+8]
    mov w10, #3
    str w10, [x9, #128+P_MODE]
    str wzr, [x9, #256+P_MODE]
    SLOT "Ann cannot be reached", 0, 6, 0
    SLOT "Bob as he was", 1, 6, 1
    SLOT "Cat is not added", 2, 0, 0
    ADR x9, calls
    str wzr, [x9, #12]
    PRESS 0
    PRESS 0
    CALLS "no teleport to Ann", 3, 0
    PRESS 1
    CALLS "picked only", 3, 0
    PRESS -1
    CALLS "teleport to Bob", 3, 1
    CALLS "what: teleport", 4, 1
    ; order of UUID.compareTo: signed halves; and pages of six
    MODE 0
    MODE 3
    mov w0, #0
    MOV64 x1, 0x8000000000000000
    mov x2, #5
    mov w3, #0
    CSTR x4, "Neg"
    bl player
    PRESS 0
    PRESS 0
    PRESS 0
    NAMED "negative first", 0, "Neg"
    NAMED "then Cat", 1, "Cat"

    ; ---------------- F3, F3+N and the switcher (debug_keys.rs, game_mode_switcher.rs tests)
    ADR x9, _gm_remote_fn
    str xzr, [x9]
    ADR x9, _save_ws
    mov w10, #1
    str w10, [x9, #WS_COMMANDS]
    MODE 1
    ADR x9, _gm_prev
    mov w10, #-1
    str w10, [x9]
    KEYSIS "F3 down", 1, 0, 1, 0, 0
    KEYSIS "F3 up: overlay", 0, 0, 0, 1, 0
    KEYSIS "nothing more", 0, 0, 0, 0, 0
    KEYSIS "N alone", 0, K_N, 0, 0, 0
    ISMODE "N alone does nothing", 1, -1
    KEYSIS "F3+N", 1, K_N, 1, 0, 0
    ISMODE "F3+N spectates", 3, 1
    KEYSIS "no overlay after it", 0, 0, 0, 0, 0
    KEYS 1, K_N, 1
    KEYS 0, 0, 0
    ISMODE "F3+N goes back", 1, 3
    KEYS 1, K_N, 1, 1
    ISMODE "not in a screen", 1, 3
    KEYSIS "a screen takes the keys", 0, 0, 0, 1, 1, 1
    ADR x9, _gm_prev
    mov w10, #-1
    str w10, [x9]
    KEYSIS "F3+F4", 1, K_F4, 1, 0, 1
    LDWT w0, _gm_switching
    IS "open", 1
    HOVER "creative starts at survival", 101, 89, 0
    HOVER "a still mouse", 101, 89, 0
    HOVER "a moved one", 102, 89, 1
    KEYSIS "F4 again", 1, K_F4, 0, 0, 1
    HOVER "survival", 102, 89, 0
    KEYS 1, K_F4, 0
    HOVER "adventure", 0, 0, 2
    KEYS 1, K_F4, 0
    HOVER "spectator", 0, 0, 3
    KEYS 1, K_F4, 0
    HOVER "creative", 0, 0, 1
    HOVER "left of the third", 162, 89, 1
    HOVER "right of it", 189, 89, 1
    HOVER "above", 163, 88, 1
    HOVER "below", 163, 115, 1
    HOVER "its last pixel", 188, 114, 2
    ERASE
    mov w0, #0
    CKCALL _gm_draw
    DREW "background", 6, 98, 62, 125, 75, 0xffffffff, "gui/container/gamemode_switcher"
    DREW "first slot", 1, 101, 89, 26, 26, 0xffffffff, "gui/sprites/gamemode_switcher/slot"
    DREW "last slot", 1, 194, 89, 26, 26, 0xffffffff, "gui/sprites/gamemode_switcher/slot"
    DREW "picked slot", 1, 163, 89, 26, 26, 0xffffffff, "gui/sprites/gamemode_switcher/selection"
    DREW "title", 3, 106, 69, 0, 0, 0xffffffff, "gameMode.adventure"
    DREW "icon", 5, 168, 94, 0, 0, 0, ""
    KEYSIS "F3 up", 0, 0, 0, 0, 1
    ISMODE "applied", 2, 1
    LDWT w0, _gm_switching
    IS "closed", 0
    KEYS 1, K_F4, 1
    KEYSIS "Escape", 1, K_ESC, 0, 0, 1
    KEYSIS "F3 up after it", 0, 0, 0, 0, 0
    ISMODE "not applied", 2, 1
    ADR x9, _save_ws
    str wzr, [x9, #WS_COMMANDS]
    ADR x9, calls
    str wzr, [x9, #8]
    KEYS 1, K_F4, 1
    LDWT w0, _gm_switching
    IS "not without permission", 0
    CALLS "but a line", 2, 1
    KEYS 1, K_N, 0
    KEYS 0, 0, 0
    CALLS "and another", 2, 2
    ISMODE "no change", 2, 1

    ; ---------------- the camera (lan_camera.rs camera_ends; remote_camera.rs mob_camera_entity)
    ADR x20, ent
    mov w9, #77
    str w9, [x20, #EN_ID]
    ADR x9, _lvl_main
    str x9, [x20, #EN_LEVEL]
    fmov s0, #20.0
    str s0, [x20, #EN_MAXHP]
    str s0, [x20, #EN_HEALTH]
    fmov d0, #4.0
    fmov d1, #8.0
    fmov d2, #5.0
    stp d0, d1, [x20, #EN_POS]
    str d2, [x20, #EN_POS+16]
    stp d1, d1, [x20, #EN_PREV]
    str d1, [x20, #EN_PREV+16]
    MOV32 w9, 0x432a0000                ; 170
    str w9, [x20, #EN_PHEADYAW]
    MOV32 w9, 0xc32a0000                ; -170: 20 degrees on
    str w9, [x20, #EN_HEADYAW]
    fmov s0, #10.0
    str wzr, [x20, #EN_PPITCH]
    str s0, [x20, #EN_PITCH]
    ADR x9, ent_on
    mov w10, #1
    str w10, [x9]
    mov x0, x20
    CKCALL _gm_set_camera
    LDWT w0, _gm_cam
    IS "only for a spectator", 0
    MODE 3
.macro CLICK
    ADR x0, ht
    ADR x1, ht
    ADR x2, _lvl_main
    fmov d0, #3.0
    CKCALL _gm_click
.endm
.macro WATCHES what, id, eyes=1             ; and postfx.s knows its type, or -1
    LDWT w0, _gm_cam
    IS "\what", \id
.if \eyes
    LDWT w0, eyes
    ldr w9, [x20, #EN_TYPE]
    mov w10, #\id
    cmp w10, #0
    csinv w9, w9, wzr, ne
    cmp w0, w9
    cset x0, eq
    CHECK "\what: whose colours", #0
.endif
.endm
    str wzr, [x19, #PL_INPUT]
    CLICK
    WATCHES "a click watches", 77
    ldp d0, d1, [x19, #PL_POS]
    fmov d2, #4.0
    fmov d3, #8.0
    fcmp d0, d2
    fccmp d1, d3, #0, eq
    cset x0, eq
    CHECK "the player is there", #0
    ldr s0, [x19, #PL_EYE]
    SBITS "its eyes", s0, 0x40200000
    fmov s0, #0.5
    CKCALL _gm_frame
    LDWT w0, eyes+4
    IS "postfx.s has its turn in a frame", 1
    ldr s0, [x19, #PL_YAW]
    fabs s0, s0
    SBITS "head halfway, over 180", s0, 0x43340000
    ldr s0, [x19, #PL_PITCH]
    SBITS "pitch halfway", s0, 0x40a00000
    mov w0, #1
    mov w1, #IN_FWD
    bl ticks
    CKCALL _gm_tick
    WATCHES "keys do not move it", 77
    ldr d0, [x19, #PL_POS+16]
    fmov d1, #5.0
    fcmp d0, d1
    cset x0, eq
    CHECK "put back", #0
    mov w0, #1
    mov w1, #IN_SNEAK
    bl ticks
    CKCALL _gm_tick
    WATCHES "sneaking ends it", 0
    ldr s0, [x19, #PL_EYE]
    SBITS "own eyes", s0, 0x3fcf5c29
    str wzr, [x19, #PL_INPUT]
    CLICK
    fmov d0, #1.0
    str d0, [x19, #PL_POS]              ; a teleport
    mov w0, #1
    mov w1, #0
    bl ticks
    CKCALL _gm_tick
    WATCHES "a teleport ends it", 0
    CLICK
    str wzr, [x20, #EN_HEALTH]
    mov w0, #1
    mov w1, #0
    bl ticks
    CKCALL _gm_tick
    WATCHES "its death ends it", 0
    fmov s0, #20.0
    str s0, [x20, #EN_HEALTH]
    CLICK
    MODE 1
    WATCHES "another mode ends it", 0

    ; the crosshair of a spectator
.macro CROSS what, want
    ADR x0, ht
    ADR x1, ht
    ADR x2, _lvl_main
    mov x3, #0
    mov w4, #0
    fmov d0, #3.0
    CKCALL _gm_crosshair
    IS "\what", \want
.endm
    CROSS "always in creative", 1
    MODE 3
    CROSS "not over a mob", 0
    CSTR x0, "minecraft:chest_minecart"
    bl _ent_find
    str w0, [x20, #EN_TYPE]
    CROSS "over a minecart with a chest", 1
    ADR x9, ent_on
    str wzr, [x9]
    CROSS "not over nothing", 0

    ; ---- the seat of a guest (docs/PARITY-serve.md): the host watches a mob with the menu and the switcher open
    mov w9, #1
    ADR x10, ent_on
    str w9, [x10]
    ADR x10, _save_ws
    str w9, [x10, #WS_COMMANDS]
    MODE 1
    MODE 3
    mov w0, #1
    CKCALL _gm_scroll                   ; faster
    LDWT w0, _player_fly_speed
    ADR x9, seat
    str w0, [x9, #128]
    mov x0, x20
    CKCALL _gm_set_camera
    WATCHES "the host watches", 77
    mov w0, #-1
    CKCALL _gm_hotbar
    KEYS 1, K_F4, 1
    ADR x9, calls
    str wzr, [x9, #8]
    str wzr, [x9, #28]
    bl seat_swap                        ; a guest with nothing set
    ADR x9, _gm_chat_fn
    ADR x10, guest_chat
    str x10, [x9]
    ADR x9, _gm_action_fn
    ADR x10, guest_action
    str x10, [x9]
    WATCHES "the guest does not", 0, 0
    fmov d0, #6.0                       ; it watches from somewhere else
    str d0, [x20, #EN_POS]
    mov x0, x20
    CKCALL _gm_set_camera
    WATCHES "until it does", 77, 0
    fmov d0, #4.0
    str d0, [x20, #EN_POS]
    mov w0, #1
    CKCALL _gm_request                  ; out of spectator: this puts menu, switcher and camera away
    ISMODE "the guest's mode", 1, 3
    CSTR x0, "x"
    CKCALL _gm_refuse
    LDWT w0, guest
    IS "the guest is told", 1
    LDWT w0, guest+4
    IS "over the hotbar too", 1
    CALLS "not in the host's chat", 2, 0
    CALLS "nor over its hotbar", 7, 0
    LDWT w0, _gm_switching
    IS "the host's switcher stays", 1
    CKCALL _gm_alpha
    fcmp s0, #0.0
    cset w0, gt
    IS "and its menu", 1
    bl seat_swap
    ADR x9, _gm_chat_fn
    str xzr, [x9]
    ADR x9, _gm_action_fn
    str xzr, [x9]
    mov w9, #3
    str w9, [x19, #PL_MODE]             ; PL has its own place in the seat
    ISMODE "the host as before", 3, 1
    WATCHES "still watching", 77, 0
    LDWT w0, _player_fly_speed
    LDWT w9, seat+128
    cmp w0, w9
    MOV32 w10, 0x3d4ccccd
    ccmp w0, w10, #4, eq
    cset w0, ne
    IS "as fast as before, not 0.05", 1
    fmov d0, #4.0
    fmov d1, #8.0
    fmov d2, #5.0
    stp d0, d1, [x19, #PL_POS]
    str d2, [x19, #PL_POS+16]
    stp d0, d1, [x19, #PL_PREV]         ; as _player_tick leaves it
    str d2, [x19, #PL_PREV+16]
    str wzr, [x19, #PL_INPUT]
    CKCALL _gm_tick
    WATCHES "it is where it was put", 77, 0
    mov w9, #IN_SNEAK
    str w9, [x19, #PL_INPUT]
    CKCALL _gm_tick
    WATCHES "sneaking still ends it", 0, 0
    str wzr, [x19, #PL_INPUT]
    MODE 1
    LDWT w0, _gm_switching
    IS "its own change closes the switcher", 0
    CKCALL _gm_alpha
    fcmp s0, #0.0
    cset w0, gt
    IS "and the menu", 0
    CSTR x0, "x"
    CKCALL _gm_refuse
    CALLS "its own line", 7, 1

    ; F4 with F3 is never the key for a creeper's eyes (postfx.s), also where the switcher is refused
.macro LEFT what, key, want
    ADR x9, is
    ldrb w0, [x9, #IS_PRESSED + (\key >> 3)]
    ubfx w0, w0, #(\key & 7), #1
    IS "\what", \want
.endm
    ADR x9, _save_ws
    str wzr, [x9, #WS_COMMANDS]
    KEYS 0, 0, 0
    KEYS 1, K_F4, 1
    LDWT w0, _gm_switching
    IS "no switcher without commands", 0
    LEFT "F3+F4 is taken all the same", K_F4, 0
    LEFT "F3 is not", K_F3, 1
    KEYS 1, K_N, 0
    LEFT "F3+N is taken", K_N, 0
    KEYS 0, 0, 0
    KEYS 0, K_F4, 0
    LEFT "F4 alone goes on", K_F4, 1
    KEYS 1, K_F4, 0, 1
    LEFT "a screen keeps it", K_F4, 1

    CSTR x0, "gamemode"
    bl _t_done
    LEAVE
