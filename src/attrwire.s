; The player's attributes on a server: packet 135 for its own id, worked out as AttributeInstance.calculateValue does and
; handed to the modules that otherwise know the numbers of a plain player. Effects, armour, enchantments and /attribute are in
; the server's values already, so ours are not added once more. They go with the login and on leaving.
; Source: horizon-client/src/game/network/remote/remote_attributes.rs, game/blocks/nether_portal/respawn_attributes.rs,
; horizon-world/src/attributes.rs. Main thread.
;
; _at_on_attributes, _at_on_respawn  listeners of play.s for the packets 135 and 85: fn(ctx, const u64 *fields, w2 id)
; _at_reset()                        a plain player's numbers again: at a login and after a server
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.set PLAY_DEFS_ONLY, 1
.include "../play.s"

.macro LDW r, s
    adrp x\r, \s@PAGE
    ldr w\r, [x\r, \s@PAGEOFF]
.endm

; a row of the table
.set RW_NAME, 0
.set RW_TO, 8                       ; where the value goes
.set RW_PLAIN, 16                   ; what stands there without a server, as f64; NaN: the module works it out by itself
.set RW_MIN, 24
.set RW_MAX, 32
.set RW_KIND, 40                    ; u32 RK_*
.set RW_SIZE, 48
.set RK_F32, 1                      ; an f32 there, else f64
.set RK_SPEED, 2                    ; as a multiple of 0.1f, and without the sprint, which player.s puts on top

.macro ROW name, to, off, plain, min, max, kind=0
    .section __TEXT,__cstring,cstring_literals
La\@: .asciz "minecraft:\name"
    .section __DATA,__const
    .quad La\@, \to+\off, \plain
    .double \min, \max
    .long \kind, 0
.endm
.set NONE, 0x7ff8000000000000
.section __DATA,__const
.p2align 3
rows:
    ROW movement_speed, _vit_server, 0, NONE, 0, 1024, RK_SPEED
    ROW attack_speed, _vit_server, 1*8, NONE, 0, 1024
    ROW attack_damage, _vit_server, 2*8, NONE, 0, 2048
    ROW max_health, _vit_server, 3*8, NONE, 1, 1024
    ROW max_absorption, _vit_server, 4*8, NONE, 0, 2048
    ROW safe_fall_distance, _vit_server, 5*8, NONE, -1024, 1024
    ROW luck, _vit_server, 6*8, NONE, -1024, 1024
    ROW armor, _vit_server, 8*8, NONE, 0, 30
    ROW armor_toughness, _vit_server, 9*8, NONE, 0, 20
    ROW knockback_resistance, _vit_server, 10*8, NONE, -2, 1
    ROW entity_interaction_range, _combat_server, 0, NONE, 0, 64
    ROW block_interaction_range, _combat_server, 8, NONE, 0, 64
    ROW mining_efficiency, _mine_server, 0, NONE, 0, 1024, RK_F32
    ROW submerged_mining_speed, _mine_server, 4, NONE, 0, 20, RK_F32
    ROW block_break_speed, _mine_server, 8, NONE, 0, 1024, RK_F32
    ROW step_height, _player_attr, 0, 0x3fe3333340000000, 0, 10
    ROW gravity, _player_attr, 1*8, 0x3fb47ae147ae147b, -1, 1
    ROW jump_strength, _player_attr, 2*8, 0x3fdae147a0000000, 0, 32
    ROW scale, _player_attr, 3*8, 0x3ff0000000000000, 0.0625, 16
    ROW sneaking_speed, _player_attr, 4*8, 0x3fd3333340000000, 0, 1
    ROW friction_modifier, _player_attr, 5*8, 0x3ff0000000000000, 0, 2048
    ROW air_drag_modifier, _player_attr, 6*8, 0x3ff0000000000000, 0, 2048
    ROW movement_efficiency, _player_attr, 7*8, 0, 0, 1
    ROW water_movement_efficiency, _player_attr, 8*8, NONE, 0, 1
.set NROWS, 24                      ; the rows above

.section __TEXT,__const
.p2align 3
Lspeed: .double 0.10000000149011612

.zerofill __DATA,__bss,aw_ids,NROWS*4,2     ; i32 the attribute's number in the registry, -1 without one
.zerofill __DATA,__bss,aw_ready,4,2
.zerofill __DATA,__bss,aw_base,NROWS*8,3    ; f64 the server's base
.zerofill __DATA,__bss,aw_sent,NROWS,3      ; u8 1: it has told that one

; AC: one attribute on its way
.set AC_BASE, 0                     ; f64
.set AC_SUM, 8                      ; f64 base and every add_value
.set AC_VAL, 16                     ; f64
.set AC_PASS, 24                    ; u32 the operation this round takes
.set AC_KIND, 28                    ; u32 RK_*
.set AC_SIZE, 32

.text
.p2align 2
; Lids(): the numbers, once
Lids:
    LDW 9, aw_ready
    cbz w9, 1f
    ret
1:  ENTER
    ADR x19, rows
    ADR x20, aw_ids
    mov w21, #NROWS
