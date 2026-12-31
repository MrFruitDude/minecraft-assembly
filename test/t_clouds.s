; The clouds' faces against test/clouds_ref.py, a port of its own from Horizon's clouds.rs: 130 journeys of the eye over
; two made-up pictures, every face in its order, place and colours bit for bit, and a new list only when one is due.
; Then the player's own picture, and what a frame costs.
;   uv run --no-project --with numpy python3 test/clouds_ref.py     writes build/t_clouds/ref.bin
;   tools/t.sh clouds assets json font
.include "test.inc"
.include "sky.inc"

.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,skv,SK_SIZE,4
.text
FN _main
    ENTER 32
    CSTR x0, "build/t_clouds/ref.bin"
    add x1, sp, #16
    bl _rt_read_file
    mov x19, x0
    cmp x0, #0
    cset x0, ne
    CHECK "build/t_clouds/ref.bin (test/clouds_ref.py)", xzr
    cbz x19, 9f
    str x19, [sp, #16]
1:  ldp w1, w2, [x19]
    cbz w1, 7f
    ldr w20, [x19, #8]
    add x0, x19, #16
    umull x9, w1, w2
    add x19, x0, x9, lsl #2
    add x19, x19, #15
    and x19, x19, #~15
    CKCALL _clouds_set
2:  ; a case: 64 bytes in; place, colours, count, new list, faces out
    ADR x0, fpar
    ADR x1, skv
    ldp q0, q1, [x19]
    str q0, [x0, #FP_CAMX]
    str d1, [x0, #FP_CAMZ]
    ldr x4, [x19, #24]
    ldp s0, s2, [x19, #32]
    fmov w2, s2
    ldp w3, w9, [x19, #40]
    str w9, [x1, #SK_CLOUDY]
    ldr q1, [x19, #48]
    str q1, [x1, #SK_CLOUD]
    ADR x9, gen
    ldr w24, [x9]
    CKCALL _clouds_frame
    mov x21, x0
    add x19, x19, #64
    mov x1, x19
    mov x2, #CD_GPU
    bl _memcmp
    cmp w0, #0
    cset x0, eq
    CHECK "place and colours", x20
    ldp w22, w23, [x19, #80]
    ldr w25, [x21, #CD_NQUADS]
    cmp w25, w22
    cset x0, eq
    CHECK "how many faces", x25
    ldr w9, [x21, #CD_GEN]
    ADR x10, gen
    str w9, [x10]
    cmp w9, w24
    cset w9, ne
    cmp w9, w23
    cset x0, eq
    CHECK "a new list when one is due", x20
    add x19, x19, #96
    ldr x0, [x21, #CD_QUADS]
    mov x1, x19
    lsl x2, x22, #2
    cmp w25, w22
    b.ne 3f
    bl _memcmp
    cmp w0, #0
    cset x0, eq
    CHECK "faces", x20
3:  add x19, x19, x22, lsl #2
    add x19, x19, #15
    and x19, x19, #~15
    subs w20, w20, #1
    b.ne 2b
    b 1b
7:  ldr x0, [sp, #16]
    bl _free
    ; the player's own
    CKCALL _assets_open
    CKCALL _clouds_init
    cmp w0, #0
    cset x0, eq
    CHECK "the clouds.png of the installation", xzr
    ADR x9, fpar
    MOV64 x10, 0x4059000000000000   ; y = 100
    str x10, [x9, #FP_CAMY]
    ADR x9, skv
    MOV32 w10, 0x4340547b           ; 192.33
    str w10, [x9, #SK_CLOUDY]
    mov x26, #0
    mov w20, #64
    mov w25, #0
4:  add w25, w25, #1600             ; four cells on: a new list each time
    mov w0, w25
    bl time
    cmp w20, #32
    b.hi 5f
    add x26, x26, x0
5:  subs w20, w20, #1
    b.ne 4b
    lsr x26, x26, #5
    str x26, [sp, #8]
    ldr w9, [x21, #CD_NQUADS]
    str x9, [sp]
    CSTR x0, "range 128: %ld faces, a new list takes %ld ns\n"
    bl _printf
    mov w0, w25
    mov w20, #1000
    mov x26, #0
6:  mov w0, w25
    bl time
    add x26, x26, x0
    subs w20, w20, #1
    b.ne 6b
    mov x9, #1000
    udiv x26, x26, x9
    str x26, [sp]
    CSTR x0, "the same list: %ld ns\n"
    bl _printf
9:  CSTR x0, "clouds"
    bl _t_done
    LEAVE

; time(w0 tick) -> x0 ns, x21 CD
time:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _rt_time_ns
    ldr x4, [sp, #16]
    str x0, [sp, #16]
    ADR x0, fpar
    ADR x1, skv
    mov w2, #0
    mov w3, #128
    movi d0, #0
    bl _clouds_frame
    mov x21, x0
    bl _rt_time_ns
    ldr x9, [sp, #16]
    sub x0, x0, x9
    ldp x29, x30, [sp], #32
    ret
.section __DATA,__data
.p2align 2
gen: .long 0
