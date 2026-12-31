; Decoration: what features and placement modifiers are made of. Int, float and height providers, block
; predicates, rule tests, block state providers, block sets. Interface in docs/PARITY-features.md.
; Horizon: worldgen/value_provider.rs, height_provider.rs, anchor.rs, weighted.rs, block_predicate.rs,
; rule_test.rs, state_provider.rs, state_provider/noise.rs.
.include "featpriv.inc"

; ---------------------------------------------------------------------------------------------------
; Random: additions to _wr_* (WorldgenRandom over Xoroshiro)
; ---------------------------------------------------------------------------------------------------

; _dk_bound(x0 XR*, w1 bound) -> w0: as _wr_bound, but promises to keep x1-x8, x16 and x17.
FN _dk_bound
    cmp w1, #0
    b.le 3f
    sub w13, w1, #1
    tst w1, w13
    b.eq 2f
1:  XRN x12, x0
    lsr x12, x12, #33
    udiv w14, w12, w1
    msub w14, w14, w1, w12
    sub w15, w12, w14
    adds w15, w15, w13
    b.mi 1b
    mov w0, w14
    ret
2:  XRN x12, x0
    lsr x12, x12, #33
    umull x12, w12, w1
    lsr x0, x12, #31
    ret
3:  mov w0, #0
    ret

; _wr_between(x0 XR*, w1 min, w2 max) -> w0, both ends included
FN _wr_between
    mov x17, x30
    mov w15, w1
    sub w1, w2, w1
    add w1, w1, #1
    mov w2, w15
    bl _dk_bound
    add w0, w0, w2
    ret x17

; _wr_int(XR*) -> w0: next_int, 32 bits
FN _wr_int
    XRN x12, x0
    lsr x0, x12, #32
    ret

; _wr_bool(XR*) -> w0: the top bit
FN _wr_bool
    XRN x12, x0
    lsr x0, x12, #63
    ret

