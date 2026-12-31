; Stand-ins for entity.s, vitals.s and the old world module, for t_explode.s and t_projectile.s.
; Include it from the test: it brings test/stub_level.s along. Block facts come from the real pack.
.include "test/stub_level.s"

.set STUB_ENTS, 512
.zerofill __DATA,__bss,_stub_pool,STUB_ENTS*EN_SIZE,4
.zerofill __DATA,__bss,_stub_hurts,8,3          ; u32 number of _ent_hurt calls, number of _ent_spawn calls
.zerofill __DATA,__bss,_stub_last,32,3          ; EN* victim, EN* attacker, u32 type, f32 amount
.zerofill __DATA,__bss,_stub_vit,32,3           ; u32 calls, u32 type, f32 amount, pad, attacker
.zerofill __DATA,__bss,_stub_regs,4096*8,3      ; tick function by entity type
.data
.p2align 2
_stub_refuse: .long 0                           ; 1: _ent_hurt says no
_stub_count: .long 0                            ; pool slots used so far
.text

; _stub_ents_reset()
FN _stub_ents_reset
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, _stub_pool
    mov w1, #0
    MOV32 w2, STUB_ENTS*EN_SIZE
    bl _memset
    ADR x9, _stub_count
    str wzr, [x9]
    ADR x9, _stub_refuse
    str wzr, [x9]
    ADR x9, _stub_hurts
    str xzr, [x9]
    ADR x9, _stub_last
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    ADR x9, _stub_vit
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    ldp x29, x30, [sp], #16
    ret

