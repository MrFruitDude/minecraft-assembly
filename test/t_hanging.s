; Tests of src/hanging.s through the real entity.s, entsave.s, item.s and entname.s, over a small level of its own.
;   python3 -I test/hanging_ref.py
;   ASFLAGS=-Wa,-defsym,REAL_ENTITY=1 tools/t.sh hanging entsave entity item entname pack rng nbt json jmath
; Boxes, choice of paintings and creative order: test/hanging_ref.py. What happens and in which order is written down here
; by hand from Horizon's game/entities/{frames,paintings,melee,explosion}.rs, entity_nbt.rs and entity_nbt/hanging.rs: every
; sound, event, drop, statistic and message goes into a log that is compared as a whole.
.include "test.inc"
.include "parity.inc"
.include "blk.inc"
.include "ge.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.set HANG_DEFS_ONLY, 1
.include "../hanging.s"
.include "../../test/save_path.inc"
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_SIZE, 48
.set CT_DATA_, 16                   ; score.inc CT_DATA
.set HT_SIZE_, 48
; the log
.set O_S, 1                         ; 1..12 sounds: place break add remove rotate, the same of a glow frame, painting place break
.set O_PLACE, 1
.set O_BREAK, 2
.set O_ADD, 3
.set O_REMOVE, 4
.set O_ROTATE, 5
.set O_GLOW, 5                      ; more
.set O_PPLACE, 11
.set O_PBREAK, 12
.set O_EPLACE, 20                   ; events, + 1 by the player, + 2 by an entity
.set O_ECHANGE, 23
.set O_EDIE, 26
.set O_TELL, 30                     ; comparators
.set O_FRAME, 40                    ; drops
.set O_GFRAME, 41
.set O_PAINT, 42
.set O_ITEM, 43
.set O_SWING, 50                    ; + hand
.set O_STAT, 52
.set O_MAP, 53

.data
.p2align 3
Llvl:
    .long -64, 384, 0, 1
    .long 1, 2
    .quad 0, 0
    .long 0, 0
    .quad 1234, 0
    .quad 0x5DEECE66D^42, 0, 0, 0
    .quad 0, 0
    .space LVL_SIZE-112
edge:   .long 1000                  ; columns from this x on are not loaded
.zerofill __DATA,__bss,cells,64*128*64*2,4
.zerofill __DATA,__bss,_blk_fx,64*8,3
.globl _blk_fx
.zerofill __DATA,__bss,_ie_nodrops,4,2
.globl _ie_nodrops
.zerofill __DATA,__bss,olog,256,3
.zerofill __DATA,__bss,ologn,4,2
.zerofill __DATA,__bss,sndid,12*4,2
.zerofill __DATA,__bss,its,8*4,2             ; items: item_frame glow_item_frame painting apple filled_map air..
.zerofill __DATA,__bss,ets,4*4,2             ; entity types: item_frame glow_item_frame painting pig
.zerofill __DATA,__bss,bst,8*4,2             ; states: air stone glass repeater torch
.zerofill __DATA,__bss,hand,SK_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,player,PL_SIZE,4
.zerofill __DATA,__bss,wr,64,4
.zerofill __DATA,__bss,wr2,64,4
.zerofill __DATA,__bss,root,NV_SIZE,3
.zerofill __DATA,__bss,comp,NV_SIZE,3
.zerofill __DATA,__bss,val,NV_SIZE,3
.zerofill __DATA,__bss,crowd,4,2
.zerofill __DATA,__bss,dropat,24,3
.zerofill __DATA,__bss,ref,8,3
.zerofill __DATA,__bss,refn,8,3
.section __TEXT,__const              ; not cstring: the linker sorts and merges those
sn: .asciz "minecraft:entity.item_frame.place"
    .asciz "minecraft:entity.item_frame.break"
    .asciz "minecraft:entity.item_frame.add_item"
    .asciz "minecraft:entity.item_frame.remove_item"
    .asciz "minecraft:entity.item_frame.rotate_item"
    .asciz "minecraft:entity.glow_item_frame.place"
    .asciz "minecraft:entity.glow_item_frame.break"
    .asciz "minecraft:entity.glow_item_frame.add_item"
    .asciz "minecraft:entity.glow_item_frame.remove_item"
    .asciz "minecraft:entity.glow_item_frame.rotate_item"
    .asciz "minecraft:entity.painting.place"
    .asciz "minecraft:entity.painting.break"
in: .asciz "minecraft:item_frame"
    .asciz "minecraft:glow_item_frame"
    .asciz "minecraft:painting"
    .asciz "minecraft:apple"
    .asciz "minecraft:filled_map"
en: .asciz "minecraft:item_frame"
    .asciz "minecraft:glow_item_frame"
    .asciz "minecraft:painting"
    .asciz "minecraft:pig"
bn: .asciz "minecraft:air"
    .asciz "minecraft:stone"
    .asciz "minecraft:glass"
    .asciz "minecraft:repeater"
    .asciz "minecraft:torch"
.set T_FRAME, 0
.set T_GLOW, 1
.set T_PAINT, 2
.set T_PIG, 3
.set I_APPLE, 3
.set I_MAP, 4
.set B_AIR, 0
.set B_STONE, 1
.set B_GLASS, 2
.set B_REPEATER, 3
.set B_TORCH, 4
.section __TEXT,__const
.p2align 3
steps:  .long 0, -1, 0,  0, 1, 0,  0, 0, -1,  0, 0, 1,  -1, 0, 0,  1, 0, 0
lefts:  .long 0, 0, 0,  0, 0, 0,  -1, 0, 0,  1, 0, 0,  0, 0, 1,  0, 0, -1
all:    .double -40, -70, -40, 40, 80, 40
.text
.p2align 2

; ================================================================ the level and everybody who is told
.macro CELL
    add w9, w1, #32
    add w10, w2, #64
    add w11, w3, #32
    lsr w12, w9, #6
    orr w12, w12, w10, lsr #7
    orr w12, w12, w11, lsr #6
    add w10, w11, w10, lsl #6
    add w9, w9, w10, lsl #6
    cmp w12, #1
