; The conditions of src/advance.s on the random events of test/advance_cases.py, which has a second implementation of them.
;   python3 -I test/advance_cases.py gen 1 4000 && TN=advance_eval tools/t.sh item blocks json nbt netbuf pack && \
;   python3 -I test/advance_cases.py cmp
; PACK=path takes another pack than build/pack/26.4.1.pack.
.include "../advance.s"
.include "test.inc"

.set C_SIZE, 3600                               ; the layout of a case: pack() there
.set C_ENT, 720
.set E_SIZE_, 240
.set NENT, 12
.zerofill __DATA,__bss,case,8,3
.zerofill __DATA,__bss,file,8,3
.zerofill __DATA,__bss,ents,EN_SIZE*NENT,4
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,lvl,LVL_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,vt,VT_SIZE+1024,4
.zerofill __DATA,__bss,one,SK_SIZE,3
.zerofill __DATA,__bss,grid,SK_SIZE*9,3
.zerofill __DATA,__bss,list,8*12,3
.zerofill __DATA,__bss,_sv_menu,512,4
.zerofill __DATA,__bss,_sv_open,4,2
.zerofill __DATA,__bss,_sv_rules,256,2
.zerofill __DATA,__bss,_ui,1024,4
.globl _sv_menu, _sv_open, _sv_rules, _ui
.data
.p2align 3
.globl _spawn_biome_fn
_spawn_biome_fn: .quad abiome
.text
.p2align 2

