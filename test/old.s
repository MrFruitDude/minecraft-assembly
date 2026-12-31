; Old block ids (OB_*) for tests: see src/inc/testold.inc
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"

; _o_init(): opens the data pack. First thing in _main; keeps x0 and x1.
FN _o_init
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    cbz w0, 1f
    CSTR x0, "no data pack in build/pack"
    bl _rt_panic
1:  ldp x0, x1, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _o_state(w0 old id) -> state, _o_id(w0 state or -1) -> old id, -1 stays. Clobber x0, x16, x17.
FN _o_state
    ADR x16, _old_state
    ldrh w0, [x16, w0, uxtw #1]
    ret
FN _o_id
    tbnz w0, #31, 1f
    STFAST 16, 0, FS_OLD
    mov w0, w16
1:  ret

; _world_set_block and _world_get_block with old ids
FN _o_set
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x16, _old_state
    ldrh w3, [x16, w3, uxtw #1]
    bl _world_set_block
    bl _o_id
    ldp x29, x30, [sp], #16
    ret
FN _o_get
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _world_get_block
    bl _o_id
    ldp x29, x30, [sp], #16
    ret

; _o_fill(chunk, x1 first index, x2 count, w3 old id): writes cells straight into memory
FN _o_fill
    ADR x16, _old_state
    ldrh w3, [x16, w3, uxtw #1]
    add x0, x0, #CH_BLOCKS
    add x0, x0, x1, lsl #1
1:  cbz x2, 2f
    strh w3, [x0], #2
    sub x2, x2, #1
    b 1b
2:  ret

; _o_bytes(chunk, u8 *out): all blocks as old ids
FN _o_bytes
    add x0, x0, #CH_BLOCKS
    ADR x3, _st_fast
    ldr x3, [x3]
    MOV32 w2, WORLD_H*256
1:  ldrh w4, [x0], #2
    add x4, x3, x4, lsl #2
    ldrb w4, [x4, #FS_OLD]
    strb w4, [x1], #1
    subs w2, w2, #1
    b.ne 1b
    ret

; _o_unbytes(chunk, const u8*): the other way
FN _o_unbytes
    add x0, x0, #CH_BLOCKS
    ADR x3, _old_state
    MOV32 w2, WORLD_H*256
1:  ldrb w4, [x1], #1
    ldrh w4, [x3, w4, uxtw #1]
    strh w4, [x0], #2
    subs w2, w2, #1
    b.ne 1b
    ret

; _o_widen(chunk): turns old ids written as bytes into the first half of CH_BLOCKS into states, in place
FN _o_widen
    MOV32 x2, WORLD_H*256
    add x0, x0, #CH_BLOCKS
    ADR x3, _old_state
1:  sub x2, x2, #1
    ldrb w4, [x0, x2]
    ldrh w4, [x3, w4, uxtw #1]
    strh w4, [x0, x2, lsl #1]
    cbnz x2, 1b
    ret
