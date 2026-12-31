;   python3 test/vehicle_ref.py && tools/t.sh vehicle entity player blocks jmath rng nbt ray ../test/stub_level \
;     ../test/stub_world ../test/stub_pack ../test/stub_inv
; Boats on the flat stub level against build/t_vehicle/boat_ref.bin, bit by bit, and the riding table.
; The reference is the author's own second version in Python: see docs/PARITY-vehicle.md for what that proves.
.set VEH_DEFS_ONLY, 1
.include "../vehicle.s"
.include "test.inc"

.set FILE_MAX, 4 << 20
.zerofill __DATA,__bss,filebuf,FILE_MAX,3
; a tick of the reference
.set R_POS, 0
.set R_VEL, 24
.set R_YAW, 48
.set R_DROT, 52
.set R_STATUS, 56
.set R_KEYS, 60
.set R_GROUND, 64
.set R_SIZE, 68

; what the stubs do not have
.globl _blk_npistons
.zerofill __DATA,__common,_blk_npistons,4,2
FN _blk_pistonboxes
    mov w0, #0
    ret
; no names while _veh_init looks for boats; then every item is called "item" (the type that stands in for a boat)
; and every type "stone" (what it drops)
FN _reg_name
    ADR x9, named
    ldr w9, [x9]
    cbz w9, 1f
    ldrb w9, [x0, #10]              ; minecraft:_
    cmp w9, #'i'
    b.eq 2f
    CSTR x0, "minecraft:stone"
    ret
1:  mov x0, #0
    ret
2:  CSTR x0, "minecraft:item"
    ret
FN _entsave_register
    mov w0, #0
    ret
; no chests, mobs or saves here: e2e_vehicle.py tests those in the game
.irp f, _cl_opt_i, _passive_food, _sv_inv, _entsave_get_uuid, _entsave_nbt, _entsave_put, _entsave_put_uuid, _entsave_summon, _entsave_untag, _item_clear, _items_nbt_read, _items_nbt_write, _nav_stop, _save_entry, _save_player_nbt, _sv_open_vehicle, _sv_roll_loot, _sv_swing, _sv_vehicle_gone, _stat_custom
FN \f
    mov x0, #0
    ret
.endr
.zerofill __DATA,__common,_stat_ride_fn,8,3
.globl _stat_ride_fn
.zerofill __DATA,__common,_be_hold_fn,8,3
.globl _be_hold_fn
.zerofill __DATA,__common,_entsave_inside_fn,24,3
.globl _entsave_inside_fn
; what minecarts call. The arc tangent is libm's here and in the reference: the game has a table for it (projectile.s)
.irp f, _entsave_state, _explode_as, _be_cart_suck, _blk_inside, _pt_add, _pt_type, _vit_fall_calc
FN \f
    mov w0, #0
    ret
.endr
FN _proj_atan2
    b _atan2
FN _blk_conductor                   ; (LVL*, x, y, z)
    stp x29, x30, [sp, #-16]!
    bl _lvl_get
    cmp w0, #1
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret
.zerofill __DATA,__common,_xpl_rules,4,2
.globl _xpl_rules
.zerofill __DATA,__bss,states,256*ST_SIZE,4
.zerofill __DATA,__bss,classes,256*4,2
FN _item_consume                    ; (SK*, n, creative)
    cbnz w2, 1f
    ldr w9, [x0, #SK_COUNT]
    sub w9, w9, w1
    str w9, [x0, #SK_COUNT]
1:  mov w0, #1
    ret
FN _ent_drop
    ADR x9, drops
    ldr w10, [x9]
    add w10, w10, #1
    ldr w11, [x1, #SK_ITEM]
    stp w10, w11, [x9]
    mov x0, #0
    ret
.zerofill __DATA,__common,_combat_skip_fn,8,3
.globl _combat_skip_fn
.zerofill __DATA,__bss,named,4,2
.zerofill __DATA,__bss,drops,8,2
.zerofill __DATA,__bss,me,PL_SIZE,4
.zerofill __DATA,__bss,myvit,VT_SIZE,4
.zerofill __DATA,__bss,stack,SK_SIZE,4

FN _main
    ENTER 16
    bl _jm_init
    bl _stub_reset
    CKCALL _ent_init
    CKCALL _veh_init
    bl Tlinks
    bl Tboats
    bl Tcarts
    ADR x9, named
    mov w10, #1
    str w10, [x9]
    bl Tclamp
    bl Tdismount
    bl Tcartout
    bl Tride
    bl Tplace
    bl Tblows
    bl Tcontact
    bl Tbubbles
    bl Tlava
    CSTR x0, "vehicle"
    bl _t_done
    LEAVE

.macro EQW name, w, v, idx=0
    MOV32 w10, \v
    cmp \w, w10
    cset w0, eq
    CHECK "\name", #\idx
.endm

Tlinks:
    ENTER
    mov w0, #7
    mov w1, #20
    CKCALL _veh_link
    EQW "link", w0, 1
    mov w0, #7
    MOV32 w1, PLAYER_ID
    CKCALL _veh_link
    mov w0, #7
    CKCALL _veh_count
    mov w19, w1
    EQW "two aboard", w0, 2
    EQW "one is the player", w19, 1
    mov w0, #20
    CKCALL _veh_of
    EQW "the mob rides 7", w0, 7
    mov w0, #9
    mov w1, #20
    CKCALL _veh_link                ; changes over
    mov w0, #7
    CKCALL _veh_count
    EQW "one left", w0, 1
    MOV32 w0, PLAYER_ID
    CKCALL _veh_unlink
    EQW "the player left 7", w0, 7
    mov w0, #20
    CKCALL _veh_unlink
    EQW "the mob left 9", w0, 9
    mov w0, #20
    CKCALL _veh_unlink
    EQW "nothing to leave", w0, 0
    LEAVE

Tboats:
    ENTER
    CSTR x0, "build/t_vehicle/boat_ref.bin"
    CSTR x1, "rb"
    bl _fopen
    mov x19, x0
    cmp x0, #0
    cset w0, ne
    CHECK "boat_ref.bin is there (python3 test/vehicle_ref.py)", #0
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
    CSTR x0, "minecraft:item"       ; the stub pack has no boats: this type stands in
    bl _ent_find
    mov w28, w0
    ADR x9, _veh_kind
    mov w10, #VC_BOAT
    str w10, [x9, w28, uxtw #2]
    ldr w22, [x20], #4              ; scenarios
    mov w23, #0
2:  ADR x0, _stub_level
    mov w1, w28
    ldp d0, d1, [x20]
    ldr d2, [x20, #16]
    CKCALL _ent_spawn
    mov x19, x0
    MOV32 w9, 0x3fb00000
    fmov s0, w9
    MOV32 w9, 0x3f100000
    fmov s1, w9
    fmov s2, s1
    bl _ent_set_size
    mov x0, x19
    CKCALL _veh_boat_new
    ldr w9, [x20, #24]
    str w9, [x19, #EN_YAW]
    ldr w24, [x20, #28]             ; steered
    ldr w25, [x20, #32]             ; ticks
    add x20, x20, #36
    mov w26, #0
    mov w27, #0                     ; the first tick that differs, plus 1
3:  mov x0, x19
    mov w1, w24
    CKCALL _veh_boat_move
    mov x0, x19
    bl _ent_moved
    cbnz w27, 5f
.irp i, 0,8,16
    ldr x9, [x19, #EN_POS+\i]
    ldr x10, [x20, #R_POS+\i]
    cmp x9, x10
    b.ne 4f
    ldr d0, [x19, #EN_VEL+\i]       ; -0 and 0 are the same speed
    ldr d1, [x20, #R_VEL+\i]
    fcmp d0, d1
    b.ne 4f
.endr
    ldr w9, [x19, #EN_YAW]
    ldr w10, [x20, #R_YAW]
    cmp w9, w10
    b.ne 4f
    ldr s0, [x19, #B_DROT]
    ldr s1, [x20, #R_DROT]
    fcmp s0, s1
    b.ne 4f
    ldr w9, [x19, #B_STATUS]
    ldr w10, [x20, #R_STATUS]
    cmp w9, w10
    b.ne 4f
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #1, #1
    ldr w10, [x20, #R_GROUND]
    cmp w9, w10
    b.eq 5f
4:  add w27, w26, #1
    sub sp, sp, #96
    stp x23, x27, [sp]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    stp d0, d1, [sp, #16]
    ldp d3, d4, [x20]
    ldr d5, [x20, #16]
    stp d2, d3, [sp, #32]
    stp d4, d5, [sp, #48]
    ldr w9, [x19, #B_STATUS]
    ldr w10, [x20, #R_STATUS]
    stp x9, x10, [sp, #64]
    CSTR x0, "scenario %d tick %d: %.17g %.17g %.17g, wanted %.17g %.17g %.17g, status %d wanted %d\n"
    bl _printf
    add sp, sp, #96
5:  ldr w9, [x20, #R_KEYS]
    str w9, [x19, #B_INPUT]
    add x20, x20, #R_SIZE
    add w26, w26, #1
    cmp w26, w25
    b.lo 3b
    cmp w27, #0
    cset w0, eq
    CHECK "a boat goes as the reference for 300 ticks", x23
    mov x0, x19
    bl _ent_remove
    add w23, w23, #1
    cmp w23, w22
    b.lo 2b
9:  LEAVE

; ---------------------------------------------------------------- carts
.set CR_POS, 0                      ; how one starts
.set CR_VEL, 24
.set CR_LEAN, 48
.set CR_PUSH, 64
.set CR_YAW, 88
.set CR_KIND, 92
.set CR_RIDDEN, 96
.set CR_WATER, 100
.set CR_LOAD, 104
.set CR_SIZE, 108
.set CT_POS, 0                      ; a tick
.set CT_VEL, 24
.set CT_YAW, 48
.set CT_BITS, 52
.set CT_SIZE, 56
.zerofill __DATA,__bss,ctypes,16,2
.zerofill __DATA,__bss,carts,4*16,3 ; EN*, its start
Tcarts:
    ENTER 32
    CSTR x0, "build/t_vehicle/cart_ref.bin"
    CSTR x1, "rb"
    bl _fopen
    mov x19, x0
    cmp x0, #0
    cset w0, ne
    CHECK "cart_ref.bin is there (python3 test/vehicle_ref.py)", #0
    cbz x19, 9f
    ADR x0, filebuf
    mov x1, #1
    mov x2, #FILE_MAX
    mov x3, x19
    bl _fread
    mov x0, x19
    bl _fclose
    bl _stub_reset
    ; states 40..69 are rails, but for that as air
    ADR x21, _ent_g
    ldr x22, [x21, #G_STATES]
    str x22, [sp]
    ADR x0, states
    mov x1, x22
    mov x2, #36*ST_SIZE
    bl _memcpy
    mov w23, #36
1:  ADR x0, states
    mov w9, #ST_SIZE
    umaddl x0, w23, w9, x0
    mov x1, x22
    mov x2, #ST_SIZE
    bl _memcpy
    add w23, w23, #1
    cmp w23, #256
    b.lo 1b
    ADR x9, states
    str x9, [x21, #G_STATES]
    ldr x1, [x21, #G_CLASS]
    str x1, [sp, #16]
    ADR x0, classes
    str x0, [x21, #G_CLASS]
    mov x2, #36*4
    bl _memcpy
    ADR x9, _veh_rails
    mov w10, #0
11: mov w11, #10
    udiv w12, w10, w11
    msub w13, w12, w11, w10
    add w13, w13, #1
    cbz w12, 12f
    orr w13, w13, #(1 << 5)         ; a powered rail
    cmp w12, #1
    b.ne 12f
    orr w13, w13, #16               ; that is on
12: add w14, w10, #40
    strb w13, [x9, w14, uxtw]
    add w10, w10, #1
    cmp w10, #30
    b.lo 11b
    ADR x20, ctypes
    CSTR x0, "minecraft:experience_orb"
    bl _ent_find
    str w0, [x20]
    CSTR x0, "minecraft:falling_block"
    bl _ent_find
    str w0, [x20, #4]
    CSTR x0, "minecraft:item"
    bl _ent_find
    str w0, [x20, #8]
    ADR x9, _veh_kind
    ldp w10, w11, [x20]
    ldr w12, [x20, #8]
    mov w13, #(VC_CART | VK_SEAT)
    str w13, [x9, w10, uxtw #2]
    mov w13, #(VC_CART | VK_CHEST)
    str w13, [x9, w11, uxtw #2]
    ldr w13, [x9, w12, uxtw #2]
    str w13, [sp, #8]
    mov w13, #(VC_CART | VK_FURNACE)
    str w13, [x9, w12, uxtw #2]
    ADR x20, filebuf
    ldr w21, [x20], #4
2:  ADR x0, _stub_level
    ldp w1, w2, [x20], #8
    ldp w3, w4, [x20], #8
    mov w5, #0
    bl _lvl_set
    subs w21, w21, #1
    b.ne 2b
    ldr w22, [x20], #4              ; runs
    mov w23, #0
3:  ldp w24, w25, [x20], #8         ; carts, ticks
    mov w21, #0
4:  ADR x9, ctypes
    ldr w10, [x20, #CR_KIND]
    ldr w1, [x9, w10, uxtw #2]
    ADR x0, _stub_level
    ldp d0, d1, [x20, #CR_POS]
    ldr d2, [x20, #CR_POS+16]
    CKCALL _veh_cart_new
    mov x19, x0
    ADR x9, carts
    add x9, x9, w21, uxtw #4
    stp x19, x20, [x9]
    MOV32 w9, 0x3f7ae148            ; 0.98
    fmov s0, w9
    MOV32 w9, 0x3f333333            ; 0.7
    fmov s1, w9
    fmov s2, s1
    bl _ent_set_size
    ldp x9, x10, [x20, #CR_VEL]
    ldr x11, [x20, #CR_VEL+16]
    stp x9, x10, [x19, #EN_VEL]
    str x11, [x19, #EN_VEL+16]
    ldr w9, [x20, #CR_YAW]
    str w9, [x19, #EN_YAW]
    ldr w9, [x20, #CR_WATER]
    cbz w9, 5f
    ldr w9, [x19, #C_FLAGS]
    orr w9, w9, #CF_WATER
    str w9, [x19, #C_FLAGS]
5:  ldr w9, [x20, #CR_KIND]
    cmp w9, #2
    b.ne 6f
    mov w9, #3600
    str w9, [x19, #C_FUEL]
.irp i, 0,8,16
    ldr x9, [x20, #CR_PUSH+\i]
    str x9, [x19, #C_PUSH+\i]
.endr
6:  mov x0, x19
    CKCALL _veh_slots
    ldr w9, [x20, #CR_LOAD]
7:  cbz w9, 8f
    mov w10, #64
    cmp w9, w10
    csel w10, w9, w10, lo
    sub w9, w9, w10
    mov w11, #1
    stp w11, w10, [x0, #SK_ITEM]
    add x0, x0, #SK_SIZE
    b 7b
8:  ldr w9, [x20, #CR_RIDDEN]
    cbz w9, 81f
    ldr w0, [x19, #EN_ID]
    mov w1, #0x100000
    CKCALL _veh_link
81: add x20, x20, #CR_SIZE
    add w21, w21, #1
    cmp w21, w24
    b.lo 4b
    mov w26, #0
    mov w27, #0                     ; the first tick that differs, plus 1
30: mov w21, #0
31: ADR x9, carts
    add x9, x9, w21, uxtw #4
    ldp x19, x28, [x9]
    mov x0, x19
    cmp w24, #1
    b.ne 32f
    ldp d0, d1, [x28, #CR_LEAN]
    CKCALL _veh_cart_move
    mov x0, x19
    bl _ent_moved
    b 33f
32: CKCALL _veh_cart_tick
33: cbnz w27, 35f
.irp i, 0,8,16
    ldr x9, [x19, #EN_POS+\i]
    ldr x10, [x20, #CT_POS+\i]
    cmp x9, x10
    b.ne 34f
    ldr d0, [x19, #EN_VEL+\i]
    ldr d1, [x20, #CT_VEL+\i]
    fcmp d0, d1
    b.ne 34f
.endr
    ldr s0, [x19, #EN_YAW]
    ldr s1, [x20, #CT_YAW]
    fcmp s0, s1
    b.ne 34f
    ldr w9, [x19, #EN_FLAGS]
    ubfx w9, w9, #1, #1
    ldr w10, [x19, #C_FLAGS]
    and w10, w10, #CF_FLIP
    orr w9, w9, w10
    ldr w10, [x20, #CT_BITS]
    cmp w9, w10
    b.eq 35f
34: add w27, w26, #1
    sub sp, sp, #128
    stp x23, x21, [sp]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    stp x27, x9, [sp, #16]
    str d0, [sp, #24]
    stp d1, d2, [sp, #32]
    ldp d3, d4, [x20]
    ldr d5, [x20, #16]
    stp d3, d4, [sp, #48]
    str d5, [sp, #64]
    ldr d0, [x19, #EN_VEL]
    ldr d1, [x19, #EN_VEL+8]
    ldr d2, [x19, #EN_VEL+16]
    stp d0, d1, [sp, #72]
    str d2, [sp, #88]
    ldp d0, d1, [x20, #CT_VEL]
    ldr d2, [x20, #CT_VEL+16]
    stp d0, d1, [sp, #96]
    str d2, [sp, #112]
    CSTR x0, "run %d cart %d tick %d: %.17g %.17g %.17g, wanted %.17g %.17g %.17g; speed %g %g %g, wanted %g %g %g\n"
    bl _printf
    add sp, sp, #128
35: add x20, x20, #CT_SIZE
    add w21, w21, #1
    cmp w21, w24
    b.lo 31b
    add w26, w26, #1
    cmp w26, w25
    b.lo 30b
    cmp w27, #0
    cset w0, eq
    CHECK "minecarts go as the reference for 300 ticks", x23
    mov w21, #0
36: add w9, w21, w21
    ADR x10, carts
    ldr x0, [x10, w9, uxtw #3]
    bl _ent_remove
    add w21, w21, #1
    cmp w21, w24
    b.lo 36b
    mov w0, #0x100000
    bl _veh_unlink
    add w23, w23, #1
    cmp w23, w22
    b.lo 3b
    ldr x9, [sp]
    ADR x10, _ent_g
    str x9, [x10, #G_STATES]
    ldr x9, [sp, #16]
    str x9, [x10, #G_CLASS]
    ADR x9, ctypes
    ldr w9, [x9, #8]
    ADR x10, _veh_kind
    ldr w11, [sp, #8]
    str w11, [x10, w9, uxtw #2]
9:  LEAVE

; ---------------------------------------------------------------- helpers
; the cells x0..x1, z0..z1 at one height become a state
.macro FILL x0, x1, y, z0, z1, state
    mov w0, #\x0
    mov w1, #\x1
    mov w2, #\y
    mov w3, #\z0
    mov w4, #\z1
    mov w5, #\state
    bl fill
.endm
fill:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w24, w5
1:  mov w25, w22
2:  ADR x0, _stub_level
    mov w1, w19
    mov w2, w21
    mov w3, w25
    mov w4, w24
    mov w5, #0
    bl _lvl_set
    add w25, w25, #1
    cmp w25, w23
    b.le 2b
    add w19, w19, #1
    cmp w19, w20
    b.le 1b
    LEAVE
; boat(d0-d2) -> x0 a boat there, with the size of one
boat:
    ENTER 32
    stp d0, d1, [sp]
    str d2, [sp, #16]
    CSTR x0, "minecraft:item"
    bl _ent_find
    mov w1, w0
    ADR x0, _stub_level
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    bl _ent_spawn
    mov x19, x0
    bl bigger
    mov x0, x19
    bl _veh_boat_new
    mov x0, x19
    LEAVE
bigger:
    MOV32 w9, 0x3fb00000
    fmov s0, w9
    MOV32 w9, 0x3f100000
    fmov s1, w9
    fmov s2, s1
    b _ent_set_size
; the player anew at d0-d2, s3 yaw
player:
    ENTER
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    fmov s11, s3
    ADR x19, me
    mov x0, x19
    mov x1, #0
    mov x2, #PL_SIZE
    bl _memset
    ADR x20, myvit
    MOV32 w9, 0x41a00000
    str w9, [x20, #VT_HEALTH]
    stp d8, d9, [x19, #PL_POS]
    str d10, [x19, #PL_POS+16]
    str s11, [x19, #PL_YAW]
    MOV32 w9, 0x3fcf5c29
    str w9, [x19, #PL_EYE]
    mov x0, x19
    mov x1, x20
    mov x2, #0
    ADR x3, _stub_level
    bl _ent_set_player
    bl _veh_reset
    LEAVE
.macro DBL d, v
    ldr \d, 77f
    b 78f
    .p2align 3
77: .double \v
78:
.endm
; double at [base,#off] within 1e-4 of v
.macro NEAR name, base, off, v, idx=0
    ldr d0, [\base, #\off]
    DBL d1, \v
    DBL d2, 0.0001
    fabd d0, d0, d1
    fcmp d0, d2
    cset w0, mi
    CHECK "\name", #\idx
.endm
; the very same double
.macro SAMED name, base, off, v, idx=0
    ldr d0, [\base, #\off]
    DBL d1, \v
    fcmp d0, d1
    cset w0, eq
    CHECK "\name", #\idx
.endm

; ---------------------------------------------------------------- Horizon's own clamp_rider_yaw cases, by their bits
Tclamp:
    ENTER 16
    ADR x19, Lclamps
    mov w20, #0
1:  ldp s0, s1, [x19]
    CKCALL _veh_clamp_yaw
    stp s0, s1, [sp]
    ldr x9, [sp]
    ldr x10, [x19, #8]
    cmp x9, x10
    cset w0, eq
    CHECK "clamp_rider_yaw as Horizon's own test", x20
    add x19, x19, #16
    add w20, w20, #1
    cmp w20, #4
    b.lo 1b
    LEAVE
.p2align 3
Lclamps:
    .float 105.0001, 0.0
    .long 0x42d1ffff, 0xb8d00000
    .float 120.3, 0.1
    .long 0x42d23333, 0xc1733338
    .float 0.0001, -100.0
    .long 0x38d00000, 0
    .float 180.0, 0.0
    .long 0x437f0000, 0x42960000

; ---------------------------------------------------------------- getting out: the places Horizon's own tests expect
; ten blocks lower than there: the stub level ends at y 63
Tdismount:
    ENTER 32
    bl _stub_reset
    FILL -4, 14, 53, -4, 14, 1
    FILL 9, 9, 54, 8, 8, 2
    DBL d0, 8.5
    fmov d2, d0
    DBL d1, 54.0
    bl boat
    mov x19, x0
    bl off
    EQW "stands on the slab", w0, 0
    NEAR "slab x", sp, 0, 9.77227
    SAMED "slab y", sp, 8, 54.5
    mov x0, x19
    bl _ent_remove
    fmov d0, #0.5
    fmov d2, d0
    DBL d1, 54.0
    bl boat
    mov x19, x0
    ; over a step down
    FILL 1, 2, 52, 0, 0, 1
    FILL 1, 2, 53, 0, 0, 0
    bl off
    EQW "stands a block lower", w0, 0
    NEAR "lower x", sp, 0, 1.77227
    SAMED "lower y", sp, 8, 53.0
    NEAR "lower z", sp, 16, 0.5
    ; a fence
    FILL 2, 2, 53, 0, 0, 1
    FILL 1, 1, 53, 0, 0, 21
    bl off
    EQW "stands on the fence", w0, 0
    SAMED "fence y", sp, 8, 54.5
    ; 1.5 blocks between a slab and the ceiling (Horizon's test hangs half a slab: the stub pack has none)
    FILL 1, 1, 53, 0, 0, 1
    FILL 1, 2, 54, 0, 0, 2
    FILL 1, 1, 56, 0, 0, 1
    bl off
    EQW "crouches", w0, 1
    SAMED "crouch y", sp, 8, 54.5
    ; one block high: only for one who lies (mounts.rs DISMOUNT_POSES)
    FILL 1, 2, 54, 0, 0, 0
    FILL 1, 2, 55, 0, 0, 1
    bl off
    EQW "lies", w0, 3
    SAMED "lying y", sp, 8, 54.0
    FILL 1, 2, 55, 0, 0, 0
    FILL 1, 2, 54, 0, 0, 2
    ; a wall
    FILL 1, 1, 56, 0, 0, 0
    FILL 1, 1, 54, 0, 0, 0
    FILL 2, 2, 54, 0, 0, 1
    bl off
    EQW "no room", w0, 2
    SAMED "top x", sp, 0, 0.5
    SAMED "top y", sp, 8, 54.5625
    mov x0, x19
    bl _ent_remove
    LEAVE
off:
    mov x1, sp                      ; the caller's buffer
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    MOV32 w9, 0xc2b40000            ; -90
    fmov s0, w9
    CKCALL _veh_boat_dismount
    ldp x29, x30, [sp], #16
    ret

; out of a minecart where everything around it is one block high: he lies there (minecarts.rs cart_player_dismount)
Tcartout:
    ENTER
    bl _stub_reset
    FILL -3, 3, 53, -3, 3, 1
    FILL -3, 3, 54, -3, 3, 0
    FILL -3, 3, 55, -3, 3, 1
    fmov d0, #0.5
    fmov d2, d0
    DBL d1, 54.0
    movi d3, #0
    bl player
    ADR x0, _stub_level
    ADR x9, ctypes
    ldr w1, [x9]
    fmov d0, #0.5
    fmov d2, d0
    DBL d1, 54.0
    CKCALL _veh_cart_new
    mov x19, x0
    ADR x20, me
    mov w1, #0
    CKCALL _veh_interact
    EQW "gets into the cart", w0, 1
    mov w0, #0
    CKCALL _veh_leave
    EQW "gets out", w0, 1
    ldrb w9, [x20, #PL_POSE]
    EQW "pose", w9, 3
    ldr w9, [x20, #PL_FLAGS]
    ubfx w9, w9, #25, #1
    EQW "low", w9, 1
    SAMED "cart lying y", x20, PL_POS+8, 54.0
    ; two blocks high: he stands
    FILL -3, 3, 55, -3, 3, 0
    str wzr, [x20, #PL_FLAGS]
    strb wzr, [x20, #PL_POSE]
    mov x0, x19
    mov w1, #0
    CKCALL _veh_interact
    mov w0, #0
    CKCALL _veh_leave
    ldrb w9, [x20, #PL_POSE]
    EQW "stands", w9, 0
    mov x0, x19
    bl _ent_remove
    LEAVE

; ---------------------------------------------------------------- in, forward, around, out
Tride:
    ENTER 32
    bl _stub_reset
    FILL -30, 30, 62, -30, 30, 1
    FILL -30, 30, 63, -30, 30, 3
    fmov d0, #0.5
    fmov d2, d0
    DBL d1, 63.6
    bl boat
    mov x19, x0
    fmov d0, #3.0
    fmov d2, #1.0
    DBL d1, 64.0
    movi d3, #0
    bl player
    ADR x20, me
    ADR x21, _veh_ride
    CKCALL _veh_ride_tick
    EQW "on foot", w0, 0
    mov x0, x19
    mov w1, #1
    CKCALL _veh_interact
    EQW "sneaking does not get in", w0, 0
    mov x0, x19
    CKCALL _veh_aboard
    EQW "not aboard", w0, 0
    mov x0, x19
    mov w1, #0
    CKCALL _veh_interact
    EQW "gets in", w0, 1
    mov x0, x19
    CKCALL _veh_aboard
    EQW "aboard", w0, 1
    mov w22, #100
1:  mov w9, #IN_FWD
    str w9, [x20, #PL_INPUT]
    CKCALL _veh_ride_tick
    EQW "rides", w0, 1
    mov x0, x19
    CKCALL _veh_tick
    subs w22, w22, #1
    b.ne 1b
    ldr w9, [x21, #VR_BUSY]
    EQW "hands at the oars", w9, 1
    ldr w9, [x21, #VR_ID]
    ldr w10, [x19, #EN_ID]
    cmp w9, w10
    cset w0, eq
    CHECK "the struct names it", #0
    ldr d0, [x19, #EN_POS+16]
    fmov d1, #20.0
    fcmp d0, d1
    cset w0, gt
    CHECK "it went forward", #0
    ldr d0, [x19, #EN_VEL+16]       ; a drag of 0.9, then 0.04 more: v = 0.9 v + 0.04
    DBL d1, 0.4
    DBL d2, 0.001
    fabd d0, d0, d1
    fcmp d0, d2
    cset w0, mi
    CHECK "top speed", #0
    ldr d0, [x20, #PL_POS+16]
    ldr d1, [x19, #EN_POS+16]
    fcmp d0, d1
    cset w0, eq
    CHECK "alone it sits in the middle", #0
    ldr d0, [x20, #PL_POS+8]
    ldr d1, [x19, #EN_POS+8]
    fcmp d0, d1
    cset w0, le
    CHECK "sits low", #0
    ; to the right: boat and look turn together
    ldr w9, [x20, #PL_YAW]
    EQW "looked straight on", w9, 0
    mov w22, #5
2:  mov w9, #IN_RIGHT
    str w9, [x20, #PL_INPUT]
    CKCALL _veh_ride_tick
    subs w22, w22, #1
    b.ne 2b
    ldr s0, [x20, #PL_YAW]
    ldr s1, [x19, #EN_YAW]
    fcmp s0, s1
    cset w0, eq
    CHECK "the look turned with the boat", #0
    fcmp s0, #0.0
    cset w0, gt
    CHECK "to the right", #0
    ; looks back: no further than 105 degrees
    ldr s0, [x19, #EN_YAW]
    MOV32 w9, 0x43200000            ; 160
    fmov s1, w9
    fadd s0, s0, s1
    str s0, [x20, #PL_YAW]
    str wzr, [x20, #PL_INPUT]
    CKCALL _veh_ride_tick
    ldr s0, [x20, #PL_YAW]
    ldr s1, [x19, #EN_YAW]
    fsub s0, s0, s1
    MOV32 w9, 0x42d20000
    fmov s1, w9
    fabd s0, s0, s1
    MOV32 w9, 0x3a800000
    fmov s1, w9
    fcmp s0, s1
    cset w0, mi
    CHECK "105 degrees at most", #0
    ; out: nothing but water around
    mov w9, #IN_SNEAK
    str w9, [x20, #PL_INPUT]
    CKCALL _veh_ride_tick
    EQW "the tick it gets off is no walk", w0, 1
    ldr d0, [x19, #EN_POS+8]
    ldr s1, [x19, #EN_HEIGHT]
    fcvt d1, s1
    fadd d0, d0, d1
    ldr d1, [x20, #PL_POS+8]
    fcmp d0, d1
    cset w0, eq
    CHECK "stands on the boat", #0
    CKCALL _veh_ride_tick
    EQW "on foot again", w0, 0
    ldr w9, [x21, #VR_ID]
    EQW "struct cleared", w9, 0
    ; a teleport ends the ride and nothing moves the player back
    mov x0, x19
    mov w1, #0
    CKCALL _veh_interact
    str wzr, [x20, #PL_INPUT]
    CKCALL _veh_ride_tick
    EQW "rides again", w0, 1
    fmov d0, #7.0
    str d0, [x20, #PL_POS]
    CKCALL _veh_ride_tick
    EQW "teleported away", w0, 0
    SAMED "stays there", x20, PL_POS, 7.0
    mov x0, x19
    bl _ent_remove
    LEAVE

; ---------------------------------------------------------------- an item becomes a boat on the water
Tplace:
    ENTER 64
    ADR x20, me
    fmov d0, #0.5
    fmov d2, d0
    DBL d1, 65.0
    MOV32 w9, 0x42340000            ; 45
    fmov s3, w9
    bl player
    fmov d0, #0.5
    fmov d2, d0
    DBL d1, 66.62
    stp d0, d1, [sp]
    str d2, [sp, #16]
    fmov d0, #-1.0
    stp xzr, xzr, [sp, #32]
    str d0, [sp, #40]
    str xzr, [sp, #48]
    ADR x9, stack
    mov w10, #3
    mov w11, #2
    stp w10, w11, [x9, #SK_ITEM]
    bl use
    EQW "put down", w0, 1
    ADR x9, stack
    ldr w9, [x9, #SK_COUNT]
    EQW "one used up", w9, 1
    ADR x0, _stub_level
    bl newest
    mov x19, x0
    NEAR "on the surface", x19, EN_POS+8, 63.8888889
    NEAR "under the eyes", x19, EN_POS, 0.5
    ldr w9, [x19, #EN_YAW]
    EQW "looks as the player", w9, 0x42340000
    mov x0, x19
    bl bigger
    bl use
    EQW "no second one in the same place", w0, 0
    ADR x9, stack
    ldr w9, [x9, #SK_COUNT]
    EQW "nothing used up", w9, 1
    mov x0, x19
    bl _ent_remove
    fmov d0, #1.0                   ; the sky
    str d0, [sp, #40]
    bl use
    EQW "nothing in reach", w0, 0
    LEAVE
use:
    mov x3, sp
    add x4, sp, #32
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, _stub_level
    ADR x1, me
    ADR x2, stack
    CKCALL _veh_use
    ldp x29, x30, [sp], #16
    ret
; newest(LVL*) -> the only entity near the middle
newest:
    ENTER 64
    fmov d0, #-3.0
    fmov d3, #3.0
    DBL d1, 60.0
    DBL d4, 70.0
    stp d0, d1, [sp]
    stp d0, d3, [sp, #16]
    stp d4, d3, [sp, #32]
    mov x1, sp
    add x2, sp, #48
    mov w3, #1
    bl _ent_in_box
    ldr x0, [sp, #48]
    LEAVE

; ---------------------------------------------------------------- blows
Tblows:
    ENTER
    fmov d0, #0.5
    fmov d2, d0
    DBL d1, 63.6
    bl boat
    mov x19, x0
    fmov d0, #3.0
    fmov d2, d0
    DBL d1, 64.0
    movi d3, #0
    bl player
    ADR x20, me
    ADR x22, drops
    str xzr, [x22]
    mov x0, x19
    mov w1, #0
    bl _veh_interact
    CKCALL _veh_ride_tick
    mov w21, #4
1:  bl blow
    EQW "a blow counts", w0, 1
    subs w21, w21, #1
    b.ne 1b
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    cset w0, eq
    CHECK "40 is not enough", #0
    ldr w9, [x19, #V_HURT]
    EQW "it wobbles", w9, 10
    bl blow
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    cset w0, ne
    CHECK "50 breaks it", #0
    ldp w9, w10, [x22]
    mov w21, w10
    EQW "one item", w9, 1
    EQW "its own", w21, 1
    CKCALL _veh_ride_tick
    EQW "the player is out", w0, 0
    ; creative: one blow and no item
    fmov d0, #0.5
    fmov d2, d0
    DBL d1, 63.6
    bl boat
    mov x19, x0
    mov w9, #GM_CREATIVE
    str w9, [x20, #PL_MODE]
    bl blow
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    cset w0, ne
    CHECK "creative breaks it at once", #0
    ldr w9, [x22]
    EQW "without an item", w9, 1
    LEAVE
blow:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    mov w1, #0
    fmov s0, #1.0
    mov x2, #1
    CKCALL _veh_hurt
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- a cow in the way
Tcontact:
    ENTER
    bl _stub_reset
    FILL -30, 30, 63, -30, 30, 1
    fmov d0, #0.5
    fmov d2, d0
    DBL d1, 64.0
    bl boat
    mov x19, x0
    CSTR x0, "minecraft:cow"
    bl _ent_find
    mov w1, w0
    ADR x0, _stub_level
    fmov d0, #1.5
    fmov d2, #0.5
    DBL d1, 64.0
    bl _ent_spawn
    mov x20, x0
    str xzr, [x20, #EN_VEL]
    MOV32 w9, 0x3fb33333            ; 1.4: too wide to get in
    str w9, [x20, #EN_WIDTH]
    mov x0, x19
    CKCALL _veh_tick
    ldr d0, [x20, #EN_VEL]          ; 1 away: 0.05 for the boat's push, 0.05 for the cow's own
    DBL d1, 0.1
    DBL d2, 0.000001
    fabd d3, d0, d1
    fcmp d3, d2
    cset w0, mi
    CHECK "the cow is pushed by twice 0.05", #0
    ldr d0, [x20, #EN_VEL]
    ldr d1, [x19, #EN_VEL]
    fneg d1, d1
    fcmp d0, d1
    cset w0, eq
    CHECK "and the empty boat back", #0
    MOV32 w9, 0x3f666666            ; 0.9: a cow as it is
    str w9, [x20, #EN_WIDTH]
    mov x0, x19
    CKCALL _veh_tick
    ldr w0, [x20, #EN_ID]
    CKCALL _veh_of
    ldr w11, [x19, #EN_ID]
    cmp w0, w11
    cset w0, eq
    CHECK "a cow that fits gets in", #0
    mov x0, x20
    bl _ent_remove
    mov x0, x19
    bl _ent_remove
    LEAVE

; ---------------------------------------------------------------- bubble columns
Tbubbles:
    ENTER
    mov w23, #0
1:  bl _stub_reset
    FILL -30, 30, 60, -30, 30, 1
    FILL -30, 30, 61, -30, 30, 3
    FILL -30, 30, 62, -30, 30, 3
    FILL -30, 30, 63, -30, 30, 3
    mov w0, #-1
    mov w1, #1
    mov w2, #63
    mov w3, #-1
    mov w4, #1
    add w5, w23, #19                ; 19 pulls down, 20 lifts
    bl fill
    fmov d0, #0.5
    fmov d2, d0
    DBL d1, 63.6
    bl boat
    mov x19, x0
    fmov d0, #3.0
    fmov d2, d0
    DBL d1, 64.0
    movi d3, #0
    bl player
    ADR x20, me
    str wzr, [x20, #PL_MODE]
    mov x0, x19
    mov w1, #0
    bl _veh_interact
    mov w24, #0                     ; ticks until it lets go
2:  CKCALL _veh_ride_tick
    cbz w0, 3f
    mov x0, x19
    CKCALL _veh_tick
    add w24, w24, #1
    ldr d0, [x19, #EN_VEL+8]
    fmov d1, #0.5
    fabs d0, d0
    fcmp d0, d1
    b.gt 3f
    cmp w24, #100
    b.lo 2b
3:  cmp w24, #60
    cset w0, eq
    CHECK "it lets go after 60 ticks", x23
    ldr d0, [x19, #EN_VEL+8]
    fcmp d0, #0.0
    cset w9, gt
    cmp w9, w23
    cset w0, eq
    CHECK "down or up", x23
    CKCALL _veh_ride_tick
    cmp w0, w23
    cset w0, eq
    CHECK "pulled down it throws its rider out", x23
    mov x0, x19
    bl _ent_remove
    add w23, w23, #1
    cmp w23, #2
    b.lo 1b
    LEAVE

; ---------------------------------------------------------------- lava
Tlava:
    ENTER
    bl _stub_reset
    FILL -4, 4, 62, -4, 4, 1
    FILL -4, 4, 63, -4, 4, 13
    ADR x22, drops
    str xzr, [x22]
    fmov d0, #0.5
    fmov d2, d0
    DBL d1, 63.6
    bl boat
    mov x19, x0
    CKCALL _veh_tick
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    cset w0, ne
    CHECK "lava burns an empty boat", #0
    ldr w9, [x22]
    EQW "and leaves the item", w9, 1
    LEAVE