; _ent_spawn(LVL*, w1 type, d0, d1, d2) -> EN*. Ids count from 1, the own random is seeded with the id.
FN _ent_spawn
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    ADR x9, _stub_hurts
    ldr w10, [x9, #4]
    add w10, w10, #1
    str w10, [x9, #4]
    ADR x9, _stub_count
    ldr w10, [x9]
    cmp w10, #STUB_ENTS
    b.hs 1f
    add w11, w10, #1
    str w11, [x9]
    ADR x19, _stub_pool
    mov w12, #EN_SIZE
    umaddl x19, w10, w12, x19
    str w11, [x19, #EN_ID]
    str w1, [x19, #EN_TYPE]
    mov w12, #EF2_ALIVE
    str w12, [x19, #EN_FLAGS]
    stp d0, d1, [x19, #EN_POS]
    str d2, [x19, #EN_POS+16]
    stp d0, d1, [x19, #EN_PREV]
    str d2, [x19, #EN_PREV+16]
    str x0, [x19, #EN_LEVEL]
    str w1, [sp, #24]
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    ldr w1, [sp, #24]
    add x9, x0, x1, lsl #6
    ldp s0, s1, [x9, #ET_WIDTH]
    stp s0, s1, [x19, #EN_WIDTH]
    ldr s0, [x9, #ET_HEALTH]
    stp s0, s0, [x19, #EN_HEALTH]
    add x0, x19, #EN_RNG
    ldrsw x1, [x19, #EN_ID]
    bl _lr_seed
    mov x0, x19
    b 2f
1:  mov x0, #0
2:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

FN _ent_remove
    ldr w9, [x0, #EN_FLAGS]
    orr w9, w9, #EF2_REMOVED
    str w9, [x0, #EN_FLAGS]
    ret

FN _ent_by_id
    ADR x9, _stub_count
    ldr w9, [x9]
    sub w10, w0, #1
    cmp w10, w9
    b.hs 1f
    ADR x9, _stub_pool
    mov w12, #EN_SIZE
    umaddl x0, w10, w12, x9
    ret
1:  mov x0, #0
    ret

; _ent_in_box(LVL*, box, out, cap) -> count of living records whose box overlaps, in spawn order
FN _ent_in_box
    ADR x9, _stub_pool
    ADR x10, _stub_count
    ldr w10, [x10]
    mov w0, #0
    ldp d16, d17, [x1]
    ldp d18, d19, [x1, #16]
    ldp d20, d21, [x1, #32]
    fmov d7, #0.5
1:  cbz w10, 3f
    ldr w11, [x9, #EN_FLAGS]
    tst w11, #EF2_REMOVED
    b.ne 2f
    ldp s0, s1, [x9, #EN_WIDTH]
    fcvt d0, s0
    fcvt d1, s1
    fmul d0, d0, d7
    ldp d2, d3, [x9, #EN_POS]
    ldr d4, [x9, #EN_POS+16]
    fadd d5, d2, d0
    fcmp d5, d16
    b.le 2f
    fsub d5, d2, d0
    fcmp d5, d19
    b.ge 2f
    fadd d5, d3, d1
    fcmp d5, d17
    b.le 2f
    fcmp d3, d20
    b.ge 2f
    fadd d5, d4, d0
    fcmp d5, d18
    b.le 2f
    fsub d5, d4, d0
    fcmp d5, d21
    b.ge 2f
    cmp w0, w3
    b.hs 3f
    str x9, [x2, w0, uxtw #3]
    add w0, w0, #1
2:  add x9, x9, #EN_SIZE
    sub w10, w10, #1
    b 1b
3:  ret

; _ent_each(LVL*, fn(EN*, ctx), ctx)
FN _ent_each
    ENTER
    mov x20, x1
    mov x21, x2
    ADR x22, _stub_pool
    ADR x23, _stub_count
    ldr w23, [x23]
1:  cbz w23, 3f
    ldr w9, [x22, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 2f
    mov x0, x22
    mov x1, x21
    blr x20
2:  add x22, x22, #EN_SIZE
    sub w23, w23, #1
    b 1b
3:  LEAVE

FN _ent_hurt
    ADR x9, _stub_hurts
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ADR x9, _stub_last
    stp x0, x2, [x9]
    str w1, [x9, #16]
    str s0, [x9, #20]
    ADR x9, _stub_refuse
    ldr w9, [x9]
    cbnz w9, 1f
    ldr s1, [x0, #EN_HEALTH]
    fsub s1, s1, s0
    str s1, [x0, #EN_HEALTH]
    mov w0, #1
    ret
1:  mov w0, #0
    ret

FN _vit_hurt_by
FN _vit_hurt_from
FN _vit_hurt
    ADR x9, _stub_vit
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w1, [x9]
    str s0, [x9, #8]
    str x2, [x9, #16]
    ADR x9, _stub_refuse
    ldr w9, [x9]
    eor w0, w9, #1
    ret

; _ent_drop(LVL*, SK*, d0, d1, d2) -> EN* item entity
FN _ent_drop
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp d0, d1, [sp, #-32]!
    str d2, [sp, #16]
    CSTR x0, "minecraft:item"
    bl _ent_find
    mov w1, w0
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    add sp, sp, #32
    ldr x0, [sp, #16]
    bl _ent_spawn
    ldr x1, [sp, #24]
    ldp q0, q1, [x1]
    stp q0, q1, [x0, #EN_STACK]
    ldp x29, x30, [sp], #32
    ret

; _ent_add_effect / _vit_effect_add: counted, the last one kept as target, id, amplifier, ticks
.zerofill __DATA,__bss,_stub_effs,32,3          ; u32 calls, pad, target, u32 id, amp, ticks, flags
FN _ent_add_effect
    ADR x9, _stub_effs
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    str x0, [x9, #8]
    stp w1, w2, [x9, #16]
    stp w3, w4, [x9, #24]
    mov w0, #1
    ret
FN _vit_effect_add
    mov x9, x1
    ldp w1, w2, [x9]
    ldp w3, w4, [x9, #8]
    b _ent_add_effect
FN _ent_heal
    ldp s1, s2, [x0, #EN_HEALTH]
    fadd s1, s1, s0
    fminnm s1, s1, s2
    str s1, [x0, #EN_HEALTH]
    ret
FN _vit_heal
    ret
FN _ent_in_rain
    mov w0, #0
    ret

FN _ent_resized
FN _ent_moved
    ret

; _ent_water_entry(EN*, w1 quiet): only entity.s's draws: 2 for the sound, 10 for each of 1 + width * 20 particles
FN _ent_water_entry
    cbnz w1, 9f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ldr s0, [x19, #EN_WIDTH]
    fmov s1, #20.0
    fmov s2, #1.0
    fmadd s0, s0, s1, s2
    fcvtps w20, s0
    mov w9, #10
    mul w20, w20, w9
    add w20, w20, #2
1:  add x0, x19, #EN_RNG
    bl _lr_int
    subs w20, w20, #1
    b.ne 1b
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
9:  ret

; _ent_fluids(EN*): only the flag, no currents: is the feet's cell water?
FN _ent_fluids
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_get
    bl _st_rec
    ldrb w9, [x0, #ST_FLUID]
    ldr w10, [x19, #EN_FLAGS]
    bic w10, w10, #EF2_INWATER
    bic w10, w10, #EF2_INLAVA
    cmp w9, #1
    b.ne 1f
    orr w10, w10, #EF2_INWATER
1:  cmp w9, #2
    b.ne 2f
    orr w10, w10, #EF2_INLAVA
2:  str w10, [x19, #EN_FLAGS]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

FN _ent_register
    ADR x9, _stub_regs
    str x1, [x9, w0, uxtw #3]
    ret

FN _item_comp_retain
    ret
FN _item_comp_release
    ret

; ray.s and player.s still name the old world; nothing here calls it.
FN _world_get_block
    mov w0, #0
    ret
FN _world_set_block
    mov w0, #0
    ret
FN _world_get_chunk
    mov x0, #0
    ret

; _stub_fill(w0 state, w1 x0, w2 y0, w3 z0, w4 x1, w5 y1, w6 z1), inclusive
FN _stub_fill
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    mov w25, w6
1:  mov w26, w20
2:  mov w27, w22
3:  ADR x0, _stub_level
    mov w1, w26
    mov w2, w21
    mov w3, w27
    mov w4, w19
    mov w5, #0
    bl _lvl_set
    add w27, w27, #1
    cmp w27, w25
    b.le 3b
    add w26, w26, #1
    cmp w26, w23
    b.le 2b
    add w21, w21, #1
    cmp w21, w24
    b.le 1b
    LEAVE

; entity.s's, without the boxes of frames and paintings: (const EN*, x1 f64 out[6])
.text
.p2align 2
.globl _ent_box
.weak_definition _ent_box
_ent_box:
    ldp s0, s1, [x0, #EN_WIDTH]
    fcvt d0, s0
    fcvt d1, s1
    fmov d2, #0.5
    fmul d0, d0, d2
    ldp d3, d4, [x0, #EN_POS]
    ldr d5, [x0, #EN_POS+16]
    fsub d6, d3, d0
    fsub d7, d5, d0
    fadd d3, d3, d0
    fadd d1, d4, d1
    fadd d5, d5, d0
    stp d6, d4, [x1]
    stp d7, d3, [x1, #16]
    stp d1, d5, [x1, #32]
    ret
