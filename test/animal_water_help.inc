; What the tests of the water animals share: t_animal_water.s, t_animal_water_axolotl.s
.set DHALF, 0x3fe0000000000000
.set D1, 0x3ff0000000000000
.set F1, 0x3f800000

.macro EQ w, v, name, idx=0
    MOV32 w9, \v
    cmp \w, w9
    cset w0, eq
    CHECK "\name", #\idx
.endm
.macro IS e, off, v, name, idx=0
    MOV32 w9, \off
    ldr w0, [\e, x9]
    EQ w0, \v, "\name", \idx
.endm
.macro PUT e, off, v
    MOV32 w9, \off
    MOV32 w10, \v
    str w10, [\e, x9]
.endm
.macro BITS e, set
    ldr w9, [\e, #EN_FLAGS]
    MOV32 w10, \set
    orr w9, w9, w10
    str w9, [\e, #EN_FLAGS]
.endm
.macro NOAI e, on                   ; one bit: the word also says whether the grid holds it
    ldr w9, [\e, #E_PF]
    orr w9, w9, #PF_NOAI
    eor w10, w9, #PF_NOAI
    mov w11, #\on
    cmp w11, #0
    csel w9, w9, w10, ne
    str w9, [\e, #E_PF]
.endm
.macro NOBITS e, clr
    ldr w9, [\e, #EN_FLAGS]
    MOV32 w10, \clr
    bic w9, w9, w10
    str w9, [\e, #EN_FLAGS]
.endm
.macro AT x, y, z
    MOV64 x9, \x
    fmov d0, x9
    MOV64 x9, \y
    fmov d1, x9
    MOV64 x9, \z
    fmov d2, x9
.endm
.macro SPAWN x, name, px=DHALF, py=D1, pz=DHALF ; a new one, set up
    AT \px, \py, \pz
    CSTR x0, "minecraft:\name"
    bl spawn
    mov \x, x0
.endm
.macro ALL n                        ; ticks; takes w28
    mov w28, #\n
9:  bl tickall
    subs w28, w28, #1
    b.ne 9b
.endm
.macro HELD name, n=1
    CSTR x0, "minecraft:\name"
    bl _item_find
    mov w1, w0
    ADR x0, held
    mov w2, #\n
    bl _item_set
.endm
.macro TEXTIS key, want, name       ; a component of _passive_give
    CSTR x0, "\key"
    CSTR x1, "\want"
    bl textis
    CHECK "\name", #0
.endm

.zerofill __DATA,__bss,held,SK_SIZE,4
.zerofill __DATA,__bss,nw,32,4
.zerofill __DATA,__bss,nv,48,4
.zerofill __DATA,__bss,rec,8,3
.zerofill __DATA,__bss,recn,8,3
.zerofill __DATA,__bss,pack4,32,4
.zerofill __DATA,__bss,glows,32,3       ; particles by kind
.zerofill __DATA,__bss,phurt,16,3       ; how often the player was hurt, f32 by how much, poison ticks
.macro ISBUCKET name
    CSTR x0, "minecraft:\name"
    bl _item_find
    ADR x9, _passive_give
    ldp w10, w11, [x9]
    cmp w10, w0
    ccmp w11, #1, #0, eq
    cset w0, eq
    CHECK "it is a \name", #0
.endm
; what player.s asks of the running game
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
; and the land animals, whose goat lends the frog its leap, of the modules that these tests leave out
.globl _adv_block, _entsave_register, _vit_effect_add, _br_water, _hostile_atan2, _fj_cos, _fj_sin, _ge_post, _sv_seqs
.irp f, _adv_block, _entsave_register, _vit_effect_add, _br_water, _hostile_atan2, _fj_cos, _fj_sin, _ge_post, _sv_seqs
.weak_definition \f
.endr
_hostile_atan2:
    b _atan2
_fj_cos:
    b _cos
_fj_sin:
    b _sin
.globl _world_get_block, _world_get_chunk, _lvl_main
.weak_definition _world_get_block
.weak_definition _world_get_chunk
.weak_definition _lvl_main
_adv_block:
_entsave_register:
_vit_effect_add:
.ifndef OWN_KNOCKBACK               ; a test that wants to see it
.globl _vit_knockback
.weak_definition _vit_knockback
_vit_knockback:
.endif
_br_water:
_ge_post:
_sv_seqs:
_world_get_block:
_world_get_chunk:
_lvl_main:
    mov x0, #0
    ret
.section __DATA,__data
.p2align 3
.globl _hostile_vt, _sv_vit, _ge_mob_fn
.weak_definition _ge_mob_fn
.weak_definition _hostile_vt
.weak_definition _sv_vit
_hostile_vt: .quad 0
_ge_mob_fn: .quad 0                 ; sculk.s
_sv_vit: .space 64
.text
.p2align 2
setup:                              ; everything after _pack_open
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _stub_clear
    ADR x10, _ent_g
    mov x9, #1
    str x9, [x10, #G_SEED]
    CKCALL _ent_init
    CKCALL _itement_init
    CKCALL _loot_init
    CKCALL _ai_init
    CKCALL _passive_init
    CKCALL _awater_init
    ADR x9, _awater_pt_fn
    ADR x10, onpart
    str x10, [x9]
    ADR x9, _awater_hurt_player_fn
    ADR x10, onhurt
    str x10, [x9]
    ADR x9, _awater_poison_fn
    ADR x10, onpoison
    str x10, [x9]
    ldp x29, x30, [sp], #16
    ret
onpart:
    ADR x9, glows
    ldr w10, [x9, w0, uxtw #2]
    add w10, w10, #1
    str w10, [x9, w0, uxtw #2]
    ret
onhurt:                             ; (1, type, s0 amount, EN*)
    ADR x9, phurt
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    str s0, [x9, #4]
    mov w0, #1
    ret
onpoison:
    ADR x9, phurt
    str w0, [x9, #8]
    ret
spawn:                              ; x0 type name, d0-d2 -> EN*
    ENTER 32
    stp d0, d1, [sp]
    str d2, [sp, #16]
    bl _ent_find
    mov w19, w0
    mov w1, w0
    ADR x0, _stub_level
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    bl _ent_spawn
    mov x20, x0
    mov w0, w19
    bl _animal_ops_of
    cbz x0, 1f
    ldr x9, [x0, #AO_NEW]
    cbz x9, 1f
    mov x0, x20
    blr x9
    mov x0, x20
    LEAVE
1:  mov w0, w19
    bl _passive_owns
    cbz w0, 2f
    mov x0, x20
    bl _passive_new
2:  mov x0, x20
    LEAVE
tickall:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, _stub_level
    ldr x9, [x0, #LVL_TIME]
    add x9, x9, #1
    str x9, [x0, #LVL_TIME]
    CKCALL _ent_tick_all
    ldp x29, x30, [sp], #16
    ret
; tank(w0 1 = with water): stone at y 0 and as walls, water from y 1 to 6 between -8 and 8
tank:
    ENTER
    mov w24, w0
    ADR x0, _stub_level
    bl _ent_clear
    bl _stub_clear
    CSTR x0, "minecraft:stone"
    bl _st_find
    mov w19, w0
    CSTR x0, "minecraft:water"
    bl _st_find
    mov w20, w0
    mov w21, #-9
1:  mov w22, #-9
2:  mov w23, #0
3:  mov w4, w19
    cbz w23, 5f
    cmp w21, #-9
    b.eq 5f
    cmp w21, #9
    b.eq 5f
    cmp w22, #-9
    b.eq 5f
    cmp w22, #9
    b.eq 5f
    mov w4, w20
    cbz w24, 6f
5:  ADR x0, _stub_level
    mov w1, w21
    mov w2, w23
    mov w3, w22
    mov w5, #0
    bl _lvl_set
6:  add w23, w23, #1
    cmp w23, #7
    b.lt 3b
    add w22, w22, #1
    cmp w22, #10
    b.lt 2b
    add w21, w21, #1
    cmp w21, #10
    b.lt 1b
    ADR x9, _ai_player
    str wzr, [x9, #PV_FLAGS]
    str xzr, [x9, #PV_LEVEL]
    LEAVE
playerat:                           ; d0-d2 feet, w0 more TIF_*
    ADR x9, _ai_player
    ADR x10, _stub_level
    str x10, [x9, #PV_LEVEL]
    mov w11, #(TIF_ALIVE | TIF_PRESENT)
    orr w10, w0, w11
    str w10, [x9, #PV_FLAGS]
    fmov s3, #20.0
    str s3, [x9, #PV_HEALTH]
    stp d0, d1, [x9, #PV_POS]
    str d2, [x9, #PV_POS+16]
    fmov d3, #1.625
    fadd d3, d1, d3
    str d3, [x9, #PV_EYEY]
    MOV64 x10, 0x3fd3333333333333
    fmov d3, x10
    MOV64 x10, 0x3ffccccccccccccd
    fmov d5, x10
    fsub d4, d0, d3
    fsub d6, d2, d3
    stp d4, d1, [x9, #PV_BOX]
    str d6, [x9, #PV_BOX+16]
    fadd d4, d0, d3
    fadd d5, d1, d5
    fadd d6, d2, d3
    str d4, [x9, #PV_BOX+24]
    str d5, [x9, #PV_BOX+32]
    str d6, [x9, #PV_BOX+40]
    ret
; heard(x0 sound name) -> w0 how often since the last _stub_clear or quiet, among the last 64
heard:
    ENTER
    bl _snd_find
    ADR x9, _stub_sounds
    ldr w10, [x9]
    mov w11, #64
    cmp w10, w11
    csel w10, w10, w11, lo
    mov w12, #0
    add x9, x9, #16
1:  cbz w10, 2f
    ldr w11, [x9], #16
    cmp w11, w0
    cinc w12, w12, eq
    sub w10, w10, #1
    b 1b
2:  mov w0, w12
    LEAVE
quiet:
    ADR x9, _stub_sounds
    str xzr, [x9]
    ret
lastpitch:                          ; -> s0 pitch, s1 volume of the last sound
    ADR x9, _stub_sounds
    ldr w10, [x9]
    sub w10, w10, #1
    and w10, w10, #63
    add x9, x9, w10, uxtw #4
    ldp s1, s0, [x9, #20]
    ret
; pitch(x0 LR*) -> s0: (float - float) * 0.2 + 1, from a copy of that random; x0 = the copy, after it
pitch:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldp x9, x10, [x0]
    ldp x11, x12, [x0, #16]
    ADR x0, lrcopy
    stp x9, x10, [x0]
    stp x11, x12, [x0, #16]
    bl _lr_float
    str s0, [sp, #16]
    ADR x0, lrcopy
    bl _lr_float
    ldr s1, [sp, #16]
    fsub s0, s1, s0
    MOV32 w9, 0x3e4ccccd
    fmov s1, w9
    fmul s0, s0, s1
    fmov s1, #1.0
    fadd s0, s0, s1
    ADR x0, lrcopy
    ldp x29, x30, [sp], #32
    ret
.zerofill __DATA,__bss,lrcopy,48,4

textis:                             ; (x0 key, x1 want) -> w0
    ENTER 112
    mov x19, x1
    mov x1, x0
    ADR x0, _passive_give
    mov x2, sp
    bl _item_comp_get
    cbz w0, 1f
    mov x0, sp
    mov x1, x19
    bl _nbtr_is
1:  LEAVE
; click(x19 EN*) -> w0 through the table, as the game does
click:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w0, [x19, #EN_TYPE]
    bl _animal_ops_of
    ldr x9, [x0, #AO_INTERACT]
    mov x0, x19
    ADR x1, held
    ADR x2, _stub_level
    blr x9
    ldp x29, x30, [sp], #16
    ret
; pour(x0 type name) -> x0: another one, out of the bucket in _passive_give
pour:
    ENTER
    mov x19, x0
    AT DHALF, 0x4008000000000000, DHALF
    bl spawn
    mov x19, x0
    ldr w0, [x19, #EN_TYPE]
    bl _animal_ops_of
    ldr x9, [x0, #AO_BUCKET]
    mov x0, x19
    ADR x1, _passive_give
    blr x9
    mov x0, x19
    LEAVE
copy:                               ; x0 EN* -> x0: another one with what was saved
    ENTER
    mov x19, x0
    ADR x0, nw
    bl _nbtw_init
    ADR x0, nw
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x19
    ADR x1, nw
    CKCALL _awater_nbt_write
    ADR x0, nw
    bl _nbtw_end
    ADR x9, nw
    ldp x1, x2, [x9]
    ADR x0, nv
    bl _nbtr_root
    ADR x0, _stub_level
    ldr w1, [x19, #EN_TYPE]
    AT DHALF, D1, DHALF
    bl _ent_spawn
    mov x20, x0
    ADR x1, nv
    CKCALL _awater_nbt_read
    mov x0, x20
    LEAVE
savedint:                           ; x0 key -> w0 from nv
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    mov x2, x0
    add x0, sp, #16
    ADR x1, nv
    bl _nbtr_get
    add x0, sp, #16
    bl _nbtr_int
    ldp x29, x30, [sp], #64
    ret
