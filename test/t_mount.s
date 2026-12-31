; Build and run (nothing Mojang owns is needed):
;   python3 test/mount_ref.py && tools/t.sh mount vehicle entity player blocks jmath rng nbt ray ../test/stub_level \
;     ../test/stub_world ../test/stub_pack ../test/stub_inv
; A ridden horse on the flat stub level against build/t_vehicle/mount_ref.bin, bit by bit: keys, jump bar, steps, ice, soul
; sand, the seat of a rearing one. It has no AI here, so entity.s moves it by the same functions passive.s calls. The
; reference is the author's own second version in Python: see docs/PARITY-vehicle.md for what that proves.
.set VEH_DEFS_ONLY, 1
.include "../vehicle.s"
.set PASSIVE_DEFS_ONLY, 1
.include "../passive.s"
.include "test.inc"
.set FILE_MAX, 4 << 20
.zerofill __DATA,__bss,filebuf,FILE_MAX,3
.set R_POS, 0
.set R_VEL, 24
.set R_SEAT, 48
.set R_YAW, 72
.set R_STANDA, 76
.set R_BAR, 80
.set R_KEYS, 84
.set R_GROUND, 88
.set R_STAND, 92
.set R_SIZE, 96
.set MR_STANDA, 56

; what the stubs do not have, and this test does not reach
.globl _blk_npistons, _xpl_rules, _combat_skip_fn, _stat_ride_fn, _be_hold_fn, _entsave_inside_fn
.zerofill __DATA,__common,_blk_npistons,4,2
.zerofill __DATA,__common,_xpl_rules,4,2
.zerofill __DATA,__common,_combat_skip_fn,8,3
.zerofill __DATA,__common,_stat_ride_fn,8,3
.zerofill __DATA,__common,_be_hold_fn,8,3
.zerofill __DATA,__common,_entsave_inside_fn,24,3
.irp f, _be_cart_suck, _blk_conductor, _blk_inside, _blk_pistonboxes, _cl_opt_i, _ent_drop, _entsave_get_uuid, _entsave_nbt, _entsave_put, _entsave_put_uuid, _entsave_register, _entsave_state, _entsave_summon, _entsave_untag, _explode_as, _item_clear, _item_consume, _items_nbt_read, _items_nbt_write, _nav_stop, _passive_food, _proj_atan2, _pt_add, _pt_type, _reg_name, _save_entry, _save_player_nbt, _stat_custom, _sv_inv, _sv_open_vehicle, _sv_roll_loot, _sv_swing, _sv_vehicle_gone, _vit_fall_calc
FN \f
    mov x0, #0
    ret
.endr
.zerofill __DATA,__bss,me,PL_SIZE,4
.zerofill __DATA,__bss,myvit,VT_SIZE,4

FN _main
    ENTER 32
    bl _jm_init
    bl _stub_reset
    CKCALL _ent_init
    CKCALL _veh_init
    CSTR x0, "build/t_vehicle/mount_ref.bin"
    CSTR x1, "rb"
    bl _fopen
    mov x19, x0
    cmp x0, #0
    cset w0, ne
    CHECK "mount_ref.bin is there (python3 test/mount_ref.py)", #0
    cbz x19, 9f
    ADR x0, filebuf
    mov x1, #1
    mov x2, #FILE_MAX
    mov x3, x19
    bl _fread
    mov x0, x19
    bl _fclose
    ADR x20, filebuf
    ldr w21, [x20], #4