; ---- the neighbours, as the case has them
abiome:
    LDV x9, case
    ldr w0, [x9, #8]
    ret
astructure:                                     ; (LVL*, pos, set)
    LDV x9, case
    ldr w9, [x9, #596]
    ldr w10, [x2], #4
1:  cbz w10, 2f
    sub w10, w10, #1
    ldr w11, [x2], #4
    cmp w11, w9
    b.ne 1b
    mov w0, #1
    ret
2:  mov w0, #0
    ret
FN _world_get_block
    LDV x9, case
    ldr w10, [x9, #12]
    add x9, x9, #16
1:  cbz w10, 2f
    sub w10, w10, #1
    ldp w11, w12, [x9]
    ldp w13, w14, [x9, #8]
    add x9, x9, #16
    cmp w11, w0
    ccmp w12, w1, #0, eq
    ccmp w13, w2, #0, eq
    b.ne 1b
    mov w0, w14
    ret
2:  mov w0, #0
    ret
FN _combat_pick
    LDV x9, case
    ldr w0, [x9, #376]
    ADR x9, ents+5*EN_SIZE
    str x9, [x3]
    ret
FN _ai_clear
    mov w0, #1
    ret
FN _jm_look
    ret
FN _ent_eye_y
    LDV x9, av_pl
    ldr d0, [x9, #PL_POS+8]
    ret
FN _ent_by_id                                   ; ids are 1 and up
    sub w9, w0, #1
    mov w10, #EN_SIZE
    ADR x0, ents
    umaddl x0, w9, w10, x0
    ret
FN _veh_of
    LDV x9, case
    MOV32 w10, PLAYER_ID
    cmp w0, w10
    b.eq 1f
    sub w0, w0, #1
    mov w10, #E_SIZE_
    umaddl x9, w0, w10, x9
    ldr w0, [x9, #C_ENT+12]
    add w0, w0, #1
    ret
1:  ldr w0, [x9, #300]
    add w0, w0, #1
    ret
FN _veh_riders
    LDV x9, case
    ldr w10, [x0, #EN_ID]
    sub w10, w10, #1
    mov w0, #0
    mov w11, #0
1:  ldr w12, [x9, #C_ENT]
    ldr w13, [x9, #C_ENT+12]
    cbz w12, 2f
    cmp w13, w10
    b.ne 2f
    cmp w0, w2
    b.hs 2f
    mov w14, #EN_SIZE
    ADR x15, ents
    umaddl x15, w11, w14, x15
    str x15, [x1, w0, uxtw #3]
    add w0, w0, #1
2:  add x9, x9, #E_SIZE_
    add w11, w11, #1
    cmp w11, #NENT
    b.lo 1b
    ret
FN _ent_on_pos
    ldp d1, d2, [x0, #EN_POS]
    ldr d3, [x0, #EN_POS+16]
    fcvt d0, s0
    fsub d2, d2, d0
    fcvtms w9, d1
    fcvtms w10, d2
    fcvtms w11, d3
    stp w9, w10, [x1]
    str w11, [x1, #8]
    ret
FN _entsave_put                                 ; variant and equipment.body
    ENTER
    mov x19, x0
    mov x20, x2
    bl _nbtw_begin
    ldr x2, [x20, #EN_DATA0]
    ldrb w9, [x2]
    cbz w9, 1f
    mov x0, x19
    CSTR x1, "variant"
    bl _nbtw_string
1:  ldr w9, [x20, #EN_EXTRA+SK_COUNT]
    cbz w9, 2f
    mov x0, x19
    CSTR x1, "equipment"
    bl _nbtw_begin
    mov x0, x19
    CSTR x1, "body"
    add x2, x20, #EN_EXTRA
    bl _item_nbt_write
    mov x0, x19
    bl _nbtw_end
2:  mov x0, x19
    bl _nbtw_end
    LEAVE
.irp f, _book_learn, _gui_fmt, _gui_tr, _recipe_smith, _recipe_stonecut, _rule_find, _save_owner_ids, _save_path, _ui_chat, _vit_xp_add, _vit_fall
FN \f
    movi d0, #0
    mov w0, #0
    ret
.endr

; stack(SK*, const u32[5]): one stack of the case
stack:
    ENTER NV_SIZE
    mov x19, x0
    mov x20, x1
    bl _item_clear
    ldp w9, w10, [x20]
    stp w9, w10, [x19, #SK_ITEM]
    ldr w9, [x20, #8]
    str w9, [x19, #SK_DAMAGE]
    ldp w9, w10, [x20, #12]
    cbz w9, 1f
    LDV x11, file
    add x10, x11, x10
    add x9, x10, x9
    stp x10, x9, [sp, #NV_PTR]
    mov w9, #TAG_COMPOUND
    str w9, [sp, #NV_TYPE]
    mov x0, x19
    mov x1, sp
    bl _item_comp_set
1:  LEAVE

FN _main
    ENTER 32
    CSTR x0, "PACK"
    bl _getenv
    CSTR x9, "build/pack/26.4.1.pack"
    cmp x0, #0
    csel x0, x9, x0, eq
    bl _blocks_init
    cmp w0, #0
    cset x0, eq
    CHECK "the pack", x0
    CKCALL _adv_init
    CKCALL _adv_count
    cmp w0, #0
    cset x0, ne
    CHECK "it has the row mcasm/advancements", x0
    CSTR x0, "build/t_advance/cases.bin"
    mov x1, sp
    bl _rt_read_file
    cbz x0, 99f
    STV x0, file
    ldr w20, [x0]
    add x9, x0, #16
    STV x9, case
    ldr x0, [sp]                                ; room for the answers: fewer than the cases take
    bl _rt_alloc
    mov x21, x0
    mov x22, x0
    ADR x9, astructure
    STV x9, _adv_structure_fn
    ADR x9, pl
    STV x9, av_pl
    ADR x9, lvl
    STV x9, av_lvl
    ADR x9, iv
    STV x9, av_iv
    ADR x9, vt
    STV x9, av_vt
    mov w9, #1
    STV w9, av_on
1:  cbz w20, 9f
    sub w20, w20, #1
    bl prepare
    bl ask
    ; what is obtained now
    LDV x23, av_when
    mov w24, #0
    add x25, x22, #4
2:  LDV x9, av_row
    ldr w9, [x9, #AH_NCRIT]
    cmp w24, w9
    b.hs 3f
    ldr w9, [x23, w24, uxtw #2]
    str wzr, [x23, w24, uxtw #2]
    cbz w9, 21f
    str w24, [x25], #4
21: add w24, w24, #1
    b 2b
3:  sub x9, x25, x22
    lsr x9, x9, #2
    sub w9, w9, #1
    str w9, [x22]
    mov x22, x25
    LDV x0, av_done
    LDV x9, av_row
    ldr w1, [x9, #AH_NADV]
    bl _bzero
    LDV x9, case
    add x9, x9, #C_SIZE
    STV x9, case
    b 1b
9:  CSTR x0, "build/t_advance/answers.bin"
    mov x1, x21
    sub x2, x22, x21
    bl _rt_write_file
    cmp w0, #0
    cset x0, eq
    CHECK "answers", x0
99: CSTR x0, "advance_eval"
    bl _t_done
    LEAVE

; ask(): the event of the case
ask:
    ENTER AX_SIZE
    mov x28, sp
    bl ax
    LDV x19, case
    ADR x20, ents
    ; who takes part
    mov w21, #1
1:  mov w9, #E_SIZE_
    umaddl x9, w21, w9, x19
    ldr w10, [x9, #C_ENT]
    mov w11, #EN_SIZE
    umaddl x11, w21, w11, x20
    cmp w10, #1
    csel x11, x11, xzr, eq
    csinc x11, x11, xzr, ls                     ; 2 = the player
    str x11, [x28, w21, uxtw #3]
    add w21, w21, #1
    cmp w21, #5
    b.lo 1b
    ldr w9, [x19, #392]
    ADR x10, one
    cmp w9, #0
    csel x10, x10, xzr, ne
    str x10, [x28, #AX_ITEM]
    ldr d0, [x19, #312]
    str d0, [x28, #AX_NUM]
    ldp d0, d1, [x19, #320]
    ldr d2, [x19, #336]
    stp d0, d1, [x28, #AX_START]
    str d2, [x28, #AX_START+16]
    add x11, x19, #344
    ldp w9, w10, [x11, #0]
    str w9, [x28, #AX_STATE]
    str w10, [x28, #AX_DMG]
    ldp w9, w10, [x11, #8]
    str w9, [x28, #AX_BLOCKED]
    str w10, [x28, #AX_RECIPE]
    ldp w9, w10, [x11, #16]
    str w9, [x28, #AX_LOOT]
    str w10, [x28, #AX_DIM]
    ldp w9, w10, [x11, #24]
    str w9, [x28, #AX_NLIST]
    str w10, [x28, #AX_NITEMS]
    ADR x9, list
    str x9, [x28, #AX_LIST]
    ADR x9, grid
    str x9, [x28, #AX_ITEMS]
    ldr w0, [x19]
    cmp w0, #TR_PLACED_BLOCK
    b.lo 2f
    cmp w0, #TR_ALLAY_DROP_ITEM_ON_BLOCK
    b.hi 2f
    ldr w1, [x19, #380]
    ldr w2, [x19, #384]
    ldr w3, [x19, #388]
    ldr x4, [x28, #AX_ITEM]
    CKCALL _adv_block
    LEAVE
2:  bl fire                     ; takes the event in x28, so not through CKCALL
    LEAVE

; prepare(): the case in the structures of the game
prepare:
    ENTER
    LDV x19, case
    ldr w9, [x19, #4]
    ADR x10, lvl
    str w9, [x10, #LVL_DIM]
    ADR x20, pl
    ldp q0, q1, [x19, #272]
    str q0, [x20, #PL_POS]
    str d1, [x20, #PL_POS+16]
    ldr w9, [x19, #296]
    str w9, [x20, #PL_FLAGS]
    ; effects
    ADR x21, vt
    ldr x9, [x19, #304]
    mov w10, #0
    add x11, x21, #VT_EFF
1:  cbz x9, 2f
    rbit x12, x9
    clz x12, x12
    sub x13, x9, #1
    and x9, x9, x13
    str w12, [x11], #EI_SIZE
    add w10, w10, #1
    cmp w10, #48
    b.lo 1b
2:  str w10, [x21, #VT_NEFF]
    ADR x0, one
    add x1, x19, #396
    bl stack
    mov w22, #0
3:  ADR x0, grid
    add x0, x0, x22, lsl #5
    mov w9, #20
    umaddl x1, w22, w9, x19
    add x1, x1, #416
    bl stack
    add w22, w22, #1
    cmp w22, #9
    b.lo 3b
    ; what the player wears, in the order of SLOT
    ADR x23, iv
    str wzr, [x23, #IV_SELECTED]
    mov w22, #0
4:  mov w9, #0
    cbz w22, 41f
    mov w9, #40
    cmp w22, #1
    b.eq 41f
    add w9, w22, #34
41: add x0, x23, x9, lsl #5
    mov w9, #20
    umaddl x1, w22, w9, x19
    add x1, x1, #600
    bl stack
    add w22, w22, #1
    cmp w22, #6
    b.lo 4b
    ; the others
    mov w22, #0
5:  mov w9, #EN_SIZE
    ADR x23, ents
    umaddl x23, w22, w9, x23
    mov w9, #E_SIZE_
    umaddl x24, w22, w9, x19
    add x24, x24, #C_ENT
    add w9, w22, #1
    ldp w10, w11, [x24, #4]
    stp w9, w10, [x23, #EN_ID]
    str w11, [x23, #EN_FLAGS]
    ldp q0, q1, [x24, #16]
    str q0, [x23, #EN_POS]
    str d1, [x23, #EN_POS+16]
    add x9, x24, #184
    str x9, [x23, #EN_DATA0]
    mov w25, #0
6:  add x0, x23, #EN_EQUIP
    add x0, x0, x25, lsl #5
    add x9, x23, #EN_EXTRA
    cmp w25, #6
    csel x0, x9, x0, eq
    mov w9, #20
    umaddl x1, w25, w9, x24
    add x1, x1, #40
    bl stack
    add w25, w25, #1
    cmp w25, #7
    b.lo 6b
    cmp w22, #6
    b.lo 7f
    ADR x9, list
    sub w10, w22, #6
    str x23, [x9, w10, uxtw #3]
7:  add w22, w22, #1
    cmp w22, #NENT
    b.lo 5b
    LEAVE
