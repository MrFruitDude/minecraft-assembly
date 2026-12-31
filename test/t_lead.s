;   python3 test/lead_ref.py && tools/t.sh lead jmath
; _lead_pull bit by bit against build/t_lead/pull.bin: test/lead_ref.py, a second version from Horizon's rules.
; The rest of lead.s needs a world: test/e2e_lead.py
.include "test.inc"
.set FILE_MAX, 8 << 20
.set CASE, 216
.set OUT, 176
.zerofill __DATA,__bss,filebuf,FILE_MAX,4
.zerofill __DATA,__bss,rec,CASE,4
.comm _ie_nodrops,4,2                    ; itement.s: 1 = the rule entity_drops is off
.irp f, _ai_info, _combat_durability, _ent_in_box, _ent_by_id, _ent_block, _ent_block_at, _ent_drop, _ent_each, _ent_find, _ent_fluid_at, _ent_friction, _ent_prev, _ent_register, _ent_remove, _ent_spawn, _entsave_get_uuid, _entsave_put_uuid, _entsave_register, _entsave_untag, _ge_post, _item_consume, _item_find, _iu_mob, _lvl_loaded, _lvl_sound, _mount_steered, _nav_move_to, _nbtr_get, _nbtw_begin, _nbtw_end, _nbtw_ints, _reg_name, _snd_find, _veh_count, _veh_of, _veh_unlink
FN \f
    mov x0, #0
    ret
.endr
.zerofill __DATA,__common,_ent_g,8704,4
.globl _ent_g
.zerofill __DATA,__common,_passive_player_uuid,16,4
.globl _passive_player_uuid

FN _main
    ENTER
    bl _jm_init
    CSTR x0, "build/t_lead/pull.bin"
    CSTR x1, "rb"
    bl _fopen
    mov x19, x0
    cbz x0, 9f
    ADR x0, filebuf
    mov x1, #CASE
    MOV32 w2, FILE_MAX/CASE
    mov x3, x19
    bl _fread
    mov x20, x0                     ; cases
    mov x0, x19
    bl _fclose
9:  cmp x20, #1000
    cset w0, hs
    CHECK "the cases are there", x20
    ADR x21, filebuf
    mov x22, #0
1:  cmp x22, x20
    b.hs 3f
    ADR x23, rec
    mov x0, x23
    mov x1, x21
    mov x2, #CASE
    bl _memcpy
    movi v0.2d, #0
    stp q0, q0, [x23, #OUT]
    mov x0, x23
    CKCALL _lead_pull
    ldr w9, [x21, #OUT+32]
    cmp w0, w9
    cset w0, eq
    CHECK "pulls or not", x22
    add x0, x23, #OUT
    add x1, x21, #OUT
    mov x2, #32
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "force and torque", x22
    add x21, x21, #CASE
    add x22, x22, #1
    b 1b
3:  CSTR x0, "lead"
    bl _t_done
    LEAVE
