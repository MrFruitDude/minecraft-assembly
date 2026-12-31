; Tests src/skin.s against test/skin_mock.py on 127.0.0.1. sh build/t_skin.sh, or:
;   rm -f build/t_skin/port; python3 -I test/skin_mock.py build/t_skin & (wait for build/t_skin/port)
;   ASFLAGS="-Wa,-defsym,TEST_ENDPOINTS=1 -I build/t_skin" tools/t.sh skin http json nbt netcrypt rng assets
.include "test.inc"
.include "parity.inc"
.set SO_SKIN, 0
.set SO_SKINID, 8
.set SO_DEF, 12
.set SO_SLIM, 16
.set SO_CAPEID, 20
.set SO_CAPE, 24
.set NV_SIZE, 48
; CA: skin_mock.py case()
.set CA_HOW, 40
.set CA_KIND, 44
.set CA_LEN, 48
.set CA_DEF, 52
.set CA_UUID, 56
.set CA_SLIM, 72
.set CA_HASSKIN, 76
.set CA_HASCAPE, 80
.set CA_SKIN, 88
.set CA_CAPE, CA_SKIN+16384
.set CA_DATA, CA_CAPE+16384
.set HOW_PLAYER, 0
.set HOW_OWN, 1
.set HOW_HEAD, 2
.set HOW_WIRE, 3
.set HOW_KEPT, 4
.globl _play_info, _item_comp_get, _nb_comp_find, _reg_find, _font_widths
.zerofill __DATA,__bss,fake_pi,160,3
.zerofill __DATA,__bss,fake_nv,8,3
.zerofill __DATA,__bss,fake_wire,16,3
.zerofill __DATA,__bss,_font_widths,1024,3
.zerofill __DATA,__bss,so,32,3
.zerofill __DATA,__bss,file,8192*1024,4
.section __TEXT,__const
vectors: .include "vectors.inc"
vectors_end:
.text
.p2align 2
; the list has one entry, that of the case, while fake_pi+8 is set
_play_info:
    ADR x9, fake_pi
    ldp x10, x11, [x9, #8]
    ldp x12, x13, [x0]
    cmp x10, x12
    ccmp x11, x13, #0, eq
    csel x0, x9, xzr, eq
    ret
_item_comp_get:
    ADR x9, fake_nv
    ldr x1, [x9]
    cbz x1, 1f
    mov x0, x2
    mov x2, #NV_SIZE
    str x30, [sp, #-16]!
    bl _memcpy
    ldr x30, [sp], #16
    mov w0, #10
    ret
1:  mov w0, #0
    ret
_nb_comp_find:
    ADR x9, fake_wire
    ldp x10, x11, [x9]
    stp x10, x11, [x2]
    mov w0, w1
    cmp w0, #61                     ; what _reg_find said
    cset w0, eq
    ret
_reg_find:
    mov w0, #61
    ret
; the game's pictures: one
read_one:
    ENTER
    mov x19, x1
    CSTR x1, "assets/minecraft/textures/entity/x.png"
    bl _strcmp
    cbnz w0, 1f
    CSTR x0, "build/t_skin/patch.png"
    ADR x1, file+4096*1024
    MOV32 x2, 1048576
    bl slurp
    mov x20, x0
    str x0, [x19]
    bl _rt_alloc
    ADR x1, file+4096*1024
    mov x2, x20
    bl _memcpy
    LEAVE
1:  mov x0, #0
    LEAVE
; slurp(path, to, room) -> bytes
slurp:
    ENTER
    mov x19, x1
    mov x20, x2
    CSTR x1, "rb"
    bl _fopen
    mov x21, #0
    cbz x0, 1f
    mov x22, x0
    mov x0, x19
    mov x1, #1
    mov x2, x20
    mov x3, x22
    bl _fread
    mov x21, x0
    mov x0, x22
    bl _fclose
1:  mov x0, x21
    LEAVE

; ask(x19 CA*): fills so
ask:
    ENTER NV_SIZE
    MOV32 x9, CA_DATA
    add x9, x19, x9
    ldr w10, [x19, #CA_LEN]
    ldr w11, [x19, #CA_HOW]
    ADR x12, fake_pi
    stp xzr, xzr, [x12, #8]
    ADR x13, fake_nv
    str xzr, [x13]
    cmp w11, #HOW_WIRE
    b.eq 3f
    cmp w11, #HOW_HEAD
    b.eq 2f
    ldp x14, x15, [x19, #CA_UUID]
    cmp w11, #HOW_KEPT
    b.eq 1f
    stp x14, x15, [x12, #8]
    cmp w10, #0
    csel x9, x9, xzr, ne
    stp x9, x10, [x12, #112]
1:  add x0, x19, #CA_UUID
    cmp w11, #HOW_OWN
    cset w1, eq
    ADR x2, so
    CKCALL _skin_player
    LEAVE
2:  add x10, x9, x10                ; NV
    stp x9, x10, [sp]
    ldr w11, [x19, #CA_KIND]
    ldr w10, [x19, #CA_LEN]
    stp w11, w10, [sp, #16]
    stp xzr, xzr, [sp, #24]
    str xzr, [sp, #40]
    mov x0, sp
    str x0, [x13]
    ADR x0, fake_pi                 ; an SK with SK_COMP
    ADR x1, so
    CKCALL _skin_head_item
    LEAVE
3:  add x10, x9, x10
    ADR x12, fake_wire
    stp x9, x10, [x12]
    ADR x0, fake_pi
    mov x9, #1
    str x9, [x0, #SK_COMP]
    ADR x1, so
    CKCALL _skin_head_item
    LEAVE

; right(x19 CA*) -> w0 1 when so is what the case wants
right:
    ENTER
    ADR x20, so
    ldr w9, [x20, #SO_DEF]
    ldr w10, [x19, #CA_DEF]
    cmp w9, w10
    b.ne 8f
    ldr w9, [x20, #SO_SLIM]
    ldr w10, [x19, #CA_SLIM]
    cmp w9, w10
    b.ne 8f
.irp k, SKIN, CAPE
    ldr x0, [x20, #SO_\k]
    ldr w10, [x19, #CA_HAS\k]
    cmp x0, #0
    cset w9, ne
    cmp w9, w10
    b.ne 8f
    cbz x0, 1f
    ldr w9, [x20, #SO_\k\()ID]
    cbz w9, 8f
.ifc \k, SKIN
    add x1, x19, #CA_SKIN
.else
    MOV32 x9, CA_CAPE
    add x1, x19, x9
.endif
    mov x2, #16384
    bl _memcmp
    cbnz w0, 8f
1:
.endr
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

.macro EACH
    ADR x19, file
    ldr w22, [x19]
    add x19, x19, #16
    mov w21, #0
.endm
.macro NEXT l
    ldr w9, [x19, #CA_LEN]
    add w9, w9, #15
    and w9, w9, #~15
    MOV32 x10, CA_DATA
    add x19, x19, x10
    add x19, x19, x9
    add w21, w21, #1
    cmp w21, w22
    b.lo \l
.endm
each_ask:
    ENTER
    EACH
1:  bl ask
    NEXT 1b
    LEAVE

; gets(x0 path) -> w0 1 when the mock says "ok"; prints anything else
gets:
    ENTER 288
    ADR x9, _skin_test_port
    ldr x9, [x9]
    stp x9, x0, [sp]
    add x0, sp, #64
    mov x1, #200
    CSTR x2, "http://127.0.0.1:%ld%s"
    bl _snprintf
    CSTR x0, "GET"
    add x1, sp, #64
    mov x2, #0
    mov x3, #0
    mov x4, #0
    mov x5, #0
    add x6, sp, #32
    bl _http_send
    cbnz w0, 8f
    ldr x19, [sp, #40]
    mov x0, x19
    CSTR x1, "ok"
    bl _strcmp
    cbz w0, 9f
    mov x0, x19
    bl _puts
8:  mov w0, #0
    LEAVE
9:  mov w0, #1
    LEAVE

FN _main
    ENTER 64
    ADR x19, vectors                ; names of pictures
1:  mov x0, x19
    add x1, sp, #0
    CKCALL _skin_hash
    mov x0, sp
    add x1, x19, #80
    mov x2, #20
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "name of a picture", x19
    add x19, x19, #100
    ADR x9, vectors_end
    cmp x19, x9
    b.lo 1b

    CSTR x0, "build/t_skin/cases.bin"
    ADR x1, file
    MOV32 x2, 4194304
    bl slurp
    cmp x0, #100
    cset w0, hi
    CHECK "cases there", #0

    CKCALL _skin_frame              ; before _skin_init: defaults, and nothing is asked for
    EACH
2:  bl ask
    ADR x9, so
    ldr x10, [x9, #SO_SKIN]
    ldr x11, [x9, #SO_CAPE]
    orr x10, x10, x11
    cmp x10, #0
    cset w0, eq
    CHECK "default before the start", x21
    NEXT 2b
    CKCALL _skin_busy
    cmp w0, #0
    cset w0, eq
    CHECK "nothing asked for before the start", #0

    CSTR x0, "build/t_skin/port"
    add x1, sp, #0
    mov x2, #15
    stp xzr, xzr, [sp]
    bl slurp
    mov x0, sp
    bl _atoi
    sxtw x0, w0
    ADR x9, _skin_test_port
    str x0, [x9]
    ADR x9, _skin_test_retry        ; nothing is tried again until it is said below
    MOV64 x10, 1000000000000
    str x10, [x9]

    ADR x9, _skin_test_read
    ADR x10, read_one
    str x10, [x9]
    CKCALL _skin_init
    CSTR x0, "build/t_skin/account.json"
    ADR x1, file+6144*1024
    MOV32 x2, 65536
    bl slurp
    mov x1, x0
    ADR x0, file+6144*1024
    CKCALL _skin_account_post       ; the first _skin_frame takes it in
    EACH                            ; who left the list
3:  ldr w9, [x19, #CA_HOW]
    cmp w9, #HOW_KEPT
    b.ne 4f
    ADR x0, fake_pi
    ldp x9, x10, [x19, #CA_UUID]
    stp x9, x10, [x0, #8]
    MOV32 x9, CA_DATA
    add x9, x19, x9
    ldr w10, [x19, #CA_LEN]
    stp x9, x10, [x0, #112]
    CKCALL _skin_keep
4:  NEXT 3b

    mov w25, #0                     ; the longest frame
    mov w26, #400
5:  bl _rt_time_ns
    mov x27, x0
    CKCALL _skin_frame
    bl each_ask
    bl _rt_time_ns
    sub x0, x0, x27
    cmp x0, x25
    csel x25, x0, x25, hi
    mov w0, #5000
    bl _usleep
    subs w26, w26, #1
    b.ne 5b
    CKCALL _skin_busy
    cmp w0, #0
    cset w0, eq
    CHECK "all answered after 2 s", #0
    str x25, [sp]
    CSTR x0, "longest frame %ld ns, all cases asked for each\n"
    bl _printf

    CKCALL _skin_frame
    EACH
6:  bl ask
    bl right
    add w9, w21, #1
    cmp w9, w22                     ; the last one failed at first
    b.ne 61f
    eor w0, w0, #1
61: mov x1, x19
    mov x2, x21
    bl _t_check
    NEXT 6b

    EACH                            ; a failure is tried again after a while
71: add w9, w21, #1
    cmp w9, w22
    b.ne 72f
    bl _skin_test_forget
    mov w23, #100
73: CKCALL _skin_frame
    bl ask
    mov w0, #5000
    bl _usleep
    subs w23, w23, #1
    b.ne 73b
    bl ask
    bl right
    CHECK "tried again and there", #0
72: NEXT 71b
    CSTR x0, "/mock/check"
    bl gets
    CHECK "the mock saw what it should and nothing else", #0

    CKCALL _skin_reset
    EACH
8:  ldr w9, [x19, #CA_HOW]
    cmp w9, #HOW_KEPT
    b.ne 81f
    bl ask
    ADR x9, so
    ldr x9, [x9]
    cmp x9, #0
    cset w0, eq
    CHECK "forgotten with the server", #0
81: NEXT 8b
    CSTR x0, "/mock/quit"
    bl gets
    CSTR x0, "skin"
    bl _t_done
    LEAVE
