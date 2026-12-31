; Level and hooks for the block tests, and the runner that replays Horizon's recorded cases
; (build/fixtures2/blocks/<family>.bin, layout in tools/blk_cases.py). Link it instead of level.s.
; The level is a flat box: x and z -32..31, y -64..447. Cells outside are air and swallow writes.
; What the game would do (drops, sounds, entities) is written down as text, one line each, in the words of
; Horizon's probe examples/probe/block_update_fixture.rs, and compared with its answer.
.include "test.inc"
.include "blk.inc"

.set TK_X, 0
.set TK_Y, 4
.set TK_Z, 8
.set TK_KIND, 12
.set TK_WHEN, 16
.set TK_PRI, 24
.set TK_SUB, 28
.set TK_STATE, 32       ; 0 free, 1 queued, 2 about to run this tick
.set TK_CHUNK, 36
.set TK_SIZE, 40
.set TKMAX, 8192
.zerofill __DATA,__bss,sb_cells,4194304,14
.zerofill __DATA,__bss,sb_orig,4194304,14
.zerofill __DATA,__bss,sb_mark,2097152,14
.zerofill __DATA,__bss,sb_touch,4*65536,4
.zerofill __DATA,__bss,sb_ntouch,4,2
.zerofill __DATA,__bss,sb_tk,2*TKMAX*TK_SIZE,4
.zerofill __DATA,__bss,sb_ntk,8,3
.zerofill __DATA,__bss,sb_sub,4,2
.zerofill __DATA,__bss,sb_due,4*TKMAX,4
.zerofill __DATA,__bss,sb_sortq,8,3
.zerofill __DATA,__bss,sb_ev,24*4096,4      ; block events {x, y, z, block, a, b}
.zerofill __DATA,__bss,sb_nev,4,2
.zerofill __DATA,__bss,sb_out,1048576,4
.zerofill __DATA,__bss,sb_outp,8,3
.zerofill __DATA,__bss,sb_evt,1048576,4
.zerofill __DATA,__bss,sb_evtp,8,3
.zerofill __DATA,__bss,sb_rows,1048576,4
.zerofill __DATA,__bss,sb_rowp,8*16384,4
.zerofill __DATA,__bss,sb_case,4,2
.zerofill __DATA,__bss,sb_nbox,4,2
.zerofill __DATA,__bss,sb_box,48,3
.zerofill __DATA,__bss,sb_border,40,3       ; f64 x0 z0 x1 z1, u64 on
.zerofill __DATA,__bss,sb_lid,24,3          ; P, f32 progress, u32 on
.zerofill __DATA,__bss,sb_cmd,16*64,3
.zerofill __DATA,__bss,sb_ncmd,4,2
.zerofill __DATA,__bss,sb_count,8*24,3      ; per mode {u32 cases, u32 wrong}
.zerofill __DATA,__bss,sb_fam,8,3
.zerofill __DATA,__bss,_sb_level,LVL_SIZE,4
.globl _sb_level
.zerofill __DATA,__bss,_lvl_handling_tick,4,2
.globl _lvl_handling_tick

; w1 x, w2 y, w3 z -> w9 index; branches when outside. Uses w10-w12
.macro CELL out
    add w9, w1, #32
    add w10, w2, #64
    add w11, w3, #32
    lsr w12, w9, #6
    orr w12, w12, w11, lsr #6
    orr w12, w12, w10, lsr #9
    cbnz w12, \out
    orr w9, w9, w11, lsl #6
    orr w9, w9, w10, lsl #12
.endm

