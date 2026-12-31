; What entity.s calls for its entities, for test/t_player_fx.s, which has none and only wants _ent_flow: never called.
.include "macros.inc"
.text
.p2align 2
.irp f, _lvl_set, _lvl_height, _lvl_loaded, _lvl_sound, _item_comp_release
.globl \f
\f:
.endr
    brk #1