; _wr_reseed(XR*, i64 seed): set_seed. A pending gaussian stays, unlike in _xr_seed.
FN _wr_reseed
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldp x2, x3, [x0, #XR_G]
    bl _xr_seed                     ; keeps x0 and x2-x8
    stp x2, x3, [x0, #XR_G]
    ldp x29, x30, [sp], #16
    ret

; _wr_gauss(XR*) -> d0: marsaglia_polar over nextDouble, two values at a time
FN _wr_gauss
    ldr x9, [x0, #XR_HASG]
    cbz x9, 1f
    ldr d0, [x0, #XR_G]
    str xzr, [x0, #XR_HASG]
    ret
1:  stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp d8, d9, [sp, #16]
    stp d10, d11, [sp, #32]
    str x19, [sp, #48]
    mov x19, x0
2:  mov x0, x19
    bl _wr_double
    fmov d1, #2.0
    fmov d2, #1.0
    fmul d0, d0, d1
    fsub d8, d0, d2
    mov x0, x19
    bl _wr_double
    fmov d1, #2.0
    fmov d2, #1.0
    fmul d0, d0, d1
    fsub d9, d0, d2
    fmul d0, d8, d8
    fmul d1, d9, d9
    fadd d10, d0, d1
    fcmp d10, d2
    b.ge 2b
    fcmp d10, #0.0
    b.eq 2b
    fmov d0, d10
    bl _rng_log
    fmov d1, #-2.0
    fmul d0, d0, d1
    fdiv d0, d0, d10
    fsqrt d1, d0
    fmul d2, d9, d1
    str d2, [x19, #XR_G]
    mov x9, #1
    str x9, [x19, #XR_HASG]
    fmul d0, d8, d1
    ldp d8, d9, [sp, #16]
    ldp d10, d11, [sp, #32]
    ldr x19, [sp, #48]
    ldp x29, x30, [sp], #64
    ret

; _dc_shuffle(XR*, x1 array, w2 count, w3 bytes per entry, a multiple of 4 up to 16): Util.shuffle,
; swaps entry i-1 with one of the first i, for i from the count down to 2
FN _dc_shuffle
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x4, x1
    mov x5, x0
1:  cmp w2, #1
    b.le 9f
    mov x0, x5
    mov w1, w2
    bl _dk_bound
    sub w2, w2, #1
    umaddl x6, w0, w3, x4
    umaddl x7, w2, w3, x4
    mov w8, w3
2:  ldr w9, [x6]
    ldr w10, [x7]
    str w10, [x6], #4
    str w9, [x7], #4
    subs w8, w8, #4
    b.ne 2b
    b 1b
9:  ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------------------------------------------
; Memory and types at init
; ---------------------------------------------------------------------------------------------------

; _fc_alloc(DD*, x1 bytes) -> zeroed memory, 16-aligned, for the life of the world
FN _fc_alloc
    add x1, x1, #15
    and x1, x1, #~15
    ldp x9, x10, [x0, #DD_BLOCK]
    ldr x11, [x0, #DD_MEM]
    add x11, x11, x1
    str x11, [x0, #DD_MEM]
    subs x10, x10, x1
    b.lo 1f
    add x11, x9, x1
    stp x11, x10, [x0, #DD_BLOCK]
    mov x0, x9
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    mov x9, #0x8000
    cmp x1, #0x1000
    b.lo 2f
    ; large ones get a block of their own
    mov x0, #1
    bl _wa_calloc
    cbz x0, 3f
    ldp x29, x30, [sp], #32
    ret
2:  mov x0, #1
    mov x1, x9
    bl _wa_calloc
    cbz x0, 3f
    ldp x9, x1, [sp, #16]
    mov x10, #0x8000
    stp x0, x10, [x9, #DD_BLOCK]
    ldr x11, [x9, #DD_MEM]
    sub x11, x11, x1
    str x11, [x9, #DD_MEM]
    mov x0, x9
    ldp x29, x30, [sp], #32
    b _fc_alloc
3:  CSTR x0, "decoration: out of memory"
    b _rt_panic

; _dk_obj(DD*, w1 bytes, x2 evaluator) -> object
FN _dk_obj
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x2, [sp, #16]
    mov w1, w1
    bl _fc_alloc
    ldr x2, [sp, #16]
    str x2, [x0, #OB_FN]
    ldp x29, x30, [sp], #32
    ret

; _dk_type(DD*, JN* object, x2 table of TYP, cstr what, cstr key) -> x0: compiles the object with the function
; that the table has for its type. Panics on a type it does not know.
FN _dk_type
    ENTER 128
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov x0, x20
    mov x1, x4
    bl _jd_need
    mov x1, sp
    mov w2, #128
    bl _jd_id
1:  ldr x0, [x21]
    cbz x0, 8f
    mov x1, sp
    bl _strcmp
    cbz w0, 2f
    add x21, x21, #16
    b 1b
2:  ldr x16, [x21, #8]
    mov x0, x19
    mov x1, x20
    blr x16
    LEAVE
8:  mov x0, x22
    bl _rt_log
    mov x0, sp
    bl _rt_log
    CSTR x0, "decoration: a type in the world generation data is not known"
    b _rt_panic

; _dk_text(DD*, JN* string) -> NUL-terminated copy for the life of the world, without adding a namespace
FN _dk_text
    ENTER
    mov x19, x1
    ldr w1, [x19, #JN_LEN]
    add x1, x1, #1
    bl _fc_alloc
    mov x20, x0
    ldr x1, [x19, #JN_PTR]
    ldr w2, [x19, #JN_LEN]
    bl _memcpy
    mov x0, x20
    LEAVE

; ---------------------------------------------------------------------------------------------------
; Weighted lists
; ---------------------------------------------------------------------------------------------------

; _dk_wlist(DD*, JN* array of {data, weight}, x2 evaluator, x3 compile function for "data", w4 1: it returns a state)
; -> object with the list at WL_N
FN _dk_wlist
wl_new:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov w23, w4
    ldrb w9, [x20, #JN_TYPE]
    cmp w9, #JT_ARR
    b.ne 9f
    ldr w9, [x20, #JN_COUNT]
    cbz w9, 9f
    mov w1, #WL_ENT
    add w1, w1, w9, lsl #4
    mov x2, x21
    bl _dk_obj
    mov x24, x0
    ldr w9, [x20, #JN_COUNT]
    str w9, [x24, #WL_N]
    add x25, x24, #WL_ENT
    ldr x26, [x20, #JN_CHILD]
1:  JARG x19, x26, "data"
    blr x22
    cbz w23, 2f
    str w0, [x25, #4]
    b 3f
2:  str x0, [x25, #8]
3:  JGET x26, "weight", _jd_i32
    ldr w9, [x24, #WL_TOTAL]
    add w9, w9, w0
    str w9, [x24, #WL_TOTAL]
    str w9, [x25], #WLE_SIZE
    ldr x26, [x26, #JN_NEXT]
    cbnz x26, 1b
    ldr w9, [x24, #WL_TOTAL]
    cmp w9, #0
    b.le 9f
    mov x0, x24
    LEAVE
9:  CSTR x0, "decoration: bad weighted list"
    b _rt_panic

; _dk_wpick(x1 XR*, x2 object) -> x9 entry. One draw. Keeps x0-x8, x16.
FN _dk_wpick
wl_pick:
    mov x17, x30
    stp x0, x1, [sp, #-16]!
    mov x0, x1
    ldr w1, [x2, #WL_TOTAL]
    bl _dk_bound
    mov w10, w0
    ldp x0, x1, [sp], #16
    add x9, x2, #WL_ENT
1:  ldr w11, [x9]
    cmp w11, w10
    b.hi 2f
    add x9, x9, #WLE_SIZE
    b 1b
2:  ret x17

; an evaluator for lists of objects: picks one and evaluates it with the same arguments
ev_wlist:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl wl_pick
    ldp x29, x30, [sp], #16
    ldr x2, [x9, #8]
    ldr x16, [x2]
    br x16
; and one for lists of states
ev_wstate:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl wl_pick
    ldr w0, [x9, #4]
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------------------------------------------
; Int providers
; ---------------------------------------------------------------------------------------------------

; Evaluators: (DW*, XR*, object, x, y, z) -> the value. The object's first word is the function.
FN _fe_int
FN _fe_float
FN _fe_height
FN _fe_pred
FN _fe_rule
FN _fe_state_opt
    ldr x16, [x2]
    br x16

FN _fe_int_min
FN _fe_float_min
    ldr w0, [x2, #IP_MIN]
    ldr s0, [x2, #IP_MIN]
    ret
FN _fe_int_max
FN _fe_float_max
    ldr w0, [x2, #IP_MAX]
    ldr s0, [x2, #IP_MAX]
    ret

ie_const:
    ldr w0, [x2, #IP_MIN]
    ret
ie_uniform:
    ldp w6, w7, [x2, #IP_MIN]
ie_between:                         ; w6..w7
    mov x17, x30
    mov x0, x1
    sub w1, w7, w6
    add w1, w1, #1
    bl _dk_bound
    add w0, w0, w6
    ret x17
ie_biased2:
    mov w8, #2
    b 1f
ie_biased:
    mov w8, #1
1:  mov x17, x30
    ldp w6, w7, [x2, #IP_MIN]
    mov x5, x1
    mov x0, x5
    sub w1, w7, w6
    add w1, w1, #1
    bl _dk_bound
2:  add w1, w0, #1
    mov x0, x5
    bl _dk_bound
    subs w8, w8, #1
    b.ne 2b
    add w0, w0, w6
    ret x17
; plateau 0 around 0: the difference of two draws
ie_tri:
    mov x17, x30
    ldr w7, [x2, #IP_MAX]
    mov x5, x1
    mov x0, x5
    add w1, w7, #1
    bl _dk_bound
    mov w6, w0
    mov x0, x5
    bl _dk_bound
    sub w0, w6, w0
    ret x17
; IP_A = range - slope, IP_B = slope
ie_trap:
    mov x17, x30
    ldr w6, [x2, #IP_MIN]
    mov x5, x1
    mov x0, x5
    ldp w1, w7, [x2, #IP_A]
    add w1, w1, #1
    bl _dk_bound
    add w6, w6, w0
    mov x0, x5
    add w1, w7, #1
    bl _dk_bound
    add w0, w6, w0
    ret x17
ie_clamped:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x2, [sp, #16]
    ldr x2, [x2, #IP_PTR]
    ldr x16, [x2]
    blr x16
    ldr x2, [sp, #16]
    ldp w6, w7, [x2, #IP_A]
    cmp w0, w7
    csel w0, w0, w7, lt
    cmp w0, w6
    csel w0, w0, w6, ge
    ldp x29, x30, [sp], #32
    ret
; IP_A mean, IP_B deviation
ie_normal:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x2, [sp, #16]
    mov x0, x1
    bl _wr_gauss
    ldr x2, [sp, #16]
    fcvt s0, d0
    ldp s1, s2, [x2, #IP_A]
    fmul s0, s0, s2
    fadd s0, s1, s0
    ldp w6, w7, [x2, #IP_MIN]
    scvtf s1, w6
    scvtf s2, w7
    fcmp s0, s2
    fcsel s0, s0, s2, mi
    fcmp s0, s1
    fcsel s0, s1, s0, mi
    fcvtzs w0, s0
    ldp x29, x30, [sp], #32
    ret

; _fc_int(DD*, JN*) -> IP*
FN _fc_int
    cbz x1, Lno_provider
    ldrb w9, [x1, #JN_TYPE]
    cmp w9, #JT_NUM
    b.eq 1f
    ADR x2, ip_types
    CSTR x3, "int provider"
    CSTR x4, "type"
    b _dk_type
1:  ENTER
    mov x19, x0
    mov x20, x1
    NEWOBJ x19, IP_SIZE, ie_const
    mov x21, x0
    mov x0, x20
    bl _jd_i32
    stp w0, w0, [x21, #IP_MIN]
    mov x0, x21
    LEAVE
Lno_provider:
    CSTR x0, "decoration: a provider is missing"
    b _rt_panic

    .section __DATA,__const
    .p2align 3
ip_types:
    TYP "constant", ic_const
    TYP "uniform", ic_uniform
    TYP "biased_to_bottom", ic_biased
    TYP "very_biased_to_bottom", ic_biased2
    TYP "trapezoid", ic_trap
    TYP "clamped", ic_clamped
    TYP "clamped_normal", ic_normal
    TYP "weighted_list", ic_weighted
    TYPEND

ic_const:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x0, x1
    CSTR x1, "value"
    bl _jd_need
    mov x1, x0
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    b _fc_int
; ip_range(DD*, JN*, x2 evaluator) -> object with min_inclusive and max_inclusive
ip_range:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w1, #IP_SIZE
    bl _dk_obj
    mov x21, x0
    JGET x20, "min_inclusive", _jd_i32
    str w0, [x21, #IP_MIN]
    JGET x20, "max_inclusive", _jd_i32
    str w0, [x21, #IP_MAX]
    mov x0, x21
    LEAVE
ic_uniform:
    ADR x2, ie_uniform
    b ip_range
ic_biased:
    ADR x2, ie_biased
    b ip_range
ic_biased2:
    ADR x2, ie_biased2
    b ip_range
ic_trap:
    ENTER
    mov x19, x0
    mov x20, x1
    NEWOBJ x19, IP_SIZE, ie_trap
    mov x21, x0
    JGET x20, "min", _jd_i32
    str w0, [x21, #IP_MIN]
    JGET x20, "max", _jd_i32
    str w0, [x21, #IP_MAX]
    JGET x20, "plateau", _jd_i32
    ldp w9, w10, [x21, #IP_MIN]
    sub w11, w10, w9                ; range
    ADR x12, ie_tri
    cmp w0, #0
    ccmn w9, w10, #0, eq
    b.eq 1f
    ADR x12, ie_uniform
    cmp w0, w11
    b.eq 1f
    sub w12, w11, w0
    add w12, w12, w12, lsr #31
    asr w12, w12, #1                ; slope
    sub w13, w11, w12
    stp w13, w12, [x21, #IP_A]
    b 2f
1:  str x12, [x21, #OB_FN]
2:  mov x0, x21
    LEAVE
ic_clamped:
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x2, ie_clamped
    bl ip_range
    mov x21, x0
    ldp w9, w10, [x21, #IP_MIN]
    stp w9, w10, [x21, #IP_A]
    JARG x19, x20, "source"
    bl _fc_int
    str x0, [x21, #IP_PTR]
    ldp w9, w10, [x21, #IP_MIN]
    ldp w11, w12, [x0, #IP_MIN]
    cmp w9, w11
    csel w9, w9, w11, gt
    cmp w10, w12
    csel w10, w10, w12, lt
    stp w9, w10, [x21, #IP_MIN]
    mov x0, x21
    LEAVE
ic_normal:
    ENTER
    mov x20, x1
    ADR x2, ie_normal
    bl ip_range
    mov x21, x0
    JGET x20, "mean", _jd_f32
    str s0, [x21, #IP_A]
    JGET x20, "deviation", _jd_f32
    str s0, [x21, #IP_B]
    mov x0, x21
    LEAVE
ic_weighted:
    ENTER
    mov x19, x0
    mov x20, x1
    JARG x19, x20, "distribution"
    ADR x2, ev_wlist
    ADR x3, _fc_int
    mov w4, #0
    bl wl_new
    ; the bounds over all entries, even those of weight 0
    mov w9, #0x7fffffff
    mov w10, #0x80000000
    ldr w11, [x0, #WL_N]
    add x12, x0, #WL_ENT + 8
1:  ldr x13, [x12], #WLE_SIZE
    ldp w14, w15, [x13, #IP_MIN]
    cmp w14, w9
    csel w9, w14, w9, lt
    cmp w15, w10
    csel w10, w15, w10, gt
    subs w11, w11, #1
    b.ne 1b
    stp w9, w10, [x0, #IP_MIN]
    LEAVE

; ---------------------------------------------------------------------------------------------------
; Float providers. Evaluators return s0.
; ---------------------------------------------------------------------------------------------------

; s0 = nextFloat of the XR at \p
.macro XRFLOAT p
    XRN x12, \p
    lsr x12, x12, #40
    ucvtf s0, w12, #24
.endm

fe_const:
    ldr s0, [x2, #IP_MIN]
    ret
fe_uniform:                         ; IP_A = max - min
    XRFLOAT x1
    ldr s1, [x2, #IP_MIN]
    ldr s2, [x2, #IP_A]
    fmul s0, s0, s2
    fadd s0, s0, s1
    ret
fe_trap:                            ; IP_A = middle, IP_B = slope
    XRFLOAT x1
    ldr s1, [x2, #IP_MIN]
    ldp s2, s3, [x2, #IP_A]
    fmul s0, s0, s2
    fadd s4, s1, s0
    XRFLOAT x1
    fmul s0, s0, s3
    fadd s0, s4, s0
    ret
fe_normal:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x2, [sp, #16]
    mov x0, x1
    bl _wr_gauss
    ldr x2, [sp, #16]
    fcvt s0, d0
    ldp s1, s2, [x2, #IP_A]
    fmul s0, s0, s2
    fadd s0, s1, s0
    ldp s1, s2, [x2, #IP_MIN]
    fcmp s0, s2
    fcsel s0, s0, s2, mi
    fcmp s0, s1
    fcsel s0, s1, s0, mi
    ldp x29, x30, [sp], #32
    ret

; _fc_float(DD*, JN*) -> FP*
FN _fc_float
    cbz x1, Lno_provider
    ldrb w9, [x1, #JN_TYPE]
    cmp w9, #JT_NUM
    b.eq 1f
    ADR x2, fp_types
    CSTR x3, "float provider"
    CSTR x4, "type"
    b _dk_type
1:  ENTER
    mov x19, x0
    mov x20, x1
    NEWOBJ x19, IP_SIZE, fe_const
    mov x21, x0
    mov x0, x20
    bl _jd_f32
    fcmp s0, #0.0                   ; -0 becomes 0
    fmov s1, wzr
    fcsel s0, s1, s0, eq
    stp s0, s0, [x21, #IP_MIN]
    mov x0, x21
    LEAVE

    .section __DATA,__const
    .p2align 3
fp_types:
    TYP "constant", fc_const
    TYP "uniform", fc_uniform
    TYP "trapezoid", fc_trap
    TYP "clamped_normal", fc_normal
    TYPEND

fc_const:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x0, x1
    CSTR x1, "value"
    bl _jd_need
    mov x1, x0
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    b _fc_float
fc_uniform:
    ENTER
    mov x19, x0
    mov x20, x1
    NEWOBJ x19, IP_SIZE, fe_uniform
    mov x21, x0
    JGET x20, "min_inclusive", _jd_f32
    str s0, [x21, #IP_MIN]
    JGET x20, "max_exclusive", _jd_f32
    str s0, [x21, #IP_MAX]
    ldr s1, [x21, #IP_MIN]
    fsub s0, s0, s1
    str s0, [x21, #IP_A]
    mov x0, x21
    LEAVE
; fp_minmax(DD*, JN*, x2 evaluator) -> object with min and max
fp_minmax:
    ENTER
    mov x20, x1
    mov w1, #IP_SIZE
    bl _dk_obj
    mov x21, x0
    JGET x20, "min", _jd_f32
    str s0, [x21, #IP_MIN]
    JGET x20, "max", _jd_f32
    str s0, [x21, #IP_MAX]
    mov x0, x21
    LEAVE
fc_trap:
    ENTER
    mov x20, x1
    ADR x2, fe_trap
    bl fp_minmax
    mov x21, x0
    JGET x20, "plateau", _jd_f32
    ldp s1, s2, [x21, #IP_MIN]
    fsub s1, s2, s1                 ; range
    fsub s0, s1, s0
    fmov s2, #2.0
    fdiv s0, s0, s2                 ; slope
    fsub s1, s1, s0
    stp s1, s0, [x21, #IP_A]
    mov x0, x21
    LEAVE
fc_normal:
    ENTER
    mov x20, x1
    ADR x2, fe_normal
    bl fp_minmax
    mov x21, x0
    JGET x20, "mean", _jd_f32
    str s0, [x21, #IP_A]
    JGET x20, "deviation", _jd_f32
    str s0, [x21, #IP_B]
    mov x0, x21
    LEAVE

; ---------------------------------------------------------------------------------------------------
; Height providers. Anchors are resolved at init, because the heights belong to the world.
; ---------------------------------------------------------------------------------------------------

; _dk_anchor(DD*, JN* {absolute|above_bottom|below_top|relative_to_sea_level: n}) -> w0 y (anchor.rs)
FN _dk_anchor
    ENTER 32
    mov x19, x0
    mov x20, x1
    ldrb w9, [x20, #JN_TYPE]
    cmp w9, #JT_OBJ
    b.ne 9f
    ldr w9, [x20, #JN_COUNT]
    cmp w9, #1
    b.ne 9f
    ldr x20, [x20, #JN_CHILD]
    mov x0, x20
    bl _jd_i32
    mov w21, w0
    ldr x22, [x20, #JN_KEY]
    ldr w23, [x20, #JN_KEYLEN]
.macro ANCHOR text, len, to
    cmp w23, #\len
    b.ne 1f
    mov x0, x22
    CSTR x1, "\text"
    mov x2, #\len
    bl _memcmp
    cbz w0, \to
1:
.endm
    ANCHOR "absolute", 8, 2f
    ANCHOR "above_bottom", 12, 3f
    ANCHOR "below_top", 9, 4f
    ANCHOR "relative_to_sea_level", 21, 5f
9:  CSTR x0, "decoration: bad vertical anchor"
    b _rt_panic
2:  mov w0, w21
    b 8f
3:  ldr w0, [x19, #DD_CTX]
    add w0, w0, w21
    b 8f
4:  ldp w0, w9, [x19, #DD_CTX]
    add w0, w0, w9
    sub w0, w0, #1
    sub w0, w0, w21
    b 8f
5:  ldr w0, [x19, #DD_CTX + 8]
    add w0, w0, w21
8:  LEAVE

; IP_A inner
he_biased:
    mov x17, x30
    ldp w6, w7, [x2, #IP_MIN]
    ldr w8, [x2, #IP_A]
    mov x5, x1
    mov x0, x5
    sub w1, w7, w6
    sub w1, w1, w8
    add w1, w1, #1
    bl _dk_bound
    add w1, w0, w8
    mov x0, x5
    bl _dk_bound
    add w0, w0, w6
    ret x17
; next_int(min + inner, max), then below that, then (min, second - 1 + inner)
he_biased2:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x5, x1
    ldr w4, [x2, #IP_MIN]
    ldr w8, [x2, #IP_A]
    ldr w7, [x2, #IP_MAX]
    add w6, w4, w8
    bl 1f
    mov w6, w4
    sub w7, w0, #1
    bl 1f
    mov w6, w4
    sub w7, w0, #1
    add w7, w7, w8
    bl 1f
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, w6                      ; next_int(w6, w7): no draw when empty
    cmp w6, w7
    b.lt 2f
    ret
2:  mov x1, x5
    b ie_between

; _fc_height(DD*, JN*) -> HP*
FN _fc_height
    cbz x1, Lno_provider
    ENTER
    mov x19, x0
    mov x20, x1
    JOPT x20, "type"
    cbnz x0, 1f
    NEWOBJ x19, IP_SIZE, ie_const
    mov x21, x0
    mov x0, x19
    mov x1, x20
    bl _dk_anchor
    stp w0, w0, [x21, #IP_MIN]
    mov x0, x21
    b 2f
1:  mov x0, x19
    mov x1, x20
    ADR x2, hp_types
    CSTR x3, "height provider"
    CSTR x4, "type"
    bl _dk_type
2:  LEAVE

    .section __DATA,__const
    .p2align 3
hp_types:
    TYP "constant", hc_const
    TYP "uniform", hc_uniform
    TYP "biased_to_bottom", hc_biased
    TYP "very_biased_to_bottom", hc_biased2
    TYP "trapezoid", hc_trap
    TYP "weighted_list", hc_weighted
    TYPEND

hc_const:
    ENTER
    mov x19, x0
    JARG x19, x1, "value"
    bl _fc_height
    LEAVE
; hp_range(DD*, JN*, x2 evaluator) -> object with both anchors; a constant when min > max
hp_range:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w1, #IP_SIZE
    bl _dk_obj
    mov x21, x0
    JARG x19, x20, "min_inclusive"
    bl _dk_anchor
    str w0, [x21, #IP_MIN]
    JARG x19, x20, "max_inclusive"
    bl _dk_anchor
    str w0, [x21, #IP_MAX]
    ldr w9, [x21, #IP_MIN]
    cmp w9, w0
    b.le 1f
    ADR x9, ie_const
    str x9, [x21, #OB_FN]
1:  mov x0, x21
    LEAVE
hc_uniform:
    ADR x2, ie_uniform
    b hp_range
hc_biased:
    ADR x2, he_biased
    b 1f
hc_biased2:
    ADR x2, he_biased2
1:  ENTER
    mov x20, x1
    bl hp_range
    mov x21, x0
    mov w0, #1
    str w0, [x21, #IP_A]
    JOPT x20, "inner"
    cbz x0, 2f
    bl _jd_i32
    str w0, [x21, #IP_A]
2:  ldp w9, w10, [x21, #IP_MIN]
    ldr w11, [x21, #IP_A]
    sub w9, w10, w9
    sub w9, w9, w11
    cmn w9, #1                      ; range max - min - inner + 1
    b.gt 3f
    ADR x9, ie_const
    str x9, [x21, #OB_FN]
3:  mov x0, x21
    LEAVE
hc_trap:
    ENTER
    mov x20, x1
    ADR x2, ie_trap
    bl hp_range
    mov x21, x0
    mov w22, #0
    JOPT x20, "plateau"
    cbz x0, 1f
    bl _jd_i32
    mov w22, w0
1:  ldp w9, w10, [x21, #IP_MIN]
    subs w11, w10, w9
    b.lt 3f
    cmp w22, w11
    b.lt 2f
    ADR x9, ie_uniform
    str x9, [x21, #OB_FN]
    b 3f
2:  sub w12, w11, w22
    add w12, w12, w12, lsr #31
    asr w12, w12, #1
    sub w13, w11, w12
    stp w13, w12, [x21, #IP_A]
3:  mov x0, x21
    LEAVE
hc_weighted:
    ENTER
    mov x19, x0
    JARG x19, x1, "distribution"
    ADR x2, ev_wlist
    ADR x3, _fc_height
    mov w4, #0
    bl wl_new
    LEAVE

; ---------------------------------------------------------------------------------------------------
; Block sets: a bit per state. Equal sets are stored once.
; ---------------------------------------------------------------------------------------------------

; bs_addblock(u64 *bits, DD*, w2 block id): all states of a block. Leaf.
bs_addblock:
    ldr x9, [x1, #DD_BLOCKS]
    mov w10, #BK_SIZE
    umaddl x9, w2, w10, x9
    ldp w10, w11, [x9, #BK_FIRST]
1:  cbz w11, 2f
    lsr w12, w10, #6
    ldr x13, [x0, w12, uxtw #3]
    mov x14, #1
    lsl x14, x14, x10
    orr x13, x13, x14
    str x13, [x0, w12, uxtw #3]
    add w10, w10, #1
    sub w11, w11, #1
    b 1b
2:  ret

; bs_addtag(u64 *bits, DD*, cstr tag without #): its blocks; an unknown tag has none
bs_addtag:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w0, #0
    mov x1, x2
    bl _tag_find
    tbnz w0, #31, 2f
    mov w21, w0
    mov w0, #SEC_TAGS
    mov x1, #0
    bl _pack_sec
    add x22, x0, w21, uxtw #4
    mov w0, #SEC_TAGIDS
    mov x1, #0
    bl _pack_sec
    ldp w9, w23, [x22, #TG_FIRST]
    add x22, x0, x9, lsl #2
1:  cbz w23, 2f
    ldr w2, [x22], #4
    mov x0, x19
    mov x1, x20
    bl bs_addblock
    sub w23, w23, #1
    b 1b
2:  LEAVE

; bs_new(DD*) -> cleared u64[] for building a set, from malloc
bs_new:
    ldr w0, [x0, #DD_NWORDS]
    mov w1, #8
    b _calloc

; bs_done(DD*, u64 *bits) -> BS*: the stored set with these bits. Frees bits. Workers of several worlds may
; compile features at once, so the search and the insert are one step under dk_lock.
.zerofill __DATA,__bss,dk_sets,8,3  ; every set made so far, shared by all worlds: {next, bits...}
.zerofill __DATA,__bss,dk_lock,4,2  ; os_unfair_lock of dk_sets
bs_done:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w21, [x19, #DD_NWORDS]
    lsl x21, x21, #3
    ADR x0, dk_lock
    bl _os_unfair_lock_lock
    ADR x22, dk_sets
    ldr x23, [x22]
1:  cbz x23, 2f
    add x0, x23, #8
    mov x1, x20
    mov x2, x21
    bl _memcmp
    cbz w0, 3f
    ldr x23, [x23]
    b 1b
2:  add x0, x21, #8
    bl _malloc
    cbz x0, 4f
    mov x23, x0
    ldr x9, [x22]
    str x9, [x23]
    add x0, x23, #8
    mov x1, x20
    mov x2, x21
    bl _memcpy
    str x23, [x22]
3:  ADR x0, dk_lock
    bl _os_unfair_lock_unlock
    mov x0, x20
    bl _free
    add x0, x23, #8
    LEAVE
4:  CSTR x0, "decoration: out of memory"
    b _rt_panic

; bs_addname(u64 *bits, DD*, JN* string): a block or a #tag
bs_addname:
    ENTER 128
    mov x19, x0
    mov x20, x1
    mov x0, x2
    mov x1, sp
    mov w2, #128
    bl _jd_id
    ldrb w9, [sp]
    cmp w9, #'#'
    b.ne 1f
    mov x0, x19
    mov x1, x20
    add x2, sp, #1
    bl bs_addtag
    LEAVE
1:  mov x0, sp
    bl _blk_find
    tbnz w0, #31, Lbad_block
    mov w2, w0
    mov x0, x19
    mov x1, x20
    bl bs_addblock
    LEAVE
Lbad_block:
    mov x0, sp
    bl _rt_log
    CSTR x0, "decoration: unknown block"
    b _rt_panic

; _fc_blocks(DD*, JN* name, #tag, array or NULL) -> BS*
FN _fc_blocks
    ENTER
    mov x19, x0
    mov x20, x1
    bl bs_new
    mov x21, x0
    cbz x20, 9f
    ldrb w9, [x20, #JN_TYPE]
    cmp w9, #JT_ARR
    b.eq 1f
    mov x0, x21
    mov x1, x19
    mov x2, x20
    bl bs_addname
    b 9f
1:  ldr x20, [x20, #JN_CHILD]
2:  cbz x20, 9f
    mov x0, x21
    mov x1, x19
    mov x2, x20
    bl bs_addname
    ldr x20, [x20, #JN_NEXT]
    b 2b
9:  mov x0, x19
    mov x1, x21
    bl bs_done
    LEAVE

; bs_where(DD*, x1 mask, x2 value) -> BS*: the states whose SFL flags & mask == value
bs_where:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    bl bs_new
    mov x1, x0
    ldr x9, [x19, #DD_SF]
    ldr w10, [x19, #DD_NSTATES]
    mov w11, #0
1:  ldr w12, [x9, w11, uxtw #2]
    and w12, w12, w20
    cmp w12, w21
    cset x13, eq
    lsl x13, x13, x11
    lsr w14, w11, #6
    ldr x15, [x1, w14, uxtw #3]
    orr x15, x15, x13
    str x15, [x1, w14, uxtw #3]
    add w11, w11, #1
    cmp w11, w10
    b.ne 1b
    mov x0, x19
    bl bs_done
    LEAVE

; _fc_blocklist(DD*, JN* name, #tag or array) -> {u32 count, u32 block ids...} in vanilla's order
FN _fc_blocklist
    ENTER 128
    mov x19, x0
    mov x20, x1
    ldrb w9, [x20, #JN_TYPE]
    cmp w9, #JT_ARR
    b.eq 5f
    mov x0, x20
    mov x1, sp
    mov w2, #128
    bl _jd_id
    ldrb w9, [sp]
    cmp w9, #'#'
    b.ne 4f
    mov w0, #0
    add x1, sp, #1
    bl _tag_find
    tbnz w0, #31, Lbad_block
    mov w21, w0
    ; the order: SEC_RECDATA word 2 is the index of {n, n lists by tag}; 0 means ascending
    mov w0, #SEC_RECDATA
    mov x1, #0
    bl _pack_sec
    ldr w9, [x0, #8]
    add x9, x0, x9, lsl #2
    ldr w10, [x9]
    cmp w21, w10
    b.hs 1f
    add x9, x9, #4
    ldr w9, [x9, w21, uxtw #2]
    cbz w9, 1f
    add x22, x0, x9, lsl #2
    ldr w23, [x22], #4
    b 2f
1:  mov w0, #SEC_TAGS
    mov x1, #0
    bl _pack_sec
    add x22, x0, w21, uxtw #4
    ldp w24, w23, [x22, #TG_FIRST]
    mov w0, #SEC_TAGIDS
    mov x1, #0
    bl _pack_sec
    add x22, x0, x24, lsl #2
2:  mov x0, x19
    lsl w1, w23, #2
    add x1, x1, #4
    bl _fc_alloc
    mov x20, x0
    str w23, [x20]
    add x0, x20, #4
    mov x1, x22
    lsl w2, w23, #2
    bl _memcpy
    mov x0, x20
    LEAVE
4:  ; one name
    mov x0, sp
    bl _blk_find
    tbnz w0, #31, Lbad_block
    mov w21, w0
    mov x0, x19
    mov x1, #8
    bl _fc_alloc
    mov w9, #1
    stp w9, w21, [x0]
    LEAVE
5:  ldr w9, [x20, #JN_COUNT]
    add x1, x9, #1
    lsl x1, x1, #2
    bl _fc_alloc
    mov x21, x0
    ldr w9, [x20, #JN_COUNT]
    str w9, [x21]
    add x22, x21, #4
    ldr x20, [x20, #JN_CHILD]
6:  cbz x20, 7f
    mov x0, x20
    mov x1, sp
    mov w2, #128
    bl _jd_id
    mov x0, sp
    bl _blk_find
    tbnz w0, #31, Lbad_block
    str w0, [x22], #4
    ldr x20, [x20, #JN_NEXT]
    b 6b
7:  mov x0, x21
    LEAVE

; ---------------------------------------------------------------------------------------------------
; States from JSON
; ---------------------------------------------------------------------------------------------------

; _fc_state(DD*, JN* "name" or {id, properties}) -> w0 state (registry.rs BlockStateJsonCodec)
FN _fc_state
    ENTER 256
    cbz x1, 9f
    mov x20, x1
    mov x0, x1
    ldrb w9, [x20, #JN_TYPE]
    cmp w9, #JT_STR
    b.eq 1f
    CSTR x1, "id"
    bl _jd_need
1:  mov x1, sp
    mov w2, #128
    bl _jd_id
    mov x0, sp
    bl _st_find
    tbnz w0, #31, Lbad_block
    mov w21, w0
    ldrb w9, [x20, #JN_TYPE]
    cmp w9, #JT_OBJ
    b.ne 8f
    JOPT x20, "properties"
    cbz x0, 8f
    ldr x22, [x0, #JN_CHILD]
2:  cbz x22, 8f
    ldr w2, [x22, #JN_KEYLEN]
    ldr w23, [x22, #JN_LEN]
    orr w9, w2, w23
    cmp w9, #63
    b.hi 9f
    ldr x1, [x22, #JN_KEY]
    add x0, sp, #128
    strb wzr, [x0, x2]
    bl _memcpy
    add x0, sp, #192
    ldr x1, [x22, #JN_PTR]
    mov x2, x23
    strb wzr, [x0, x2]
    bl _memcpy
    mov w0, w21
    add x1, sp, #128
    add x2, sp, #192
    bl _st_with
    mov w21, w0
    add x1, sp, #128
    bl _st_get_str
    cbz x0, 9f
    add x1, sp, #192
    bl _strcmp
    cbnz w0, 9f
    ldr x22, [x22, #JN_NEXT]
    b 2b
8:  mov w0, w21
    LEAVE
9:  mov x0, sp
    bl _rt_log
    CSTR x0, "decoration: bad block state"
    b _rt_panic

; ---------------------------------------------------------------------------------------------------
; Block predicates (block_predicate.rs)
; ---------------------------------------------------------------------------------------------------
.set BP_DX, 8           ; i32 offset x, y, z
.set BP_DY, 12
.set BP_DZ, 16
.set BP_W, 20           ; u32 state or direction
.set BP_BS, 24          ; BS*
.set BP_SIZE, 32
; lists: count at BP_DX, objects from BP_LIST
.set BP_LIST, 16

; w1-w3 = position plus the object's offset
.macro OFFPOS
    ldp w7, w8, [x2, #BP_DX]
    ldr w9, [x2, #BP_DZ]
    add w1, w3, w7
    add w2, w4, w8
    add w3, w5, w9
.endm

be_true:
    mov w0, #1
    ret
be_states:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr x7, [x2, #BP_BS]
    str x7, [sp, #16]
    OFFPOS
    bl _dc_get
    ldr x2, [sp, #16]
    BSHAS x2, 0, 9, 10
    cset w0, ne
    ldp x29, x30, [sp], #32
    ret
be_survive:
    ldr w6, [x2, #BP_W]
    OFFPOS
    mov w4, w6
    b _dc_survives
be_sturdy:
    ldr w6, [x2, #BP_W]
    OFFPOS
    mov w4, w6
    b _dc_sturdy
be_range:
    ldp w7, w8, [x2, #BP_DX]
    cmp w4, w7
    ccmp w4, w8, #0, ge
    cset w0, le
    cmp w4, w7
    csel w0, w0, wzr, ge
    ret
be_below:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w4, [sp, #16]
    ldr w1, [x2, #BP_DX]
    mov w2, w3
    mov w3, w5
    bl _dc_heightat
    ldr w4, [sp, #16]
    cmp w4, w0
    cset w0, lt
    ldp x29, x30, [sp], #32
    ret
be_inside:
    ldr w7, [x2, #BP_DY]
    add w4, w4, w7
    ldp w7, w8, [x0, #DW_MINY]
    sub w4, w4, w7
    sub w8, w8, w7
    cmp w4, w8
    cset w0, lo
    ret
be_not:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x2, [x2, #BP_BS]
    ldr x16, [x2]
    blr x16
    eor w0, w0, #1
    ldp x29, x30, [sp], #16
    ret
; stops at the first member whose result is not \all
be_all:
    mov w7, #1
    b 1f
be_any:
    mov w7, #0
1:  stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    str x25, [sp, #64]
    mov x19, x0
    mov x20, x1
    mov w21, w3
    mov w22, w4
    mov w23, w5
    mov w24, w7
    ldr w9, [x2, #BP_DX]
    add x25, x2, #BP_LIST
    add x9, x25, x9, lsl #3
    str x9, [sp, #72]               ; end of the list
2:  ldr x9, [sp, #72]
    cmp x25, x9
    b.eq 3f
    ldr x2, [x25], #8
    mov x0, x19
    mov x1, x20
    mov w3, w21
    mov w4, w22
    mov w5, w23
    ldr x16, [x2]
    blr x16
    cmp w0, w24
    b.eq 2b
    b 4f
3:  mov w0, w24
4:  ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x23, x24, [sp, #48]
    ldr x25, [sp, #64]
    ldp x29, x30, [sp], #80
    ret
; volume: lowest offset at BP_DX, highest at BV_MAX, x, then z, then y
.set BV_MAX, 32
.set BV_SIZE, 48
be_volume:
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    ldr w25, [x21, #BP_DX]
1:  ldr w26, [x21, #BP_DZ]
2:  ldr w27, [x21, #BP_DY]
3:  mov x0, x19
    mov x1, x20
    ldr x2, [x21, #BP_BS]
    add w3, w22, w25
    add w4, w23, w27
    add w5, w24, w26
    ldr x16, [x2]
    blr x16
    cbz w0, 9f
    ldp w10, w11, [x21, #BV_MAX]
    ldr w12, [x21, #BV_MAX + 8]
    cmp w27, w11
    add w27, w27, #1
    b.lt 3b
    cmp w26, w12
    add w26, w26, #1
    b.lt 2b
    cmp w25, w10
    add w25, w25, #1
    b.lt 1b
    mov w0, #1
9:  LEAVE

; _fc_pred(DD*, JN* or NULL) -> BP*
FN _fc_pred
    cbz x1, bc_true
    ADR x2, bp_types
    CSTR x3, "block predicate"
    CSTR x4, "type"
    b _dk_type
bc_true:
    mov w1, #16
    ADR x2, be_true
    b _dk_obj

    .section __DATA,__const
    .p2align 3
bp_types:
    TYP "true", bc_true
    TYP "not", bc_not
    TYP "all_of", bc_all
    TYP "any_of", bc_any
    TYP "matching_blocks", bc_blocks
    TYP "matching_block_tag", bc_tag
    TYP "matching_fluids", bc_fluids
    TYP "solid", bc_solid
    TYP "replaceable", bc_replaceable
    TYP "would_survive", bc_survive
    TYP "has_sturdy_face", bc_sturdy
    TYP "unobstructed", bc_true     ; there are no entities during generation
    TYP "height_range", bc_range
    TYP "below_heightmap", bc_below
    TYP "volume_match", bc_volume
    TYP "inside_world_bounds", bc_inside
    TYPEND

; _dk_vec(JN* array of three numbers or NULL, i32 out[3])
FN _dk_vec
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x20, x1
    str xzr, [x20]
    str wzr, [x20, #8]
    cbz x0, 9f
    ldr w9, [x0, #JN_COUNT]
    cmp w9, #3
    b.ne 8f
    ldr x19, [x0, #JN_CHILD]
1:  mov x0, x19
    bl _jd_i32
    str w0, [x20], #4
    ldr x19, [x19, #JN_NEXT]
    cbnz x19, 1b
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
8:  CSTR x0, "decoration: a vector needs three numbers"
    b _rt_panic

; _dk_dir(JN* string) -> w0 direction 0..5
FN _dk_dir
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov w20, #0
1:  mov x0, x19
    ADR x1, dk_dirnames
    ldr x1, [x1, w20, uxtw #3]
    bl _jd_is
    cbnz w0, 2f
    add w20, w20, #1
    cmp w20, #6
    b.ne 1b
    CSTR x0, "decoration: bad direction"
    b _rt_panic
2:  mov w0, w20
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
    .section __DATA,__const
    .p2align 3
.globl dk_dirnames
dk_dirnames:
    .quad Ldn0, Ldn1, Ldn2, Ldn3, Ldn4, Ldn5
.section __TEXT,__cstring,cstring_literals
Ldn0: .asciz "down"
Ldn1: .asciz "up"
Ldn2: .asciz "north"
Ldn3: .asciz "south"
Ldn4: .asciz "west"
Ldn5: .asciz "east"
    .text

; bp_new(DD*, JN*, x2 evaluator) -> object with its "offset"
bp_new:
    ENTER
    mov x20, x1
    mov w1, #BP_SIZE
    bl _dk_obj
    mov x21, x0
    JOPT x20, "offset"
    add x1, x21, #BP_DX
    bl _dk_vec
    mov x0, x21
    LEAVE
; bodies that put a block set into a be_states object. x19 = DD*, x20 = JN*, x21 = object
.macro STATESPRED
    ENTER 128
    mov x19, x0
    mov x20, x1
    ADR x2, be_states
    bl bp_new
    mov x21, x0
.endm
.macro STATESEND
    str x0, [x21, #BP_BS]
    mov x0, x21
    LEAVE
.endm
bc_blocks:
    STATESPRED
    JARG x19, x20, "blocks"
    bl _fc_blocks
    STATESEND
bc_tag:
    STATESPRED
    JARG x19, x20, "tag"
    bl _dk_tagset
    STATESEND
bc_solid:
    STATESPRED
    mov x0, x19
    mov w1, #SFL_SOLID
    mov w2, #SFL_SOLID
    bl bs_where
    STATESEND
bc_replaceable:
    STATESPRED
    mov x0, x19
    mov w1, #SFL_REPLACEABLE
    mov w2, #SFL_REPLACEABLE
    bl bs_where
    STATESEND
bc_fluids:
    STATESPRED
    mov x0, x20
    CSTR x1, "fluids"
    bl _jd_need
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_ARR
    b.eq 1f
    bl fluid_bits
    mov w22, w0
    b 3f
1:  mov w22, #0
    ldr x20, [x0, #JN_CHILD]
2:  cbz x20, 3f
    mov x0, x20
    bl fluid_bits
    orr w22, w22, w0
    ldr x20, [x20, #JN_NEXT]
    b 2b
3:  mov x0, x19
    bl bs_new
    mov x1, x0
    ldr x9, [x19, #DD_SF]
    ldr w10, [x19, #DD_NSTATES]
    mov w16, #(SFL_WATER)
    orr w16, w16, #SFL_LAVA
    mov w11, #0
4:  ldr w12, [x9, w11, uxtw #2]
    tst w12, #SFL_FLUID
    cset w13, eq                    ; bit 0: no fluid
    and w12, w12, w16
    orr w12, w12, w13
    tst w12, w22
    cset x13, ne
    lsl x13, x13, x11
    lsr w14, w11, #6
    ldr x15, [x1, w14, uxtw #3]
    orr x15, x15, x13
    str x15, [x1, w14, uxtw #3]
    add w11, w11, #1
    cmp w11, w10
    b.ne 4b
    mov x0, x19
    bl bs_done
    STATESEND
; fluid_bits(JN* fluid or #tag) -> w0: SFL_WATER, SFL_LAVA or 1 for "empty"
fluid_bits:
    ENTER 128
    mov x1, sp
    mov w2, #128
    bl _jd_id
    mov x19, sp
    ldrb w9, [sp]
    cmp w9, #'#'
    cinc x19, x19, eq
    mov x0, x19
    CSTR x1, "minecraft:water"
    bl _strcmp
    mov w20, #SFL_WATER
    cbz w0, 1f
    mov x0, x19
    CSTR x1, "minecraft:lava"
    bl _strcmp
    mov w20, #SFL_LAVA
    cbz w0, 1f
    mov x0, x19
    CSTR x1, "minecraft:empty"
    bl _strcmp
    mov w20, #1
    cbz w0, 1f
    mov x0, x19
    bl _rt_log
    CSTR x0, "decoration: unknown fluid"
    b _rt_panic
1:  mov w0, w20
    LEAVE
bc_survive:
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x2, be_survive
    bl bp_new
    mov x21, x0
    JARG x19, x20, "state"
    bl _fc_state
    str w0, [x21, #BP_W]
    mov x0, x21
    LEAVE
bc_sturdy:
    ENTER
    mov x20, x1
    ADR x2, be_sturdy
    bl bp_new
    mov x21, x0
    JGET x20, "direction", _dk_dir
    str w0, [x21, #BP_W]
    mov x0, x21
    LEAVE
bc_inside:
    ADR x2, be_inside
    b bp_new
bc_range:
    ENTER
    mov x19, x0
    mov x20, x1
    NEWOBJ x19, BP_SIZE, be_range
    mov x21, x0
    JARG x19, x20, "min_inclusive"
    bl _dk_anchor
    str w0, [x21, #BP_DX]
    JARG x19, x20, "max_inclusive"
    bl _dk_anchor
    str w0, [x21, #BP_DY]
    mov x0, x21
    LEAVE
; the rule test has plain numbers where the predicate has anchors
rc_range:
    ENTER
    mov x19, x0
    mov x20, x1
    NEWOBJ x19, BP_SIZE, be_range
    mov x21, x0
    JGET x20, "min_inclusive", _jd_i32
    str w0, [x21, #BP_DX]
    JGET x20, "max_inclusive", _jd_i32
    str w0, [x21, #BP_DY]
    mov x0, x21
    LEAVE
bc_below:
    ENTER
    mov x19, x0
    mov x20, x1
    NEWOBJ x19, BP_SIZE, be_below
    mov x21, x0
    JGET x20, "heightmap", _dk_heightmap
    str w0, [x21, #BP_DX]
    mov x0, x21
    LEAVE
bc_not:
    ENTER
    mov x19, x0
    mov x20, x1
    NEWOBJ x19, BP_SIZE, be_not
    mov x21, x0
    JARG x19, x20, "predicate"
    bl _fc_pred
    str x0, [x21, #BP_BS]
    mov x0, x21
    LEAVE
bc_volume:
    ENTER
    mov x19, x0
    mov x20, x1
    NEWOBJ x19, BV_SIZE, be_volume
    mov x21, x0
    mov x0, x20
    CSTR x1, "min"
    bl _jd_need
    add x1, x21, #BP_DX
    bl _dk_vec
    mov x0, x20
    CSTR x1, "max"
    bl _jd_need
    add x1, x21, #BV_MAX
    bl _dk_vec
    JARG x19, x20, "match"
    bl _fc_pred
    str x0, [x21, #BP_BS]
    mov x0, x21
    LEAVE
bc_all:
    ADR x2, be_all
    b 1f
bc_any:
    ADR x2, be_any
1:  ADR x3, _fc_pred
    CSTR x4, "predicates"
; _dk_oblist(DD*, JN*, x2 evaluator, x3 compile function, cstr key) -> object: count at BP_DX, members at BP_LIST
FN _dk_oblist
oblist:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov x0, x20
    mov x1, x4
    bl _jd_need
    mov x20, x0
    ldr w9, [x20, #JN_COUNT]
    lsl w1, w9, #3
    add w1, w1, #BP_LIST
    mov x0, x19
    mov x2, x21
    bl _dk_obj
    mov x21, x0
    ldr w9, [x20, #JN_COUNT]
    str w9, [x21, #BP_DX]
    add x23, x21, #BP_LIST
    ldr x20, [x20, #JN_CHILD]
1:  cbz x20, 2f
    mov x0, x19
    mov x1, x20
    blr x22
    str x0, [x23], #8
    ldr x20, [x20, #JN_NEXT]
    b 1b
2:  mov x0, x21
    LEAVE

; _dk_tagset(DD*, JN* tag name without #) -> BS*
FN _dk_tagset
    ENTER 128
    mov x19, x0
    mov x0, x1
    mov x1, sp
    mov w2, #128
    bl _jd_id
    mov x0, x19
    bl bs_new
    mov x20, x0
    mov x1, x19
    mov x2, sp
    bl bs_addtag
    mov x0, x19
    mov x1, x20
    bl bs_done
    LEAVE

; _dk_heightmap(JN* string) -> w0 PH_*
FN _dk_heightmap
    ENTER
    mov x19, x0
    mov w20, #0
1:  mov x0, x19
    ADR x1, dk_mapnames
    ldr x1, [x1, w20, uxtw #3]
    bl _jd_is
    cbnz w0, 2f
    add w20, w20, #1
    cmp w20, #6
    b.ne 1b
    CSTR x0, "decoration: bad heightmap name"
    b _rt_panic
2:  mov w0, w20
    LEAVE
    .section __DATA,__const
    .p2align 3
dk_mapnames:
    .quad Lmn0, Lmn1, Lmn2, Lmn3, Lmn4, Lmn5
.section __TEXT,__cstring,cstring_literals
Lmn0: .asciz "WORLD_SURFACE_WG"
Lmn1: .asciz "WORLD_SURFACE"
Lmn2: .asciz "OCEAN_FLOOR_WG"
Lmn3: .asciz "OCEAN_FLOOR"
Lmn4: .asciz "MOTION_BLOCKING"
Lmn5: .asciz "MOTION_BLOCKING_NO_LEAVES"
    .text

; ---------------------------------------------------------------------------------------------------
; Rule tests (rule_test.rs). Evaluators get the state in w6 and return w0 = 1 for a match.
; "matter_phase" is not used by any vanilla feature and stops the compiler as unknown.
; ---------------------------------------------------------------------------------------------------
.set RT_BS, 8           ; BS*
.set RT_PROB, 16        ; f32
.set RT_SIZE, 32

re_states:
    ldr x9, [x2, #RT_BS]
    BSHAS x9, 6, 10, 11
    cset w0, ne
    ret
re_random:                          ; draws only when the state matches
    ldr x9, [x2, #RT_BS]
    BSHAS x9, 6, 10, 11
    b.eq 1f
    XRFLOAT x1
    ldr s1, [x2, #RT_PROB]
    fcmp s0, s1
    cset w0, mi
    ret
1:  mov w0, #0
    ret

; _fc_rule(DD*, JN* or NULL) -> RT*. NULL is always_true.
FN _fc_rule
    cbz x1, bc_true
    ADR x2, rt_types
    CSTR x3, "rule test"
    CSTR x4, "predicate_type"
    b _dk_type

    .section __DATA,__const
    .p2align 3
rt_types:
    TYP "always_true", bc_true
    TYP "block_match", rc_block
    TYP "blockstate_match", rc_state
    TYP "tag_match", rc_tag
    TYP "random_block_match", rc_rblock
    TYP "random_blockstate_match", rc_rstate
    TYP "height_match", rc_range
    TYP "not", rc_not
    TYP "all_of", rc_all
    TYP "any_of", rc_any
    TYPEND

; rt_new(DD*, BS*, x2 evaluator) -> object
rt_new:
    ENTER
    mov x19, x1
    mov w1, #RT_SIZE
    bl _dk_obj
    str x19, [x0, #RT_BS]
    LEAVE
; bs_one(DD*, w1 state) -> BS* with that state alone
bs_one:
    ENTER
    mov x19, x0
    mov w20, w1
    bl bs_new
    mov x1, x0
    lsr w9, w20, #6
    mov x10, #1
    lsl x10, x10, x20
    str x10, [x1, w9, uxtw #3]
    mov x0, x19
    bl bs_done
    LEAVE
.macro RULEOF call, key, fn, prob
    ENTER
    mov x19, x0
    mov x20, x1
    JARG x19, x20, "\key"
    bl \call
.ifc \call, _fc_state
    mov w1, w0
    mov x0, x19
    bl bs_one
.endif
    mov x1, x0
    mov x0, x19
    ADR x2, \fn
    bl rt_new
    mov x21, x0
.if \prob
    JGET x20, "probability", _jd_f32
    str s0, [x21, #RT_PROB]
.endif
    mov x0, x21
    LEAVE
.endm
rc_block:
    RULEOF _fc_blocks, "block", re_states, 0
rc_state:
    RULEOF _fc_state, "block_state", re_states, 0
rc_tag:
    RULEOF _dk_tagset, "tag", re_states, 0
rc_rblock:
    RULEOF _fc_blocks, "block", re_random, 1
rc_rstate:
    RULEOF _fc_state, "block_state", re_random, 1
rc_not:
    ENTER
    mov x19, x0
    JARG x19, x1, "rule"
    bl _fc_rule
    mov x20, x0
    NEWOBJ x19, BP_SIZE, be_not
    str x20, [x0, #BP_BS]
    LEAVE
rc_all:
    ADR x2, re_all
    b 1f
rc_any:
    ADR x2, re_any
1:  ADR x3, _fc_rule
    CSTR x4, "rules"
    b oblist
; as be_all and be_any, but with the state in w6
re_all:
    mov w7, #1
    b 1f
re_any:
    mov w7, #0
1:  stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x2
    mov w20, w7
    ldr w21, [x2, #BP_DX]
    add x22, x2, #BP_LIST
    stp x0, x1, [sp, #48]
    stp w3, w4, [sp, #64]
    stp w5, w6, [sp, #72]
2:  cbz w21, 3f
    sub w21, w21, #1
    ldr x2, [x22], #8
    ldp x0, x1, [sp, #48]
    ldp w3, w4, [sp, #64]
    ldp w5, w6, [sp, #72]
    ldr x16, [x2]
    blr x16
    cmp w0, w20
    b.eq 2b
    b 4f
3:  mov w0, w20
4:  ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #80
    ret

; ---------------------------------------------------------------------------------------------------
; Block state providers (state_provider.rs). Evaluators return the state in w0, or -1 for none.
; ---------------------------------------------------------------------------------------------------
.set SP_W, 8            ; u32 state, count, or 0..5 a fixed direction, 6 a random one
.set SP_PTR, 16         ; inner provider
.set SP_P2, 24          ; int provider
.set SP_NAME, 32        ; cstr property
.set SP_SIZE, 48
.set SP_LIST, 16        ; u32 states of random_block
; noise providers
.set SN_NS, 16          ; NS*
.set SN_SCALE, 24       ; f32
.set SN_THR, 28         ; f32 threshold
.set SN_CHANCE, 32      ; f32 high chance
.set SN_DEF, 36         ; u32 default state
.set SN_A, 40           ; {u32 count, u32 states...}*: states, or low states
.set SN_B, 48           ; high states
.set SN_SLOW, 56        ; NS*
.set SN_SSCALE, 64      ; f32
.set SN_VMIN, 68        ; i32 variety
.set SN_VMAX, 72
.set SN_SIZE, 80

; _fe_state(DW*, XR*, SP*, w3 x, w4 y, w5 z) -> w0 state: the block that is there when the provider has none
FN _fe_state
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x0, [sp, #16]
    stp w3, w4, [sp, #24]
    str w5, [sp, #32]
    ldr x16, [x2]
    blr x16
    tbnz w0, #31, 1f
    ldp x29, x30, [sp], #48
    ret
1:  ldr x0, [sp, #16]
    ldp w1, w2, [sp, #24]
    ldr w3, [sp, #32]
    ldp x29, x30, [sp], #48
    b _dc_get

se_simple:
    ldr w0, [x2, #SP_W]
    ret
se_block:                           ; one draw, none when the list is empty
    ldr w6, [x2, #SP_W]
    cbz w6, 1f
    mov x17, x30
    mov x0, x1
    mov w1, w6
    bl _dk_bound
    add x2, x2, #SP_LIST
    ldr w0, [x2, w0, uxtw #2]
    ret x17
1:  mov w0, #-1
    ret
se_rotated:                         ; the direction is drawn before the inner state
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldr w6, [x2, #SP_W]
    cmp w6, #6
    b.ne 1f
    mov x7, x0
    mov x0, x1
    mov w8, w1
    mov x8, x1
    mov w1, #6
    bl _dk_bound
    mov w6, w0
    mov x0, x7
    mov x1, x8
1:  str w6, [sp, #24]
    ldr x2, [x2, #SP_PTR]
    bl _fe_state
    ldr x2, [sp, #16]
    ldr w1, [sp, #24]
    ldp x29, x30, [sp], #32
    ldr x2, [x2, #DW_DD]
    b dk_rotate
se_rint:
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    ldr x2, [x21, #SP_PTR]
    bl _fe_state
    mov w25, w0
    mov w1, w0
    ldr x0, [x19, #DW_DD]
    ldr x2, [x21, #SP_NAME]
    bl _dk_prop
    cbz x0, 8f
    mov x26, x0
    mov w27, w1                     ; index of the value it has
    mov x0, x26
    bl dk_intmin
    tbnz w0, #31, 8f                ; not a property of numbers
    str w0, [sp]
    ; the range of the provider must lie inside that of the property: then one sample, otherwise nothing
    ldr x2, [x21, #SP_P2]
    ldp w9, w10, [x2, #IP_MIN]
    ldrh w11, [x26, #PR_NVALS]
    add w11, w11, w0
    sub w11, w11, #1                ; highest value
    cmp w10, w11
    b.gt 8f
    sub w12, w0, #1
    cmp w9, w12
    b.gt 1f
    cmp w10, w12
    b.ge 8f
1:  mov x0, x19
    mov x1, x20
    mov w3, w22
    mov w4, w23
    mov w5, w24
    bl _fe_int
    ldr w9, [sp]
    subs w0, w0, w9
    b.lt 9f
    sub w0, w0, w27
    ldrh w9, [x26, #PR_STRIDE]
    madd w25, w0, w9, w25
8:  mov w0, w25
    LEAVE
9:  mov x0, x19
    bl _dc_fail

; rule_based: {u32 count, then predicate, provider pairs at SP_LIST}, the fallback or NULL at the end
se_rules:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w22, w3
    mov w23, w4
    mov w24, w5
    ldr w25, [x2, #SP_W]
    add x21, x2, #SP_LIST
1:  cbz w25, 2f
    sub w25, w25, #1
    ldp x2, x26, [x21], #16
    mov x0, x19
    mov x1, x20
    mov w3, w22
    mov w4, w23
    mov w5, w24
    bl _fe_pred
    cbz w0, 1b
    mov x0, x19
    mov x1, x20
    mov x2, x26
    mov w3, w22
    mov w4, w23
    mov w5, w24
    bl _fe_state_opt
    tbnz w0, #31, 1b
    LEAVE
2:  ldr x2, [x21]
    mov w0, #-1
    cbz x2, 3f
    mov x0, x19
    mov x1, x20
    mov w3, w22
    mov w4, w23
    mov w5, w24
    bl _fe_state_opt
3:  LEAVE

; sn_fast(x2 object, x, y, z) -> s0: positions times scale in f64
sn_fast:
    ldr s4, [x2, #SN_SCALE]
    ldr x0, [x2, #SN_NS]
    fcvt d4, s4
    scvtf d0, w3
    scvtf d1, w4
    scvtf d2, w5
    fmul d0, d0, d4
    fmul d1, d1, d4
    fmul d2, d2, d4
    b _ns_get3
; sn_slow: the products are f32
sn_slow:
    ldr s4, [x2, #SN_SSCALE]
    ldr x0, [x2, #SN_SLOW]
    scvtf s0, w3
    scvtf s1, w4
    scvtf s2, w5
    fmul s0, s0, s4
    fmul s1, s1, s4
    fmul s2, s2, s4
    fcvt d0, s0
    fcvt d1, s1
    fcvt d2, s2
    b _ns_get3
; sn_index(s0 noise, w1 count) -> w0 index of the noise value in a list. Leaf.
sn_index:
    fmov s1, #1.0
    fadd s0, s1, s0
    fmov s1, #2.0
    fdiv s0, s0, s1
    MOV32 w9, 0x3f7ff972            ; 0.9999
    fmov s1, w9
    fcmp s0, #0.0
    fmov s2, wzr
    fcsel s0, s2, s0, mi
    fcmp s0, s1
    fcsel s0, s1, s0, gt
    ucvtf s1, w1
    fmul s0, s0, s1
    fcvtzu w0, s0
    ret
se_noise:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x2, [sp, #16]
    bl sn_fast
    ldr x2, [sp, #16]
    ldr x2, [x2, #SN_A]
    ldr w1, [x2], #4
    bl sn_index
    ldr w0, [x2, w0, uxtw #2]
    ldp x29, x30, [sp], #32
    ret
se_threshold:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x1, x2, [sp, #16]
    bl sn_fast
    ldp x1, x2, [sp, #16]
    ldp x29, x30, [sp], #32
    ldr s1, [x2, #SN_THR]
    ldr x6, [x2, #SN_A]
    fcmp s0, s1
    b.mi 1f
    XRFLOAT x1
    ldr s1, [x2, #SN_CHANCE]
    ldr x6, [x2, #SN_B]
    fcmp s0, s1
    b.mi 1f
    ldr w0, [x2, #SN_DEF]
    ret
1:  mov x17, x30
    mov x0, x1
    ldr w1, [x6], #4
    bl _dk_bound
    ldr w0, [x6, w0, uxtw #2]
    ret x17
se_dual:
    ENTER
    mov x19, x0
    mov x21, x2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    bl sn_slow
    ; how many different states there are here
    fcvt d0, s0
    fmov d1, #1.0
    fadd d0, d0, d1
    fmov d2, #2.0
    fdiv d0, d0, d2
    ldp w9, w10, [x21, #SN_VMIN]
    add w10, w10, #1
    scvtf d3, w9
    scvtf d4, w10
    fsub d5, d4, d3
    fmul d5, d0, d5
    fadd d5, d3, d5
    fcmp d0, #0.0
    fcsel d5, d3, d5, mi
    fcmp d0, d1
    fcsel d5, d4, d5, gt
    fcvtzs w25, d5
    cmp w25, #0
    b.le 9f
    mov x2, x21
    mov w3, w22
    mov w4, w23
    mov w5, w24
    bl sn_fast
    mov w1, w25
    bl sn_index
    MOV32 w9, 54545
    madd w3, w0, w9, w22
    MOV32 w9, 34234
    madd w5, w0, w9, w24
    mov w4, w23
    mov x2, x21
    bl sn_slow
    ldr x2, [x21, #SN_A]
    ldr w1, [x2], #4
    bl sn_index
    ldr w0, [x2, w0, uxtw #2]
    LEAVE
9:  mov x0, x19
    bl _dc_fail

; _fc_prov(DD*, JN* or NULL) -> SP* or NULL. A state ("name" or {id, properties}), the name of a provider in the
; data pack, or an object with a type.
FN _fc_prov
    cbnz x1, 1f
    mov x0, #0
    ret
1:  ENTER 128
    mov x19, x0
    mov x20, x1
    ldrb w9, [x20, #JN_TYPE]
    cmp w9, #JT_STR
    b.ne 3f
    ; a name: providers of the data pack come first
    mov x0, x20
    mov x1, sp
    mov w2, #128
    bl _jd_id
    CSTR x0, "block_state_provider"
    mov x1, sp
    bl _jd_file_opt
    cbz x0, 4f
    mov x21, x0
    mov x1, x0
    mov x0, x19
    bl _fc_prov
    mov x22, x0
    mov x0, x21
    bl _free
    mov x0, x22
    LEAVE
3:  JOPT x20, "type"
    cbz x0, 4f
    mov x0, x19
    mov x1, x20
    ADR x2, sp_types
    CSTR x3, "block state provider"
    CSTR x4, "type"
    bl _dk_type
    LEAVE
4:  NEWOBJ x19, 16, se_simple
    mov x21, x0
    mov x0, x19
    mov x1, x20
    bl _fc_state
    str w0, [x21, #SP_W]
    mov x0, x21
    LEAVE

    .section __DATA,__const
    .p2align 3
sp_types:
    TYP "simple", sc_simple
    TYP "weighted", sc_weighted
    TYP "random_block", sc_block
    TYP "rotated", sc_rotated
    TYP "randomized_int", sc_rint
    TYP "rule_based", sc_rules
    TYP "noise", sc_noise
    TYP "noise_threshold", sc_threshold
    TYP "dual_noise", sc_dual
    TYPEND

sc_simple:
    ENTER
    mov x19, x0
    mov x20, x1
    NEWOBJ x19, 16, se_simple
    mov x21, x0
    JARG x19, x20, "state"
    bl _fc_state
    str w0, [x21, #SP_W]
    mov x0, x21
    LEAVE
sc_weighted:
    ENTER
    mov x19, x0
    JARG x19, x1, "entries"
    ADR x2, ev_wstate
    ADR x3, _fc_state
    mov w4, #1
    bl wl_new
    LEAVE
sc_block:
    ENTER
    mov x19, x0
    mov x20, x1
    JARG x19, x20, "blocks"
    bl _fc_blocklist
    mov x22, x0
    ldr w9, [x22], #4
    mov w23, w9
    lsl w1, w9, #2
    add w1, w1, #SP_LIST
    mov x0, x19
    ADR x2, se_block
    bl _dk_obj
    str w23, [x0, #SP_W]
    add x10, x0, #SP_LIST
    ldr x11, [x19, #DD_BLOCKS]
    mov w12, #BK_SIZE
1:  cbz w23, 2f
    ldr w9, [x22], #4
    umaddl x9, w9, w12, x11
    ldr w9, [x9, #BK_DEFAULT]
    str w9, [x10], #4
    sub w23, w23, #1
    b 1b
2:  LEAVE
sc_rotated:
    ENTER
    mov x19, x0
    mov x20, x1
    NEWOBJ x19, SP_SIZE, se_rotated
    mov x21, x0
    mov w9, #6
    str w9, [x21, #SP_W]
    JOPT x20, "direction"
    cbz x0, 1f
    bl _dk_dir
    str w0, [x21, #SP_W]
1:  JARG x19, x20, "state"
    bl _fc_prov
    str x0, [x21, #SP_PTR]
    mov x0, x21
    LEAVE
sc_rint:
    ENTER
    mov x19, x0
    mov x20, x1
    NEWOBJ x19, SP_SIZE, se_rint
    mov x21, x0
    JARG x19, x20, "source"
    bl _fc_prov
    str x0, [x21, #SP_PTR]
    JARG x19, x20, "values"
    bl _fc_int
    str x0, [x21, #SP_P2]
    JARG x19, x20, "property"
    bl _dk_text
    str x0, [x21, #SP_NAME]
    mov x0, x21
    LEAVE
sc_rules:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, x20
    CSTR x1, "rules"
    bl _jd_need
    mov x22, x0
    ldr w9, [x22, #JN_COUNT]
    lsl w1, w9, #4
    add w1, w1, #SP_LIST + 8
    mov x0, x19
    ADR x2, se_rules
    bl _dk_obj
    mov x21, x0
    ldr w9, [x22, #JN_COUNT]
    str w9, [x21, #SP_W]
    add x23, x21, #SP_LIST
    ldr x22, [x22, #JN_CHILD]
1:  cbz x22, 2f
    JARG x19, x22, "if_true"
    bl _fc_pred
    str x0, [x23], #8
    JARG x19, x22, "then"
    bl _fc_prov
    str x0, [x23], #8
    ldr x22, [x22, #JN_NEXT]
    b 1b
2:  JOPT x20, "fallback"
    mov x1, x0
    mov x0, x19
    bl _fc_prov
    str x0, [x23]
    mov x0, x21
    LEAVE

; sn_states(DD*, JN* array of states) -> {u32 count, u32 states...}
sn_states:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w9, [x20, #JN_COUNT]
    cbz w9, Lno_provider
    add w1, w9, #1
    lsl w1, w1, #2
    bl _fc_alloc
    mov x21, x0
    ldr w9, [x20, #JN_COUNT]
    str w9, [x21]
    add x22, x21, #4
    ldr x20, [x20, #JN_CHILD]
1:  cbz x20, 2f
    mov x0, x19
    mov x1, x20
    bl _fc_state
    str w0, [x22], #4
    ldr x20, [x20, #JN_NEXT]
    b 1b
2:  mov x0, x21
    LEAVE
; sn_new(DD*, JN*, x2 evaluator) -> object with SN_NS and SN_SCALE
sn_new:
    ENTER GR_SIZE
    mov x19, x0
    mov x20, x1
    mov w1, #SN_SIZE
    bl _dk_obj
    mov x21, x0
    mov w22, #0
1:  ; WorldgenRandom over LegacyRandom(seed), the same for both noises
    JGET x20, "seed", _jd_i32
    sxtw x1, w0
    mov x0, sp
    mov w2, #1
    bl _gr_seed
    mov x0, x20
    CSTR x1, "noise"
    CSTR x9, "slow_noise"
    cmp w22, #0
    csel x1, x1, x9, eq
    bl _jd_get
    cbz x0, 2f
    mov x1, sp
    bl _ns_json
    mov w9, #SN_NS
    mov w10, #SN_SLOW
    cmp w22, #0
    csel w9, w9, w10, eq
    str x0, [x21, w9, uxtw]
2:  add w22, w22, #1
    cmp w22, #2
    b.ne 1b
    JGET x20, "scale", _jd_f32
    str s0, [x21, #SN_SCALE]
    mov x0, x21
    LEAVE
.macro SNHEAD fn
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x2, \fn
    bl sn_new
    mov x21, x0
.endm
sc_noise:
    SNHEAD se_noise
    JARG x19, x20, "states"
    bl sn_states
    str x0, [x21, #SN_A]
    mov x0, x21
    LEAVE
sc_threshold:
    SNHEAD se_threshold
    JGET x20, "threshold", _jd_f32
    str s0, [x21, #SN_THR]
    JGET x20, "high_chance", _jd_f32
    str s0, [x21, #SN_CHANCE]
    JARG x19, x20, "default_state"
    bl _fc_state
    str w0, [x21, #SN_DEF]
    JARG x19, x20, "low_states"
    bl sn_states
    str x0, [x21, #SN_A]
    JARG x19, x20, "high_states"
    bl sn_states
    str x0, [x21, #SN_B]
    mov x0, x21
    LEAVE
sc_dual:
    SNHEAD se_dual
    JGET x20, "slow_scale", _jd_f32
    str s0, [x21, #SN_SSCALE]
    JARG x19, x20, "states"
    bl sn_states
    str x0, [x21, #SN_A]
    ; variety: a number, [min, max] or {min_inclusive, max_inclusive}
    mov x0, x20
    CSTR x1, "variety"
    bl _jd_need
    mov x22, x0
    ldrb w9, [x22, #JN_TYPE]
    cmp w9, #JT_NUM
    b.ne 1f
    bl _jd_i32
    stp w0, w0, [x21, #SN_VMIN]
    b 3f
1:  cmp w9, #JT_ARR
    b.ne 2f
    ldr x22, [x22, #JN_CHILD]
    mov x0, x22
    bl _jd_i32
    str w0, [x21, #SN_VMIN]
    ldr x0, [x22, #JN_NEXT]
    bl _jd_i32
    str w0, [x21, #SN_VMAX]
    b 3f
2:  JGET x22, "min_inclusive", _jd_i32
    str w0, [x21, #SN_VMIN]
    JGET x22, "max_inclusive", _jd_i32
    str w0, [x21, #SN_VMAX]
3:  mov x0, x21
    LEAVE

; ---------------------------------------------------------------------------------------------------
; Properties of states
; ---------------------------------------------------------------------------------------------------

; _dk_prop(DD*, w1 state, cstr name) -> x0 PR* or NULL, w1 index of the value the state has
FN _dk_prop
    ENTER
    mov w20, w1
    mov x21, x2
    ldr x9, [x0, #DD_STATES]
    mov w10, #ST_SIZE
    umaddl x9, w1, w10, x9
    ldrh w9, [x9, #ST_BLOCK]
    ldr x10, [x0, #DD_BLOCKS]
    add x22, x10, x9, lsl #6        ; BK_SIZE = 64
    ldrh w23, [x22, #BK_NPROPS]
    cbz w23, 8f
    mov w0, #SEC_PROPS
    mov x1, #0
    bl _pack_sec
    ldr w9, [x22, #BK_PROP0]
    add x24, x0, x9, lsl #4         ; PR_SIZE = 16
1:  ldr w0, [x24, #PR_NAME]
    bl _pack_str
    mov x1, x21
    bl _strcmp
    cbz w0, 2f
    add x24, x24, #PR_SIZE
    subs w23, w23, #1
    b.ne 1b
8:  mov x0, #0
    mov w1, #0
    LEAVE
2:  ldr w9, [x22, #BK_FIRST]
    sub w9, w20, w9
    ldrh w10, [x24, #PR_STRIDE]
    ldrh w11, [x24, #PR_NVALS]
    udiv w9, w9, w10
    udiv w12, w9, w11
    msub w1, w12, w11, w9
    mov x0, x24
    LEAVE

; dk_pval(PR*, w1 index) -> text of a value
dk_pval:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr w9, [x0, #PR_VAL0]
    add w9, w9, w1
    str w9, [sp, #16]
    mov w0, #SEC_PVALS
    mov x1, #0
    bl _pack_sec
    ldr w9, [sp, #16]
    ldr w0, [x0, w9, uxtw #2]
    ldp x29, x30, [sp], #32
    b _pack_str
; dk_intmin(PR*) -> w0 lowest value of an integer property, -1 when its values are not numbers
dk_intmin:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, #0
    bl dk_pval
    mov w9, #0
1:  ldrb w10, [x0], #1
    cbz w10, 2f
    sub w10, w10, #'0'
    cmp w10, #9
    b.hi 3f
    mov w11, #10
    madd w9, w9, w11, w10
    b 1b
3:  mov w9, #-1
2:  mov w0, w9
    ldp x29, x30, [sp], #16
    ret

; dk_rotate(w0 state, w1 direction, DD*) -> w0: turns "axis" (x, y and z) and "facing" (all six, or the four
; horizontal ones for a horizontal direction). Other states stay as they are.
dk_rotate:
    ENTER
    mov w19, w0
    mov w20, w1
    mov x21, x2
    ldr x9, [x21, #DD_SF]
    ldr w9, [x9, w19, uxtw #2]
    tst w9, #SFL_AXIS3
    b.eq 1f
    mov w0, w19
    CSTR x1, "axis"
    ADR x2, dk_axes
    lsr w9, w20, #1
    add x2, x2, w9, uxtw #1
    bl _st_with
    mov w19, w0
1:  mov x0, x21
    mov w1, w19
    CSTR x2, "facing"
    bl _dk_prop
    cbz x0, 3f
    ldrh w9, [x0, #PR_NVALS]
    cmp w9, #6
    b.eq 2f
    cmp w9, #4
    ccmp w20, #2, #0, eq
    b.lo 3f
2:  mov w0, w19
    CSTR x1, "facing"
    ADR x2, dk_dirnames
    ldr x2, [x2, w20, uxtw #3]
    bl _st_with
    mov w19, w0
3:  mov w0, w19
    LEAVE
    .section __TEXT,__const
dk_axes: .asciz "y"
    .asciz "z"
    .asciz "x"
    .text

; ---------------------------------------------------------------------------------------------------
; Tables of the world: flags and heightmap bits per state (tree_blocks.rs, heightmap.rs)
; ---------------------------------------------------------------------------------------------------

; tb_or(DD*, BS*, w2 flags): sets flags for the members of a block set. Leaf.
tb_or:
    ldr x9, [x0, #DD_SF]
    ldr w10, [x0, #DD_NSTATES]
    mov w11, #0
1:  BSHAS x1, 11, 12, 13
    b.eq 2f
    ldr w12, [x9, w11, uxtw #2]
    orr w12, w12, w2
    str w12, [x9, w11, uxtw #2]
2:  add w11, w11, #1
    cmp w11, w10
    b.ne 1b
    ret
; tb_names(DD*, x1 table of {cstr, flag, 1 for a tag}): tb_or for each name
tb_names:
    ENTER
    mov x19, x0
    mov x20, x1
1:  ldr x21, [x20]
    cbz x21, 9f
    mov x0, x19
    bl bs_new
    mov x22, x0
    ldr w9, [x20, #12]
    cbz w9, 2f
    mov x0, x22
    mov x1, x19
    mov x2, x21
    bl bs_addtag
    b 3f
2:  mov x0, x21
    bl _blk_find
    tbnz w0, #31, 3f
    mov w2, w0
    mov x0, x22
    mov x1, x19
    bl bs_addblock
3:  mov x0, x19
    mov x1, x22
    ldr w2, [x20, #8]
    bl tb_or
    mov x0, x22
    bl _free
    add x20, x20, #16
    b 1b
9:  LEAVE

.macro TBN name, flag, tag
    .section __TEXT,__cstring,cstring_literals
Ltbn\@: .asciz "minecraft:\name"
    .section __DATA,__const
    .quad Ltbn\@
    .long \flag, \tag
.endm
    .section __DATA,__const
    .p2align 3
tb_flags:
    TBN "leaves", SFL_LEAVES, 1
    TBN "replaceable_by_trees", SFL_TREEREPL, 1
    TBN "logs", SFL_LOGS, 1
    TBN "prevents_nearby_leaf_decay", SFL_KEEPLEAF, 1
    TBN "replaceable_by_mushrooms", SFL_MUSHREPL, 1
    TBN "fire", SFL_FIRE, 1
    TBN "base_stone_overworld", SFL_BASESTONE, 1
    TBN "features_cannot_replace", SFL_CANNOTREPL, 1
    TBN "vine", SFL_VINE, 0
    TBN "water", SFL_WATERBLOCK | SFL_LIQUID, 0
    TBN "lava", SFL_LIQUID, 0
    TBN "shelf_mushroom", SFL_SHELF, 0
    TBN "sculk", SFL_SCULKBLOCK, 0
    TBN "sculk_catalyst", SFL_SCULKBLOCK, 0
    TBN "moving_piston", SFL_SCULKBLOCK, 0
    TBN "sculk_vein", SFL_SCULKVEIN, 0
    TBN "chest", SFL_CHEST, 0
    TBN "spawner", SFL_SPAWNER, 0
    .quad 0
    .text

; tb_or1(DD*, cstr block, w2 flag): the flag for the block's default state only
tb_or1:
    ENTER
    mov x19, x0
    mov w20, w2
    mov x0, x1
    bl _st_find
    tbnz w0, #31, 1f
    ldr x9, [x19, #DD_SF]
    ldr w10, [x9, w0, uxtw #2]
    orr w10, w10, w20
    str w10, [x9, w0, uxtw #2]
1:  LEAVE

.zerofill __DATA,__bss,tb_sf,8,3    ; the tables depend on the data pack alone, so all worlds share them
.zerofill __DATA,__bss,tb_opq,8,3

; _dk_tables(DD*): fills DD_NSTATES to DD_OPQ, the default states and DD_CTX. Needs DD_WG.
FN _dk_tables
    ENTER 16
    mov x19, x0
    mov w0, #SEC_BLOCKS
    mov x1, #0
    bl _pack_sec
    str x0, [x19, #DD_BLOCKS]
    mov w0, #SEC_BIOMES
    add x1, sp, #0
    bl _pack_sec
    str x0, [x19, #DD_BIOMES]
    ldr x9, [sp]
    lsr x9, x9, #6                  ; BI_SIZE
    str w9, [x19, #DD_NBIOMES]
    mov w0, #SEC_STATES
    add x1, sp, #0
    bl _pack_sec
    str x0, [x19, #DD_STATES]
    ldr x9, [sp]
    mov x10, #ST_SIZE
    udiv x20, x9, x10
    str w20, [x19, #DD_NSTATES]
    add w9, w20, #63
    lsr w9, w9, #6
    str w9, [x19, #DD_NWORDS]
.macro DEFSTATE name, at
    CSTR x0, "minecraft:\name"
    bl _st_find
    str w0, [x19, #\at]
.endm
    DEFSTATE "air", DD_AIR
    DEFSTATE "void_air", DD_VOID
    DEFSTATE "water", DD_WATER
    DEFSTATE "lava", DD_LAVA
    ; heights that anchors count from: where the generator's range and the dimension overlap
    ldr x9, [x19, #DD_WG]
    ldr w10, [x9, #WG_MINY]
    ldr w11, [x9, #WG_DMINY]
    cmp w10, w11
    csel w10, w10, w11, gt
    ldr w11, [x9, #WG_HEIGHT]
    ldr w12, [x9, #WG_DHEIGHT]
    cmp w11, w12
    csel w11, w11, w12, lt
    ldr w12, [x9, #WG_SEA]
    stp w10, w11, [x19, #DD_CTX]
    str w12, [x19, #DD_CTX + 8]

    ADR x21, tb_sf
    ADR x22, tb_opq
    ldr x0, [x21]
    ldr x1, [x22]
    stp x0, x1, [x19, #DD_SF]
    cbnz x0, 9f
    mov x0, x20
    mov x1, #4
    bl _calloc
    cbz x0, 8f
    str x0, [x21]
    str x0, [x19, #DD_SF]
    mov x0, x20
    mov x1, #1
    bl _calloc
    cbz x0, 8f
    str x0, [x22]
    str x0, [x19, #DD_OPQ]
    ; flags that the state records hold
    ldr x23, [x19, #DD_STATES]
    ldr x24, [x19, #DD_SF]
    mov w25, #0
1:  ldr w9, [x23, #ST_FLAGS]
    mov w10, #0
.macro CARRY from, to
    tst w9, #\from
    mov w11, #\to
    csel w11, w11, wzr, ne
    orr w10, w10, w11
.endm
    CARRY SF_AIR, SFL_AIR
    CARRY SF_REPLACEABLE, SFL_REPLACEABLE
    CARRY SF_SOLIDRENDER, SFL_SOLIDRENDER
    CARRY SF_LEGACYSOLID, SFL_SOLID
    ldrb w12, [x23, #ST_FLUID]
    cbz w12, 2f
    ldrb w13, [x23, #ST_FLEVEL]
    MOV32 w14, (SFL_WATER | SFL_FLUID)
    MOV32 w15, (SFL_LAVA | SFL_FLUID)
    cmp w12, #1
    csel w14, w14, w15, eq
    orr w10, w10, w14
    and w14, w13, #0x7f
    cmp w14, #8
    b.ne 2f
    orr w10, w10, #SFL_FLUID8
2:  str w10, [x24, w25, uxtw #2]
    add x23, x23, #ST_SIZE
    add w25, w25, #1
    cmp w25, w20
    b.ne 1b
    ; properties
    mov w25, #0
3:  mov w0, w25
    CSTR x1, "persistent"
    bl _st_get_str
    cbz x0, 4f
    ldrb w9, [x0]
    cmp w9, #'t'
    b.ne 4f
    ldr w9, [x24, w25, uxtw #2]
    orr w9, w9, #SFL_PERSISTENT
    str w9, [x24, w25, uxtw #2]
4:  mov w0, w25
    CSTR x1, "waterlogged"
    bl _st_get_str
    cbz x0, 5f
    ldrb w9, [x0]
    ldr w10, [x24, w25, uxtw #2]
    orr w10, w10, #SFL_WATERLOGGABLE
    orr w11, w10, #SFL_WATERLOGGED
    cmp w9, #'t'
    csel w10, w10, w11, ne
    str w10, [x24, w25, uxtw #2]
5:  mov x0, x19
    mov w1, w25
    CSTR x2, "axis"
    bl _dk_prop
    cbz x0, 6f
    ldrh w9, [x0, #PR_NVALS]
    cmp w9, #3
    b.ne 6f
    ldr w9, [x24, w25, uxtw #2]
    orr w9, w9, #SFL_AXIS3
    str w9, [x24, w25, uxtw #2]
6:  add w25, w25, #1
    cmp w25, w20
    b.ne 3b
    mov x0, x19
    ADR x1, tb_flags
    bl tb_names
.macro ONE name, flag
    mov x0, x19
    CSTR x1, "minecraft:\name"
    MOV32 w2, \flag
    bl tb_or1
.endm
    ONE "brown_mushroom", SFL_PPSELF
    ONE "red_mushroom", SFL_PPSELF
    ONE "soul_sand", SFL_PPABOVE
    ONE "magma_block", SFL_PPABOVE
    mov x0, x19
    bl tb_sources
    mov x0, x19
    bl tb_heights
9:  LEAVE
8:  CSTR x0, "decoration: out of memory"
    b _rt_panic

; tb_sources(DD*): SFL_FLUIDSRC and SFL_WATERSRC. A source is a fluid of amount 8 that does not fall and is not
; the flowing kind; only the liquid's own block with level 0 and waterlogged blocks have one.
tb_sources:
    ldr x9, [x0, #DD_SF]
    ldr x10, [x0, #DD_STATES]
    ldr w11, [x0, #DD_NSTATES]
1:  ldr w12, [x9]
    tst w12, #SFL_FLUID
    b.eq 2f
    ldrb w13, [x10, #ST_FLEVEL]
    cmp w13, #8                     ; bit 7 = falling
    b.ne 2f
    orr w12, w12, #SFL_FLUIDSRC
    tst w12, #SFL_WATER
    b.eq 3f
    orr w12, w12, #SFL_WATERSRC
3:  str w12, [x9]
2:  add x9, x9, #4
    add x10, x10, #ST_SIZE
    subs w11, w11, #1
    b.ne 1b
    ret

; tb_heights(DD*): DD_OPQ
tb_heights:
    ENTER
    mov x19, x0
    bl bs_new
    mov x20, x0
    mov x1, x19
    CSTR x2, "minecraft:blocks_motion_in_heightmap"
    bl bs_addtag
    mov x0, x19
    bl bs_new
    mov x21, x0
    mov x1, x19
    CSTR x2, "minecraft:blocks_motion_in_heightmap_no_leaves"
    bl bs_addtag
    ldr x9, [x19, #DD_SF]
    ldr x10, [x19, #DD_OPQ]
    ldr w11, [x19, #DD_NSTATES]
    mov w1, #0
1:  ldr w12, [x9, w1, uxtw #2]
    tst w12, #SFL_AIR
    mov w13, #(1<<PH_SURFACE_WG | 1<<PH_SURFACE)
    csel w13, w13, wzr, eq
    tst w12, #SFL_FLUID
    mov w14, #(1<<PH_MOTION | 1<<PH_NOLEAVES)
    csel w14, w14, wzr, ne
    orr w13, w13, w14
    BSHAS x20, 1, 14, 15
    mov w14, #(1<<PH_FLOOR_WG | 1<<PH_FLOOR | 1<<PH_MOTION)
    csel w14, w14, wzr, ne
    orr w13, w13, w14
    BSHAS x21, 1, 14, 15
    mov w14, #(1<<PH_NOLEAVES)
    csel w14, w14, wzr, ne
    orr w13, w13, w14
    strb w13, [x10, w1, uxtw]
    add w1, w1, #1
    cmp w1, w11
    b.ne 1b
    mov x0, x20
    bl _free
    mov x0, x21
    bl _free
    LEAVE
