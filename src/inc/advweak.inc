; For a module that tells advance.s what happened and is also linked without it, in its own test: calls that do nothing then.
; advance.s has the real ones, and what the arguments are. advance.inc has the TR_* they take.
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                             ; the linker takes the first label of a section as a strong one, weak or not
.irp f, _adv_player, _adv_item, _adv_durability, _adv_entity, _adv_item_entity, _adv_num, _adv_target, _adv_block, _adv_block_was, _adv_state, _adv_bees, _adv_killed, _adv_shot, _adv_hurt, _adv_hurt_me, _adv_arrow, _adv_bolt, _adv_channeled, _adv_bred, _adv_crafted, _adv_teach, _adv_made, _adv_station, _adv_loot, _adv_dimension, _adv_effects_by, _adv_blast, _adv_tick, _adv_close, _adv_nbt_write, _adv_nbt_read
    .globl \f
    .weak_definition \f
\f:
    mov w0, #0                          ; _adv_tick: nobody taught the recipes
    ret
.endr
.text
.p2align 2
