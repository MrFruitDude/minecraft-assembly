; For a module that calls enchfx.s, mace.s or potfx.s and is also linked without them, in tests: what a build without these enchantments and
; the mace does. Those three have the real ones, and what the arguments are.
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                             ; the linker takes the first label of a section as a strong one, weak or not
.globl _mend_xp
.weak_definition _mend_xp
_mend_xp:
    mov w0, w1
    ret
.irp f, _thorns_hit, _thorns_run, _bane_slow, _stew_eat, _frost_enter, _frost_immune, _frost_tick, _mace_hit, _mace_after, _wind_player, _wind_sort, _horn_ticks, _horn_play, _horn_follow, _arrow_told, _server_sound, _potfx_mob_gone, _potfx_mob_hurt, _potfx_player_died, _potfx_player_gone, _potfx_player_back, _potfx_player_hurt, _mob_breath
.globl \f
.weak_definition \f
\f:
    mov w0, #0
    ret
.endr
.ifndef IU_HORN                         ; itemuse.s has it
.globl _iu_horn
.weak_definition _iu_horn
_iu_horn:
    mov w0, #0
    ret
.endif
.globl _ench_impaling
.weak_definition _ench_impaling
_ench_impaling:
    movi d0, #0
    ret
.irp f, _fx_attr, _blast_resist, _blast_resist_mob, _player_oxygen
.globl \f
.weak_definition \f
\f:
    movi d0, #0
    ret
.endr
.globl _fire_for
.weak_definition _fire_for
_fire_for:
    mov w0, w1
    ret
.globl _fx_camera
.weak_definition _fx_camera
_fx_camera:
    fmov s0, #4.0
    ret
.globl _mace_type
.weak_definition _mace_type
_mace_type:
    mov w0, w2
    ret
.globl _mace_bonus
.weak_definition _mace_bonus
_mace_bonus:
    movi d0, #0
    ret
.globl _breach_cut
.weak_definition _breach_cut
_breach_cut:
    ret
.text
.p2align 2
