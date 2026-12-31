; Test of the needles of compass, recovery compass and clock (gui.s): build/t_needle/cases.bin of test/needle_ref.py says what
; the world looks like and what is drawn, build/t_needle/out.bin what the item models are told. needle_ref.py compares.
;   python3 test/needle_ref.py make; TN=needle tools/t.sh gui text assets font json pack item nbt gfx ../test/stub_gui; python3 test/needle_ref.py
.include "test.inc"
.include "parity.inc"
.include "needle.inc"
.set C_ITEM, 0                      ; u32 0 compass, 1 recovery_compass, 2 clock, 3 a stone
.set C_KIND, 4                      ; u32 1 another holder, 2 a lodestone, 4 one without a target, 8 its name has no "minecraft:"
.set C_DIM, 8                       ; u32
.set C_KEYS, 12                     ; u32 1 there is a spawn, 2 a death, 4 the spawn is elsewhere, 8 the death is, 16 the lodestone is
.set C_TIME, 16                     ; i64
.set C_POS, 24                      ; f64[3]
.set C_YAW, 48                      ; f32
.set C_SUN, 52                      ; f32
.set C_SPAWN, 56                    ; i32[3]
.set C_DEATH, 68
.set C_LODE, 80
.set C_SIZE, 96
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,lvl,LVL_SIZE,4
.zerofill __DATA,__bss,ow,OW_SIZE,4
.zerofill __DATA,__bss,sk,SK_SIZE,4
.zerofill __DATA,__bss,ids,16,2
.zerofill __DATA,__bss,rnd,4,2
.zerofill __DATA,__bss,sun_now,4,2
.zerofill __DATA,__bss,out,16*4096,4
DIMKEY_FN
.p2align 2
chance:                             ; x * 1103515245 + 12345
    ADR x9, rnd
    ldr w10, [x9]
    MOV32 w11, 1103515245
    MOV32 w12, 12345
    madd w0, w10, w11, w12
    str w0, [x9]
    ret
sun: ADR x9, sun_now
    ldr s0, [x9]
    ret
; key(x1 cstr) -> w0
key:
    mov x0, x1
    mov x1, #0
1:  ldrb w9, [x0, x1]
    add x1, x1, #1
    cbnz w9, 1b
    sub x1, x1, #1
    b dimkey