.endm
FN _lvl_get
    CELL
    b.hs 1f
    ADR x10, cells
    ldrh w0, [x10, w9, uxtw #1]
    ret
1:  mov w0, #0
    ret
FN _lvl_set
    CELL
    b.hs 1f
    ADR x10, cells
    ldrh w0, [x10, w9, uxtw #1]
    strh w4, [x10, w9, uxtw #1]
    ret
1:  mov w0, #-1
    ret
FN _lvl_loaded
    ADR x9, edge
    ldr w9, [x9]
    cmp w1, w9
    cset w0, lt
    ret
FN _lvl_height
    mov w0, #-64
    ret
; note(w9 code). Leaf, x10-x12
note:
    ADR x10, ologn
    ldr w11, [x10]
    add w12, w11, #1
    and w12, w12, #127
    str w12, [x10]
    ADR x10, olog
    strb w9, [x10, w11, uxtw]
    ret
FN _lvl_sound
    ADR x10, sndid
    mov w9, #0
1:  ldr w11, [x10, w9, uxtw #2]
    add w9, w9, #1
    cmp w11, w1
    b.eq note
    cmp w9, #12
    b.lo 1b
    mov w9, #99
    b note
FN _ge_post
    mov w9, #99
    mov w10, #O_EPLACE
    cmp w1, #GE_entity_place
    csel w9, w10, w9, eq
    mov w10, #O_ECHANGE
    cmp w1, #GE_block_change
    csel w9, w10, w9, eq
    mov w10, #O_EDIE
    cmp w1, #GE_entity_die
    csel w9, w10, w9, eq
    cmp x2, #1
    cinc w9, w9, eq
    b.ls note
    add w9, w9, #2
    b note
FN _blk_contents
    mov w9, #O_TELL
    b note
FN _stat_used
    mov w9, #O_STAT
    b note
FN _sv_swing
    add w9, w0, #O_SWING
    b note
FN _maps_unframed
    mov w9, #O_MAP
    b note
FN _maps_crowded
    ADR x9, crowd
    ldr w0, [x9]
    ret
FN _ent_drop
    ADR x9, dropat
    stp d0, d1, [x9]
    str d2, [x9, #16]
    ldr w10, [x1, #SK_ITEM]
    ADR x11, its
    mov w9, #0
1:  ldr w12, [x11, w9, uxtw #2]
    cmp w12, w10
    b.eq 2f
    add w9, w9, #1
    cmp w9, #3
    b.lo 1b
2:  add w9, w9, #O_FRAME
    b note
FN _phys_collide
    brk #1
FN _gui_trd
    ret
; a name as it came
FN _sb_comp
    ENTER
    mov x19, x0
    mov x20, x1
    add x0, x1, #CT_DATA_
    bl _malloc
    mov x21, x0
    str xzr, [x21]
    str w20, [x21, #8]
    add x0, x21, #CT_DATA_
    mov x1, x19
    mov x2, x20
    bl _memcpy
    mov x0, x21
    LEAVE
FN _sb_comp_free
    b _free

; ================================================================ helpers
; EXPECT text, codes..: the log is exactly this. It is empty afterwards
.macro EXPECT text, codes:vararg
.section __TEXT,__const
881: .byte \codes
882:
.text
    ADR x0, 881b
    mov w1, #(882b-881b)
    bl logged
    CHECK "\text", x1
.endm
.macro SILENT_ text
    mov x0, #0
    mov w1, #0
    bl logged
    CHECK "\text", x1
.endm
logged:
    ADR x9, ologn
    ldr w10, [x9]
    str wzr, [x9]
    cmp w10, w1
    b.ne 8f
    ADR x11, olog
1:  cbz w1, 7f
    sub w1, w1, #1
    ldrb w12, [x0, w1, uxtw]
    ldrb w13, [x11, w1, uxtw]
    cmp w12, w13
    b.eq 1b
8:  ADR x11, olog                   ; the first eight as the index
    ldr x1, [x11]
    mov w0, #0
    ret
7:  mov w0, #1
    ret
.macro IS text, reg, want
    MOV32 w9, \want
    cmp \reg, w9
    cset w0, eq
    CHECK "\text", #0
.endm
.macro WORD text, off, want
    ldr w8, [x20, #\off]
    IS "\text", w8, \want
.endm
.macro HAND n, count
    ADR x0, hand
    mov w1, #\n
    mov w2, #\count
    bl give
.endm
.macro COUNT text, want
    ADR x9, hand
    ldr w8, [x9, #SK_COUNT]
    IS "\text", w8, \want
.endm
.macro MODE m
    ADR x9, player
    mov w10, #\m
    str w10, [x9, #PL_MODE]
.endm
.macro RULE v
    ADR x9, _ie_nodrops
    mov w10, #\v
    str w10, [x9]
.endm
; give(x0 SK*, w1 number, w2 count)
give:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    bl _item_clear
    cbz w21, 9f
    ADR x9, its
    ldr w1, [x9, w20, uxtw #2]
    mov x0, x19
    mov w2, w21
    bl _item_set
9:  LEAVE
; block(w0 number, w1 x, w2 y, w3 z)
block:
    ADR x9, bst
    ldr w4, [x9, w0, uxtw #2]
    b _lvl_set
.macro BLOCK n, x, y, z
    mov w0, #\n
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    bl block
.endm
; fresh(): no entity, no block, an empty log, survival, drops on
fresh:
    ENTER 8*64
1:  ADR x0, Llvl
    ADR x1, all
    mov x2, sp
    mov w3, #64
    bl _ent_in_box
    mov w19, w0
    mov x20, sp
2:  cbz w19, 3f
    sub w19, w19, #1
    ldr x0, [x20], #8
    bl _ent_forget
    b 2b
3:  ADR x0, cells
    MOV32 w1, 64*128*64*2
    bl _bzero
    ADR x9, ologn
    str wzr, [x9]
    MODE 0
    RULE 0
    ADR x9, edge
    mov w10, #1000
    str w10, [x9]
    LEAVE
; there() -> x0 the entity with the highest id, w1 how many
there:
    ENTER 8*64
    ADR x0, Llvl
    ADR x1, all
    mov x2, sp
    mov w3, #64
    bl _ent_in_box
    mov w1, w0
    mov w10, w0
    mov x11, sp
    mov x0, #0
    mov w12, #0
1:  cbz w10, 2f
    sub w10, w10, #1
    ldr x13, [x11], #8
    ldr w14, [x13, #EN_ID]
    cmp w14, w12
    csel x0, x13, x0, hs
    csel w12, w14, w12, hs
    b 1b
2:  LEAVE
.macro THERE text, want
    bl there
    mov x20, x0
    IS "\text", w1, \want
.endm
; hang(w0 type, w1 face, w2 x, w3 y, w4 z) -> x0: without a look at the wall
hang:
    ENTER
    mov w20, w0
    mov w21, w1
    mov w22, w2
    mov w23, w3
    mov w24, w4
    ADR x9, ets
    ldr w1, [x9, w0, uxtw #2]
    ADR x0, Llvl
    scvtf d0, w22
    scvtf d1, w23
    scvtf d2, w24
    bl _ent_spawn
    mov x19, x0
    str w22, [x19, #HG_POS]
    str w23, [x19, #HG_POS+4]
    str w24, [x19, #HG_POS+8]
    str w21, [x19, #HG_FACE]
    fmov s0, #1.0
    str s0, [x19, #HG_CHANCE]
    cmp w20, #T_PAINT
    b.ne 1f
    CSTR x9, "minecraft:kebab"
    str x9, [x19, #HG_VARIANT]
1:  mov x0, x19
    bl _hang_refit
    mov x0, x19
    LEAVE
.macro HANG t, face, x, y, z
    mov w0, #\t
    mov w1, #\face
    mov w2, #\x
    mov w3, #\y
    mov w4, #\z
    bl hang
    mov x20, x0
.endm
.macro HOLDS text, want
    mov x0, x20
    CKCALL _hang_survives
    IS "\text", w0, \want
.endm
; put(x20 frame, w0 item number): into it, without a sound
put:
    ENTER
    mov w1, w0
    add x0, x20, #EN_STACK
    mov w2, #1
    bl give
    mov x0, x20
    bl _hang_refit
    LEAVE
framed:
    ENTER
.irp k, 0, 1, 2, 3
    ADR x9, ets
    ldr w9, [x9, #4*\k]
    ADR x0, Lframed
    str w9, [x0, #EN_TYPE]
    CKCALL _hang_framed
    IS "a frame or not", w0, (1 - \k / 2)
.endr
    LEAVE
.zerofill __DATA,__bss,Lframed,EN_SIZE,3
.macro PUT n
    mov w0, #\n
    bl put
.endm
; useon(w0 face, w1 x, w2 y, w3 z) with the hand -> w0
useon:
    ENTER HT_SIZE_
    stp w1, w2, [sp, #HT_X]
    stp w3, w0, [sp, #HT_Z]
    ADR x0, Llvl
    ADR x1, player
    ADR x2, hand
    mov x3, sp
    CKCALL _hang_use_on
    LEAVE
.macro USEON text, face, x, y, z, want
    mov w0, #\face
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    bl useon
    IS "\text", w0, \want
.endm
.macro CLICK text, want
    mov x0, x20
    ADR x1, iv
    ADR x2, player
    CKCALL _hang_use
    IS "\text", w0, \want
.endm
.macro STRIKE text, want
    mov x0, x20
    ADR x1, player
    CKCALL _hang_strike
    IS "\text", w0, \want
.endm
; hit(x20, x0 cstr damage type, x1 who) -> w0
hit:
    ENTER
    mov x21, x1
    mov x1, x0
    CSTR x0, "minecraft:damage_type"
    bl _reg_find
    mov w1, w0
    mov x0, x20
    fmov s0, #1.0
    mov x2, x21
    CKCALL _hang_hurt
    LEAVE
.macro HIT text, type, by, want
    CSTR x0, "\type"
    mov x1, \by
    bl hit
    IS "\text", w0, \want
.endm
.macro GONE text, want
    bl there
    IS "\text", w1, 1-\want
.endm

; ================================================================ against hanging_ref.py
.set R_BOXES, 0
.set R_WALLS, 4
.set R_NAMES, 8
.set R_PLACE, 12
.set R_SHOWN, 16
.set R_OTHER, 20
boxes:
    ENTER 64
    ADR x9, ref
    ldr x19, [x9]
    ldr w21, [x19, #R_BOXES]
    add x22, x19, #32
    mov w23, #0
1:  cmp w23, w21
    b.hs 9f
    ldp w0, w1, [x22]
    sub w0, w0, #1
    ldp w2, w3, [x22, #16]
    ldr w4, [x22, #24]
    bl hang
    mov x20, x0
    ldr w9, [x22, #8]
    cbz w9, 2f
    PUT I_MAP
    ADR x0, comp                    ; {map_id: 7}
    bl mapid
    add x0, x20, #EN_STACK
    ADR x1, comp
    bl _item_comp_set
2:  ldr w9, [x22]
    cmp w9, #3
    b.ne 3f
    CSTR x0, "minecraft:painting_variant"
    ldr w1, [x22, #12]
    bl _reg_name
    str x0, [x20, #HG_VARIANT]
3:  mov x0, x20
    CKCALL _hang_refit
    mov x0, x20
    mov x1, sp
    bl _ent_box
    mov x0, sp
    add x1, x22, #32
    mov x2, #48
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "box", x23
    ; the middle, and that a search for a point of its far corner finds it
    ldp d0, d1, [x22, #32]
    ldp d2, d3, [x22, #48]
    ldp d4, d5, [x22, #64]
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    fmov d6, #0.5
    fmul d0, d0, d6
    fmul d1, d1, d6
    fmul d2, d2, d6
    ldp d3, d4, [x20, #EN_POS]
    ldr d5, [x20, #EN_POS+16]
    fcmp d0, d3
    fccmp d1, d4, #0, eq
    fccmp d2, d5, #0, eq
    cset w0, eq
    CHECK "middle", x23
    ldp d0, d1, [x22, #56]
    ldr d2, [x22, #72]
    MOV64 x9, 0x3f847ae147ae147b    ; 0.01
    fmov d6, x9
    fsub d3, d0, d6
    fsub d4, d1, d6
    fsub d5, d2, d6
    stp d3, d4, [sp]
    stp d5, d0, [sp, #16]
    stp d1, d2, [sp, #32]
    ADR x0, Llvl
    mov x1, sp
    add x2, sp, #48
    mov w3, #1
    bl _ent_in_box
    cmp w0, #1
    cset w0, eq
    CHECK "found by its corner", x23
    mov x0, x20
    bl _ent_forget
    add x22, x22, #80
    add w23, w23, #1
    b 1b
9:  LEAVE
; mapid(x0 NV *out): the compound {"minecraft:map_id": 7}
mapid:
    ENTER
    mov x21, x0
    ADR x19, wr
    mov x0, x19
    bl _nbtw_init
    mov x0, x19
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x19
    CSTR x1, "minecraft:map_id"
    mov x2, #7
    bl _nbtw_int
    mov x0, x19
    bl _nbtw_end
    mov x0, x21
    ldp x1, x2, [x19]
    bl _nbtr_root
    LEAVE

; every wall is clicked 60 times: the same choice of largest ones comes back, and all of them do
walls:
    ENTER 16+64
    ADR x9, ref
    ldr x19, [x9]
    ldp w9, w24, [x19]
    mov w10, #80
    umaddl x22, w9, w10, x19
    add x22, x22, #32
    mov w23, #0
1:  cmp w23, w24
    b.hs 9f
    bl fresh
    ldr w25, [x22]                  ; face; the clicked block is at 0 0 0
    ldr w26, [x22, #4]
2:  ldr w27, [x22, #12]
3:  ADR x9, lefts
    mov w10, #12
    umaddl x9, w25, w10, x9
    ldp w1, w2, [x9]
    ldr w3, [x9, #8]
    mul w1, w1, w26
    mul w3, w3, w26
    mov w2, w27
    mov w0, #B_STONE
    bl block
    add w27, w27, #1
    ldr w9, [x22, #16]
    cmp w27, w9
    b.le 3b
    add w26, w26, #1
    ldr w9, [x22, #8]
    cmp w26, w9
    b.le 2b
    str xzr, [sp]                   ; bits of those that came
    mov w28, #60
4:  HAND T_PAINT, 1
    mov w0, w25
    mov w1, #0
    mov w2, #0
    mov w3, #0
    bl useon
    mov w21, w0
    bl there
    cmp w1, #1
    ccmp w21, #1, #0, eq
    b.ne 8f
    mov x20, x0
    CSTR x0, "minecraft:painting_variant"
    ldr x1, [x20, #HG_VARIANT]
    bl _reg_find
    ldr w9, [x22, #20]              ; one of the list?
    add x10, x22, #24
    mov w11, #0
5:  cmp w11, w9
    b.hs 8f
    ldr w12, [x10, w11, uxtw #2]
    cmp w12, w0
    b.eq 6f
    add w11, w11, #1
    b 5b
6:  mov x12, #1
    lsl x12, x12, x11
    ldr x13, [sp]
    orr x13, x13, x12
    str x13, [sp]
    mov x0, x20
    bl _ent_forget
    subs w28, w28, #1
    b.ne 4b
    ldr x13, [sp]
    fmov d0, x13
    cnt v0.8b, v0.8b
    addv b0, v0.8b
    fmov w12, s0
    ldr w9, [x22, #20]              ; of up to 6 all, of more at least 5
    cmp w9, #6
    mov w10, #5
    csel w9, w9, w10, ls
    cmp w12, w9
    cset w0, hs
    b 7f
8:  mov w0, #0
7:  CHECK "wall", x23
    add x22, x22, #192
    add w23, w23, #1
    b 1b
9:  bl fresh
    LEAVE

presets:
    ENTER 4*128
    ADR x9, ref
    ldr x19, [x9]
    ldp w9, w10, [x19]
    mov w11, #80
    umaddl x22, w9, w11, x19
    mov w11, #192
    umaddl x22, w10, w11, x22
    add x22, x22, #32               ; sizes
    ldr w9, [x19, #R_NAMES]
    add x22, x22, w9, uxtw #3
    ldr w9, [x19, #R_PLACE]
    add x22, x22, w9, uxtw #2       ; what is shown
    mov w23, #0
1:  mov w0, w23
    mov x1, sp
    mov w2, #128
    CKCALL _hang_presets
    add x9, x19, #R_SHOWN
    ldr w24, [x9, w23, uxtw #2]
    cmp w0, w24
    cset w0, eq
    CHECK "presets: how many", x23
    mov x0, sp
    mov x1, x22
    ubfiz x2, x24, #2, #32
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "presets: order", x23
    add x22, x22, w24, uxtw #2
    add w23, w23, #1
    cmp w23, #2
    b.lo 1b
    LEAVE

; ================================================================ holding on
holds:
    ENTER
    bl fresh
    HANG T_FRAME, 3, 0, 0, 0
    HOLDS "nothing behind", 0
    BLOCK B_GLASS, 0, 0, -1
    HOLDS "glass is legacy solid", 1
    BLOCK B_TORCH, 0, 0, -1
    HOLDS "a torch is not", 0
    BLOCK B_REPEATER, 0, 0, -1
    HOLDS "a repeater is enough", 1
    BLOCK B_STONE, 0, 0, 0
    HOLDS "a block in its own place", 0
    BLOCK B_TORCH, 0, 0, 0
    HOLDS "a torch there has no box", 1
    mov w9, #1
    str w9, [x20, #HG_FIXED]
    BLOCK B_STONE, 0, 0, 0
    HOLDS "fixed holds anywhere", 1
    bl fresh
    HANG T_FRAME, 1, 0, 0, 0
    BLOCK B_REPEATER, 0, -1, 0
    HOLDS "not on a repeater from above", 0
    BLOCK B_STONE, 0, -1, 0
    HOLDS "on the floor", 1
    HANG T_FRAME, 0, 0, 0, 0
    BLOCK B_STONE, 0, 1, 0
    HOLDS "the ceiling of the same block", 1
    HANG T_GLOW, 0, 0, 0, 0
    HOLDS "two that look the same way", 0
    ; paintings
    bl fresh
    BLOCK B_STONE, 0, 0, -1
    BLOCK B_STONE, 1, 0, -1
    HANG T_PAINT, 3, 0, 0, 0
    HOLDS "painting", 1
    HANG T_FRAME, 3, 1, 0, 0
    HOLDS "a frame beside it", 1
    HANG T_FRAME, 3, 0, 0, 0
    HOLDS "a frame on it", 0
    mov x0, x20
    bl _ent_forget
    HANG T_PAINT, 3, 1, 0, 0
    HOLDS "a painting on the frame", 0
    ; a corner: paintings mind every painting, frames only their own direction
    bl fresh
    BLOCK B_STONE, 0, 0, -1
    BLOCK B_STONE, -1, 0, 0
    HANG T_PAINT, 3, 0, 0, 0
    HANG T_PAINT, 5, 0, 0, 0
    HOLDS "a painting across the corner", 0
    mov x0, x20
    bl _ent_forget
    HANG T_FRAME, 5, 0, 0, 0
    HOLDS "a frame across the corner", 1
    ; not loaded: no word against it
    bl fresh
    HANG T_FRAME, 3, 8, 0, 0
    ADR x9, edge
    mov w10, #8
    str w10, [x9]
    HOLDS "not loaded", 1
    bl fresh
    LEAVE

; ================================================================ placing
placing:
    ENTER
    bl fresh
    BLOCK B_STONE, 0, 0, 0
    HAND I_APPLE, 3
    USEON "an apple is none", 3, 0, 0, 0, 0
    HAND T_FRAME, 3
    USEON "frame", 3, 0, 0, 0, 1
    EXPECT "frame: place", O_PLACE, O_EPLACE+1
    COUNT "frame: one less", 2
    THERE "frame: there", 1
    WORD "frame: x", HG_POS, 0
    WORD "frame: z", HG_POS+8, 1
    WORD "frame: face", HG_FACE, 3
    WORD "frame: yaw", EN_YAW, 0
    WORD "frame: chance", HG_CHANCE, 0x3f800000
    USEON "a second one there", 3, 0, 0, 0, 2
    EXPECT "second: only the statistic", O_STAT
    COUNT "second: none used up", 2
    THERE "second: not there", 1
    USEON "below", 0, 0, 0, 0, 1
    THERE "below: there", 2
    WORD "below: pitch", EN_PITCH, 0x42b40000
    WORD "below: y", HG_POS+4, 0xffffffff
    EXPECT "below: place", O_PLACE, O_EPLACE+1
    MODE 1
    HAND T_GLOW, 1
    USEON "glow", 1, 0, 0, 0, 1
    EXPECT "glow: place", O_PLACE+O_GLOW, O_EPLACE+1
    COUNT "creative keeps it", 1
    THERE "glow: there", 3
    WORD "glow: pitch", EN_PITCH, 0xc2b40000
    MODE 0
    ; the world's ceiling is 320
    HAND T_FRAME, 1
    USEON "above the world", 1, 0, 319, 0, 2
    SILENT_ "above the world: nothing"
    HAND T_PAINT, 2
    USEON "painting on the floor", 1, 0, 0, 0, 2
    SILENT_ "painting on the floor: nothing"
    bl fresh
    BLOCK B_TORCH, 0, 0, 0
    USEON "painting on a torch", 3, 0, 0, 0, 2
    EXPECT "painting on a torch: statistic", O_STAT
    COUNT "painting on a torch: kept", 2
    THERE "painting on a torch: none", 0
    BLOCK B_STONE, 0, 0, 0
    USEON "painting", 4, 0, 0, 0, 1
    EXPECT "painting: place", O_PPLACE, O_EPLACE+1
    COUNT "painting: one less", 1
    THERE "painting: there", 1
    WORD "painting: yaw", EN_YAW, 0x42b40000
    ; one with a variant: match is 2 by 2 and needs the room, kebab is 1 by 1
    bl fresh
    BLOCK B_STONE, 0, 0, 0
    CSTR x0, "minecraft:match"
    bl varied
    USEON "match on one block", 3, 0, 0, 0, 2
    EXPECT "match on one block: statistic", O_STAT
    BLOCK B_STONE, 1, 0, 0
    BLOCK B_STONE, 0, 1, 0
    BLOCK B_STONE, 1, 1, 0
    USEON "match on four", 3, 0, 0, 0, 1
    EXPECT "match: place", O_PPLACE, O_EPLACE+1
    THERE "match: there", 1
    ldr x0, [x20, #HG_VARIANT]
    CSTR x1, "minecraft:match"
    bl _strcmp
    IS "it is a match", w0, 0
    WORD "match: width", HG_SIZE, 2
    ; what the tooltip asks
    ADR x0, hand
    CSTR x0, "minecraft:match"
    bl varied
    ADR x0, hand
    ADR x1, val
    CKCALL _hang_variant
    cbz x0, 1f
    CSTR x1, "minecraft:match"
    bl _strcmp
1:  IS "the stack's variant", w0, 0
    ADR x9, val
    ldr w8, [x9, #4]
    IS "the stack's height", w8, 2
    ; a frame with a name and data of its own
    bl fresh
    BLOCK B_STONE, 0, 0, 0
    bl dressed
    USEON "dressed", 3, 0, 0, 0, 1
    THERE "dressed: there", 1
    WORD "dressed: fixed", HG_FIXED, 1
    WORD "dressed: turn", HG_TURN, 3
    WORD "dressed: chance", HG_CHANCE, 0x3f800000
    WORD "dressed: face as clicked", HG_FACE, 3
    ldr w8, [x20, #EN_FLAGS]
    MOV32 w9, EF2_INVISIBLE|EF2_NAMED
    and w8, w8, w9
    IS "dressed: invisible, named", w8, EF2_INVISIBLE|EF2_NAMED
    ldr w8, [x20, #E_PF]
    and w8, w8, #PF_INVULN
    IS "dressed: invulnerable", w8, PF_INVULN
    ldr w8, [x20, #EN_STACK+SK_COUNT]
    IS "dressed: holds something", w8, 1
    bl fresh
    LEAVE
; comps(x19 writer, begun): closes it and gives the hand its components
.macro WBEGIN name
    mov x0, x19
    CSTR x1, "\name"
    bl _nbtw_begin
.endm
.macro WEND
    mov x0, x19
    bl _nbtw_end
.endm
.macro WNUM kind, name, v
    mov x0, x19
    CSTR x1, "\name"
    MOV64 x2, \v
    bl _nbtw_\kind
.endm
.macro WSTR name, text
    mov x0, x19
    CSTR x1, "\name"
    CSTR x2, "\text"
    bl _nbtw_string
.endm
.macro WINIT w
    ADR x19, \w
    mov x0, x19
    bl _nbtw_init
.endm
; varied(x0 cstr): the hand holds two paintings of that variant
varied:
    ENTER
    mov x21, x0
    HAND T_PAINT, 2
    WINIT wr
    WBEGIN ""
    mov x0, x19
    CSTR x1, "minecraft:painting/variant"
    mov x2, x21
    bl _nbtw_string
    WEND
    b clothe
dressed:
    ENTER
    HAND T_FRAME, 1
    WINIT wr
    WBEGIN ""
    WSTR "minecraft:custom_name", "Shelf"
    WBEGIN "minecraft:entity_data"
    WSTR "id", "minecraft:item_frame"
    WNUM byte, "Fixed", 1
    WNUM byte, "Invisible", 1
    WNUM byte, "Invulnerable", 1
    WNUM byte, "ItemRotation", 11
    WBEGIN "Item"
    WSTR "id", "minecraft:apple"
    WNUM int, "count", 5
    WEND
    WEND
    WEND
clothe:
    ADR x0, comp
    ldp x1, x2, [x19]
    bl _nbtr_root
    ADR x0, hand
    ADR x1, comp
    bl _item_comp_set
    LEAVE

; ================================================================ clicks
clicks:
    ENTER
    bl fresh
    ADR x0, iv
    mov w1, #IV_SIZE
    bl _bzero
    HANG T_PAINT, 3, 5, 0, 0
    CLICK "painting takes none", 0
    HANG T_PIG, 3, 9, 0, 0
    CLICK "a pig does not hang", 0xffffffff
    HANG T_FRAME, 3, 0, 0, 0
    CLICK "empty hands", 0
    SILENT_ "empty hands: nothing"
    ADR x0, iv
    mov w1, #I_APPLE
    mov w2, #3
    bl give
    CLICK "an apple", 1
    EXPECT "apple: in", O_ADD, O_TELL, O_ECHANGE+1, O_SWING
    ADR x9, iv
    ldr w8, [x9, #SK_COUNT]
    IS "one apple less", w8, 2
    ldr w8, [x20, #EN_STACK+SK_COUNT]
    IS "one apple in it", w8, 1
    mov w21, #1
1:  CLICK "turn", 1
    EXPECT "turned", O_ROTATE, O_TELL, O_ECHANGE+1, O_SWING
    ldr w8, [x20, #HG_TURN]
    and w9, w21, #7
    cmp w8, w9
    cset w0, eq
    CHECK "turns", x21
    add w21, w21, #1
    cmp w21, #9
    b.ls 1b
    mov w9, #-3                     ; from a save: Java's remainder
    str w9, [x20, #HG_TURN]
    CLICK "from -3", 1
    WORD "to -2", HG_TURN, 0xfffffffe
    EXPECT "from -3: turned", O_ROTATE, O_TELL, O_ECHANGE+1, O_SWING
    mov w9, #1
    str w9, [x20, #HG_FIXED]
    CLICK "fixed", 0
    SILENT_ "fixed: nothing"
    ; the off hand, creative, a glow frame
    ADR x0, iv
    bl _item_clear
    ADR x0, iv+40*SK_SIZE
    mov w1, #I_MAP
    mov w2, #1
    bl give
    MODE 1
    HANG T_GLOW, 3, 2, 0, 0
    CLICK "off hand", 1
    EXPECT "off hand: in", O_ADD+O_GLOW, O_TELL, O_ECHANGE+1, O_SWING+1
    ADR x9, iv+40*SK_SIZE
    ldr w8, [x9, #SK_COUNT]
    IS "creative keeps it", w8, 1
    ; a map with too many markers stays
    HANG T_FRAME, 3, 3, 0, 0
    ADR x0, comp
    bl mapid
    ADR x0, iv+40*SK_SIZE
    ADR x1, comp
    bl _item_comp_set
    ADR x9, crowd
    mov w10, #1
    str w10, [x9]
    CLICK "a crowded map", 1
    SILENT_ "a crowded map: nothing"
    ldr w8, [x20, #EN_STACK+SK_COUNT]
    IS "a crowded map: not in", w8, 0
    ADR x9, crowd
    str wzr, [x9]
    CLICK "a map", 1
    ldr d0, [x20, #E_BOX]
    fmov d1, #3.0
    fcmp d0, d1
    cset w0, eq
    CHECK "a map widens it", #0
    bl fresh
    LEAVE

; what a comparator reads
.macro SIGNAL text, want
    ADR x0, Llvl
    mov w1, #0
    mov w2, #0
    mov w3, #0
    mov w4, #3
    ADR x9, _blk_fx
    ldr x9, [x9, #8*FX_FRAME]
    blr x9
    IS "\text", w0, \want
.endm
signals:
    ENTER
    bl fresh
    SIGNAL "no frame", 0xffffffff
    HANG T_FRAME, 2, 0, 0, 0
    SIGNAL "another direction", 0xffffffff
    HANG T_FRAME, 3, 0, 0, 0
    SIGNAL "an empty one", 0
    PUT I_APPLE
    SIGNAL "an apple", 1
    mov w9, #7
    str w9, [x20, #HG_TURN]
    SIGNAL "turned seven times", 8
    HANG T_GLOW, 3, 0, 0, 0
    SIGNAL "two of them", 0xffffffff
    bl fresh
    LEAVE

; ================================================================ hits
strikes:
    ENTER
    bl fresh
    ; survival, with an apple: first the apple, then the frame
    HANG T_FRAME, 3, 0, 0, 0
    PUT I_APPLE
    STRIKE "apple", 1
    EXPECT "apple out", O_TELL, O_ITEM, O_ECHANGE+1, O_REMOVE
    GONE "the frame stays", 0
    ldr w8, [x20, #EN_STACK+SK_COUNT]
    IS "and is empty", w8, 0
    STRIKE "empty", 1
    EXPECT "frame off", O_EDIE+1, O_BREAK, O_FRAME, O_ECHANGE+1
    GONE "gone", 1
    ; 0.15 out of the wall
    ADR x9, dropat
    ldr d0, [x9, #16]
    MOV64 x9, 0x3fc7333333333333    ; 0.5 - 0.46875 + 0.15
    fmov d1, x9
    fabd d0, d0, d1
    MOV64 x9, 0x3ddb7cdfd9d7bdbb    ; 1e-10
    fmov d1, x9
    fcmp d0, d1
    cset w0, mi
    CHECK "falls before the wall", #0
    ; creative: nothing falls
    MODE 1
    HANG T_GLOW, 3, 0, 0, 0
    PUT I_APPLE
    STRIKE "creative", 1
    EXPECT "creative: apple gone", O_TELL, O_ECHANGE+1, O_REMOVE+O_GLOW
    STRIKE "creative, empty", 1
    EXPECT "creative: frame gone", O_EDIE+1, O_BREAK+O_GLOW, O_ECHANGE+1
    ; fixed and invulnerable
    HANG T_FRAME, 3, 0, 0, 0
    mov w9, #1
    str w9, [x20, #HG_FIXED]
    STRIKE "creative, fixed", 1
    SILENT_ "creative, fixed: nothing"
    MODE 0
    STRIKE "fixed", 2
    SILENT_ "fixed: nothing"
    str wzr, [x20, #HG_FIXED]
    ldr w9, [x20, #E_PF]
    orr w9, w9, #PF_INVULN
    str w9, [x20, #E_PF]
    STRIKE "invulnerable", 2
    SILENT_ "invulnerable: nothing"
    MODE 1
    STRIKE "invulnerable, creative", 1
    EXPECT "invulnerable, creative: gone", O_EDIE+1, O_BREAK, O_ECHANGE+1
    MODE 0
    ; entity_drops off
    RULE 1
    HANG T_FRAME, 3, 0, 0, 0
    PUT I_APPLE
    STRIKE "no drops", 1
    EXPECT "no drops: apple gone", O_TELL, O_ECHANGE+1, O_REMOVE
    STRIKE "no drops, empty", 1
    EXPECT "no drops: frame gone", O_EDIE+1, O_BREAK, O_ECHANGE+1
    HANG T_PAINT, 3, 0, 0, 0
    STRIKE "no drops, painting", 1
    EXPECT "no drops: not even the sound", O_EDIE+1
    RULE 0
    HANG T_PAINT, 3, 0, 0, 0
    STRIKE "painting", 1
    EXPECT "painting off", O_EDIE+1, O_PBREAK, O_PAINT
    MODE 1
    HANG T_PAINT, 3, 0, 0, 0
    STRIKE "painting, creative", 1
    EXPECT "painting, creative", O_EDIE+1, O_PBREAK
    MODE 0
    ; ItemDropChance 0, a map, the ceiling
    HANG T_FRAME, 0, 0, 0, 0
    PUT I_APPLE
    str wzr, [x20, #HG_CHANCE]
    STRIKE "chance 0", 1
    EXPECT "chance 0: apple lost", O_TELL, O_ECHANGE+1, O_REMOVE
    fmov s0, #1.0
    str s0, [x20, #HG_CHANCE]
    PUT I_MAP
    ADR x0, comp
    bl mapid
    add x0, x20, #EN_STACK
    ADR x1, comp
    bl _item_comp_set
    STRIKE "map", 1
    EXPECT "the map forgets it", O_MAP, O_TELL, O_ITEM, O_ECHANGE+1, O_REMOVE
    ADR x9, dropat
    ldr d0, [x9, #8]                ; 0.96875 - 0.25
    MOV64 x9, 0x3fe7000000000000
    fmov d1, x9
    fcmp d0, d1
    cset w0, eq
    CHECK "falls lower from the ceiling", #0
    HANG T_PIG, 3, 9, 0, 0
    STRIKE "a pig", 0
    bl fresh
    LEAVE

.macro GRIEF v
    ADR x9, _ent_g
    mov w10, #\v
    str w10, [x9, #G_GRIEF]
.endm
hurts:
    ENTER
    bl fresh
    ADR x0, player
    mov x1, #0
    mov x2, #0
    ADR x3, Llvl
    bl _ent_set_player
    GRIEF 1
    HANG T_PIG, 3, 9, 0, 0
    mov x24, x20
    mov x9, #1                      ; anything: it makes it a mob
    str x9, [x24, #EN_AI]
    ; an arrow: like a hand
    HANG T_FRAME, 3, 0, 0, 0
    PUT I_APPLE
    HIT "arrow", "minecraft:arrow", #1, 1
    EXPECT "arrow: apple out", O_TELL, O_ITEM, O_ECHANGE+1, O_REMOVE
    HIT "arrow of a mob", "minecraft:arrow", x24, 1
    EXPECT "arrow of a mob: frame off", O_EDIE+2, O_BREAK, O_FRAME, O_ECHANGE+2
    ; a mob that may not grief: only what is in it
    GRIEF 0
    HANG T_FRAME, 3, 0, 0, 0
    PUT I_APPLE
    HIT "no griefing, filled", "minecraft:arrow", x24, 1
    EXPECT "no griefing: apple out", O_TELL, O_ITEM, O_ECHANGE+2, O_REMOVE
    HIT "no griefing, empty", "minecraft:arrow", x24, 0
    HIT "no griefing, blast", "minecraft:explosion", x24, 0
    SILENT_ "no griefing: stays"
    HIT "no griefing, the player's blast", "minecraft:player_explosion", #1, 1
    EXPECT "the player's blast", O_EDIE+1, O_BREAK, O_FRAME, O_ECHANGE
    GRIEF 1
    ; a blast takes both, whoever did it
    HANG T_GLOW, 3, 0, 0, 0
    PUT I_APPLE
    ldr w9, [x20, #E_PF]
    orr w9, w9, #PF_INVULN
    str w9, [x20, #E_PF]
    HIT "invulnerable: arrow", "minecraft:arrow", #1, 0
    SILENT_ "invulnerable: nothing"
    MODE 1
    HIT "invulnerable: blast", "minecraft:explosion", x24, 1
    EXPECT "blast: both fall", O_EDIE+2, O_BREAK+O_GLOW, O_TELL, O_GFRAME, O_ITEM, O_ECHANGE
    ; fixed: only a creative player's blast, and nothing falls
    MODE 0
    HANG T_FRAME, 3, 0, 0, 0
    PUT I_APPLE
    mov w9, #1
    str w9, [x20, #HG_FIXED]
    HIT "fixed: arrow", "minecraft:arrow", #1, 0
    HIT "fixed: blast", "minecraft:explosion", x24, 0
    HIT "fixed: the player's blast", "minecraft:player_explosion", #1, 0
    SILENT_ "fixed: stays"
    MODE 1
    HIT "fixed: a creative blast", "minecraft:player_explosion", #1, 1
    EXPECT "fixed: gone, nothing falls", O_EDIE+1, O_BREAK, O_ECHANGE+1
    MODE 0
    ; paintings
    HANG T_PAINT, 3, 0, 0, 0
    HIT "painting: blast", "minecraft:explosion", #0, 1
    EXPECT "painting: falls", O_EDIE, O_PBREAK, O_PAINT
    GRIEF 0
    HANG T_PAINT, 3, 0, 0, 0
    HIT "painting: no griefing", "minecraft:explosion", x24, 0
    GRIEF 1
    ldr w9, [x20, #E_PF]
    orr w9, w9, #PF_INVULN
    str w9, [x20, #E_PF]
    HIT "painting: invulnerable", "minecraft:generic", #0, 0
    SILENT_ "painting: stays"
    HIT "painting: what bypasses", "minecraft:generic_kill", #0, 1
    EXPECT "painting: what bypasses", O_EDIE, O_PBREAK, O_PAINT
    str xzr, [x24, #EN_AI]
    bl fresh
    LEAVE

; ================================================================ the wall goes
; ticks(x20, w0 n)
ticks:
    ENTER
    mov w21, w0
1:  cbz w21, 9f
    mov x0, x20
    CKCALL _hang_tick
    sub w21, w21, #1
    ldr w9, [x20, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.eq 1b
9:  LEAVE
.macro TICKS n
    mov w0, #\n
    bl ticks
.endm
ticking:
    ENTER
    bl fresh
    BLOCK B_STONE, 0, 0, -1
    HANG T_FRAME, 3, 0, 0, 0
    PUT I_APPLE
    fmov d0, #1.0
    str d0, [x20, #EN_VEL]
    TICKS 100
    SILENT_ "holds for 100 ticks"
    ldr x8, [x20, #EN_VEL]
    IS "a push does nothing", w8, 0
    BLOCK B_AIR, 0, 0, -1
    TICKS 99
    SILENT_ "nothing until the hundredth"
    TICKS 1
    EXPECT "off the wall", O_BREAK, O_TELL, O_FRAME, O_ITEM, O_ECHANGE
    GONE "off the wall: gone", 1
    HANG T_PAINT, 3, 0, 0, 0
    TICKS 100
    EXPECT "painting off the wall", O_PBREAK, O_PAINT
    HANG T_FRAME, 3, 0, 0, 0
    PUT I_APPLE
    MOV64 x9, 0xc061000000000000    ; -136
    str x9, [x20, #EN_POS+8]
    TICKS 1
    EXPECT "below the world", O_TELL
    GONE "below the world: gone", 1
    ; /tp and /kill
    HANG T_FRAME, 3, 0, 0, 0
    MOV64 x9, 0x400d000000000000    ; 3.625
    str x9, [x20, #EN_POS]
    MOV64 x9, 0xbfd0000000000000    ; -0.25
    str x9, [x20, #EN_POS+16]
    mov x0, x20
    CKCALL _hang_moved
    WORD "moved: x", HG_POS, 3
    WORD "moved: z", HG_POS+8, 0xffffffff
    ldr d0, [x20, #E_BOX]
    fmov d1, #3.125
    fcmp d0, d1
    cset w0, eq
    CHECK "moved: its box", #0
    mov x0, x20
    CKCALL _hang_killed
    SILENT_ "killed, no map"
    PUT I_MAP
    ADR x0, comp
    bl mapid
    add x0, x20, #EN_STACK
    ADR x1, comp
    bl _item_comp_set
    mov x0, x20
    CKCALL _hang_killed
    EXPECT "killed: the map forgets it", O_MAP
    bl fresh
    ; the lid of a shulker
    HANG T_FRAME, 3, 0, 0, 0
    mov w9, #1
    str w9, [x20, #HG_FIXED]
    HANG T_FRAME, 2, 0, 0, 0
    PUT I_APPLE
    HANG T_PAINT, 5, 0, 0, 0
    HANG T_PAINT, 5, 0, 5, 0
    ADR x0, Llvl
    ADR x1, lid
    CKCALL _hang_lid
    THERE "lid: the fixed one and the far one stay", 2
    ADR x9, ologn
    ldr w8, [x9]
    IS "lid: all told", w8, 3+6
    bl fresh
    LEAVE
.section __TEXT,__const
.p2align 3
lid:    .double 0, 0, 0, 1, 1, 1
.text

; ================================================================ saves
; saved(x0 EN*): its compound is in comp
saved:
    ENTER
    mov x20, x0
    WINIT wr2
    WBEGIN ""
    mov x0, x19
    CSTR x1, "e"
    mov x2, x20
    CKCALL _entsave_put
    WEND
    ADR x0, root
    ldp x1, x2, [x19]
    bl _nbtr_root
    ADR x0, comp
    ADR x1, root
    CSTR x2, "e"
    bl _nbtr_get
    LEAVE
; tagged(x0 key, w1 type, w2 value of a number) -> w0 1
tagged:
    ENTER
    mov w21, w2
    mov w22, w1
    mov x2, x0
    ADR x0, val
    ADR x1, comp
    bl _nbtr_get
    cmp w0, w22
    cset w20, eq
    cbz w0, 9f
    cmp w0, #6
    b.hi 9f
    ADR x0, val
    bl _nbtr_int
    cmp w0, w21
    csel w20, w20, wzr, eq
9:  mov w0, w20
    LEAVE
.macro TAGGED text, key, type, v=0
    CSTR x0, "\key"
    mov w1, #\type
    MOV32 w2, \v
    bl tagged
    CHECK "\text", #0
.endm
; ints(x0 want) -> w0: block_pos of comp
ints:
    ENTER
    mov x21, x0
    ADR x0, val
    ADR x1, comp
    CSTR x2, "block_pos"
    bl _nbtr_get
    cmp w0, #11
    b.ne 8f
    ADR x9, val
    ldr w10, [x9, #NV_COUNT]
    cmp w10, #3
    b.ne 8f
    ldr x9, [x9]
    mov w0, #1
    mov w11, #0
1:  ldr w10, [x9, w11, uxtw #2]
    rev w10, w10
    ldr w12, [x21, w11, uxtw #2]
    cmp w10, w12
    csel w0, w0, wzr, eq
    add w11, w11, #1
    cmp w11, #3
    b.lo 1b
    LEAVE
8:  mov w0, #0
    LEAVE
; str_(x0 key, x1 want) -> w0 1
str_:
    ENTER 64
    mov x21, x1
    mov x2, x0
    ADR x0, val
    ADR x1, comp
    bl _nbtr_get
    ADR x0, val
    mov x1, sp
    mov x2, #64
    bl _nbtr_str
    tbnz w0, #31, 8f
    mov x0, sp
    mov x1, x21
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    LEAVE
8:  mov w0, #0
    LEAVE
; born() -> x20: what wr holds, summoned
.macro BORN
    WEND
    ADR x0, root
    ldp x1, x2, [x19]
    bl _nbtr_root
    ADR x0, Llvl
    ADR x1, root
    CKCALL _entsave_summon
    mov x20, x0
.endm
.macro POS x, y, z
    mov x0, x19
    CSTR x1, "Pos"
    mov w2, #6
    mov w3, #3
    bl _nbtw_list
    .irp v, \x, \y, \z
    MOV64 x9, \v
    fmov d0, x9
    mov x0, x19
    mov x1, #0
    bl _nbtw_double
    .endr
.endm
.section __TEXT,__const
.p2align 2
at1:    .long 5, 70, -9
at2:    .long 8, 64, 8
at3:    .long 6, 70, -9
.text
saves:
    ENTER 48
    bl fresh
    ; one of ours, written and read
    HANG T_GLOW, 5, 5, 70, -9
    PUT I_APPLE
    mov w9, #6
    str w9, [x20, #HG_TURN]
    fmov s0, #0.5
    str s0, [x20, #HG_CHANCE]
    mov x0, x20
    bl saved
    CSTR x0, "id"
    CSTR x1, "minecraft:glow_item_frame"
    bl str_
    CHECK "saved: id", #0
    ADR x0, at1
    bl ints
    CHECK "saved: block_pos", #0
    TAGGED "saved: Facing", "Facing", 1, 5
    TAGGED "saved: ItemRotation", "ItemRotation", 1, 6
    TAGGED "saved: ItemDropChance", "ItemDropChance", 5, 0
    TAGGED "saved: Invisible", "Invisible", 1, 0
    TAGGED "saved: Fixed", "Fixed", 1, 0
    TAGGED "saved: Item", "Item", 10
    add x9, x20, #E_BOX
    ldp q0, q1, [x9]
    ldr q2, [x9, #32]
    stp q0, q1, [sp]
    str q2, [sp, #32]
    mov x0, x20                     ; its UUID is free again
    bl _ent_forget
    ADR x0, Llvl
    ADR x1, comp
    CKCALL _entsave_summon
    mov x20, x0
    WORD "again: face", HG_FACE, 5
    WORD "again: turn", HG_TURN, 6
    WORD "again: chance", HG_CHANCE, 0x3f000000
    WORD "again: x", HG_POS, 5
    WORD "again: y", HG_POS+4, 70
    WORD "again: z", HG_POS+8, 0xfffffff7
    WORD "again: item", EN_STACK+SK_COUNT, 1
    add x0, x20, #E_BOX
    mov x1, sp
    mov x2, #48
    bl _memcmp
    IS "again: box", w0, 0
    EXPECT "again: heard", O_ADD+O_GLOW
    ; emptied: the old Item does not come back
    STRIKE "again: out", 1
    mov x0, x20
    bl saved
    TAGGED "emptied: no Item", "Item", 0
    bl fresh
    ; the End ship's: end_city/ship.nbt has Facing 3 and an elytra; block_pos far from Pos is ignored
    WINIT wr
    WBEGIN ""
    WSTR "id", "minecraft:item_frame"
    POS 0x4021000000000000, 0x4050200000000000, 0x4020080000000000      ; 8.5 64.5 8.015625
    mov x0, x19
    CSTR x1, "block_pos"
    ADR x2, far
    mov w3, #3
    bl _nbtw_ints
    WNUM byte, "Facing", 3
    WNUM byte, "Invulnerable", 0
    WBEGIN "Item"
    WSTR "id", "minecraft:elytra"
    WNUM int, "count", 1
    WEND
    BORN
    WORD "ship: x", HG_POS, 8
    WORD "ship: y", HG_POS+4, 64
    WORD "ship: z", HG_POS+8, 8
    WORD "ship: face", HG_FACE, 3
    WORD "ship: chance", HG_CHANCE, 0x3f800000
    CSTR x0, "minecraft:elytra"
    bl _item_find
    ldr w8, [x20, #EN_STACK+SK_ITEM]
    cmp w0, w8
    cset w0, eq
    CHECK "ship: elytra", #0
    ; bytes that no game writes
    bl fresh
    WINIT wr
    WBEGIN ""
    WSTR "id", "minecraft:item_frame"
    POS 0x4021000000000000, 0x4050200000000000, 0x4020080000000000
    WNUM byte, "Facing", 0xf9        ; -7 % 6 = -1, abs 1
    WNUM byte, "ItemRotation", 0xf5  ; -11 % 8 = -3
    BORN
    WORD "odd: face", HG_FACE, 1
    WORD "odd: turn", HG_TURN, 0xfffffffd
    ; nothing at all: down
    WINIT wr
    WBEGIN ""
    WSTR "id", "minecraft:item_frame"
    POS 0x4021000000000000, 0x4050200000000000, 0x4020080000000000
    BORN
    WORD "bare: face", HG_FACE, 0
    ; paintings
    bl fresh
    WINIT wr
    WBEGIN ""
    WSTR "id", "minecraft:painting"
    POS 0x401c000000000000, 0x4051c00000000000, 0xc021f00000000000      ; 7 71 -8.96875
    mov x0, x19
    CSTR x1, "block_pos"
    ADR x2, at3
    mov w3, #3
    bl _nbtw_ints
    WNUM byte, "facing", 0
    WSTR "variant", "minecraft:match"
    BORN
    WORD "match: x", HG_POS, 6
    WORD "match: face", HG_FACE, 3
    WORD "match: width", HG_SIZE, 2
    WORD "match: height", HG_SIZE+4, 2
    mov x0, x20
    bl saved
    TAGGED "match: facing", "facing", 1, 0
    ADR x0, at3
    bl ints
    CHECK "match: block_pos", #0
    CSTR x0, "variant"
    CSTR x1, "minecraft:match"
    bl str_
    CHECK "match: variant", #0
    bl fresh
    WINIT wr
    WBEGIN ""
    WSTR "id", "minecraft:painting"
    POS 0x4021000000000000, 0x4050200000000000, 0x4021000000000000
    WNUM byte, "facing", 3
    WSTR "variant", "minecraft:no_such_thing"
    BORN
    WORD "unknown: face", HG_FACE, 5
    CSTR x0, "minecraft:painting_variant"
    mov w1, #0
    bl _reg_name
    mov x1, x0
    ldr x0, [x20, #HG_VARIANT]
    bl _strcmp
    IS "unknown: the registry's first", w0, 0
    ; pick block, with a name
    bl fresh
    BLOCK B_STONE, 0, 0, 0
    bl dressed
    USEON "named", 3, 0, 0, 0, 1
    THERE "named: there", 1
    ADR x0, hand
    bl _item_clear
    mov x0, x20
    ADR x1, hand
    CKCALL _hang_pick
    IS "pick", w0, 1
    ADR x9, hand
    ldr w8, [x9]
    ADR x9, its
    ldr w9, [x9, #4*I_APPLE]
    cmp w8, w9
    cset w0, eq
    CHECK "pick: the apple", #0
    add x0, x20, #EN_STACK
    bl _item_clear
    ADR x0, hand
    bl _item_clear
    mov x0, x20
    ADR x1, hand
    CKCALL _hang_pick
    ADR x0, hand
    CSTR x1, "minecraft:custom_name"
    ADR x2, val
    bl _item_comp_get
    IS "pick: the frame with its name", w0, 8
    ADR x0, hand
    bl _item_clear
    bl fresh
    LEAVE
.section __TEXT,__const
.p2align 2
far:    .long 5000, 64, 8
.text

; ================================================================
; ids(x0 names, x1 out, w2 how many, x3 what finds one)
ids:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov x22, x3
1:  mov x0, x19
    blr x22
    str w0, [x20], #4
    mov x0, x19
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1
    subs w21, w21, #1
    b.ne 1b
    LEAVE
.macro IDS names, out, n, f
    ADR x0, \names
    ADR x1, \out
    mov w2, #\n
    ADR x3, \f
    bl ids
.endm

FN _main
    ENTER
    GOT x9, ___stdoutp
    ldr x0, [x9]
    mov x1, #0
    bl _setbuf
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbnz w0, 8f
    CSTR x0, "build/t_hanging/ref.bin"
    ADR x1, refn
    bl _rt_read_file
    cbz x0, 8f
    ADR x9, ref
    str x0, [x9]
    IDS sn, sndid, 12, _snd_find
    IDS in, its, 5, _item_find
    IDS en, ets, 4, _ent_find
    IDS bn, bst, 5, _st_find
    bl _ent_init
    bl _entsave_init
    bl _name_init
    CKCALL _hang_init
    IS "init", w0, 0
    bl boxes
    bl walls
    bl presets
    bl holds
    bl placing
    bl clicks
    bl signals
    bl strikes
    bl hurts
    bl framed
    bl ticking
    bl saves
    CSTR x0, "hanging"
    bl _t_done
    LEAVE
8:  CSTR x0, "SKIP hanging: needs build/pack/26.4.1.pack and build/t_hanging/ref.bin (test/hanging_ref.py)\n"
    bl _printf
    mov w0, #0
    LEAVE
