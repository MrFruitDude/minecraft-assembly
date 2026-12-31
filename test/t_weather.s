; Rain, snow and what they do (src/weather.s) in a world made of hash numbers: carries out the calls in
; build/t_weather/cases.bin and writes what came of them to build/t_weather/made.bin. test/weather_ref.py makes the
; first and checks the second against its own reading of Horizon:
;   sh test/weather.sh
; Without the file there is nothing to do.
.include "test.inc"
.include "parity.inc"
.include "blk.inc"
; a call
.set C_OP, 0                        ; 0 _wx_kind, 1 _wx_rain_at, 2 _wx_chunk, 3 _wx_tick, 4 _wx_columns
.set C_SALT, 4                      ; another one is another world
.set C_A, 8                         ; i32[3]
.set C_RADIUS, 20
.set C_PARTS, 24
.set C_DIM, 28                      ; and the flags of the level
.set C_RAIN, 36
.set C_PARTIAL, 40
.set C_LEVEL, 44
.set C_TIME, 48
.set C_SEED, 56
.set C_EYE, 64                      ; f64[3]
.set C_VPON, 88
.set C_BASE, 92                     ; height of the ground, give or take 16
.set C_VPM, 96
.set C_LEN, 160
.zerofill __DATA,__bss,head,64*4+16*4,3
.zerofill __DATA,__bss,cmd,C_LEN,3
.zerofill __DATA,__bss,log,65536,3
.zerofill __DATA,__bss,logat,8,3
.zerofill __DATA,__bss,files,16,3
.zerofill __DATA,__bss,chunk,64,3
.zerofill __DATA,__bss,lcg,4,2
.zerofill __DATA,__common,_lvl_main,LVL_SIZE,4
.globl _lvl_main
.zerofill __DATA,__common,_rm_active,4,2      ; a server's world when bit 1 of the salt is set: sea at -63
.zerofill __DATA,__common,_play_me,512,4
.globl _rm_active, _play_me
.set PM_SEALEVEL, 284
.zerofill __DATA,__common,_bx,BX_SIZE,4
.globl _bx
.section __DATA,__data
.p2align 3
.globl _spawn_biome_fn
_spawn_biome_fn: .quad biome
.text
.p2align 2

