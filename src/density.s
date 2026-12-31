; Density functions: compiles the worldgen JSON of the player's data into a graph and evaluates it, with the
; bits of Horizon's horizon-core::density (graph/compiler.rs, interpolation.rs, spline.rs, noise/*.rs).
; Also here because every worldgen module needs them: a JSON tree (_jd_*), a random source of either kind
; (_gr_*, _pr_*) and named noises (_ns_*). docs/PARITY-worldgen.md explains the design.
;
; Building a graph is single-threaded. Afterwards the graph is read-only; each thread evaluates with its
; own context (_dn_new), which holds the caches and all scratch memory.
.include "macros.inc"
.include "contract.inc"
.include "worldgen.inc"

.section __TEXT,__const
.p2align 6
Lnk_consts:
; top byte of twice the gradient, by gradient index 0..15: x, y, z (perlin.rs GRADIENTS; see noise.s)
    .byte 0x40,0xC0,0x40,0xC0, 0x40,0xC0,0x40,0xC0, 0,0,0,0,             0x40,0,0xC0,0
    .byte 0x40,0x40,0xC0,0xC0, 0,0,0,0,             0x40,0xC0,0x40,0xC0, 0x40,0xC0,0x40,0xC0
    .byte 0,0,0,0,             0x40,0x40,0xC0,0xC0, 0x40,0x40,0xC0,0xC0, 0,0x40,0,0xC0
; spread bytes 0..3 and 4..7 to the top of four float lanes (255 gives 0)
    .byte 255,255,255,0, 255,255,255,1, 255,255,255,2, 255,255,255,3
    .byte 255,255,255,4, 255,255,255,5, 255,255,255,6, 255,255,255,7
Lns_consts:
    .double 0.2702247831245211      ; expected deviation of one octave
    .quad 0x3fd5555555555555        ; 1.0 / 3.0
    .quad 0x3ff6a09e667f3bcd        ; sqrt(2)
    .double 1.0181268882175227      ; frequency ratio of the second noise
Lbl_consts:
    .double 684.412
    .double 0.9999847412109375
    .double 12.75
.text

; ---------------------------------------------------------------------------------------------------
; JSON tree
; ---------------------------------------------------------------------------------------------------

; _jd_parse(text, u64 len) -> JN* root, one malloc block: free it with _free. Panics on malformed text.
FN _jd_parse
    ENTER
    mov x19, x0
    add x20, x0, x1
    ; every value follows '[', '{' or ',' or is the root
    mov x9, x0
    mov x10, #2
    mov w12, #'['
    mov w13, #'{'
1:  cmp x9, x20
    b.hs 2f
    ldrb w11, [x9], #1
    cmp w11, #','
    ccmp w11, w12, #4, ne
    ccmp w11, w13, #4, ne
    cinc x10, x10, eq
    b 1b
2:  mov x0, x10
    mov x1, #JN_SIZE
    bl _wa_calloc
    cbz x0, Ljd_bad
    mov x21, x0
    mov x22, x0
    bl jd_value
    mov x0, x22
    LEAVE
Ljd_bad:
    CSTR x0, "_jd_parse: malformed JSON"
    b _rt_panic

; x19 = next character that is not white space, w9 = that character. x20 = end. Keeps x0-x8.
Ljd_ws:
1:  cmp x19, x20
    b.hs Ljd_bad
    ldrb w9, [x19]
    cmp w9, #' '
    b.hi 2f
    add x19, x19, #1
    b 1b
2:  ret