FN _lvl_get
    CELL 1f
    ADR x10, sb_cells
    ldrh w0, [x10, w9, uxtw #1]
    ret
1:  mov w0, #0
    ret
FN _lvl_raw_set
    CELL 1f
    ADR x10, sb_mark
    ldrb w11, [x10, w9, uxtw]
    cbnz w11, 2f
    mov w11, #1
    strb w11, [x10, w9, uxtw]
    ADR x10, sb_ntouch
    ldr w11, [x10]
    add w12, w11, #1
    str w12, [x10]
    ADR x10, sb_touch
    str w9, [x10, w11, uxtw #2]
2:  ADR x10, sb_cells
    ldrh w0, [x10, w9, uxtw #1]
    strh w4, [x10, w9, uxtw #1]
    ret
1:  mov w0, #0
    ret
FN _lvl_loaded
    mov w0, #1
    ret
FN _lvl_light
    ADR x9, sb_light
    ldr w0, [x9]
    ret
.zerofill __DATA,__bss,sb_light,4,2

; tick queues: (.., x, y, z, w4 kind, w5 delay, w6 priority)
FN _lvl_schedule
    mov w6, #0
FN _lvl_schedule_pri
    mov w7, #0
    b sb_sched
FN _lvl_schedule_fluid
    mov w6, #0
    mov w7, #1
sb_sched:
    ADR x9, sb_ntk
    add x9, x9, w7, uxtw #2
    ldr w10, [x9]
    ADR x11, sb_tk
    MOV32 w12, TKMAX*TK_SIZE
    umaddl x11, w7, w12, x11
    mov w12, #0
    mov x13, #0                     ; a free slot
1:  cmp w12, w10
    b.hs 3f
    ldr w14, [x11, #TK_STATE]
    cbz w14, 2f
    cmp w14, #1
    b.ne 5f
    ldp w14, w15, [x11, #TK_X]
    cmp w14, w1
    ccmp w15, w2, #0, eq
    ldp w14, w15, [x11, #TK_Z]
    ccmp w14, w3, #0, eq
    ccmp w15, w4, #0, eq
    b.eq 9f
    b 5f
2:  mov x13, x11
5:  add x11, x11, #TK_SIZE
    add w12, w12, #1
    b 1b
3:  cbnz x13, 4f
    mov x13, x11
    add w10, w10, #1
    str w10, [x9]
4:  stp w1, w2, [x13, #TK_X]
    stp w3, w4, [x13, #TK_Z]
    ADR x9, _sb_level
    ldr x9, [x9, #LVL_TIME]
    add x9, x9, w5, sxtw
    str x9, [x13, #TK_WHEN]
    ADR x9, sb_sub
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    stp w6, w10, [x13, #TK_PRI]
    mov w9, #1
    asr w10, w1, #4
    asr w11, w3, #4
    add w10, w10, #8
    add w11, w11, #8
    orr w10, w10, w11, lsl #8
    stp w9, w10, [x13, #TK_STATE]
9:  ret
; (LVL*, x, y, z, w4 kind) -> 1 queued / about to run
FN _lvl_has_tick
    mov w5, #1
    mov w7, #0
    b sb_find
FN _lvl_will_tick
    mov w5, #2
    mov w7, #0
    b sb_find
FN _lvl_has_fluid_tick
    mov w5, #1
    mov w7, #1
sb_find:
    ADR x9, sb_ntk
    ldr w10, [x9, w7, uxtw #2]
    ADR x11, sb_tk
    MOV32 w12, TKMAX*TK_SIZE
    umaddl x11, w7, w12, x11
1:  cbz w10, 3f
    ldr w14, [x11, #TK_STATE]
    cmp w14, w5
    ldp w14, w15, [x11, #TK_X]
    ccmp w14, w1, #0, eq
    ccmp w15, w2, #0, eq
    ldp w14, w15, [x11, #TK_Z]
    ccmp w14, w3, #0, eq
    ccmp w15, w4, #0, eq
    b.eq 4f
    add x11, x11, #TK_SIZE
    sub w10, w10, #1
    b 1b
3:  mov w0, #0
    ret
4:  mov w0, #1
    ret

; qsort compare of due ticks: chunk, time, priority, order of scheduling
sb_cmp:
    ldr w0, [x0]
    ldr w1, [x1]
    ADR x9, sb_sortq
    ldr x9, [x9]
    mov w10, #TK_SIZE
    umaddl x0, w0, w10, x9
    umaddl x1, w1, w10, x9
    ldr w2, [x0, #TK_CHUNK]
    ldr w3, [x1, #TK_CHUNK]
    cmp w2, w3
    b.ne 1f
    ldr x2, [x0, #TK_WHEN]
    ldr x3, [x1, #TK_WHEN]
    cmp x2, x3
    b.ne 1f
    ldp w2, w4, [x0, #TK_PRI]
    ldp w3, w5, [x1, #TK_PRI]
    cmp w2, w3
    b.ne 1f
    cmp w4, w5
1:  cset w0, gt
    csinv w0, w0, wzr, ge
    ret

; sb_runq(w0 queue): runs the due ticks. All are collected first: again and again the chunk head with the smallest
; (priority, order) of the chunks whose head is due
sb_runq:
    ENTER 272
    mov w19, w0
    ADR x9, sb_ntk
    ldr w20, [x9, w19, uxtw #2]
    ADR x21, sb_tk
    MOV32 w9, TKMAX*TK_SIZE
    umaddl x21, w19, w9, x21
    ADR x9, sb_sortq
    str x21, [x9]
    ADR x22, sb_due
    ADR x9, _sb_level
    ldr x23, [x9, #LVL_TIME]
    mov w24, #0                     ; due
    mov w10, #0
    mov x11, x21
1:  cmp w10, w20
    b.hs 3f
    ldr w12, [x11, #TK_STATE]
    cmp w12, #1
    b.ne 2f
    ldr x12, [x11, #TK_WHEN]
    cmp x12, x23
    b.gt 2f
    str w10, [x22, w24, uxtw #2]
    add w24, w24, #1
2:  add x11, x11, #TK_SIZE
    add w10, w10, #1
    b 1b
3:  cbz w24, 9f
    mov x0, x22
    mov w1, w24
    mov x2, #4
    ADR x3, sb_cmp
    bl _qsort
    ; heads: {u32 next, u32 end} per chunk run
    mov w25, #0
    mov w10, #0
    mov w13, #-1
    mov x14, sp
4:  cmp w10, w24
    b.hs 6f
    ldr w11, [x22, w10, uxtw #2]
    mov w12, #TK_SIZE
    umaddl x11, w11, w12, x21
    ldr w11, [x11, #TK_CHUNK]
    cmp w11, w13
    b.eq 5f
    mov w13, w11
    add x15, x14, w25, uxtw #3
    str w10, [x15]
    add w25, w25, #1
5:  add x15, x14, w25, uxtw #3
    add w10, w10, #1
    str w10, [x15, #-4]
    b 4b
6:  ; merge into the second half of sb_due
    add x26, x22, #4*TKMAX/2
    mov w27, #0
7:  mov w10, #0
    mov x11, #0                     ; best head
    mov x12, #0                     ; its tick
8:  cmp w10, w25
    b.hs 82f
    add x13, sp, w10, uxtw #3
    ldp w15, w16, [x13]
    cmp w15, w16
    b.hs 81f
    ldr w15, [x22, w15, uxtw #2]
    mov w16, #TK_SIZE
    umaddl x15, w15, w16, x21
    cbz x11, 80f
    ldp w16, w17, [x15, #TK_PRI]
    ldp w0, w1, [x12, #TK_PRI]
    cmp w16, w0
    b.gt 81f
    b.lt 80f
    cmp w17, w1
    b.hi 81f
80: mov x11, x13
    mov x12, x15
81: add w10, w10, #1
    b 8b
82: cbz x11, 83f
    ldr w13, [x11]
    ldr w15, [x22, w13, uxtw #2]
    add w13, w13, #1
    str w13, [x11]
    str w15, [x26, w27, uxtw #2]
    add w27, w27, #1
    mov w15, #2
    str w15, [x12, #TK_STATE]
    b 7b
83: mov w20, #0
84: cmp w20, w27
    b.hs 9f
    ldr w9, [x26, w20, uxtw #2]
    mov w10, #TK_SIZE
    umaddl x9, w9, w10, x21
    str wzr, [x9, #TK_STATE]
    ldp w1, w2, [x9, #TK_X]
    ldp w3, w4, [x9, #TK_Z]
    ADR x0, _sb_level
    cbnz w19, 85f
    bl _blk_tick
    b 86f
85: bl _blk_fluid
86: add w20, w20, #1
    b 84b
9:  LEAVE

; _lvl_block_event(LVL*, x, y, z, w4 block, w5 a, w6 b): a set in order
FN _lvl_block_event
    ADR x9, sb_nev
    ldr w10, [x9]
    ADR x11, sb_ev
    mov w12, w10
1:  cbz w12, 2f
    ldp w13, w14, [x11]
    cmp w13, w1
    ccmp w14, w2, #0, eq
    ldp w13, w14, [x11, #8]
    ccmp w13, w3, #0, eq
    ccmp w14, w4, #0, eq
    ldp w13, w14, [x11, #16]
    ccmp w13, w5, #0, eq
    ccmp w14, w6, #0, eq
    b.eq 3f
    add x11, x11, #24
    sub w12, w12, #1
    b 1b
2:  stp w1, w2, [x11]
    stp w3, w4, [x11, #8]
    stp w5, w6, [x11, #16]
    add w10, w10, #1
    str w10, [x9]
3:  ret

; ---------------------------------------------------------------- text
; sb_ps(x0 cursor*, x1 text), sb_pc(x0, w1 char), sb_pn(x0, x1 number): append. Keep x0. Leaves
sb_ps:
    ldr x9, [x0]
1:  ldrb w10, [x1], #1
    cbz w10, 2f
    strb w10, [x9], #1
    b 1b
2:  str x9, [x0]
    ret
sb_pc:
    ldr x9, [x0]
    strb w1, [x9], #1
    str x9, [x0]
    ret
sb_pn:
    ldr x9, [x0]
    tbz x1, #63, 1f
    mov w10, #'-'
    strb w10, [x9], #1
    neg x1, x1
1:  mov x10, #10                    ; digits first counted
    mov x11, x9
    mov x12, x1
2:  add x11, x11, #1
    udiv x12, x12, x10
    cbnz x12, 2b
    str x11, [x0]
3:  udiv x12, x1, x10
    msub x13, x12, x10, x1
    add w13, w13, #'0'
    strb w13, [x11, #-1]!
    mov x1, x12
    cbnz x1, 3b
    ret
; sb_pp(x0 cursor*, w1, w2, w3): "x,y,z"
sb_pp:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w2, w3, [sp, #16]
    sxtw x1, w1
    bl sb_pn
    mov w1, #','
    bl sb_pc
    ldrsw x1, [sp, #16]
    bl sb_pn
    mov w1, #','
    bl sb_pc
    ldrsw x1, [sp, #20]
    bl sb_pn
    ldp x29, x30, [sp], #32
    ret
.macro PS cur, text
    ADR x0, \cur
    CSTR x1, "\text"
    bl sb_ps
.endm
.macro PC cur, c
    ADR x0, \cur
    mov w1, #\c
    bl sb_pc
.endm
.macro PN cur, xn
    mov x1, \xn
    ADR x0, \cur
    bl sb_pn
.endm
; block name (x0 cursor*, w1 block)
sb_pb:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ADR x9, _bx
    ldr x9, [x9, #BX_BK]
    add x9, x9, x1, lsl #6
    ldr w0, [x9, #BK_NAME]
    bl _pack_str
    mov x1, x0
    ldr x0, [sp, #16]
    bl sb_ps
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- what the game would do
; HK name: hook with x, y, z in w19-w21, w4 in w22, w5 in w23
.macro HK name
    .p2align 2
\name:
    ENTER 128
    mov w19, w1
    mov w20, w2
    mov w21, w3
    mov w22, w4
    mov w23, w5
.endm
.macro POS cur
    ADR x0, \cur
    mov w1, w19
    mov w2, w20
    mov w3, w21
    bl sb_pp
.endm
FN _lvl_event                       ; (LVL*, w1 event, x, y, z, w5 data)
    mov w6, w1
    mov w1, w2
    mov w2, w3
    mov w3, w4
    mov w4, w6
HK h_event
    PS sb_evtp, "L "
    PN sb_evtp, x22
    PC sb_evtp, 32
    POS sb_evtp
    PC sb_evtp, 32
    sxtw x9, w23
    PN sb_evtp, x9
    PC sb_evtp, 10
    LEAVE
FN _lvl_sound
    fcvtms w3, d2
    fcvtms w2, d1
    mov w4, w1
    fcvtms w1, d0
HK h_sound
    PS sb_evtp, "S "
    POS sb_evtp
    PC sb_evtp, 32
    mov w0, #SEC_SOUNDS
    mov x1, #0
    bl _pack_sec
    ldr w0, [x0, w22, uxtw #2]
    bl _pack_str
    mov x1, x0
    ADR x0, sb_evtp
    bl sb_ps
    PC sb_evtp, 10
    LEAVE
; loot table of a state, in the probe's words: wall_ taken out of the name
HK h_drop
    ADR x28, _bx
    BEH x9, w22
    ldrb w9, [x9, #BH_FLAGS]
    tbnz w9, #BF_NOLOOT, 9f
    BLKOF w9, w22
    ldr x10, [x28, #BX_BK]
    add x10, x10, x9, lsl #6
    ldr w0, [x10, #BK_NAME]
    bl _pack_str
    add x24, x0, #10                ; past minecraft:
    mov x0, sp
    mov x1, x24
    mov x2, #120
    bl _strlcpy
    mov x0, sp
    CSTR x1, "_wall_"
    bl _strstr
    cbz x0, 1f
    add x1, x0, #5
    bl sb_shift
1:  mov x0, sp
    CSTR x1, "wall_"
    bl _strstr
    mov x9, sp
    cmp x0, x9
    b.ne 2f
    add x1, x0, #5
    bl sb_shift
2:  mov x0, sp
    CSTR x1, "wall_"
    bl _strstr
    cbz x0, 3f
    add x1, x0, #5
    bl sb_shift
3:  PS sb_evtp, "D minecraft:blocks/"
    mov x1, sp
    ADR x0, sb_evtp
    bl sb_ps
    PC sb_evtp, 10
9:  LEAVE
sb_shift:                           ; copies the text at x1 down to x0
    ldrb w9, [x1], #1
    strb w9, [x0], #1
    cbnz w9, sb_shift
    ret
.macro SAYS name, ret, text
HK \name
    PS sb_evtp, "\text"
    mov w0, #\ret
    LEAVE
.endm
SAYS h_fall, 0, "E minecraft:falling_block\n"
SAYS h_tnt, 0, "E minecraft:tnt\n"
SAYS h_pop, 0, "E minecraft:item\n"
SAYS h_tree, 1, "X grow_tree\n"
HK h_feature
    str x4, [sp]
    PS sb_evtp, "X feature "
    ldr x1, [sp]
    ADR x0, sb_evtp
    bl sb_ps
    PC sb_evtp, 10
    mov w0, #1
    LEAVE
; an interaction's loot; features, trees and corals as Horizon's fixture level has them: it knows none, and the azalea's
; list of one tree still draws
HK h_iloot
    str x5, [sp]
    PS sb_evtp, "P "
    POS sb_evtp
    PC sb_evtp, 32
    PN sb_evtp, x22
    PS sb_evtp, " InteractLoot(\""
    ldr x1, [sp]
    ADR x0, sb_evtp
    bl sb_ps
    PS sb_evtp, "\")\n"
    LEAVE
HK h_treecan
    ADR x28, _bx
    mov w0, #-1
    BNISA w22, Azalea, 1f
    mov w0, #0
    LEAVE
1:  mov w0, #-1
    LEAVE
HK h_onetree                            ; growth.rs grow_tree for the azalea; for a propagule advance_tree only reports the tree
    ADR x28, _bx
    BISA w22, Azalea, 1f
    PS sb_evtp, "X grow_tree\n"
    mov w0, #1
    LEAVE
1:  ADR x0, _sb_level + LVL_RNG
    mov w1, #1
    bl _lr_bound
    mov w0, #0
    LEAVE
HK h_dispense
    ADR x28, _bx
    mov w4, #1001
    mov w9, #1050
    BLKOF w10, w22
    NBLK w11, crafter
    cmp w10, w11
    csel w4, w9, w4, eq
    mov w1, w19
    mov w2, w20
    mov w3, w21
    mov w5, #0
    bl h_event
    LEAVE
HK h_notify
    ADR x9, sb_nfs
    ldr x1, [x9, w23, uxtw #3]
    cbz x1, 1f
    ADR x0, sb_evtp
    bl sb_ps
1:  LEAVE
.section __TEXT,__cstring,cstring_literals
sn_wither: .asciz "X wither\n"
sn_golem: .asciz "X golem\n"
sn_hatch: .asciz "X hatch\n"
sn_sniffer: .asciz "X hatch_sniffer\n"
sn_turtles: .asciz "X hatch_turtles\n"
sn_ghast: .asciz "E minecraft:happy_ghast\nS entity minecraft:entity.ghastling.spawn\n"
sn_smoke: .asciz "X candle_smoke\n"
sn_note: .asciz "X note_particle\n"
sn_head: .asciz "X note_custom_sound\n"
.data
.p2align 3
sb_nfs: .quad sn_wither, sn_golem, sn_hatch, sn_sniffer, sn_turtles, sn_ghast, sn_smoke, sn_note, sn_head, 0
    .space 8*24
.text
; ENTCOUNT (LVL*, d0-d5 box)
h_ents:
    ADR x9, sb_nbox
    ldr w0, [x9]
    cbz w0, 1f
    ADR x9, sb_box
    ldp d16, d17, [x9]
    ldp d18, d19, [x9, #16]
    ldp d20, d21, [x9, #32]
    fcmp d16, d3
    fccmp d17, d4, #0, mi
    fccmp d18, d5, #0, mi
    fccmp d0, d19, #0, mi
    fccmp d1, d20, #0, mi
    fccmp d2, d21, #0, mi
    cset w0, mi
1:  ret
HK h_analog                         ; 14 for a lectern with a book
    ADR x28, _bx
    BNEB w22, lectern, 1f
    GP w22, has_book
    cmp w0, #1
    mov w9, #14
    csel w0, w9, wzr, eq
    LEAVE
1:  mov w0, #0
    LEAVE
h_lectern:
    mov w0, #14
    ret
h_shulker:
    PK x9, w1, w2, w3
    ADR x10, sb_lid
    ldr x11, [x10]
    ldp s0, s1, [x10, #8]
    fmov w12, s1
    cmp w12, #1
    ccmp x9, x11, #0, eq
    movi d1, #0
    fcsel s0, s0, s1, eq
    ret
h_zero:
    mov w0, #0
    movi d0, #0
    ret
h_border:
    ADR x9, sb_border
    ldr x10, [x9, #32]
    mov w0, #1
    cbz x10, 1f
    ldp d4, d5, [x9]
    ldp d6, d7, [x9, #16]
    scvtf d0, w1
    scvtf d1, w3
    mov w0, #0
    fcmp d0, d4
    b.lt 1f
    fcmp d1, d5
    b.lt 1f
    fcmp d0, d6
    b.ge 1f
    fcmp d1, d7
    cset w0, lt
1:  ret
h_rainat:
    ADR x9, _sb_level
    ldr s0, [x9, #LVL_RAIN]
    fcmp s0, #0.0
    cset w0, ne
    ret
h_cmd:                              ; (LVL*, x, y, z, w4 powered) -> powered before
    PK x9, w1, w2, w3
    ADR x10, sb_ncmd
    ldr w11, [x10]
    ADR x12, sb_cmd
    mov w13, w11
1:  cbz w13, 2f
    ldr x14, [x12]
    cmp x14, x9
    b.eq 3f
    add x12, x12, #16
    sub w13, w13, #1
    b 1b
2:  str x9, [x12]
    str wzr, [x12, #8]
    add w11, w11, #1
    str w11, [x10]
3:  ldr w0, [x12, #8]
    str w4, [x12, #8]
    ret
; SPILL (LVL*, x, y, z, w4 old, w5 side effects): three draws per slot; the jukebox and the beacon say so
HK h_spill
    ADR x28, _bx
    ADR x24, sb_slots
1:  ldrh w1, [x24]
    cbz w1, 9f
    mov w0, w22
    bl _bx_isa
    cbnz w0, 2f
    add x24, x24, #4
    b 1b
2:  ldrh w25, [x24, #2]
    tbnz w25, #8, 4f
    cbz w23, 9f
    add w25, w25, w25, lsl #1
3:  cbz w25, 9f
    ADR x0, _sb_level + LVL_RNG
    bl _lr_double
    sub w25, w25, #1
    b 3b
4:  cmp w25, #256
    b.eq 5f
    cmp w25, #257
    b.eq 6f
    cbz w23, 9f                     ; lectern
    GP w22, has_book
    cmp w0, #1
    b.ne 9f
    PS sb_evtp, "E minecraft:item\n"
    b 9f
5:  mov w1, w19
    mov w2, w20
    mov w3, w21
    mov w4, #1011
    mov w5, #0
    bl h_event
    b 9f
6:  PS sb_evtp, "S "
    POS sb_evtp
    PS sb_evtp, " minecraft:block.beacon.deactivate\n"
9:  mov w0, #0
    LEAVE
.section __TEXT,__const
.p2align 1
sb_slots: .short C_Chest, 27, C_Barrel, 27, C_Hopper, 5, C_BrewingStand, 5, C_Dispenser, 9, C_Crafter, 9
    .short C_AbstractFurnace, 3, C_ChiseledBookShelf, 6, C_Shelf, 3, C_DecoratedPot, 1, C_Campfire, 4
    .short C_Jukebox, 256, C_Beacon, 257, C_Lectern, 258, 0, 0
.text

; ---------------------------------------------------------------- one case
; sb_clear(): forgets the last case
sb_clear:
    ADR x9, sb_ntouch
    ldr w10, [x9]
    str wzr, [x9]
    ADR x11, sb_touch
    ADR x12, sb_cells
    ADR x13, sb_orig
    ADR x14, sb_mark
1:  cbz w10, 2f
    ldr w15, [x11], #4
    strh wzr, [x12, w15, uxtw #1]
    strh wzr, [x13, w15, uxtw #1]
    strb wzr, [x14, w15, uxtw]
    sub w10, w10, #1
    b 1b
2:
.irp v, sb_ntk, sb_sub, sb_nev, sb_nbox, sb_ncmd, _lvl_handling_tick
    ADR x9, \v
    str wzr, [x9]
.endr
    ADR x9, sb_ntk
    str xzr, [x9]
    ADR x9, sb_lid
    str wzr, [x9, #12]
    ADR x9, sb_border
    str xzr, [x9, #32]
    ADR x9, sb_out
    ADR x10, sb_outp
    str x9, [x10]
    ADR x9, sb_evt
    ADR x10, sb_evtp
    str x9, [x10]
    ret

sb_cmpu:                            ; qsort compare u32
    ldr w0, [x0]
    ldr w1, [x1]
    cmp w0, w1
    cset w0, hi
    csinv w0, w0, wzr, hs
    ret
sb_cmps:                            ; and of char*
    ldr x0, [x0]
    ldr x1, [x1]
    b _strcmp

; sb_summary(): "set x,y,z state" for every cell that changed, by x, y, z
sb_summary:
    ENTER
    ADR x19, sb_ntouch
    ldr w19, [x19]
    ADR x20, sb_touch
    ADR x21, sb_rowp                ; keys x, y, z
    mov w22, #0
    mov w9, #0
1:  cmp w9, w19
    b.hs 3f
    ldr w10, [x20, w9, uxtw #2]
    add w9, w9, #1
    ADR x11, sb_cells
    ldrh w11, [x11, w10, uxtw #1]
    ADR x12, sb_orig
    ldrh w12, [x12, w10, uxtw #1]
    cmp w11, w12
    b.eq 1b
    and w12, w10, #63               ; x
    ubfx w13, w10, #6, #6           ; z
    lsr w14, w10, #12               ; y
    orr w13, w13, w14, lsl #6
    orr w13, w13, w12, lsl #15
    str w13, [x21, w22, uxtw #2]
    add w22, w22, #1
    b 1b
3:  mov x0, x21
    mov w1, w22
    mov x2, #4
    ADR x3, sb_cmpu
    bl _qsort
4:  cbz w22, 9f
    ldr w23, [x21], #4
    PS sb_outp, "set "
    lsr w24, w23, #15
    ubfx w25, w23, #6, #9
    and w26, w23, #63
    orr w27, w24, w26, lsl #6
    orr w27, w27, w25, lsl #12
    sub w1, w24, #32
    sub w2, w25, #64
    sub w3, w26, #32
    ADR x0, sb_outp
    bl sb_pp
    PC sb_outp, 32
    ADR x9, sb_cells
    ldrh w9, [x9, w27, uxtw #1]
    PN sb_outp, x9
    PC sb_outp, 10
    sub w22, w22, #1
    b 4b
9:  LEAVE

; sb_ticks(w0 form): the queued ticks as sorted lines: 0 "bt x,y,z name delay priority\n", 1 "name@x,y,z+DpP" with
; blanks between, each once
sb_ticks:
    ENTER 16
    mov w19, w0
    ADR x20, sb_tk
    ADR x21, sb_rows
    str x21, [sp]
    ADR x22, sb_rowp
    mov w23, #0                     ; rows
    mov w24, #0                     ; queue
1:  ADR x9, sb_ntk
    ldr w25, [x9, w24, uxtw #2]
    MOV32 w9, TKMAX*TK_SIZE
    umaddl x26, w24, w9, x20
2:  cbz w25, 7f
    ldr w9, [x26, #TK_STATE]
    cmp w9, #1
    b.ne 6f
    ldr x9, [sp]
    str x9, [x22, w23, uxtw #3]
    add w23, w23, #1
    cbnz w19, 3f
    mov x0, sp
    CSTR x1, "bt "
    CSTR x9, "ft "
    cmp w24, #0
    csel x1, x1, x9, eq
    bl sb_ps
    mov x0, sp
    ldp w1, w2, [x26, #TK_X]
    ldr w3, [x26, #TK_Z]
    bl sb_pp
    mov w1, #' '
    bl sb_pc
3:  mov x0, sp
    ldr w1, [x26, #TK_KIND]
    cbnz w24, 31f
    bl sb_pb
    b 32f
31: cmp w1, #1
    CSTR x1, "minecraft:water"
    CSTR x9, "minecraft:lava"
    csel x1, x1, x9, eq
    bl sb_ps
32: mov x0, sp
    cbz w19, 4f
    mov w1, #'@'
    bl sb_pc
    ldp w1, w2, [x26, #TK_X]
    ldr w3, [x26, #TK_Z]
    bl sb_pp
4:  mov w1, #' '
    mov w9, #'+'
    cmp w19, #0
    csel w1, w1, w9, eq
    bl sb_pc
    ldr x1, [x26, #TK_WHEN]
    ADR x9, _sb_level
    ldr x9, [x9, #LVL_TIME]
    sub x1, x1, x9
    bl sb_pn
    mov w1, #' '
    mov w9, #'p'
    cmp w19, #0
    csel w1, w1, w9, eq
    bl sb_pc
    ldrsw x1, [x26, #TK_PRI]
    bl sb_pn
    mov w1, #0
    bl sb_pc
6:  add x26, x26, #TK_SIZE
    sub w25, w25, #1
    b 2b
7:  add w24, w24, #1
    cmp w24, #2
    b.lo 1b
    mov x0, x22
    mov w1, w23
    mov x2, #8
    ADR x3, sb_cmps
    bl _qsort
    mov w24, #0
    mov w25, #0                     ; written
8:  cmp w24, w23
    b.hs 9f
    cbz w19, 81f
    cbz w25, 81f
    add x9, x22, w24, uxtw #3       ; each once
    ldp x0, x1, [x9, #-8]
    bl _strcmp
    cbz w0, 83f
    PC sb_outp, 32
81: ADR x0, sb_outp
    ldr x1, [x22, w24, uxtw #3]
    bl sb_ps
    mov w25, #1
    cbnz w19, 83f
    PC sb_outp, 10
83: add w24, w24, #1
    b 8b
9:  LEAVE

; Case record offsets
.set CA_MODE, 4
.set CA_POS, 8
.set CA_A, 20
.set CA_B, 24
.set CA_LIGHT, 28
.set CA_WEATHER, 32
.set CA_NCELL, 36
.set CA_NOP, 40
.set CA_NTEXT, 44
.set CA_SEED, 48
.set CA_TIME, 56
.set CA_V, 64
.set CA_CELLS, 112

; sb_one(x0 case) -> text in sb_out..sb_outp
sb_one:
    ENTER 192
    mov x19, x0
    bl sb_clear
    ADR x0, _sb_level
    bl _blk_forget
    ADR x20, _sb_level
    ADR x28, _bx
    str x20, [x28, #BX_LVL]
    mov w9, #-64
    mov w10, #384
    stp w9, w10, [x20, #LVL_MINY]
    stp w9, w10, [x20, #LVL_DMINY]
    mov w9, #1
    stp wzr, w9, [x20, #LVL_DIM]
    mov w10, #2
    stp w9, w10, [x20, #LVL_FLAGS]
    ldr x9, [x19, #CA_TIME]
    mov x10, #6000
    stp x9, x10, [x20, #LVL_TIME]
    ldr w9, [x19, #CA_WEATHER]
    and w10, w9, #1
    ubfx w11, w9, #1, #1
    scvtf s0, w10
    scvtf s1, w11
    stp s0, s1, [x20, #LVL_RAIN]
    ldr w9, [x19, #CA_LIGHT]
    ADR x10, sb_light
    str w9, [x10]
    add x0, x20, #LVL_RNG
    ldr x1, [x19, #CA_SEED]
    bl _lr_seed
    ; cells
    ldr w21, [x19, #CA_NCELL]
    add x22, x19, #CA_CELLS
1:  cbz w21, 2f
    ldrsh w1, [x22]
    ldrsh w2, [x22, #2]
    ldrsh w3, [x22, #4]
    ldr w4, [x22, #8]
    bl _lvl_raw_set
    ldrsh w1, [x22]
    ldrsh w2, [x22, #2]
    ldrsh w3, [x22, #4]
    ldr w4, [x22, #8]
    CELL 11f
    ADR x10, sb_orig
    strh w4, [x10, w9, uxtw #1]
11: add x22, x22, #12
    sub w21, w21, #1
    b 1b
2:  ; x22 = ops; w23-w25 = position, x26 = packed, w27 = state there
    ldp w23, w24, [x19, #CA_POS]
    ldr w25, [x19, #CA_POS+8]
    PK x26, w23, w24, w25
    mov w1, w23
    mov w2, w24
    mov w3, w25
    bl _lvl_get
    mov w27, w0
    ldr w9, [x19, #CA_MODE]
    cmp w9, #19
    b.hi 99f
    ADR x10, sb_modes
    ldrsw x11, [x10, w9, uxtw #2]
    add x10, x10, x11
    br x10
.section __TEXT,__const
.p2align 2
sb_modes:
.irp m, mo_place, mo_shape, mo_neighbor, mo_random, mo_tick, mo_ftick, mo_run, mo_piston, mo_shulker, mo_survive, mo_use, mo_attack, mo_bonemeal, mo_pickup, mo_empty, mo_fire, mo_tool, mo_bucket, mo_put, mo_call
    .long \m - sb_modes
.endr
.text
mo_shape:
    ldr w2, [x19, #CA_A]
    NB x3, x26, w2
    ldr w4, [x19, #CA_B]
    mov x0, x26
    mov w1, w27
    bl _bx_shape
    mov w21, w0
    PS sb_outp, "shape "
    PN sb_outp, x21
    PC sb_outp, 10
    b 90f
mo_neighbor:
    ldr w2, [x19, #CA_A]
    GETN x26, w2
    BLKOF w2, w0
    mov w3, #0
    mov x0, x26
    mov w1, w27
    bl _bx_neighbor
    b 90f
.macro ATPOS
    ADR x0, _sb_level
    mov w1, w23
    mov w2, w24
    mov w3, w25
.endm
mo_random:
    ATPOS
    mov w4, w27
    bl _blk_random
    b 90f
mo_tick:
    ldr w9, [x19, #CA_A]
    cbz w9, 1f
    ADR x9, sb_nbox
    mov w10, #1
    str w10, [x9]
    ADR x9, sb_box
    ldp q0, q1, [x19, #CA_V]
    ldr q2, [x19, #CA_V+32]
    stp q0, q1, [x9]
    str q2, [x9, #32]
1:  ATPOS
    BLKOF w4, w27
    bl _blk_tick
    b 90f
mo_ftick:
    FLU w4, w27
    and w4, w4, #3
    ATPOS
    bl _blk_fluid
    b 90f
mo_piston:
    ldp d0, d1, [x19, #CA_V]        ; x, z, size
    ldr d2, [x19, #CA_V+16]
    fmov d3, #0.5
    fmul d2, d2, d3
    fsub d3, d0, d2
    fsub d4, d1, d2
    fadd d5, d0, d2
    fadd d6, d1, d2
    ADR x9, sb_border
    stp d3, d4, [x9]
    stp d5, d6, [x9, #16]
    mov x10, #1
    str x10, [x9, #32]
    ATPOS
    BLKOF w4, w27
    ldp w5, w6, [x19, #CA_A]
    bl _blk_event
    ; the client copy then works off what that queued (client_drain_block_events)
1:  ADR x9, sb_nev
    ldr w10, [x9]
    cbz w10, 90f
    sub w10, w10, #1
    str w10, [x9]
    ADR x11, sb_ev
    ldp w21, w23, [x11]
    ldp w24, w25, [x11, #8]
    ldp w26, w27, [x11, #16]
    mov w12, #24
    umull x2, w10, w12
    mov x0, x11
    add x1, x11, #24
    bl _memmove
    ADR x0, _sb_level
    mov w1, w21
    mov w2, w23
    mov w3, w24
    mov w4, w25
    mov w5, w26
    mov w6, w27
    bl _blk_event
    b 1b
mo_shulker:
    ADR x9, sb_lid
    str x26, [x9]
    ldr d0, [x19, #CA_V]
    fcvt s0, d0
    str s0, [x9, #8]
    mov w10, #1
    str w10, [x9, #12]
    mov x0, x26
    mov w1, w27
    bl _bx_conductor
    mov w21, w0
    PS sb_outp, "conductor "
    ADR x0, sb_outp
    CSTR x1, "true\n"
    CSTR x9, "false\n"
    cmp w21, #0
    csel x1, x1, x9, ne
    bl sb_ps
    b 90f
mo_run:
    ldr w21, [x19, #CA_NOP]
1:  cbz w21, 90f
    ldr w9, [x22]
    cbnz w9, 2f
    ADR x0, _sb_level
    ldrsh w1, [x22, #4]
    ldrsh w2, [x22, #6]
    ldrsh w3, [x22, #8]
    ldp w4, w5, [x22, #12]
    bl _blk_set
    b 4f
2:  ldr w23, [x22, #12]
3:  cbz w23, 4f
    ADR x9, _sb_level
    ldr x10, [x9, #LVL_TIME]
    add x10, x10, #1
    str x10, [x9, #LVL_TIME]
    ADR x9, _lvl_handling_tick
    mov w10, #1
    str w10, [x9]
    mov w0, #0
    bl sb_runq
    mov w0, #1
    bl sb_runq
    ADR x9, _lvl_handling_tick
    str wzr, [x9]
    sub w23, w23, #1
    ldr w9, [x22, #16]
    cbz w9, 3b
    PS sb_outp, "tick "
    ADR x9, _sb_level
    ldr x9, [x9, #LVL_TIME]
    PN sb_outp, x9
    PC sb_outp, 10
    bl sb_summary
    b 3b
4:  add x22, x22, #20
    sub w21, w21, #1
    b 1b
mo_survive:
    ldr w2, [x19, #CA_A]
    GETN x26, w2
    mov w4, w0
    ldr w2, [x19, #CA_A]
    NB x3, x26, w2
    mov x0, x26
    mov w1, w27
    bl _bx_shape
    mov w21, w0
    PS sb_outp, "shape "
    PN sb_outp, x21
    PS sb_outp, " ticks "
    mov x0, x26
    mov w1, w27
    bl _bx_survive
    mov w21, w0
    mov w0, #1
    bl sb_ticks
    PS sb_outp, " survive "
    ADR x0, sb_outp
    CSTR x1, "true\n"
    CSTR x9, "false\n"
    cmp w21, #0
    csel x1, x1, x9, ne
    bl sb_ps
    b 99f
mo_place:
    ldr w9, [x19, #CA_B]
    lsr w10, w9, #8
    cbnz w10, 1f
    ; a player
    add x2, sp, #0                  ; HT
    stp w23, w24, [x2, #HT_X]
    and w10, w9, #15
    stp w25, w10, [x2, #HT_Z]
    ldp d0, d1, [x19, #CA_V]
    ldr d2, [x19, #CA_V+16]
    stp d0, d1, [x2, #HT_POINT]
    str d2, [x2, #HT_POINT+16]
    add x3, sp, #48                 ; PL
    ldp d0, d1, [x19, #CA_V+24]
    fcvt s0, d0
    fcvt s1, d1
    stp s0, s1, [x3, #PL_YAW]
    ubfx w10, w9, #4, #1
    mov w11, #PF_SNEAK
    mul w10, w10, w11
    str w10, [x3, #PL_FLAGS]
    ADR x0, _sb_level
    ldr w1, [x19, #CA_A]
    mov w4, #0
    bl _place_state
    b 2f
1:  ADR x0, _sb_level
    ldr w1, [x19, #CA_A]
    mov w2, w23
    mov w3, w24
    mov w4, w25
    and w5, w9, #15
    sub w6, w10, #1
    bl _place_dirstate
2:  mov w21, w0
    PS sb_outp, "place "
    tbnz w21, #31, 3f
    ADR x9, _place_pos
    ldp w1, w2, [x9]
    ldr w3, [x9, #8]
    ADR x0, sb_outp
    bl sb_pp
    PC sb_outp, 32
    PN sb_outp, x21
    PC sb_outp, 10
    b 99f
3:  PS sb_outp, "none"
    ADR x9, _place_limit
    ldr w21, [x9]
    cbz w21, 4f
    PS sb_outp, " limit="
    PN sb_outp, x21
4:  PC sb_outp, 10
    b 99f
; ---- blocks used by hand: HT at sp, UR at sp+48
.macro UHIT
    stp w23, w24, [sp, #HT_X]
    ldr w9, [x19, #CA_B]
    and w10, w9, #15
    stp w25, w10, [sp, #HT_Z]
    ldp d0, d1, [x19, #CA_V]
    ldr d2, [x19, #CA_V+16]
    stp d0, d1, [sp, #HT_POINT]
    str d2, [sp, #HT_POINT+16]
    ldr d0, [x19, #CA_V+24]
    fcvt s0, d0
    ubfx w3, w9, #4, #4             ; the UCF_ bits BUILD, EAT, MASTER, RESPAWN
.endm
.macro PSEL ws, yes, no             ; one of two texts
    CSTR x1, "\yes"
    CSTR x9, "\no"
    cmp \ws, #0
    csel x1, x1, x9, ne
    ADR x0, sb_outp
    bl sb_ps
.endm
.macro PITEM ws                     ; an item's name
    mov w0, #SEC_ITEMS
    mov x1, #0
    bl _pack_sec
    mov w9, \ws
    ubfiz x9, x9, #6, #32
    add x0, x0, x9
    ldr w0, [x0, #IT_NAME]
    bl _pack_str
    mov x1, x0
    ADR x0, sb_outp
    bl sb_ps
.endm
mo_use:
    UHIT
    ADR x0, _sb_level
    mov x1, sp
    ldr w2, [x19, #CA_A]
    add x4, sp, #48
    bl _use_block
    ADR x9, sb_uses
    ldr x1, [x9, w0, uxtw #3]
    ADR x0, sb_outp
    bl sb_ps
    ldr w22, [sp, #48+UR_BRANCH]
    PSEL w22, " WithoutItem\n", " ItemOn\n"
    ldr w21, [sp, #48+UR_EFFECT]
    cbz w21, 90f
    cmp w21, #UE_ANCHOR
    b.hi 90f                        ; the last ones are not Horizon's
    PS sb_outp, "P "
    ldp w1, w2, [sp, #48+UR_X]
    ldr w3, [sp, #48+UR_Z]
    ADR x0, sb_outp
    bl sb_pp
    PC sb_outp, 32
    ldr w9, [sp, #48+UR_STATE]
    PN sb_outp, x9
    ADR x9, sb_effs
    ldr x1, [x9, w21, uxtw #3]
    ADR x0, sb_outp
    bl sb_ps
    cmp w21, #UE_GIVE
    b.ne 1f
    ldr w22, [sp, #48+UR_ARG]
    PITEM w22
    PS sb_outp, "\")"
1:  PC sb_outp, 10
    b 90f
.section __TEXT,__cstring,cstring_literals
su_pass: .asciz "use Pass"
su_success: .asciz "use Success"
su_consume: .asciz "use Consume"
se_menu: .asciz " OpenMenu"
se_cake: .asciz " EatCake"
se_give: .asciz " GiveItem(\""
se_sleep: .asciz " Sleep"
se_anchor: .asciz " RespawnAnchor"
.section __DATA,__const
.p2align 3
sb_uses: .quad su_pass, su_success, su_consume
sb_effs: .quad 0, se_menu, se_cake, se_give, se_sleep, se_anchor
.text
mo_attack:
    ATPOS
    bl _blk_attack
    mov w21, w0
    PSEL w21, "attack true\n", "attack false\n"
    b 90f
mo_bonemeal:
    ATPOS
    ldr w4, [x19, #CA_B]
    bl _blk_bonemeal
    mov w21, w0
    PSEL w21, "bonemeal true\n", "bonemeal false\n"
    b 90f
mo_pickup:
    ATPOS
    ldr w4, [x19, #CA_A]
    bl _blk_bucket_fill
    mov w21, w0
    PS sb_outp, "pickup "
    tbnz w21, #31, 1f
    PITEM w21
    PC sb_outp, 10
    b 90f
1:  PS sb_outp, "none\n"
    b 90f
mo_empty:                           ; b: face, then sneak, creative, there is a clicked face
    ldr w9, [x19, #CA_A]
    CSTR x0, "minecraft:water_bucket"
    CSTR x1, "minecraft:lava_bucket"
    CSTR x2, "minecraft:powder_snow_bucket"
    CSTR x3, "minecraft:cod_bucket"
    cmp w9, #2
    csel x0, x1, x0, eq
    cmp w9, #3
    csel x0, x2, x0, eq
    csel x0, x3, x0, hi
    bl _item_find
    mov w4, w0
    ldr w9, [x19, #CA_B]
    and w5, w9, #15
    tst w9, #1<<6
    csinv w5, w5, wzr, ne
    ubfx w10, w9, #4, #1
    ubfx w11, w9, #5, #1
    lsl w6, w10, #UCF_SNEAK
    orr w6, w6, w11, lsl #UCF_CREATIVE
    ATPOS
    bl _blk_bucket_empty
    mov w21, w0
    PS sb_outp, "empty "
    cbz w21, 1b
    ADR x9, _place_pos
    ldp w1, w2, [x9]
    ldr w3, [x9, #8]
    ADR x0, sb_outp
    bl sb_pp
    PC sb_outp, 10
    b 90f
mo_fire:
    mov x0, x26
    ldr w1, [x19, #CA_A]
    bl _bx_fireplace
    mov w21, w0
    PSEL w21, "fire true\n", "fire false\n"
    b 90f
mo_tool:                            ; result, damage, used up
    UHIT
    ADR x0, _sb_level
    mov x1, sp
    ldr w2, [x19, #CA_A]
    add x4, sp, #48
    bl _use_tool
    mov w21, w0
    PS sb_outp, "tool "
    PN sb_outp, x21
    PC sb_outp, 32
    ldr w9, [sp, #48+UR_DAMAGE]
    PN sb_outp, x9
    PC sb_outp, 32
    ldr w9, [sp, #48+UR_CONSUME]
    PN sb_outp, x9
    PC sb_outp, 10
    b 90f
mo_bucket:                          ; b: face, then the UCF_ bits from SNEAK: result, what it becomes, where
    UHIT
    lsl w3, w3, #UCF_SNEAK
    orr w3, w3, #1<<UCF_BUILD
    ADR x0, _sb_level
    mov x1, sp
    ldr w2, [x19, #CA_A]
    add x4, sp, #48
    bl _use_bucket
    mov w21, w0
    PS sb_outp, "bucket "
    PN sb_outp, x21
    cmp w21, #USE_SUCCESS
    b.ne 1f
    PC sb_outp, 32
    ldr w22, [sp, #48+UR_ITEM]
    PITEM w22
    PC sb_outp, 32
    ldp w1, w2, [sp, #48+UR_X]
    ldr w3, [sp, #48+UR_Z]
    ADR x0, sb_outp
    bl sb_pp
1:  PC sb_outp, 10
    b 90f
mo_put:                             ; _place_block; b: face, then sneaking
    UHIT
    add x5, sp, #48                 ; PL
    str s0, [x5, #PL_YAW]
    str wzr, [x5, #PL_PITCH]
    mov w9, #PF_SNEAK
    tst w3, #1
    csel w9, w9, wzr, ne
    str w9, [x5, #PL_FLAGS]
    ADR x0, _sb_level
    ldr w1, [x19, #CA_A]
    mov x2, sp
    mov x3, x5
    mov w4, #0
    bl _place_block
    sxtw x21, w0
    PS sb_outp, "put "
    PN sb_outp, x21
    PC sb_outp, 10
    b 90f
mo_call:                            ; a: which export, b: its argument after the position
    ldr w9, [x19, #CA_A]
    ADR x10, sb_calls
    ldr x9, [x10, w9, uxtw #3]
    ATPOS
    ldr w4, [x19, #CA_B]
    blr x9
    mov w21, w0
    PS sb_outp, "call "
    PN sb_outp, x21
    PC sb_outp, 10
    b 90f
.section __DATA,__const
.p2align 3
sb_calls: .quad _blk_book, _blk_page, _blk_compost, _blk_door_open, _blk_candle_out, _blk_ignite
.text
90: ; changes, ticks, events, block events, the next random number
    bl sb_summary
    mov w0, #0
    bl sb_ticks
    PC sb_evtp, 0
    ADR x0, sb_outp
    ADR x1, sb_evt
    bl sb_ps
    ADR x21, sb_ev
    ADR x9, sb_nev
    ldr w22, [x9]
91: cbz w22, 92f
    PS sb_outp, "B "
    ldp w1, w2, [x21]
    ldr w3, [x21, #8]
    ADR x0, sb_outp
    bl sb_pp
    PC sb_outp, 32
    ldr w1, [x21, #12]
    ADR x0, sb_outp
    bl sb_pb
    PC sb_outp, 32
    ldrsw x9, [x21, #16]
    PN sb_outp, x9
    PC sb_outp, 32
    ldrsw x9, [x21, #20]
    PN sb_outp, x9
    PC sb_outp, 10
    add x21, x21, #24
    sub w22, w22, #1
    b 91b
92: PS sb_outp, "rng "
    ADR x0, _sb_level + LVL_RNG
    bl _lr_long
    PN sb_outp, x0
    PC sb_outp, 10
99: LEAVE

; ---------------------------------------------------------------- the runner
; a crash or a loop: say which case, then the calls
sb_crash:
    ENTER 1040
    ADR x9, sb_case
    ldr w9, [x9]
    ADR x10, sb_fam
    ldr x10, [x10]
    stp x0, x10, [sp]
    str x9, [sp, #16]
    CSTR x0, "signal %d in %s case %d\n"
    bl _printf
    mov x0, #0
    bl _fflush
    add x0, sp, #32
    mov w1, #120
    bl _backtrace
    mov w1, w0
    add x0, sp, #32
    mov w2, #1
    bl _backtrace_symbols_fd
    mov w0, #3
    bl __exit

.macro SBHOOK n, f
    ADR x10, \f
    str x10, [x9, #8*FX_\n]
.endm
; _sb_init(): opens the pack, starts the block modules, installs the hooks -> 0, or -1 without a pack
FN _sb_init
    ENTER 16
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbnz w0, 8f
    bl _blk_init
    cbnz w0, 8f
    ADR x19, _blk_missing
    ldr w19, [x19]
    cmp w19, #0
    cset w0, eq
    CHECK "names the pack does not know", x19
    ADR x9, _blk_fx
    SBHOOK DROP, h_drop
    SBHOOK FALL, h_fall
    SBHOOK TNT, h_tnt
    SBHOOK POP, h_pop
    SBHOOK TREE, h_tree
    SBHOOK FEATURE, h_feature
    SBHOOK ENTCOUNT, h_ents
    SBHOOK DISPENSE, h_dispense
    SBHOOK ANALOG, h_analog
    SBHOOK SHULKER, h_shulker
    SBHOOK SKYDARKEN, h_zero
    SBHOOK SUNANGLE, h_zero
    SBHOOK RAINAT, h_rainat
    SBHOOK SOUND, h_sound
    SBHOOK NOTIFY, h_notify
    SBHOOK SPILL, h_spill
    SBHOOK RECHECK, h_zero
    SBHOOK CMDPOWER, h_cmd
    SBHOOK LECTERN, h_lectern
    SBHOOK BORDER, h_border
.irp s, 4, 5, 6, 10, 11, 14
    mov w0, #\s
    ADR x1, sb_crash
    bl _signal
.endr
    mov w0, #0
    LEAVE
8:  mov w0, #-1
    LEAVE

; _sb_grow(): the hand-written cases: trees need 5 blocks above, mushrooms may not grow, trees and features say
; that they were asked
FN _sb_grow
    ADR x9, _blk_fx
    SBHOOK ILOOT, h_iloot
    SBHOOK TREECAN, h_grow
    ret
HK h_grow
    ADR x28, _bx
    BISA w22, Mushroom, 1f
    mov w0, #5
    LEAVE
1:  mov w0, #-1
    LEAVE
; _sb_hand(): the level answers like the one of the use family
FN _sb_hand
    ADR x9, _blk_fx
    SBHOOK ILOOT, h_iloot
    SBHOOK TREECAN, h_treecan
    SBHOOK TREE, h_onetree
    SBHOOK FEATURE, h_zero
    SBHOOK CORALS, h_zero
    SBHOOK BIOMEFLOWER, h_zero
    ret

; sb_partly(x0 expected text that starts with "~\n", w1 its length) -> 0 when each of its lines starts one of ours in
; sb_out, and none of ours starts with what follows a '!'
sb_partly:
    ENTER 512
    add x19, x0, #2
    add x20, x0, w1, uxtw
    ADR x9, sb_outp
    ldr x9, [x9]
    strb wzr, [x9]
1:  cmp x19, x20
    b.hs 8f
    ldrb w21, [x19]
    cmp w21, #'!'
    cset w21, eq
    add x19, x19, w21, uxtw
    mov w9, #10                     ; a newline before the line, so that it is found at the start of one
    strb w9, [sp]
    add x10, sp, #1
2:  ldrb w9, [x19], #1
    cmp w9, #10
    b.eq 3f
    strb w9, [x10], #1
    b 2b
3:  ldr w9, [sp, #1]                ; a state's number must match to its last digit
    mov w11, #0x6573
    movk w11, #0x2074, lsl #16      ; "set "
    cmp w9, w11
    b.ne 31f
    cbnz w21, 31f
    mov w9, #10
    strb w9, [x10], #1
31: strb wzr, [x10]
    mov x9, sp
    sub x22, x10, x9
    sub x22, x22, #1                ; its length
    ADR x0, sb_out
    add x1, sp, #1
    mov x2, x22
    bl _strncmp
    cbz w0, 4f
    ADR x0, sb_out
    mov x1, sp
    bl _strstr
    cmp x0, #0
    cset w0, eq
4:  ; w0 = 0 found
    cmp w0, #0
    cset w9, eq
    cmp w9, w21
    b.ne 1b
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; _sb_run(x0 family) -> cases that differ, -1 without the file. Differences go to build/t_blocks/<family>.out.
; SB_CASE=n in the environment runs and prints one case only
FN _sb_run
    ENTER 304
    mov x19, x0
    ADR x9, sb_fam
    str x19, [x9]
    ADR x9, sb_count
.irp o, 0, 32, 64, 96, 128, 160
    stp xzr, xzr, [x9, #\o]
    stp xzr, xzr, [x9, #\o+16]
.endr
    str x19, [sp]
    add x0, sp, #32
    mov x1, #256
    CSTR x2, "build/fixtures2/blocks/%s.bin"
    bl _snprintf
    add x0, sp, #32
    add x1, sp, #16
    bl _rt_read_file
    cbnz x0, 1f
    str x19, [sp]
    CSTR x0, "SKIP %s: no fixture\n"
    bl _printf
    mov w0, #-1
    LEAVE
1:  mov x20, x0                     ; to free
    ldr w21, [x0]                   ; cases
    add x22, x0, #4
    str x19, [sp]
    add x0, sp, #32
    mov x1, #256
    CSTR x2, "build/t_blocks/%s.out"
    bl _snprintf
    add x0, sp, #32
    CSTR x1, "w"
    bl _fopen
    mov x23, x0
    mov w24, #0                     ; wrong
    mov w25, #0
    mov w26, #-1
    CSTR x0, "SB_CASE"
    bl _getenv
    cbz x0, 2f
    bl _atoi
    mov w26, w0
2:  mov w0, #55
    bl _alarm
3:  cmp w25, w21
    b.hs 8f
    tbnz w26, #31, 31f
    cmp w25, w26
    b.ne 7f
31: ADR x9, sb_case
    str w25, [x9]
    mov x0, x22
    bl sb_one
    ADR x0, sb_outp
    ldr x27, [x0]
    ADR x1, sb_out
    sub x27, x27, x1                ; length
    ldr w9, [x22, #CA_NCELL]
    ldr w10, [x22, #CA_NOP]
    add x11, x22, #CA_CELLS
    mov w12, #12
    umaddl x11, w9, w12, x11
    mov w12, #20
    umaddl x11, w10, w12, x11       ; expected text
    str x11, [sp, #24]
    ldr w9, [x22, #CA_MODE]
    ADR x10, sb_count
    add x10, x10, w9, uxtw #3
    ldr w9, [x10]
    add w9, w9, #1
    str w9, [x10]
    str x10, [sp, #296]
    cmp w25, w26
    b.eq 4f
    ldr w2, [x22, #CA_NTEXT]
    ldrb w9, [x11]
    cmp w9, #'~'
    b.ne 32f
    mov x0, x11
    mov w1, w2
    bl sb_partly
    cbz w0, 7f
    b 4f
32: cmp x2, x27
    b.ne 4f
    mov x0, x11
    bl _memcmp
    cbz w0, 7f
4:  ldr x10, [sp, #296]
    ldr w9, [x10, #4]
    add w9, w9, #1
    str w9, [x10, #4]
    add w24, w24, #1
    ; case N mode M, what was expected, what came
    sub sp, sp, #48
    ldr w9, [x22, #CA_MODE]
    stp x25, x9, [sp]
    ldr w9, [x22, #CA_NTEXT]
    ldr x10, [sp, #48+24]
    stp x9, x10, [sp, #16]
    ADR x10, sb_out
    stp x27, x10, [sp, #32]
    mov x0, x23
    CSTR x1, "case %d mode %d\n%.*s---\n%.*s===\n"
    cmp w25, w26
    b.ne 5f
    GOT x0, ___stdoutp
    ldr x0, [x0]
5:  bl _fprintf
    add sp, sp, #48
7:  ldr w9, [x22]
    add x22, x22, x9
    add w25, w25, #1
    b 3b
8:  mov w0, #0
    bl _alarm
    mov x0, x23
    bl _fclose
    mov x0, x20
    bl _rt_free
    ; per mode
    mov w20, #0
9:  ADR x9, sb_count
    add x9, x9, w20, uxtw #3
    ldp w10, w11, [x9]
    cbz w10, 91f
    ADR x9, sb_mname
    ldr x9, [x9, w20, uxtw #3]
    stp x19, x9, [sp]
    stp x10, x11, [sp, #16]
    CSTR x0, "%s %s: %d cases, %d differ\n"
    bl _printf
91: add w20, w20, #1
    cmp w20, #20
    b.lo 9b
    mov w0, w24
    LEAVE
.section __TEXT,__cstring,cstring_literals
.irp m, place, shape, neighbor, random, tick, ftick, run, piston_event, shulker, survive, use, attack, bonemeal, pickup, empty, fire, tool, bucket, put, call
sm_\m: .asciz "\m"
.endr
.section __DATA,__const
.p2align 3
sb_mname:
.irp m, place, shape, neighbor, random, tick, ftick, run, piston_event, shulker, survive, use, attack, bonemeal, pickup, empty, fire, tool, bucket, put, call
    .quad sm_\m
.endr
.text

; _block_boxes: only what a moving piston stops asks for it here, and nothing here walks into one
FN _block_boxes
    mov w0, #0
    ret

; _lvl_be: only the comparator beside a sculk sensor asks for a block entity here, and the cases have none
FN _lvl_be
    mov x0, #0
    ret
