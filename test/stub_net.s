; A connection for tests: hands out the packets of _stub_in and keeps what is sent. .include it, or link
; it in place of net.s. The interface is net.s's.
; _stub_in: pointer to {u32 id, u32 len, const u8 *data}[], _stub_nin how many are left.
; _stub_out: {u32 id, u32 len, bytes, padded to 4}..., _stub_outlen bytes used, _stub_nout packets. When it
; is full it starts over. _stub_clear empties it.
.globl _stub_in, _stub_nin, _stub_out, _stub_outlen, _stub_nout, _stub_closed, _stub_tags
.zerofill __DATA,__bss,_stub_in,8,3
.zerofill __DATA,__bss,_stub_nin,8,3
.zerofill __DATA,__bss,_stub_out,0x40000,4
.zerofill __DATA,__bss,_stub_outlen,8,3
.zerofill __DATA,__bss,_stub_nout,8,3
.zerofill __DATA,__bss,_stub_closed,8,3
.zerofill __DATA,__bss,_stub_tags,8,3
.text
FN _net_poll
    ADR x9, _stub_nin
    ldr x10, [x9]
    cbz x10, 1f
    sub x10, x10, #1
    str x10, [x9]
    ADR x9, _stub_in
    ldr x10, [x9]
    ldp w11, w12, [x10]
    ldr x13, [x10, #8]
    add x10, x10, #16
    str x10, [x9]
    str w11, [x0]
    str x13, [x1]
    str x12, [x2]
    mov w0, #1
    ret
1:  mov w0, #0
    ret
FN _net_send
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, _stub_outlen
    ldr x10, [x9]
    add x11, x10, x2
    mov x12, #0x3fff0
    cmp x11, x12
    b.lo 1f
    mov x10, #0
1:  add x11, x10, x2
    add x11, x11, #8 + 3
    and x11, x11, #~3
    str x11, [x9]
    ADR x12, _stub_out
    add x12, x12, x10
    stp w0, w2, [x12]
    ADR x9, _stub_nout
    ldr x10, [x9]
    add x10, x10, #1
    str x10, [x9]
    add x0, x12, #8
    bl _memcpy
    mov w0, #0
    ldp x29, x30, [sp], #16
    ret
; _stub_clear()
FN _stub_clear
    ADR x9, _stub_outlen
    str xzr, [x9]
    ADR x9, _stub_nout
    str xzr, [x9]
    ret
FN _net_state
    ADR x9, _stub_closed
    ldr x9, [x9]
    cmp x9, #0
    mov w9, #4
    cinc w0, w9, ne
    ret
FN _net_error
    CSTR x0, "stub closed"
    ret
FN _net_tags_apply
    ADR x9, _stub_tags
    ldr x10, [x9]
    add x10, x10, #1
    str x10, [x9]
    mov w0, #0
    ret
