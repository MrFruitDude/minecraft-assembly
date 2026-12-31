; The tiles of model.s as textures. Without resource packs the way of old, _gfx_set_tiles. With them every tile gets
; the mip levels of the game's MipmapGenerator (mip.s) down to 1x1, made on several threads.
.include "macros.inc"
.include "mip.inc"

.set MAX_THREADS, 8
.set SC_NPROCESSORS_ONLN, 58
.set STACK_BYTES, 0x80000

; The work of one upload
.zerofill __DATA,__bss,tw_next,4,2              ; the next tile, over all three arrays
.zerofill __DATA,__bss,tw_n,16,2                ; u32[3] layers
.zerofill __DATA,__bss,tw_side,16,2             ; u32[3]
.zerofill __DATA,__bss,tw_lock,64,3             ; pthread_mutex_t, for the texture
.zerofill __DATA,__bss,tw_buf,8,3               ; what _tiles_update needs, 16 * side * side bytes
.zerofill __DATA,__bss,tw_threads,(8 * MAX_THREADS),3
.text
.p2align 2

; _tiles_upload() -> w0 0, or -1 when the graphics card has no room: the textures of all tiles, after _model_init.
; Main thread, between two frames
FN _tiles_upload
    ENTER 64
    ADR x19, tw_n
    mov x0, x19
    bl _model_tiles
    ADR x20, tw_side
    mov w21, #0
1:  mov w0, w21
    bl _model_tile_side
    str w0, [x20, w21, uxtw #2]
    add w21, w21, #1
    cmp w21, #3
    b.lo 1b
    ADR x9, tw_buf
    ldr x0, [x9]
    str xzr, [x9]
    bl _free
    bl _rp_active
    cbnz w0, 5f

    mov w21, #0                     ; as without packs
2:  ldr w22, [x19, w21, uxtw #2]
    cbz w22, 3f
    ldr w9, [x20, w21, uxtw #2]
    mul w9, w9, w9
    umull x0, w9, w22
    lsl x0, x0, #2
    bl _rt_alloc
    mov x23, x0
    mov w0, w21
    mov x1, x23
    bl _model_tile_rgba
    mov w0, w21
    mov x1, x23
    mov w2, w22
    bl _gfx_set_tiles
    mov x0, x23
    bl _rt_free
3:  add w21, w21, #1
    cmp w21, #3
    b.lo 2b
    mov w0, #0
    LEAVE

5:  bl _mip_open
    mov w21, #0
    mov w23, #0                     ; the largest side
6:  mov w0, w21
    ldr w1, [x20, w21, uxtw #2]
    cmp w1, w23
    csel w23, w1, w23, hi
    ldr w2, [x19, w21, uxtw #2]
    bl _gfx_tiles_new
    cbnz w0, 8f
    add w21, w21, #1
    cmp w21, #3
    b.lo 6b
    mul w9, w23, w23
    lsl x0, x9, #4
    bl _rt_alloc
    ADR x9, tw_buf
    str x0, [x9]
    ADR x9, tw_next
    str wzr, [x9]
    ADR x0, tw_lock
    mov x1, #0
    bl _pthread_mutex_init
    mov x0, sp
    bl _pthread_attr_init
    mov x0, sp
    mov x1, #STACK_BYTES
    bl _pthread_attr_setstacksize
    mov w0, #SC_NPROCESSORS_ONLN
    bl _sysconf
    sub w22, w0, #1                 ; besides this one
    mov w9, #MAX_THREADS
    cmp w22, w9
    csel w22, w22, w9, lt
    ADR x24, tw_threads
    mov w21, #0
7:  cmp w21, w22
    b.ge 71f
    add x0, x24, w21, uxtw #3
    mov x1, sp
    ADR x2, worker
    mov x3, #0
    bl _pthread_create
    cbnz w0, 71f                    ; fewer do as well
    add w21, w21, #1
    b 7b
71: mov x0, sp
    bl _pthread_attr_destroy
    mov x0, #0
    bl worker
72: cbz w21, 73f
    sub w21, w21, #1
    ldr x0, [x24, w21, uxtw #3]
    mov x1, #0
    bl _pthread_join
    b 72b
73: ADR x0, tw_lock
    bl _pthread_mutex_destroy
    bl _gfx_tiles_swap
    mov w0, #0
    LEAVE
8:  mov w21, #0                     ; no room: the arrays made so far go away again, the old ones stay
81: mov w0, w21
    mov w1, #1
    mov w2, #0
    bl _gfx_tiles_new
    add w21, w21, #1
    cmp w21, #3
    b.lo 81b
    mov w0, #-1
    LEAVE

; worker(): takes tiles until none is left
.p2align 2
worker:
    ENTER 16
    bl _objc_autoreleasePoolPush
    mov x27, x0
    ADR x9, tw_side
    ldp w10, w11, [x9]
    ldr w12, [x9, #8]
    cmp w10, w11
    csel w10, w10, w11, hi
    cmp w10, w12
    csel w10, w10, w12, hi
    mul w19, w10, w10               ; texels of the largest
    mov w9, #15                     ; 4 the picture, 16/3 its levels, 5 scratch
    umull x0, w19, w9
    bl _rt_alloc
    mov x20, x0
    add x21, x20, w19, uxtw #2      ; the levels
    mov w9, #10
    umaddl x22, w19, w9, x20        ; scratch
1:  ADR x9, tw_next
    mov w10, #1
    ldaddal w10, w23, [x9]
    ADR x9, tw_n
    mov w24, #0                     ; the array
2:  ldr w10, [x9, w24, uxtw #2]
    cmp w23, w10
    b.lo 3f
    sub w23, w23, w10
    add w24, w24, #1
    cmp w24, #3
    b.lo 2b
    b 7f
3:  orr w25, w23, w24, lsl #14
    mov w0, w25
    mov x1, x20
    bl _model_tile_draw
    mov w0, w25
    mov x1, sp
    bl _model_tile_mips
    ADR x9, tw_side
    ldr w26, [x9, w24, uxtw #2]
    mov x0, x20
    mov w1, w26
    mov x2, sp
    mov x3, x21
    mov x4, x22
    bl _mip_chain
    ADR x0, tw_lock
    bl _pthread_mutex_lock
    mov w0, w24
    mov w1, w23
    mov x2, x21
    mov w3, w26
    bl _gfx_tile_put
    ADR x0, tw_lock
    bl _pthread_mutex_unlock
    b 1b
7:  mov x0, x20
    bl _rt_free
    mov x0, x27
    bl _objc_autoreleasePoolPop
    mov x0, #0
    LEAVE

; _tiles_update(ctx, w1 tile id, x2 const u8 *rgba, w3 side): a new picture of an animated tile, for _model_animate
FN _tiles_update
    ENTER 16
    ADR x9, tw_buf
    ldr x20, [x9]
    cbnz x20, 1f
    bl _gfx_tile_update
    LEAVE
1:  mov w19, w1
    mov x21, x2
    mov w22, w3
    mov w0, w1
    mov x1, sp
    bl _model_tile_mips
    mul w9, w22, w22
    mov w10, #11
    umaddl x4, w9, w10, x20         ; scratch behind the levels
    mov x0, x21
    mov w1, w22
    mov x2, sp
    mov x3, x20
    bl _mip_chain
    ubfx w0, w19, #14, #2
    and w1, w19, #0x3fff
    mov x2, x20
    mov w3, w22
    bl _gfx_tile_put
    LEAVE