; Parses a value at x19 into the free node x21, which moves on. -> x0 = node. Recursive.
jd_value:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x23, x24, [sp, #16]
    stp x25, x26, [sp, #32]
    mov x23, x21
    add x21, x21, #JN_SIZE
    bl Ljd_ws
    str x19, [x23, #JN_PTR]
    cmp w9, #'{'
    b.eq Ljd_obj
    cmp w9, #'['
    b.eq Ljd_arr
    cmp w9, #'"'
    b.eq Ljd_str
    ; number, true, false or null: up to a delimiter
    mov w10, #JT_NUM
    cmp w9, #'t'
    mov w11, #JT_TRUE
    csel w10, w11, w10, eq
    cmp w9, #'f'
    mov w11, #JT_FALSE
    csel w10, w11, w10, eq
    cmp w9, #'n'
    mov w11, #JT_NULL
    csel w10, w11, w10, eq
    strb w10, [x23, #JN_TYPE]
    mov x11, x19
    mov w12, #']'
    mov w13, #'}'
1:  cmp x19, x20
    b.hs 2f
    ldrb w9, [x19]
    cmp w9, #' '
    b.ls 2f
    cmp w9, #','
    ccmp w9, w12, #4, ne
    ccmp w9, w13, #4, ne
    b.eq 2f
    add x19, x19, #1
    b 1b
2:  subs x9, x19, x11
    b.eq Ljd_bad
    str w9, [x23, #JN_LEN]
    b Ljd_ret
Ljd_str:
    mov w10, #JT_STR
    strb w10, [x23, #JN_TYPE]
    bl Ljd_quoted
    str x10, [x23, #JN_PTR]
    str w11, [x23, #JN_LEN]
    b Ljd_ret
Ljd_arr:
    mov w10, #JT_ARR
    strb w10, [x23, #JN_TYPE]
    add x19, x19, #1
    add x24, x23, #JN_CHILD         ; where the next link goes
    mov w25, #0
    bl Ljd_ws
    cmp w9, #']'
    b.eq 4f
3:  bl jd_value
    str x0, [x24]
    add x24, x0, #JN_NEXT
    add w25, w25, #1
    bl Ljd_ws
    add x19, x19, #1
    cmp w9, #','
    b.eq 3b
    cmp w9, #']'
    b.ne Ljd_bad
    str w25, [x23, #JN_COUNT]
    b Ljd_ret
4:  add x19, x19, #1
    b Ljd_ret
Ljd_obj:
    mov w10, #JT_OBJ
    strb w10, [x23, #JN_TYPE]
    add x19, x19, #1
    add x24, x23, #JN_CHILD
    mov w25, #0
    bl Ljd_ws
    cmp w9, #'}'
    b.eq 4b
5:  bl Ljd_ws
    cmp w9, #'"'
    b.ne Ljd_bad
    bl Ljd_quoted
    str x10, [x21, #JN_KEY]         ; the value's node is the next free one
    str w11, [x21, #JN_KEYLEN]
    bl Ljd_ws
    cmp w9, #':'
    b.ne Ljd_bad
    add x19, x19, #1
    bl jd_value
    str x0, [x24]
    add x24, x0, #JN_NEXT
    add w25, w25, #1
    bl Ljd_ws
    add x19, x19, #1
    cmp w9, #','
    b.eq 5b
    cmp w9, #'}'
    b.ne Ljd_bad
    str w25, [x23, #JN_COUNT]
Ljd_ret:
    mov x0, x23
    ldp x23, x24, [sp, #16]
    ldp x25, x26, [sp, #32]
    ldp x29, x30, [sp], #48
    ret
; x19 at a quote -> x10 = first character, x11 = length, x19 behind the closing quote. Escapes stay as they are.
Ljd_quoted:
    add x19, x19, #1
    mov x10, x19
1:  cmp x19, x20
    b.hs Ljd_bad
    ldrb w9, [x19], #1
    cmp w9, #'\\'
    b.ne 2f
    add x19, x19, #1
    b 1b
2:  cmp w9, #'"'
    b.ne 1b
    sub x11, x19, x10
    sub x11, x11, #1
    ret

; _jd_get(const JN *object or NULL, cstr key) -> JN* or NULL
FN _jd_get
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x20, x1
    cbz x0, 3f
    ldrb w9, [x0, #JN_TYPE]
    ldr x19, [x0, #JN_CHILD]
    mov x0, #0
    cmp w9, #JT_OBJ
    b.ne 3f
    mov x0, x20
    bl _strlen
    mov x21, x0
1:  mov x0, #0
    cbz x19, 3f
    ldr w9, [x19, #JN_KEYLEN]
    cmp w9, w21
    b.ne 2f
    ldr x0, [x19, #JN_KEY]
    mov x1, x20
    mov x2, x21
    bl _memcmp
    cbnz w0, 2f
    mov x0, x19
    b 3f
2:  ldr x19, [x19, #JN_NEXT]
    b 1b
3:  ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; _jd_need(const JN *object, cstr key) -> JN*, panics when the key is missing
FN _jd_need
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    bl _jd_get
    cbz x0, 1f
    ldp x29, x30, [sp], #32
    ret
1:  ldr x0, [sp, #16]
    bl _rt_log
    CSTR x0, "worldgen JSON: a required key is missing (its name is in the line above)"
    b _rt_panic

; _jd_str(const JN *string, char *buf, w2 capacity) -> buf, NUL-terminated copy; an identifier without a
; namespace gets "minecraft:". Panics when it does not fit or is no string.
FN _jd_id
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_STR
    b.ne 5f
    ldr x3, [x0, #JN_PTR]
    ldr w4, [x0, #JN_LEN]
    add w9, w4, #11
    cmp w9, w2
    b.hs 5f
    mov x0, x1
    ; look for a colon
    mov w5, #0
1:  cmp w5, w4
    b.hs 2f
    ldrb w9, [x3, x5]
    add w5, w5, #1
    cmp w9, #':'
    b.ne 1b
    b 3f
2:  CSTR x6, "minecraft:"
    ldr x9, [x6]
    str x9, [x1]
    ldrh w9, [x6, #8]
    strh w9, [x1, #8]
    add x1, x1, #10
3:  cbz w4, 4f
    ldrb w9, [x3], #1
    strb w9, [x1], #1
    sub w4, w4, #1
    b 3b
4:  strb wzr, [x1]
    ldp x29, x30, [sp], #32
    ret
5:  CSTR x0, "worldgen JSON: expected a short string"
    b _rt_panic

; _jd_is(const JN *or NULL, cstr) -> 1 when it is this string
FN _jd_is
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x1
    cbz x0, 1f
    ldrb w9, [x0, #JN_TYPE]
    mov x0, #0
    cmp w9, #JT_STR
    b.ne 1f
    mov x0, x20
    bl _strlen
    ldr w9, [x19, #JN_LEN]
    cmp x0, x9
    mov x2, x0
    mov x0, #0
    b.ne 1f
    ldr x0, [x19, #JN_PTR]
    mov x1, x20
    bl _memcmp
    cmp w0, #0
    cset x0, eq
1:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _jd_f32(const JN *number) -> s0 and _jd_f64 -> d0, each parsed from the text in one rounding.
; _jd_i32 -> w0. Panic on anything else.
FN _jd_f32
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    bl Ljd_numtext
    mov x1, #0
    bl _strtof
    ldp x29, x30, [sp], #80
    ret
FN _jd_f64
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    bl Ljd_numtext
    mov x1, #0
    bl _strtod
    ldp x29, x30, [sp], #80
    ret
FN _jd_i32
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _jd_f64
    fcvtzs w0, d0
    ldp x29, x30, [sp], #16
    ret
; copies the number at x0 to [sp, #16] of the caller's frame -> x0 = text
Ljd_numtext:
    cbz x0, 3f
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_NUM
    b.ne 3f
    ldr x3, [x0, #JN_PTR]
    ldr w4, [x0, #JN_LEN]
    cmp w4, #62
    b.hi 3f
    add x0, sp, #16
    mov x5, #0
1:  cmp x5, x4
    b.hs 2f
    ldrb w9, [x3, x5]
    strb w9, [x0, x5]
    add x5, x5, #1
    b 1b
2:  strb wzr, [x0, x5]
    ret
3:  CSTR x0, "worldgen JSON: expected a number"
    b _rt_panic

; _jd_file(cstr folder, cstr id) -> JN* of "worldgen/<folder>/<id without minecraft:>". Panics when missing.
; The text belongs to the pack; free the tree with _free. _jd_file_opt returns NULL instead.
FN _jd_file
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    bl _jd_file_opt
    cbz x0, 1f
    ldp x29, x30, [sp], #32
    ret
1:  ldr x0, [sp, #16]
    bl _rt_log
    CSTR x0, "worldgen data: the file in the line above is missing from the pack"
    b _rt_panic
FN _jd_file_opt
    stp x29, x30, [sp, #-304]!
    mov x29, sp
    str x19, [sp, #16]
    mov x3, x0
    mov x4, x1
    ; skip the namespace
    mov x9, x1
1:  ldrb w10, [x9], #1
    cbz w10, 2f
    cmp w10, #':'
    b.ne 1b
    mov x4, x9
2:  sub sp, sp, #32
    CSTR x9, "worldgen"
    stp x9, x3, [sp]
    str x4, [sp, #16]
    add x0, x29, #48
    mov x1, #256
    CSTR x2, "%s/%s/%s"
    bl _snprintf
    add sp, sp, #32
    add x0, sp, #48
    add x1, sp, #32
    bl _json_file
    cbz x0, 3f
    ldr x1, [sp, #32]
    bl _jd_parse
3:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #304
    ret

; ---------------------------------------------------------------------------------------------------
; Random source of either kind (random.rs, random/positional.rs). GR = XR or LR state, then the kind.
; ---------------------------------------------------------------------------------------------------

; jumps to the xoroshiro or legacy version of a generator function
.macro GRFN name, xr, lr
FN \name
    ldr w9, [x0, #GR_KIND]
    cbnz w9, 1f
    b \xr
1:  b \lr
.endm
GRFN _gr_int, _xr_int, _lr_int              ; (GR*) -> w0
GRFN _gr_long, _xr_long, _lr_long           ; (GR*) -> x0
GRFN _gr_bound, _xr_bound, _lr_bound        ; (GR*, w1 bound) -> w0
GRFN _gr_float, _xr_float, _lr_float        ; (GR*) -> s0
GRFN _gr_double, _xr_double, _lr_double     ; (GR*) -> d0

; _gr_seed(GR*, i64 seed, w2 legacy)
FN _gr_seed
    str w2, [x0, #GR_KIND]
    cbnz w2, 1f
    b _xr_seed
1:  b _lr_seed

; _gr_fork(GR*, PR *out): fork_positional
FN _gr_fork
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr w9, [x0, #GR_KIND]
    str w9, [x1, #PR_KIND]
    str wzr, [x1, #PR_KIND+4]
    cbnz w9, 1f
    bl _xr_fork_pos
    b 2f
1:  str x1, [sp, #16]
    bl _lr_long
    ldr x1, [sp, #16]
    stp x0, xzr, [x1, #PR_A]
2:  ldp x29, x30, [sp], #32
    ret

; _pr_hash(GR *out, const PR*, cstr name): from_hash_of
FN _pr_hash
    ldr w9, [x1, #PR_KIND]
    str w9, [x0, #GR_KIND]
    cbnz w9, 3f
    b _xr_hash
3:
    mov w10, #0                     ; Java's String.hashCode
1:  ldrb w9, [x2], #1
    cbz w9, 2f
    lsl w11, w10, #5
    sub w10, w11, w10
    add w10, w10, w9
    b 1b
2:  sxtw x10, w10
    ldr x9, [x1, #PR_A]
    eor x1, x10, x9
    b _lr_seed

; _pr_at(GR *out, const PR*, w2 x, w3 y, w4 z)
FN _pr_at
    ldr w9, [x1, #PR_KIND]
    str w9, [x0, #GR_KIND]
    cbnz w9, 1f
    b _xr_at
1:
    MOV32 w9, 3129871               ; Mth.getSeed, see _xr_at
    mul w9, w9, w2
    sxtw x9, w9
    MOV32 w10, 116129781
    smull x10, w4, w10
    eor x9, x9, x10
    sxtw x3, w3
    eor x9, x9, x3
    MOV32 w10, 42317861
    mul x11, x9, x9
    mul x11, x11, x10
    mov x10, #11
    madd x11, x9, x10, x11
    ldr x1, [x1, #PR_A]
    eor x1, x1, x11, asr #16
    b _lr_seed

; ---------------------------------------------------------------------------------------------------
; Noises
; ---------------------------------------------------------------------------------------------------

; _pn_init(PN*, GR*, d0 = offset scale, 256 or 0): GradientTable::new. A scale of 0 still draws.
FN _pn_init
pn_init:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    str d8, [sp, #48]
    fmov d8, d0
    mov x19, x0
    mov x20, x1
    mov x21, #0
1:  mov x0, x20
    bl _gr_double
    fmul d0, d0, d8
    str d0, [x19, x21, lsl #3]
    add x21, x21, #1
    cmp x21, #3
    b.ne 1b
    add x22, x19, #PN_PERM
    mov x9, #0
2:  strb w9, [x22, x9]
    add x9, x9, #1
    cmp x9, #256
    b.ne 2b
    mov x21, #0
3:  mov x0, x20
    mov w9, #256
    sub w1, w9, w21
    bl _gr_bound
    add x9, x21, w0, uxtw
    ldrb w10, [x22, x21]
    ldrb w11, [x22, x9]
    strb w11, [x22, x21]
    strb w10, [x22, x9]
    add x21, x21, #1
    cmp x21, #256
    b.ne 3b
    ldrb w9, [x22]
    str x9, [x22, #256]
    ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldr d8, [sp, #48]
    ldp x29, x30, [sp], #64
    ret

; w0 -> d0 = 2^w0 for -1022..1023, which covers every octave number the format allows. Keeps all but x9.
Lpow2:
    add  w9, w0, #1023
    lsl  x9, x9, #52
    fmov d0, x9
    ret

; Reads a noise definition: worldgen/noise/<id>.json
; ns_params(JN*, NP *out)   NP: base octave, count, base amplitude, factor, 32 modifiers
; factor = normalization_factor of NormalNoiseBuilder::build (noise/normal.rs)
ns_params:
    ENTER
    mov x19, x0
    mov x20, x1
    CSTR x1, "base_octave"
    bl _jd_need
    bl _jd_i32
    str w0, [x20, #NP_BASE]
    mov x0, x19
    CSTR x1, "normalize"            ; never set in vanilla's data, and it would change the factor
    bl _jd_get
    cbnz x0, 9f
    mov w21, #1
    mov x0, x19
    CSTR x1, "octave_count"
    bl _jd_get
    cbz x0, 1f
    bl _jd_i32
    mov w21, w0
1:  cmp w21, #1
    b.lt 9f
    cmp w21, #32
    b.gt 9f
    str w21, [x20, #NP_COUNT]
    fmov d8, #1.0
    mov x0, x19
    CSTR x1, "base_amplitude"
    bl _jd_get
    cbz x0, 2f
    bl _jd_f64
    fmov d8, d0
2:  str d8, [x20, #NP_AMP]
    ; modifiers, all 1 by default
    fmov d0, #1.0
    mov x9, #0
3:  add x10, x20, #NP_MODS
    str d0, [x10, x9, lsl #3]
    add x9, x9, #1
    cmp x9, #32
    b.ne 3b
    mov x0, x19
    CSTR x1, "amplitude_modifiers"
    bl _jd_get
    cbz x0, 5f
    ldr w9, [x0, #JN_COUNT]
    cbz w9, 5f
    cmp w9, w21
    b.ne 9f
    ldr x22, [x0, #JN_CHILD]
    add x23, x20, #NP_MODS
4:  mov x0, x22
    bl _jd_f64
    str d0, [x23], #8
    ldr x22, [x22, #JN_NEXT]
    cbnz x22, 4b
5:  ; first octave's amplitude: base * 2^(count-1) / (2^count - 1)
    sub w0, w21, #1
    bl Lpow2
    fmov d1, d0
    mov w0, w21
    bl Lpow2
    fmov d2, #1.0
    fsub d0, d0, d2
    fdiv d1, d1, d0
    fmul d0, d8, d1
    str d0, [x20, #NP_FIRST]
    ; compensated sum of |amplitude| and variance over the nonzero octaves
    ADR x9, Lns_consts
    ldp d16, d17, [x9]              ; deviation, 1/3
    ldr d18, [x9, #16]              ; sqrt 2
    fmov d19, #0.5
    movi d1, #0
    movi d2, #0
    movi d3, #0
    add x10, x20, #NP_MODS
    mov w11, w21
6:  ldr d4, [x10], #8
    fcmp d4, #0.0
    b.eq 7f
    fmul d4, d0, d4
    fabs d4, d4
    fsub d5, d4, d2                 ; adjusted
    fadd d6, d1, d5                 ; next
    fsub d7, d6, d1
    fsub d2, d7, d5                 ; correction
    fmov d1, d6
    fmul d4, d16, d4
    fmul d4, d4, d4
    fadd d3, d3, d4
7:  fmul d0, d0, d19
    subs w11, w11, #1
    b.ne 6b
    fsub d1, d1, d2
    fsqrt d3, d3
    movi d0, #0
    fcmp d3, #0.0
    b.eq 8f
    fmul d1, d1, d17
    fmul d3, d3, d18
    fdiv d0, d1, d3
8:  str d0, [x20, #NP_FACTOR]
    LEAVE
9:  CSTR x0, "worldgen noise: unsupported definition"
    b _rt_panic

; ns_alloc(w0 layers) -> NS*, zeroed
ns_alloc:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w9, #NSL_SIZE
    umull x0, w0, w9
    add x0, x0, #NS_LAYERS
    mov x1, #1
    bl _wa_calloc
    cbz x0, 1f
    ldp x29, x30, [sp], #16
    ret
1:  CSTR x0, "worldgen noise: out of memory"
    b _rt_panic

; ns_normal(const NP*, GR*) -> NS*: NormalNoise::create, two layers per nonzero octave
.set NSN_A, 0
.set NSN_B, 32
.set NSN_GR, 64
.set NSN_NAME, 112
ns_normal:
    ENTER 144
    mov x19, x0
    mov x20, x1
    ldr w21, [x19, #NP_COUNT]
    lsl w0, w21, #1
    bl ns_alloc
    mov x22, x0
    add x23, x0, #NS_LAYERS
    mov x0, x20
    add x1, sp, #NSN_A
    bl _gr_fork
    mov x0, x20
    add x1, sp, #NSN_B
    bl _gr_fork
    ldr w0, [x19, #NP_BASE]
    bl Lpow2
    fmov d8, d0                     ; frequency
    ldr d9, [x19, #NP_FIRST]        ; amplitude
    ldr d10, [x19, #NP_FACTOR]
    MOV64 x9, 0x005f65766174636f    ; "octave_"
    str x9, [sp, #NSN_NAME]
    mov w24, #0
1:  add x9, x19, #NP_MODS
    ldr d0, [x9, w24, uxtw #3]
    fcmp d0, #0.0
    b.eq 3f
    fmul d0, d9, d0
    fmul d0, d10, d0
    fcvt s11, d0
    ldr w9, [x19, #NP_BASE]
    add w9, w9, w24
    sxtw x1, w9
    add x0, sp, #NSN_NAME+7
    bl _rt_itoa
    fmov d12, d8
    mov x25, #NSN_A
2:  str d12, [x23, #NSL_FREQ]
    str s11, [x23, #NSL_AMP]
    add x0, sp, #NSN_GR
    add x1, sp, x25
    add x2, sp, #NSN_NAME
    bl _pr_hash
    add x0, x23, #NSL_PN
    add x1, sp, #NSN_GR
    mov x9, #0x4070000000000000     ; 256.0
    fmov d0, x9
    bl pn_init
    ldr w9, [x22, #NS_COUNT]
    add w9, w9, #1
    str w9, [x22, #NS_COUNT]
    add x23, x23, #NSL_SIZE
    ADR x9, Lns_consts
    ldr d0, [x9, #24]
    fmul d12, d8, d0
    add x25, x25, #NSN_B
    cmp x25, #NSN_GR
    b.ne 2b
3:  fadd d8, d8, d8
    fmov d0, #0.5
    fmul d9, d9, d0
    add w24, w24, #1
    cmp w24, w21
    b.ne 1b
    mov x0, x22
    LEAVE

; ns_nether(const NP*, GR*) -> NS*: create_for_legacy_nether_biome, two legacy fbms
ns_nether:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w21, [x19, #NP_COUNT]
    ldr w9, [x19, #NP_BASE]
    neg w22, w9                     ; index of octave 0
    sub w9, w21, #1
    cmp w22, w9
    b.lt 9f
    lsl w0, w21, #1
    bl ns_alloc
    mov x23, x0
    ldr d0, [x19, #NP_FACTOR]
    ldr d1, [x19, #NP_AMP]
    fmul d0, d0, d1
    fcvt s8, d0                     ; amplitude of the stack
    fmov d9, #1.0                   ; frequency factor of the stack
    add x24, x23, #NS_LAYERS        ; this fbm's layers, by octave index
    mov w25, #2
1:  mov w26, w22
2:  ; octaves are drawn from the highest index down; missing ones use up 262 draws
    cmp w26, w21
    b.ge 3f
    add x9, x19, #NP_MODS
    ldr d0, [x9, w26, uxtw #3]
    fcmp d0, #0.0
    b.eq 3f
    mov w9, #NSL_SIZE
    umaddl x27, w26, w9, x24
    fmov d10, d0
    ; amplitude = 2^(count-1)/(2^count-1) / 2^index * modifier, frequency = 2^(index - octave 0)
    sub w0, w21, #1
    bl Lpow2
    fmov d1, d0
    mov w0, w21
    bl Lpow2
    fmov d2, #1.0
    fsub d0, d0, d2
    fdiv d1, d1, d0
    neg w0, w26
    bl Lpow2
    fmul d1, d1, d0
    fmul d1, d1, d10
    fcvt s1, d1
    fmul s1, s1, s8
    str s1, [x27, #NSL_AMP]
    sub w0, w26, w22
    bl Lpow2
    fmul d0, d0, d9
    str d0, [x27, #NSL_FREQ]
    add x0, x27, #NSL_PN
    mov x1, x20
    mov x9, #0x4070000000000000     ; 256.0
    fmov d0, x9
    bl pn_init
    b 5f
3:  cmp w26, w22                    ; the noise of octave 0 is always made
    b.ne 4f
    sub sp, sp, #PN_SIZE
    mov x0, sp
    mov x1, x20
    movi d0, #0
    bl pn_init
    add sp, sp, #PN_SIZE
    b 5f
4:  mov w27, #262
40: mov x0, x20
    bl _gr_int
    subs w27, w27, #1
    b.ne 40b
5:  subs w26, w26, #1
    b.pl 2b
    mov w9, #NSL_SIZE
    umaddl x24, w21, w9, x24
    ADR x9, Lns_consts
    ldr d9, [x9, #24]
    subs w25, w25, #1
    b.ne 1b
    ; close the gaps left by octaves without amplitude
    add x9, x23, #NS_LAYERS
    mov x10, x9
    lsl w11, w21, #1
6:  ldr s0, [x9, #NSL_AMP]
    fcmp s0, #0.0
    b.eq 8f
    ldr w12, [x23, #NS_COUNT]
    add w12, w12, #1
    str w12, [x23, #NS_COUNT]
    mov x12, #0
7:  ldr x13, [x9, x12]
    str x13, [x10, x12]
    add x12, x12, #8
    cmp x12, #NSL_SIZE
    b.ne 7b
    add x10, x10, #NSL_SIZE
8:  add x9, x9, #NSL_SIZE
    subs w11, w11, #1
    b.ne 6b
    mov x0, x23
    LEAVE
9:  CSTR x0, "worldgen noise: legacy noises need octaves up to 0"
    b _rt_panic

; ns_blended(GR*, w1 octaves, d0 smear, d1 amplitude) -> NS*: create_blended_fbm(-(octaves-1), ..)
ns_blended:
    ENTER
    mov x19, x0
    mov w20, w1
    fmov d8, d0
    fmov d9, d1
    mov w0, w1
    bl ns_alloc
    mov x21, x0
    str w20, [x0, #NS_COUNT]
    mov w9, #1
    str w9, [x0, #NS_SMEAR]
    add x22, x0, #NS_LAYERS
    mov w0, w20
    bl Lpow2
    fmov d1, #1.0
    fsub d0, d0, d1
    fdiv d9, d9, d0
    fmov d10, #1.0                  ; frequency
1:  str d10, [x22, #NSL_FREQ]
    fcvt s0, d9
    str s0, [x22, #NSL_AMP]
    fmul d0, d8, d10
    str d0, [x22, #NSL_FUDGE]
    add x0, x22, #NSL_PN
    mov x1, x19
    mov x9, #0x4070000000000000     ; 256.0
    fmov d0, x9
    bl pn_init
    fmov d0, #0.5
    fmul d10, d10, d0
    fadd d9, d9, d9
    add x22, x22, #NSL_SIZE
    subs w20, w20, #1
    b.ne 1b
    mov x0, x21
    LEAVE

; Noise kernel. An axis entry is four words: cell (i32), fade (smoothstep of the offset inside the cell),
; offset / 2, offset / 2 - 0.5. Halves because the gradient table holds twice the gradient (see noise.s).
; Registers it needs: v8 = 2^-25, 0.5 (two doubles), v9 = 2^25, v13 = 6.0f, v14 = 15.0f, v15 = 10.0f,
; v26 = 15 in every byte, v27-v31 = tables.
.macro NK_CONSTS
    ADR  x9, Lnk_consts
    ldp  q31, q30, [x9]
    ldp  q29, q28, [x9, #32]
    ldr  q27, [x9, #64]
    movi v26.16b, #15
    mov  x9, #0x3e60000000000000    ; 2^-25
    fmov d8, x9
    mov  x9, #0x4180000000000000    ; 2^25
    fmov d9, x9
    fmov s13, #6.0
    fmov s14, #15.0
    fmov s15, #10.0
.endm

; q\q = axis entry of coordinate \in (a d register, kept), \off = the table's offset. Wraps like noise::wrap:
; v - floor(v / 2^25 + 0.5) * 2^25, which leaves every v inside -2^24 .. 2^24 as it is.
; With \fudge the offset used for the gradients is stepped down (compute_fudge_y). Clobbers w9, v2-v7.
.macro NK_AXIS q, in, off, fudge
    fmov d7, #0.5
    fmul d6, \in, d8
    fadd d6, d6, d7
    frintm d6, d6
    fmul d6, d6, d9
    fsub d6, \in, d6
    fadd d6, d6, \off
    frintm d7, d6
    fcvtzs w9, d7
    fsub d6, d6, d7                 ; offset inside the cell
    fcvt s5, d6
.ifnb \fudge
    fcmp \in, #0.0
    fccmp \in, d6, #0, ge           ; the input itself when 0 <= input < offset
    fcsel d7, \in, d6, mi
    fdiv d7, d7, \fudge
    mov  w10, #0xbf95               ; 1e-7f, widened
    movk w10, #0x33d6, lsl #16
    fmov s4, w10
    fcvt d4, s4
    fadd d7, d7, d4
    fcvtms w10, d7
    scvtf d7, w10
    fmul d7, d7, \fudge
    fsub d6, d6, d7
    fcvt s4, d6
.else
    fmov s4, s5
.endif
    ; ((t*t)*t) * (t*(t*6 - 15) + 10)
    fmul s2, s5, s5
    fmul s3, s5, s13
    fmul s2, s2, s5
    fsub s3, s3, s14
    fmul s3, s5, s3
    fadd s3, s3, s15
    fmul s2, s2, s3
    fmov s7, #0.5
    fmul s4, s4, s7
    fsub s5, s4, s7
    fmov s\q, w9
    mov  v\q\().s[1], v2.s[0]
    mov  v\q\().s[2], v4.s[0]
    mov  v\q\().s[3], v5.s[0]
.endm

; s0 = value. v16, v5, v20 = entries of x, y, z. x15 = PN_PERM, w6, w7 = perm[cell x], perm[cell x + 1],
; w5 = cell z, w9 = cell y. Clobbers w10-w14, w16, v0-v4, v6, v7, v17-v19.
.macro NK_CORE
    add  w10, w6, w9
    add  w11, w7, w9
    and  w10, w10, #255
    and  w11, w11, #255
    ldrh w10, [x15, x10]            ; hashes of (x0,y0) and (x0,y1): neighbours along an axis are
    ldrh w11, [x15, x11]            ; adjacent bytes, perm[256] = perm[0]
    add  w12, w5, w10
    add  w13, w5, w10, lsr #8
    add  w14, w5, w11
    add  w16, w5, w11, lsr #8
    and  w12, w12, #255
    and  w13, w13, #255
    and  w14, w14, #255
    and  w16, w16, #255
    ldrh w12, [x15, x12]
    ldrh w13, [x15, x13]
    ldrh w14, [x15, x14]
    ldrh w16, [x15, x16]
    orr  w12, w12, w13, lsl #16
    orr  w14, w14, w16, lsl #16
    orr  x12, x12, x14, lsl #32
    fmov d3, x12                    ; bytes: x0 (y0z0 y0z1 y1z0 y1z1), then x1
    zip2 v6.4s, v5.4s, v5.4s        ; y of the four corners: y0 y0 y1 y1
    dup  v7.2d, v20.d[1]            ; z: z0 z1 z0 z1
    and  v3.16b, v3.16b, v26.16b
    tbl  v17.16b, {v31.16b}, v3.16b
    tbl  v18.16b, {v30.16b}, v3.16b
    tbl  v19.16b, {v29.16b}, v3.16b
    tbl  v1.16b, {v17.16b}, v28.16b
    tbl  v17.16b, {v17.16b}, v27.16b
    tbl  v2.16b, {v18.16b}, v28.16b
    tbl  v18.16b, {v18.16b}, v27.16b
    tbl  v4.16b, {v19.16b}, v28.16b
    tbl  v19.16b, {v19.16b}, v27.16b
    fmul v1.4s, v1.4s, v16.s[2]
    fmul v17.4s, v17.4s, v16.s[3]
    fmul v2.4s, v2.4s, v6.4s
    fmul v18.4s, v18.4s, v6.4s
    fmul v4.4s, v4.4s, v7.4s
    fmul v19.4s, v19.4s, v7.4s
    fadd v1.4s, v1.4s, v2.4s
    fadd v17.4s, v17.4s, v18.4s
    fadd v1.4s, v1.4s, v4.4s
    fadd v17.4s, v17.4s, v19.4s
    fsub v17.4s, v17.4s, v1.4s      ; along x
    fmul v17.4s, v17.4s, v16.s[1]
    fadd v1.4s, v1.4s, v17.4s
    dup  v2.2d, v1.d[1]             ; along y
    fsub v2.2s, v2.2s, v1.2s
    fmul v2.2s, v2.2s, v5.s[1]
    fadd v1.2s, v1.2s, v2.2s
    dup  v2.2s, v1.s[1]             ; along z
    fsub s2, s2, s1
    fmul s2, s2, v20.s[1]
    fadd s0, s1, s2
.endm

; _ns_get2(const NS*, d0 x, d1 z) -> s0, at y = 0
FN _ns_get2
    fmov d2, d1
    movi d1, #0
; _ns_get3(const NS*, d0 x, d1 y, d2 z) -> s0: sum over the layers in order (NoiseStack::get3).
; Leaf. Clobbers x1-x3, x5-x16 and all vector registers a call may.
FN _ns_get3
    stp d8, d9, [sp, #-64]!
    stp d10, d11, [sp, #16]
    stp d12, d13, [sp, #32]
    stp d14, d15, [sp, #48]
    NK_CONSTS
    fmov d10, d0
    fmov d11, d1
    fmov d12, d2
    movi d21, #0
    ldp  w2, w3, [x0]               ; count, smear
    add  x1, x0, #NS_LAYERS
    cbz  w2, 4f
1:  ldr  d3, [x1, #NSL_FREQ]
    add  x15, x1, #NSL_PN+PN_PERM
    ldp  d17, d18, [x1, #NSL_PN+PN_OX]
    ldr  d19, [x1, #NSL_PN+PN_OZ]
    fmul d0, d10, d3
    fmul d1, d11, d3
    fmul d22, d12, d3
    NK_AXIS 16, d0, d17
    NK_AXIS 20, d22, d19
    cbnz w3, 5f
    NK_AXIS 0, d1, d18
2:  mov  v5.16b, v0.16b
    fmov w6, s16
    fmov w5, s20
    and  x6, x6, #255
    add  x6, x15, x6
    ldrb w7, [x6, #1]
    ldrb w6, [x6]
    NK_CORE
    ldr  s1, [x1, #NSL_AMP]
    add  x1, x1, #NSL_SIZE
    fmul s0, s1, s0
    fadd s21, s21, s0
    subs w2, w2, #1
    b.ne 1b
4:  fmov s0, s21
    ldp  d10, d11, [sp, #16]
    ldp  d12, d13, [sp, #32]
    ldp  d14, d15, [sp, #48]
    ldp  d8, d9, [sp], #64
    ret
5:  ldr  d23, [x1, #NSL_FUDGE]
    NK_AXIS 0, d1, d18, d23
    b    2b

; Fills a table of axis entries. x10 = out, w11 = first block, w12 = step, w13 = count, d0 = scale,
; d1 = table offset. Lax_plain without, Lax_fudge with a fudge step d24. Clobbers w9-w14, v2-v7, v22, v25.
.macro AXTAB fudge
    mov  x14, x10
1:  scvtf d25, w11
    fmul d25, d25, d0
    NK_AXIS 22, d25, d1, \fudge
    str  q22, [x14], #16
    add  w11, w11, w12
    subs w13, w13, #1
    b.ne 1b
    ret
.endm
Lax_plain:
    AXTAB
Lax_fudge:
    AXTAB d24

; _ns_vol(const NS*, float *buf, const VOL*, d0 xz scale, d1 y scale, s2 amplitude): adds the noise to buf
; (NoiseStack::add_to_volume): per layer buf += (amplitude * layer amplitude) * perlin(block * (scale * frequency)).
.set NV_MAX, 1024               ; largest size of one axis
FN _ns_vol
    ENTER 3*16*NV_MAX
    mov x19, x0
    mov x20, x1
    mov x21, x2
    fmov d10, d0
    fmov d11, d1
    fmov s12, s2
    NK_CONSTS
    ldp w22, w23, [x21, #VOL_SX]
    ldr w24, [x21, #VOL_SZ]
    mov w9, #NV_MAX
    cmp w22, w9
    ccmp w23, w9, #2, ls
    ccmp w24, w9, #2, ls
    b.hi 9f
    ldr w25, [x19, #NS_COUNT]
    ldr w28, [x19, #NS_SMEAR]
    add x26, x19, #NS_LAYERS
    cbz w25, 8f
1:  ldr d0, [x26, #NSL_FREQ]
    fmul d23, d11, d0
    fmul d0, d10, d0
    ldr d1, [x26, #NSL_PN+PN_OX]
    mov x10, sp
    ldr w11, [x21, #VOL_MX]
    ldr w12, [x21, #VOL_DX]
    mov w13, w22
    bl Lax_plain
    ldr d1, [x26, #NSL_PN+PN_OZ]
    add x10, sp, #4, lsl #12        ; 16 * NV_MAX
    ldr w11, [x21, #VOL_MZ]
    ldr w12, [x21, #VOL_DZ]
    mov w13, w24
    bl Lax_plain
    fmov d0, d23
    ldr d1, [x26, #NSL_PN+PN_OY]
    add x10, sp, #8, lsl #12        ; 32 * NV_MAX
    ldr w11, [x21, #VOL_MY]
    ldr w12, [x21, #VOL_DY]
    mov w13, w23
    cbnz w28, 2f
    bl Lax_plain
    b 3f
2:  ldr d24, [x26, #NSL_FUDGE]
    bl Lax_fudge
3:  ldr s21, [x26, #NSL_AMP]
    fmul s21, s12, s21
    add x15, x26, #NSL_PN+PN_PERM
    mov x0, x20                     ; output
    mov x1, sp                      ; x entry
    mov w2, w22
4:  ldrb w6, [x1]                   ; cell x & 255
    ldr q16, [x1], #16
    add x6, x15, x6
    ldrb w7, [x6, #1]
    ldrb w6, [x6]
    add x3, sp, #4, lsl #12         ; z entry
    mov w4, w24
5:  ldrb w5, [x3]
    ldr q20, [x3], #16
    add x8, sp, #8, lsl #12         ; y entry
    mov w17, w23
6:  ldrb w9, [x8]
    ldr q5, [x8], #16
    NK_CORE
    ldr s1, [x0]
    fmul s0, s21, s0
    fadd s1, s1, s0
    str s1, [x0], #4
    subs w17, w17, #1
    b.ne 6b
    subs w4, w4, #1
    b.ne 5b
    subs w2, w2, #1
    b.ne 4b
    add x26, x26, #NSL_SIZE
    subs w25, w25, #1
    b.ne 1b
8:  LEAVE
9:  CSTR x0, "density: a noise volume is too long"
    b _rt_panic

; ---------------------------------------------------------------------------------------------------
; Graph
; ---------------------------------------------------------------------------------------------------

; ND: one function. Node 0 is the constant 0.
.set ND_OP, 0           ; u8 OP_*
.set ND_AXES, 1         ; u8 axes the value depends on: 1 x, 2 y, 4 z
.set ND_A, 4            ; u32 inputs (node numbers)
.set ND_B, 8
.set ND_C, 12
.set ND_F0, 16          ; f32
.set ND_F1, 20
.set ND_I0, 24          ; i32
.set ND_I1, 28
.set ND_I2, 32
.set ND_SLOT, 36        ; u32 cache number (caches only; not part of a node's identity)
.set ND_P, 40           ; NS*, PN*, SH* or IS*
.set ND_D0, 48          ; f64
.set ND_D1, 56
.set ND_SIZE, 64

.set OP_CONST, 0        ; F0
.set OP_NOISE, 1        ; P noise, D0 xz scale, D1 y scale
.set OP_SHNOISE, 2      ; the same, A shift x, B shift z
.set OP_SHIFTB, 3       ; P noise
.set OP_ISLANDS, 4      ; P simplex
.set OP_DIST, 5         ; I0..I2 point
.set OP_GRAD, 6         ; I0 axis, I1 from, I2 to, F0 value, F1 factor
.set OP_ADD, 7          ; A op B
.set OP_SUB, 8
.set OP_MUL, 9
.set OP_DIV, 10
.set OP_MIN, 11
.set OP_MAX, 12
.set OP_ADDC, 13        ; A op F0
.set OP_RSUBC, 14       ; F0 - A
.set OP_MULC, 15
.set OP_RDIVC, 16       ; F0 / A
.set OP_MINC, 17
.set OP_MAXC, 18
.set OP_ABS, 19
.set OP_NEG, 20
.set OP_SQUARE, 21
.set OP_CUBE, 22
.set OP_SQUEEZE, 23
.set OP_LEAKY, 24       ; A > 0 ? A : A * F0
.set OP_CLAMP, 25       ; F0 .. F1
.set OP_CHOICE, 26      ; F0 <= A < F1 ? B : C
.set OP_LERP, 27        ; alpha A, B .. C
.set OP_SELECT, 28      ; P: IS
.set OP_SPLINE, 29      ; P: SH
.set OP_CACHE, 30       ; A
.set OP_UPSCALE, 31     ; A, I0..I2 cell sizes, linear
.set OP_TOP, 32         ; A density, B upper bound, I0 lower bound, I1 cell height
.set OP_SLICE, 33       ; A at coordinate I1 of axis I0
.set OP_BEARD, 34       ; terrain adaptation around structures: SC_BEARD

; SH: spline: coordinate count, node of each coordinate, root
.set SH_N, 0
.set SH_NODES, 4        ; u32[SH_MAX]
.set SH_MAX, 9
.set SH_ROOT, 40        ; SP*
.set SH_SIZE, 48
; SP: one spline of the tree: point count, coordinate number, points
.set SP_N, 0
.set SP_COORD, 4
.set SP_PTS, 8
.set SPP_LOC, 0         ; f32
.set SPP_DER, 4
.set SPP_VAL, 8
.set SPP_CHILD, 16      ; SP* or NULL: use the value
.set SPP_SIZE, 24
; IS: interval_select: threshold count n, then f32 thresholds[n], then u32 nodes[n + 1]
.set IS_N, 0
.set IS_THR, 4

; DG: a graph
.set DG_NODES, 0        ; ND*
.set DG_NAMES, 8        ; name table: 128-byte entries {char id[120], u32 node}
.set DG_NOISES, 16      ; 128-byte entries {char id[120], NS*}
.set DG_N, 24           ; u32 nodes
.set DG_NNAMES, 28
.set DG_NNOISES, 32
.set DG_NCACHES, 36
.set DG_SEED, 40
.set DG_LEGACY, 48      ; u32
.set DG_POS, 64         ; PR: the factory of named random sources
.set DG_SIZE, 96
.set DG_MAXN, 8192
.set DG_MAXNAMES, 512
.set DG_MAXNOISES, 256
.set DE_ID, 0
.set DE_VAL, 120
.set DE_SIZE, 128

; SC: evaluation context of one thread
.set SC_DG, 0
.set SC_NODES, 8
.set SC_TOP, 16         ; scratch memory: next free byte
.set SC_END, 24
.set SC_BASE, 32
.set SC_NCACHES, 40     ; u32
.set SC_BEARD, 48       ; BRD* of structure.s for the chunk being sampled, or NULL: 0 everywhere
.set SC_CACHES, 64      ; CS[]
; CS: one cache: the last single value, and the last volume
.set CS_X, 0            ; i32[3]
.set CS_HASVAL, 12      ; u32
.set CS_VAL, 16         ; f32
.set CS_HASVOL, 20      ; u32
.set CS_CAP, 24         ; u32 floats in CS_BUF
.set CS_BUF, 32
.set CS_VOL, 48         ; the first 36 bytes of a VOL
.set CS_SIZE, 96
.set SC_ARENA, 16 << 20 ; only touched pages cost memory

; _dg_new(i64 seed, w1 legacy random source) -> DG*
FN _dg_new
    stp x29, x30, [sp, #-96]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x20, x0
    str w1, [sp, #32]
    mov x0, #1
    mov w1, #DG_SIZE + 0
    bl _wa_calloc
    cbz x0, 9f
    mov x19, x0
    str x20, [x19, #DG_SEED]
    ldr w9, [sp, #32]
    str w9, [x19, #DG_LEGACY]
    mov x0, #ND_SIZE
    mov x1, #DG_MAXN
    bl _wa_calloc
    cbz x0, 9f
    str x0, [x19, #DG_NODES]
    mov w9, #1                      ; node 0 is all zero: the constant 0
    str w9, [x19, #DG_N]
    mov x0, #DE_SIZE
    mov x1, #DG_MAXNAMES
    bl _wa_calloc
    cbz x0, 9f
    str x0, [x19, #DG_NAMES]
    mov x0, #DE_SIZE
    mov x1, #DG_MAXNOISES
    bl _wa_calloc
    cbz x0, 9f
    str x0, [x19, #DG_NOISES]
    add x0, sp, #48
    mov x1, x20
    ldr w2, [sp, #32]
    bl _gr_seed
    add x0, sp, #48
    add x1, x19, #DG_POS
    bl _gr_fork
    mov x0, x19
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #96
    ret
9:  CSTR x0, "density: out of memory"
    b _rt_panic

; dg_find(table, w1 count, cstr id) -> entry or NULL
dg_find:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov w20, w1
    mov x21, x2
1:  mov x0, #0
    cbz w20, 2f
    mov x0, x19
    mov x1, x21
    bl _strcmp
    cbz w0, 3f
    add x19, x19, #DE_SIZE
    sub w20, w20, #1
    b 1b
3:  mov x0, x19
2:  ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; dg_enter(DE *free entry, cstr id): copies the name
dg_enter:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x2, #DE_VAL
    bl _strlcpy
    cmp x0, #DE_VAL
    b.hs 1f
    ldp x29, x30, [sp], #16
    ret
1:  CSTR x0, "density: a name is too long"
    b _rt_panic

; _ns_json(const JN *noise parameters, GR*) -> NS*: NormalNoise::create for parameters that stand inline
FN _ns_json
    ENTER NP_SIZE
    mov x20, x1
    mov x1, sp
    bl ns_params
    mov x0, sp
    mov x1, x20
    bl ns_normal
    LEAVE

; _dg_noise(DG*, cstr id) -> NS*: SeededContext::noise. One instance per name. The two nether climate
; noises have their own legacy seeds.
.set DN_GR, 0
.set DN_NP, 48
FN _dg_noise
    ENTER DN_NP+NP_SIZE
    mov x19, x0
    mov x20, x1
    ldr x0, [x19, #DG_NOISES]
    ldr w1, [x19, #DG_NNOISES]
    mov x2, x20
    bl dg_find
    cbz x0, 1f
    ldr x0, [x0, #DE_VAL]
    b 5f
1:  CSTR x0, "noise"
    mov x1, x20
    bl _jd_file
    mov x21, x0
    add x1, sp, #DN_NP
    bl ns_params
    mov x0, x21
    bl _free
    ; nether/temperature and nether/vegetation
    mov w22, #0
    mov x0, x20
    CSTR x1, "minecraft:nether/temperature"
    bl _strcmp
    cbz w0, 2f
    mov w22, #1
    mov x0, x20
    CSTR x1, "minecraft:nether/vegetation"
    bl _strcmp
    cbz w0, 2f
    mov x0, sp
    add x1, x19, #DG_POS
    mov x2, x20
    bl _pr_hash
    add x0, sp, #DN_NP
    mov x1, sp
    bl ns_normal
    b 3f
2:  ldr x9, [x19, #DG_SEED]
    add x1, x9, x22
    mov x0, sp
    mov w2, #1
    bl _gr_seed
    add x0, sp, #DN_NP
    mov x1, sp
    bl ns_nether
3:  mov x22, x0
    ldr w9, [x19, #DG_NNOISES]
    cmp w9, #DG_MAXNOISES
    b.hs dg_full
    add w10, w9, #1
    str w10, [x19, #DG_NNOISES]
    ldr x10, [x19, #DG_NOISES]
    add x23, x10, x9, lsl #7
    mov x0, x23
    mov x1, x20
    bl dg_enter
    str x22, [x23, #DE_VAL]
    mov x0, x22
5:  LEAVE
dg_full:
    CSTR x0, "density: the graph is full"
    b _rt_panic

; dg_add(DG*, ND *new) -> w0 node number. Fills in the axes (those of splines and selections are set by the
; caller) and returns an existing node when an identical one exists. Leaf.
dg_add:
    ldrb w9, [x1, #ND_OP]
    ldr x10, [x0, #DG_NODES]
.irp r, 2, 3, 4                     ; axes of the inputs; absent ones are node 0, which has none
    ldr w1\r, [x1, #4*(\r-1)]
    add x1\r, x10, x1\r, lsl #6
    ldrb w1\r, [x1\r, #ND_AXES]
.endr
    orr w12, w12, w13
    orr w12, w12, w14
    cmp w9, #OP_CONST
    b.eq 8f
    cmp w9, #OP_SHNOISE
    b.hi 2f
    ldr d0, [x1, #ND_D0]
    fcmp d0, #0.0
    mov w13, #5
    csel w13, w13, wzr, ne
    orr w12, w12, w13
    ldr d0, [x1, #ND_D1]
    fcmp d0, #0.0
    mov w13, #2
    csel w13, w13, wzr, ne
    orr w12, w12, w13
    b 8f
2:  cmp w9, #OP_ISLANDS
    mov w13, #5
    csel w12, w13, w12, ls
    b.ls 8f
    cmp w9, #OP_DIST
    mov w13, #OP_BEARD
    ccmp w9, w13, #4, ne
    mov w13, #7
    csel w12, w13, w12, eq
    b.eq 8f
    cmp w9, #OP_GRAD
    b.ne 3f
    ldr w13, [x1, #ND_I0]
    mov w12, #1
    lsl w12, w12, w13
    b 8f
3:  cmp w9, #OP_TOP
    b.ne 4f
    mov w13, #5
    and w12, w12, w13
    b 8f
4:  cmp w9, #OP_SLICE
    b.ne 5f
    ldr w13, [x1, #ND_I0]
    mov w14, #1
    lsl w14, w14, w13
    bic w12, w12, w14
    b 8f
5:  cmp w9, #OP_SELECT
    b.eq 9f
    cmp w9, #OP_SPLINE
    b.eq 9f
8:  strb w12, [x1, #ND_AXES]
9:  ; look for the same node
    ldr w11, [x0, #DG_N]
    mov w12, #0
    ldp x2, x3, [x1]
    ldp x4, x5, [x1, #16]
    ldr w6, [x1, #32]
    ldp x7, x8, [x1, #40]
    ldr x13, [x1, #56]
1:  ldp x14, x15, [x10]
    cmp x14, x2
    ccmp x15, x3, #0, eq
    ldp x14, x15, [x10, #16]
    ccmp x14, x4, #0, eq
    ccmp x15, x5, #0, eq
    ldr w14, [x10, #32]
    ccmp w14, w6, #0, eq
    ldp x14, x15, [x10, #40]
    ccmp x14, x7, #0, eq
    ccmp x15, x8, #0, eq
    ldr x14, [x10, #56]
    ccmp x14, x13, #0, eq
    b.eq 7f
    add x10, x10, #ND_SIZE
    add w12, w12, #1
    cmp w12, w11
    b.ne 1b
    cmp w11, #DG_MAXN
    b.hs dg_full
    stp x2, x3, [x10]
    stp x4, x5, [x10, #16]
    str w6, [x10, #32]
    str wzr, [x10, #ND_SLOT]
    stp x7, x8, [x10, #40]
    str x13, [x10, #56]
    add w11, w11, #1
    str w11, [x0, #DG_N]
    and w2, w2, #255
    cmp w2, #OP_CACHE
    b.ne 7f
    ldr w9, [x0, #DG_NCACHES]
    str w9, [x10, #ND_SLOT]
    add w9, w9, #1
    str w9, [x0, #DG_NCACHES]
7:  mov w0, w12
    ret

; _dg_named(DG*, cstr id) -> w0 node of a registered density function
FN _dg_named
    ENTER
    mov x19, x0
    mov x20, x1
    ldr x0, [x19, #DG_NAMES]
    ldr w1, [x19, #DG_NNAMES]
    mov x2, x20
    bl dg_find
    cbz x0, 1f
    ldr w0, [x0, #DE_VAL]
    b 2f
1:  CSTR x0, "density_function"
    mov x1, x20
    bl _jd_file
    mov x21, x0
    mov x1, x0
    mov x0, x19
    bl _dg_compile
    mov w22, w0
    mov x0, x21
    bl _free
    ldr w9, [x19, #DG_NNAMES]
    cmp w9, #DG_MAXNAMES
    b.hs dg_full
    add w10, w9, #1
    str w10, [x19, #DG_NNAMES]
    ldr x10, [x19, #DG_NAMES]
    add x23, x10, x9, lsl #7
    mov x0, x23
    mov x1, x20
    bl dg_enter
    str w22, [x23, #DE_VAL]
    mov w0, w22
2:  LEAVE

; Types: name, compile function, parameter
.section __DATA,__const
.p2align 3
.macro DTYPE name, fn, op
    .quad \name, \fn, \op
.endm
Ldtypes:
    DTYPE Ln_noise, dt_noise, 0
    DTYPE Ln_shift_a, dt_shift, 0
    DTYPE Ln_shift_b, dt_shift, 1
    DTYPE Ln_blended, dt_blended, 0
    DTYPE Ln_islands, dt_islands, 0
    DTYPE Ln_dist, dt_dist, 0
    DTYPE Ln_gradient, dt_gradient, 0
    DTYPE Ln_add, dt_binary, OP_ADD
    DTYPE Ln_sub, dt_binary, OP_SUB
    DTYPE Ln_mul, dt_binary, OP_MUL
    DTYPE Ln_div, dt_binary, OP_DIV
    DTYPE Ln_min, dt_binary, OP_MIN
    DTYPE Ln_max, dt_binary, OP_MAX
    DTYPE Ln_abs, dt_unary, OP_ABS
    DTYPE Ln_negate, dt_unary, OP_NEG
    DTYPE Ln_square, dt_unary, OP_SQUARE
    DTYPE Ln_cube, dt_unary, OP_CUBE
    DTYPE Ln_squeeze, dt_unary, OP_SQUEEZE
    DTYPE Ln_half, dt_leaky, 0x3f000000
    DTYPE Ln_quarter, dt_leaky, 0x3e800000
    DTYPE Ln_clamp, dt_clamp, 0
    DTYPE Ln_choice, dt_choice, 0
    DTYPE Ln_lerp, dt_lerp, 0
    DTYPE Ln_select, dt_select, 0
    DTYPE Ln_spline, dt_spline, 0
    DTYPE Ln_cache, dt_unary, OP_CACHE
    DTYPE Ln_upscale, dt_upscale, 0
    DTYPE Ln_top, dt_top, 0
    DTYPE Ln_slice, dt_slice, 0
    DTYPE Ln_balpha, dt_const, 0x3f800000   ; world_fields.rs, without a blender or structures:
    DTYPE Ln_boffset, dt_const, 0           ; alpha 1, offset 0, density unchanged
    DTYPE Ln_beard, dt_beard, 0
    DTYPE Ln_bdensity, dt_pass, 0
    .quad 0
.section __TEXT,__cstring,cstring_literals
Ln_noise:   .asciz "minecraft:noise"
Ln_shift_a: .asciz "minecraft:shift_a"
Ln_shift_b: .asciz "minecraft:shift_b"
Ln_blended: .asciz "minecraft:old_blended_noise"
Ln_islands: .asciz "minecraft:end_outer_islands"
Ln_dist:    .asciz "minecraft:distance_to_point"
Ln_gradient: .asciz "minecraft:gradient"
Ln_add:     .asciz "minecraft:add"
Ln_sub:     .asciz "minecraft:sub"
Ln_mul:     .asciz "minecraft:mul"
Ln_div:     .asciz "minecraft:div"
Ln_min:     .asciz "minecraft:min"
Ln_max:     .asciz "minecraft:max"
Ln_abs:     .asciz "minecraft:abs"
Ln_negate:  .asciz "minecraft:negate"
Ln_square:  .asciz "minecraft:square"
Ln_cube:    .asciz "minecraft:cube"
Ln_squeeze: .asciz "minecraft:squeeze"
Ln_half:    .asciz "minecraft:half_negative"
Ln_quarter: .asciz "minecraft:quarter_negative"
Ln_clamp:   .asciz "minecraft:clamp"
Ln_choice:  .asciz "minecraft:range_choice"
Ln_lerp:    .asciz "minecraft:lerp"
Ln_select:  .asciz "minecraft:interval_select"
Ln_spline:  .asciz "minecraft:spline"
Ln_cache:   .asciz "minecraft:cache"
Ln_upscale: .asciz "minecraft:upscale"
Ln_top:     .asciz "minecraft:find_top_surface"
Ln_slice:   .asciz "minecraft:slice"
Ln_balpha:  .asciz "minecraft:blend_alpha"
Ln_boffset: .asciz "minecraft:blend_offset"
Ln_beard:   .asciz "minecraft:beardifier"
Ln_bdensity: .asciz "minecraft:blend_density"
.text

; _dg_compile(DG*, const JN*) -> w0 node: a number, a registered name or an inline function
.set DC_ID, 0
FN _dg_compile
    ENTER 128
    mov x19, x0
    mov x20, x1
    ldrb w9, [x20, #JN_TYPE]
    cmp w9, #JT_NUM
    b.eq 1f
    cmp w9, #JT_STR
    b.eq 2f
    mov x0, x20
    CSTR x1, "type"
    bl _jd_need
    mov x1, sp
    mov w2, #128
    bl _jd_id
    ADR x21, Ldtypes
3:  ldr x1, [x21]
    cbz x1, 4f
    mov x0, sp
    bl _strcmp
    cbz w0, 5f
    add x21, x21, #24
    b 3b
4:  mov x0, sp
    bl _rt_log
    CSTR x0, "density: the function type in the line above is not supported"
    b _rt_panic
5:  ldp x9, x2, [x21, #8]
    mov x0, x19
    mov x1, x20
    blr x9
    b 6f
1:  mov x0, x20
    bl _jd_f32
    mov x0, x19
    bl dg_const
    b 6f
2:  mov x0, x20
    mov x1, sp
    mov w2, #128
    bl _jd_id
    mov x0, x19
    mov x1, sp
    bl _dg_named
6:  LEAVE

; dg_const(DG*, s0) -> w0 node
dg_const:
    stp x29, x30, [sp, #-16-ND_SIZE]!
    mov x29, sp
    add x1, sp, #16
    stp xzr, xzr, [x1]
    stp xzr, xzr, [x1, #16]
    stp xzr, xzr, [x1, #32]
    stp xzr, xzr, [x1, #48]
    str s0, [x1, #ND_F0]
    bl dg_add
    ldp x29, x30, [sp], #16+ND_SIZE
    ret

; The compile functions: (DG*, const JN*, x2 parameter) -> w0 node. They share this frame: x19 = DG,
; x20 = JN, x21 = parameter, a zeroed ND at [sp].
.macro DT_ENTER
    ENTER ND_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x2
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #32]
    stp xzr, xzr, [sp, #48]
.endm
.macro DT_LEAVE op
.ifnb \op
    mov w9, #\op
    strb w9, [sp, #ND_OP]
.endif
    mov x0, x19
    mov x1, sp
    bl dg_add
    LEAVE
.endm
; x0 = node of a JSON member: DT_KEY "input"
.macro DT_KEY key
    mov x0, x20
    CSTR x1, "\key"
    bl _jd_need
.endm
.macro DT_CHILD key
    DT_KEY "\key"
    mov x1, x0
    mov x0, x19
    bl _dg_compile
.endm

dt_const:                           ; x2 = bits of the value
    fmov s0, w2
    b dg_const

dt_beard:
    DT_ENTER
    DT_LEAVE OP_BEARD

dt_pass:
    DT_ENTER
    DT_CHILD "input"
    LEAVE

dt_unary:
    DT_ENTER
    strb w21, [sp, #ND_OP]
    DT_CHILD "input"
    str w0, [sp, #ND_A]
    DT_LEAVE

dt_leaky:
    DT_ENTER
    str w21, [sp, #ND_F0]
    DT_CHILD "input"
    str w0, [sp, #ND_A]
    DT_LEAVE OP_LEAKY

; DensityCompiler::compile_binary: constants become part of the operation, division by one a multiplication
dt_binary:
    DT_ENTER
    DT_CHILD "left"
    mov w22, w0
    DT_CHILD "right"
    mov w23, w0
    ldr x24, [x19, #DG_NODES]
    add w25, w21, #OP_ADDC-OP_ADD
    add x9, x24, x22, lsl #6
    ldrb w10, [x9, #ND_OP]
    cbnz w10, 1f
    ldr w10, [x9, #ND_F0]           ; constant op right
    str w10, [sp, #ND_F0]
    str w23, [sp, #ND_A]
    strb w25, [sp, #ND_OP]
    b 5f
1:  add x9, x24, x23, lsl #6
    ldrb w10, [x9, #ND_OP]
    cbnz w10, 4f
    ldr s0, [x9, #ND_F0]            ; left op constant
    cmp w21, #OP_SUB
    b.ne 2f
    fneg s0, s0
    mov w25, #OP_ADDC
2:  cmp w21, #OP_DIV
    b.ne 3f
    fmov s1, #1.0
    fdiv s0, s1, s0
    mov w25, #OP_MULC
3:  str s0, [sp, #ND_F0]
    str w22, [sp, #ND_A]
    strb w25, [sp, #ND_OP]
    b 5f
4:  stp w22, w23, [sp, #ND_A]
    strb w21, [sp, #ND_OP]
5:  DT_LEAVE

dt_clamp:
    DT_ENTER
    DT_CHILD "input"
    str w0, [sp, #ND_A]
    DT_KEY "min"
    bl _jd_f32
    str s0, [sp, #ND_F0]
    DT_KEY "max"
    bl _jd_f32
    str s0, [sp, #ND_F1]
    DT_LEAVE OP_CLAMP

dt_choice:
    DT_ENTER
    DT_CHILD "input"
    str w0, [sp, #ND_A]
    DT_CHILD "when_in_range"
    str w0, [sp, #ND_B]
    DT_CHILD "when_out_of_range"
    str w0, [sp, #ND_C]
    DT_KEY "min_inclusive"
    bl _jd_f32
    str s0, [sp, #ND_F0]
    DT_KEY "max_exclusive"
    bl _jd_f32
    str s0, [sp, #ND_F1]
    DT_LEAVE OP_CHOICE

dt_lerp:
    DT_ENTER
    DT_CHILD "alpha"
    str w0, [sp, #ND_A]
    DT_CHILD "first"
    str w0, [sp, #ND_B]
    DT_CHILD "second"
    str w0, [sp, #ND_C]
    DT_LEAVE OP_LERP

; x0 = JN with an axis name -> w0 = 0, 1, 2
Ldt_axis:
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_STR
    b.ne dt_bad
    ldr x9, [x0, #JN_PTR]
    ldrb w9, [x9]
    sub w0, w9, #'x'
    cmp w0, #2
    b.hi dt_bad
    ret
dt_bad:
    CSTR x0, "density: malformed or unsupported function"
    b _rt_panic

dt_gradient:
    DT_ENTER
    DT_KEY "axis"
    bl Ldt_axis
    str w0, [sp, #ND_I0]
    DT_KEY "from_coordinate"
    bl _jd_i32
    str w0, [sp, #ND_I1]
    DT_KEY "to_coordinate"
    bl _jd_i32
    str w0, [sp, #ND_I2]
    DT_KEY "from_value"
    bl _jd_f32
    str s0, [sp, #ND_F0]
    DT_KEY "to_value"
    bl _jd_f32
    ldr s1, [sp, #ND_F0]            ; factor = (to - from) / (float) (to - from coordinate)
    fsub s0, s0, s1
    ldp w9, w10, [sp, #ND_I1]
    sub w9, w10, w9
    scvtf s1, w9
    fdiv s0, s0, s1
    str s0, [sp, #ND_F1]
    mov x0, x20
    CSTR x1, "tiling"
    bl _jd_get
    cbnz x0, dt_bad_near
    DT_LEAVE OP_GRAD
dt_bad_near:
    b dt_bad

dt_slice:
    DT_ENTER
    DT_CHILD "input"
    str w0, [sp, #ND_A]
    DT_KEY "axis"
    bl Ldt_axis
    str w0, [sp, #ND_I0]
    DT_KEY "coordinate"
    bl _jd_i32
    str w0, [sp, #ND_I1]
    DT_LEAVE OP_SLICE

dt_top:
    DT_ENTER
    DT_CHILD "density"
    str w0, [sp, #ND_A]
    DT_CHILD "upper_bound"
    str w0, [sp, #ND_B]
    DT_KEY "lower_bound"
    bl _jd_i32
    str w0, [sp, #ND_I0]
    DT_KEY "cell_height"
    bl _jd_i32
    str w0, [sp, #ND_I1]
    cmp w0, #0
    b.le dt_bad_near
    DT_LEAVE OP_TOP

dt_upscale:
    DT_ENTER
    DT_CHILD "input"
    str w0, [sp, #ND_A]
    mov w22, #0
1:  CSTR x9, "x"
    CSTR x10, "y"
    CSTR x11, "z"
    cmp w22, #1
    csel x1, x9, x10, lo
    csel x1, x1, x11, ls
    mov x0, x20
    bl _jd_need
    mov x23, x0
    CSTR x1, "mode"
    bl _jd_need
    CSTR x1, "interpolate_linear"
    bl _jd_is
    cbz w0, dt_bad_near
    mov x0, x23
    CSTR x1, "cell_size"
    bl _jd_need
    bl _jd_i32
    cmp w0, #0
    b.le dt_bad_near
    add x9, sp, #ND_I0
    str w0, [x9, w22, uxtw #2]
    add w22, w22, #1
    cmp w22, #3
    b.ne 1b
    DT_LEAVE OP_UPSCALE

dt_dist:
    DT_ENTER
    DT_KEY "metric"
    CSTR x1, "euclidean"
    bl _jd_is
    cbz w0, dt_bad_near
    DT_KEY "point"
    ldr w9, [x0, #JN_COUNT]
    cmp w9, #3
    b.ne dt_bad_near
    ldr x22, [x0, #JN_CHILD]
    mov w23, #0
1:  mov x0, x22
    bl _jd_i32
    add x9, sp, #ND_I0
    str w0, [x9, w23, uxtw #2]
    add w23, w23, #1
    ldr x22, [x22, #JN_NEXT]
    cbnz x22, 1b
    DT_LEAVE OP_DIST

dt_islands:
    ENTER ND_SIZE+GR_SIZE
    mov x19, x0
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #32]
    stp xzr, xzr, [sp, #48]
    add x0, sp, #ND_SIZE
    ldr x1, [x19, #DG_SEED]
    mov w2, #1
    bl _gr_seed
    MOV32 w22, 17292
1:  add x0, sp, #ND_SIZE
    bl _gr_int
    subs w22, w22, #1
    b.ne 1b
    mov x0, #PN_SIZE
    mov x1, #1
    bl _wa_calloc
    cbz x0, dt_bad_near
    str x0, [sp, #ND_P]
    add x1, sp, #ND_SIZE
    movi d0, #0
    bl pn_init
    DT_LEAVE OP_ISLANDS

; x0 = JN with a noise name -> x0 = NS*
Ldt_noiseref:
    stp x29, x30, [sp, #-144]!
    mov x29, sp
    add x1, sp, #16
    mov w2, #128
    bl _jd_id
    mov x0, x19
    add x1, sp, #16
    bl _dg_noise
    ldp x29, x30, [sp], #144
    ret

; w0 = node of an optional member x1, 0 (the constant 0) when it is missing
Ldt_optional:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x20
    bl _jd_get
    cbz x0, 1f
    mov x1, x0
    mov x0, x19
    bl _dg_compile
1:  ldp x29, x30, [sp], #16
    ret

dt_noise:
    DT_ENTER
    DT_KEY "noise"
    bl Ldt_noiseref
    str x0, [sp, #ND_P]
    DT_KEY "xz_scale"
    bl _jd_f64
    str d0, [sp, #ND_D0]
    DT_KEY "y_scale"
    bl _jd_f64
    str d0, [sp, #ND_D1]
    CSTR x1, "shift_x"
    bl Ldt_optional
    str w0, [sp, #ND_A]
    CSTR x1, "shift_z"
    bl Ldt_optional
    str w0, [sp, #ND_B]
    CSTR x1, "shift_y"
    bl Ldt_optional
    cbnz w0, dt_bad_near
    ldp w9, w10, [sp, #ND_A]
    orr w9, w9, w10
    cmp w9, #0
    mov w9, #OP_NOISE
    cinc w9, w9, ne                 ; OP_SHNOISE
    strb w9, [sp, #ND_OP]
    DT_LEAVE

; shift_a: noise(x/4, 0, z/4) * 4, shift_b: noise(z/4, x/4, 0) * 4
dt_shift:
    DT_ENTER
    DT_KEY "noise"
    bl Ldt_noiseref
    str x0, [sp, #ND_P]
    cbnz x21, 1f
    fmov d0, #0.25
    str d0, [sp, #ND_D0]
    mov w9, #OP_NOISE
    strb w9, [sp, #ND_OP]
    mov x0, x19
    mov x1, sp
    bl dg_add
    str xzr, [sp, #ND_P]
    str xzr, [sp, #ND_D0]
    strb wzr, [sp, #ND_AXES]
    str w0, [sp, #ND_A]
    fmov s0, #4.0
    str s0, [sp, #ND_F0]
    DT_LEAVE OP_MULC
1:  DT_LEAVE OP_SHIFTB

; BlendedNoise::compile: lerp(clamp(main + 0.5, 0, 1), min limit, max limit)
.set DB_GR, ND_SIZE
.set DB_N, DB_GR+GR_SIZE        ; numbers of the parameters: f64[5]
dt_blended:
    ENTER DB_N+48
    mov x19, x0
    mov x20, x1
    DT_KEY "xz_scale"
    bl _jd_f64
    fmov d8, d0
    DT_KEY "y_scale"
    bl _jd_f64
    fmov d9, d0
    DT_KEY "xz_factor"
    bl _jd_f64
    fmov d10, d0
    DT_KEY "y_factor"
    bl _jd_f64
    fmov d11, d0
    DT_KEY "smear_scale_multiplier"
    bl _jd_f64
    fmov d12, d0
    ; the random source: legacy: the world seed itself, else named minecraft:terrain
    add x0, sp, #DB_GR
    ldr w9, [x19, #DG_LEGACY]
    cbnz w9, 1f
    add x1, x19, #DG_POS
    CSTR x2, "minecraft:terrain"
    bl _pr_hash
    b 2f
1:  ldr x1, [x19, #DG_SEED]
    mov w2, #1
    bl _gr_seed
2:  ADR x9, Lbl_consts
    ldr d0, [x9]
    fmul d8, d0, d8                 ; xz scale
    fmul d9, d0, d9                 ; y scale
    fmul d13, d9, d12               ; smear
    ; min limit, max limit, main, drawn in this order
    mov w24, #0
3:  stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    stp xzr, xzr, [sp, #32]
    stp d8, d9, [sp, #ND_D0]
    ADR x9, Lbl_consts
    add x0, sp, #DB_GR
    mov w1, #16
    fmov d0, d13
    ldr d1, [x9, #8]
    cmp w24, #2
    b.ne 4f
    mov w1, #8
    fdiv d0, d13, d11
    ldr d1, [x9, #16]
    fdiv d2, d8, d10
    fdiv d3, d9, d11
    stp d2, d3, [sp, #ND_D0]
4:  bl ns_blended
    str x0, [sp, #ND_P]
    mov w9, #OP_NOISE
    strb w9, [sp, #ND_OP]
    mov x0, x19
    mov x1, sp
    bl dg_add
    add x9, sp, #DB_N
    str w0, [x9, w24, uxtw #2]
    add w24, w24, #1
    cmp w24, #3
    b.ne 3b
    ; main + 0.5
    str xzr, [sp]
    str xzr, [sp, #ND_P]
    stp xzr, xzr, [sp, #ND_D0]
    str w0, [sp, #ND_A]
    fmov s0, #0.5
    str s0, [sp, #ND_F0]
    mov w9, #OP_ADDC
    strb w9, [sp, #ND_OP]
    mov x0, x19
    mov x1, sp
    bl dg_add
    str w0, [sp, #ND_A]
    fmov s0, #1.0
    stp wzr, wzr, [sp, #ND_F0]
    str s0, [sp, #ND_F1]
    mov w9, #OP_CLAMP
    strb w9, [sp, #ND_OP]
    mov x0, x19
    mov x1, sp
    bl dg_add
    str w0, [sp, #ND_A]
    str xzr, [sp, #ND_F0]
    ldp w9, w10, [sp, #DB_N]
    stp w9, w10, [sp, #ND_B]
    DT_LEAVE OP_LERP

dt_select:
    DT_ENTER
    DT_CHILD "input"
    str w0, [sp, #ND_A]
    ldr x9, [x19, #DG_NODES]
    add x9, x9, x0, lsl #6
    ldrb w25, [x9, #ND_AXES]
    DT_KEY "thresholds"
    mov x22, x0
    DT_KEY "functions"
    mov x23, x0
    ldr w24, [x22, #JN_COUNT]
    ldr w9, [x23, #JN_COUNT]
    add w10, w24, #1
    cmp w9, w10
    b.ne dt_bad_near
    lsl w0, w24, #3
    add w0, w0, #16
    mov w1, #1
    bl _wa_calloc
    cbz x0, dt_bad_near
    str x0, [sp, #ND_P]
    add x26, x0, #IS_THR
    str w24, [x0, #IS_N]
    ldr x22, [x22, #JN_CHILD]
1:  cbz x22, 2f
    mov x0, x22
    bl _jd_f32
    str s0, [x26], #4
    ldr x22, [x22, #JN_NEXT]
    b 1b
2:  ldr x22, [x23, #JN_CHILD]
3:  mov x0, x19
    mov x1, x22
    bl _dg_compile
    str w0, [x26], #4
    ldr x9, [x19, #DG_NODES]
    add x9, x9, x0, lsl #6
    ldrb w9, [x9, #ND_AXES]
    orr w25, w25, w9
    ldr x22, [x22, #JN_NEXT]
    cbnz x22, 3b
    strb w25, [sp, #ND_AXES]
    DT_LEAVE OP_SELECT

dt_spline:
    DT_ENTER
    mov x0, #SH_SIZE
    mov x1, #1
    bl _wa_calloc
    cbz x0, dt_bad_near2
    mov x22, x0
    str x0, [sp, #ND_P]
    DT_KEY "spline"
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_OBJ
    b.ne dt_bad_near2
    mov x1, x0
    mov x0, x19
    mov x2, x22
    bl sp_build
    str x0, [x22, #SH_ROOT]
    ; axes of all coordinates
    ldr w9, [x22, #SH_N]
    add x10, x22, #SH_NODES
    ldr x11, [x19, #DG_NODES]
    mov w12, #0
1:  ldr w13, [x10], #4
    add x13, x11, x13, lsl #6
    ldrb w13, [x13, #ND_AXES]
    orr w12, w12, w13
    subs w9, w9, #1
    b.ne 1b
    strb w12, [sp, #ND_AXES]
    DT_LEAVE OP_SPLINE
dt_bad_near2:
    b dt_bad

; sp_build(DG*, const JN *spline object, SH*) -> SP*, recursive
sp_build:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    DT_CHILD "coordinate"
    ; its number in the list
    ldr w9, [x21, #SH_N]
    add x10, x21, #SH_NODES
    mov w22, #0
1:  cmp w22, w9
    b.eq 2f
    ldr w11, [x10, w22, uxtw #2]
    cmp w11, w0
    b.eq 3f
    add w22, w22, #1
    b 1b
2:  cmp w9, #SH_MAX
    b.hs dt_bad_near2
    str w0, [x10, w22, uxtw #2]
    add w9, w9, #1
    str w9, [x21, #SH_N]
3:  DT_KEY "points"
    ldr w23, [x0, #JN_COUNT]
    ldr x24, [x0, #JN_CHILD]
    cbz w23, dt_bad_near2
    mov w9, #SPP_SIZE
    umull x0, w23, w9
    add x0, x0, #SP_PTS
    mov x1, #1
    bl _wa_calloc
    cbz x0, dt_bad_near2
    mov x25, x0
    stp w23, w22, [x25]
    add x26, x25, #SP_PTS
4:  mov x0, x24
    CSTR x1, "location"
    bl _jd_need
    bl _jd_f32
    str s0, [x26, #SPP_LOC]
    mov x0, x24
    CSTR x1, "derivative"
    bl _jd_need
    bl _jd_f32
    str s0, [x26, #SPP_DER]
    mov x0, x24
    CSTR x1, "value"
    bl _jd_need
    ldrb w9, [x0, #JN_TYPE]
    cmp w9, #JT_OBJ
    b.eq 5f
    bl _jd_f32
    str s0, [x26, #SPP_VAL]
    b 6f
5:  mov x1, x0
    mov x0, x19
    mov x2, x21
    bl sp_build
    str x0, [x26, #SPP_CHILD]
6:  add x26, x26, #SPP_SIZE
    ldr x24, [x24, #JN_NEXT]
    cbnz x24, 4b
    mov x0, x25
    LEAVE

; ---------------------------------------------------------------------------------------------------
; Evaluation
; ---------------------------------------------------------------------------------------------------

; Memory of a world. Everything the generator's modules allocate comes from one zone, so that leaving the world
; frees it all at once. Several worlds may be open: a thread that works for one has said so (_wa_as; worldgen.s does it with each
; worker it hands out), for others the generator knows (_gen_zone). Then comes the zone of _wa_open, for tests; without any
; these are malloc and calloc. Plain free and realloc work on all of it.
.zerofill __DATA,__bss,wa_zone,8,3
.zerofill __DATA,__bss,wa_key,8,3       ; pthread_key_t + 1 of a thread's zone, 0 none yet

; _wa_open(): a new zone for what follows. One thread, before _wg_make.
FN _wa_open
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, #0
    mov w1, #0
    bl _malloc_create_zone
    ADR x9, wa_zone
    str x0, [x9]
    ldp x29, x30, [sp], #16
    ret

; _wa_close(): frees everything allocated since _wa_open. No other thread may use the generator.
FN _wa_close
    ADR x9, wa_zone
    ldr x0, [x9]
    str xzr, [x9]
    cbz x0, 1f
    b _malloc_destroy_zone
1:  ret

; _wa_as(zone or 0) -> the one before: what this thread allocates below comes from there. The first call of a process before
; other threads call it (_gen_open).
FN _wa_as
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ADR x20, wa_key
    ldr x9, [x20]
    cbnz x9, 1f
    add x0, sp, #32
    mov x1, #0
    bl _pthread_key_create
    cbnz w0, 9f
    ldr x9, [sp, #32]
    add x9, x9, #1
    str x9, [x20]
1:  sub x0, x9, #1
    bl _pthread_getspecific
    ldr x9, [x20]
    mov x20, x0
    cmp x0, x19
    b.eq 2f
    sub x0, x9, #1
    mov x1, x19
    bl _pthread_setspecific
2:  mov x0, x20
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
9:  CSTR x0, "density: no thread key"
    b _rt_panic

; wa_mine() -> x0 the zone to use, 0 none
wa_mine:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x9, wa_key
    ldr x9, [x9]
    cbz x9, 1f
    sub x0, x9, #1
    bl _pthread_getspecific
    cbnz x0, 2f
1:  GOT x16, _gen_zone              ; a bl would stay with the stub below
    blr x16
    cbnz x0, 2f
    ADR x9, wa_zone
    ldr x0, [x9]
2:  ldp x29, x30, [sp], #16
    ret
; worldgen.s
.p2align 2
    .long 0                         ; ld takes a weak symbol at the start of a section for a normal one
.globl _gen_zone
.weak_definition _gen_zone
.p2align 2
_gen_zone:
    mov x0, #0
    ret

; _wa_malloc(bytes), _wa_calloc(count, bytes) -> memory or NULL. Any thread.
FN _wa_malloc
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl wa_mine
    ldr x1, [sp, #16]
    ldp x29, x30, [sp], #32
    cbz x0, 1f
    b _malloc_zone_malloc
1:  mov x0, x1
    b _malloc
FN _wa_calloc
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl wa_mine
    ldp x1, x2, [sp, #16]
    ldp x29, x30, [sp], #32
    cbz x0, 1f
    b _malloc_zone_calloc
1:  mov x0, x1
    mov x1, x2
    b _calloc

; _dn_new(DG*) -> SC*: a context for one thread. The graph must be complete.
FN _dn_new
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr w9, [x0, #DG_NCACHES]
    mov w10, #CS_SIZE
    umull x0, w9, w10
    add x0, x0, #SC_CACHES
    mov x1, #1
    bl _wa_calloc
    cbz x0, 9f
    ldr w9, [x19, #DG_NCACHES]
    str w9, [x0, #SC_NCACHES]
    ldr x9, [x19, #DG_NODES]
    stp x19, x9, [x0, #SC_DG]
    mov x19, x0
    mov x0, #SC_ARENA
    bl _wa_malloc
    cbz x0, 9f
    add x9, x0, #15
    and x9, x9, #~15
    str x0, [x19, #SC_BASE]
    str x9, [x19, #SC_TOP]
    mov x10, #SC_ARENA
    add x9, x0, x10
    str x9, [x19, #SC_END]
    mov x0, x19
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
9:  CSTR x0, "density: out of memory"
    b _rt_panic

; _dn_free(SC*)
FN _dn_free
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    add x20, x0, #SC_CACHES
    ldr w21, [x0, #SC_NCACHES]
1:  cbz w21, 2f
    ldr x0, [x20, #CS_BUF]
    bl _free
    add x20, x20, #CS_SIZE
    sub w21, w21, #1
    b 1b
2:  ldr x0, [x19, #SC_BASE]
    bl _free
    mov x0, x19
    bl _free
    ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; _dn_reset(SC*): forgets all cached values, keeps the memory. Leaf.
FN _dn_reset
    ldr w9, [x0, #SC_NCACHES]
    add x10, x0, #SC_CACHES
1:  cbz w9, 2f
    str wzr, [x10, #CS_HASVAL]
    str wzr, [x10, #CS_HASVOL]
    add x10, x10, #CS_SIZE
    sub w9, w9, #1
    b 1b
2:  ret

; _dn_alloc(SC*, x1 bytes) -> scratch memory, 16-aligned. Give it back by restoring the SC_TOP read before
; (_dn_mark, _dn_release). Leaf; clobbers x9, x10.
FN _dn_alloc
    ldp x9, x10, [x0, #SC_TOP]
    add x1, x1, #15
    and x1, x1, #~15
    add x1, x9, x1
    cmp x1, x10
    b.hi 1f
    str x1, [x0, #SC_TOP]
    mov x0, x9
    ret
1:  CSTR x0, "density: out of scratch memory"
    b _rt_panic
FN _dn_mark
    ldr x0, [x0, #SC_TOP]
    ret
FN _dn_release
    str x1, [x0, #SC_TOP]
    ret

; _dn_rest(SC*, w1 1 or 0): 1 gives the pages of the free scratch memory back to the system, 0 before it is used again. The
; memory stays usable without the second call, but the system would count it wrong. One thread, nothing being sampled.
FN _dn_rest
    ldp x9, x10, [x0, #SC_TOP]
    mov w2, #7                      ; MADV_FREE_REUSABLE
    mov w3, #8                      ; MADV_FREE_REUSE
    cmp w1, #0
    csel w2, w2, w3, ne
    mov x11, #0x3fff
    add x9, x9, x11
    bic x0, x9, x11
    bic x10, x10, x11
    subs x1, x10, x0
    b.ls 1f
    b _madvise
1:  ret

; sp_eval(const SP*, const float *coordinates) -> s0: SplineSampler (density/spline.rs). Recursive.
sp_eval:
    ldp w9, w10, [x0]
    ldr s0, [x1, w10, uxtw #2]
    fcmp s0, s0
    b.vs 5f                         ; NaN
    add x10, x0, #SP_PTS
    ldr s1, [x10, #SPP_LOC]
    fcmp s0, s1
    b.ls 6f                         ; at or before the first point
    mov w11, #SPP_SIZE
    sub w9, w9, #1
    umaddl x11, w9, w11, x10
    ldr s1, [x11, #SPP_LOC]
    fcmp s0, s1
    b.ge 7f                         ; at or behind the last point
1:  ldr s1, [x10, #SPP_SIZE+SPP_LOC]
    add x10, x10, #SPP_SIZE
    fcmp s0, s1
    b.pl 1b
    ; between x10 - 1 and x10
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp d8, d9, [sp, #32]
    str d10, [sp, #48]
    sub x19, x10, #SPP_SIZE
    mov x20, x1
    fmov s8, s0
    ldr s9, [x19, #SPP_VAL]
    ldr x0, [x19, #SPP_CHILD]
    cbz x0, 2f
    bl sp_eval
    fmov s9, s0
2:  ldr s10, [x19, #SPP_SIZE+SPP_VAL]
    ldr x0, [x19, #SPP_SIZE+SPP_CHILD]
    cbz x0, 3f
    mov x1, x20
    bl sp_eval
    fmov s10, s0
3:  ldp s1, s2, [x19]               ; left location, derivative
    ldp s3, s4, [x19, #SPP_SIZE]    ; right
    fsub s3, s3, s1                 ; width
    fsub s5, s8, s1
    fdiv s5, s5, s3                 ; alpha
    fsub s6, s10, s9                ; delta
    fmul s2, s2, s3
    fsub s2, s2, s6                 ; left correction
    fneg s4, s4
    fmul s4, s4, s3
    fadd s4, s4, s6                 ; right correction
    fmul s6, s5, s6
    fadd s6, s9, s6
    fmov s7, #1.0
    fsub s7, s7, s5
    fmul s7, s5, s7
    fsub s4, s4, s2
    fmul s4, s5, s4
    fadd s4, s2, s4
    fmul s7, s7, s4
    fadd s0, s6, s7
    ldp x19, x20, [sp, #16]
    ldp d8, d9, [sp, #32]
    ldr d10, [sp, #48]
    ldp x29, x30, [sp], #64
5:  ret
6:  mov x11, x10
7:  ; outside: the end point's value, continued along its derivative
    ldr s2, [x11, #SPP_VAL]
    ldr x0, [x11, #SPP_CHILD]
    cbz x0, 8f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x11, [sp, #16]
    str s0, [sp, #24]
    bl sp_eval
    fmov s2, s0
    ldr x11, [sp, #16]
    ldr s0, [sp, #24]
    ldp x29, x30, [sp], #32
8:  ldp s1, s3, [x11]
    fcmp s3, #0.0
    b.eq 9f
    fsub s0, s0, s1
    fmul s0, s3, s0
    fadd s0, s2, s0
    ret
9:  fmov s0, s2
    ret

; is_density(const PN*, w1 x, w2 z) -> s0: density/end_islands.rs. Divisions truncate.
is_density:
    ENTER
    mov x19, x0
    mov w9, #8
    sdiv w20, w1, w9
    sdiv w21, w2, w9
    add w9, w20, w20, lsr #31
    asr w22, w9, #1                 ; centre
    add w9, w21, w21, lsr #31
    asr w23, w9, #1
    sub w20, w20, w22, lsl #1       ; remainder
    sub w21, w21, w23, lsl #1
    MOV32 w9, 0xc2c80000            ; -100
    fmov s8, w9
    fmov s9, s8
    MOV32 w9, 3439
    scvtf s10, w9
    mov w9, #147
    scvtf s11, w9
    MOV64 x9, 0xbfeccccccccccccd    ; -0.9
    fmov d12, x9
    fmov s13, #13.0
    mov w9, #100
    scvtf s14, w9
    mov w9, #80
    scvtf s15, w9
    mov w24, #-12
1:  mov w25, #-12
    add w26, w22, w24               ; island
2:  add w27, w23, w25
    smull x9, w26, w26
    smaddl x9, w27, w27, x9
    cmp x9, #1, lsl #12
    b.le 4f
    mov x0, x19
    scvtf d0, w26
    scvtf d1, w27
    bl _simplex_get2
    fcvt s0, d0
    fcvt d0, s0
    fcvt s1, d12                    ; the comparison is in float
    fcvt d1, s1
    fcmp d0, d1
    b.ge 4f
    scvtf s0, w26
    fabs s0, s0
    fmul s0, s0, s10
    scvtf s1, w27
    fabs s1, s1
    fmul s1, s1, s11
    fadd s0, s0, s1
    ; s0 % 13, exact for these sizes: s0 is an integer; fmod in double is exact below 2^53
    fcvt d0, s0
    fcvt d1, s13
    fdiv d2, d0, d1
    frintz d2, d2
    fmsub d0, d2, d1, d0
    fcvt s0, d0
    fmov s1, #9.0
    fadd s0, s0, s1                 ; scale
    sub w9, w20, w24, lsl #1
    scvtf s1, w9
    sub w9, w21, w25, lsl #1
    scvtf s2, w9
    fmul s1, s1, s1
    fmul s2, s2, s2
    fadd s1, s1, s2
    fcvt d1, s1
    fsqrt d1, d1
    fcvt s1, d1
    fmul s0, s1, s0
    fsub s0, s14, s0
    fmax s0, s0, s9
    fmin s0, s0, s15
    fmax s8, s8, s0
4:  add w25, w25, #1
    cmp w25, #13
    b.ne 2b
    add w24, w24, #1
    cmp w24, #13
    b.ne 1b
    fmov s0, #8.0
    fsub s0, s8, s0
    mov w9, #128
    scvtf s1, w9
    fdiv s0, s0, s1
    LEAVE

; The terrain adaptation comes from structure.s. Without it nothing ever sets SC_BEARD, and these stay stubs. The call
; goes through the GOT: inside this file the assembler would bind it to the stub.
.irp n, _beard_value, _beard_volume
    .globl \n
    .weak_definition \n
    .p2align 2
\n:
    ret
.endr
.macro BEARDCALL name
    adrp x16, \name@GOTPAGE
    ldr x16, [x16, \name@GOTPAGEOFF]
    blr x16
.endm

; _den_value(SC*, w1 node, w2 x, w3 y, w4 z) -> s0: DensitySampler::sample_value. Recursive.
; x19 = SC, x20 = ND, w21-w23 = position; a coordinate the node does not depend on is read as 0
; (the slices that DensityCompiler::slice_uniform_axes inserts).
FN _den_value
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    stp d8, d9, [sp, #64]
    mov x19, x0
    ldr x9, [x0, #SC_NODES]
    ubfiz x10, x1, #6, #32
    add x20, x9, x10
    ldrb w10, [x20, #ND_OP]
    ldrb w11, [x20, #ND_AXES]
    tst w11, #1
    csel w21, w2, wzr, ne
    tst w11, #2
    csel w22, w3, wzr, ne
    tst w11, #4
    csel w23, w4, wzr, ne
    adr x9, Lvs_tab
    ldrsw x10, [x9, x10, lsl #2]
    add x9, x9, x10
    br x9
.macro VS_CHILD f                   ; s0 = input \f at this position
    ldr w1, [x20, #\f]
    mov x0, x19
    mov w2, w21
    mov w3, w22
    mov w4, w23
    bl _den_value
.endm
Lvs_ret:
    ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x23, x24, [sp, #48]
    ldp d8, d9, [sp, #64]
    ldp x29, x30, [sp], #80
    ret
Lvs_const:
    ldr s0, [x20, #ND_F0]
    b Lvs_ret
Lvs_noise:
    ldr x0, [x20, #ND_P]
    ldp d3, d4, [x20, #ND_D0]
    scvtf d0, w21
    scvtf d1, w22
    scvtf d2, w23
    fmul d0, d0, d3
    fmul d1, d1, d4
    fmul d2, d2, d3
    bl _ns_get3
    b Lvs_ret
Lvs_shnoise:
    VS_CHILD ND_A
    fmov s8, s0
    VS_CHILD ND_B
    fcvt d2, s0
    fcvt d0, s8
    ldp d3, d4, [x20, #ND_D0]
    scvtf d5, w21
    fmul d5, d5, d3
    fadd d0, d5, d0
    scvtf d1, w22
    fmul d1, d1, d4
    scvtf d5, w23
    fmul d5, d5, d3
    fadd d2, d5, d2
    ldr x0, [x20, #ND_P]
    bl _ns_get3
    b Lvs_ret
Lvs_shiftb:
    ldr x0, [x20, #ND_P]
    fmov d3, #0.25
    scvtf d0, w23
    fmul d0, d0, d3
    scvtf d1, w21
    fmul d1, d1, d3
    movi d2, #0
    bl _ns_get3
    fmov s1, #4.0
    fmul s0, s0, s1
    b Lvs_ret
Lvs_beard:
    movi d0, #0
    ldr x0, [x19, #SC_BEARD]
    cbz x0, Lvs_ret
    mov w1, w21
    mov w2, w22
    mov w3, w23
    BEARDCALL _beard_value
    b Lvs_ret
Lvs_islands:
    ldr x0, [x20, #ND_P]
    mov w1, w21
    mov w2, w23
    bl is_density
    b Lvs_ret
Lvs_dist:
    ldp w9, w10, [x20, #ND_I0]
    ldr w11, [x20, #ND_I2]
    sub w9, w9, w21
    sub w10, w10, w22
    sub w11, w11, w23
    scvtf s0, w9
    scvtf s1, w10
    scvtf s2, w11
    fmul s0, s0, s0
    fmul s1, s1, s1
    fmul s2, s2, s2
    fadd s0, s0, s1
    fadd s0, s0, s2
    fcvt d0, s0
    fsqrt d0, d0
    fcvt s0, d0
    b Lvs_ret
Lvs_grad:
    ldp w9, w10, [x20, #ND_I0]
    ldr w11, [x20, #ND_I2]
    cmp w9, #1
    csel w9, w21, w22, lo
    csel w9, w9, w23, ls
    bl Lgradient
    b Lvs_ret
Lvs_add:
    VS_CHILD ND_A
    fmov s8, s0
    VS_CHILD ND_B
    fadd s0, s8, s0
    b Lvs_ret
Lvs_sub:
    VS_CHILD ND_A
    fmov s8, s0
    VS_CHILD ND_B
    fsub s0, s8, s0
    b Lvs_ret
Lvs_mul:
    VS_CHILD ND_A
    fcmp s0, #0.0                   ; 0 * anything = +0, the right side is not read
    b.eq Lvs_zero
    fmov s8, s0
    VS_CHILD ND_B
    fmul s0, s8, s0
    b Lvs_ret
Lvs_zero:
    movi d0, #0
    b Lvs_ret
Lvs_div:
    VS_CHILD ND_A
    fcmp s0, #0.0
    b.eq Lvs_zero
    fmov s8, s0
    VS_CHILD ND_B
    fdiv s0, s8, s0
    b Lvs_ret
Lvs_min:                            ; Java's min and max are fmin and fmax
    VS_CHILD ND_A
    fmov s8, s0
    VS_CHILD ND_B
    fmin s0, s8, s0
    b Lvs_ret
Lvs_max:
    VS_CHILD ND_A
    fmov s8, s0
    VS_CHILD ND_B
    fmax s0, s8, s0
    b Lvs_ret
Lvs_addc:
    VS_CHILD ND_A
    ldr s1, [x20, #ND_F0]
    fadd s0, s0, s1
    b Lvs_ret
Lvs_rsubc:
    VS_CHILD ND_A
    ldr s1, [x20, #ND_F0]
    fsub s0, s1, s0
    b Lvs_ret
Lvs_mulc:
    VS_CHILD ND_A
    ldr s1, [x20, #ND_F0]
    fmul s0, s0, s1
    b Lvs_ret
Lvs_rdivc:
    VS_CHILD ND_A
    ldr s1, [x20, #ND_F0]
    fdiv s0, s1, s0
    b Lvs_ret
Lvs_minc:
    VS_CHILD ND_A
    ldr s1, [x20, #ND_F0]
    fmin s0, s0, s1
    b Lvs_ret
Lvs_maxc:
    VS_CHILD ND_A
    ldr s1, [x20, #ND_F0]
    fmax s0, s0, s1
    b Lvs_ret
Lvs_abs:
    VS_CHILD ND_A
    fabs s0, s0
    b Lvs_ret
Lvs_neg:
    VS_CHILD ND_A
    fneg s0, s0
    b Lvs_ret
Lvs_square:
    VS_CHILD ND_A
    fmul s0, s0, s0
    b Lvs_ret
Lvs_cube:
    VS_CHILD ND_A
    fmul s1, s0, s0
    fmul s0, s1, s0
    b Lvs_ret
Lvs_squeeze:
    VS_CHILD ND_A
    fmov s1, #-1.0
    fmov s2, #1.0
    fmax s0, s0, s1
    fmin s0, s0, s2
    fmov s1, #0.5
    fmul s1, s0, s1
    fmul s2, s0, s0
    fmul s2, s2, s0
    fmov s3, #24.0
    fdiv s2, s2, s3
    fsub s0, s1, s2
    b Lvs_ret
Lvs_leaky:
    VS_CHILD ND_A
    ldr s1, [x20, #ND_F0]
    fmul s1, s0, s1
    fcmp s0, #0.0
    fcsel s0, s0, s1, gt
    b Lvs_ret
Lvs_clamp:
    VS_CHILD ND_A
    ldp s1, s2, [x20, #ND_F0]
    fmax s0, s0, s1
    fmin s0, s0, s2
    b Lvs_ret
Lvs_choice:
    VS_CHILD ND_A
    ldp s1, s2, [x20, #ND_F0]
    fcmp s0, s1
    fccmp s0, s2, #0, ge            ; mi: min <= v < max
    b.mi 1f
    VS_CHILD ND_C
    b Lvs_ret
1:  VS_CHILD ND_B
    b Lvs_ret
Lvs_lerp:
    VS_CHILD ND_A
    fmov s1, #1.0
    fcmp s0, #0.0
    b.eq 1b
    fcmp s0, s1
    b.eq 2f
    fmov s8, s0
    VS_CHILD ND_B
    fmov s9, s0
    VS_CHILD ND_C
    fsub s0, s0, s9
    fmul s0, s8, s0
    fadd s0, s9, s0
    b Lvs_ret
2:  VS_CHILD ND_C
    b Lvs_ret
Lvs_select:
    VS_CHILD ND_A
    ldr x9, [x20, #ND_P]
    ldr w10, [x9], #4
    add x11, x9, x10, lsl #2        ; branches
1:  cbz w10, 2f
    ldr s1, [x9], #4
    fcmp s0, s1
    b.mi 2f
    add x11, x11, #4
    sub w10, w10, #1
    b 1b
2:  ldr w1, [x11]
    mov x0, x19
    mov w2, w21
    mov w3, w22
    mov w4, w23
    bl _den_value
    b Lvs_ret
Lvs_spline:
    sub sp, sp, #48
    ldr x24, [x20, #ND_P]
    str xzr, [sp, #40]
1:  ldr w9, [sp, #40]
    ldr w10, [x24, #SH_N]
    cmp w9, w10
    b.eq 2f
    add x10, x24, #SH_NODES
    ldr w1, [x10, x9, lsl #2]
    mov x0, x19
    mov w2, w21
    mov w3, w22
    mov w4, w23
    bl _den_value
    ldr w9, [sp, #40]
    str s0, [sp, x9, lsl #2]
    add w9, w9, #1
    str w9, [sp, #40]
    b 1b
2:  ldr x0, [x24, #SH_ROOT]
    mov x1, sp
    bl sp_eval
    add sp, sp, #48
    b Lvs_ret
Lvs_cache:
    ; the last value, then the last volume, then the function itself (density/cache.rs)
    ldr w9, [x20, #ND_SLOT]
    mov w10, #CS_SIZE
    umaddl x24, w9, w10, x19
    add x24, x24, #SC_CACHES
    ldp w9, w10, [x24, #CS_X]
    ldp w11, w12, [x24, #CS_X+8]
    ldr s0, [x24, #CS_VAL]
    cmp w9, w21
    ccmp w10, w22, #0, eq
    ccmp w11, w23, #0, eq
    ccmp w12, #1, #0, eq
    b.eq Lvs_ret
    ldr w9, [x24, #CS_HASVOL]
    cbz w9, 2f
    add x9, x24, #CS_VOL
    ; inside the volume, and a multiple of the step away from its corner, on every axis
    ldr w10, [x9, #VOL_MX]
    ldr w11, [x9, #VOL_DX]
    ldr w12, [x9, #VOL_SX]
    subs w10, w21, w10
    b.mi 2f
    udiv w13, w10, w11
    msub w14, w13, w11, w10
    cbnz w14, 2f
    cmp w13, w12
    b.hs 2f
    ldr w10, [x9, #VOL_MZ]
    ldr w11, [x9, #VOL_DZ]
    ldr w12, [x9, #VOL_SZ]
    subs w10, w23, w10
    b.mi 2f
    udiv w15, w10, w11
    msub w14, w15, w11, w10
    cbnz w14, 2f
    cmp w15, w12
    b.hs 2f
    madd w13, w13, w12, w15         ; x * sz + z
    ldr w10, [x9, #VOL_MY]
    ldr w11, [x9, #VOL_DY]
    ldr w12, [x9, #VOL_SY]
    subs w10, w22, w10
    b.mi 2f
    udiv w15, w10, w11
    msub w14, w15, w11, w10
    cbnz w14, 2f
    cmp w15, w12
    b.hs 2f
    madd w13, w13, w12, w15
    ldr x9, [x24, #CS_BUF]
    ldr s0, [x9, w13, uxtw #2]
    b Lvs_ret
2:  VS_CHILD ND_A
    stp w21, w22, [x24, #CS_X]
    str w23, [x24, #CS_X+8]
    fcmp s0, s0
    cset w9, vc                     ; a NaN is not remembered
    str w9, [x24, #CS_HASVAL]
    str s0, [x24, #CS_VAL]
    b Lvs_ret
Lvs_upscale:
    ; on a corner of the lattice: the input itself, else its 8 corners from a volume
    sub sp, sp, #96
    ldp w9, w10, [x20, #ND_I0]
    ldr w11, [x20, #ND_I2]
    stp w9, w10, [sp, #VOL_DX]
    str w11, [sp, #VOL_DZ]
.macro FLOORMOD r, v, m             ; r = v mod m, never negative. Clobbers w15
    sdiv w15, \v, \m
    msub \r, w15, \m, \v
    and  w15, \m, \r, asr #31
    add  \r, \r, w15
.endm
    FLOORMOD w12, w21, w9
    FLOORMOD w13, w22, w10
    FLOORMOD w14, w23, w11
    orr w15, w12, w13
    orr w15, w15, w14
    cbz w15, 1f
    scvtf s0, w12
    scvtf s1, w9
    fdiv s8, s0, s1                 ; alpha x
    scvtf s0, w14
    scvtf s1, w11
    fdiv s9, s0, s1                 ; alpha z
    scvtf s0, w13
    scvtf s1, w10
    fdiv s0, s0, s1                 ; alpha y
    str s0, [sp, #VOL_SIZE]
    sub w12, w21, w12
    sub w13, w22, w13
    sub w14, w23, w14
    mov w9, #2
    stp w9, w9, [sp]
    stp w9, w12, [sp, #VOL_SZ]
    stp w13, w14, [sp, #VOL_MY]
    ldr w1, [x20, #ND_A]
    mov x0, x19
    mov x2, sp
    add x3, sp, #64
    bl _den_volume
    ldp q0, q1, [sp, #64]           ; x0: z0y0 z0y1 z1y0 z1y1, then x1
    fmov s7, #1.0
    fsub s2, s7, s8                 ; (1-a)*first + a*second along x, z, y
    fmul v0.4s, v0.4s, v2.s[0]
    fmul v1.4s, v1.4s, v8.s[0]
    fadd v0.4s, v0.4s, v1.4s
    fsub s2, s7, s9
    dup v1.2d, v0.d[1]
    fmul v0.2s, v0.2s, v2.s[0]
    fmul v1.2s, v1.2s, v9.s[0]
    fadd v0.2s, v0.2s, v1.2s
    ldr s3, [sp, #VOL_SIZE]
    fsub s2, s7, s3
    fmul s1, s3, v0.s[1]
    fmul s0, s2, s0
    fadd s0, s0, s1
    add sp, sp, #96
    b Lvs_ret
1:  add sp, sp, #96
    VS_CHILD ND_A
    b Lvs_ret
Lvs_top:                            ; density/surface.rs
    VS_CHILD ND_B
    mov w2, w21
    mov w3, w23
    bl Ltop_search
    b Lvs_ret
Lvs_slice:
    ldp w9, w10, [x20, #ND_I0]
    cmp w9, #1
    csel w21, w10, w21, lo
    csel w22, w10, w22, eq
    csel w23, w10, w23, hi
    VS_CHILD ND_A
    b Lvs_ret
    .p2align 2
Lvs_tab:
.irp n, const, noise, shnoise, shiftb, islands, dist, grad, add, sub, mul, div, min, max, addc, rsubc, mulc, rdivc, minc, maxc, abs, neg, square, cube, squeeze, leaky, clamp, choice, lerp, select, spline, cache, upscale, top, slice, beard
    .long Lvs_\n - Lvs_tab
.endr

; Gradient at coordinate w9: x20 = ND, w10 = from, w11 = to -> s0. Clobbers w12, w13, s1.
Lgradient:
    cmp w10, w11
    csel w12, w10, w11, lt
    csel w13, w10, w11, gt
    cmp w9, w12
    csel w9, w12, w9, lt
    cmp w9, w13
    csel w9, w13, w9, gt
    sub w9, w9, w10
    scvtf s0, w9
    ldp s2, s1, [x20, #ND_F0]
    fmul s0, s0, s1
    fadd s0, s2, s0
    ret

; Highest cell level at or below s0 whose density is positive, x20 = ND of the search, x19 = SC,
; w2 = x, w3 = z -> s0, the lower bound when there is none
Ltop_search:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x21, x22, [sp, #16]
    stp x23, x24, [sp, #32]
    mov w21, w2
    mov w23, w3
    ldp w24, w9, [x20, #ND_I0]
    scvtf s1, w9
    fdiv s0, s0, s1
    fcvtms w22, s0
    mul w22, w22, w9
    cmp w22, w24
    b.le 2f
1:  ldr w1, [x20, #ND_A]
    mov x0, x19
    mov w2, w21
    mov w3, w22
    mov w4, w23
    bl _den_value
    fcmp s0, #0.0
    b.gt 3f
    ldr w9, [x20, #ND_I1]
    sub w22, w22, w9
    cmp w22, w24
    b.ge 1b
2:  mov w22, w24
3:  scvtf s0, w22
    ldp x21, x22, [sp, #16]
    ldp x23, x24, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; _den_volume(SC*, w1 node, const VOL*, float *out): DensitySampler::sample_volume. Recursive.
; out needs room for the point count rounded up to a multiple of 4; what lies behind the count is undefined.
; x19 = SC, x20 = ND, x21 = VOL, x22 = out, x23 = points, x24 = scratch mark
.set DV_CUT, VOL_SIZE*2         ; the volume without the axes that do not matter
FN _den_volume
    ENTER VOL_SIZE*3
    mov x19, x0
    ldr x9, [x0, #SC_NODES]
    ubfiz x10, x1, #6, #32
    add x20, x9, x10
    mov x21, x2
    mov x22, x3
    ldr x24, [x0, #SC_TOP]
    ldp w11, w12, [x21, #VOL_SX]
    ldp w13, w14, [x21, #VOL_SZ]
    mul w23, w11, w12
    mul w23, w23, w13
    ldrb w10, [x20, #ND_OP]
    cbz w10, Lvv_const
    cmp w10, #OP_GRAD
    b.eq Lvv_grad
    ; Axes the function does not depend on: evaluate one layer at coordinate 0 and repeat it.
    ; The bits depend on it: a flat volume takes other paths in the interpolation.
    ldrb w9, [x20, #ND_AXES]
    ldp q0, q1, [x21]
    ldr w15, [x21, #VOL_DZ]
    stp q0, q1, [sp, #DV_CUT]
    str w15, [sp, #DV_CUT+VOL_DZ]
    mov w16, #0                     ; coordinates that had to be cleared
    mov w17, #0                     ; sizes that had to be cut
    mov w15, #1
.irp a, 0, 1, 2
    tbnz w9, #\a, 1f
    ldr w10, [sp, #DV_CUT+VOL_MX+4*\a]
    orr w16, w16, w10
    str wzr, [sp, #DV_CUT+VOL_MX+4*\a]
    ldr w10, [sp, #DV_CUT+VOL_SX+4*\a]
    eor w10, w10, #1
    orr w17, w17, w10
    str w15, [sp, #DV_CUT+VOL_SX+4*\a]
1:
.endr
    cbnz w17, Lvv_spread
    cmp w16, #0
    add x9, sp, #DV_CUT
    csel x21, x9, x21, ne
    ldrb w10, [x20, #ND_OP]
    adr x9, Lvv_tab
    ldrsw x10, [x9, x10, lsl #2]
    add x9, x9, x10
    br x9

Lvv_ret:
    str x24, [x19, #SC_TOP]
Lvv_leave:
    LEAVE

; temporary buffer of x23 floats -> \r
.macro VV_TEMP r
    mov x0, x19
    lsl x1, x23, #2
    bl _dn_alloc
    mov \r, x0
.endm
; evaluates input \f over the same volume into \out
.macro VV_CHILD f, out
    ldr w1, [x20, #\f]
    mov x0, x19
    mov x2, x21
    mov x3, \out
    bl _den_volume
.endm
; runs a body on 4 values at a time: v0 in x9, writes v0 back
.macro VV_LOOP id, body
    mov x9, x22
    mov x10, x23
Lvvl_\id:
    ldr q0, [x9]
    \body
    str q0, [x9], #16
    subs x10, x10, #4
    b.gt Lvvl_\id
    b Lvv_ret
.endm

Lvv_beard:
    ldr x0, [x19, #SC_BEARD]
    cbz x0, 1f
    mov x1, x21
    mov x2, x22
    BEARDCALL _beard_volume
    b Lvv_leave
1:  mov x0, x22
    lsl x1, x23, #2
    bl _bzero
    b Lvv_leave
Lvv_const:
    ldr w9, [x20, #ND_F0]
    dup v0.4s, w9
    mov x9, x22
1:  str q0, [x9], #16
    subs x23, x23, #4
    b.gt 1b
    b Lvv_leave

Lvv_spread:
    ; reduced volume at DV_CUT -> temporary -> out
    ldp w9, w10, [sp, #DV_CUT+VOL_SX]
    ldr w11, [sp, #DV_CUT+VOL_SZ]
    mul w9, w9, w10
    mul w9, w9, w11
    mov x0, x19
    lsl x1, x9, #2
    bl _dn_alloc
    mov x25, x0
    ldr x9, [x19, #SC_NODES]
    sub x9, x20, x9
    lsr x1, x9, #6
    mov x0, x19
    add x2, sp, #DV_CUT
    mov x3, x25
    bl _den_volume
    ldp w0, w1, [x21, #VOL_SX]      ; sizes of the output
    ldr w2, [x21, #VOL_SZ]
    ldp w3, w4, [sp, #DV_CUT+VOL_SX]       ; and of the layer
    ldr w5, [sp, #DV_CUT+VOL_SZ]
    mov w6, #0                      ; x
1:  mov w7, #0                      ; z
2:  cmp w3, #1
    csel w9, wzr, w6, eq
    cmp w5, #1
    csel w10, wzr, w7, eq
    madd w9, w9, w5, w10
    mul w9, w9, w4
    add x9, x25, x9, lsl #2         ; source column
    mov w10, w1
    cmp w4, #1
    b.ne 5f
    ldr s0, [x9]
3:  str s0, [x22], #4
    subs w10, w10, #1
    b.ne 3b
    b 6f
5:  ldr s0, [x9], #4
    str s0, [x22], #4
    subs w10, w10, #1
    b.ne 5b
6:  add w7, w7, #1
    cmp w7, w2
    b.ne 2b
    add w6, w6, #1
    cmp w6, w0
    b.ne 1b
    b Lvv_ret

Lvv_grad:
    ; along y one column is computed and repeated, else each column has one value
    ldp w0, w10, [x20, #ND_I0]
    ldr w11, [x20, #ND_I2]
    ldp w1, w2, [x21, #VOL_SX]
    ldr w3, [x21, #VOL_SZ]
    mov w4, #0
1:  mov w5, #0
2:  mov w6, #0
3:  cmp w0, #1
    csel w7, w4, w6, lo             ; index along the axis
    csel w7, w7, w5, ls
    add x8, x21, x0, lsl #2
    ldr w9, [x8, #VOL_DX]
    ldr w8, [x8, #VOL_MX]
    madd w9, w7, w9, w8
    bl Lgradient
    str s0, [x22], #4
    add w6, w6, #1
    cmp w6, w2
    b.ne 3b
    add w5, w5, #1
    cmp w5, w3
    b.ne 2b
    add w4, w4, #1
    cmp w4, w1
    b.ne 1b
    b Lvv_leave

Lvv_noise:
    movi v0.4s, #0
    mov x9, x22
    mov x10, x23
1:  str q0, [x9], #16
    subs x10, x10, #4
    b.gt 1b
    ldr x0, [x20, #ND_P]
    mov x1, x22
    mov x2, x21
    ldp d0, d1, [x20, #ND_D0]
    fmov s2, #1.0
    bl _ns_vol
    b Lvv_ret

Lvv_shnoise:
    VV_CHILD ND_A, x22
    VV_TEMP x25
    VV_CHILD ND_B, x25
    ldp w26, w27, [x21, #VOL_SX]    ; counts down x; y
    ldp d8, d9, [x20, #ND_D0]
    ldr w28, [x21, #VOL_MX]
1:  scvtf d10, w28
    fmul d10, d10, d8
    ldr w23, [x21, #VOL_MZ]
    ldr w9, [x21, #VOL_SZ]
    str w9, [sp, #VOL_SIZE]
2:  scvtf d11, w23
    fmul d11, d11, d8
    ldr w9, [x21, #VOL_MY]
    str w9, [sp, #VOL_SIZE+4]
    ldr w27, [x21, #VOL_SY]
3:  ldr w9, [sp, #VOL_SIZE+4]
    scvtf d1, w9
    fmul d1, d1, d9
    ldr w10, [x21, #VOL_DY]
    add w9, w9, w10
    str w9, [sp, #VOL_SIZE+4]
    ldr s0, [x22]
    fcvt d0, s0
    fadd d0, d10, d0
    ldr s2, [x25], #4
    fcvt d2, s2
    fadd d2, d11, d2
    ldr x0, [x20, #ND_P]
    bl _ns_get3
    str s0, [x22], #4
    subs w27, w27, #1
    b.ne 3b
    ldr w9, [x21, #VOL_DZ]
    add w23, w23, w9
    ldr w9, [sp, #VOL_SIZE]
    subs w9, w9, #1
    str w9, [sp, #VOL_SIZE]
    b.ne 2b
    ldr w9, [x21, #VOL_DX]
    add w28, w28, w9
    subs w26, w26, #1
    b.ne 1b
    b Lvv_ret

Lvv_shiftb:
    ; one layer (sy = 1): the noise volume has z as its x and x as its y
    VV_TEMP x25
    movi v0.4s, #0
    mov x9, x25
    mov x10, x23
1:  str q0, [x9], #16
    subs x10, x10, #4
    b.gt 1b
    ldr w9, [x21, #VOL_SX]
    ldr w10, [x21, #VOL_SZ]
    ldr w11, [x21, #VOL_MX]
    ldr w12, [x21, #VOL_MZ]
    ldr w13, [x21, #VOL_DX]
    ldr w14, [x21, #VOL_DZ]
    mov w15, #1
    add x2, sp, #VOL_SIZE
    stp w10, w9, [x2]
    stp w15, w12, [x2, #VOL_SZ]
    stp w11, wzr, [x2, #VOL_MY]
    stp w14, w13, [x2, #VOL_DX]
    str w15, [x2, #VOL_DZ]
    ldr x0, [x20, #ND_P]
    mov x1, x25
    fmov d0, #0.25
    fmov d1, #0.25
    fmov s2, #4.0
    bl _ns_vol
    ldr w9, [x21, #VOL_SX]
    ldr w10, [x21, #VOL_SZ]
    mov w11, #0
2:  mov w12, #0
3:  madd w13, w12, w9, w11          ; z * sx + x
    ldr s0, [x25, w13, uxtw #2]
    str s0, [x22], #4
    add w12, w12, #1
    cmp w12, w10
    b.ne 3b
    add w11, w11, #1
    cmp w11, w9
    b.ne 2b
    b Lvv_ret

; functions without a bulk version: one value per point
Lvv_islands:
Lvv_dist:
Lvv_top:
    ldr x9, [x19, #SC_NODES]
    sub x9, x20, x9
    lsr x28, x9, #6
    ldr w25, [x21, #VOL_MX]
    ldr w9, [x21, #VOL_SX]
    str w9, [sp, #VOL_SIZE]
1:  ldr w26, [x21, #VOL_MZ]
    ldr w9, [x21, #VOL_SZ]
    str w9, [sp, #VOL_SIZE+4]
2:  ldr w27, [x21, #VOL_MY]
    ldr w23, [x21, #VOL_SY]
3:  mov x0, x19
    mov w1, w28
    mov w2, w25
    mov w3, w27
    mov w4, w26
    bl _den_value
    str s0, [x22], #4
    ldr w9, [x21, #VOL_DY]
    add w27, w27, w9
    subs w23, w23, #1
    b.ne 3b
    ldr w9, [x21, #VOL_DZ]
    add w26, w26, w9
    ldr w9, [sp, #VOL_SIZE+4]
    subs w9, w9, #1
    str w9, [sp, #VOL_SIZE+4]
    b.ne 2b
    ldr w9, [x21, #VOL_DX]
    add w25, w25, w9
    ldr w9, [sp, #VOL_SIZE]
    subs w9, w9, #1
    str w9, [sp, #VOL_SIZE]
    b.ne 1b
    b Lvv_ret

.macro VV_BINARY id, body    ; v0 = v0 op v1
    VV_CHILD ND_A, x22
    VV_TEMP x25
    VV_CHILD ND_B, x25
    mov x9, x22
    mov x10, x23
Lvvb_\id:
    ldr q0, [x9]
    ldr q1, [x25], #16
    \body
    str q0, [x9], #16
    subs x10, x10, #4
    b.gt Lvvb_\id
    b Lvv_ret
.endm
Lvv_add:
    VV_BINARY add, "fadd v0.4s, v0.4s, v1.4s"
Lvv_sub:
    VV_BINARY sub, "fsub v0.4s, v0.4s, v1.4s"
Lvv_mul:
    VV_BINARY mul, "fmul v0.4s, v0.4s, v1.4s"
Lvv_div:
    VV_BINARY div, "fdiv v0.4s, v0.4s, v1.4s"
Lvv_min:                            ; right < left ? right : left, unlike the single value
    VV_BINARY min, "fcmgt v2.4s, v0.4s, v1.4s %% bit v0.16b, v1.16b, v2.16b"
Lvv_max:
    VV_BINARY max, "fcmgt v2.4s, v1.4s, v0.4s %% bit v0.16b, v1.16b, v2.16b"

.macro VV_UNARY                     ; input into out, v16 and v17 = F0, F1
    VV_CHILD ND_A, x22
    ldp s16, s17, [x20, #ND_F0]
    dup v16.4s, v16.s[0]
    dup v17.4s, v17.s[0]
.endm
Lvv_addc:
    VV_UNARY
    VV_LOOP addc, "fadd v0.4s, v0.4s, v16.4s"
Lvv_rsubc:
    VV_UNARY
    VV_LOOP rsubc, "fsub v0.4s, v16.4s, v0.4s"
Lvv_mulc:
    VV_UNARY
    VV_LOOP mulc, "fmul v0.4s, v0.4s, v16.4s"
Lvv_rdivc:
    VV_UNARY
    VV_LOOP rdivc, "fdiv v0.4s, v16.4s, v0.4s"
Lvv_minc:
    VV_UNARY
    VV_LOOP minc, "fcmgt v2.4s, v0.4s, v16.4s %% bit v0.16b, v16.16b, v2.16b"
Lvv_maxc:
    VV_UNARY
    VV_LOOP maxc, "fcmgt v2.4s, v16.4s, v0.4s %% bit v0.16b, v16.16b, v2.16b"
Lvv_abs:
    VV_UNARY
    VV_LOOP abs, "fabs v0.4s, v0.4s"
Lvv_neg:
    VV_UNARY
    VV_LOOP neg, "fneg v0.4s, v0.4s"
Lvv_square:
    VV_UNARY
    VV_LOOP square, "fmul v0.4s, v0.4s, v0.4s"
Lvv_cube:
    VV_UNARY
    VV_LOOP cube, "fmul v1.4s, v0.4s, v0.4s %% fmul v0.4s, v1.4s, v0.4s"
Lvv_squeeze:
    VV_UNARY
    fmov v16.4s, #-1.0
    fmov v17.4s, #1.0
    fmov v18.4s, #0.5
    fmov v19.4s, #24.0
    VV_LOOP squeeze, "fmax v0.4s, v0.4s, v16.4s %% fmin v0.4s, v0.4s, v17.4s %% fmul v1.4s, v0.4s, v0.4s %% fmul v1.4s, v1.4s, v0.4s %% fdiv v1.4s, v1.4s, v19.4s %% fmul v0.4s, v0.4s, v18.4s %% fsub v0.4s, v0.4s, v1.4s"
Lvv_leaky:
    VV_UNARY
    VV_LOOP leaky, "fcmgt v2.4s, v0.4s, #0.0 %% fmul v1.4s, v0.4s, v16.4s %% bif v0.16b, v1.16b, v2.16b"
Lvv_clamp:
    VV_UNARY
    VV_LOOP clamp, "fmax v0.4s, v0.4s, v16.4s %% fmin v0.4s, v0.4s, v17.4s"

Lvv_choice:
    ; only the branches some point needs are evaluated
    VV_CHILD ND_A, x22
    ldp s16, s17, [x20, #ND_F0]
    dup v16.4s, v16.s[0]
    dup v17.4s, v17.s[0]
    mov w26, #0                     ; bit 0: some inside, bit 1: some outside
    mov x9, #0
1:  ldr s0, [x22, x9, lsl #2]
    fcmp s0, s16
    fccmp s0, s17, #0, ge
    mov w10, #2
    csinc w10, w10, wzr, pl
    orr w26, w26, w10
    add x9, x9, #1
    cmp x9, x23
    b.ne 1b
    cmp w26, #1
    b.eq 5f
    cmp w26, #2
    b.eq 6f
    VV_TEMP x25
    VV_CHILD ND_B, x25
    VV_TEMP x26
    VV_CHILD ND_C, x26
    ldp s16, s17, [x20, #ND_F0]
    dup v16.4s, v16.s[0]
    dup v17.4s, v17.s[0]
    VV_LOOP choice, "fcmge v2.4s, v0.4s, v16.4s %% fcmgt v3.4s, v17.4s, v0.4s %% and v2.16b, v2.16b, v3.16b %% ldr q0, [x25], #16 %% ldr q1, [x26], #16 %% bif v0.16b, v1.16b, v2.16b"
5:  VV_CHILD ND_B, x22
    b Lvv_ret
6:  VV_CHILD ND_C, x22
    b Lvv_ret

Lvv_lerp:
    ; first where alpha is 0, second where it is 1
    VV_CHILD ND_A, x22
    mov w26, #0                     ; bit 0: first needed, bit 1: second needed
    fmov s1, #1.0
    mov x9, #0
1:  ldr s0, [x22, x9, lsl #2]
    fcmp s0, s1
    mov w10, #1
    csel w10, w10, wzr, ne
    fcmp s0, #0.0
    mov w11, #2
    csel w11, w11, wzr, ne
    orr w26, w26, w10
    orr w26, w26, w11
    add x9, x9, #1
    cmp x9, x23
    b.ne 1b
    cmp w26, #1
    b.eq 5b
    cmp w26, #2
    b.eq 6b
    VV_TEMP x25
    VV_CHILD ND_B, x25
    VV_TEMP x26
    VV_CHILD ND_C, x26
    fmov v16.4s, #1.0
    VV_LOOP lerp, "ldr q1, [x25], #16 %% ldr q2, [x26], #16 %% fcmeq v3.4s, v0.4s, #0.0 %% fcmeq v4.4s, v0.4s, v16.4s %% fsub v5.4s, v2.4s, v1.4s %% fmul v0.4s, v0.4s, v5.4s %% fadd v0.4s, v1.4s, v0.4s %% bit v0.16b, v1.16b, v3.16b %% bit v0.16b, v2.16b, v4.16b"

Lvv_select:
    VV_CHILD ND_A, x22
    VV_TEMP x25                     ; result
    VV_TEMP x26                     ; one branch
    ldr x27, [x20, #ND_P]
    ldr w28, [x27, #IS_N]
    ; the last branch everywhere, then the others from the last threshold to the first
    add x9, x27, #IS_THR
    add x9, x9, x28, lsl #2
    ldr w1, [x9, x28, lsl #2]
    mov x0, x19
    mov x2, x21
    mov x3, x25
    bl _den_volume
1:  cbz w28, 3f
    sub w28, w28, #1
    add x9, x27, #IS_THR
    ldr w10, [x27, #IS_N]
    add x10, x9, x10, lsl #2
    ldr w1, [x10, x28, lsl #2]
    mov x0, x19
    mov x2, x21
    mov x3, x26
    bl _den_volume
    add x9, x27, #IS_THR
    ldr s16, [x9, x28, lsl #2]
    dup v16.4s, v16.s[0]
    mov x9, #0
2:  lsl x10, x9, #2
    ldr q0, [x22, x10]
    ldr q1, [x25, x10]
    ldr q2, [x26, x10]
    fcmgt v3.4s, v16.4s, v0.4s
    bit v1.16b, v2.16b, v3.16b
    str q1, [x25, x10]
    add x9, x9, #4
    cmp x9, x23
    b.lo 2b
    b 1b
3:  VV_LOOP select, "ldr q0, [x25], #16"

Lvv_spline:
    ; every coordinate over the volume, then point by point
    ldr x26, [x20, #ND_P]
    ldr w27, [x26, #SH_N]
    sub sp, sp, #SH_MAX*8+SH_MAX*4+4
    mov x28, #0
1:  VV_TEMP x25
    str x25, [sp, x28, lsl #3]
    add x9, x26, #SH_NODES
    ldr w1, [x9, x28, lsl #2]
    mov x0, x19
    mov x2, x21
    mov x3, x25
    bl _den_volume
    add x28, x28, #1
    cmp x28, x27
    b.ne 1b
    mov x25, #0
2:  add x9, sp, #SH_MAX*8
    mov x10, #0
3:  ldr x11, [sp, x10, lsl #3]
    ldr s0, [x11, x25, lsl #2]
    str s0, [x9, x10, lsl #2]
    add x10, x10, #1
    cmp x10, x27
    b.ne 3b
    ldr x0, [x26, #SH_ROOT]
    mov x1, x9
    bl sp_eval
    str s0, [x22, x25, lsl #2]
    add x25, x25, #1
    cmp x25, x23
    b.ne 2b
    b Lvv_ret

Lvv_cache:
    ldr w9, [x20, #ND_SLOT]
    mov w10, #CS_SIZE
    umaddl x25, w9, w10, x19
    add x25, x25, #SC_CACHES
    ldr w9, [x25, #CS_HASVOL]
    cbz w9, 2f
    ldp q0, q1, [x25, #CS_VOL]
    ldr w9, [x25, #CS_VOL+32]
    ldp q2, q3, [x21]
    ldr w10, [x21, #32]
    cmeq v0.4s, v0.4s, v2.4s
    cmeq v1.4s, v1.4s, v3.4s
    and v0.16b, v0.16b, v1.16b
    uminv s0, v0.4s
    fmov w11, s0
    cmp w9, w10
    ccmn w11, #1, #0, eq
    b.ne 2f
    VV_LOOP cacheget, "ldr x11, [x25, #CS_BUF] %% sub x12, x9, x22 %% ldr q0, [x11, x12]"
2:  VV_CHILD ND_A, x22
    str wzr, [x25, #CS_HASVOL]
    ldr w9, [x25, #CS_CAP]
    cmp w9, w23
    b.hs 3f
    ldr x0, [x25, #CS_BUF]
    bl _free
    add w9, w23, #3
    and w9, w9, #~3
    str w9, [x25, #CS_CAP]
    ubfiz x0, x9, #2, #32
    bl _wa_malloc
    cbz x0, Lvv_oom
    str x0, [x25, #CS_BUF]
3:  ldp q0, q1, [x21]
    ldr w10, [x21, #32]
    stp q0, q1, [x25, #CS_VOL]
    str w10, [x25, #CS_VOL+32]
    mov w9, #1
    str w9, [x25, #CS_HASVOL]
    ldr x11, [x25, #CS_BUF]
    mov x9, x22
4:  ldr q0, [x9], #16
    str q0, [x11], #16
    subs x23, x23, #4
    b.gt 4b
    b Lvv_ret
Lvv_oom:
    CSTR x0, "density: out of memory"
    b _rt_panic

Lvv_slice:
    ldp q0, q1, [x21]
    ldr w9, [x21, #VOL_DZ]
    stp q0, q1, [sp]
    str w9, [sp, #VOL_DZ]
    ldp w9, w10, [x20, #ND_I0]
    mov x21, sp
    add x9, x21, x9, lsl #2
    str w10, [x9, #VOL_MX]
    VV_CHILD ND_A, x22
    b Lvv_ret

; Linear upscaling (density/interpolation.rs). Which formula blends along z depends on whether the y axis is
; "aligned" (every sample on a cell border), which is why flat volumes differ in the last bit.
.set UP_AL, VOL_SIZE            ; bit per aligned axis
Lvv_upscale:
    ldrb w9, [x20, #ND_OP]
    mov x0, x21
    bl Lup_aligned
    str w0, [sp, #UP_AL]
    cmp w0, #7
    b.ne 1f
    VV_CHILD ND_A, x22
    b Lvv_ret
1:  ldp w9, w10, [x21, #VOL_DX]
    ldr w11, [x21, #VOL_DZ]
    cmp w9, #1
    ccmp w10, #1, #0, eq
    ccmp w11, #1, #0, eq
    b.ne 2f
    mov x0, x19
    mov x1, x20
    mov x2, x21
    mov x3, x22
    ldr w4, [sp, #UP_AL]
    bl up_block
    b Lvv_ret
2:  ; the block volume through the last sample, then pick
    mov w12, #1
    mov w17, #0                     ; "fallback": some unaligned axis whose samples do not divide its cells
    mov w15, #1
.irp a, 0, 1, 2
    ldr w9, [x21, #VOL_SX+4*\a]
    ldr w10, [x21, #VOL_DX+4*\a]
    ldr w11, [x21, #VOL_MX+4*\a]
    ldr w13, [x20, #ND_I0+4*\a]
    sub w14, w9, #1
    madd w14, w14, w10, w15
    str w14, [sp, #VOL_SX+4*\a]
    str w11, [sp, #VOL_MX+4*\a]
    str w15, [sp, #VOL_DX+4*\a]
    ldr w14, [sp, #UP_AL]
    tbnz w14, #\a, 4f
    cmp w9, #1
    b.eq 4f                         ; the step counts as the cell itself
    sdiv w14, w13, w10
    msub w14, w14, w10, w13
    cbnz w14, 3f
    cmp w10, #1
    b.eq 4f
    FLOORMOD w14, w11, w13
    sdiv w15, w14, w10
    msub w14, w15, w10, w14
    mov w15, #1
    cbz w14, 4f
3:  mov w17, #1
4:  mov w15, #1
.endr
    cbz w17, 5f
    mov x0, sp
    bl Lup_aligned
    str w0, [sp, #UP_AL]
5:  ldp w9, w10, [sp, #VOL_SX]
    ldr w11, [sp, #VOL_SZ]
    mul w9, w9, w10
    umull x9, w9, w11
    mov x0, x19
    lsl x1, x9, #2
    bl _dn_alloc
    mov x25, x0
    mov x0, x19
    mov x1, x20
    mov x2, sp
    mov x3, x25
    ldr w4, [sp, #UP_AL]
    bl up_block
    ldp w0, w1, [x21, #VOL_SX]
    ldr w2, [x21, #VOL_SZ]
    ldp w3, w4, [x21, #VOL_DX]
    ldr w5, [x21, #VOL_DZ]
    ldr w6, [sp, #VOL_SY]
    ldr w7, [sp, #VOL_SZ]
    mov w9, #0
6:  mov w10, #0
7:  mul w11, w9, w3
    mul w12, w10, w5
    madd w11, w11, w7, w12
    mul w11, w11, w6
    add x11, x25, x11, lsl #2
    mov w12, w1
8:  ldr s0, [x11]
    str s0, [x22], #4
    add x11, x11, x4, lsl #2
    subs w12, w12, #1
    b.ne 8b
    add w10, w10, #1
    cmp w10, w2
    b.ne 7b
    add w9, w9, #1
    cmp w9, w0
    b.ne 6b
    b Lvv_ret

; x0 = VOL, x20 = ND of an upscale -> w0 = bit per axis on which every sample is on a cell border
Lup_aligned:
    mov w16, #0
.irp a, 0, 1, 2
    ldr w9, [x0, #VOL_SX+4*\a]
    ldr w10, [x0, #VOL_DX+4*\a]
    ldr w11, [x0, #VOL_MX+4*\a]
    ldr w13, [x20, #ND_I0+4*\a]
    cmp w9, #1
    csel w10, w13, w10, eq
    sdiv w14, w10, w13
    msub w14, w14, w13, w10
    sdiv w15, w11, w13
    msub w15, w15, w13, w11
    orr w14, w14, w15
    cmp w14, #0
    cset w14, eq
    orr w16, w16, w14, lsl #\a
.endr
    mov w0, w16
    ret
    .p2align 2
Lvv_tab:
.irp n, const, noise, shnoise, shiftb, islands, dist, grad, add, sub, mul, div, min, max, addc, rsubc, mulc, rdivc, minc, maxc, abs, neg, square, cube, squeeze, leaky, clamp, choice, lerp, select, spline, cache, upscale, top, slice, beard
    .long Lvv_\n - Lvv_tab
.endr

; dst[0..n) = (1 - \a) * p[i] + \a * q[i] for n = w10 floats, a multiple of 4 or with room behind.
; \a is lane 0 of a vector register. Clobbers x12-x15, v0, v1, v3.
.macro LERP_COL dst, p, q, a
    fmov s3, #1.0
    fsub s3, s3, s\a
    mov  x12, \dst
    mov  x13, \p
    mov  x14, \q
    mov  w15, w10
2:  ldr  q0, [x13], #16
    ldr  q1, [x14], #16
    fmul v0.4s, v0.4s, v3.s[0]
    fmul v1.4s, v1.4s, v\a\().s[0]
    fadd v0.4s, v0.4s, v1.4s
    str  q0, [x12], #16
    subs w15, w15, #4
    b.gt 2b
.endm

; up_block(SC*, const ND*, const VOL*, float *out, w4 aligned axes): a volume with steps 1
; (InterpolatedSampler::sample_block_volume). The lattice values are the input over a coarse volume; per output
; column the levels are blended along x and z, then filled along y as low + increment * y.
.set UB_VOL, 0                  ; coarse volume
.set UB_CNT, 48                 ; cells per axis
.set UB_MARK, 64
.set UB_CX, 72                  ; loop state
.set UB_X, 76
.set UB_EX, 80
.set UB_OFFX, 84
.set UB_BASE1, 88
.section __TEXT,__const
.p2align 4
Lup_ramp: .float 0, 1, 2, 3
.text
up_block:
    ENTER 96
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov w23, w4
    ldr x9, [x19, #SC_TOP]
    str x9, [sp, #UB_MARK]
    mov w17, #1
.irp a, 0, 1, 2
    ldr w9, [x21, #VOL_SX+4*\a]
    ldr w10, [x21, #VOL_MX+4*\a]
    ldr w11, [x20, #ND_I0+4*\a]
    add w9, w9, w10
    sub w9, w9, #1                  ; last block
    FLOORMOD w12, w10, w11
    sub w12, w10, w12               ; first cell's corner
    FLOORMOD w13, w9, w11
    sub w14, w9, w13                ; last cell's corner
    str w12, [sp, #UB_VOL+VOL_MX+4*\a]
    str w11, [sp, #UB_VOL+VOL_DX+4*\a]
    sub w14, w14, w12
    sdiv w14, w14, w11
    add w14, w14, #1
    str w14, [sp, #UB_CNT+4*\a]
    cmp w13, #0
    cinc w14, w14, ne
    str w14, [sp, #UB_VOL+VOL_SX+4*\a]
.endr
    ldp w9, w10, [sp, #UB_VOL]
    ldr w11, [sp, #UB_VOL+VOL_SZ]
    mul w9, w9, w10
    umull x9, w9, w11
    lsl x1, x9, #2
    add x1, x1, #16                 ; the blends read whole vectors
    mov x0, x19
    bl _dn_alloc
    mov x25, x0
    ldr w1, [x20, #ND_A]
    mov x0, x19
    mov x2, sp
    mov x3, x25
    bl _den_volume
    ldr w9, [sp, #UB_VOL+VOL_SY]
    ubfiz x24, x9, #2, #32
    add x24, x24, #16
.irp r, 26, 27, 28
    mov x0, x19
    mov x1, x24
    bl _dn_alloc
    mov x\r, x0
.endr
    ; constants: v16 = 1/cell y, v17 = 1/cell z, s18 = cell x, s19 = cell z, v20 = ramp
    ldp w9, w10, [x20, #ND_I0]
    ldr w11, [x20, #ND_I2]
    fmov s0, #1.0
    scvtf s18, w9
    scvtf s16, w10
    fdiv s16, s0, s16
    scvtf s19, w11
    fdiv s17, s0, s19
    ADR x9, Lup_ramp
    ldr q20, [x9]
    ldr w10, [sp, #UB_VOL+VOL_SY]   ; levels
    str wzr, [sp, #UB_CX]
Lub_cx:
    ldr w0, [sp, #UB_CX]
    ldr w1, [x20, #ND_I0]
    ldr w2, [sp, #UB_VOL+VOL_MX]
    ldr w3, [x21, #VOL_MX]
    ldr w4, [x21, #VOL_SX]
    madd w5, w0, w1, w2
    sub w5, w5, w3                  ; this cell's first x in the output, may be negative
    str w5, [sp, #UB_OFFX]
    neg w6, w5
    bic w6, w6, w6, asr #31
    str w6, [sp, #UB_X]
    sub w4, w4, w5
    cmp w4, w1
    csel w4, w4, w1, lt
    str w4, [sp, #UB_EX]            ; end, exclusive
    ldp w2, w3, [sp, #UB_VOL]
    ldr w3, [sp, #UB_VOL+VOL_SZ]
    mul w3, w3, w10                 ; floats per x layer
    add w6, w0, #1
    sub w2, w2, #1
    cmp w6, w2
    csel w6, w6, w2, lt
    umull x8, w0, w3
    add x8, x25, x8, lsl #2         ; near x layer
    umull x9, w6, w3
    add x9, x25, x9, lsl #2         ; far x layer
    str x9, [sp, #UB_BASE1]
Lub_x:
    ldr w1, [sp, #UB_X]
    ldr w2, [sp, #UB_EX]
    cmp w1, w2
    b.ge Lub_xnext
    scvtf s2, w1
    fdiv s2, s2, s18                ; alpha x
    ldr x9, [sp, #UB_BASE1]
    tbz w23, #0, 1f
    cbnz w1, 1f
    mov x9, x8                      ; on the border of an aligned axis: the near layer itself
    movi v2.4s, #0
1:  ; x blend of coarse z = 0
    LERP_COL x26, x8, x9, 2
    mov w3, #0                      ; cz
Lub_cz:
    ldr w11, [sp, #UB_VOL+VOL_SZ]
    add w4, w3, #1
    cmp w4, w11
    mov x5, x26
    b.hs 1f                         ; clamped: the far layer is the near one
    umull x6, w4, w10
    add x7, x8, x6, lsl #2
    add x6, x9, x6, lsl #2
    LERP_COL x27, x7, x6, 2
    mov x5, x27
1:  ldr w6, [x20, #ND_I2]
    ldr w7, [sp, #UB_VOL+VOL_MZ]
    ldr w12, [x21, #VOL_MZ]
    ldr w13, [x21, #VOL_SZ]
    madd w7, w3, w6, w7
    sub w7, w7, w12                 ; this cell's first z in the output
    neg w4, w7
    bic w4, w4, w4, asr #31         ; z
    sub w13, w13, w7
    cmp w13, w6
    csel w6, w13, w6, lt            ; end
Lub_z:
    cmp w4, w6
    b.ge Lub_znext
    mov x16, x26                    ; aligned and on the border: the near values
    cbnz w4, 1f
    tbnz w23, #2, 4f
1:  mov x16, x28
    tbz w23, #1, 3f
    cbnz w4, 2f
    ldr w12, [sp, #UB_VOL+VOL_SZ]
    cmp w12, #1
    b.eq 3f
2:  ; near + ((far - near) * inverse) * z
    scvtf s3, w4
    mov x12, x28
    mov x13, x26
    mov x14, x5
    mov w15, w10
5:  ldr q0, [x13], #16
    ldr q1, [x14], #16
    fsub v1.4s, v1.4s, v0.4s
    fmul v1.4s, v1.4s, v17.s[0]
    fmul v1.4s, v1.4s, v3.s[0]
    fadd v0.4s, v0.4s, v1.4s
    str q0, [x12], #16
    subs w15, w15, #4
    b.gt 5b
    b 4f
3:  scvtf s4, w4
    fdiv s4, s4, s19
    LERP_COL x28, x26, x5, 4
4:  ; x16 = levels of this column. Fill along y.
    ldr w12, [sp, #UB_OFFX]
    add w12, w12, w1
    ldr w13, [x21, #VOL_SZ]
    add w14, w7, w4
    madd w12, w12, w13, w14
    ldr w13, [x21, #VOL_SY]         ; values left
    umull x12, w12, w13
    add x12, x22, x12, lsl #2       ; output
    ldr w14, [sp, #UB_VOL+VOL_MY]
    ldr w15, [x21, #VOL_MY]
    sub w14, w15, w14               ; first y inside the cell
    add x17, x16, w10, uxtw #2      ; end of the levels
Lub_cy:
    ldr s0, [x16], #4               ; low
    cmp x16, x17
    fmov s1, s0
    b.hs 6f
    ldr s1, [x16]
6:  fsub s1, s1, s0
    fmul s1, s1, s16                ; increment
    ldr w15, [x20, #ND_I1]
    sub w15, w15, w14
    cmp w15, w13
    csel w15, w15, w13, lo          ; values in this cell
    sub w13, w13, w15
    dup v3.4s, w14
    scvtf v3.4s, v3.4s
    fadd v3.4s, v3.4s, v20.4s       ; y
    dup v5.4s, v0.s[0]
    fmov v6.4s, #4.0
    mov x0, x12
7:  subs w15, w15, #4
    fmul v7.4s, v3.4s, v1.s[0]
    fadd v7.4s, v5.4s, v7.4s
    b.lt 8f
    str q7, [x12], #16
    fadd v3.4s, v3.4s, v6.4s
    b.ne 7b
    b 9f
8:  adds w15, w15, #4
    b.eq 9f
    str s7, [x12], #4
    ext v7.16b, v7.16b, v7.16b, #4
    sub w15, w15, #4
    subs w15, w15, #1
    b 8b
9:  cbnz w14, 10f                   ; aligned: the first value is the level itself
    tbz w23, #1, 10f
    str s0, [x0]
10: mov w14, #0
    cbnz w13, Lub_cy
    add w4, w4, #1
    b Lub_z
Lub_znext:
    ; the far column becomes the near one
    mov x12, x26
    mov x26, x27
    mov x27, x12
    add w3, w3, #1
    ldr w12, [sp, #UB_CNT+8]
    cmp w3, w12
    b.lo Lub_cz
    ldr w1, [sp, #UB_X]
    add w1, w1, #1
    str w1, [sp, #UB_X]
    b Lub_x
Lub_xnext:
    ldr w0, [sp, #UB_CX]
    add w0, w0, #1
    str w0, [sp, #UB_CX]
    ldr w1, [sp, #UB_CNT]
    cmp w0, w1
    b.lo Lub_cx
    ldr x9, [sp, #UB_MARK]
    str x9, [x19, #SC_TOP]
    LEAVE

; _dg_router(DG*, const JN *noise settings, u32 nodes[RF_COUNT]): compiles the noise router and the aquifer
; functions into one graph, in vanilla's order. Aquifer entries are node 0 when the settings have none.
.section __DATA,__const
.p2align 3
Lrf_names:
.irp n, temperature, vegetation, continents, erosion, depth, ridges, chunk_surface_level, final_density, barrier, fluid_level_floodedness, fluid_level_spread, lava, exclusion, surface_level
    .quad Lrf_\n
.endr
.section __TEXT,__cstring,cstring_literals
.irp n, temperature, vegetation, continents, erosion, depth, ridges, chunk_surface_level, final_density, barrier, fluid_level_floodedness, fluid_level_spread, lava, exclusion, surface_level
Lrf_\n: .asciz "\n"
.endr
.text
FN _dg_router
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x0, x1
    CSTR x1, "aquifers"
    bl _jd_get
    mov x22, x0
    mov x0, x20
    CSTR x1, "noise_router"
    bl _jd_need
    mov x20, x0
    mov w23, #0
1:  cmp w23, #RF_AQUIFER
    csel x20, x22, x20, eq
    mov w0, #0
    cbz x20, 2f
    ADR x9, Lrf_names
    ldr x1, [x9, x23, lsl #3]
    mov x0, x20
    bl _jd_need
    mov x1, x0
    mov x0, x19
    bl _dg_compile
2:  str w0, [x21, x23, lsl #2]
    add w23, w23, #1
    cmp w23, #RF_COUNT
    b.ne 1b
    LEAVE

; _dg_corners(const DG*, w1 final_density) -> w0 the function whose values at the corners of the 4 x 8 x 4 cells the terrain is
; interpolated from: without the noodle caves, the squeeze and the terrain adaptation around it. Its sign is the terrain's,
; and it runs straight between two corners, which final_density does not. The node itself when the settings have another
; shape. For distant terrain (lodgen.s)
FN _dg_corners
    ldr x9, [x0, #DG_NODES]
    mov w10, w1
.irp op, OP_ADD, OP_MIN, OP_SQUEEZE, OP_UPSCALE
    add x11, x9, x10, lsl #6
    ldrb w12, [x11, #ND_OP]
    cmp w12, #\op
    b.ne 1f
    ldr w10, [x11, #ND_A]
.endr
    mov w0, w10
    ret
1:  mov w0, w1
    ret