1:  ADR x0, _stub_level
    ldp w1, w2, [x20], #8
    ldp w3, w4, [x20], #8
    mov w5, #0
    bl _lvl_set
    subs w21, w21, #1
    b.ne 1b
    CSTR x0, "minecraft:cow"        ; the stub pack has no horse: this type stands in
    bl _ent_find
    mov w28, w0
    ADR x9, _mount_kind
    mov w10, #3                     ; MK_EQUINE | MK_REARS
    str w10, [x9, w28, uxtw #2]
    ADR x9, _mount_seats
    MOV32 w10, 0x3fb8cccd           ; 1.44375
    fmov s0, w10
    fcvt d0, s0
    str d0, [x9, w28, uxtw #3]
    ldr w22, [x20], #4              ; runs
    mov w23, #0
2:  ADR x0, _stub_level
    mov w1, w28
    ldp d0, d1, [x20]
    ldr d2, [x20, #16]
    CKCALL _ent_spawn
    mov x19, x0
    MOV32 w9, 0x3fb2c000            ; 1.3964844
    fmov s0, w9
    MOV32 w9, 0x3fcccccd            ; 1.6
    fmov s1, w9
    fmov s2, s1
    bl _ent_set_size
    MOV32 w9, 0x447a0000            ; no landing kills it
    str w9, [x19, #EN_HEALTH]
    str w9, [x19, #EN_MAXHP]
    ldr w9, [x19, #E_PF]
    orr w9, w9, #PF_NOAI
    str w9, [x19, #E_PF]
    MOV32 w9, 0x3e666666            ; 0.225
    fmov s0, w9
    fcvt d0, s0
    str d0, [x19, #U_SPEED]
    MOV64 x9, 0x3fe6666666666666    ; 0.7
    str x9, [x19, #U_JUMP]
    mov x0, x19
    CKCALL _mount_rec
    mov x27, x0
    mov w9, #1
    str w9, [x0, #SK_ITEM]          ; its saddle
    str w9, [x0, #SK_COUNT]
    ; the player sits down
    ADR x0, me
    mov x1, #0
    mov x2, #PL_SIZE
    bl _memset
    ADR x0, me
    ldp x9, x10, [x20]
    stp x9, x10, [x0, #PL_POS]
    ldr x9, [x20, #16]
    str x9, [x0, #PL_POS+16]
    MOV32 w9, 0x3fcf5c29
    str w9, [x0, #PL_EYE]
    ADR x1, myvit
    MOV32 w9, 0x41a00000
    str w9, [x1, #VT_HEALTH]
    mov x2, #0
    ADR x3, _stub_level
    bl _ent_set_player
    bl _veh_reset
    ldr w0, [x19, #EN_ID]
    MOV32 w1, PLAYER_ID
    CKCALL _veh_link
    bl Tbar                         ; the bar is as at the start
    ldr w25, [x20, #24]             ; ticks
    add x20, x20, #32
    mov w26, #0
    mov w24, #0                     ; the first tick that differs, plus 1
3:  ADR x1, me
    ldr w9, [x20, #R_KEYS]
    str w9, [x1, #PL_INPUT]
    ldr w9, [x20, #R_YAW]
    str w9, [x1, #PL_YAW]
    mov x0, x19
    CKCALL _mount_ride_tick
    mov x0, x19
    mov x1, #0
    CKCALL _ent_living_tick
    ldr w9, [x19, #U_STAND]         ; as passive.s's horse
    subs w9, w9, #1
    b.lt 31f
    str w9, [x19, #U_STAND]
31: mov x0, x19
    CKCALL _mount_anim
    mov x0, x19
    mov x1, sp
    CKCALL _mount_seat
    cbnz w24, 5f
.irp i, 0,8,16
    ldr x9, [x19, #EN_POS+\i]
    ldr x10, [x20, #R_POS+\i]
    cmp x9, x10
    b.ne 4f
    ldr d0, [x19, #EN_VEL+\i]       ; -0 and 0 are the same speed
    ldr d1, [x20, #R_VEL+\i]
    fcmp d0, d1
    b.ne 4f
    ldr x9, [sp, #\i]
    ldr x10, [x20, #R_SEAT+\i]
    cmp x9, x10
    b.ne 4f
.endr
    ldr w9, [x27, #MR_STANDA]
    ldr w10, [x20, #R_STANDA]
    cmp w9, w10
    b.ne 4f
    ADR x9, _veh_ride
    ldr w9, [x9, #VR_JUMP]
    ldr w10, [x20, #R_BAR]
    cmp w9, w10
    b.ne 4f
    ldr w9, [x19, #U_STAND]
    ldr w10, [x20, #R_STAND]
    cmp w9, w10
    b.ne 4f
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #1, #1
    ldr w10, [x20, #R_GROUND]
    cmp w9, w10
    b.eq 5f
4:  add w24, w26, #1
    bl Ttell
5:  add x20, x20, #R_SIZE
    add w26, w26, #1
    cmp w26, w25
    b.lo 3b
    cmp w24, #0
    cset w0, eq
    CHECK "a ridden horse goes as the reference", x23
    mov x0, x19
    bl _ent_remove
    add w23, w23, #1
    cmp w23, w22
    b.lo 2b
9:  CSTR x0, "mount"
    bl _t_done
    LEAVE

; the jump key let go until the bar has forgotten the last run
Tbar:
    ENTER
    mov w19, #12
1:  mov w0, #0
    CKCALL _mount_charge
    subs w19, w19, #1
    b.ne 1b
    LEAVE

; where they part: x19, x20, w23, w24 of the loop
Ttell:
    stp x29, x30, [sp, #-16]!
    sub sp, sp, #192
    stp x23, x24, [sp]
.irp i, 0,8,16
    ldr x9, [x19, #EN_POS+\i]
    ldr x10, [x20, #R_POS+\i]
    stp x9, x10, [sp, #16+2*\i]
    ldr x9, [x19, #EN_VEL+\i]
    ldr x10, [x20, #R_VEL+\i]
    stp x9, x10, [sp, #64+2*\i]
    ldr x9, [sp, #208+\i]
    ldr x10, [x20, #R_SEAT+\i]
    stp x9, x10, [sp, #112+2*\i]
.endr
    ldr s0, [x27, #MR_STANDA]
    fcvt d0, s0
    ldr s1, [x20, #R_STANDA]
    fcvt d1, s1
    stp d0, d1, [sp, #160]
    ldr w9, [x19, #U_STAND]
    ldr w10, [x20, #R_STAND]
    stp x9, x10, [sp, #176]
    CSTR x0, "run %d tick %d (ours, wanted)\n at %.17g %.17g | %.17g %.17g | %.17g %.17g\n speed %.17g %.17g | %.17g %.17g | %.17g %.17g\n seat %.17g %.17g | %.17g %.17g | %.17g %.17g\n up %.9g %.9g clock %d %d\n"
    bl _printf
    add sp, sp, #192
    ldp x29, x30, [sp], #16
    ret