; comp(x20 C): sk's lodestone_tracker
comp:
    ENTER 128
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "minecraft:lodestone_tracker"
    bl _nbtw_begin
    ldr w9, [x20, #C_KIND]
    tbnz w9, #2, 2f
    mov x0, sp
    CSTR x1, "target"
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "pos"
    add x2, x20, #C_LODE
    mov w3, #3
    bl _nbtw_ints
    mov x0, sp
    CSTR x1, "dimension"
    CSTR x2, "elsewhere:there"
    ldr w9, [x20, #C_KEYS]
    tbnz w9, #4, 1f
    CSTR x2, "minecraft:overworld"
    ldr w9, [x20, #C_KIND]
    tbz w9, #3, 1f
    CSTR x2, "overworld"
1:  bl _nbtw_string
    mov x0, sp
    bl _nbtw_end
2:  mov x0, sp
    bl _nbtw_end
    mov x0, sp
    bl _nbtw_end
    add x0, sp, #64
    ldp x1, x2, [sp]
    bl _nbtr_root
    ADR x0, sk
    add x1, sp, #64
    bl _item_comp_set
    mov x0, sp
    bl _nbtw_free
    LEAVE

FN _main
    ENTER 32
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cmp w0, #0
    cset w0, eq
    CHECK "pack", xzr
    ADR x19, ids
.irp n, compass, recovery_compass, clock, stone
    CSTR x0, "minecraft:\n"
    bl _item_find
    str w0, [x19], #4
.endr
    ; no world: they rest
    ADR x0, sk
    ADR x9, ids
    ldr w9, [x9]
    mov w10, #1
    stp w9, w10, [x0]
    CKCALL _gui_item_query
    ldp w1, w2, [x0, #20]
    orr w1, w1, w2
    cmp w1, #0
    cset w0, eq
    CHECK "no world: at rest", xzr
    CSTR x0, "build/t_needle/cases.bin"
    mov x1, sp
    bl _rt_read_file
    mov x20, x0
    ldr x21, [sp]
    cmp x0, #0
    cset x0, ne
    CHECK "cases", xzr
    ADR x9, _gui_random
    ADR x10, chance
    str x10, [x9]
    ADR x19, _gui_world
    ADR x9, pl
    ADR x10, lvl
    ADR x11, sun
    stp x9, x10, [x19, #NE_PL]
    str x11, [x19, #NE_SUN]
    CSTR x1, "minecraft:overworld"
    bl key
    str w0, [x19, #NE_CUR]
    mov w25, w0
    CSTR x1, "minecraft:the_nether"
    bl key
    mov w26, w0
    ADR x22, out
    mov w23, #0
1:  subs x21, x21, #C_SIZE
    b.lo 5f
    ldp x9, x10, [x20, #C_POS]
    ldr x11, [x20, #C_POS+16]
    ldr w12, [x20, #C_YAW]
    ldr w13, [x20, #C_KIND]
    ADR x14, pl
    str xzr, [x19, #NE_OWNER]
    tbz w13, #0, 2f
    ADR x14, ow
    str x14, [x19, #NE_OWNER]
    str w12, [x14, #OW_YAW]
    b 3f
2:  str w12, [x14, #PL_YAW]
3:  stp x9, x10, [x14]
    str x11, [x14, #16]
    ADR x14, lvl
    ldr w9, [x20, #C_DIM]
    str w9, [x14, #LVL_DIM]
    ldr x9, [x20, #C_TIME]
    str x9, [x14, #LVL_TIME]
    ldr w9, [x20, #C_SUN]
    ADR x10, sun_now
    str w9, [x10]
    ldr w9, [x20, #C_KEYS]
    tst w9, #4
    csel w10, w26, w25, ne
    tst w9, #1
    csel w10, w10, wzr, ne
    str w10, [x19, #NE_SPAWN]
    tst w9, #8
    csel w10, w26, w25, ne
    tst w9, #2
    csel w10, w10, wzr, ne
    str w10, [x19, #NE_DEATH]
    ldp w10, w11, [x20, #C_SPAWN]
    ldr w12, [x20, #C_SPAWN+8]
    stp w10, w11, [x19, #NE_SPAWN+4]
    str w12, [x19, #NE_SPAWN+12]
    ldp w10, w11, [x20, #C_DEATH]
    ldr w12, [x20, #C_DEATH+8]
    stp w10, w11, [x19, #NE_DEATH+4]
    str w12, [x19, #NE_DEATH+12]
    ADR x0, sk
    bl _item_clear
    ADR x24, sk
    ldr w9, [x20, #C_ITEM]
    ADR x10, ids
    ldr w9, [x10, w9, uxtw #2]
    mov w10, #1
    stp w9, w10, [x24]
    ldr w9, [x20, #C_KIND]
    tbz w9, #1, 4f
    bl comp
4:  mov x0, x24
    CKCALL _gui_item_query
    ldp w1, w2, [x0, #20]
    ldr w3, [x0, #28]
    ldr w4, [x0]
    stp w1, w2, [x22], #8
    stp w3, w4, [x22], #8
    add x20, x20, #C_SIZE
    add w23, w23, #1
    cmp w23, #4096
    b.lo 1b
5:  CSTR x0, "build/t_needle/out.bin"
    ADR x1, out
    lsl x2, x23, #4
    bl _rt_write_file
    cmp w0, #0
    cset w0, eq
    CHECK "written", xzr
    CSTR x0, "needle"
    bl _t_done
    LEAVE
