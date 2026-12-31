; What glide.s and feat_misc.s call, for test/t_player_glide.s. feat_misc.s is there only for its exact cosine: its calls
; are never made. Those of glide.s answer from the variables below. test/t_soul.s has its own of the weak ones.
.data
.p2align 3
.globl _stub_effid, _stub_speed, _stub_depth
.globl _sv_vit, _sv_inv, _proj_pull_fn, _stub_maxdmg, _stub_levit, _stub_hurt, _stub_sound, _rm_active
_stub_maxdmg: .long 432         ; an elytra's
_stub_levit: .long -1           ; what _vit_effect answers
_stub_effid: .long -1           ; for this effect only, -1 for each
_stub_depth: .long 0            ; what _item_ench_level answers
.p2align 3
_stub_speed: .double 1.0        ; what _vit_attr answers
_stub_hurt: .long 0             ; f32 of the last _vit_hurt
_stub_sound: .long 0            ; id of the last _lvl_sound
_rm_active: .long 0
.zerofill __DATA,__common,_sv_vit,4096,4
.zerofill __DATA,__common,_sv_inv,8192,4
.zerofill __DATA,__common,_proj_pull_fn,8,3
.text
.p2align 2
.globl _item_ench_level, _vit_attr, _item_maxdmg, _vit_effect, _vit_hurt, _lvl_sound
.weak_definition _item_ench_level
.weak_definition _lvl_sound
_item_maxdmg:
    adrp x9, _stub_maxdmg@PAGE
    ldr w0, [x9, _stub_maxdmg@PAGEOFF]
    ret
_item_ench_level:
    adrp x9, _stub_depth@PAGE
    ldr w0, [x9, _stub_depth@PAGEOFF]
    ret
_vit_attr:
    adrp x9, _stub_speed@PAGE
    ldr d0, [x9, _stub_speed@PAGEOFF]
    ret
_vit_effect:
    adrp x9, _stub_effid@PAGE
    ldr w9, [x9, _stub_effid@PAGEOFF]
    cmp w9, w1
    ccmn w9, #1, #4, ne
    mov w0, #-1
    b.ne 1f
    adrp x9, _stub_levit@PAGE
    ldr w0, [x9, _stub_levit@PAGEOFF]
1:  ret
_vit_hurt:
    adrp x9, _stub_hurt@PAGE
    str s0, [x9, _stub_hurt@PAGEOFF]
    mov w0, #1
    ret
_lvl_sound:
    adrp x9, _stub_sound@PAGE
    str w1, [x9, _stub_sound@PAGEOFF]
    ret
.macro NEVER name
    .globl \name
    .weak_definition \name
\name:
.endm
.irp n, _vit_random, _combat_durability, _stat_broke, _pt_add, _pt_land, _pt_type, _lr_bound, _lr_float, _lr_double, _wr_float, _wr_double, _wr_bound, _wr_long
    NEVER \n
.endr
    brk #1
.globl _ent_flow
_ent_flow:
.globl _proj_boost
_proj_boost:
.globl _dc_attach
_dc_attach:
.globl _dc_be
_dc_be:
.globl _dc_btick
_dc_btick:
.globl _dc_freezes
_dc_freezes:
.globl _dc_get
_dc_get:
.globl _dc_heightat
_dc_heightat:
.globl _dc_mark
_dc_mark:
.globl _dc_set
_dc_set:
.globl _dc_shuffle
_dc_shuffle:
.globl _dc_sturdy
_dc_sturdy:
.globl _dc_survives
_dc_survives:
.globl _fc_alloc
_fc_alloc:
.globl _fc_blocks
_fc_blocks:
.globl _fc_int
_fc_int:
.globl _fc_placed
_fc_placed:
.globl _fc_pred
_fc_pred:
.globl _fc_prov
_fc_prov:
.globl _fc_state
_fc_state:
.globl _fe_int
_fe_int:
.globl _fe_place
_fe_place:
.globl _fe_pred
_fe_pred:
.globl _fe_state
_fe_state:
.globl _fe_state_opt
_fe_state_opt:
.globl _jd_f32
_jd_f32:
.globl _jd_f64
_jd_f64:
.globl _jd_get
_jd_get:
.globl _jd_i32
_jd_i32:
.globl _jd_id
_jd_id:
.globl _jd_is
_jd_is:
.globl _jd_need
_jd_need:
.globl _tpl_find
_tpl_find:
.globl _tpl_list
_tpl_list:
.globl _tpl_place
_tpl_place:
.globl _tpl_use
_tpl_use:
.globl _wr_bool
_wr_bool:
.globl _wr_gauss
_wr_gauss:
    brk #1