; hash(w1, w2, w3) -> w0. Leaf, x9-x11
hash:
    ADR x9, cmd
    ldr w0, [x9, #C_SALT]
    MOV32 w10, 0x9e3779b1
    madd w0, w1, w10, w0
    MOV32 w10, 0x85ebca77
    madd w0, w2, w10, w0
    MOV32 w10, 0xc2b2ae3d
    madd w0, w3, w10, w0
    eor w0, w0, w0, lsr #15
    MOV32 w10, 0x2c1b3c6d
    mul w0, w0, w10
    eor w0, w0, w0, lsr #12
    ret
; put(x9): one more number for the log. Keeps all but x16, x17
put:
    ADR x16, logat
    ldr x17, [x16]
    str x9, [x17], #8
    str x17, [x16]
    ret

FN _lvl_loaded                      ; (LVL*, x, z): 7 chunks of 8
    str x30, [sp, #-16]!
    asr w1, w1, #4
    asr w3, w2, #4
    mov w2, #7777
    bl hash
    tst w0, #7
    cset w0, ne
    ldr x30, [sp], #16
    ret
FN _lvl_height                      ; (LVL*, x, z)
    str x30, [sp, #-16]!
    mov w3, w2
    mov w2, #9999
    bl hash
    and w0, w0, #31
    ldr w9, [x9, #C_BASE]
    add w0, w0, w9
    sub w0, w0, #16
    mov w9, #-64
    cmp w0, w9
    csel w0, w0, w9, gt
    mov w9, #320
    cmp w0, w9
    csel w0, w0, w9, lt
    ldr x30, [sp], #16
    ret
FN _lvl_light                       ; half of all places see the sky
    str x30, [sp, #-16]!
    mov w9, #0x55 %% eor w1, w1, w9
    bl hash
    ubfx w9, w0, #8, #1
    neg w9, w9
    and w9, w9, #0xf0
    orr w0, w0, w9
    and w0, w0, #255
    ldr x30, [sp], #16
    ret
FN _lvl_get
    str x30, [sp, #-16]!
    bl hash
    and w0, w0, #63
    ADR x9, head
    ldr w0, [x9, w0, uxtw #2]
    ldr x30, [sp], #16
    ret
biome:
    str x30, [sp, #-16]!
    mov w9, #0x3300 %% eor w1, w1, w9
    bl hash
    and w0, w0, #15
    ADR x9, head
    add x9, x9, #256
    ldr w0, [x9, w0, uxtw #2]
    ldr x30, [sp], #16
    ret
FN _lvl_random_pos
    ADR x9, lcg
    ldr w0, [x9]
    mov w10, #3
    MOV32 w11, 1013904223
    madd w0, w0, w10, w11
    str w0, [x9]
    asr w0, w0, #2
    ret
FN _bx_survive                      ; (P, w1 state): by place, if the level is where it ought to be
    str x30, [sp, #-16]!
    ADR x9, _bx
    ldr x9, [x9, #BX_LVL]
    ADR x10, _lvl_main
    cmp x9, x10
    b.ne 1f
    mov x12, x0
    mov w13, w1
    UNP x12
    add w1, w1, w13
    bl hash
    ubfx w0, w0, #5, #1
1:  ldr x30, [sp], #16
    ret
FN _blk_precip
    str x30, [sp, #-16]!
.irp r, 1, 2, 3, 4, 5
    sxtw x9, w\r
    bl put
.endr
    ldr x30, [sp], #16
    ret
FN _pt_top                          ; (w0 state, d0, d1)
    fmov d2, #0.25
    fmul d0, d0, d2
    fmov d2, #0.5
    fmul d1, d1, d2
    fadd d0, d0, d1
    and w0, w0, #3
    scvtf d1, w0
    fmov d2, #0.125
    fmul d1, d1, d2
    fadd d0, d0, d1
    ret
FN _pt_add
    str x30, [sp, #-16]!
    mov w9, w0
    bl put
    mov x9, x1
    bl put
.irp r, 0, 1, 2, 3, 4, 5
    fmov x9, d\r
    bl put
.endr
    ldr x30, [sp], #16
    ret
FN _se_rain
    str x30, [sp, #-16]!
    mov x9, #-1
    bl put
    ldr x9, [x0]
    bl put
.irp r, 1, 2, 3, 4, 5
    sxtw x9, w\r
    bl put
.endr
    ldr x30, [sp], #16
    ret
FN _pt_type                         ; the number in the registry
    ret
FN _cl_opt_i
    ADR x9, cmd
    ldrb w10, [x0]
    ldr w0, [x9, #C_RADIUS]
    cmp w10, #'w'
    b.eq 1f
    ldr w0, [x9, #C_PARTS]
1:  ret
FN _assets_read
    mov x0, #0
    ret
FN _png_decode
    mov x0, #0
    ret
FN _gfx_set_weather
    ret

FN _main
    ENTER 32
    CSTR x0, "build/t_weather/cases.bin"
    CSTR x1, "rb"
    bl _fopen
    ADR x9, files
    str x0, [x9]
    cbz x0, 8f
    CSTR x0, "build/t_weather/made.bin"
    CSTR x1, "wb"
    bl _fopen
    ADR x9, files
    str x0, [x9, #8]
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    bl _jm_init
    ADR x0, head
    mov w1, #320
    bl get
    CKCALL _wx_reload
    ADR x9, _lvl_chunk_fn
    ldr x9, [x9]
    ADR x10, _wx_chunk
    cmp x9, x10
    cset w0, eq
    CHECK "chunk function", x9
    ADR x19, _lvl_main
    ADR x20, cmd
    mov w21, #0                     ; the salt so far
1:  mov x0, x20
    mov w1, #C_LEN
    bl get
    cbz w0, 7f
    ldr w9, [x20, #C_SALT]
    cmp w9, w21
    b.eq 2f
    mov w21, w9
    ubfx w9, w9, #1, #1
    ADR x10, _rm_active
    str w9, [x10]
    mov w9, #-63
    ADR x10, _play_me
    str w9, [x10, #PM_SEALEVEL]
    CKCALL _wx_leave
2:  ADR x9, logat
    ADR x10, log
    str x10, [x9]
    mov w9, #-64
    mov w10, #384
    stp w9, w10, [x19, #LVL_MINY]
    ldp w9, w10, [x20, #C_DIM]
    str w9, [x19, #LVL_DIM]
    str w10, [x19, #LVL_FLAGS]
    ldr w9, [x20, #C_RAIN]
    str w9, [x19, #LVL_RAIN]
    ldr x9, [x20, #C_TIME]
    str x9, [x19, #LVL_TIME]
    add x0, x19, #LVL_RNG
    ldr x1, [x20, #C_SEED]
    ADR x9, lcg
    str w1, [x9]
    bl _lr_seed
    mov x0, x19
    ldp w1, w2, [x20, #C_A]
    ldr w3, [x20, #C_A+8]
    ldr w22, [x20, #C_OP]
    cmp w22, #1
    b.lo 20f
    b.eq 21f
    cmp w22, #3
    b.lo 22f
    b.eq 23f
    ; the columns
    add x1, x20, #C_EYE
    ldr x2, [x20, #C_TIME]
    ldr w3, [x20, #C_RADIUS]
    add x4, x20, #C_VPM
    ldr w9, [x20, #C_VPON]
    cmp w9, #0
    csel x4, x4, xzr, ne
    ADR x5, log
    add x5, x5, #8
    ldp s0, s1, [x20, #C_PARTIAL]
    CKCALL _wx_columns
    ADR x9, log
    str x0, [x9]
    mov w10, #48
    umull x10, w0, w10
    add x10, x10, #8
    add x9, x9, x10
    ADR x10, logat
    str x9, [x10]
    b 5f
20: CKCALL _wx_kind
    b 4f
21: CKCALL _wx_rain_at
4:  mov w9, w0
    bl put
    b 5f
22: mov w9, w3
    ADR x3, chunk
    stp w1, w2, [x3, #CH_X]
    mov x1, x3
    mov w2, w9
    CKCALL _wx_chunk
    ldr x9, [x19, #LVL_RNG]
    bl put
    b 5f
23: add x1, x20, #C_EYE
    CKCALL _wx_tick
5:  ADR x9, logat                   ; its length and what it left
    ldr x9, [x9]
    ADR x10, log
    sub x9, x9, x10
    str x9, [sp]
    mov x0, sp
    mov x1, #8
    bl send
    ADR x0, log
    ldr x1, [sp]
    bl send
    b 1b
7:  ADR x9, files
    ldr x0, [x9, #8]
    bl _fclose
8:  CSTR x0, "weather"
    bl _t_done
    LEAVE
get:                                ; (to, w1 bytes) -> w0 1 there were as many
    mov w2, w1
    mov x1, #1
    ADR x9, files
    ldr x3, [x9]
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x2, [sp, #16]
    bl _fread
    ldr x2, [sp, #16]
    cmp x0, x2
    cset w0, eq
    ldp x29, x30, [sp], #32
    ret
send:                               ; (from, x1 bytes)
    mov x2, x1
    mov x1, #1
    ADR x9, files
    ldr x3, [x9, #8]
    b _fwrite