2:  CSTR x0, "minecraft:attribute"
    ldr x1, [x19, #RW_NAME]
    bl _reg_find
    str w0, [x20], #4
    add x19, x19, #RW_SIZE
    subs w21, w21, #1
    b.ne 2b
    ADR x9, aw_ready
    mov w10, #1
    str w10, [x9]
    LEAVE

; Lput(x0 row, d0 value)
Lput:
    ldr w9, [x0, #RW_KIND]
    ldr x10, [x0, #RW_TO]
    tbz w9, #1, 1f
    adrp x11, Lspeed@PAGE
    ldr d1, [x11, Lspeed@PAGEOFF]
    fdiv d0, d0, d1
1:  tbz w9, #0, 2f
    fcvt s0, d0
    str s0, [x10]
    ret
2:  str d0, [x10]
    ret

FN _at_reset
    ADR x9, rows
    ADR x10, aw_sent
    mov w11, #NROWS
1:  strb wzr, [x10], #1
    ldr x12, [x9, #RW_TO]
    ldr d0, [x9, #RW_PLAIN]
    ldr w13, [x9, #RW_KIND]
    tbz w13, #0, 2f
    fcvt s0, d0
    str s0, [x12]
    b 3f
2:  str d0, [x12]
3:  add x9, x9, #RW_SIZE
    subs w11, w11, #1
    b.ne 1b
    ret

FN _at_on_attributes
    ENTER
    mov x19, x1
    ldr w0, [x1]
    ADR x10, _play_me
    ldr w10, [x10, #PM_ID]
    mov x20, #0
    cmp w0, w10
    b.eq 1f
    bl _play_ent                    ; a mob: _ride_attr takes what a mount needs
    cbz x0, 9f
    mov x20, x0
1:  bl Lids
    CSTR x0, "vd[Idv]"              ; one of play.s' packet 135
    ldp x1, x2, [x19, #2*8]
    ldr w3, [x19, #8]
    ADR x4, Lone
    mov x5, x20
    mov x6, #0
    bl _play_each
9:  LEAVE

; Lone(EN* or 0 for the player, const u64 *fields, w2 index): number, base, modifiers
Lone:
    ENTER AC_SIZE
    mov x23, x0
    mov x19, x1
    ldr w9, [x19]
    tbnz w9, #31, 9f
    ADR x10, aw_ids
    mov w20, #0
1:  ldr w11, [x10, w20, uxtw #2]
    cmp w11, w9
    b.eq 2f
    add w20, w20, #1
    cmp w20, #NROWS
    b.lo 1b
    b 9f
2:  ADR x21, rows
    mov w9, #RW_SIZE
    umaddl x21, w20, w9, x21
    ldr d0, [x19, #8]
    stp d0, d0, [sp, #AC_BASE]
    ldr w9, [x21, #RW_KIND]
    cmp x23, #0
    csel w9, w9, wzr, eq
    str w9, [sp, #AC_KIND]
    cbnz x23, 21f
    ADR x9, aw_base
    str d0, [x9, w20, uxtw #3]
    ADR x9, aw_sent
    mov w10, #1
    strb w10, [x9, w20, uxtw]
21: mov w22, #0
3:  str w22, [sp, #AC_PASS]         ; every add_value, then every add_multiplied_base, then the totals
    CSTR x0, "Idv"
    ldp x1, x2, [x19, #3*8]
    ldr w3, [x19, #2*8]
    ADR x4, Lmodifier
    mov x5, sp
    mov x6, #0
    bl _play_each
    cbnz w22, 4f
    ldr d0, [sp, #AC_SUM]
    str d0, [sp, #AC_VAL]
4:  add w22, w22, #1
    cmp w22, #3
    b.lo 3b
    ldr d0, [sp, #AC_VAL]
    mov x0, x21
    bl Lbounds
    cbnz x23, 5f
    mov x0, x21
    bl Lput
    LEAVE
5:  mov x0, x23
    mov w1, w20
    bl _ride_attr
9:  LEAVE

; Lbounds(x0 row, d0) -> d0: RangedAttribute.sanitizeValue: what is no number becomes the least
Lbounds:
    ldp d1, d2, [x0, #RW_MIN]
    fmaxnm d0, d0, d1
    fminnm d0, d0, d2
    ret

; Lmodifier(AC*, const u64 *fields, w2 index): id, amount, operation
Lmodifier:
    ldr w9, [x0, #AC_PASS]
    ldr w10, [x1, #3*8]
    cmp w9, w10
    b.ne 9f
    ldr w11, [x0, #AC_KIND]
    tbz w11, #1, 2f
    ldp x12, x13, [x1]              ; the sprint is player.s's
    cmp x13, #19
    b.ne 2f
    adrp x14, Lsprint@PAGE
    add x14, x14, Lsprint@PAGEOFF
1:  subs x13, x13, #1
    b.mi 9f
    ldrb w15, [x12, x13]
    ldrb w16, [x14, x13]
    cmp w15, w16
    b.eq 1b
2:  ldr d0, [x1, #2*8]
    ldp d1, d2, [x0, #AC_SUM]
    cmp w9, #1
    b.eq 3f
    b.hi 4f
    fadd d1, d1, d0
    str d1, [x0, #AC_SUM]
    ret
3:  fmul d0, d1, d0
    fadd d2, d2, d0
    b 5f
4:  fmov d3, #1.0
    fadd d0, d0, d3
    fmul d2, d2, d0
5:  str d2, [x0, #AC_VAL]
9:  ret
.section __TEXT,__cstring,cstring_literals
Lsprint: .asciz "minecraft:sprinting"
.text
.p2align 2

; a new body: with bit 0 of the packet's last field it keeps the modifiers, else only the bases
FN _at_on_respawn
    ldr w9, [x1, #14*8]
    tbnz w9, #0, 9f
    ENTER
    ADR x19, rows
    ADR x20, aw_sent
    ADR x21, aw_base
    mov w22, #0
1:  ldrb w9, [x20, w22, uxtw]
    cbz w9, 2f
    ldr d0, [x21, w22, uxtw #3]
    mov x0, x19
    bl Lbounds
    mov x0, x19
    bl Lput
2:  add x19, x19, #RW_SIZE
    add w22, w22, #1
    cmp w22, #NROWS
    b.lo 1b
    LEAVE
9:  ret
