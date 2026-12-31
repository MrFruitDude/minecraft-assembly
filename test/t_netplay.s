; net.s and play.s together against a real server: a player without a screen that does what it is told.
; Build: ASFLAGS="-Wa,-defsym,TEST_ENDPOINTS=1" TN=netplay tools/t.sh net play chunkwire netbuf netcrypt nbt rng json http pack item entity ../test/stub_piston jmath
; Run: tools/mpserver/start.sh --seed 5 -- python3 -B tools/mock_mc_server.py live, which gives the commands and asks the server.
; MP_PORT the port on 127.0.0.1, MCASM_NET_NAME the player. One command a line on stdin, answers on stdout:
;   goto X Y Z | look X Y Z | dig X Y Z | place X Y Z BLOCK | watch X Y Z | block X Y Z | where | players | chat TEXT | leave
.set PLAY_DEFS_ONLY, 1
.include "../play.s"
.include "test.inc"

.set CWC_CTX, 0
.set CWC_BEGIN, 8
.set CWC_SECTION, 16
.set CWC_END, 56
.set CWC_FORGET, 72
.set CWC_NSTATES, 80
.set CWC_NBIOMES, 84
.set CWC_NSECT, 88
.set CWC_SIZE, 96
.set RG_COUNT, 16
; one chunk: {u32 used, i32 cx, cz, sections, u16 states[24*4096]}
.set W_STATES, 16
.set W_SIZE, 16 + 24*8192
.zerofill __DATA,__bss,world,W_SIZE*1024,14
.zerofill __DATA,__bss,wcur,8,3
.zerofill __DATA,__bss,pcb,PCB_SIZE,3
.zerofill __DATA,__bss,cwc,CWC_SIZE,3
.zerofill __DATA,__bss,lvl,LVL_SIZE,4
.zerofill __DATA,__bss,vt,VT_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,inbuf,4096,4
.zerofill __DATA,__bss,word,64,3
.zerofill __DATA,__bss,bname,512,3
.zerofill __DATA,__bss,arg,24,3                 ; f64[3]
.zerofill __DATA,__bss,s,128,4
.set S_NIN, 0                   ; bytes in inbuf
.set S_ACT, 8                   ; 0 idle, 1 walking, 2 digging, 3 waiting for the server's word, 4 settling
.set S_WAIT, 12                 ; ticks left
.set S_POS, 16                  ; i32[3] the block in work
.set S_WATCH, 32                ; i32[3]
.set S_CHUNKS, 48               ; chunks, sections that came
.set S_SECTS, 56
.set S_PROG, 64                 ; f32 digging
.set S_TPS, 68                  ; teleports
.set S_NSET, 72                 ; block changes
.set S_PLAYERT, 80              ; the player entity type
.set S_NEXT, 88                 ; when the next tick is due
.set S_LOADED, 96
.set S_NIDS, 100
.zerofill __DATA,__bss,ids,64*4,3               ; entity ids of players that were spawned

