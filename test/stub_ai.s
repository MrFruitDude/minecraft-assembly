; What t_path.s and t_aicore.s need besides stub_level.s: files with expected values, and later in this file
; the entities. Included by the tests.

; _ai_load(cstr file, u64 *size) -> bytes, or NULL with a note when it is in neither place:
; build/fixtures2 (from Horizon), then build/t_path (test/path_ref.py)
FN _ai_load
    ENTER 288
    mov x19, x0
    mov x20, x1
    CSTR x21, "build/fixtures2/%s"
1:  add x0, sp, #16
    mov x1, #256
    mov x2, x21
    str x19, [sp]
    bl _snprintf
    add x0, sp, #16
    CSTR x1, "rb"
    bl _fopen
    cbnz x0, 2f
    ADR x9, ai_second
    cmp x21, x9
    mov x21, x9
    b.ne 1b
    str x19, [sp]
    CSTR x0, "  SKIP %s: not in build/fixtures2 or build/t_path\n"
    bl _printf
    mov x0, #0
    b 3f
2:  mov x22, x0
    mov x1, #0
    mov w2, #2
    bl _fseek
    mov x0, x22
    bl _ftell
    str x0, [x20]
    mov x23, x0
    mov x0, x22
    mov x1, #0
    mov w2, #0
    bl _fseek
    add x0, x23, #16
    bl _malloc
    mov x24, x0
    mov x1, #1
    mov x2, x23
    mov x3, x22
    bl _fread
    mov x0, x22
    bl _fclose
    add x9, sp, #16
    str x9, [sp]
    CSTR x0, "  %s\n"
    bl _printf
    mov x0, x24
3:  LEAVE
.section __TEXT,__const
ai_second: .asciz "build/t_path/%s"
.text

; ---------------------------------------------------------------- entities, instead of entity.s
; _stub_ens: 16 EN records of STUB_EN bytes, _stub_nen in use. _ent_in_box and _ent_hurt only.
.ifdef STUB_ENTITIES
.set STUB_EN, 1024
.zerofill __DATA,__bss,_stub_ens,16*STUB_EN,4
.zerofill __DATA,__bss,_stub_nen,4,2
.zerofill __DATA,__bss,_stub_hurt,32,3          ; u32 calls, type; f32 amount; EN* target, attacker
.globl _stub_ens, _stub_nen, _stub_hurt

; _ent_in_box(LVL*, const f64 box[6], EN **out, w3 cap) -> how many, in the order they joined
FN _ent_in_box
    ADR x4, _stub_ens
    ADR x5, _stub_nen
    ldr w5, [x5]
    mov w6, #0
    fmov s5, #0.5
1:  cbz w5, 9f
    cmp w6, w3
    b.hs 9f
    sub w5, w5, #1
    mov x7, x4
    add x4, x4, #STUB_EN
    ldr x8, [x7, #EN_LEVEL]
    cmp x8, x0
    b.ne 1b
    ldr w8, [x7, #EN_FLAGS]
    mov w9, #EF2_REMOVED
    tst w8, w9
    b.ne 1b
    ldp d0, d1, [x7, #EN_POS]
    ldr d2, [x7, #EN_POS+16]
    ldp s3, s4, [x7, #EN_WIDTH]
    fmul s3, s3, s5
    fcvt d3, s3
    fcvt d4, s4
    ldp d16, d17, [x1]
    ldp d18, d19, [x1, #16]
    ldp d20, d21, [x1, #32]
    fsub d6, d0, d3
    fcmp d6, d19
    b.ge 1b
    fadd d6, d0, d3
    fcmp d6, d16
    b.le 1b
    fcmp d1, d20
    b.ge 1b
    fadd d6, d1, d4
    fcmp d6, d17
    b.le 1b
    fsub d6, d2, d3
    fcmp d6, d21
    b.ge 1b
    fadd d6, d2, d3
    fcmp d6, d18
    b.le 1b
    str x7, [x2, w6, uxtw #3]
    add w6, w6, #1
    b 1b
9:  mov w0, w6
    ret

; _ent_hurt(EN*, w1 type, s0 amount, x2 attacker) -> 1
FN _ent_hurt
    ADR x9, _stub_hurt
    ldr w10, [x9]
    add w10, w10, #1
    stp w10, w1, [x9]
    str s0, [x9, #8]
    stp x0, x2, [x9, #16]
    mov w0, #1
    ret
.endif

; ---------------------------------------------------------------- the player's world, which ray.s links to
; (_aabb_clip does not touch it)
.ifdef STUB_WORLD
FN _world_get_block
    mov w0, #0
    ret
.data
.p2align 4
.globl _lvl_main
_lvl_main: .space 256
.text
.endif