.macro PUSH
    stp x29, x30, [sp, #-16]!
    mov x29, sp
.endm
.macro POP
    ldp x29, x30, [sp], #16
    ret
.endm
.macro SAY text                 ; variadic arguments are on the stack already
    CSTR x0, "\text"
    bl _printf
    mov x0, #0
    bl _fflush
.endm

.text
; projectile.s is not linked here: its table version of atan2, close enough for these tests
.globl _proj_atan2
.p2align 2
_proj_atan2:
    b _atan2

.p2align 2
; ---------------------------------------------------------------- the world
.macro WAT cx, cz               ; -> x9. Clobbers x10
    and w9, \cx, #31
    and w10, \cz, #31
    orr w9, w10, w9, lsl #5
    MOV32 w10, W_SIZE
    umull x9, w9, w10
    ADR x10, world
    add x9, x10, x9
.endm
; cell(w1 x, w2 y, w3 z) -> x0 its u16, or 0 when there is none. Clobbers x4, x5, x9-x12
cell:
    asr w4, w1, #4
    asr w5, w3, #4
    WAT w4, w5
    mov x0, #0
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    cmp w10, #1
    ccmp w11, w4, #0, eq
    ccmp w12, w5, #0, eq
    b.ne 1f
    add w10, w2, #64
    cmp w10, #384
    b.hs 1f
    and w11, w1, #15
    and w12, w3, #15
    orr w11, w11, w12, lsl #4
    orr w11, w11, w10, lsl #8
    add x0, x9, #W_STATES
    add x0, x0, x11, lsl #1
1:  ret
FN _lvl_get
    PUSH
    bl cell
    cbz x0, 1f
    ldrh w0, [x0]
1:  POP
FN _lvl_set
    PUSH
    mov w13, w4
    bl cell
    cbz x0, 1f
    ldrh w9, [x0]
    strh w13, [x0]
    mov w0, w9
    POP
1:  mov w0, #-1
    POP
FN _lvl_loaded
    PUSH
    mov w3, w2
    mov w2, #0
    bl cell
    cmp x0, #0
    cset w0, ne
    POP
FN _lvl_height
    ENTER
    mov w19, w1
    mov w20, w2
    mov w21, #319
1:  mov w1, w19
    mov w2, w21
    mov w3, w20
    bl cell
    cbz x0, 2f
    ldrh w9, [x0]
    cbnz w9, 2f
    sub w21, w21, #1
    cmn w21, #64
    b.ge 1b
2:  add w0, w21, #1
    LEAVE

FN _lvl_sound
    ret
FN _phys_collide                ; the server moves its entities, not this client
    ENTER
    mov x0, #0
    CHECK "local physics for the server's entities", #0
    LEAVE

on_begin:                       ; light and biomes are not kept
    cbnz w3, 1f
    WAT w1, w2
    ADR x10, wcur
    str x9, [x10]
    mov w10, #1
    stp w10, w1, [x9]
    stp w2, wzr, [x9, #8]
    mov w0, #0
    ret
1:  mov w0, #1
    ret
on_section:
    PUSH
    ADR x9, wcur
    ldr x9, [x9]
    ldr w10, [x9, #12]
    add w10, w10, #1
    str w10, [x9, #12]
    add x0, x9, #W_STATES
    ubfiz x1, x1, #13, #32
    add x0, x0, x1
    mov x1, x2
    mov x2, #8192
    bl _memcpy
    ADR x9, s
    ldr x10, [x9, #S_SECTS]
    add x10, x10, #1
    str x10, [x9, #S_SECTS]
    POP
on_end:
    cbnz w3, 1f
    ADR x9, s
    ldr x10, [x9, #S_CHUNKS]
    add x10, x10, #1
    str x10, [x9, #S_CHUNKS]
1:  ret
on_forget:
    WAT w1, w2
    str wzr, [x9]
    ret

; statename(w0 state) -> x0 "minecraft:name[a=b,c=d]" in bname
statename:
    ENTER 32
    mov w19, w0
    bl _st_rec
    ldrh w20, [x0, #ST_BLOCK]
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    add x20, x0, x20, lsl #6
    ldr w0, [x20, #BK_NAME]
    bl _pack_str
    mov x1, x0
    ADR x0, bname
    mov x2, #512
    bl _strlcpy
    mov w0, #SEC_PROPS
    mov x1, #0
    bl _pack_sec
    ldr w9, [x20, #BK_PROP0]
    add x21, x0, x9, lsl #4
    ldrh w22, [x20, #BK_NPROPS]
    mov w23, #0
1:  cmp w23, w22
    b.hs 2f
    ldr w0, [x21, #PR_NAME]
    bl _pack_str
    mov x24, x0
    mov x1, x0
    mov w0, w19
    bl _st_get_str
    CSTR x9, "["
    CSTR x10, ","
    cmp w23, #0
    csel x9, x9, x10, eq
    stp x9, x24, [sp]
    str x0, [sp, #16]
    ADR x0, bname
    bl _strlen
    ADR x9, bname
    add x0, x9, x0
    mov x1, #128
    CSTR x2, "%s%s=%s"
    bl _snprintf
    add x21, x21, #PR_SIZE
    add w23, w23, #1
    b 1b
2:  cbz w22, 3f
    ADR x0, bname
    CSTR x1, "]"
    mov x2, #512
    bl _strlcat
3:  ADR x0, bname
    LEAVE

; ---------------------------------------------------------------- what play.s tells us
on_enter:
    ENTER 32
    mov x19, x0
    stp x1, x3, [sp]
    SAY "enter %s %d\n"
    ADR x9, world
    mov w10, #1024
    MOV32 w11, W_SIZE
1:  str wzr, [x9]
    add x9, x9, x11
    subs w10, w10, #1
    b.ne 1b
    mov w9, #-64
    mov w10, #384
    stp w9, w10, [x19, #LVL_MINY]
    mov w9, #1
    str w9, [x19, #LVL_FLAGS]
    ADR x9, cwc
    mov w10, #24
    str w10, [x9, #CWC_NSECT]
    mov x0, x19
    LEAVE
on_set: ; (level, x, y, z, state, kind)
    ENTER 48
    mov w19, w1
    mov w20, w2
    mov w21, w3
    mov w22, w4
    mov w23, w5
    bl _lvl_set
    ADR x9, s
    ldr x10, [x9, #S_NSET]
    add x10, x10, #1
    str x10, [x9, #S_NSET]
    ldp w10, w11, [x9, #S_WATCH]
    ldr w12, [x9, #S_WATCH + 8]
    cmp w10, w19
    ccmp w11, w20, #0, eq
    ccmp w12, w21, #0, eq
    b.ne 1f
    mov w0, w22
    bl statename
    sxtw x19, w19
    sxtw x20, w20
    sxtw x21, w21
    stp x19, x20, [sp]
    stp x21, x0, [sp, #16]
    str x23, [sp, #32]
    SAY "set %ld %ld %ld %s kind %ld\n"
1:  LEAVE
on_chat: ; (ctx, kind, text, len, uuid)
    ENTER 16
    mov w1, w1
    stp x1, x2, [sp]
    SAY "chat %ld %s\n"
    LEAVE
on_text:
    ENTER 16
    mov w1, w1
    stp x1, x2, [sp]
    SAY "text %ld %s\n"
    LEAVE
on_spawn: ; (ctx, EN*, data)
    ENTER 32
    ADR x19, s
    ldr w9, [x1, #EN_TYPE]
    ldr w10, [x19, #S_PLAYERT]
    cmp w9, w10
    b.ne 1f
    ldr w20, [x1, #EN_ID]
    ldr w9, [x19, #S_NIDS]
    cmp w9, #64
    b.hs 1f
    ADR x10, ids
    str w20, [x10, x9, lsl #2]
    add w9, w9, #1
    str w9, [x19, #S_NIDS]
    add x0, x1, #EN_UUID
    bl _play_info
    CSTR x9, "?"
    cmp x0, #0
    add x0, x0, #PI_NAME
    csel x9, x9, x0, eq
    stp x20, x9, [sp]
    SAY "player appears %ld %s\n"
1:  LEAVE
on_remove: ; (ctx, EN*)
    ENTER 16
    ADR x19, s
    ldr w9, [x1, #EN_TYPE]
    ldr w10, [x19, #S_PLAYERT]
    cmp w9, w10
    b.ne 1f
    ldr w9, [x1, #EN_ID]
    str x9, [sp]
    SAY "player goes %ld\n"
1:  LEAVE
on_moved: ; (ctx, kind)
    ENTER 32
    cmp w1, #PV_TELEPORT
    b.ne 1f
    ADR x9, s
    ldr w10, [x9, #S_TPS]
    add w10, w10, #1
    str w10, [x9, #S_TPS]
1:  ADR x9, _play_me
    ldp x10, x11, [x9, #PM_POS]
    ldr x12, [x9, #PM_POS + 16]
    mov w1, w1
    stp x1, x10, [sp]
    stp x11, x12, [sp, #16]
    SAY "moved %ld to %.6f %.6f %.6f\n"
    LEAVE
on_state: ; (ctx, what, value)
    ENTER 16
    mov w19, w1
    mov w1, w1
    sxtw x2, w2
    stp x1, x2, [sp]
    SAY "state %ld %ld\n"
    cmp w19, #PS_REGISTRIES
    b.ne 1f
    CSTR x0, "worldgen/biome"
    bl _net_reg
    cbz x0, 1f
    ldr w9, [x0, #RG_COUNT]
    ADR x10, cwc
    str w9, [x10, #CWC_NBIOMES]
1:  cmp w19, #PS_LOADED
    b.ne 2f
    ADR x9, s
    mov w10, #1
    str w10, [x9, #S_LOADED]
2:  LEAVE

; ---------------------------------------------------------------- the player's hands and feet
; face(x0 i32 pos[3]): looks at the middle of a block
face:
    ENTER
    ADR x19, _play_me
    ldp w9, w10, [x0]
    ldr w11, [x0, #8]
    fmov d3, #0.5
    scvtf d8, w9
    scvtf d9, w10
    scvtf d10, w11
    fadd d8, d8, d3
    fadd d9, d9, d3
    fadd d10, d10, d3
    ldp d0, d1, [x19, #PM_POS]
    ldr d2, [x19, #PM_POS + 16]
    fsub d8, d8, d0
    fsub d9, d9, d1
    MOV64 x9, 0x3ff9eb851eb851ec    ; 1.62, the eyes
    fmov d3, x9
    fsub d9, d9, d3
    fsub d10, d10, d2
    fneg d0, d8
    fmov d1, d10
    bl _atan2
    MOV64 x9, 0x404ca5dc1a63c1f8    ; 180 / pi
    fmov d11, x9
    fmul d0, d0, d11
    fcvt s0, d0
    str s0, [x19, #PM_YAW]
    fmul d1, d8, d8
    fmadd d1, d10, d10, d1
    fsqrt d1, d1
    fmov d0, d9
    bl _atan2
    fmul d0, d0, d11
    fneg d0, d0
    fcvt s0, d0
    str s0, [x19, #PM_PITCH]
    LEAVE

; tick(): docs/PARITY-play.md, "What main has to do", 4
tick:
    ENTER 48
    ADR x19, s
    ADR x20, _play_me
    bl _play_tick_start
    cbz w0, 9f
    ; the player's own tick: it stands on the floor, walks when told and digs what it was told to
    ldr d0, [x20, #PM_POS]
    str d0, [x20, #PM_PREV]
    ldr d0, [x20, #PM_POS + 8]
    str d0, [x20, #PM_PREV + 8]
    ldr d0, [x20, #PM_POS + 16]
    str d0, [x20, #PM_PREV + 16]
    mov w9, #1
    str w9, [x20, #PM_GROUND]
    ldr w9, [x19, #S_ACT]
    cmp w9, #1
    b.eq 1f
    cmp w9, #2
    b.eq 2f
    b 8f
1:  ADR x9, arg
    ldp d0, d1, [x9]
    ldr d2, [x9, #16]
    ldp d3, d4, [x20, #PM_POS]
    ldr d5, [x20, #PM_POS + 16]
    fsub d6, d0, d3
    fsub d7, d2, d5
    fmul d16, d6, d6
    fmadd d16, d7, d7, d16
    fsqrt d16, d16
    MOV64 x9, 0x3fc999999999999a    ; 0.2 a tick
    fmov d17, x9
    fcmp d16, d17
    b.le 11f
    fdiv d17, d17, d16
    fmadd d3, d6, d17, d3
    fmadd d5, d7, d17, d5
    str d3, [x20, #PM_POS]
    str d5, [x20, #PM_POS + 16]
    b 8f
11: stp d0, d1, [x20, #PM_POS]
    str d2, [x20, #PM_POS + 16]
    mov w9, #4
    mov w10, #6
    stp w9, w10, [x19, #S_ACT]
    b 8f
2:  ldr w0, [x19, #S_WAIT]          ; 1 on the click
    str wzr, [x19, #S_WAIT]
    add x1, x19, #S_POS
    mov w2, #1
    ldr s0, [x19, #S_PROG]
    bl _play_dig
    mov w21, w0
    tbz w21, #0, 21f
    bl _play_swing
21: tbz w21, #1, 8f
    mov w9, #3
    mov w10, #6
    stp w9, w10, [x19, #S_ACT]
8:  bl _play_send_state
    bl _play_tick_entities
    ldr w9, [x19, #S_ACT]
    cmp w9, #3
    b.lo 9f
    ldr w10, [x19, #S_WAIT]
    sub w10, w10, #1
    str w10, [x19, #S_WAIT]
    cmp w10, #0
    b.gt 9f
    cmp w9, #3
    b.ne 81f
    mov w0, #4                      ; predictions the server has not answered yet
    bl _play_count
    cbz x0, 81f
    ldr w10, [x19, #S_WAIT]
    cmn w10, #100
    b.gt 9f
    str x0, [sp]
    SAY "error: %ld predictions without an answer\n"
81: str wzr, [x19, #S_ACT]
    SAY "done\n"
9:  bl _play_tick_end
    LEAVE

; ---------------------------------------------------------------- commands
; command(x0 line): x0 = 1 to leave
command:
    ENTER 96
    mov x19, x0
    ADR x20, s
    ADR x21, _play_me
    ADR x22, arg
    ADR x9, word
    str wzr, [x9]
    add x10, x22, #8
    add x11, x22, #16
    ADR x12, bname
    strb wzr, [x12]
    stp x9, x22, [sp]
    stp x10, x11, [sp, #16]
    str x12, [sp, #32]
    CSTR x1, "%15s %lf %lf %lf %200s"
    bl _sscanf
    ldp d0, d1, [x22]
    ldr d2, [x22, #16]
    fcvtms w23, d0
    fcvtms w24, d1
    fcvtms w25, d2
.macro VERB text, label
    ADR x0, word
    CSTR x1, "\text"
    bl _strcmp
    cbz w0, \label
.endm
    VERB "leave", 90f
    VERB "goto", 10f
    VERB "watch", 20f
    VERB "look", 30f
    VERB "dig", 40f
    VERB "place", 50f
    VERB "block", 60f
    VERB "where", 70f
    VERB "players", 80f
    VERB "chat", 85f
    SAY "error: what?\n"
    b 99f
10: mov w9, #1
    str w9, [x20, #S_ACT]
    b 99f
20: stp w23, w24, [x20, #S_WATCH]
    str w25, [x20, #S_WATCH + 8]
    b 98f
30: stp w23, w24, [x20, #S_POS]
    str w25, [x20, #S_POS + 8]
    add x0, x20, #S_POS
    bl face
    mov w9, #4
    mov w10, #3
    stp w9, w10, [x20, #S_ACT]
    b 99f
40: stp w23, w24, [x20, #S_POS]
    str w25, [x20, #S_POS + 8]
    add x0, x20, #S_POS
    bl face
    mov w1, w23
    mov w2, w24
    mov w3, w25
    bl _lvl_get
    bl _st_rec
    ldr s0, [x0, #ST_HARD]          ; by hand, on what a hand may take: 1 / hardness / 30 a tick
    fmov s1, #30.0
    fmul s0, s0, s1
    fmov s1, #1.0
    fdiv s0, s1, s0
    str s0, [x20, #S_PROG]
    mov w9, #2
    mov w10, #1
    stp w9, w10, [x20, #S_ACT]
    b 99f
50: ; on top of the block below
    sub w9, w24, #1
    stp w23, w9, [x20, #S_POS]
    str w25, [x20, #S_POS + 8]
    add x0, x20, #S_POS
    bl face
    bl _play_send_state             ; the server looks at where we look
    ADR x0, bname
    bl _st_find
    mov w26, w0
    mov w0, #0
    add x1, x20, #S_POS
    mov w2, #1
    fmov s0, #0.5
    fmov s1, #1.0
    fmov s2, #0.5
    mov w3, #0
    bl _play_use_on
    mov w0, w23
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _play_predict
    bl _play_swing
    mov w9, #3
    mov w10, #6
    stp w9, w10, [x20, #S_ACT]
    b 99f
60: mov w1, w23
    mov w2, w24
    mov w3, w25
    bl cell
    CSTR x9, "none"
    cbz x0, 61f
    ldrh w0, [x0]
    bl statename
    mov x9, x0
61: str x9, [sp]
    SAY "block %s\n"
    b 99f
70: ldp x9, x10, [x21, #PM_POS]
    ldr x11, [x21, #PM_POS + 16]
    stp x9, x10, [sp]
    ADR x12, vt
    ldr s0, [x12, #VT_HEALTH]
    fcvt d0, s0
    str x11, [sp, #16]
    str d0, [sp, #24]
    ldr w9, [x12, #VT_FOOD]
    ldr w10, [x21, #PM_MODE]
    stp x9, x10, [sp, #32]
    ldr w9, [x20, #S_TPS]
    ldr w10, [x21, #PM_SEL]
    ADR x11, iv
    add x11, x11, x10, lsl #5
    ldr w0, [x11, #SK_ITEM]
    ldr w10, [x11, #SK_COUNT]
    stp x9, x10, [sp, #48]
    CSTR x9, "minecraft:item"
    mov w1, w0
    mov x0, x9
    bl _reg_name
    str x0, [sp, #64]
    SAY "where %.9f %.9f %.9f health %.1f food %ld mode %ld teleports %ld holds %ld %s\n"
    b 99f
80: mov w23, #0
81: ldr w9, [x20, #S_NIDS]
    cmp w23, w9
    b.hs 98f
    ADR x9, ids
    ldr w24, [x9, w23, uxtw #2]
    add w23, w23, #1
    mov w0, w24
    bl _play_ent
    cbz x0, 81b
    ldp x9, x10, [x0, #EN_POS]
    ldr x11, [x0, #EN_POS + 16]
    stp x9, x10, [sp, #16]
    str x11, [sp, #32]
    add x0, x0, #EN_UUID
    bl _play_info
    CSTR x9, "?"
    cmp x0, #0
    add x0, x0, #PI_NAME
    csel x9, x9, x0, eq
    stp x24, x9, [sp]
    SAY "player %ld %s %.6f %.6f %.6f\n"
    b 81b
85: add x0, x19, #5
    bl _play_chat
98: SAY "done\n"
99: mov w0, #0
    LEAVE
90: mov w0, #1
    LEAVE

; ---------------------------------------------------------------- main
.macro HOOK at, fn
    ADR x9, \fn
    str x9, [x19, #\at]
.endm
FN _main
    ENTER 48
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "no pack in build/pack"
    bl _rt_panic
1:  bl _jm_init
    bl _ent_init
    ADR x19, cwc
    HOOK CWC_CTX, lvl
    HOOK CWC_BEGIN, on_begin
    HOOK CWC_SECTION, on_section
    HOOK CWC_END, on_end
    HOOK CWC_FORGET, on_forget
    mov w0, #SEC_STATES
    mov x1, sp
    bl _pack_sec
    ldr x9, [sp]
    mov x10, #ST_SIZE
    udiv x9, x9, x10
    str w9, [x19, #CWC_NSTATES]
    ADR x19, pcb
    HOOK PCB_CTX, lvl
    HOOK PCB_ENTER, on_enter
    HOOK PCB_GET, _lvl_get
    HOOK PCB_SET, on_set
    HOOK PCB_CHAT, on_chat
    HOOK PCB_TEXT, on_text
    HOOK PCB_SPAWN, on_spawn
    HOOK PCB_REMOVE, on_remove
    HOOK PCB_MOVED, on_moved
    HOOK PCB_STATE, on_state
    HOOK PCB_CWC, cwc
    HOOK PCB_VT, vt
    HOOK PCB_IV, iv
    ADR x0, pcb
    CKCALL _play_init
    ADR x19, s
    CSTR x0, "minecraft:player"
    bl _ent_find
    str w0, [x19, #S_PLAYERT]
    mov w9, #0x7fffffff
    str w9, [x19, #S_WATCH + 4]
    mov w0, #0                      ; commands are read without waiting
    mov w1, #4                      ; F_SETFL
    mov x9, #4                      ; O_NONBLOCK
    str x9, [sp]
    bl _fcntl
    bl _play_reset
    ADR x9, _net_view_distance
    mov w10, #6
    str w10, [x9]
    CSTR x0, "MP_PORT"
    bl _getenv
    cbz x0, 80f
    bl _atoi
    mov w20, w0
    CSTR x0, "MCASM_NET_NAME"
    bl _getenv
    CSTR x9, "AsmPlay"
    cmp x0, #0
    csel x2, x0, x9, ne
    CSTR x0, "127.0.0.1"
    mov w1, w20
    CKCALL _net_connect
    bl _rt_time_ns
    str x0, [x19, #S_NEXT]
2:  ; a frame
    mov w0, #1000
    CKCALL _play_poll
    cmn w0, #1
    b.eq 70f
    bl _rt_time_ns
    ldr x9, [x19, #S_NEXT]
    cmp x0, x9
    b.lo 3f
    MOV32 x10, 50000000
    add x9, x9, x10
    str x9, [x19, #S_NEXT]
    CKCALL tick
3:  ldr w9, [x19, #S_LOADED]
    cbz w9, 5f
    ldr w9, [x19, #S_ACT]
    cbnz w9, 5f
    ; one command at a time
    ADR x21, inbuf
    ldr x22, [x19, #S_NIN]
    mov x0, x21
    mov w1, #10
    mov x2, x22
    bl _memchr
    cbnz x0, 4f
    mov w0, #0
    add x1, x21, x22
    mov x2, #4095
    sub x2, x2, x22
    bl _read
    cbz x0, 60f                     ; nobody is there any more
    cmp x0, #0
    b.lt 5f
    add x22, x22, x0
    str x22, [x19, #S_NIN]
    b 3b
4:  strb wzr, [x0]
    add x23, x0, #1
    mov x0, x21
    CKCALL command
    mov w24, w0
    add x9, x21, x22
    sub x2, x9, x23
    str x2, [x19, #S_NIN]
    mov x0, x21
    mov x1, x23
    bl _memmove
    cbnz w24, 60f
    b 2b
5:  mov w0, #2000
    bl _usleep
    b 2b
60: ; leave
    CKCALL _net_state
    cmp w0, #4
    cset x0, eq
    CHECK "still playing", #0
    b 71f
70: mov x0, #0
    CHECK "the server ended it", #0
71: CKCALL _net_error
    str x0, [sp]
    SAY "error '%s'\n"
    mov w0, #0
    bl _play_count
    mov x20, x0
    mov w0, #1
    bl _play_count
    mov x21, x0
    ldr x9, [x19, #S_CHUNKS]
    ldr x10, [x19, #S_SECTS]
    stp x20, x21, [sp]
    stp x9, x10, [sp, #16]
    ldr x9, [x19, #S_NSET]
    str x9, [sp, #32]
    SAY "packets %ld applied, %ld refused, chunks %ld, sections %ld, block changes %ld\n"
    cmp x21, #0
    cset x0, eq
    CHECK "every packet was read", x21
    CKCALL _net_close
    CKCALL _play_reset
    mov w20, #300
72: ADR x9, _net_test_live
    ldr x9, [x9]
    cbz x9, 73f
    mov w0, #10000
    bl _usleep
    subs w20, w20, #1
    b.ne 72b
73: cmp w20, #0
    cset x0, ne
    CHECK "the threads ended", #0
    CSTR x0, "netplay"
    bl _t_done
    LEAVE
80: CSTR x0, "SKIP netplay: no server (MP_PORT)"
    bl _puts
    mov w0, #0
    LEAVE
