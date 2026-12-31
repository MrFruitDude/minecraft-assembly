; Block and item models: reads block states, models, item definitions and textures from the player's jar,
; bakes them once at start and answers lookups without locks or allocation. See docs/PARITY-model.md.
; Nothing read here is written to disk.
;
; Ported from reference/horizon/crates: horizon-assets/src (json, blockstate, blockstate/bind,
; blockstate/choice, model, resolve, bake, bake/transform, animation, palette, item_model, item_bake,
; math) and horizon-client-render/src (models/catalog, sprites, mesher's tint table). All geometry is f32
; without fused operations, in the source's order.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "mip.inc"

; ---------------------------------------------------------------- public layouts (docs/PARITY-model.md)
.ifndef BQ_SIZE
.set MQ_RUNS, 0
.set MQ_FLAGS, 4
.set MQ_OFF, 8
.set MQ_RUN0, 16
.set MQ_SIZE, 272
.set BQ_POS, 0
.set BQ_UV, 24
.set BQ_FACE, 32
.set BQ_CULL, 33
.set BQ_LAYER, 34
.set BQ_TINT, 35
.set BQ_TILE, 36
.set BQ_FLAGS, 38
.set BQ_EMIT, 39
.set BQ_SIZE, 48
.set BQF_SHADE, 1
.set BQF_AO, 2
.set BQF_EDGE, 4
.endif
.ifndef BQF_PARTIAL
.set BQF_PARTIAL, 8
.set BQF_FLAT, 16
.endif
.ifndef QD_SIZE
.set QD_POS, 0
.set QD_UV, 48
.set QD_TILE, 80
.set QD_CULL, 82
.set QD_FACE, 83
.set QD_TINT, 84
.set QD_SHADE, 85
.set QD_FLAGS, 86
.set QD_LAYER, 87
.set QD_EMIT, 88
.set QD_SIZE, 96
.set TI_NAME, 0
.set TI_FLAGS, 8
.set TI_MIP, 12
.set TI_BIAS, 16
.set TI_W, 20
.set TI_H, 22
.set TI_SIZE, 32
.set IL_QUADS, 0
.set IL_COUNT, 8
.set IL_KIND, 12
.set IL_MAT, 16
.set IL_TINTS, 80
.set IL_LIGHT, 112
.set IL_NFLAT, 113
.set IL_PARTICLE, 114
.set IL_FLAT, 116
.set IL_SPECIAL, 128
.set IL_SPARG, 136
.set IL_SPARG2, 144
.set IL_SIZE, 160
.set IQ_FLAGS, 0
.set IQ_CHARGE, 4
.set IQ_PULL, 8
.set IQ_USETICKS, 12
.set IQ_USECYCLE, 16
.set IQ_COMPASS, 20
.set IQ_TIME, 24
.set IQ_DIM, 28
.set IQ_TRIM, 32
.set IQ_BSTATE, 40
.set IQ_COLOR, 48
.set IQ_SELITEM, 52
.set IQ_DATE, 56
.set IQ_DAMAGE, 60
.set IQ_COUNT, 64
.set IQ_FULLNESS, 68                ; f32 of a bundle
.set IQ_SIZE, 96
.endif
.ifndef TINT_DRYFOLIAGE
.set TINT_DRYFOLIAGE, 6
.set TINT_STEM_ATT, 7
.set TINT_LILYPAD, 8
.set TINT_REDSTONE, 16
.set TINT_STEM, 32
.endif

; ---------------------------------------------------------------- private layouts
; JSON node. A container's children follow it: values in an array, key, value, key, value in an object.
.set JT, 0              ; u32 type
.set JL, 4              ; u32 string or number length, or number of members
.set JP, 8              ; text; strings are unescaped in place and NUL-terminated
.set JN, 16             ; the node after this whole subtree
.set JSZ, 24
.set J_NULL, 0
.set J_FALSE, 1
.set J_TRUE, 2
.set J_NUM, 3
.set J_STR, 4
.set J_ARR, 5
.set J_OBJ, 6

; ZE: one archive entry, or a file only resource packs have
.set ZE_NAME, 0
.set ZE_OFF, 8
.set ZE_CSIZE, 12
.set ZE_USIZE, 16
.set ZE_METHOD, 20
.set ZE_SIZE, 24
.set ZE_PACK, 0xffff     ; ZE_METHOD of the latter

; FC: one face of an element, EL: one element
.set FC_TEX, 0          ; cstr
.set FC_UV, 8           ; f32[4]
.set FC_TINT, 24        ; i32
.set FC_ROT, 28         ; u8 quarter turns
.set FC_CULL, 29        ; u8 face or 255
.set FC_HASUV, 30       ; u8
.set FC_EMIT, 31        ; i8, -1 = the element's
.set FC_SIZE, 32
.set EL_FROM, 0
.set EL_TO, 12
.set EL_ORG, 24
.set EL_ROT, 36         ; u8 has a rotation
.set EL_RID, 37         ; u8 that rotation is the identity
.set EL_SHADE, 38       ; u8 face or 255
.set EL_EMIT, 39
.set EL_MAT, 40         ; f32[9] rows
.set EL_FMASK, 76       ; u32 faces present
.set EL_FACES, 80
.set EL_SIZE, 272

; MD: one model file, and what resolving its parents gave
.set MD_NAME, 0
.set MD_STATE, 8        ; u32 1 read, 0 missing or broken (then its contents are builtin/missing's)
.set MD_AO, 12          ; i32 -1 unset
.set MD_GUIL, 16        ; i32 -1 unset, 0 side, 1 front
.set MD_NEL, 20         ; i32 -1 no `elements`
.set MD_EL, 24
.set MD_PARENT, 32      ; cstr or 0
.set MD_TEX, 40         ; JSON object or 0
.set MD_DISP, 48        ; u8[9] 0 inherit, 1 null, 2 set
.set MD_XF, 60          ; f32[9][9] rotation, translation, scale
.set MD_RST, 384        ; u32 0 not resolved yet, 1 ok, 2 cyclic: use builtin/missing
.set MD_NCH, 388        ; u32 chain length
.set MD_CH, 392         ; MD*[] leaf first
.set MD_GEO, 400        ; MD* with the elements, or 0
.set MD_RAO, 408        ; u32
.set MD_RGUI, 412       ; u32 1 front
.set MD_RGEN, 416       ; u32 1 = flat item (builtin/generated)
.set MD_ISGEN, 420      ; u32 this is builtin/generated itself
.set MD_IM, 424         ; baked item model or 0
.set MD_SIZE, 432
.set MAX_CHAIN, 32

; SP: one sprite
.set SP_INFO, 0         ; TI record, the public part
.set SP_PIX, 32         ; the whole image, RGBA8
.set SP_IW, 40          ; u32 image size
.set SP_IH, 44
.set SP_NF, 48          ; u32 frames in the image
.set SP_TILE, 52        ; u32 tile id
.set SP_ANIM, 56        ; AN* or 0
.set SP_ATLAS, 64       ; u32 0 block, 1 item
.set SP_NEXT, 72        ; the next one read
.set SP_HOLES, 80      ; u32 1 = a fully transparent texel
.set SP_SIZE, 88
.set TIF_OPAQUE, 1
.set TIF_TRANS, 2
.set TIF_ANIM, 4
; AN: one animation; then AN_N pairs {u32 frame, u32 ticks}
.set AN_SP, 0
.set AN_N, 8
.set AN_TOTAL, 12       ; u32 ticks
.set AN_LERP, 16        ; u32
.set AN_SEQ, 24

; AF: rotation part of an affine matrix: f32 rows[3][3]. Every translation in bake/transform.rs is zero.
.set AF_ID, 36          ; u32 flag JOML would carry: skip the multiplication
.set AF_NUM, 40         ; u32 equal to the identity by value
.set AF_SIZE, 48
; OR: one of the 64 block state rotations
.set OR_M, 0
.set OR_INV, 48         ; AF[6] by face
.set OR_DIR, 336        ; u8[6] where each direction ends up
.set OR_SIZE, 352

; CH: one variant or weighted list, baked for one tint/light class
.set CH_NEXT, 0
.set CH_CLASS, 8        ; u32
.set CH_TOTAL, 12       ; u32 sum of weights, 0 = no random draw
.set CH_N, 16           ; u32
.set CH_PART, 20        ; u32 particle tile of the first entry
.set CH_E, 24           ; {u32 end, u32 count, BQ *quads}[]
; SR: one block state
.set SR_PTR, 0          ; CH*, or CH*[] for multipart
.set SR_N, 8            ; u16 parts
.set SR_KIND, 10        ; u8 0 nothing, 1 variant, 2 multipart without weights, 3 multipart with
.set SR_OFFC, 11        ; u8 jitter class
.set SR_PART, 12        ; u16 particle tile
.set SR_SIZE, 16
; SL: one selector while a block is being bound
.set SL_CHOICE, 0       ; JSON: object or array
.set SL_CN, 8           ; compiled condition or 0
.set SL_CHS, 16         ; CH list
.set SL_SIZE, 24
; bake cache entry
.set BC_K1, 0
.set BC_K2, 8
.set BC_Q, 16
.set BC_N, 24
.set BC_SIZE, 32
.set BC_LOG, 16

.set MAXTILE, 2048      ; layers of a Metal 2D array
.set MAXQD, 4096        ; quads of one model
.set TMP_SIZE, 0x40000000
.set PERM_SIZE, 0x20000000

; sD = float with these bits. Clobbers w16.
.macro FK r, bits
    MOV32 w16, \bits
    fmov \r, w16
.endm
.set F_PI, 0x40490fdb
.set F_PI2, 0x3fc90fdb
.set F_TAU, 0x40c90fdb
.set F_180, 0x43340000
.macro PANIC text
    CSTR x0, "\text"
    b model_panic
.endm
.text
.p2align 2
; With resource packs, what does not fit ends _model_init with -1 and not the game
model_panic:
    ADR x9, mi_armed
    ldr w10, [x9]
    cbz w10, 1f
    str wzr, [x9]
    ADR x0, mi_jmp
    mov w1, #1
    b __longjmp
1:  bl _rt_panic

; ---------------------------------------------------------------- memory, names, hash maps
; aalloc(x0 arena, x1 bytes) -> x0 zeroed, 16-aligned. The arenas are lazily committed anonymous maps.
; Clobbers x1-x3.
aalloc:
    add x1, x1, #15
    and x1, x1, #~15
    ldp x2, x3, [x0]
    add x1, x2, x1
    cmp x1, x3
    b.hi 9f
    str x1, [x0]
    mov x0, x2
    ret
9:  PANIC "model: out of memory"
; talloc: freed after init. palloc: kept. Both (x0 bytes) -> x0, clobber x1-x3.
talloc:
    mov x1, x0
    ADR x0, a_tmp
    b aalloc
palloc:
    mov x1, x0
    ADR x0, a_perm
    b aalloc

; pstr(x0 cstr) -> x0 a copy that is kept
pstr:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _strlen
    add x0, x0, #1
    bl palloc
    ldr x1, [sp, #16]
    bl _strcpy
    ldp x29, x30, [sp], #32
    ret

; arena_new(x0 arena, x1 bytes)
arena_new:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, #0
    mov w2, #3                      ; PROT_READ | PROT_WRITE
    mov w3, #0x1042                 ; MAP_ANON | MAP_NORESERVE | MAP_PRIVATE
    mov w4, #-1
    mov x5, #0
    bl _mmap
    cmn x0, #1
    b.eq 9f
    add x1, x0, x20
    stp x0, x1, [x19]
    str x0, [x19, #16]
    LEAVE
9:  PANIC "model: mmap failed"

; streq(x0, x1) -> w0. Clobbers x1-x3.
streq:
1:  ldrb w2, [x0], #1
    ldrb w3, [x1], #1
    cmp w2, w3
    b.ne 2f
    cbnz w2, 1b
    mov w0, #1
    ret
2:  mov w0, #0
    ret

; norm(x0 cstr) -> x0 past a `minecraft:` prefix. Other name spaces keep theirs. Clobbers x1-x3.
norm:
    ADR x1, s_mc
    mov x2, x0
1:  ldrb w3, [x1], #1
    cbz w3, 2f
    ldrb w9, [x2], #1
    cmp w3, w9
    b.eq 1b
    ret
2:  mov x0, x2
    ret

; Hash map from cstr to pointer: {slots, u32 mask, u32 used}, slots of {key, value}, never resized.
; hm_new(x0 map, x1 entries wanted, x2 arena)
hm_new:
    ENTER
    mov x19, x0
    mov x20, x2
    lsl x1, x1, #1
    mov x2, #64
1:  cmp x2, x1
    b.hs 2f
    lsl x2, x2, #1
    b 1b
2:  sub w3, w2, #1
    stp w3, wzr, [x19, #8]
    lsl x1, x2, #4
    mov x0, x20
    bl aalloc
    str x0, [x19]
    LEAVE
; hm_find(x0 map, x1 key) -> x0 its slot, or the empty slot for it. Clobbers x2-x14.
hm_find:
    MOV64 x2, 0xcbf29ce484222325
    MOV64 x3, 0x100000001b3
    mov x4, x1
1:  ldrb w5, [x4], #1
    cbz w5, 2f
    eor x2, x2, x5
    mul x2, x2, x3
    b 1b
2:  eor x2, x2, x2, lsr #32
    ldr x6, [x0]
    ldr w7, [x0, #8]
    and x2, x2, x7
3:  add x9, x6, x2, lsl #4
    ldr x10, [x9]
    cbz x10, 5f
    mov x11, x1
4:  ldrb w12, [x10], #1
    ldrb w13, [x11], #1
    cmp w12, w13
    b.ne 6f
    cbnz w12, 4b
5:  mov x0, x9
    ret
6:  add x2, x2, #1
    and x2, x2, x7
    b 3b
; hm_get(x0 map, x1 key) -> x0 value or 0
hm_get:
    mov x15, x30
    bl hm_find
    ldr x0, [x0, #8]
    ret x15
; hm_put(x0 map, x1 key, x2 value): the last value for a key stays
hm_put:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    str x2, [sp, #32]
    bl hm_find
    ldr x3, [x0]
    ldp x4, x1, [sp, #16]
    ldr x2, [sp, #32]
    stp x1, x2, [x0]
    cbnz x3, 1f
    ldp w5, w6, [x4, #8]
    add w6, w6, #1
    str w6, [x4, #12]
    add w6, w6, w6, lsr #2          ; at most 80 % full
    cmp w6, w5
    b.hs 9f
1:  ldp x29, x30, [sp], #48
    ret
9:  PANIC "model: name table full"

; ---------------------------------------------------------------- JSON
; Leading white space off x19. The byte is in w8 (0 at the end: the text is NUL-terminated).
.macro JWS
1980: ldrb w8, [x19]
    cmp w8, #' '
    b.hi 1981f
    cbz w8, 1981f
    add x19, x19, #1
    b 1980b
1981:
.endm

; jparse(x0 text, NUL-terminated and writable, x1 length) -> x0 root node or 0 when malformed.
; Reads one value and leaves the rest unread, like CuboidModel::from_json. Strict about structure and
; literals; numbers are only scanned. At most 64 open containers (horizon-assets/src/json.rs).
jparse:
    ENTER 512
    mov x19, x0
    ADR x9, a_tmp
    ldp x21, x10, [x9]              ; nodes are written straight into the arena
    mov w11, #JSZ
    madd x11, x11, x1, x21          ; a node needs at least one byte of text
    add x11, x11, #JSZ * 2
    cmp x11, x10
    b.hi 9f
    mov x20, x21
    mov w22, #0                     ; open containers, their nodes at [sp]
    ldrb w8, [x19]                  ; byte order mark
    cmp w8, #0xef
    b.ne Lval
    add x19, x19, #3
Lval:
    JWS
    mov x23, x21                    ; this value's node
    add x21, x21, #JSZ
    str x19, [x23, #JP]
    cmp w8, #'"'
    b.eq Lstr
    cmp w8, #'{'
    b.eq Lopen
    cmp w8, #'['
    b.eq Lopen
    cmp w8, #'-'
    b.eq Lnum
    sub w9, w8, #'0'
    cmp w9, #10
    b.lo Lnum
    ; literals
    mov w10, #J_TRUE
    ADR x9, s_true
    cmp w8, #'t'
    b.eq 1f
    mov w10, #J_FALSE
    ADR x9, s_false
    cmp w8, #'f'
    b.eq 1f
    mov w10, #J_NULL
    ADR x9, s_null
    cmp w8, #'n'
    b.ne 9f
1:  ldrb w11, [x9], #1
    cbz w11, 2f
    ldrb w12, [x19], #1
    cmp w11, w12
    b.eq 1b
    b 9f
2:  str w10, [x23, #JT]
    b Lafter
Lnum:
    mov w10, #J_NUM
    mov x9, x19
1:  ldrb w8, [x9]
    sub w11, w8, #'0'
    cmp w11, #10
    b.lo 2f
    cmp w8, #'.'
    b.eq 2f
    cmp w8, #'-'
    b.eq 2f
    cmp w8, #'+'
    b.eq 2f
    orr w11, w8, #0x20
    cmp w11, #'e'
    b.ne 3f
2:  add x9, x9, #1
    b 1b
3:  sub x11, x9, x19
    stp w10, w11, [x23, #JT]
    mov x19, x9
    b Lafter
Lstr:
    bl jstring
    cbz x0, 9f
    b Lafter
Lopen:
    cmp w22, #64
    b.hs 9f
    str x23, [sp, x22, lsl #3]
    add w22, w22, #1
    mov w9, #J_ARR
    cmp w8, #'['
    cinc w9, w9, ne
    str w9, [x23, #JT]
    add x19, x19, #1
    JWS
    cmp w8, #']'
    ccmp w9, #J_ARR, #0, eq
    b.eq Lclose
    cmp w8, #'}'
    ccmp w9, #J_OBJ, #0, eq
    b.eq Lclose
    cmp w9, #J_ARR
    b.eq Lval
Lkey:
    JWS
    cmp w8, #'"'
    b.ne 9f
    mov x23, x21
    add x21, x21, #JSZ
    bl jstring
    cbz x0, 9f
    str x21, [x23, #JN]
    JWS
    cmp w8, #':'
    b.ne 9f
    add x19, x19, #1
    b Lval
Lafter:
    str x21, [x23, #JN]
    cbz w22, Ldone
    sub w9, w22, #1
    ldr x24, [sp, x9, lsl #3]
    ldp w10, w11, [x24, #JT]
    add w11, w11, #1
    str w11, [x24, #JL]
    JWS
    add x19, x19, #1
    cmp w8, #','
    b.ne 1f
    cmp w10, #J_OBJ
    b.eq Lkey
    b Lval
1:  mov w12, #']'
    mov w13, #'}'
    cmp w10, #J_OBJ
    csel w12, w13, w12, eq
    cmp w8, w12
    b.ne 9f
    sub x19, x19, #1
Lclose:
    add x19, x19, #1
    sub w22, w22, #1
    ldr x23, [sp, x22, lsl #3]
    b Lafter
Ldone:
    ADR x9, a_tmp
    add x21, x21, #15
    and x21, x21, #~15
    str x21, [x9]
    mov x0, x20
    LEAVE
9:  ADR x9, a_tmp                   ; what was written is not zero any more: keep it allocated
    add x21, x21, #15
    and x21, x21, #~15
    str x21, [x9]
    mov x0, #0
    LEAVE

; jstring: x19 at the opening quote, x23 node. Unescapes in place, ends the text with a NUL and fills
; the node. x19 past the closing quote; x0 = 0 when malformed. Clobbers x8-x14.
jstring:
    mov w9, #J_STR
    str w9, [x23, #JT]
    add x19, x19, #1
    str x19, [x23, #JP]
    mov x10, x19                    ; write position
1:  ldrb w8, [x19], #1
    cbz w8, 9f
    cmp w8, #'"'
    b.eq 8f
    cmp w8, #'\\'
    b.eq 3f
2:  strb w8, [x10], #1
    b 1b
3:  ldrb w8, [x19], #1
    cmp w8, #'n'
    mov w9, #10
    csel w8, w9, w8, eq
    b.eq 2b
    cmp w8, #'t'
    mov w9, #9
    csel w8, w9, w8, eq
    b.eq 2b
    cmp w8, #'r'
    mov w9, #13
    csel w8, w9, w8, eq
    b.eq 2b
    cmp w8, #'b'
    mov w9, #8
    csel w8, w9, w8, eq
    b.eq 2b
    cmp w8, #'f'
    mov w9, #12
    csel w8, w9, w8, eq
    b.eq 2b
    cmp w8, #'"'
    b.eq 2b
    cmp w8, #'/'
    b.eq 2b
    cmp w8, #'\\'
    b.eq 2b
    cmp w8, #'u'
    b.ne 9f
    mov w11, #0                     ; \uXXXX as UTF-8; surrogates are not joined (names are ASCII)
    mov w12, #4
4:  ldrb w8, [x19], #1
    sub w13, w8, #'0'
    cmp w13, #10
    b.lo 5f
    orr w8, w8, #0x20
    sub w13, w8, #'a'
    cmp w13, #6
    b.hs 9f
    add w13, w13, #10
5:  orr w11, w13, w11, lsl #4
    subs w12, w12, #1
    b.ne 4b
    cmp w11, #0x80
    b.hs 6f
    mov w8, w11
    b 2b
6:  cmp w11, #0x800
    b.hs 7f
    lsr w8, w11, #6
    orr w8, w8, #0xc0
    strb w8, [x10], #1
    and w8, w11, #0x3f
    orr w8, w8, #0x80
    b 2b
7:  lsr w8, w11, #12
    orr w8, w8, #0xe0
    strb w8, [x10], #1
    ubfx w8, w11, #6, #6
    orr w8, w8, #0x80
    strb w8, [x10], #1
    and w8, w11, #0x3f
    orr w8, w8, #0x80
    b 2b
8:  strb wzr, [x10]
    ldr x9, [x23, #JP]
    sub x10, x10, x9
    str w10, [x23, #JL]
    mov x0, #1
    ret
9:  mov x0, #0
    ret

; jget(x0 node or 0, x1 key) -> x0 value or 0. The last of equal keys counts. Clobbers x1-x8.
jget:
    cbz x0, 9f
    ldp w3, w4, [x0, #JT]
    add x2, x0, #JSZ
    mov x0, #0
    cmp w3, #J_OBJ
    b.ne 9f
1:  cbz w4, 9f
    ldr x5, [x2, #JP]
    add x2, x2, #JSZ
    mov x6, x1
2:  ldrb w7, [x5], #1
    ldrb w8, [x6], #1
    cmp w7, w8
    b.ne 3f
    cbnz w7, 2b
    mov x0, x2
3:  ldr x2, [x2, #JN]
    sub w4, w4, #1
    b 1b
9:  ret
; jgetn: the same, null counts as absent
jgetn:
    mov x15, x30
    bl jget
    cbz x0, 1f
    ldr w1, [x0, #JT]
    cmp w1, #J_NULL
    csel x0, xzr, x0, eq
1:  ret x15
; x0 = jget(node, "key") / jgetn
.macro JGET node, key
    mov x0, \node
    CSTR x1, "\key"
    bl jget
.endm
.macro JGETN node, key
    mov x0, \node
    CSTR x1, "\key"
    bl jgetn
.endm

; jstr(x0 node or 0) -> x0 cstr or 0 when it is not a string. Clobbers x1.
jstr:
    cbz x0, 9f
    ldr w1, [x0, #JT]
    cmp w1, #J_STR
    b.ne 8f
    ldr x0, [x0, #JP]
    ret
8:  mov x0, #0
9:  ret

; jfloat(x0 node or 0) -> w0 0 or -1, s0. Up to 2^24 / 10^10 one exact division is correctly rounded;
; anything else goes through strtof.
jfloat:
    cbz x0, 9f
    ldr w1, [x0, #JT]
    sub w1, w1, #J_NUM              ; a number, or a string holding one
    cmp w1, #1
    b.hi 9f
    ldr x0, [x0, #JP]
    mov x1, x0
    ldrb w2, [x1]
    cmp w2, #'-'
    cset w3, eq
    add x1, x1, x3
    mov x4, #0                      ; digits
    mov w5, #0                      ; how many
    mov w6, #-1                     ; how many after the point, -1 before it
    mov w8, #10
1:  ldrb w2, [x1], #1
    sub w7, w2, #'0'
    cmp w7, #10
    b.hs 2f
    madd x4, x4, x8, x7
    add w5, w5, #1
    cmp w6, #0
    cinc w6, w6, ge
    cmp w5, #17
    b.hi 5f
    b 1b
2:  cmp w2, #'.'
    b.ne 3f
    tbz w6, #31, 5f
    mov w6, #0
    b 1b
3:  orr w2, w2, #0x20
    cmp w2, #'e'
    b.eq 5f
    cbz w5, 5f
    cmp x4, #0xfff, lsl #12
    b.hi 5f
    cmp w6, #0
    csel w6, wzr, w6, lt
    cmp w6, #10
    b.hi 5f
    scvtf s0, x4
    ADR x2, pow10
    ldr s1, [x2, w6, uxtw #2]
    fdiv s0, s0, s1
    cbz w3, 4f
    fneg s0, s0
4:  mov w0, #0
    ret
5:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x1, #0
    bl _strtof
    ldp x29, x30, [sp], #16
    mov w0, #0
    ret
9:  mov w0, #-1
    ret

; jint(x0 node or 0, w1 default) -> w0. Decimals are cut off and the low 32 bits kept, as Java's
; Number.intValue does.
jint:
    cbz x0, 9f
    ldr w2, [x0, #JT]
    sub w2, w2, #J_NUM
    cmp w2, #1
    b.hi 9f
    ldr x0, [x0, #JP]
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x1, #0
    bl _strtod
    fcvtzs x0, d0
    ldp x29, x30, [sp], #16
    ret
9:  mov w0, w1
    ret

; jbool(x0 node or 0, w1 default) -> w0
jbool:
    cbz x0, 9f
    ldr w2, [x0, #JT]
    cmp w2, #J_NULL
    b.eq 9f
    cmp w2, #J_STR
    b.eq 1f
    cmp w2, #J_TRUE
    cset w0, eq
    ret
1:  ldr x2, [x0, #JP]               ; "true" in any case
    ADR x3, s_true
2:  ldrb w4, [x3], #1
    ldrb w5, [x2], #1
    cbz w4, 3f
    orr w5, w5, #0x20
    cmp w4, w5
    b.eq 2b
    mov w0, #0
    ret
3:  cmp w5, #0
    cset w0, eq
    ret
9:  mov w0, w1
    ret

; jvec(x0 node or 0, x1 f32 out[], w2 n) -> w0 0, or -1 when it is not an array of exactly n numbers
jvec:
    ENTER
    cbz x0, 9f
    ldp w3, w4, [x0, #JT]
    cmp w3, #J_ARR
    ccmp w4, w2, #0, eq
    b.ne 9f
    mov x19, x1
    mov w20, w2
    add x21, x0, #JSZ
1:  mov x0, x21
    bl jfloat
    tbnz w0, #31, 9f
    str s0, [x19], #4
    ldr x21, [x21, #JN]
    subs w20, w20, #1
    b.ne 1b
    mov w0, #0
    LEAVE
9:  mov w0, #-1
    LEAVE

; Without respack.s (tests of other modules) there are no resource packs
.section __TEXT,__fallback,regular,pure_instructions ; (its own, or the calls below would be bound here)
.p2align 2
model_weak:
    nop                             ; (the linker does not take the section's first one as weak)
.macro WEAKRP name, value
    .globl \name
    .weak_definition \name
\name:
    mov x0, #\value
    mov w1, #0
    ret
.endm
    WEAKRP _rp_active, 0
    WEAKRP _rp_over, 0
    WEAKRP _rp_image, 0
    WEAKRP _rp_list, 0
    WEAKRP _rp_layers, 1
    WEAKRP _rp_layer, 0
    WEAKRP _rp_hides, 0

.text
.p2align 2

; ---------------------------------------------------------------- archive
.set ZS_IN, 0
.set ZS_NIN, 8
.set ZS_OUT, 24
.set ZS_NOUT, 32
.set ZS_TOTAL, 40

; zopen(x0 base, x1 length) -> w0 0 or -1. Indexes every entry below assets/. All offsets are checked.
zopen:
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x9, z_base
    stp x0, x1, [x9]
    cmp x20, #22
    b.lo 9f
    add x21, x19, x20
    sub x21, x21, #22               ; the end record, behind at most 65535 bytes of comment
    sub x22, x21, #16, lsl #12
    cmp x22, x19
    csel x22, x19, x22, lo
    MOV32 w9, 0x06054b50
1:  ldr w8, [x21]
    cmp w8, w9
    b.eq 2f
    sub x21, x21, #1
    cmp x21, x22
    b.hs 1b
    b 9f
2:  ldrh w24, [x21, #10]            ; entries
    ldp w23, w22, [x21, #12]        ; directory size and offset
    add x8, x22, x23
    cmp x8, x20
    b.hi 9f
    add x22, x19, x22
    add x23, x22, x23
    ADR x9, z_over                  ; files of the resource packs
    str xzr, [x9]
    ADR x9, packs
    ldr w9, [x9]
    cbz w9, 21f
    CSTR x0, "assets/"
    ADR x1, over_count
    mov x2, #0
    bl _rp_list
21: ADR x26, z_over
    ldr x26, [x26]
    add x26, x26, x24
    ADR x0, h_zip
    mov x1, x26
    ADR x2, a_tmp
    bl hm_new
    mov w0, #ZE_SIZE
    umull x0, w0, w26
    bl talloc
    ADR x9, z_ents
    str x0, [x9]
    mov x25, x0
    cbz w24, 8f
3:  add x8, x22, #46
    cmp x8, x23
    b.hi 9f
    ldr w8, [x22]
    MOV32 w9, 0x02014b50
    cmp w8, w9
    b.ne 9f
    ldrh w26, [x22, #28]            ; name, extra, comment lengths
    ldrh w10, [x22, #30]
    ldrh w11, [x22, #32]
    add x27, x22, #46
    add x28, x27, x26
    add x28, x28, x10
    add x28, x28, x11               ; next header
    cmp x28, x23
    b.hi 9f
    cmp w26, #8
    b.lo 5f
    ldr x8, [x27]                   ; "assets/"
    and x8, x8, #0x00ffffffffffffff
    MOV64 x9, 0x002f737465737361
    cmp x8, x9
    b.ne 5f
    add x9, x27, x26
    ldurb w9, [x9, #-1]
    cmp w9, #'/'
    b.eq 5f
    add x0, x26, #1
    bl talloc
    str x0, [x25, #ZE_NAME]
    mov x1, x27
    mov x2, x26
    bl _memcpy
    ldr w8, [x22, #42]
    ldp w9, w10, [x22, #20]
    ldrh w11, [x22, #10]
    stp w8, w9, [x25, #ZE_OFF]
    stp w10, w11, [x25, #ZE_USIZE]
    ADR x0, h_zip
    ldr x1, [x25, #ZE_NAME]
    mov x2, x25
    bl hm_put
    add x25, x25, #ZE_SIZE
5:  mov x22, x28
    subs w24, w24, #1
    b.ne 3b
8:  ADR x9, z_end
    str x25, [x9]
    ADR x9, z_over
    ldr x9, [x9]
    cbz x9, 81f
    CSTR x0, "assets/"
    ADR x1, over_add
    mov x2, #0
    bl _rp_list
81: mov w0, #0
    LEAVE
9:  mov w0, #-1
    LEAVE
; callbacks(ctx, x1 path) of _rp_list
over_count:
    ADR x9, z_over
    ldr x10, [x9]
    add x10, x10, #1
    str x10, [x9]
    ret
over_add:
    ENTER
    mov x19, x1
    ADR x0, h_zip
    bl hm_find
    ldr x9, [x0]
    cbnz x9, 9f                     ; the jar has it too
    ADR x9, z_over
    ldr x10, [x9]
    subs x10, x10, #1
    b.lo 9f
    str x10, [x9]
    mov x0, x19
    bl _strlen
    add x0, x0, #1
    bl talloc
    mov x20, x0
    mov x1, x19
    bl _strcpy
    ADR x21, z_end
    ldr x2, [x21]
    str x20, [x2, #ZE_NAME]
    mov w9, #ZE_PACK
    str w9, [x2, #ZE_METHOD]
    add x9, x2, #ZE_SIZE
    str x9, [x21]
    ADR x0, h_zip
    mov x1, x20
    bl hm_put
9:  LEAVE

; tcopy(x0 malloc'd text or 0, x1 its size) -> x0 it in temporary memory with a NUL, x1 size, or 0. Frees it. What
; packs give may fill half of that memory
tcopy:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x21, #0
    cbz x0, 9f
    ADR x9, a_tmp
    ldp x10, x11, [x9]
    sub x11, x11, x10
    mov x12, #JSZ + 2
    mul x12, x12, x20
    mov x13, #TMP_SIZE / 2
    add x12, x12, x13
    cmp x12, x11
    b.hi 8f
    add x0, x20, #1
    bl talloc
    mov x21, x0
    mov x1, x19
    mov x2, x20
    bl _memcpy
    cmp x20, #3                     ; a byte order mark
    b.lo 8f
    ldrh w9, [x21]
    ldrb w10, [x21, #2]
    MOV32 w11, 0xBBEF
    cmp w9, w11
    mov w12, #0xBF
    ccmp w10, w12, #0, eq
    b.ne 8f
    add x21, x21, #3
    sub x20, x20, #3
8:  mov x0, x19
    bl _free
9:  mov x0, x21
    mov x1, x20
    LEAVE

; zhas(x0 path) -> w0 1 when there is such a file
zhas:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x1, x0
    ADR x0, h_zip
    bl hm_get
    cbz x0, 2f
    ldr w9, [x0, #ZE_METHOD]
    mov w10, #ZE_PACK
    cmp w9, w10
    b.eq 1f
    ADR x9, packs
    ldr w9, [x9]
    cbz w9, 1f
    ldr x0, [sp, #16]               ; the jar's, unless a pack takes its place or hides it
    bl _rp_hides
    cbz w0, 1f
    ldr x0, [sp, #16]
    mov x1, #0
    bl _rp_layers
    cmp w0, #1
    b.hi 1f
    mov w0, #0
    b 2f
1:  mov w0, #1
2:  ldp x29, x30, [sp], #32
    ret

; zread(x0 path, x1 u64 *size or 0) -> x0 the contents and a NUL in temporary memory, or 0
zread:
    ADR x9, packs
    ldr w9, [x9]
    cbz w9, zread_jar
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    add x1, sp, #32
    bl _rp_over
    cbnz x0, 1f
    cbz w1, 3f
    ldp x0, x1, [sp, #16]
    ldp x29, x30, [sp], #48
    b zread_jar
1:  ldr x1, [sp, #32]
    bl tcopy
    ldr x9, [sp, #24]
    cbz x9, 3f
    str x1, [x9]
3:  ldp x29, x30, [sp], #48
    ret
; zread_layer(x0 path, w1 layer, x2 u64 *size) -> the same of one layer: 0 the jar's, then the packs'
zread_layer:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x2, [sp, #16]
    str x1, [sp, #32]
    ADR x9, packs
    ldr w9, [x9]
    cbz w9, 2f
    cbnz w1, 1f
    bl _rp_hides
    cbz w0, 2f
    mov x0, #0
    b 3f
1:  add x2, sp, #40
    bl _rp_layer
    ldr x1, [sp, #40]
    bl tcopy
    ldr x9, [sp, #24]
    str x1, [x9]
    b 3f
2:  ldp x0, x1, [sp, #16]
    bl zread_jar
3:  ldp x29, x30, [sp], #48
    ret
; zlayers(x0 path) -> w0 how many layers it has, the jar's counted
zlayers:
    ADR x9, packs
    ldr w9, [x9]
    cbz w9, 1f
    b _rp_layers
1:  mov w0, #1
    ret
zread_jar:
    ENTER
    mov x21, x1
    mov x1, x0
    ADR x0, h_zip
    bl hm_get
    cbz x0, 9f
    mov x19, x0
    ADR x9, z_base
    ldp x22, x23, [x9]
    ldr w8, [x19, #ZE_OFF]
    add x9, x8, #30
    cmp x9, x23
    b.hi 9f
    add x24, x22, x8                ; local header
    ldr w9, [x24]
    MOV32 w10, 0x04034b50
    cmp w9, w10
    b.ne 9f
    ldrh w9, [x24, #26]
    ldrh w10, [x24, #28]
    add x8, x8, #30
    add x8, x8, x9
    add x8, x8, x10
    ldr w25, [x19, #ZE_CSIZE]
    add x9, x8, x25
    cmp x9, x23
    b.hi 9f
    add x24, x22, x8
    ldp w26, w27, [x19, #ZE_USIZE]
    cmp w26, #0xfff, lsl #12        ; 16 MB is more than any asset
    b.hi 9f
    add x0, x26, #1
    bl talloc
    mov x20, x0
    cbz w27, 2f
    cmp w27, #8
    b.ne 9f
    ADR x19, z_strm
    ADR x9, z_ready
    ldr w8, [x9]
    cbnz w8, 1f
    mov w8, #1
    str w8, [x9]
    mov x0, x19
    mov w1, #-15                    ; raw deflate
    CSTR x2, "1.2.12"
    mov w3, #112
    bl _inflateInit2_
    cbnz w0, 9f
1:  mov x0, x19
    bl _inflateReset
    str x24, [x19, #ZS_IN]
    str w25, [x19, #ZS_NIN]
    str x20, [x19, #ZS_OUT]
    str w26, [x19, #ZS_NOUT]
    mov x0, x19
    mov w1, #4                      ; Z_FINISH
    bl _inflate
    cmp w0, #1                      ; Z_STREAM_END
    b.ne 9f
    ldr x8, [x19, #ZS_TOTAL]
    cmp x8, x26
    b.ne 9f
    b 3f
2:  cmp w25, w26
    b.ne 9f
    mov x0, x20
    mov x1, x24
    mov x2, x26
    bl _memcpy
3:  cbz x21, 4f
    str x26, [x21]
4:  mov x0, x20
    LEAVE
9:  mov x0, #0
    LEAVE

; mkpath(x0 out[512], x1 directory "models/", x2 name, x3 suffix) -> x0 out: assets/<name space>/...
; The name has lost its `minecraft:`. An overlong name gives a path that does not exist.
mkpath:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp x2, x3, [sp, #32]
    ; find a name space
    mov x4, x2
1:  ldrb w5, [x4], #1
    cbz w5, 2f
    cmp w5, #':'
    b.ne 1b
    sub x5, x4, x2
    sub x5, x5, #1                  ; its length
    mov x6, x4
    b 3f
2:  mov x6, x2                      ; none
    ADR x2, s_mc
    mov x5, #9
3:  sub sp, sp, #48
    stp x5, x2, [sp]                ; variadic arguments go on the stack
    ldr x7, [x29, #24]
    ldr x8, [x29, #40]
    stp x7, x6, [sp, #16]
    str x8, [sp, #32]
    mov w1, #512
    CSTR x2, "assets/%.*s/%s%s%s"
    bl _snprintf
    ldr x0, [x29, #16]
    mov sp, x29
    ldp x29, x30, [sp], #48
    ret

; jlayer(x0 path, w1 layer) -> x0 JSON root or 0
jlayer:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    add x2, sp, #16
    bl zread_layer
    cbz x0, 1f
    ldr x1, [sp, #16]
    bl jparse
1:  ldp x29, x30, [sp], #32
    ret

; jread(x0 path) -> x0 JSON root or 0
jread:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    add x1, sp, #16
    bl zread
    cbz x0, 1f
    ldr x1, [sp, #16]
    bl jparse
1:  ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- sprites and tiles
; imgread(x0 path, x1 u32 *w, x2 u32 *h) -> x0 RGBA8 from malloc or 0
imgread:
    ENTER 16
    mov x19, x1
    mov x20, x2
    mov x21, x0
    ADR x9, packs
    ldr w9, [x9]
    cbz w9, 2f
    mov x1, x19
    mov x2, x20
    bl _rp_image
    cbnz x0, 3f
    cbz w1, 3f
2:  mov x0, x21
    mov x1, sp
    bl zread_jar
    cbz x0, 3f
    ldr x1, [sp]
    mov x2, x19
    mov x3, x20
    bl _png_decode
3:  LEAVE

; sprite_new(x0 name, x1 pixels from malloc (kept), w2 width, w3 height, w4 atlas, x5 mcmeta JSON or 0) -> x0 SP* or
; 0 when the frame size does not fit the image (client-render sprites.rs Decoded, animation.rs frame_size
; and clip). Flags look at every texel of every frame in the image.
sprite_new:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov x24, x5
    mov w25, w2                     ; frame width
    mov w26, w3
    JGETN x24, "animation"
    mov x27, x0
    cbz x0, 2f
    cmp w21, w22
    csel w25, w21, w22, lo          ; no size given: a square of the short side
    mov w26, w25
    JGETN x27, "width"
    mov x28, x0
    JGETN x27, "height"
    orr x8, x0, x28
    cbz x8, 2f
    mov w1, w22                     ; one given: the image's own other side
    bl jint
    mov w26, w0
    mov x0, x28
    mov w1, w21
    bl jint
    mov w25, w0
2:  cmp w25, #0
    b.le 9f
    cmp w26, #0
    b.le 9f
    udiv w8, w21, w25
    msub w9, w8, w25, w21
    cbnz w9, 9f
    udiv w10, w22, w26
    msub w9, w10, w26, w22
    cbnz w9, 9f
    mul w28, w8, w10                ; frames
    cbz w28, 9f
    mov w0, #SP_SIZE
    bl palloc
    mov x9, x19
    mov x19, x0                     ; SP
    str x9, [x19, #TI_NAME]
    strh w25, [x19, #TI_W]
    strh w26, [x19, #TI_H]
    str x20, [x19, #SP_PIX]
    stp w21, w22, [x19, #SP_IW]
    str w28, [x19, #SP_NF]
    str w23, [x19, #SP_ATLAS]
    ; transparency
    umull x8, w21, w22
    mov w9, #255                    ; AND of the alphas
    mov w10, #0                     ; any in 1..254
    mov w13, #0                     ; any 0
3:  ldr w11, [x20], #4
    lsr w11, w11, #24
    and w9, w9, w11
    cmp w11, #0
    csinc w13, w13, wzr, ne
    sub w12, w11, #1
    cmp w12, #254
    cset w12, lo
    orr w10, w10, w12
    subs x8, x8, #1
    b.ne 3b
    cmp w9, #255
    cset w9, eq
    orr w9, w9, w10, lsl #1
    str w9, [x19, #TI_FLAGS]
    str w13, [x19, #SP_HOLES]
    ; `texture` section
    JGETN x24, "texture"
    mov x20, x0
    JGETN x20, "mipmap_strategy"
    bl jstr
    cbz x0, 5f
    mov x21, x0
    ADR x22, t_mips
    mov w23, #0
4:  ldr x1, [x22], #8
    cbz x1, 5f
    mov x0, x21
    bl streq
    cbnz w0, 44f
    add w23, w23, #1
    b 4b
44: str w23, [x19, #TI_MIP]
5:  JGETN x20, "alpha_cutoff_bias"
    bl jfloat
    tbnz w0, #31, 6f
    str s0, [x19, #TI_BIAS]
6:  cbz x27, 7f
    mov x0, x19
    mov x1, x27
    bl anim_new
7:  ADR x9, sp_all                  ; into the list. It gets its tile once all are read
    ldr x10, [x9]
    str x10, [x19, #SP_NEXT]
    str x19, [x9]
    ADR x9, packs
    ldr w9, [x9]
    cbz w9, 8f
    bl big_seen
8:  mov x0, x19
    LEAVE
9:  mov x0, x20
    bl _free
    mov x0, #0
    LEAVE

; anim_new(x0 SP, x1 animation section): SP_ANIM when more than one entry of the sequence is left
; (animation.rs clip)
anim_new:
    ENTER
    mov x19, x0
    mov x20, x1
    JGETN x20, "frametime"
    mov w1, #1
    bl jint
    mov w21, w0
    cmp w21, #0
    b.le 9f
    JGETN x20, "frames"
    mov x22, x0
    ldr w23, [x19, #SP_NF]          ; frames in the image
    mov w24, w23
    cbz x22, 1f
    ldp w8, w24, [x22, #JT]
    cmp w8, #J_ARR
    b.ne 9f
1:  lsl w0, w24, #3
    add w0, w0, #AN_SEQ
    bl palloc
    mov x25, x0
    str x19, [x25, #AN_SP]
    add x26, x25, #AN_SEQ
    mov w27, #0                     ; index
    add x22, x22, #JSZ
2:  cmp w27, w24
    b.hs 6f
    mov w0, w27
    mov w28, w21
    sub x8, x22, #JSZ
    cbz x8, 4f
    ldr w8, [x22, #JT]
    cmp w8, #J_OBJ
    b.eq 3f
    mov x0, x22
    mov w1, #-1
    bl jint
    b 35f
3:  JGETN x22, "time"
    mov w1, w21
    bl jint
    mov w28, w0
    JGETN x22, "index"
    mov w1, #-1
    bl jint
35: ldr x22, [x22, #JN]
4:  cmp w0, w23                     ; outside the image: dropped
    b.hs 5f
    cmp w28, #0
    b.le 5f
    stp w0, w28, [x26], #8
    ldp w8, w9, [x25, #AN_N]
    add w8, w8, #1
    add w9, w9, w28
    stp w8, w9, [x25, #AN_N]
5:  add w27, w27, #1
    b 2b
6:  ldr w8, [x25, #AN_N]
    cmp w8, #1
    b.ls 9f
    JGETN x20, "interpolate"
    mov w1, #0
    bl jbool
    str w0, [x25, #AN_LERP]
    str x25, [x19, #SP_ANIM]
    ldr w8, [x19, #TI_FLAGS]
    orr w8, w8, #TIF_ANIM
    str w8, [x19, #TI_FLAGS]
9:  LEAVE

; Big pictures. A pack of 512 x 512 pictures would take gigabytes, so a frame is made smaller, as Horizon does
; (sprites.rs, side_within: 256 MiB with the smaller levels, nearest texel), and here already while reading.
.set MAXSIDE0, 256
.set TILE_BUDGET, 0x3000000         ; texels of all big tiles
; big_seen(x19 SP): counts it and shrinks it to the largest side that may still come out
big_seen:
    ldrh w1, [x19, #TI_W]
    ldrh w2, [x19, #TI_H]
    cmp w1, #16
    ccmp w2, #16, #0, eq
    b.eq 1f
    ADR x9, n_big
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    mov w1, #MAXSIDE0
    cmp w10, #TILE_BUDGET / (MAXSIDE0 * MAXSIDE0)
    lsr w2, w1, #1
    csel w1, w2, w1, hi
    mov x0, x19
    b shrink
1:  ret

; shrink(x0 SP, w1 side): its frames get at most that side, all in one column
shrink:
    ENTER
    mov x19, x0
    ldrh w20, [x19, #TI_W]
    ldrh w21, [x19, #TI_H]
    cmp w20, w21
    csel w8, w20, w21, hi
    cmp w8, w1
    b.ls 9f
    mul w22, w20, w1                ; the longer side becomes w1
    udiv w22, w22, w8
    mul w23, w21, w1
    udiv w23, w23, w8
    cmp w22, #1
    csinc w22, w22, wzr, hs
    cmp w23, #1
    csinc w23, w23, wzr, hs
    ldr w24, [x19, #SP_NF]
    umull x0, w22, w23
    mul x0, x0, x24
    lsl x0, x0, #2
    bl _malloc
    cbz x0, 9f
    mov x25, x0
    ldr x26, [x19, #SP_PIX]
    ldr w27, [x19, #SP_IW]
    udiv w28, w27, w20              ; frames per row
    mov w0, #0                      ; frame
    mov x15, x25
1:  udiv w9, w0, w28
    msub w10, w9, w28, w0
    mul w10, w10, w20
    mul w9, w9, w21
    umaddl x9, w9, w27, x10
    add x9, x26, x9, lsl #2         ; its first texel
    mov w2, #0
2:  mul w10, w2, w21
    udiv w10, w10, w23
    umull x10, w10, w27
    add x10, x9, x10, lsl #2
    mov w3, #0
3:  mul w11, w3, w20
    udiv w11, w11, w22
    ldr w11, [x10, w11, uxtw #2]
    str w11, [x15], #4
    add w3, w3, #1
    cmp w3, w22
    b.lo 3b
    add w2, w2, #1
    cmp w2, w23
    b.lo 2b
    add w0, w0, #1
    cmp w0, w24
    b.lo 1b
    str x25, [x19, #SP_PIX]
    strh w22, [x19, #TI_W]
    strh w23, [x19, #TI_H]
    mul w9, w23, w24
    stp w22, w9, [x19, #SP_IW]
    mov x0, x26
    bl _free
9:  LEAVE

; tiles_assign(): every sprite gets a layer of an array and enters its name (copied: it outlives init). 16 x 16 texels go
; to array 0 (blocks) or 1 (items), others to array 2. When packs have more big pictures than one array holds, all
; three have the big side and take their own atlas's, then whatever is left over.
tiles_assign:
    ENTER
    ADR x9, sp_all                  ; the order they were read in
    ldr x10, [x9]
    mov x19, #0
1:  cbz x10, 2f
    ldr x11, [x10, #SP_NEXT]
    str x19, [x10, #SP_NEXT]
    mov x19, x10
    mov x10, x11
    b 1b
2:  str x19, [x9]
    mov w20, #0                     ; all
    mov w21, #0                     ; big ones
    mov w22, #0                     ; the largest side
    stp xzr, xzr, [sp, #-16]!       ; small ones by atlas
    mov x10, x19
3:  cbz x10, 5f
    add w20, w20, #1
    ldrh w1, [x10, #TI_W]
    ldrh w2, [x10, #TI_H]
    cmp w1, #16
    ccmp w2, #16, #0, eq
    b.eq 4f
    add w21, w21, #1
    cmp w1, w2
    csel w1, w1, w2, hi
    cmp w22, w1
    csel w22, w22, w1, hi
    ldr x10, [x10, #SP_NEXT]
    b 3b
4:  ldr w1, [x10, #SP_ATLAS]
    ldr w2, [sp, w1, uxtw #2]
    add w2, w2, #1
    str w2, [sp, w1, uxtw #2]
    ldr x10, [x10, #SP_NEXT]
    b 3b
5:  ADR x23, tl_side
    mov w9, #16
    mov w10, #64
    stp w9, w9, [x23]
    str w10, [x23, #8]
    ADR x9, packs
    ldr w9, [x9]
    mov w24, #0                     ; 1: all three arrays are big
    cbz w9, 8f
    ldp w11, w12, [sp]
    mov w13, #MAXTILE
    cmp w21, w13
    ccmp w11, w13, #2, ls
    ccmp w12, w13, #2, ls
    cset w24, hi
    cmp w24, #0
    csel w14, w20, w21, ne          ; big layers
6:  cmp w10, w22                    ; a power of two that holds the largest
    b.hs 7f
    lsl w10, w10, #1
    b 6b
7:  mul w11, w10, w10
    umull x11, w11, w14
    MOV32 x12, TILE_BUDGET
    cmp x11, x12
    b.ls 71f
    cmp w10, #64
    b.ls 71f
    lsr w10, w10, #1
    b 7b
71: str w10, [x23, #8]
    cbz w24, 8f
    stp w10, w10, [x23]
8:  add sp, sp, #16
    mov w22, w10
    ADR x9, an_buf                  ; one picture for _model_animate
    ADR x10, an_ptr
    str x9, [x10]
    cmp w22, #64
    b.ls 81f
    mul w0, w22, w22
    lsl w0, w0, #2
    bl palloc
    ADR x10, an_ptr
    str x0, [x10]
81: cbz x19, 99f
    ADR x9, packs
    ldr w9, [x9]
    cbz w9, 82f
    ldrh w1, [x19, #TI_W]
    ldrh w2, [x19, #TI_H]
    cmp w1, #16
    ccmp w2, #16, #0, eq
    b.eq 82f
    mov x0, x19
    mov w1, w22
    bl shrink
82: ldr x0, [x19, #TI_NAME]
    bl pstr
    str x0, [x19, #TI_NAME]
    ldr w3, [x19, #SP_ATLAS]
    ldrh w1, [x19, #TI_W]
    ldrh w2, [x19, #TI_H]
    cmp w1, #16
    ccmp w2, #16, #0, eq
    b.eq 83f
    cbnz w24, 83f
    mov w3, #2
83: ADR x5, tl_n
    mov w7, #3                      ; arrays to try
84: ldr w6, [x5, w3, uxtw #2]
    cmp w6, #MAXTILE
    b.lo 86f
    subs w7, w7, #1
    b.eq 98f                        ; no room at all: the name stays unknown, so it draws as missing
    cbnz w24, 85f
    cmp w3, #2                      ; a full 16-texel array spills into the big one
    b.eq 98f
    mov w3, #2
    b 84b
85: add w3, w3, #1
    cmp w3, #3
    csel w3, w3, wzr, lo
    b 84b
86: add w7, w6, #1
    str w7, [x5, w3, uxtw #2]
    orr w8, w6, w3, lsl #14
    str w8, [x19, #SP_TILE]
    ADR x5, tl_sp
    add w6, w6, w3, lsl #11
    str x19, [x5, w6, uxtw #3]
    ldr x25, [x19, #SP_ANIM]
    cbz x25, 87f
    ADR x9, an_tab                  ; list for _model_animate
    ADR x11, an_cnt
    ldr w10, [x11]
    cmp w10, #MAXTILE
    b.hs 87f
    str x25, [x9, w10, uxtw #3]
    add w10, w10, #1
    str w10, [x11]
87: mov x2, x19
    ldr x1, [x19, #TI_NAME]
    ADR x0, h_spr
    bl hm_put
98: ldr x19, [x19, #SP_NEXT]
    b 81b
99: LEAVE

; sprites_free(): the pictures of the last init
sprites_free:
    ENTER
    ADR x9, sp_all
    ldr x19, [x9]
    str xzr, [x9]
1:  cbz x19, 2f
    ldr x0, [x19, #SP_PIX]
    ldr x19, [x19, #SP_NEXT]
    bl _free
    b 1b
2:  LEAVE

; sprite_file(x0 name, x1 file, w2 atlas): textures/<file>.png and its .mcmeta. A broken file is skipped.
sprite_file:
    ENTER 528
    mov x19, x0
    mov x22, x1
    mov w20, w2
    add x0, sp, #16
    CSTR x1, "textures/"
    mov x2, x22
    CSTR x3, ".png"
    bl mkpath
    add x1, sp, #0
    add x2, sp, #4
    bl imgread
    cbz x0, 9f
    mov x21, x0
    add x0, sp, #16
    CSTR x1, "textures/"
    mov x2, x22
    CSTR x3, ".png.mcmeta"
    bl mkpath
    bl jread
    mov x5, x0
    mov x0, x19
    mov x1, x21
    ldp w2, w3, [sp]
    mov w4, w20
    bl sprite_new
9:  LEAVE

; SU: what an atlas lists, before anything is read. A later source replaces an earlier one's sprite, a filter takes it
; out (atlas_sources.rs list)
.set SU_NAME, 0
.set SU_KIND, 8                     ; u32: 0 taken out
.set SU_NEXT, 16
.set SU_HN, 24
.set SU_A, 32                       ; file, texture of the region, base
.set SU_B, 40                       ;       region JSON,           key palette
.set SU_C, 48                       ;       source JSON,           palette
.set SU_SIZE, 56
.set SUK_FILE, 1
.set SUK_REGION, 2
.set SUK_PALETTE, 3
.set SU_BUCKETS, 4096

; su_add(x0 name, w1 kind, x2 a, x3 b, x4 c)
su_add:
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov x22, x3
    mov x23, x4
    mov w8, #5381
1:  ldrb w9, [x0], #1
    cbz w9, 2f
    add w8, w8, w8, lsl #5
    add w8, w8, w9
    b 1b
2:  eor w8, w8, w8, lsr #12
    and w8, w8, #SU_BUCKETS - 1
    ADR x9, su_tab
    ldr x9, [x9]
    add x24, x9, w8, uxtw #3
    ldr x25, [x24]
3:  cbz x25, 4f
    ldr x0, [x25, #SU_NAME]
    mov x1, x19
    bl streq
    cbnz w0, 5f
    ldr x25, [x25, #SU_HN]
    b 3b
4:  mov w0, #SU_SIZE
    bl talloc
    mov x25, x0
    str x19, [x25, #SU_NAME]
    ldr x9, [x24]
    str x9, [x25, #SU_HN]
    str x25, [x24]
    ADR x9, su_tail
    ldr x10, [x9]
    str x25, [x10]
    add x10, x25, #SU_NEXT
    str x10, [x9]
5:  str w20, [x25, #SU_KIND]
    stp x21, x22, [x25, #SU_A]
    str x23, [x25, #SU_C]
    LEAVE

; tjoin(x0, x1, x2, x3 cstr) -> x0 all four in temporary memory
tjoin:
    ENTER 32
    stp x0, x1, [sp]
    stp x2, x3, [sp, #16]
    mov x20, #1
    mov w19, #0
1:  ldr x0, [sp, w19, uxtw #3]
    bl _strlen
    add x20, x20, x0
    add w19, w19, #1
    cmp w19, #4
    b.lo 1b
    mov x0, x20
    bl talloc
    mov x21, x0
    mov w19, #0
2:  ldr x1, [sp, w19, uxtw #3]
    mov x0, x21
    bl _strcat
    add w19, w19, #1
    cmp w19, #4
    b.lo 2b
    mov x0, x21
    LEAVE

; qsort callback over {name, file}
cmp_name:
    ldr x0, [x0]
    ldr x1, [x1]
    b _strcmp

; sprites_dir(x0 source directory, x1 name prefix): every .png below textures/<source>/ in any name space, in name order
sprites_dir:
    ENTER 544
    mov x19, x1
    mov x9, x0
    sub sp, sp, #16
    str x9, [sp]
    add x0, sp, #16
    mov x1, #512
    CSTR x2, "textures/%s/"
    bl _snprintf
    add sp, sp, #16
    mov x21, x0                     ; its length
    cmp w0, #500
    b.hi 5f
    ADR x9, z_ents
    ldr x22, [x9]
    ADR x9, z_end
    ldr x23, [x9]
    sub x0, x23, x22                ; more than enough for one pair each
    bl talloc
    mov x24, x0
    mov x25, x0
1:  cmp x22, x23
    b.hs 3f
    ldr x26, [x22, #ZE_NAME]
    ldr w20, [x22, #ZE_METHOD]
    add x22, x22, #ZE_SIZE
    add x26, x26, #7                ; the name space
    mov x27, x26
11: ldrb w9, [x27], #1
    cbz w9, 1b
    cmp w9, #'/'
    b.ne 11b
    mov x0, x27
    mov x1, sp
    mov x2, x21
    bl _strncmp
    cbnz w0, 1b
    mov x0, x27
    bl _strlen
    sub x28, x0, #4
    cmp x28, x21
    b.ls 1b
    add x0, x27, x28
    CSTR x1, ".png"
    bl streq
    cbz w0, 1b
    mov w9, #ZE_PACK
    cmp w20, w9
    b.eq 12f
    sub x0, x26, #7
    bl zhas
    cbz w0, 1b
    ; name = name space + prefix + the part between directory and .png, file = name space + source + that part
12: sub x9, x27, x26
    sub x9, x9, #1
    str x9, [sp, #520]              ; length of the name space
    mov x0, x28
    bl talloc
    str x0, [sp, #528]
    add x1, x27, x21
    sub x2, x28, x21
    bl _memcpy                      ; (NUL: the memory is zeroed)
    ldr x9, [sp, #520]              ; "<name space>:"
    add x0, x9, #2
    bl talloc
    ldr x2, [sp, #520]
    cmp x2, #9                      ; "minecraft" goes without
    b.ne 13f
    mov x20, x0
    mov x0, x26
    ADR x1, s_mc
    mov x2, #9
    bl _strncmp
    mov w9, w0
    mov x0, x20
    ldr x2, [sp, #520]
    cbz w9, 14f
13: mov x20, x0
    mov x1, x26
    bl _memcpy
    ldr x9, [sp, #520]
    mov w10, #':'
    strb w10, [x20, x9]
    mov x0, x20
14: mov x20, x0
    mov x1, x19
    ldr x2, [sp, #528]
    ADR x3, s_none
    bl tjoin
    str x0, [x25]
    sub x0, x21, #9                 ; "<source>/"
    add x0, x0, #1
    bl talloc
    add x1, sp, #9
    sub x2, x21, #9
    bl _memcpy
    mov x1, x0
    mov x0, x20
    ldr x2, [sp, #528]
    ADR x3, s_none
    bl tjoin
    str x0, [x25, #8]
    add x25, x25, #16
    b 1b
3:  sub x1, x25, x24
    lsr x1, x1, #4
    mov x0, x24
    mov x2, #16
    ADR x3, cmp_name
    bl _qsort
4:  cmp x24, x25
    b.hs 5f
    ldp x0, x2, [x24], #16
    mov w1, #SUK_FILE
    bl su_add
    b 4b
5:  LEAVE

; texture_has(x0 name without minecraft:) -> w0 1 when textures/<name>.png is there
texture_has:
    ENTER 528
    mov x2, x0
    mov x0, sp
    CSTR x1, "textures/"
    CSTR x3, ".png"
    bl mkpath
    bl zhas
    LEAVE

; pal_load(x0 name, x1 u32 *texels) -> x0 textures/<name>.png, kept for the next call with the same name, or 0
pal_load:
    ENTER 528
    mov x19, x0
    mov x20, x1
    ldp x21, x22, [x20, #8]         ; PA: texels, name, pixels
    cbz x21, 1f
    mov x1, x21
    bl streq
    cbnz w0, 2f
1:  mov x0, x22
    bl _free
    str x19, [x20, #8]
    mov x0, sp
    CSTR x1, "textures/palettes/"
    mov x2, x19
    CSTR x3, ".png"
    bl mkpath
    add x1, sp, #512
    add x2, sp, #516
    bl imgread
    mov x22, x0
    str x0, [x20, #16]
    ldr w9, [sp, #512]
    ldr w10, [sp, #516]
    mul w9, w9, w10
    str w9, [x20]
2:  mov x0, x22
    LEAVE

; paletted(x0 SU, w1 atlas): a texture with the key's colours exchanged for the palette's (palette.rs)
paletted:
    ENTER 528
    mov x19, x0
    mov w20, w1
    ldr x0, [x19, #SU_B]
    ADR x1, pa_key
    bl pal_load
    cbz x0, 9f
    mov x21, x0
    ldr x0, [x19, #SU_C]
    ADR x1, pa_pal
    bl pal_load
    cbz x0, 9f
    mov x25, x0
    ADR x9, pa_key
    ldr w14, [x9]
    ADR x9, pa_pal
    ldr w10, [x9]
    cmp w14, w10                    ; palettes of different sizes: no sprite
    b.ne 9f
    mov x0, sp
    CSTR x1, "textures/"
    ldr x2, [x19, #SU_A]
    CSTR x3, ".png"
    bl mkpath
    add x1, sp, #512
    add x2, sp, #516
    bl imgread
    cbz x0, 9f
    mov x28, x0
    ADR x9, pa_key
    ldr w14, [x9]
    ldr w8, [sp, #512]
    ldr w9, [sp, #516]
    umull x8, w8, w9
    mov x9, x28
    mov w17, #255
3:  ldr w10, [x9]                   ; pixels are ABGR words here
    lsr w11, w10, #24
    cbz w11, 6f
    and w12, w10, #0xffffff
    mov w15, w14                    ; the last key of a colour wins, like a map
    orr w13, w12, #0xff000000       ; no key: the colour itself
4:  cbz w15, 5f
    sub w15, w15, #1
    ldr w16, [x21, w15, uxtw #2]
    tst w16, #0xff000000
    b.eq 4b
    eor w16, w16, w12
    tst w16, #0xffffff
    b.ne 4b
    ldr w13, [x25, w15, uxtw #2]
5:  lsr w16, w13, #24
    mul w16, w16, w11
    udiv w16, w16, w17
    bfi w13, w16, #24, #8
    str w13, [x9]
6:  add x9, x9, #4
    subs x8, x8, #1
    b.ne 3b
    ldr x0, [x19, #SU_NAME]
    mov x1, x28
    ldr w2, [sp, #512]
    ldr w3, [sp, #516]
    mov w4, w20
    mov x5, #0
    bl sprite_new
9:  LEAVE

; region(x0 SU, w1 atlas): part of a texture, in units of the source's divisors (atlas_sources.rs generate_within)
region:
    ENTER 544
    mov x19, x0
    mov w20, w1
    mov x0, sp
    CSTR x1, "textures/"
    ldr x2, [x19, #SU_A]
    CSTR x3, ".png"
    bl mkpath
    add x1, sp, #512
    add x2, sp, #516
    bl imgread
    cbz x0, 9f
    mov x21, x0
    ldr x22, [x19, #SU_C]
    fmov d8, #1.0
    fmov d9, #1.0
    JGETN x22, "divisor_x"
    cbz x0, 1f
    bl jdouble
    fmov d8, d0
1:  JGETN x22, "divisor_y"
    cbz x0, 2f
    bl jdouble
    fmov d9, d0
2:  ldr w8, [sp, #512]
    ldr w9, [sp, #516]
    ucvtf d0, w8
    ucvtf d1, w9
    fdiv d8, d0, d8
    fdiv d9, d1, d9
    ldr x22, [x19, #SU_B]
    JGETN x22, "x"
    bl jdouble
    fmul d0, d0, d8
    fcvtms x23, d0
    JGETN x22, "y"
    bl jdouble
    fmul d0, d0, d9
    fcvtms x24, d0
    JGETN x22, "width"
    bl jdouble
    fmul d0, d0, d8
    fcvtms x25, d0
    JGETN x22, "height"
    bl jdouble
    fmul d0, d0, d9
    fcvtms x26, d0
    sub x9, x25, #1
    cmp x9, #4096
    b.hs 8f
    sub x9, x26, #1
    cmp x9, #4096
    b.hs 8f
    mov x9, #1 << 40                ; nothing of a place that far out
    add x10, x23, x9
    cmp x10, x9, lsl #1
    b.hs 8f
    add x10, x24, x9
    cmp x10, x9, lsl #1
    b.hs 8f
    mul x0, x25, x26
    mov x1, #4
    bl _calloc                      ; outside the texture it stays clear
    cbz x0, 8f
    mov x27, x0
    ldr w10, [sp, #512]
    ldr w11, [sp, #516]
    mov x12, #0                     ; y
3:  add x13, x24, x12
    cmp x13, x11
    b.hs 5f
    mov x14, #0                     ; x
4:  add x15, x23, x14
    cmp x15, x10
    b.hs 45f
    madd x16, x13, x10, x15
    ldr w16, [x21, x16, lsl #2]
    madd x17, x12, x25, x14
    str w16, [x27, x17, lsl #2]
45: add x14, x14, #1
    cmp x14, x25
    b.lo 4b
5:  add x12, x12, #1
    cmp x12, x26
    b.lo 3b
    ldr x0, [x19, #SU_NAME]
    mov x1, x27
    mov w2, w25
    mov w3, w26
    mov w4, w20
    mov x5, #0
    bl sprite_new
8:  mov x0, x21
    bl _free
9:  LEAVE

; jdouble(x0 node) -> d0, a number
jdouble:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x0, [x0, #JP]
    mov x1, #0
    bl _strtod
    ldp x29, x30, [sp], #16
    ret

; jnumber(x0 source, x1 key, w2 1 = may be absent) -> w0 1
jnumber:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w2, [sp, #16]
    bl jget
    ldr w9, [sp, #16]
    cbz x0, 1f
    ldr w9, [x0, #JT]
    cmp w9, #J_NUM
    cset w9, eq
1:  mov w0, w9
    ldp x29, x30, [sp], #32
    ret

; rx(x0 node or 0) -> x0 regex_t* from malloc, 0 = everything, -1 = no pattern
rx:
    ENTER
    mov x19, #0
    cbz x0, 9f
    bl jstr
    mov x19, #-1
    cbz x0, 9f
    mov x20, x0
    ldrb w9, [x0]
    mov x19, #0
    cbz w9, 9f
    mov x0, #64
    bl _malloc
    mov x19, #-1
    cbz x0, 9f
    mov x19, x0
    mov x1, x20
    mov w2, #(1 | 4 | 0x100)        ; REG_EXTENDED | REG_NOSUB | REG_ENHANCED
    bl _regcomp
    cbz w0, 9f
    mov x0, x19
    bl _free
    mov x19, #-1
9:  mov x0, x19
    LEAVE
rx_free:
    ENTER
    mov x19, x0
    sub x9, x0, #1
    cmn x9, #3
    b.hi 9f
    bl _regfree
    mov x0, x19
    bl _free
9:  LEAVE

; source_kind(x0 source JSON) -> w0 1 directory, 2 single, 3 filter, 4 unstitch, 5 paletted_permutations, or 0: malformed.
; That refuses its whole file (atlas_sources.rs decode_source)
source_kind:
    ENTER
    mov x19, x0
    ldr w9, [x19, #JT]
    cmp w9, #J_OBJ
    b.ne 9f
    JGETN x19, "type"
    bl jstr
    cbz x0, 9f
    bl norm
    mov x20, x0
.macro WANT key
    JGETN x19, "\key"
    bl jstr
    cbz x0, 9f
.endm
.macro KIND name, to
    mov x0, x20
    CSTR x1, "\name"
    bl streq
    cbnz w0, \to
.endm
    KIND "directory", 1f
    KIND "single", 2f
    KIND "filter", 3f
    KIND "unstitch", 4f
    KIND "paletted_permutations", 5f
9:  mov w0, #0
    LEAVE
1:  WANT "source"
    WANT "prefix"
    mov w0, #1
    LEAVE
2:  WANT "resource"
    JGET x19, "sprite"
    cbz x0, 21f
    bl jstr
    cbz x0, 9b
21: mov w0, #2
    LEAVE
3:  JGETN x19, "pattern"
    cbz x0, 9b
    mov x20, x0
.irp k, namespace, path
    JGET x20, "\k"
    bl rx
    cmn x0, #1
    b.eq 9b
    bl rx_free
.endr
    mov w0, #3
    LEAVE
4:  WANT "resource"
.irp k, divisor_x, divisor_y
    mov x0, x19
    CSTR x1, "\k"
    mov w2, #1
    bl jnumber
    cbz w0, 9b
.endr
    JGETN x19, "regions"
    cbz x0, 9b
    ldp w8, w21, [x0, #JT]
    cmp w8, #J_ARR
    b.ne 9b
    cbz w21, 9b
    add x20, x0, #JSZ
41: ldr w8, [x20, #JT]
    cmp w8, #J_OBJ
    b.ne 9b
    JGETN x20, "sprite"
    bl jstr
    cbz x0, 9b
.irp k, x, y, width, height
    mov x0, x20
    CSTR x1, "\k"
    mov w2, #0
    bl jnumber
    cbz w0, 9b
.endr
    ldr x20, [x20, #JN]
    subs w21, w21, #1
    b.ne 41b
    mov w0, #4
    LEAVE
5:  WANT "palette_key"
    JGET x19, "separator"
    cbz x0, 51f
    bl jstr
    cbz x0, 9b
51: JGETN x19, "textures"
    mov w1, #J_ARR
    bl strings
    cbz w0, 9b
    JGETN x19, "permutations"
    mov w1, #J_OBJ
    bl strings
    cbz w0, 9b
    mov w0, #5
    LEAVE
; strings(x0 node or 0, w1 J_ARR or J_OBJ) -> w0 1 when it is one and holds only strings
strings:
    cbz x0, 9f
    ldp w8, w9, [x0, #JT]
    cmp w8, w1
    b.ne 8f
    add x0, x0, #JSZ
1:  cbz w9, 7f
    cmp w1, #J_OBJ
    b.ne 2f
    add x0, x0, #JSZ
2:  ldr w8, [x0, #JT]
    cmp w8, #J_STR
    b.ne 8f
    ldr x0, [x0, #JN]
    sub w9, w9, #1
    b 1b
7:  mov w0, #1
    ret
8:  mov w0, #0
9:  ret

; source_run(x0 source JSON, w1 its kind)
source_run:
    ENTER 16
    mov x19, x0
    cmp w1, #2
    b.lo 1f
    b.eq 2f
    cmp w1, #4
    b.lo 3f
    b.eq 4f
    b 5f
1:  JGETN x19, "source"
    bl jstr
    mov x20, x0
    JGETN x19, "prefix"
    bl jstr
    mov x1, x0
    mov x0, x20
    bl sprites_dir
    b 9f
2:  JGETN x19, "resource"
    bl jstr
    bl norm
    mov x20, x0
    bl texture_has
    cbz w0, 9f
    JGET x19, "sprite"
    bl jstr
    cmp x0, #0
    csel x0, x20, x0, eq
    bl norm
    mov w1, #SUK_FILE
    mov x2, x20
    bl su_add
    b 9f
3:  JGETN x19, "pattern"
    mov x20, x0
    JGET x20, "namespace"
    bl rx
    mov x21, x0
    JGET x20, "path"
    bl rx
    mov x22, x0
    ADR x23, su_head
    ldr x23, [x23]
31: cbz x23, 38f
    ldr x24, [x23, #SU_NAME]        ; [name space:]path
    mov x25, x24
32: ldrb w9, [x25], #1
    cbz w9, 33f
    cmp w9, #':'
    b.ne 32b
    sturb wzr, [x25, #-1]
    mov x26, x24
    b 34f
33: mov x25, x24
    CSTR x26, "minecraft"
34: mov x0, x21
    mov x1, x26
    bl rx_match
    mov w27, w0
    mov x0, x22
    mov x1, x25
    bl rx_match
    and w27, w27, w0
    cmp x25, x24
    b.eq 35f
    mov w9, #':'
    sturb w9, [x25, #-1]
35: cbz w27, 36f
    str wzr, [x23, #SU_KIND]
36: ldr x23, [x23, #SU_NEXT]
    b 31b
38: mov x0, x21
    bl rx_free
    mov x0, x22
    bl rx_free
    b 9f
4:  JGETN x19, "resource"
    bl jstr
    bl norm
    mov x20, x0
    bl texture_has
    cbz w0, 9f
    JGETN x19, "regions"
    ldr w21, [x0, #JL]
    add x22, x0, #JSZ
41: JGETN x22, "sprite"
    bl jstr
    bl norm
    mov w1, #SUK_REGION
    mov x2, x20
    mov x3, x22
    mov x4, x19
    bl su_add
    ldr x22, [x22, #JN]
    subs w21, w21, #1
    b.ne 41b
    b 9f
5:  JGETN x19, "palette_key"
    bl jstr
    bl norm
    mov x20, x0
    JGET x19, "separator"
    bl jstr
    ADR x8, s_us
    cmp x0, #0
    csel x21, x8, x0, eq
    JGETN x19, "permutations"
    ldr w22, [x0, #JL]
    add x23, x0, #JSZ
51: cbz w22, 9f                     ; each palette
    ldr x24, [x23, #JP]             ; suffix
    add x23, x23, #JSZ
    mov x0, x23
    ldr x23, [x23, #JN]
    sub w22, w22, #1
    bl jstr
    bl norm
    str x0, [sp]
    JGETN x19, "textures"
    ldr w25, [x0, #JL]
    add x26, x0, #JSZ
52: cbz w25, 51b                    ; each texture
    mov x0, x26
    ldr x26, [x26, #JN]
    sub w25, w25, #1
    bl jstr
    bl norm
    mov x27, x0
    bl texture_has
    cbz w0, 52b
    mov x0, x27
    mov x1, x21
    mov x2, x24
    ADR x3, s_none
    bl tjoin
    mov w1, #SUK_PALETTE
    mov x2, x27
    mov x3, x20
    ldr x4, [sp]
    bl su_add
    b 52b
9:  LEAVE
; rx_match(x0 regex_t* or 0, x1 text) -> w0 1
rx_match:
    cbnz x0, 1f
    mov w0, #1
    ret
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x2, #0
    mov x3, #0
    mov w4, #0
    bl _regexec
    cmp w0, #0
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret

; atlas_load(x0 atlas name, w1 atlas number, x2 directory used when there is no such file)
; The sources of the jar's file and then of the packs', a malformed file left out
atlas_load:
    ENTER 528
    mov w20, w1
    mov x21, x2
    mov x2, x0
    mov x0, sp
    CSTR x1, "atlases/"
    CSTR x3, ".json"
    bl mkpath
    mov x0, #SU_BUCKETS * 8
    bl talloc
    ADR x9, su_tab
    str x0, [x9]
    ADR x9, su_head
    str xzr, [x9]
    ADR x10, su_tail
    str x9, [x10]
    mov x0, sp
    bl zlayers
    mov w22, w0
    mov w23, #0
    mov w24, #0                     ; files that count
1:  cmp w23, w22
    b.hs 6f
    mov x0, sp
    mov w1, w23
    add w23, w23, #1
    bl jlayer
    cbz x0, 1b
    JGETN x0, "sources"
    cbz x0, 1b
    ldp w8, w25, [x0, #JT]
    cmp w8, #J_ARR
    b.ne 1b
    add x19, x0, #JSZ
    mov x26, x19
    mov w27, w25
2:  cbz w27, 3f
    mov x0, x26
    bl source_kind
    cbz w0, 1b
    ldr x26, [x26, #JN]
    sub w27, w27, #1
    b 2b
3:  add w24, w24, #1
4:  cbz w25, 1b
    mov x0, x19
    bl source_kind
    mov w1, w0
    mov x0, x19
    bl source_run
    ldr x19, [x19, #JN]
    sub w25, w25, #1
    b 4b
6:  cbnz w24, 7f
    mov x0, x21
    CSTR x1, "/"
    ADR x2, s_none
    ADR x3, s_none
    bl tjoin
    mov x1, x0
    mov x0, x21
    bl sprites_dir
7:  ADR x19, su_head
    ldr x19, [x19]
8:  cbz x19, 9f
    ldr w9, [x19, #SU_KIND]
    mov x0, x19
    mov w1, w20
    cbz w9, 88f
    cmp w9, #SUK_REGION
    b.lo 81f
    b.eq 82f
    bl paletted
    b 88f
81: ldr x1, [x19, #SU_A]
    ldr x0, [x19, #SU_NAME]
    mov w2, w20
    bl sprite_file
    b 88f
82: bl region
88: ldr x19, [x19, #SU_NEXT]
    b 8b
9:  ADR x0, pa_key
    bl pal_drop
    ADR x0, pa_pal
    bl pal_drop
    LEAVE
pal_drop:
    ldr x1, [x0, #16]
    stp xzr, xzr, [x0]
    str xzr, [x0, #16]
    mov x0, x1
    b _free

; sprites_all: the missing texture (sprites.rs push_missing) as tile 0, then both atlases
sprites_all:
    ENTER
    ADR x0, h_spr
    mov x1, #MAXTILE * 3
    ADR x2, a_perm                  ; kept for _model_tile_find
    bl hm_new
    mov x0, #1024
    bl _malloc
    cbnz x0, 11f
    PANIC "model: out of memory"
11: MOV32 w9, 0xfff800f8            ; 248, 0, 248, 255
    MOV32 w10, 0xff000000
    mov w11, #0
1:  eor w12, w11, w11, lsr #4       ; bit 3: x half xor y half
    tst w12, #8
    csel w12, w10, w9, eq
    str w12, [x0, w11, uxtw #2]
    add w11, w11, #1
    cmp w11, #256
    b.lo 1b
    mov x1, x0
    ADR x0, s_missing
    mov w2, #16
    mov w3, #16
    mov w4, #0
    mov x5, #0
    bl sprite_new
    ADR x9, sp_missing
    str x0, [x9]
    CSTR x0, "blocks"
    mov w1, #0
    CSTR x2, "block"
    bl atlas_load
    CSTR x0, "items"
    mov w1, #1
    CSTR x2, "item"
    bl atlas_load
    bl tiles_assign
    LEAVE

; sprite_get(x0 name without minecraft:) -> x0 SP*, the missing texture for an unknown name
sprite_get:
    mov x15, x30
    mov x1, x0
    ADR x0, h_spr
    bl hm_find
    ldr x0, [x0, #8]
    cbnz x0, 1f
    ADR x0, sp_missing
    ldr x0, [x0]
1:  ret x15

; tile_draw(x0 SP, w1 frame, w2 next frame, w3 thousandths of it, w4 side, x5 out): one square image,
; nearest texel on each axis (Image::resized), mixed per channel like the client's shader, to nearest.
tile_draw:
    ENTER
    ldr x19, [x0, #SP_PIX]
    ldr w20, [x0, #SP_IW]
    ldrh w21, [x0, #TI_W]
    ldrh w22, [x0, #TI_H]
    udiv w8, w20, w21               ; frames per row
    udiv w9, w1, w8
    msub w10, w9, w8, w1
    mul w10, w10, w21
    mul w9, w9, w22
    madd w23, w9, w20, w10          ; first texel of the frame
    udiv w9, w2, w8
    msub w10, w9, w8, w2
    mul w10, w10, w21
    mul w9, w9, w22
    madd w24, w9, w20, w10
    mov w25, #1000
    sub w26, w25, w3
    mov w6, #0                      ; y
1:  mul w7, w6, w22
    udiv w7, w7, w4
    mul w7, w7, w20
    mov w8, #0                      ; x
2:  mul w9, w8, w21
    udiv w9, w9, w4
    add w9, w9, w7
    add w10, w9, w23
    ldr w11, [x19, w10, uxtw #2]
    cbz w3, 4f
    add w10, w9, w24
    ldr w12, [x19, w10, uxtw #2]
    mov w13, #0
    mov w14, #0
3:  lsr w15, w11, w14
    and w15, w15, #255
    lsr w16, w12, w14
    and w16, w16, #255
    mul w15, w15, w26
    madd w15, w16, w3, w15
    add w15, w15, #500
    udiv w15, w15, w25
    lsl w15, w15, w14
    orr w13, w13, w15
    add w14, w14, #8
    cmp w14, #32
    b.lo 3b
    mov w11, w13
4:  str w11, [x5], #4
    add w8, w8, #1
    cmp w8, w4
    b.lo 2b
    add w6, w6, #1
    cmp w6, w4
    b.lo 1b
    LEAVE

; ---------------------------------------------------------------- model files
; dirname(x0 cstr) -> w0 FACE_* or -1 (Direction::by_name)
dirname:
    ENTER
    mov x19, x0
    ADR x20, t_dirs
    mov w21, #0
1:  mov x0, x19
    ldr x1, [x20, w21, uxtw #3]
    bl streq
    cbnz w0, 2f
    add w21, w21, #1
    cmp w21, #6
    b.lo 1b
    mov w21, #-1
2:  mov w0, w21
    LEAVE

; sincos(s0 angle) -> s0 sine, s1 cosine as JOML computes them: a double sine rounded to float, the
; cosine's size from that sine and its sign from the quadrant (bake.rs sin_cos, math.rs cos_from_sin)
sincos:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str s0, [sp, #16]
    fcvt d0, s0
    bl _sin
    fcvt s0, d0
    ldr s2, [sp, #16]
    fmov s3, #1.0
    fmul s4, s0, s0
    fsub s4, s3, s4
    fsqrt s1, s4
    FK s5, F_PI2
    fadd s5, s2, s5
    FK s6, F_TAU
    fdiv s7, s5, s6
    fcvtzs w8, s7
    scvtf s7, w8
    fmul s7, s7, s6
    fsub s5, s5, s7
    fcmp s5, #0.0
    b.ge 1f
    fadd s5, s5, s6
1:  FK s6, F_PI
    fcmp s5, s6
    b.lt 2f
    fneg s1, s1
2:  ldp x29, x30, [sp], #32
    ret

; deg(s0 degrees) -> s0 radians: times PI/180 rounded to float. Clobbers s1, s2, w16.
.macro DEG
    FK s1, F_PI
    FK s2, F_180
    fdiv s1, s1, s2
    fmul s0, s0, s1
.endm

; el_rot(x0 rotation JSON, x1 EL) -> w0 0 or -1 (ElementRotation::decode, ElementMatrix::from_rotation)
el_rot:
    ENTER 32
    mov x19, x0
    mov x20, x1
    ldr w8, [x19, #JT]
    cmp w8, #J_OBJ
    b.ne 9f
    JGET x19, "origin"
    add x1, x20, #EL_ORG
    mov w2, #3
    bl jvec
    cbnz w0, 9f
    FK s1, 0x3d800000               ; 1/16
    ldp s0, s2, [x20, #EL_ORG]
    ldr s3, [x20, #EL_ORG + 8]
    fmul s0, s0, s1
    fmul s2, s2, s1
    fmul s3, s3, s1
    stp s0, s2, [x20, #EL_ORG]
    str s3, [x20, #EL_ORG + 8]
    mov w8, #1
    strb w8, [x20, #EL_ROT]
    add x21, x20, #EL_MAT
    fmov s0, #1.0                   ; start from the identity
    str s0, [x21]
    str s0, [x21, #16]
    str s0, [x21, #32]
    JGET x19, "axis"
    mov x22, x0
    JGET x19, "angle"
    mov x23, x0
    orr x8, x22, x23
    cbz x8, 4f
    ; one axis
    mov x0, x22
    bl jstr
    cbz x0, 9f
    ldrb w22, [x0]
    ldrb w8, [x0, #1]
    cbnz w8, 9f
    orr w22, w22, #0x20
    sub w22, w22, #'x'
    cmp w22, #3
    b.hs 9f
    mov x0, x23
    bl jfloat
    cbnz w0, 9f
    fcmp s0, #0.0
    b.ne 1f
    mov w8, #1                      ; exactly 0: identity, and no rescale
    strb w8, [x20, #EL_RID]
    b 8f
1:  DEG
    bl sincos
    fneg s2, s0
    cmp w22, #1
    b.eq 2f
    b.hi 3f
    str s1, [x21, #16]              ; x: 1 0 0 / 0 c -s / 0 s c
    str s2, [x21, #20]
    str s0, [x21, #28]
    str s1, [x21, #32]
    b 6f
2:  str s1, [x21]                   ; y: c 0 s / 0 1 0 / -s 0 c
    str s0, [x21, #8]
    str s2, [x21, #24]
    str s1, [x21, #32]
    b 6f
3:  str s1, [x21]                   ; z: c -s 0 / s c 0 / 0 0 1
    str s2, [x21, #4]
    str s0, [x21, #12]
    str s1, [x21, #16]
    b 6f
    ; Euler angles
4:  mov w24, #0                     ; any key present
    movi d8, #0
    movi d9, #0
    movi d10, #0
.irp k, 0, 1, 2
    .if \k == 0
    JGET x19, "x"
    .elseif \k == 1
    JGET x19, "y"
    .else
    JGET x19, "z"
    .endif
    cbz x0, 5f
    mov w24, #1
    bl jfloat
    cbnz w0, 9f
    .if \k == 0
    fmov s8, s0
    .elseif \k == 1
    fmov s9, s0
    .else
    fmov s10, s0
    .endif
5:
.endr
    cbz w24, 9f
    fmov s0, s8
    DEG
    bl sincos
    stp s0, s1, [sp]                ; sx cx
    fmov s0, s9
    DEG
    bl sincos
    stp s0, s1, [sp, #8]            ; sy cy
    fmov s0, s10
    DEG
    bl sincos                       ; sz s0, cz s1
    ldp s2, s3, [sp]                ; sx cx
    ldp s4, s5, [sp, #8]            ; sy cy
    fmul s6, s1, s4                 ; czsy
    fmul s7, s0, s4                 ; szsy
    fneg s16, s0                    ; -sz
    fneg s17, s2                    ; -sx
    fmul s18, s1, s5                ; cz*cy
    str s18, [x21]
    fmul s18, s16, s3               ; -sz*cx + czsy*sx
    fmul s19, s6, s2
    fadd s18, s18, s19
    str s18, [x21, #4]
    fmul s18, s16, s17              ; -sz*-sx + czsy*cx
    fmul s19, s6, s3
    fadd s18, s18, s19
    str s18, [x21, #8]
    fmul s18, s0, s5                ; sz*cy
    str s18, [x21, #12]
    fmul s18, s1, s3                ; cz*cx + szsy*sx
    fmul s19, s7, s2
    fadd s18, s18, s19
    str s18, [x21, #16]
    fmul s18, s1, s17               ; cz*-sx + szsy*cx
    fmul s19, s7, s3
    fadd s18, s18, s19
    str s18, [x21, #20]
    fneg s18, s4                    ; -sy
    str s18, [x21, #24]
    fmul s18, s5, s2                ; cy*sx
    str s18, [x21, #28]
    fmul s18, s5, s3                ; cy*cx
    str s18, [x21, #32]
    ; rescale: each column divided by its largest component
6:  JGET x19, "rescale"
    mov w1, #0
    bl jbool
    cbz w0, 8f
    mov w9, #0
7:  add x10, x21, w9, uxtw #2
    ldr s0, [x10]
    ldr s1, [x10, #12]
    ldr s2, [x10, #24]
    fabs s3, s0
    fabs s4, s1
    fabs s5, s2
    fmax s3, s3, s4
    fmax s3, s3, s5
    fmov s4, #1.0
    fdiv s3, s4, s3
    fmul s0, s0, s3
    fmul s1, s1, s3
    fmul s2, s2, s3
    str s0, [x10]
    str s1, [x10, #12]
    str s2, [x10, #24]
    add w9, w9, #1
    cmp w9, #3
    b.lo 7b
8:  mov w0, #0
    LEAVE
9:  mov w0, #-1
    LEAVE

; turns(w0 degrees) -> w0 quarter turns 0..3, or -1 when it is not a multiple of 90. Clobbers w1-w3.
turns:
    mov w1, #360
    sdiv w2, w0, w1
    msub w0, w2, w1, w0
    cmp w0, #0
    add w2, w0, w1
    csel w0, w2, w0, lt
    mov w1, #90
    udiv w2, w0, w1
    msub w3, w2, w1, w0
    cmp w3, #0
    csinv w0, w2, wzr, eq
    ret

; el_face(x0 face JSON, x1 FC) -> w0 0 or -1 (Face::decode)
el_face:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w8, [x19, #JT]
    cmp w8, #J_OBJ
    b.ne 9f
    JGET x19, "texture"
    bl jstr
    cbz x0, 9f
    ldrb w8, [x0]
    cbz w8, 9f                      ; an empty lookup is an error when baking
    cmp w8, #'#'
    cinc x0, x0, eq
    str x0, [x20, #FC_TEX]
    mov w21, #-1
    JGET x19, "cullface"
    bl jstr
    cbz x0, 1f
    bl dirname                      ; an unknown name is no cull face
    mov w21, w0
1:  strb w21, [x20, #FC_CULL]
    JGET x19, "tintindex"
    mov w1, #-1
    bl jint
    str w0, [x20, #FC_TINT]
    JGET x19, "rotation"
    mov w1, #0
    bl jint
    bl turns
    tbnz w0, #31, 9f
    strb w0, [x20, #FC_ROT]
    JGET x19, "light_emission"
    mov w21, #-1
    cbz x0, 2f
    mov w1, #0
    bl jint
    cmp w0, #0
    csel w0, w0, wzr, ge
    mov w8, #15
    cmp w0, w8
    csel w21, w0, w8, le
2:  strb w21, [x20, #FC_EMIT]
    JGET x19, "uv"
    cbz x0, 3f
    add x1, x20, #FC_UV
    mov w2, #4
    bl jvec
    cbnz w0, 9f
    mov w8, #1
    strb w8, [x20, #FC_HASUV]
3:  mov w0, #0
    LEAVE
9:  mov w0, #-1
    LEAVE

; el_load(x0 element JSON, x1 EL) -> w0 0 or -1 (Element::decode)
el_load:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w8, [x19, #JT]
    cmp w8, #J_OBJ
    b.ne 9f
    JGET x19, "from"
    add x1, x20, #EL_FROM
    mov w2, #3
    bl jvec
    cbnz w0, 9f
    JGET x19, "to"
    add x1, x20, #EL_TO
    mov w2, #3
    bl jvec
    cbnz w0, 9f
    fmov s1, #-16.0
    MOV32 w8, 0x42000000            ; 32
    fmov s2, w8
    mov w9, #0
1:  ldr s0, [x20, w9, uxtw #2]
    fcmp s0, s1
    b.lt 9f
    fcmp s0, s2
    b.gt 9f
    add w9, w9, #1
    cmp w9, #6
    b.lo 1b
    JGET x19, "rotation"
    cbz x0, 2f
    mov x1, x20
    bl el_rot
    cbnz w0, 9f
2:  mov w21, #-1
    JGET x19, "shade_direction_override"
    cbz x0, 3f
    bl jstr
    cbz x0, 9f
    bl dirname
    tbnz w0, #31, 9f
    mov w21, w0
3:  strb w21, [x20, #EL_SHADE]
    JGET x19, "light_emission"
    mov w1, #0
    bl jint
    cmp w0, #15
    b.hi 9f
    strb w0, [x20, #EL_EMIT]
    JGET x19, "faces"
    cbz x0, 9f
    ldp w8, w22, [x0, #JT]
    cmp w8, #J_OBJ
    b.ne 9f
    cbz w22, 9f
    add x23, x0, #JSZ
4:  ldr x0, [x23, #JP]
    bl dirname
    tbnz w0, #31, 9f
    ldr w8, [x20, #EL_FMASK]
    mov w9, #1
    lsl w9, w9, w0
    orr w8, w8, w9
    str w8, [x20, #EL_FMASK]
    add x1, x20, #EL_FACES
    add x1, x1, x0, lsl #5
    add x0, x23, #JSZ
    ldr x23, [x0, #JN]
    bl el_face
    cbnz w0, 9f
    subs w22, w22, #1
    b.ne 4b
    mov w0, #0
    LEAVE
9:  mov w0, #-1
    LEAVE

; md_disp(x0 display JSON, x1 MD) -> w0 0 or -1 (ItemTransforms::decode)
md_disp:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w8, [x19, #JT]
    cmp w8, #J_OBJ
    b.ne 9f
    mov w21, #0
1:  ADR x8, t_ctx
    ldr x1, [x8, w21, uxtw #3]
    mov x0, x19
    bl jget
    cbz x0, 7f
    mov x22, x0
    add x23, x20, #MD_DISP
    ldr w8, [x22, #JT]
    mov w9, #1
    strb w9, [x23, w21, uxtw]
    cmp w8, #J_NULL
    b.eq 7f
    mov w9, #2
    strb w9, [x23, w21, uxtw]
    cmp w8, #J_OBJ
    b.ne 9f
    mov w8, #36
    add x23, x20, #MD_XF
    umaddl x23, w21, w8, x23
    fmov s0, #1.0
    stp s0, s0, [x23, #24]
    str s0, [x23, #32]
    JGET x22, "rotation"
    cbz x0, 2f
    mov x1, x23
    mov w2, #3
    bl jvec
    cbnz w0, 9f
2:  JGET x22, "translation"
    cbz x0, 3f
    add x1, x23, #12
    mov w2, #3
    bl jvec
    cbnz w0, 9f
    FK s1, 0x3d800000               ; 1/16, then clamped to 5
    fmov s2, #5.0
    fmov s3, #-5.0
.irp o, 12, 16, 20
    ldr s0, [x23, #\o]
    fmul s0, s0, s1
    fminnm s0, s0, s2
    fmaxnm s0, s0, s3
    str s0, [x23, #\o]
.endr
3:  JGET x22, "scale"
    cbz x0, 7f
    add x1, x23, #24
    mov w2, #3
    bl jvec
    cbnz w0, 9f
    fmov s2, #4.0
    fmov s3, #-4.0
.irp o, 24, 28, 32
    ldr s0, [x23, #\o]
    fminnm s0, s0, s2
    fmaxnm s0, s0, s3
    str s0, [x23, #\o]
.endr
7:  add w21, w21, #1
    cmp w21, #9
    b.lo 1b
    ; a missing left hand takes the right hand's
    mov w21, #0
8:  add x8, x20, #MD_DISP
    add x8, x8, x21
    ldrb w9, [x8]
    cbnz w9, 85f
    ldrb w9, [x8, #1]
    strb w9, [x8]
    mov w8, #36
    add x0, x20, #MD_XF
    umaddl x0, w21, w8, x0
    add x1, x0, #36
    mov x2, #36
    bl _memcpy
85: add w21, w21, #2
    cmp w21, #4
    b.lo 8b
    mov w0, #0
    LEAVE
9:  mov w0, #-1
    LEAVE

; md_decode(x0 MD, x1 JSON root) -> w0 0 or -1 (CuboidModel::decode; NeoForge loaders are not read)
md_decode:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w8, [x20, #JT]
    cmp w8, #J_OBJ
    b.ne 9f
    JGET x20, "parent"
    bl jstr
    cbz x0, 1f
    ldrb w8, [x0]
    cbz w8, 1f
    bl norm
    str x0, [x19, #MD_PARENT]
1:  JGET x20, "ambientocclusion"
    mov w1, #-1
    bl jbool
    str w0, [x19, #MD_AO]
    mov w21, #-1
    JGET x20, "gui_light"
    cbz x0, 2f
    bl jstr
    cbz x0, 9f
    mov x22, x0
    CSTR x1, "front"
    bl streq
    mov w21, w0
    cbnz w0, 2f
    mov x0, x22
    CSTR x1, "side"
    bl streq
    cbz w0, 9f
2:  str w21, [x19, #MD_GUIL]
    JGET x20, "textures"
    str x0, [x19, #MD_TEX]
    cbz x0, 3f
    ldr w8, [x0, #JT]
    cmp w8, #J_OBJ
    b.ne 9f
3:  mov w8, #-1
    str w8, [x19, #MD_NEL]
    JGET x20, "elements"
    cbz x0, 5f
    ldp w8, w22, [x0, #JT]
    cmp w8, #J_ARR
    b.ne 9f
    str w22, [x19, #MD_NEL]
    add x23, x0, #JSZ
    mov w8, #EL_SIZE
    umull x0, w22, w8
    bl talloc
    str x0, [x19, #MD_EL]
    mov x24, x0
4:  cbz w22, 5f
    mov x0, x23
    mov x1, x24
    bl el_load
    cbnz w0, 9f
    ldr x23, [x23, #JN]
    add x24, x24, #EL_SIZE
    sub w22, w22, #1
    b 4b
5:  JGET x20, "display"
    cbz x0, 6f
    mov x1, x19
    bl md_disp
    cbnz w0, 9f
6:  mov w8, #1
    str w8, [x19, #MD_STATE]
    mov w0, #0
    LEAVE
9:  mov w0, #-1
    LEAVE

; md_get(x0 name without minecraft:) -> x0 MD*, read on first use. A missing or broken file has the
; contents of builtin/missing (resolve.rs ModelLibrary).
md_get:
    ENTER 512
    mov x19, x0
    mov x1, x0
    ADR x0, h_model
    bl hm_get
    cbnz x0, 9f
    mov w0, #MD_SIZE
    bl talloc
    mov x20, x0
    str x19, [x20, #MD_NAME]
    ADR x0, h_model
    mov x1, x19
    mov x2, x20
    bl hm_put
    mov x0, x19
    CSTR x1, "builtin/missing"
    bl streq
    ADR x21, J_MISSING
    cbnz w0, 1f
    mov x0, x19
    CSTR x1, "builtin/generated"
    bl streq
    ADR x21, J_GENERATED
    str w0, [x20, #MD_ISGEN]
    cbnz w0, 1f
    mov x0, sp
    CSTR x1, "models/"
    mov x2, x19
    CSTR x3, ".json"
    bl mkpath
    bl jread
    b 2f
1:  mov x0, x21                     ; built in: the reader needs a writable copy
    bl _strlen
    mov x22, x0
    add x0, x0, #1
    bl talloc
    mov x23, x0
    mov x1, x21
    mov x2, x22
    bl _memcpy
    mov x1, x22
    bl jparse
2:  cbz x0, 3f
    mov x1, x0
    mov x0, x20
    bl md_decode
    cbz w0, 8f
3:  CSTR x0, "builtin/missing"
    bl md_get
    mov x1, x0
    mov x0, x20
    mov x2, #MD_SIZE
    bl _memcpy
    str x19, [x20, #MD_NAME]
    str xzr, [x20, #MD_RST]
    str wzr, [x20, #MD_STATE]
    str xzr, [x20, #MD_IM]
8:  mov x0, x20
9:  LEAVE

; md_resolve(x0 MD) -> x0 the model to use: itself with its chain resolved, or builtin/missing for a
; cyclic chain (resolve.rs resolve_chain). Chains longer than MAX_CHAIN count as cyclic.
md_resolve:
    ENTER
    mov x19, x0
    ldr w8, [x19, #MD_RST]
    cmp w8, #1
    b.eq 8f
    b.hi 7f
    mov w0, #MAX_CHAIN * 8
    bl talloc
    str x0, [x19, #MD_CH]
    mov x20, x0
    mov w21, #0
    mov x22, x19
    mov w23, #-1                    ; ambient occlusion
    mov w24, #-1                    ; gui light
    mov w25, #0                     ; geometry decided
1:  mov w8, #0                      ; seen before?
2:  cmp w8, w21
    b.hs 3f
    ldr x9, [x20, w8, uxtw #3]
    cmp x9, x22
    b.eq 6f
    add w8, w8, #1
    b 2b
3:  cmp w21, #MAX_CHAIN
    b.hs 6f
    str x22, [x20, w21, uxtw #3]
    add w21, w21, #1
    ldr w8, [x22, #MD_AO]           ; the leaf-most value wins
    cmn w23, #1
    csel w23, w8, w23, eq
    ldr w8, [x22, #MD_GUIL]
    cmn w24, #1
    csel w24, w8, w24, eq
    cbnz w25, 4f
    ldr w8, [x22, #MD_NEL]
    ldr w9, [x22, #MD_ISGEN]
    cbz w9, 35f
    mov w25, #1
    str w25, [x19, #MD_RGEN]
    b 4f
35: tbnz w8, #31, 4f
    mov w25, #1
4:  ldr w8, [x22, #MD_NEL]          ; the leaf-most elements, whatever `generated` says
    tbnz w8, #31, 5f
    ldr x9, [x19, #MD_GEO]
    cbnz x9, 5f
    str x22, [x19, #MD_GEO]
5:  ldr x0, [x22, #MD_PARENT]
    cbz x0, 55f
    bl md_get
    mov x22, x0
    b 1b
55: str w21, [x19, #MD_NCH]
    cmp w23, #0                     ; unset: on
    cset w23, ne
    cmp w24, #1                     ; unset: side
    cset w24, eq
    str w23, [x19, #MD_RAO]
    str w24, [x19, #MD_RGUI]
    mov w8, #1
    str w8, [x19, #MD_RST]
    b 8f
6:  mov w8, #2
    str w8, [x19, #MD_RST]
7:  CSTR x0, "builtin/missing"
    bl md_get
    bl md_resolve
    LEAVE
8:  mov x0, x19
    LEAVE

; md_tex(x0 resolved MD, x1 slot name without #) -> x0 sprite name or 0, w1 force_translucent
; References bind to the child's definitions. 64 steps without an end is a cycle: unresolved.
md_tex:
    ENTER
    ldr x19, [x0, #MD_CH]
    ldr w20, [x0, #MD_NCH]
    mov x21, x1
    mov w24, #64
1:  mov w22, #0
2:  cmp w22, w20
    b.hs 9f
    ldr x8, [x19, w22, uxtw #3]
    ldr x0, [x8, #MD_TEX]
    mov x1, x21
    bl jget
    add w22, w22, #1
    cbz x0, 2b
    mov x23, x0
    ldr w8, [x23, #JT]
    cmp w8, #J_STR
    b.ne 3f
    ldr x0, [x23, #JP]
    ldrb w8, [x0]
    cbz w8, 9f
    cmp w8, #'#'
    b.ne 4f
    add x21, x0, #1
    subs w24, w24, #1
    b.ne 1b
    b 9f
3:  JGET x23, "sprite"
    bl jstr
    cbz x0, 9f
    mov x22, x0
    JGET x23, "force_translucent"
    mov w1, #0
    bl jbool
    mov w24, w0
    mov x0, x22
    bl norm
    mov w1, w24
    LEAVE
4:  bl norm
    mov w1, #0
    LEAVE
9:  mov x0, #0
    mov w1, #0
    LEAVE

; ---------------------------------------------------------------- rotations
; af_mul(x0 out, x1 a, x2 b): r0*b0 + (r1*b1 + r2*b2) (bake/transform.rs Affine::mul)
af_mul:
    ldr w8, [x1, #AF_ID]
    cbnz w8, 3f
    ldr w8, [x2, #AF_ID]
    cbnz w8, 4f
    str xzr, [x0, #AF_ID]
    mov w9, #3
1:  ldp s0, s1, [x1], #8
    ldr s2, [x1], #4
    mov w10, #0
2:  add x11, x2, w10, uxtw #2
    ldr s3, [x11]
    ldr s4, [x11, #12]
    ldr s5, [x11, #24]
    fmul s3, s0, s3
    fmul s4, s1, s4
    fmul s5, s2, s5
    fadd s4, s4, s5
    fadd s3, s3, s4
    str s3, [x0], #4
    add w10, w10, #1
    cmp w10, #3
    b.lo 2b
    subs w9, w9, #1
    b.ne 1b
    ret
3:  mov x1, x2
4:  ldp q0, q1, [x1]
    ldr q2, [x1, #32]
    stp q0, q1, [x0]
    str q2, [x0, #32]
    ret

; af_inv(x0 out, x1 in): JOML's 3x3 inverse with its own products (Affine::inverse)
; a b c / d e f / g h i = s0..s8
.macro CO out, p, q, r, s           ; out = p*q - r*s
    fmul s16, \p, \q
    fmul s17, \r, \s
    fsub \out, s16, s17
.endm
af_inv:
    ldp s0, s1, [x1]
    ldp s2, s3, [x1, #8]
    ldp s4, s5, [x1, #16]
    ldp s6, s7, [x1, #24]
    ldr s18, [x1, #32]
    CO s19, s0, s4, s3, s1          ; ae - db
    CO s20, s6, s1, s0, s7          ; gb - ah
    CO s21, s3, s7, s6, s4          ; dh - ge
    fmul s22, s19, s18
    fmul s23, s20, s5
    fadd s22, s22, s23
    fmul s23, s21, s2
    fadd s22, s22, s23
    fmov s23, #1.0
    fdiv s22, s23, s22
.macro PUT o, v
    fmul s17, \v, s22
    str s17, [x0, #\o]
.endm
    CO s24, s4, s18, s7, s5         ; ei - hf
    PUT 0, s24
    CO s24, s7, s2, s1, s18         ; hc - bi
    PUT 4, s24
    CO s24, s1, s5, s4, s2          ; bf - ec
    PUT 8, s24
    CO s24, s5, s6, s18, s3         ; fg - id
    PUT 12, s24
    CO s24, s18, s0, s2, s6         ; ia - cg
    PUT 16, s24
    CO s24, s2, s3, s5, s0          ; cd - fa
    PUT 20, s24
    PUT 24, s21
    PUT 28, s20
    PUT 32, s19
    str xzr, [x0, #AF_ID]
    ret

; nearest(s0 x, s1 y, s2 z) -> w0 FACE_* (transform.rs nearest: strictly more than the smallest normal)
nearest:
    mov w0, #FACE_NORTH
    mov w1, #0x00800000
    fmov s3, w1
.macro NEAR v, face, neg
    .if \neg
    fneg s4, \v
    .else
    fmov s4, \v
    .endif
    fcmp s4, s3
    fcsel s3, s4, s3, gt
    mov w1, #\face
    csel w0, w1, w0, gt
.endm
    NEAR s1, FACE_DOWN, 1
    NEAR s1, FACE_UP, 0
    NEAR s2, FACE_NORTH, 1
    NEAR s2, FACE_SOUTH, 0
    NEAR s0, FACE_WEST, 1
    NEAR s0, FACE_EAST, 0
    ret

; af_ident(x0 AF): the identity, all flags set
af_ident:
    ENTER
    mov x19, x0
    mov x1, #AF_SIZE
    bl _bzero
    fmov s0, #1.0
    str s0, [x19]
    str s0, [x19, #16]
    str s0, [x19, #32]
    mov w8, #1
    stp w8, w8, [x19, #AF_ID]
    LEAVE

; orient_init: the 64 block state rotations with their uv-lock matrices (BlockModelTransform::new)
orient_init:
    ENTER 768
    ; [sp] face bases AF[6], #288 their inverses, #576 product, #624 second product, #672 i32 rows[9]
    mov w19, #0
1:  mov w8, #AF_SIZE
    umaddl x20, w19, w8, xzr
    add x21, sp, #288
    add x21, x21, x20
    add x20, sp, x20
    mov x0, x20
    bl af_ident
    mov x0, x21
    bl af_ident
    cmp w19, #FACE_SOUTH
    b.eq 5f
    ; half angle: down +90 up -90 about x; east +90 west -90 north 180 about y
    FK s0, F_PI2
    cmp w19, #FACE_NORTH
    b.ne 2f
    FK s0, F_PI
2:  cmp w19, #FACE_UP
    ccmp w19, #FACE_WEST, #4, ne
    b.ne 3f
    fneg s0, s0
3:  fmov s1, #0.5
    fmul s0, s0, s1
    bl sincos
    movi d2, #0                     ; quaternion x s4, y s5, z s6, w s7
    fmul s3, s2, s1
    fadd s4, s0, s3                 ; s + 0*c
    fmul s16, s2, s0
    fadd s5, s3, s16                ; 0*c + 0*s
    fsub s6, s3, s16
    fsub s7, s1, s16
    cmp w19, #FACE_NORTH
    b.lo 4f
    fmov s17, s4                    ; about y: x = 0*c - 0*s, y = s + 0*c, z = 0*s + 0*c
    fmov s4, s6
    fmov s5, s17
    fadd s6, s16, s3
4:  fmul s16, s4, s4                ; xx
    fmul s17, s5, s5                ; yy
    fmul s18, s6, s6                ; zz
    fmul s19, s7, s7                ; ww
    fmul s20, s4, s5
    fadd s20, s20, s20              ; xy
    fmul s21, s4, s6
    fadd s21, s21, s21              ; xz
    fmul s22, s5, s6
    fadd s22, s22, s22              ; yz
    fmul s23, s4, s7
    fadd s23, s23, s23              ; xw
    fmul s24, s5, s7
    fadd s24, s24, s24              ; yw
    fmul s25, s6, s7
    fadd s25, s25, s25              ; zw
    fadd s0, s19, s16               ; ww + xx - zz - yy
    fsub s0, s0, s18
    fsub s0, s0, s17
    fsub s1, s20, s25               ; -zw + xy
    fadd s2, s24, s21               ; yw + xz
    stp s0, s1, [x20]
    fadd s3, s20, s25               ; xy + zw
    stp s2, s3, [x20, #8]
    fsub s0, s17, s18               ; yy - zz + ww - xx
    fadd s0, s0, s19
    fsub s0, s0, s16
    fsub s1, s22, s23               ; yz - xw
    stp s0, s1, [x20, #16]
    fsub s0, s21, s24               ; xz - yw
    fadd s1, s22, s23               ; yz + xw
    stp s0, s1, [x20, #24]
    fsub s0, s18, s17               ; zz - yy - xx + ww
    fsub s0, s0, s16
    fadd s0, s0, s19
    str s0, [x20, #32]
    str xzr, [x20, #AF_ID]
    mov x0, x21
    mov x1, x20
    bl af_inv
5:  add w19, w19, #1
    cmp w19, #6
    b.lo 1b
    ; the rotations
    ADR x22, t_or
    mov w19, #0
6:  add x9, sp, #672                ; integer rows
    mov w8, #1
    stp w8, wzr, [x9]
    stp wzr, wzr, [x9, #8]
    stp w8, wzr, [x9, #16]
    stp wzr, wzr, [x9, #24]
    str w8, [x9, #32]
    mov w10, #0                     ; axis
7:  mov w11, #4                     ; its turns: x = bits 4-5, y = 2-3, z = 0-1
    sub w11, w11, w10, lsl #1
    lsr w11, w19, w11
    and w11, w11, #3
8:  cbz w11, 10f
    add w12, w10, #1                ; a = (axis+1)%3, b = (axis+2)%3
    cmp w12, #3
    csel w12, wzr, w12, eq
    add w13, w12, #1
    cmp w13, #3
    csel w13, wzr, w13, eq
    mov w14, #12
    umaddl x12, w12, w14, x9
    umaddl x13, w13, w14, x9
.irp o, 0, 4, 8                     ; rows[a], rows[b] = rows[b], -rows[a]
    ldr w15, [x12, #\o]
    ldr w16, [x13, #\o]
    neg w15, w15
    str w16, [x12, #\o]
    str w15, [x13, #\o]
.endr
    sub w11, w11, #1
    b 8b
10: add w10, w10, #1
    cmp w10, #3
    b.lo 7b
    mov w8, #0                      ; to floats; zeros become +0
11: ldr w10, [x9, w8, uxtw #2]
    scvtf s0, w10
    str s0, [x22, w8, uxtw #2]
    add w8, w8, #1
    cmp w8, #9
    b.lo 11b
    ldr w8, [x9]
    ldr w10, [x9, #16]
    ldr w11, [x9, #32]
    add w8, w8, w10
    add w8, w8, w11
    cmp w8, #3                      ; trace 3: the identity
    cset w8, eq
    stp w8, w8, [x22, #AF_ID]
    mov w20, #0
12: mov w8, #AF_SIZE                ; per face
    umull x23, w20, w8
    ldr w8, [x22, #AF_ID]
    cbz w8, 13f
    add x0, x22, #OR_INV
    add x0, x0, x23
    mov x24, x0
    mov x1, x22
    bl af_inv
    b 14f
13: add x0, sp, #576
    mov x1, x22
    add x2, sp, x23
    bl af_mul                       ; matrix * basis
    ldr s0, [sp, #576 + 8]
    ldr s1, [sp, #576 + 20]
    ldr s2, [sp, #576 + 32]
    bl nearest
    mov w8, #AF_SIZE
    add x1, sp, #288
    umaddl x1, w0, w8, x1
    add x0, sp, #624
    add x2, sp, #576
    bl af_mul
    add x24, x22, #OR_INV
    add x24, x24, x23
    mov x0, x24
    add x1, sp, #624
    bl af_inv
14: mov w8, #0                      ; equal to the identity by value?
    mov w10, #1
    fmov s2, #1.0
    movi d3, #0
15: ldr s0, [x24, w8, uxtw #2]
    tst w8, #3
    fcsel s1, s2, s3, eq            ; entries 0, 4, 8
    fcmp s0, s1
    csel w10, w10, wzr, eq
    add w8, w8, #1
    cmp w8, #9
    b.lo 15b
    str w10, [x24, #AF_NUM]
    ; where this direction goes: rows * unit vector
    ADR x9, t_unit
    add x9, x9, w20, uxtw #2
    ldrsb w10, [x9]
    ldrsb w11, [x9, #1]
    ldrsb w12, [x9, #2]
    scvtf s16, w10
    scvtf s17, w11
    scvtf s18, w12
.macro ROWV out, o
    ldr s20, [x22, #\o]
    ldr s21, [x22, #\o + 4]
    ldr s22, [x22, #\o + 8]
    fmul s20, s20, s16
    fmul s21, s21, s17
    fmul s22, s22, s18
    fadd s21, s21, s22
    fadd \out, s20, s21
.endm
    ROWV s0, 0
    ROWV s1, 12
    ROWV s2, 24
    bl nearest
    add x9, x22, #OR_DIR
    strb w0, [x9, w20, uxtw]
    add w20, w20, #1
    cmp w20, #6
    b.lo 12b
    add x22, x22, #OR_SIZE
    add w19, w19, #1
    cmp w19, #64
    b.lo 6b
    LEAVE

; ---------------------------------------------------------------- baking
; facing(x0 f32 pos[4][3]) -> w0 FACE_* closest to the normal of the first three corners, or -1
; (bake.rs facing). Clobbers w1, s0-s7, s16-s21.
facing:
    ldp s0, s1, [x0]
    ldr s2, [x0, #8]
    ldp s3, s4, [x0, #12]
    ldr s5, [x0, #20]
    ldp s6, s7, [x0, #24]
    ldr s16, [x0, #32]
    fsub s3, s3, s0                 ; a = v1 - v0
    fsub s4, s4, s1
    fsub s5, s5, s2
    fsub s6, s6, s0                 ; b = v2 - v0
    fsub s7, s7, s1
    fsub s16, s16, s2
    fmov s19, s16                   ; (CO uses s16 and s17)
    CO s0, s4, s19, s5, s7          ; n = a x b
    CO s1, s5, s6, s3, s19
    CO s2, s3, s7, s4, s6
    fmul s3, s0, s0
    fmul s4, s1, s1
    fmul s5, s2, s2
    fadd s4, s4, s5
    fadd s3, s3, s4
    fsqrt s3, s3
    fmov s4, #1.0
    fdiv s3, s4, s3
    fmul s0, s0, s3
    fmul s1, s1, s3
    fmul s2, s2, s3
    mov w1, #0x7f800000
    fmov s5, w1
.irp r, s0, s1, s2                  ; not finite: no facing
    fabs s4, \r
    fcmp s4, s5
    b.pl 9f
.endr
    movi d3, #0
    mov w0, #-1
    NEAR s1, FACE_DOWN, 1
    NEAR s1, FACE_UP, 0
    NEAR s2, FACE_NORTH, 1
    NEAR s2, FACE_SOUTH, 0
    NEAR s0, FACE_WEST, 1
    NEAR s0, FACE_EAST, 0
    ret
9:  mov w0, #-1
    ret

; corners(x0 out f32[4][3], x1 f32 from[3] then to[3] at x2, w3 direction). Clobbers x4-x9.
corners:
    ADR x4, t_corn
    mov w5, #12
    umaddl x4, w3, w5, x4
    mov w5, #0                      ; axis
    mov w6, #12
1:  ldrb w7, [x4], #1
    cmp w7, #0
    csel x8, x1, x2, eq
    ldr w9, [x8, w5, uxtw #2]
    str w9, [x0], #4
    add w5, w5, #1
    cmp w5, #3
    csel w5, wzr, w5, eq
    subs w6, w6, #1
    b.ne 1b
    ret

; out = r0*x + (r1*y + (r2*z + t)) for the row at [base, #o], x y z in s4 s5 s6. Clobbers s16-s18.
.macro ROWP out, base, o, t
    ldp s16, s17, [\base, #\o]
    ldr s18, [\base, #\o + 8]
    fmul s16, s16, s4
    fmul s17, s17, s5
    fmul s18, s18, s6
    fadd s18, s18, \t
    fadd s17, s17, s18
    fadd \out, s16, s17
.endm

; bake_geo(x0 EL, w1 direction, x2 OR, w3 uvlock, x4 QD) -> w0 0 or -1: everything of a quad but its
; texture (bake.rs bake_face)
bake_geo:
    ENTER 80
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov w22, w3
    mov x23, x4
    add x24, x19, #EL_FACES
    add x24, x24, x20, lsl #5
    mov x0, x23
    add x1, x19, #EL_FROM
    add x2, x19, #EL_TO
    mov w3, w20
    bl corners
    FK s7, 0x41800000               ; 16
    mov w8, #0
1:  ldr s0, [x23, w8, uxtw #2]
    fdiv s0, s0, s7
    str s0, [x23, w8, uxtw #2]
    add w8, w8, #1
    cmp w8, #12
    b.lo 1b
    movi d3, #0
    ldrb w8, [x19, #EL_ROT]
    cbz w8, 4f
    ; the element's own rotation about its origin
    ldrb w9, [x19, #EL_RID]
    add x10, x19, #EL_MAT
    ldp s20, s21, [x19, #EL_ORG]
    ldr s22, [x19, #EL_ORG + 8]
    mov x11, x23
    mov w8, #4
2:  ldp s4, s5, [x11]
    ldr s6, [x11, #8]
    fsub s4, s4, s20
    fsub s5, s5, s21
    fsub s6, s6, s22
    fmov s0, s4
    fmov s1, s5
    fmov s2, s6
    cbnz w9, 3f
    ROWP s0, x10, 0, s3
    ROWP s1, x10, 12, s3
    ROWP s2, x10, 24, s3
3:  fadd s0, s0, s20
    fadd s1, s1, s21
    fadd s2, s2, s22
    stp s0, s1, [x11], #8
    str s2, [x11], #4
    subs w8, w8, #1
    b.ne 2b
4:  ldr w8, [x21, #AF_ID]
    cbnz w8, 6f
    ; the block state's rotation about the middle of the block
    fmov s7, #0.5
    mov x11, x23
    mov w8, #4
5:  ldp s4, s5, [x11]
    ldr s6, [x11, #8]
    fsub s4, s4, s7
    fsub s5, s5, s7
    fsub s6, s6, s7
    ROWP s0, x21, 0, s3
    ROWP s1, x21, 12, s3
    ROWP s2, x21, 24, s3
    fadd s0, s0, s7
    fadd s1, s1, s7
    fadd s2, s2, s7
    stp s0, s1, [x11], #8
    str s2, [x11], #4
    subs w8, w8, #1
    b.ne 5b
6:  ; texture bounds in s8 u0, s9 v0, s10 u1, s11 v1
    ldrb w8, [x24, #FC_HASUV]
    cbz w8, 7f
    ldp s8, s9, [x24, #FC_UV]
    ldp s10, s11, [x24, #FC_UV + 8]
    b 8f
7:  ldp s0, s1, [x19, #EL_FROM]
    ldr s2, [x19, #EL_FROM + 8]
    ldp s4, s5, [x19, #EL_TO]
    ldr s6, [x19, #EL_TO + 8]
    FK s7, 0x41800000
    fsub s16, s7, s0                ; 16 - from
    fsub s17, s7, s1
    fsub s18, s7, s2
    fsub s19, s7, s4                ; 16 - to
    fsub s20, s7, s5
    fsub s21, s7, s6
.macro UVB a, b, c, d
    fmov s8, \a
    fmov s9, \b
    fmov s10, \c
    fmov s11, \d
    b 8f
.endm
    cmp w20, #FACE_UP
    b.eq 71f
    b.lo 70f
    cmp w20, #FACE_SOUTH
    b.eq 73f
    b.lo 72f
    cmp w20, #FACE_WEST
    b.eq 74f
    UVB s21, s20, s18, s17          ; east
70: UVB s0, s21, s4, s18
71: UVB s0, s2, s4, s6
72: UVB s19, s20, s16, s17
73: UVB s0, s20, s4, s17
74: UVB s2, s20, s6, s17
8:  FK s7, 0x41800000
    fdiv s8, s8, s7
    fdiv s9, s9, s7
    fdiv s10, s10, s7
    fdiv s11, s11, s7
    mov w8, #AF_SIZE
    add x12, x21, #OR_INV
    umaddl x12, w20, w8, x12
    ldr w13, [x12, #AF_NUM]
    cmp w22, #0
    csinc w13, w13, wzr, ne         ; without uv lock: leave them alone
    ldrb w14, [x24, #FC_ROT]
    fmov s7, #0.5
    movi d3, #0
    add x11, x23, #QD_UV
    mov w8, #0
81: add w9, w8, w14
    and w9, w9, #3
    cmp w9, #2
    fcsel s4, s8, s10, lo
    cmp w9, #0
    ccmp w9, #3, #4, ne
    fcsel s5, s9, s11, eq
    cbnz w13, 82f
    fsub s4, s4, s7
    fsub s5, s5, s7
    movi d6, #0
    ROWP s0, x12, 0, s3
    ROWP s1, x12, 12, s3
    fadd s4, s0, s7
    fadd s5, s1, s7
82: fadd s4, s3, s4                 ; -0 becomes 0
    fadd s5, s3, s5
    stp s4, s5, [x11], #8
    add w8, w8, #1
    cmp w8, #4
    b.lo 81b
    ; facing, then corners back into the canonical order of that side
    mov x0, x23
    bl facing
    mov w25, w0
    tbnz w0, #31, 95f
    ldrb w8, [x19, #EL_ROT]
    cbnz w8, 95f
    MOV32 w8, 0x4479c000            ; 999
    dup v0.4s, w8                   ; min
    fneg v1.4s, v0.4s               ; max
    mov x9, x23
    mov w8, #4
91: ldr d2, [x9], #8
    ld1 {v2.s}[2], [x9], #4
    fmin v0.4s, v0.4s, v2.4s
    fmax v1.4s, v1.4s, v2.4s
    subs w8, w8, #1
    b.ne 91b
    str q0, [sp, #48]
    str q1, [sp, #64]
    mov x0, sp
    add x1, sp, #48
    add x2, sp, #64
    mov w3, w25
    bl corners
    mov w8, #0                      ; expected corner
92: mov w9, w8
    mov w10, #12
    mov x12, sp
    umaddl x12, w8, w10, x12
    ldp s0, s1, [x12]
    ldr s2, [x12, #8]
93: umaddl x13, w9, w10, x23
    ldp s4, s5, [x13]
    ldr s6, [x13, #8]
    fcmp s0, s4
    fccmp s1, s5, #0, eq
    fccmp s2, s6, #0, eq
    b.eq 94f
    add w9, w9, #1
    cmp w9, #4
    b.lo 93b
    mov w0, #-1                     ; "cannot reorder model face"
    LEAVE
94: umaddl x14, w8, w10, x23        ; swap corners w8 and w9
    ldr d16, [x14]
    ldr s17, [x14, #8]
    ldr d18, [x13]
    ldr s19, [x13, #8]
    str d18, [x14]
    str s19, [x14, #8]
    str d16, [x13]
    str s17, [x13, #8]
    add x15, x23, #QD_UV
    ldr x11, [x15, w8, uxtw #3]
    ldr x12, [x15, w9, uxtw #3]
    str x12, [x15, w8, uxtw #3]
    str x11, [x15, w9, uxtw #3]
    add w8, w8, #1
    cmp w8, #4
    b.lo 92b
95: cmp w25, #0
    mov w8, #FACE_UP
    csel w25, w25, w8, ge
    strb w25, [x23, #QD_FACE]
    ldrb w8, [x19, #EL_SHADE]
    cmp w8, #255
    csel w8, w25, w8, eq
    strb w8, [x23, #QD_SHADE]
    ldrb w8, [x24, #FC_CULL]
    cmp w8, #255
    b.eq 96f
    add x9, x21, #OR_DIR
    ldrb w8, [x9, w8, uxtw]
96: strb w8, [x23, #QD_CULL]
    ldr w8, [x24, #FC_TINT]
    strb w8, [x23, #QD_TINT]
    ldrsb w8, [x24, #FC_EMIT]
    ldrb w9, [x19, #EL_EMIT]
    cmp w8, #0
    csel w8, w8, w9, ge
    strb w8, [x23, #QD_EMIT]
    mov w0, #0
    LEAVE

; region_opaque(x0 SP, x1 QD) -> w0 1 when every texel under the UVs' box is opaque in all frames
; (sprites.rs region_opaque; a frame that is not square is read as the square of its longer side)
region_opaque:
    ENTER
    ldr w8, [x0, #TI_FLAGS]
    tbnz w8, #0, 8f
    ldrh w19, [x0, #TI_W]
    ldrh w20, [x0, #TI_H]
    cmp w19, w20
    csel w21, w19, w20, hi          ; side
    ucvtf s7, w21
    add x9, x1, #QD_UV
    mov w10, #0                     ; axis
1:  ldr s0, [x9]
    ldr s1, [x9, #8]
    ldr s2, [x9, #16]
    ldr s3, [x9, #24]
    fmin s4, s0, s1
    fmin s4, s4, s2
    fmin s4, s4, s3
    fmax s5, s0, s1
    fmax s5, s5, s2
    fmax s5, s5, s3
    fmul s4, s4, s7
    fmul s5, s5, s7
    fcvtmu w11, s4                  ; floor and ceiling, below 0 becomes 0
    fcvtpu w12, s5
    cmp w11, w21
    csel w11, w11, w21, lo
    cmp w12, w21
    csel w12, w12, w21, lo
    cmp w11, w12
    b.hs 8f                         ; nothing under it
    cmp w10, #0
    csel w13, w19, w20, eq
    mul w11, w11, w13               ; from the square to the frame
    udiv w11, w11, w21
    sub w12, w12, #1
    mul w12, w12, w13
    udiv w12, w12, w21
    add w12, w12, #1
    cbnz w10, 2f
    mov w22, w11                    ; columns w22..w23
    mov w23, w12
    add x9, x9, #4
    mov w10, #1
    b 1b
2:  mov w24, w11                    ; rows w24..w25
    mov w25, w12
    ldr x26, [x0, #SP_PIX]
    ldp w27, w28, [x0, #SP_IW]
    mov w1, #0                      ; frame's top row in the image
3:  mov w2, #0                      ; its left column
4:  mov w3, w24
5:  add w4, w1, w3
    mul w4, w4, w27
    add w4, w4, w2
    mov w5, w22
6:  add w6, w4, w5
    add x6, x26, w6, uxtw #2
    ldrb w6, [x6, #3]
    cmp w6, #255
    b.ne 7f
    add w5, w5, #1
    cmp w5, w23
    b.lo 6b
    add w3, w3, #1
    cmp w3, w25
    b.lo 5b
    add w2, w2, w19
    cmp w2, w27
    b.lo 4b
    add w1, w1, w20
    cmp w1, w28
    b.lo 3b
8:  mov w0, #1
    LEAVE
7:  mov w0, #0
    LEAVE

; quad_tex(x0 QD, x1 SP, w2 force_translucent, w3 ambient occlusion): tile, render layer and shape flags
; (models/catalog.rs face_transparency, QuadShape::new)
quad_tex:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w3
    ldr w8, [x20, #SP_TILE]
    strh w8, [x19, #QD_TILE]
    mov w22, #RL_TRANS
    ldr w8, [x20, #TI_FLAGS]
    cbnz w2, 1f
    tbnz w8, #1, 1f
    mov x0, x20
    mov x1, x19
    bl region_opaque
    cmp w0, #0
    mov w22, #RL_OPAQUE
    mov w8, #RL_CUTOUT
    csel w22, w22, w8, ne
1:  strb w22, [x19, #QD_LAYER]
    ; bounds of the quad: v0 min, v1 max
    mov x9, x19
    ldr d0, [x9], #8
    ld1 {v0.s}[2], [x9], #4
    mov v1.16b, v0.16b
    mov w8, #3
2:  ldr d2, [x9], #8
    ld1 {v2.s}[2], [x9], #4
    fmin v0.4s, v0.4s, v2.4s
    fmax v1.4s, v1.4s, v2.4s
    subs w8, w8, #1
    b.ne 2b
    FK s16, 0x38d1b717              ; 1e-4
    FK s17, 0x3f7ff972              ; 0.9999
    mov s3, v0.s[1]                 ; s0 s3 s4 min, s1 s5 s6 max
    mov s4, v0.s[2]
    mov s5, v1.s[1]
    mov s6, v1.s[2]
    ldrb w10, [x19, #QD_FACE]
    ; s18 s19 = min and max on the face's axis, s20 s21 / s22 s23 on the two others
    cmp w10, #FACE_NORTH
    b.hs 3f
    fmov s18, s3
    fmov s19, s5
    fmov s20, s0
    fmov s21, s1
    fmov s22, s4
    fmov s23, s6
    b 5f
3:  cmp w10, #FACE_WEST
    b.hs 4f
    fmov s18, s4
    fmov s19, s6
    fmov s20, s0
    fmov s21, s1
    fmov s22, s3
    fmov s23, s5
    b 5f
4:  fmov s18, s0
    fmov s19, s1
    fmov s20, s3
    fmov s21, s5
    fmov s22, s4
    fmov s23, s6
5:  mov w9, #0
    fcmp s20, s16                   ; partial
    b.ge 6f
    fcmp s22, s16
    b.ge 6f
    fcmp s21, s17
    b.ls 6f
    fcmp s23, s17
    b.hi 7f
6:  orr w9, w9, #BQF_PARTIAL
7:  fcmp s18, s19
    b.ne 8f
    orr w9, w9, #BQF_FLAT
    fcmp s18, s16                   ; at the boundary: min for down, north, west, max for the others
    cset w11, mi
    fcmp s19, s17
    cset w12, gt
    tst w10, #1
    csel w11, w11, w12, eq
    orr w9, w9, w11, lsl #2         ; BQF_EDGE
8:  orr w9, w9, w21, lsl #1         ; BQF_AO
    ldrb w8, [x19, #QD_SHADE]
    cmp w8, #FACE_UP
    cset w11, ne
    orr w9, w9, w11                 ; BQF_SHADE
    orr w9, w9, w8, lsl #5
    strb w9, [x19, #QD_FLAGS]
    LEAVE

; bake(x0 resolved MD, w1 rotation 0..63, w2 uvlock, x3 QD out[], w4 room) -> w0 quads, or -1 for a
; model that cannot be baked (bake.rs bake_block_model)
bake:
    ENTER 16
    mov x19, x0
    mov w21, w2
    mov x22, x3
    mov w23, w4
    mov w24, #0                     ; quads
    ldr x8, [x19, #MD_GEO]
    cbz x8, 9f
    ldr x25, [x8, #MD_EL]
    ldr w26, [x8, #MD_NEL]
    mov w8, #OR_SIZE
    ADR x20, t_or
    umaddl x20, w1, w8, x20
1:  cbz w26, 9f
    ; an element that is flat on an axis has no faces across it
    mov w8, #0
    mov w9, #0
2:  add x10, x25, w9, uxtw #2
    ldr s0, [x10]
    ldr s1, [x10, #12]
    fcmp s0, s1
    cset w11, eq
    lsl w11, w11, w9
    orr w8, w8, w11
    add w9, w9, #1
    cmp w9, #3
    b.lo 2b
    ldr w28, [x25, #EL_FMASK]
    tst w8, #0b110                  ; flat y or z: no west, east
    and w9, w28, #0b001111
    csel w28, w28, w9, eq
    mov w10, #0b101
    tst w8, w10                     ; flat x or z: no down, up
    and w9, w28, #0b111100
    csel w28, w28, w9, eq
    tst w8, #0b011                  ; flat x or y: no north, south
    mov w10, #0b110011
    and w9, w28, w10
    csel w28, w28, w9, eq
    mov w27, #0
3:  lsr w8, w28, w27
    tbz w8, #0, 5f
    cmp w24, w23
    b.hs 8f
    mov x0, x25
    mov w1, w27
    mov x2, x20
    mov w3, w21
    mov x4, x22
    bl bake_geo
    cbnz w0, 8f
    add x8, x25, #EL_FACES
    add x8, x8, x27, lsl #5
    ldr x1, [x8, #FC_TEX]
    mov x0, x19
    bl md_tex
    str w1, [sp]
    cbnz x0, 4f
    ADR x0, s_missing
4:  bl sprite_get
    mov x1, x0
    mov x0, x22
    ldr w2, [sp]
    ldr w3, [x19, #MD_RAO]
    bl quad_tex
    add x22, x22, #QD_SIZE
    add w24, w24, #1
5:  add w27, w27, #1
    cmp w27, #6
    b.lo 3b
    add x25, x25, #EL_SIZE
    sub w26, w26, #1
    b 1b
8:  mov w0, #-1
    LEAVE
9:  mov w0, w24
    LEAVE

; to_bq(x0 QD in[], w1 count, w2 class) -> x0 BQ[]: the mesher's record. Class: bits 0-7 and 8-15 the
; tints of index 0 and 1, bit 16 = the state emits light (no smooth lighting).
to_bq:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w8, #BQ_SIZE
    umull x1, w20, w8
    ADR x0, a_bq                    ; its own arena: records stay 48 bytes apart and dense
    bl aalloc
    mov x22, x0
    mov x23, x0
    MOV32 w8, 0x43800000            ; 256
    dup v7.4s, w8
    MOV32 w8, 0x43000000            ; 128
    dup v6.4s, w8
1:  cbz w20, 9f
    ldp q0, q1, [x19]
    ldr q2, [x19, #32]
    fmul v0.4s, v0.4s, v7.4s
    fmul v1.4s, v1.4s, v7.4s
    fmul v2.4s, v2.4s, v7.4s
    fcvtas v0.4s, v0.4s
    fcvtas v1.4s, v1.4s
    fcvtas v2.4s, v2.4s
    sqxtn v0.4h, v0.4s
    sqxtn2 v0.8h, v1.4s
    sqxtn v2.4h, v2.4s
    str q0, [x23]
    str d2, [x23, #16]
    ldp q0, q1, [x19, #QD_UV]
    fmul v0.4s, v0.4s, v6.4s
    fmul v1.4s, v1.4s, v6.4s
    fcvtas v0.4s, v0.4s
    fcvtas v1.4s, v1.4s
    sqxtun v0.4h, v0.4s
    sqxtun2 v0.8h, v1.4s
    uqxtn v0.8b, v0.8h
    str d0, [x23, #BQ_UV]
    ldrb w8, [x19, #QD_FACE]
    strb w8, [x23, #BQ_FACE]
    ldrb w8, [x19, #QD_CULL]
    strb w8, [x23, #BQ_CULL]
    ldrb w8, [x19, #QD_LAYER]
    strb w8, [x23, #BQ_LAYER]
    ldrh w8, [x19, #QD_TILE]
    strh w8, [x23, #BQ_TILE]
    ldrb w8, [x19, #QD_EMIT]
    strb w8, [x23, #BQ_EMIT]
    ldrb w8, [x19, #QD_FLAGS]
    and w9, w8, #~BQF_AO
    tst w21, #0x10000
    csel w8, w9, w8, ne
    strb w8, [x23, #BQ_FLAGS]
    ldrsb w8, [x19, #QD_TINT]
    mov w9, #0
    cmp w8, #1
    b.hi 2f                         ; -1 or an index the block has no colour for
    lsl w8, w8, #3
    lsr w9, w21, w8
2:  strb w9, [x23, #BQ_TINT]
    add x19, x19, #QD_SIZE
    add x23, x23, #BQ_SIZE
    sub w20, w20, #1
    b 1b
9:  mov x0, x22
    LEAVE

; bake_cached(x0 model name, w1 rotation | uvlock << 6, w2 class) -> x0 BQ[], w1 count
bake_cached:
    ENTER
    mov w20, w1
    mov w21, w2
    bl md_get
    bl md_resolve
    mov x19, x0
    orr x22, x20, x21, lsl #8       ; second key
    mov x23, #0x9E37
    movk x23, #0x79B9, lsl #16
    mul x8, x22, x23
    eor x8, x8, x19, lsr #4
    mul x8, x8, x23
    lsr x8, x8, #20
    ADR x24, bc_tab
    ldr x24, [x24]
1:  and x8, x8, #(1 << BC_LOG) - 1
    add x25, x24, x8, lsl #5
    ldp x9, x10, [x25]
    cbz x9, 2f
    cmp x9, x19
    ccmp x10, x22, #0, eq
    b.eq 8f
    add x8, x8, #1
    b 1b
2:  ADR x9, bc_n
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    cmp w10, #(1 << BC_LOG) - (1 << (BC_LOG - 3))
    b.hs 9f
    ADR x26, qd_buf
    ldr x26, [x26]
    stp x19, x22, [x25]
    mov x0, x19
    and w1, w20, #63
    ubfx w2, w20, #6, #1
    mov x3, x26
    mov w4, #MAXQD
    bl bake
    tbz w0, #31, 4f
    CSTR x0, "builtin/missing"      ; a model that cannot be baked draws as the missing cube
    bl md_get
    bl md_resolve
    and w1, w20, #63
    ubfx w2, w20, #6, #1
    mov x3, x26
    mov w4, #MAXQD
    bl bake
4:  mov w27, w0
    str x27, [x25, #BC_N]
    mov x0, x26
    mov w1, w27
    mov w2, w21
    bl to_bq
    str x0, [x25, #BC_Q]
8:  ldp x0, x1, [x25, #BC_Q]
    LEAVE
9:  PANIC "model: too many baked models"

; model_particle(x0 name) -> w0 tile of the model's `particle` texture
model_particle:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl md_get
    bl md_resolve
    CSTR x1, "particle"
    bl md_tex
    cbnz x0, 1f
    ADR x0, s_missing
1:  bl sprite_get
    ldr w0, [x0, #SP_TILE]
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- block states
; x0 = pack string at offset \w
.macro PSTR r, w
    ADR x16, pk_str
    ldr x16, [x16]
    add \r, x16, \w, uxtw
.endm

; prop_find(x0 BK, x1 name, w2 name length) -> x0 PR* or 0
prop_find:
    ldr w3, [x0, #BK_PROP0]
    ldrh w4, [x0, #BK_NPROPS]
    ADR x5, pk_prop
    ldr x5, [x5]
    add x0, x5, w3, uxtw #4         ; PR_SIZE
1:  cbz w4, 9f
    ldr w6, [x0, #PR_NAME]
    PSTR x6, w6
    mov w7, #0
2:  cmp w7, w2
    b.hs 3f
    ldrb w8, [x6, w7, uxtw]
    ldrb w9, [x1, w7, uxtw]
    cmp w8, w9
    b.ne 4f
    add w7, w7, #1
    b 2b
3:  ldrb w8, [x6, w7, uxtw]
    cbz w8, 5f
4:  add x0, x0, #PR_SIZE
    sub w4, w4, #1
    b 1b
9:  mov x0, #0
5:  ret

; val_find(x0 PR, x1 text, w2 length) -> w0 value index or -1. The pack writes integers as Java prints
; them, so equal text is the only form accepted (a `01` or `+1`, which Java also reads, is not).
val_find:
    ldrh w4, [x0, #PR_NVALS]
    ldr w3, [x0, #PR_VAL0]
    ADR x5, pk_pval
    ldr x5, [x5]
    add x5, x5, w3, uxtw #2
    mov w0, #0
1:  cmp w0, w4
    b.hs 9f
    ldr w6, [x5, w0, uxtw #2]
    PSTR x6, w6
    mov w7, #0
2:  cmp w7, w2
    b.hs 3f
    ldrb w8, [x6, w7, uxtw]
    ldrb w9, [x1, w7, uxtw]
    cmp w8, w9
    b.ne 4f
    add w7, w7, #1
    b 2b
3:  ldrb w8, [x6, w7, uxtw]
    cbz w8, 5f
4:  add w0, w0, #1
    b 1b
9:  mov w0, #-1
5:  ret

; Compiled condition: {u32 kind, u32 n} then n entries of 16 bytes.
; kind 0: all of {u32 stride, u32 values, u64 allowed values}. kind 1 any, 2 all of {condition*, 0}.
; cond_new(x0 `when` JSON, x1 BK) -> x0 or 0 when it is malformed or names something unknown, which
; breaks the whole file (Condition::decode, BoundCondition::bind)
cond_new:
    ENTER 48
    mov x19, x0
    mov x20, x1
    ldp w8, w21, [x19, #JT]
    cmp w8, #J_OBJ
    b.ne 9f
    cbz w21, 9f
    cmp w21, #1
    b.ne 5f
    mov w22, #1
    JGET x19, "OR"
    cbnz x0, 1f
    mov w22, #2
    JGET x19, "AND"
    cbz x0, 5f
1:  ldp w8, w21, [x0, #JT]
    cmp w8, #J_ARR
    b.ne 5f
    add x23, x0, #JSZ
    lsl w0, w21, #4
    add w0, w0, #16
    bl talloc
    mov x24, x0
    stp w22, w21, [x24], #8
    mov x25, x0
2:  cbz w21, 3f
    mov x0, x23
    mov x1, x20
    bl cond_new
    cbz x0, 9f
    str x0, [x24], #16
    ldr x23, [x23, #JN]
    sub w21, w21, #1
    b 2b
3:  mov x0, x25
    LEAVE
5:  lsl w0, w21, #4                 ; properties
    add w0, w0, #16
    bl talloc
    mov x25, x0
    stp wzr, w21, [x0]
    add x24, x0, #8
    add x23, x19, #JSZ
6:  cbz w21, 3b
    ldr x1, [x23, #JP]
    ldr w2, [x23, #JL]
    mov x0, x20
    bl prop_find
    cbz x0, 9f
    mov x26, x0
    add x23, x23, #JSZ
    ldp w8, w27, [x23, #JT]         ; the value's text
    ldr x22, [x23, #JP]
    cmp w8, #J_TRUE
    b.eq 61f
    cmp w8, #J_FALSE
    b.eq 62f
    cmp w8, #J_NUM
    b.lo 9f
    cmp w8, #J_STR
    b.hi 9f
    b 63f
61: mov w27, #4
    b 63f
62: mov w27, #5
63: add x27, x22, w27, uxtw         ; end
    mov x28, #0                     ; allowed values
64: ldrb w8, [x22]                  ; one term: [!]value, separated by |
    cmp w8, #'!'
    cset w9, eq
    str w9, [sp]
    cinc x22, x22, eq
    mov x1, x22
65: cmp x22, x27
    b.hs 66f
    ldrb w8, [x22]
    cmp w8, #'|'
    b.eq 66f
    add x22, x22, #1
    b 65b
66: subs x2, x22, x1
    b.eq 9f
    mov x0, x26
    bl val_find
    tbnz w0, #31, 9f
    mov x8, #1
    lsl x8, x8, x0
    ldr w9, [sp]
    cmp w9, #0
    csinv x8, x8, x8, eq            ; negated: every other value
    orr x28, x28, x8
    cmp x22, x27
    b.hs 67f
    add x22, x22, #1
    cmp x22, x27
    b.hs 9f                         ; an empty last term
    b 64b
67: ldrh w8, [x26, #PR_STRIDE]
    ldrh w9, [x26, #PR_NVALS]
    cmp w9, #64
    b.hi 9f
    stp w8, w9, [x24]
    str x28, [x24, #8]
    add x24, x24, #16
    ldr x23, [x23, #JN]
    sub w21, w21, #1
    b 6b
9:  mov x0, #0
    LEAVE

; cond_key(x0 variant key text, x1 BK) -> x0 compiled condition or 0: the selector is skipped
; (bind.rs variant_predicate)
cond_key:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w0, #16 * 18
    bl talloc
    mov x21, x0
    add x22, x0, #8
    mov w23, #0
1:  mov x24, x19                    ; one clause: key=value
    mov x25, #0                     ; value
2:  ldrb w8, [x19]
    cbz w8, 3f
    cmp w8, #','
    b.eq 3f
    cmp w8, #'='
    b.ne 25f
    cbnz x25, 25f
    add x25, x19, #1
25: add x19, x19, #1
    b 2b
3:  sub x2, x25, #1
    cmp x25, #0
    csel x2, x19, x2, eq
    subs x2, x2, x24                ; key length
    b.eq 5f                         ; an empty key says nothing
    cbz x25, 9f
    mov x0, x20
    mov x1, x24
    bl prop_find
    cbz x0, 9f
    mov x26, x0
    mov x1, x25
    sub x2, x19, x25
    bl val_find
    tbnz w0, #31, 9f
    cmp w23, #16
    b.hs 9f
    mov x8, #1
    lsl x8, x8, x0
    ldrh w9, [x26, #PR_STRIDE]
    ldrh w10, [x26, #PR_NVALS]
    stp w9, w10, [x22]
    str x8, [x22, #8]
    add x22, x22, #16
    add w23, w23, #1
5:  ldrb w8, [x19], #1
    cbnz w8, 1b
    stp wzr, w23, [x21]
    mov x0, x21
    LEAVE
9:  mov x0, #0
    LEAVE

; cond_test(x0 condition, w1 state's index in its block) -> w0 0 or 1. Leaves x1 alone; clobbers x2-x7.
cond_test:
    ldp w2, w3, [x0], #8
    cbnz w2, 3f
1:  cbz w3, 2f
    ldp w4, w5, [x0]
    ldr x6, [x0, #8]
    add x0, x0, #16
    udiv w4, w1, w4
    udiv w7, w4, w5
    msub w4, w7, w5, w4
    lsr x6, x6, x4
    sub w3, w3, #1
    tbnz w6, #0, 1b
    mov w0, #0
    ret
2:  mov w0, #1
    ret
3:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    sub w2, w2, #1                  ; low word: 0 any, 1 all; high word: entries left
    orr x20, x2, x3, lsl #32
4:  lsr x3, x20, #32
    cbz w3, 5f
    mov x3, #1                      ; one entry less
    sub x20, x20, x3, lsl #32
    ldr x0, [x19], #16
    bl cond_test
    cmp w0, w20
    b.eq 4b                         ; any: go on at 0, all: go on at 1
    b 6f
5:  mov w0, w20
6:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; choice_ok(x0 `apply` or variant JSON) -> w0 1 when it decodes (VariantSet::decode)
choice_ok:
    ENTER
    mov x19, x0
    mov w20, #1
    ldp w8, w9, [x19, #JT]
    mov w23, #0
    cmp w8, #J_ARR
    b.ne 1f
    mov w20, w9
    cbz w9, 9f
    add x19, x19, #JSZ
    mov w23, #1
1:  ldr w8, [x19, #JT]
    cmp w8, #J_OBJ
    b.ne 9f
    JGETN x19, "model"
    bl jstr
    cbz x0, 9f
.irp k, x, y, z
    JGETN x19, "\k"
    mov w1, #0
    bl jint
    bl turns
    tbnz w0, #31, 9f
.endr
    cbz w23, 2f
    JGETN x19, "weight"
    mov w1, #1
    bl jint
    cmp w0, #0
    b.le 9f
2:  ldr x19, [x19, #JN]
    subs w20, w20, #1
    b.ne 1b
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

; choice_new(x0 SL, w1 class) -> x0 CH*, shared by the states of one block that look alike
choice_new:
    ENTER 16
    mov x19, x0
    mov w20, w1
    ldr x0, [x19, #SL_CHS]
1:  cbz x0, 2f
    ldr w8, [x0, #CH_CLASS]
    cmp w8, w20
    b.eq 9f
    ldr x0, [x0, #CH_NEXT]
    b 1b
2:  ldr x21, [x19, #SL_CHOICE]
    ldp w8, w22, [x21, #JT]
    mov w23, #1                     ; weighted
    add x9, x21, #JSZ
    cmp w8, #J_ARR
    csel x21, x9, x21, eq
    csel w23, w23, wzr, eq
    csinc w22, w22, wzr, eq
    lsl w0, w22, #4
    add w0, w0, #CH_E
    bl palloc
    mov x24, x0
    ldr x8, [x19, #SL_CHS]
    str x8, [x24, #CH_NEXT]
    str x24, [x19, #SL_CHS]
    str w20, [x24, #CH_CLASS]
    str w22, [x24, #CH_N]
    add x25, x24, #CH_E
    mov w26, #0                     ; running weight
3:  mov w27, #0
.irp k, x, y, z
    JGETN x21, "\k"
    mov w1, #0
    bl jint
    bl turns
    orr w27, w0, w27, lsl #2
.endr
    JGETN x21, "uvlock"
    mov w1, #0
    bl jbool
    orr w27, w27, w0, lsl #6
    JGETN x21, "weight"
    mov w1, #1
    bl jint
    add w26, w26, w0
    JGETN x21, "model"
    bl jstr
    bl norm
    mov x28, x0
    add x8, x24, #CH_E
    cmp x8, x25
    b.ne 4f
    bl model_particle
    str w0, [x24, #CH_PART]
4:  mov x0, x28
    mov w1, w27
    mov w2, w20
    bl bake_cached
    stp w26, w1, [x25]
    str x0, [x25, #8]
    add x25, x25, #16
    ldr x21, [x21, #JN]
    subs w22, w22, #1
    b.ne 3b
    cmp w23, #0
    csel w26, w26, wzr, ne
    str w26, [x24, #CH_TOTAL]
    mov x0, x24
9:  LEAVE

; block_bind(x0 BK): reads blockstates/<name>.json and fills the SR of each of the block's states
; (blockstate.rs, bind.rs, choice.rs CompiledChoices)
block_bind:
    ENTER 640
    ; [sp] path  #512 variants, #520 their count  #528 parts, #536 their count  #544 tint rule
    ; #552 jitter class  #560 bound[] u32: 0 none, else variant + 1  #568 failed
    ; #576 layer: each resource pack's file binds the states it has a variant for, the highest pack first, the jar's
    ; the rest  #584 done[] u8
    mov x19, x0
    ldr w8, [x19, #BK_NAME]
    PSTR x0, w8
    bl norm
    mov x20, x0
    ; tint rule of the block (mesher.rs, BlockColors.createDefault)
    ADR x21, t_tint
1:  ldr x1, [x21]
    cbz x1, 2f
    mov x0, x20
    bl streq
    cbnz w0, 2f
    add x21, x21, #16
    b 1b
2:  str x21, [sp, #544]
    ; jitter (horizon-items blocks.rs max_offset; the three SpeleothemBlocks by name)
    ADR x21, t_joff
    mov w22, #1
3:  ldr x1, [x21], #16
    cbz x1, 4f
    mov x0, x20
    bl streq
    cbz w0, 3b
    ldur w22, [x21, #-8]
4:  str w22, [sp, #552]
    ldr w0, [x19, #BK_COUNT]
    lsl x0, x0, #2
    bl talloc
    str x0, [sp, #560]
    ; read and compile
    mov x0, sp
    CSTR x1, "blockstates/"
    mov x2, x20
    CSTR x3, ".json"
    bl mkpath
    ldr w0, [x19, #BK_COUNT]
    bl talloc
    str x0, [sp, #584]
    mov x0, sp
    bl zlayers
    str w0, [sp, #576]
60: ldr w1, [sp, #576]
    sub w1, w1, #1
    str w1, [sp, #576]
.irp o, 512, 520, 528, 536, 568
    str xzr, [sp, #\o]
.endr
    mov x0, sp
    bl jlayer
    mov x20, x0
    cbz x0, 70f
    JGETN x20, "variants"
    mov x21, x0
    JGETN x20, "multipart"
    mov x22, x0
    orr x8, x21, x22
    cbz x8, 70f
    cbz x21, 6f
    ldp w8, w23, [x21, #JT]
    cmp w8, #J_OBJ
    b.ne 70f
    cbz w23, 70f
    mov w8, #SL_SIZE
    umull x0, w23, w8
    bl talloc
    mov x24, x0
    str x0, [sp, #512]
    str w23, [sp, #520]
    add x21, x21, #JSZ
5:  ldr x0, [x21, #JP]
    mov x1, x19
    bl cond_key
    str x0, [x24, #SL_CN]
    add x21, x21, #JSZ
    str x21, [x24, #SL_CHOICE]
    mov x0, x21
    bl choice_ok
    cbz w0, 70f
    ldr x21, [x21, #JN]
    add x24, x24, #SL_SIZE
    subs w23, w23, #1
    b.ne 5b
6:  cbz x22, 8f
    ldp w8, w23, [x22, #JT]
    cmp w8, #J_ARR
    b.ne 70f
    cbz w23, 70f
    mov w8, #SL_SIZE
    umull x0, w23, w8
    bl talloc
    mov x24, x0
    str x0, [sp, #528]
    str w23, [sp, #536]
    add x22, x22, #JSZ
7:  JGETN x22, "when"
    cbz x0, 71f
    mov x1, x19
    bl cond_new
    cbz x0, 70f
    str x0, [x24, #SL_CN]
71: JGETN x22, "apply"
    cbz x0, 70f
    str x0, [x24, #SL_CHOICE]
    bl choice_ok
    cbz w0, 70f
    ldr x22, [x22, #JN]
    add x24, x24, #SL_SIZE
    subs w23, w23, #1
    b.ne 7b
    b 8f
70: mov w8, #1                      ; nothing usable: every state is the missing model
    str w8, [sp, #568]
    b 20f
    ; variants claim states in document order; one that meets a claimed state takes it and stops
8:  ldr x21, [sp, #512]
    ldr w22, [sp, #520]
    ldr x23, [sp, #560]
    ldr w24, [x19, #BK_COUNT]
    mov w25, #0
9:  cmp w25, w22
    b.hs 20f
    ldr x26, [x21, #SL_CN]
    add x21, x21, #SL_SIZE
    add w25, w25, #1
    cbz x26, 9b
    mov w27, #0
10: cmp w27, w24
    b.hs 9b
    mov x0, x26
    mov w1, w27
    bl cond_test
    cbz w0, 11f
    ldr w8, [x23, w27, uxtw #2]
    str w25, [x23, w27, uxtw #2]
    cbnz w8, 9b
11: add w27, w27, #1
    b 10b
    ; each state
20: mov w20, #0
21: ldr w8, [x19, #BK_COUNT]
    cmp w20, w8
    b.hs 98f
    ldr x8, [sp, #584]
    ldrb w8, [x8, x20]
    cbnz w8, 41f
    ldr w8, [x19, #BK_FIRST]
    add w21, w8, w20                ; state id
    ADR x9, n_states
    ldr w9, [x9]
    cmp w21, w9
    b.hs 99f
    ADR x9, st_tab
    ldr x9, [x9]
    add x22, x9, w21, uxtw #4       ; SR
    ADR x9, pk_st
    ldr x9, [x9]
    mov w10, #ST_SIZE
    umaddl x23, w21, w10, x9        ; ST
    ; class: tints and light
    ldr x24, [sp, #544]
    ldrb w25, [x24, #8]
    ldrb w8, [x24, #9]
    orr w25, w25, w8, lsl #8
    ldrb w26, [x24, #10]
    cbz w26, 23f
    cmp w26, #2
    CSTR x1, "power"
    CSTR x8, "age"
    csel x1, x8, x1, eq
    mov w2, #5
    mov w8, #3
    csel w2, w8, w2, eq
    mov x0, x19
    bl prop_find
    cbz x0, 23f
    ldrh w8, [x0, #PR_STRIDE]
    ldrh w9, [x0, #PR_NVALS]
    udiv w8, w20, w8
    udiv w10, w8, w9
    msub w8, w10, w9, w8
    add w25, w25, w8
23: ldrb w8, [x23, #ST_LIGHT]
    cmp w8, #0
    cset w8, ne
    orr w25, w25, w8, lsl #16
    ldr w8, [x23, #ST_FLAGS]
    tst w8, #SF_OFFSET
    ldr w8, [sp, #552]
    csel w8, w8, wzr, ne
    strb w8, [x22, #SR_OFFC]
    ldr w8, [sp, #568]
    cbnz w8, 24f
    ldr x8, [sp, #560]
    ldr w8, [x8, w20, uxtw #2]
    cbz w8, 26f
    ldr x0, [sp, #512]
    mov w9, #SL_SIZE
    sub w8, w8, #1
    umaddl x0, w8, w9, x0
    b 25f
24: ldr w8, [sp, #576]              ; the layers below may know this state
    cbnz w8, 41f
    ADR x0, sl_missing
25: mov w1, w25
    bl choice_new
    mov w8, #1
    str x0, [x22, #SR_PTR]
    strh w8, [x22, #SR_N]
    strb w8, [x22, #SR_KIND]
    ldr w8, [x0, #CH_PART]
    strh w8, [x22, #SR_PART]
    b 40f
26: ldr x26, [sp, #528]
    cbz x26, 24b                    ; no selector for this state
    ldr w27, [sp, #536]
    ldr x0, [sp, #528]              ; the first part gives the particle, matching or not
    mov w1, w25
    bl choice_new
    ldr w8, [x0, #CH_PART]
    strh w8, [x22, #SR_PART]
    lsl w0, w27, #3
    bl talloc
    mov x28, x0                     ; matching choices
    mov w24, #0
    mov w23, #2                     ; kind; 3 once one is random
27: cbz w27, 30f
    ldr x0, [x26, #SL_CN]
    cbz x0, 28f
    mov w1, w20
    bl cond_test
    cbz w0, 29f
28: mov x0, x26
    mov w1, w25
    bl choice_new
    str x0, [x28, w24, uxtw #3]
    add w24, w24, #1
    ldr w8, [x0, #CH_TOTAL]
    cmp w8, #0
    mov w9, #3
    csel w23, w9, w23, ne
29: add x26, x26, #SL_SIZE
    sub w27, w27, #1
    b 27b
30: strh w24, [x22, #SR_N]
    strb w23, [x22, #SR_KIND]
    lsl w0, w24, #3
    bl palloc
    str x0, [x22, #SR_PTR]
    mov x1, x28
    lsl x2, x24, #3
    bl _memcpy
40: ldr x8, [sp, #584]
    mov w9, #1
    strb w9, [x8, x20]
    ADR x9, pk_st                   ; only RenderShape.MODEL draws here
    ldr x9, [x9]
    mov w10, #ST_SIZE
    umaddl x9, w21, w10, x9
    ldrb w8, [x9, #ST_RENDER]
    cbz w8, 41f
    strb wzr, [x22, #SR_KIND]
41: add w20, w20, #1
    b 21b
98: ldr w8, [sp, #576]
    cbz w8, 99f
    ldr x0, [sp, #560]
    ldr w1, [x19, #BK_COUNT]
    lsl x1, x1, #2
    bl _bzero
    b 60b
99: LEAVE

; ---------------------------------------------------------------- lookups. MT: no locks, no allocation
; xD = Mth.getSeed(x, y, z) (horizon-core random/positional.rs). \x is a w register, \y and \z signed x
; registers. Clobbers x16, x17.
.macro SEED d, x, y, z
    MOV32 w16, 3129871
    mul w16, \x, w16
    sxtw x16, w16
    MOV32 w17, 116129781
    mul x17, \z, x17
    eor x16, x16, x17
    eor x16, x16, \y
    mul \d, x16, x16
    MOV32 w17, 42317861
    mul \d, \d, x17
    add x17, x16, x16, lsl #1
    add x17, x17, x16, lsl #3       ; * 11
    add \d, \d, x17
    asr \d, \d, #16
.endm
.set RNG_MASK, 0xffffffffffff

; pick: adds the run of choice x13 to x9 (count w8, at most 16), drawing from the java.util.Random state
; x12 when it is weighted. x10 multiplier, x11 = 11. Clobbers x5-x7, x14, x16, x17. (choice.rs select,
; random.rs next_int_bound)
pick:
    ldr w14, [x13, #CH_TOTAL]
    add x5, x13, #CH_E
    cbz w14, 4f
    sub w17, w14, #1
1:  madd x12, x12, x10, x11
    and x12, x12, #RNG_MASK
    lsr x6, x12, #17                ; next(31)
    tst w14, w17
    b.ne 2f
    umull x6, w14, w6
    lsr x6, x6, #31
    b 3f
2:  udiv w7, w6, w14
    msub w7, w7, w14, w6
    sub w16, w6, w7
    add w16, w16, w17
    tbnz w16, #31, 1b               ; Java's rejection of the last, short interval
    mov w6, w7
3:  ldr w7, [x5]
    cmp w7, w6
    b.hi 4f
    add x5, x5, #16
    b 3b
4:  ldr w7, [x5, #4]
    cbz w7, 5f
    cmp w8, #16
    b.hs 5f
    ldr x6, [x5, #8]
    stp x6, x7, [x9], #16
    add w8, w8, #1
5:  ret

; _model_quads(w0 state, w1 x, w2 y, w3 z, x4 MQ *out) -> x0 runs
; catalog.rs collect, choice.rs collect, horizon-items blocks.rs column_offset
FN _model_quads
    stp xzr, xzr, [x4]              ; runs, flags, offset
    ADR x5, n_states
    ldr w5, [x5]
    cmp w0, w5
    b.hs 9f
    ADR x5, st_tab
    ldr x5, [x5]
    add x0, x5, w0, uxtw #4
    sxtw x2, w2
    sxtw x3, w3
    ldrb w6, [x0, #SR_OFFC]
    cbz w6, 2f
    SEED x5, w1, xzr, x3            ; plant jitter of this column
    ADR x7, t_jit
    add x7, x7, w6, uxtw #4
    ldp d4, d5, [x7]                ; horizontal limit, vertical size
    and w8, w5, #15
    ubfx w9, w5, #4, #4
    ubfx w10, w5, #8, #4
    ucvtf s0, w8
    ucvtf s1, w9
    ucvtf s2, w10
    fmov s3, #15.0
    fdiv s0, s0, s3
    fdiv s1, s1, s3
    fdiv s2, s2, s3
    fcvt d0, s0
    fcvt d1, s1
    fcvt d2, s2
    fmov d6, #0.5
    fmov d7, #1.0
    fneg d3, d4
    fsub d0, d0, d6
    fmul d0, d0, d6
    fmaxnm d0, d0, d3
    fminnm d0, d0, d4
    fsub d1, d1, d7
    fmul d1, d1, d5
    fsub d2, d2, d6
    fmul d2, d2, d6
    fmaxnm d2, d2, d3
    fminnm d2, d2, d4
    mov x8, #0x4070000000000000     ; 256
    fmov d3, x8
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    fcvtas w8, d0
    fcvtas w9, d1
    fcvtas w10, d2
    strh w8, [x4, #MQ_OFF]
    strh w9, [x4, #MQ_OFF + 2]
    strh w10, [x4, #MQ_OFF + 4]
2:  mov x15, x30
    add x9, x4, #MQ_RUN0
    mov w8, #0
    ldrb w6, [x0, #SR_KIND]
    ldr x13, [x0, #SR_PTR]
    cbz w6, 8f
    MOV64 x10, 0x5deece66d
    mov x11, #11
    cmp w6, #2
    b.hs 3f
    ldr w7, [x13, #CH_TOTAL]
    cbz w7, 22f
    SEED x12, w1, x2, x3
    eor x12, x12, x10
    and x12, x12, #RNG_MASK
22: bl pick
    b 8f
3:  b.eq 4f                         ; no weights: no seed needed
    SEED x12, w1, x2, x3            ; seed2 = nextLong() of the position's generator
    eor x12, x12, x10
    and x12, x12, #RNG_MASK
    madd x12, x12, x10, x11
    and x12, x12, #RNG_MASK
    lsr x5, x12, #16                ; next(32)
    madd x12, x12, x10, x11
    and x12, x12, #RNG_MASK
    lsr x6, x12, #16
    lsl x5, x5, #32
    add x5, x5, w6, sxtw
    eor x5, x5, x10
    and x2, x5, #RNG_MASK           ; every part starts from setSeed(seed2)
4:  mov x1, x13
    ldrh w3, [x0, #SR_N]
5:  cbz w3, 8f
    ldr x13, [x1], #8
    mov x12, x2
    bl pick
    sub w3, w3, #1
    b 5b
8:  str w8, [x4]
    mov w0, w8
    ret x15
9:  mov x0, #0
    ret

; _model_particle(w0 state) -> w0 tile id
FN _model_particle
    ADR x1, n_states
    ldr w1, [x1]
    cmp w0, w1
    b.hs 9f
    ADR x1, st_tab
    ldr x1, [x1]
    add x1, x1, w0, uxtw #4
    ldrh w0, [x1, #SR_PART]
    ret
9:  mov w0, #0
    ret

; _model_tint_rgb(w0 tint) -> w0 0xRRGGBB, -1 for a biome tint, white for none (mesher.rs block tints)
FN _model_tint_rgb
    cmp w0, #TINT_STEM + 7
    b.hi 9f
    cmp w0, #TINT_STEM
    b.hs 3f
    cmp w0, #TINT_REDSTONE
    b.hs 2f
    cmp w0, #TINT_LILYPAD
    b.hi 9f
    ADR x1, t_rgb
    ldr w0, [x1, w0, uxtw #2]
    ret
2:  and w0, w0, #15                 ; redstone wire by power
    scvtf s0, w0
    fmov s1, #15.0
    fdiv s0, s0, s1                 ; f
    FK s2, 0x3f19999a               ; 0.6
    FK s3, 0x3f333333               ; 0.7
    FK s4, 0x3e99999a               ; 0.3
    FK s5, 0x3ecccccd               ; 0.4
    fmov s6, #0.5
    FK s7, 0x437f0000               ; 255
    fmov s18, #1.0
    fmov s19, wzr
    cmp w0, #0
    fcsel s5, s4, s5, eq
    fmul s16, s0, s2
    fadd s16, s16, s5
    fmul s17, s0, s0
    fmul s1, s17, s3
    fsub s1, s1, s6
    fmul s4, s17, s2
    fsub s4, s4, s3
.irp r, s1, s4
    fmaxnm \r, \r, s19
    fminnm \r, \r, s18
.endr
    fmul s16, s16, s7
    fmul s1, s1, s7
    fmul s4, s4, s7
    fcvtzu w1, s16
    fcvtzu w2, s1
    fcvtzu w3, s4
    lsl w0, w1, #16
    orr w0, w0, w2, lsl #8
    orr w0, w0, w3
    ret
3:  and w0, w0, #7                  ; melon and pumpkin stem by age
    lsl w1, w0, #21                 ; age * 32 << 16
    mov w2, #255
    sub w2, w2, w0, lsl #3
    orr w1, w1, w2, lsl #8
    orr w0, w1, w0, lsl #2
    ret
9:  MOV32 w0, 0xffffff
    ret

; _model_tiles(u32 counts[3] or NULL) -> w0 total
FN _model_tiles
    ADR x1, tl_n
    ldp w2, w3, [x1]
    ldr w4, [x1, #8]
    cbz x0, 1f
    stp w2, w3, [x0]
    str w4, [x0, #8]
1:  add w0, w2, w3
    add w0, w0, w4
    ret

; tile_sp(w0 id) -> x0 SP* or 0. Clobbers x1-x3.
tile_sp:
    ubfx w1, w0, #14, #2
    and w2, w0, #0x3fff
    cmp w1, #3
    b.hs 9f
    ADR x3, tl_n
    ldr w3, [x3, w1, uxtw #2]
    cmp w2, w3
    b.hs 9f
    ADR x3, tl_sp
    add w2, w2, w1, lsl #11
    ldr x0, [x3, w2, uxtw #3]
    ret
9:  mov x0, #0
    ret

; _model_tile_info(w0 id) -> const TI*; the missing texture's for an unknown id
FN _model_tile_info
    mov x15, x30
    bl tile_sp
    cbnz x0, 1f
    bl tile_sp
1:  ret x15                         ; SP_INFO is first

; _model_tile_find(cstr name) -> w0 id or -1
FN _model_tile_find
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl norm
    mov x1, x0
    ADR x0, h_spr
    bl hm_find
    ldr x0, [x0, #8]
    mov w1, #-1
    cbz x0, 1f
    ldr w1, [x0, #SP_TILE]
1:  mov w0, w1
    ldp x29, x30, [sp], #16
    ret

; _model_tile_side(w0 array 0..2) -> w0 texels of a side of its tiles: 16, 16 and 64, with resource packs up to 256
FN _model_tile_side
    ADR x9, tl_side
    ldr w0, [x9, w0, uxtw #2]
    ret

; _model_tile_rgba(w0 array, u8 *out): every layer in order, animated ones at their first frame
FN _model_tile_rgba
    ENTER
    cmp w0, #3
    b.hs 9f
    mov w19, w0
    mov x20, x1
    mov w21, #0
    ADR x8, tl_n
    ldr w22, [x8, w0, uxtw #2]
    ADR x8, tl_side
    ldr w23, [x8, w0, uxtw #2]
1:  cmp w21, w22
    b.hs 9f
    orr w0, w21, w19, lsl #14
    mov x1, x20
    bl _model_tile_draw
    mul w8, w23, w23
    add x20, x20, w8, uxtw #2
    add w21, w21, #1
    b 1b
9:  LEAVE

; _model_tile_draw(w0 id, u8 *out): its picture, _model_tile_side of its array squared; the first frame. Any thread
FN _model_tile_draw
    ENTER
    mov x19, x1
    ubfx w9, w0, #14, #2
    ADR x10, tl_side
    ldr w20, [x10, w9, uxtw #2]
    bl tile_sp
    cbz x0, 9f
    ldr x8, [x0, #SP_ANIM]
    mov w1, #0
    cbz x8, 1f
    ldr w1, [x8, #AN_SEQ]
1:  mov w2, w1
    mov w3, #0
    mov w4, w20
    mov x5, x19
    bl tile_draw
9:  LEAVE

; _model_tile_mips(w0 id, MS *out): how its smaller levels are made (mip.inc). Any thread
FN _model_tile_mips
    ENTER
    mov x19, x1
    stp xzr, xzr, [x19]
    bl tile_sp
    cbz x0, 9f
    ldrh w9, [x0, #TI_W]
    ldrh w10, [x0, #TI_H]
    cmp w9, w10
    csel w9, w9, wzr, eq
    ldr w10, [x0, #TI_MIP]
    ldr w11, [x0, #TI_BIAS]
    stp w9, w10, [x19]
    ldr w12, [x0, #SP_HOLES]
    stp w11, w12, [x19, #8]
    ldr x0, [x0, #TI_NAME]          ; "item/..." of any name space
    mov x20, x0
    mov w1, #':'
    bl _strchr
    cmp x0, #0
    csinc x0, x20, x0, eq
    CSTR x1, "item/"
    mov x2, #5
    bl _strncmp
    cbnz w0, 9f
    orr w12, w12, #MSF_ITEM
    str w12, [x19, #MS_FLAGS]
9:  LEAVE

; _model_animate(w0 tick, fn, ctx) -> w0 updates; fn(ctx, w1 id, const u8 *rgba, w3 side) for each tile
; that changes at this tick (animation.rs sample; tick 0 draws all)
FN _model_animate
    ENTER 16
    mov w19, w0
    mov x20, x1
    mov x21, x2
    ADR x22, an_tab
    ADR x23, an_cnt
    ldr w23, [x23]
    mov w24, #0
1:  cbz w23, 9f
    ldr x25, [x22], #8
    sub w23, w23, #1
    ldp w8, w9, [x25, #AN_N]
    udiv w10, w19, w9
    msub w10, w10, w9, w19          ; time in the cycle
    add x11, x25, #AN_SEQ
    mov w12, #0
2:  add x13, x11, w12, uxtw #3
    ldp w1, w14, [x13]              ; frame, ticks
    cmp w10, w14
    b.lo 3f
    sub w10, w10, w14
    add w12, w12, #1
    b 2b
3:  add w15, w12, #1                ; next entry, and the one before
    cmp w15, w8
    csel w15, wzr, w15, eq
    lsl w15, w15, #1
    ldr w2, [x11, w15, uxtw #2]
    sub w15, w8, #1
    cmp w12, #0
    sub w16, w12, #1
    csel w15, w15, w16, eq
    lsl w15, w15, #1
    ldr w16, [x11, w15, uxtw #2]
    ldr w17, [x25, #AN_LERP]
    cbnz w17, 4f
    cbz w19, 4f
    cbnz w10, 1b
    cmp w16, w1
    b.eq 1b
4:  scvtf s0, w10                   ; thousandths into the frame
    scvtf s1, w14
    fdiv s0, s0, s1
    FK s1, 0x447a0000
    fmul s0, s0, s1
    fcvtzu w3, s0
    cmp w17, #0
    csel w3, wzr, w3, eq
    cmp w1, w2
    csel w3, wzr, w3, eq
    ldr x0, [x25, #AN_SP]
    ldr w26, [x0, #SP_TILE]
    lsr w8, w26, #14
    ADR x4, tl_side
    ldr w27, [x4, w8, uxtw #2]
    mov w4, w27
    ADR x5, an_ptr
    ldr x5, [x5]
    bl tile_draw
    mov x0, x21
    mov w1, w26
    ADR x2, an_ptr
    ldr x2, [x2]
    mov w3, w27
    blr x20
    add w24, w24, #1
    b 1b
9:  mov w0, w24
    LEAVE

; _model_bake(cstr model, w1 rotation, w2 uvlock, QD *out, w4 cap) -> w0 quads or -1. Tests only, needs
; _model_keep = 1 before init.
FN _model_bake
    ENTER
    mov w19, w1
    mov w20, w2
    mov x21, x3
    mov w22, w4
    ADR x8, a_tmp
    ldr x8, [x8]
    cbz x8, 9f
    bl norm
    bl pstr
    bl md_get
    bl md_resolve
    and w1, w19, #63
    and w2, w20, #1
    mov x3, x21
    mov w4, w22
    bl bake
    LEAVE
9:  mov w0, #-1
    LEAVE

; ---------------------------------------------------------------- start
; arena_drop(x0 arena, x1 size)
arena_drop:
    mov x2, x0
    ldr x0, [x2, #16]
    cbz x0, 1f
    stp xzr, xzr, [x2]
    str xzr, [x2, #16]
    b _munmap
1:  ret

; _model_init_zip(const u8 *zip, u64 length) -> w0 0 or -1. Needs an open pack. A second call replaces
; everything (tests, resource packs); nothing may be using the old tables then.
FN _model_init_zip
    ENTER
    mov x19, x0
    mov x20, x1
    bl sprites_free
    bl _rp_active
    ADR x9, packs
    str w0, [x9]
    ADR x9, n_big
    str wzr, [x9]
    ADR x9, mi_armed
    str w0, [x9]
    cbz w0, 1f
    ADR x0, mi_jmp
    bl __setjmp
    cbnz w0, 9f                     ; from model_panic
1:  mov x0, x19
    mov x1, x20
    bl init_zip
    ADR x9, mi_armed
    str wzr, [x9]
    LEAVE
9:  CSTR x0, "a resource pack is too much for the models\n"
    bl _rt_log
    mov w0, #-1
    LEAVE
init_zip:
    ENTER 32
    mov x19, x0
    mov x20, x1
    ADR x0, a_tmp
    MOV64 x1, TMP_SIZE
    bl arena_drop
    ADR x0, a_perm
    MOV64 x1, PERM_SIZE
    bl arena_drop
    ADR x0, a_bq
    MOV64 x1, PERM_SIZE
    bl arena_drop
    ADR x0, a_tmp
    MOV64 x1, TMP_SIZE
    bl arena_new
    ADR x0, a_perm
    MOV64 x1, PERM_SIZE
    bl arena_new
    ADR x0, a_bq
    MOV64 x1, PERM_SIZE
    bl arena_new
    ADR x8, tl_n
    stp xzr, xzr, [x8]
    ADR x8, an_cnt
    str xzr, [x8]
    ADR x8, bc_n
    str wzr, [x8]
    ADR x8, n_states
    str wzr, [x8]
    ; the pack's tables
    mov w0, #SEC_STRINGS
    mov x1, sp
    bl _pack_sec
    cbz x0, 9f
    ADR x8, pk_str
    str x0, [x8]
    mov w0, #SEC_PROPS
    mov x1, sp
    bl _pack_sec
    ADR x8, pk_prop
    str x0, [x8]
    mov w0, #SEC_PVALS
    mov x1, sp
    bl _pack_sec
    ADR x8, pk_pval
    str x0, [x8]
    mov w0, #SEC_STATES
    mov x1, sp
    bl _pack_sec
    cbz x0, 9f
    ADR x8, pk_st
    str x0, [x8]
    ldr x8, [sp]
    mov x9, #ST_SIZE
    udiv x21, x8, x9                ; states
    mov w0, #SEC_BLOCKS
    add x1, sp, #8
    bl _pack_sec
    cbz x0, 9f
    mov x22, x0
    ldr x8, [sp, #8]
    lsr x23, x8, #6                 ; BK_SIZE
    mov x0, x19
    mov x1, x20
    bl zopen
    cbnz w0, 9f
    ADR x0, h_model
    mov x1, #0x4000
    ADR x2, a_tmp
    bl hm_new
    bl orient_init
    mov x0, #BC_SIZE << BC_LOG
    bl talloc
    ADR x8, bc_tab
    str x0, [x8]
    MOV32 w0, (MAXQD * QD_SIZE)
    bl talloc
    ADR x8, qd_buf
    str x0, [x8]
    bl sprites_all
    lsl x0, x21, #4
    bl palloc
    ADR x8, st_tab
    str x0, [x8]
    ADR x8, n_states
    str w21, [x8]
    mov w0, #64                     ; what a state without a usable definition draws
    bl talloc
    ADR x1, J_NOSTATE
    mov x24, x0
    bl _strcpy
    mov x0, x24
    bl _strlen
    mov x1, x0
    mov x0, x24
    bl jparse
    ADR x8, sl_missing
    str x0, [x8, #SL_CHOICE]
    stp xzr, xzr, [x8, #SL_CN]
1:  cbz x23, 2f
    mov x0, x22
    bl block_bind
    add x22, x22, #BK_SIZE
    sub x23, x23, #1
    b 1b
2:  bl items_init
    ADR x8, _model_keep
    ldrb w8, [x8]
    cbnz w8, 3f
    ADR x0, a_tmp
    MOV64 x1, TMP_SIZE
    bl arena_drop
3:  mov w0, #0
    LEAVE
9:  mov w0, #-1
    LEAVE

; _model_init() -> w0 0 or -1: the same from the player's own jar, found and verified by assets.s
FN _model_init
    ENTER 16
    mov w22, #-1
    bl _assets_open
    cbnz w0, 9f
    bl _assets_jar
    mov w1, #0                      ; O_RDONLY
    bl _open
    tbnz w0, #31, 9f
    mov w19, w0
    mov x1, #0
    mov w2, #2                      ; SEEK_END
    bl _lseek
    mov x20, x0
    cmp x0, #0
    b.le 8f
    mov x0, #0
    mov x1, x20
    mov w2, #1                      ; PROT_READ
    mov w3, #2                      ; MAP_PRIVATE
    mov w4, w19
    mov x5, #0
    bl _mmap
    cmn x0, #1
    b.eq 8f
    mov x21, x0
    mov x1, x20
    bl _model_init_zip
    mov w22, w0
    mov x0, x21
    mov x1, x20
    bl _munmap
8:  mov w0, w19
    bl _close
9:  mov w0, w22
    LEAVE

; ITEMS-BEGIN
; ---------------------------------------------------------------- items
; IM: one baked item model
.set IM_Q, 0            ; QD*
.set IM_N, 8            ; u32
.set IM_LIGHT, 12       ; u8
.set IM_NFLAT, 13       ; u8
.set IM_PART, 14        ; u16
.set IM_FLAT, 16        ; u16[5]
.set IM_MAT, 32         ; f32[16] by display context, the tenth for `none`
.set IM_SIZE, 672
; IN: one node of an item definition
.set IN_T, 0            ; u32 IT0_*
.set IN_N, 4            ; u32 entries
.set IN_XF, 8           ; f32[16]* or 0
.set IN_A, 16           ; IM* or the node for `true`
.set IN_B, 24           ; fallback, or the node for `false`; 0 = the missing model
.set IN_P, 32           ; u32 property
.set IN_F, 36           ; f32 scale
.set IN_S, 40           ; cstr[3], or f32 period
.set IN_E, 64           ; 8-byte tints {u32 kind, ARGB}, node pointers, or 16-byte {key, node}
.set IT0_MISSING, 0
.set IT0_MODEL, 1
.set IT0_COMPOSITE, 2
.set IT0_COND, 3
.set IT0_SELECT, 4
.set IT0_RANGE, 5
.set IT0_SPECIAL, 6
.set IT0_EMPTY, 7
.set IT0_SELITEM, 8
.set IQF_SELITEM, 0x40000000    ; condition mask for "has a selected bundle item"
.set SEL_DISPLAY, 1
.set SEL_TRIM, 2
.set SEL_BSTATE, 3
.set SEL_DATE, 4
.set SEL_DIM, 5
.set SEL_CHARGE, 6
; IC: one evaluation
.set IC_OUT, 0
.set IC_Q, 8
.set IC_CAP, 16
.set IC_N, 20
.set IC_DISP, 24
.set IC_DEPTH, 28
.set IC_DATE, 32        ; char[8]
.set IC_SIZE, 48

; Matrices are f32[16], columns first, last row 0 0 0 1.
; m4_mul(x0 out, x1 a, x2 b): a * b (math.rs mulAffine). Its shortcuts for identities and translations
; only differ in the sign of zeros. out may be a or b. Clobbers v0-v7.
m4_mul:
    ldp q0, q1, [x1]
    ldp q2, q3, [x1, #32]
    ldp q4, q5, [x2]
    ldp q6, q7, [x2, #32]
.irp c, v4, v5, v6
    fmul v16.4s, v1.4s, \c\().s[1]
    fmul v17.4s, v2.4s, \c\().s[2]
    fadd v16.4s, v16.4s, v17.4s
    fmul v17.4s, v0.4s, \c\().s[0]
    fadd \c\().4s, v17.4s, v16.4s
.endr
    fmul v16.4s, v2.4s, v7.s[2]
    fadd v16.4s, v16.4s, v3.4s
    fmul v17.4s, v1.4s, v7.s[1]
    fadd v16.4s, v17.4s, v16.4s
    fmul v17.4s, v0.4s, v7.s[0]
    fadd v7.4s, v17.4s, v16.4s
    stp q4, q5, [x0]
    stp q6, q7, [x0, #32]
    ret

; m4_quat(x0 f32 out[16], s0 x, s1 y, s2 z, s3 w): columns 0..2 = the rotation (math.rs rotate)
m4_quat:
    fmul s4, s3, s3                 ; ww xx yy zz
    fmul s5, s0, s0
    fmul s6, s1, s1
    fmul s7, s2, s2
    fmul s16, s2, s3                ; zw xy xz yw yz xw, doubled
    fmul s17, s0, s1
    fmul s18, s0, s2
    fmul s19, s1, s3
    fmul s20, s1, s2
    fmul s21, s0, s3
.irp r, s16, s17, s18, s19, s20, s21
    fadd \r, \r, \r
.endr
    fadd s0, s4, s5
    fsub s0, s0, s7
    fsub s0, s0, s6
    fadd s1, s17, s16
    fsub s2, s18, s19
    stp s0, s1, [x0]
    str s2, [x0, #8]
    str wzr, [x0, #12]
    fsub s0, s17, s16
    fsub s1, s6, s7
    fadd s1, s1, s4
    fsub s1, s1, s5
    fadd s2, s20, s21
    stp s0, s1, [x0, #16]
    str s2, [x0, #24]
    str wzr, [x0, #28]
    fadd s0, s19, s18
    fsub s1, s20, s21
    fsub s2, s7, s6
    fsub s2, s2, s5
    fadd s2, s2, s4
    stp s0, s1, [x0, #32]
    str s2, [x0, #40]
    str wzr, [x0, #44]
    ret

; disp_mat(x0 f32 {rotation, translation, scale} or 0, w1 left hand, x2 out): the display transform
; (item_bake.rs item_transform_matrix)
disp_mat:
    ENTER 32
    mov x19, x0
    mov w20, w1
    mov x21, x2
    ADR x1, t_middle
    ldp q0, q1, [x1]
    ldp q2, q3, [x1, #32]
    stp q0, q1, [x21]
    stp q2, q3, [x21, #32]
    cbz x19, 9f
    mov w22, #0                     ; half angles: sines at [sp], cosines at [sp, #12]
1:  ldr s0, [x19, w22, uxtw #2]
    cmp w22, #0
    ccmp w20, #0, #4, ne
    b.eq 2f
    fneg s0, s0                     ; y and z of a left hand
2:  DEG
    fmov s1, #0.5
    fmul s0, s0, s1
    bl sincos
    mov x8, sp
    add x8, x8, w22, uxtw #2
    str s0, [x8]
    str s1, [x8, #12]
    add w22, w22, #1
    cmp w22, #3
    b.lo 1b
    ldp s16, s17, [sp]              ; sx sy sz
    ldr s18, [sp, #8]
    ldp s19, s20, [sp, #12]         ; cx cy cz
    ldr s21, [sp, #20]
    fmul s22, s20, s21              ; cycz
    fmul s23, s17, s18              ; sysz
    fmul s24, s17, s21              ; sycz
    fmul s25, s20, s18              ; cysz
    fmul s4, s16, s22
    fmul s5, s19, s23
    fadd s0, s4, s5
    fmul s4, s19, s24
    fmul s5, s16, s25
    fsub s1, s4, s5
    fmul s4, s19, s25
    fmul s5, s16, s24
    fadd s2, s4, s5
    fmul s4, s19, s22
    fmul s5, s16, s23
    fsub s3, s4, s5
    mov x0, x21
    bl m4_quat
    ldp q0, q1, [x21]               ; scale the columns
    ldr q2, [x21, #32]
    ldp s4, s5, [x19, #24]
    ldr s6, [x19, #32]
    fmul v0.4s, v0.4s, v4.s[0]
    fmul v1.4s, v1.4s, v5.s[0]
    fmul v2.4s, v2.4s, v6.s[0]
    stp q0, q1, [x21]
    str q2, [x21, #32]
    ldp s0, s1, [x19, #12]          ; translation; a left hand mirrors x
    ldr s2, [x19, #20]
    fneg s3, s0
    cmp w20, #0
    fcsel s0, s3, s0, ne
    stp s0, s1, [x21, #48]
    str s2, [x21, #56]
    mov x0, x21
    mov x1, x21
    ADR x2, t_middle
    bl m4_mul
9:  LEAVE

; quat_get(x0 JSON) -> w0 0 or -1, s0-s3: four numbers normalised (normalize_quaternion), or
; {angle, axis} (math.rs quaternion_from_axis_angle)
quat_get:
    cbz x0, 1f
    ldr w8, [x0, #JT]
    cmp w8, #J_OBJ
    b.eq quat_axis
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    add x1, sp, #16
    mov w2, #4
    bl jvec
    cbnz w0, 9f
    ldp s0, s1, [sp, #16]
    ldp s2, s3, [sp, #24]
    fmul s4, s2, s2
    fmul s5, s3, s3
    fadd s4, s4, s5
    fmul s5, s1, s1
    fadd s4, s5, s4
    fmul s5, s0, s0
    fadd s4, s5, s4
    fsqrt s4, s4
    fmov s5, #1.0
    fdiv s4, s5, s4
    fmul s0, s0, s4
    fmul s1, s1, s4
    fmul s2, s2, s4
    fmul s3, s3, s4
9:  ldp x29, x30, [sp], #32
    ret

quat_axis:
    ENTER 16
    mov x19, x0
    JGETN x19, "axis"
    mov x1, sp
    mov w2, #3
    bl jvec
    cbnz w0, 9f
    JGETN x19, "angle"
    cbz x0, 8f
    bl jfloat
    tbnz w0, #31, 9f
    FK s1, F_TAU
    str s0, [sp, #12]
    bl _fmodf
    ldr s1, [sp, #12]
    fcmp s1, #0.0
    b.pl 1f
    FK s1, F_TAU                    ; a negative angle: tau + angle % tau, wrapped again
    fadd s0, s1, s0
    bl _fmodf
1:  fmov s1, #0.5
    fmul s0, s0, s1
    bl sincos
    fmov s3, s1
    ldp s4, s1, [sp]
    ldr s2, [sp, #8]
    fmul s1, s1, s0
    fmul s2, s2, s0
    fmul s0, s4, s0
    mov w0, #0
    LEAVE
8:  mov w0, #-1
9:  LEAVE

; xform_new(x0 `transformation` JSON) -> x0 f32[16] or 0 (item_model.rs transformation)
xform_new:
    ENTER 96
    mov x19, x0
    mov w0, #64
    bl palloc
    mov x20, x0
    MOV32 w8, 0x3f800000
    str w8, [x20, #60]
    ldr w8, [x19, #JT]
    cmp w8, #J_ARR
    b.eq 5f
    JGETN x19, "translation"
    add x1, x20, #48
    mov w2, #3
    bl jvec
    cbnz w0, 9f
    JGETN x19, "left_rotation"
    bl quat_get
    cbnz w0, 9f
    mov x0, x20
    bl m4_quat
    JGETN x19, "scale"
    add x1, sp, #80
    mov w2, #3
    bl jvec
    cbnz w0, 9f
    ldp q0, q1, [x20]
    ldr q2, [x20, #32]
    ldp s4, s5, [sp, #80]
    ldr s6, [sp, #88]
    fmul v0.4s, v0.4s, v4.s[0]
    fmul v1.4s, v1.4s, v5.s[0]
    fmul v2.4s, v2.4s, v6.s[0]
    stp q0, q1, [x20]
    str q2, [x20, #32]
    JGETN x19, "right_rotation"
    bl quat_get
    cbnz w0, 9f
    mov x0, sp
    bl m4_quat
    ldp q0, q1, [x20]               ; rotateAffine adds from the left
    ldr q2, [x20, #32]
    mov x9, x20
    mov x10, sp
    mov w8, #3
3:  ldr q4, [x10], #16
    fmul v5.4s, v0.4s, v4.s[0]
    fmul v6.4s, v1.4s, v4.s[1]
    fadd v5.4s, v5.4s, v6.4s
    fmul v6.4s, v2.4s, v4.s[2]
    fadd v5.4s, v5.4s, v6.4s
    str q5, [x9], #16
    subs w8, w8, #1
    b.ne 3b
4:  mov x0, x20
    LEAVE
5:  mov x0, x19                     ; sixteen numbers, row by row
    mov x1, sp
    mov w2, #16
    bl jvec
    cbnz w0, 9f
    mov x8, sp
    ld4 {v0.4s, v1.4s, v2.4s, v3.4s}, [x8]
    stp q0, q1, [x20]
    stp q2, q3, [x20, #32]
    b 4b
9:  mov x0, #0
    LEAVE

; qsort callback over u64
cmp_u64:
    ldr x0, [x0]
    ldr x1, [x1]
    cmp x0, x1
    cset w0, hi
    csinv w0, w0, wzr, hs
    ret

; hole(x0 SP, w1 frame, w2 x, w3 y) -> w0 1 when that texel has alpha 0 or is outside. Clobbers x4-x9.
hole:
    ldrh w4, [x0, #TI_W]
    ldrh w5, [x0, #TI_H]
    cmp w2, w4
    ccmp w3, w5, #2, lo             ; negative coordinates are large unsigned ones
    b.hs 9f
    ldr w6, [x0, #SP_IW]
    udiv w7, w6, w4
    udiv w8, w1, w7
    msub w9, w8, w7, w1
    madd w9, w9, w4, w2             ; column in the image
    madd w8, w8, w5, w3
    madd w9, w8, w6, w9
    ldr x4, [x0, #SP_PIX]
    ldr w4, [x4, w9, uxtw #2]
    lsr w4, w4, #24
    cmp w4, #0
    cset w0, eq
    ret
9:  mov w0, #1
    ret

; flat_face(x0 EL with from, to and one face's FC_UV filled in, w1 direction, w2 tint index, x3 SP,
; w4 force_translucent, x5 QD) (bake.rs bake_flat_face)
flat_face:
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x3
    mov w22, w4
    mov x23, x5
    add x8, x19, #EL_FACES
    add x8, x8, w20, uxtw #4
    add x8, x8, w20, uxtw #4
    str w2, [x8, #FC_TINT]
    mov w9, #255
    strb wzr, [x8, #FC_ROT]
    strb w9, [x8, #FC_CULL]
    strb w9, [x8, #FC_EMIT]
    mov w9, #1
    strb w9, [x8, #FC_HASUV]
    ADR x2, t_or
    mov w3, #0
    mov x4, x23
    bl bake_geo
    mov x0, x23
    mov x1, x21
    mov w2, w22
    mov w3, #1
    bl quad_tex
    LEAVE

; im_flat(x0 resolved MD, x1 IM, x2 QD out) -> w0 quads: up to five sprite layers, each a front, a back
; and thin sides around its texels (item_bake.rs extrude_layer, side_faces)
.set FLAT_KEYS, 4096
im_flat:
    ENTER EL_SIZE + 64              ; [sp] EL, then #272 layer name, #280 key count, #288.. scales
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x0, sp
    mov x1, #EL_SIZE
    bl _bzero
    mov w8, #255
    strb w8, [sp, #EL_SHADE]
    mov w22, #0                     ; layer
    MOV32 w8, 0x6579616c            ; "laye"
    str w8, [sp, #272]
    mov w8, #0x3072                 ; "r0"
    str w8, [sp, #276]
1:  cmp w22, #5
    b.hs 9f
    add w8, w22, #'0'
    strb w8, [sp, #277]
    mov x0, x19
    add x1, sp, #272
    bl md_tex
    cbz x0, 9f
    mov w24, w1
    bl sprite_get
    mov x23, x0
    add x9, x20, #IM_FLAT
    ldr w8, [x23, #SP_TILE]
    strh w8, [x9, w22, uxtw #1]
    ; front and back
    FK s16, 0x41800000              ; 16
    FK s17, 0x40f051ec              ; 7.51
    FK s18, 0x4107d70a              ; 8.49
    movi d19, #0
    stp s19, s19, [sp, #EL_FROM]
    str s17, [sp, #EL_FROM + 8]
    stp s16, s16, [sp, #EL_TO]
    str s18, [sp, #EL_TO + 8]
    stp s19, s19, [sp, #EL_FACES + FACE_SOUTH * FC_SIZE + FC_UV]
    stp s16, s16, [sp, #EL_FACES + FACE_SOUTH * FC_SIZE + FC_UV + 8]
    stp s16, s19, [sp, #EL_FACES + FACE_NORTH * FC_SIZE + FC_UV]
    stp s19, s16, [sp, #EL_FACES + FACE_NORTH * FC_SIZE + FC_UV + 8]
.irp d, FACE_SOUTH, FACE_NORTH
    mov x0, sp
    mov w1, #\d
    mov w2, w22
    mov x3, x23
    mov w4, w24
    mov x5, x21
    bl flat_face
    add x21, x21, #QD_SIZE
.endr
    ; runs of edges: side, start x, start y, end x, end y in one sortable number
    mov w25, #0                     ; side: up, down, left, right
    mov w26, #0                     ; keys
2:  mov w27, #0                     ; frame
3:  mov w28, #0                     ; line
4:  mov w10, #-1                    ; start of the run
    mov w11, #0                     ; place along the line
    ldrh w12, [x23, #TI_W]
    ldrh w13, [x23, #TI_H]
    cmp w25, #2
    csel w14, w12, w13, lo          ; length of a line
    csel w15, w13, w12, lo          ; lines
    cmp w28, w15
    b.hs 8f
5:  cmp w11, w14
    b.hs 6f
    cmp w25, #2
    csel w2, w11, w28, lo
    csel w3, w28, w11, lo
    mov x0, x23
    mov w1, w27
    bl hole
    cbnz w0, 6f
    mov w8, #1                      ; the texel beside it: up y-1, down y+1, left x-1, right x+1
    tst w25, #1
    cneg w8, w8, eq
    cmp w25, #2
    csel w2, w11, w28, lo
    csel w3, w28, w11, lo
    add w9, w2, w8
    csel w2, w2, w9, lo
    add w9, w3, w8
    csel w3, w9, w3, lo
    mov x0, x23
    mov w1, w27
    bl hole
    cbz w0, 6f
    cmn w10, #1
    csel w10, w11, w10, eq
    b 7f
6:  cmn w10, #1
    b.eq 7f
    sub w8, w11, #1                 ; close the run
    cmp w25, #2
    csel w2, w10, w28, lo           ; start x, y, end x, y
    csel w3, w28, w10, lo
    csel w4, w8, w28, lo
    csel w5, w28, w8, lo
    orr x2, x3, x2, lsl #12
    orr x2, x4, x2, lsl #12
    orr x2, x5, x2, lsl #12
    orr x2, x2, x25, lsl #48
    cmp w26, #FLAT_KEYS
    b.hs 65f
    ADR x9, key_buf
    str x2, [x9, w26, uxtw #3]
    add w26, w26, #1
65: mov w10, #-1
7:  add w11, w11, #1
    cmp w11, w14
    b.ls 5b
    add w28, w28, #1
    b 4b
8:  add w27, w27, #1
    ldr w8, [x23, #SP_NF]
    cmp w27, w8
    b.lo 3b
    add w25, w25, #1
    cmp w25, #4
    b.lo 2b
    ADR x0, key_buf
    mov w1, w26
    mov w2, #8
    ADR x3, cmp_u64
    bl _qsort
    ; one face per different key
    FK s0, 0x41800000
    ldrh w8, [x23, #TI_W]
    ldrh w9, [x23, #TI_H]
    ucvtf s1, w8
    ucvtf s2, w9
    fdiv s8, s0, s1                 ; x scale
    fdiv s9, s0, s2                 ; y scale
    FK s1, 0x3a83126f               ; 0.001 per layer
    ucvtf s2, w22
    fmul s10, s1, s2                ; layer offset
    ADR x27, key_buf
    mov x28, #-1
75: cbz w26, 85f
    sub w26, w26, #1
    ldr x8, [x27], #8
    cmp x8, x28
    b.eq 75b
    mov x28, x8
    ADR x9, qd_buf
    ldr x9, [x9]
    sub x9, x21, x9
    MOV32 w10, ((MAXQD - 4) * QD_SIZE)
    cmp x9, x10
    b.hs 85f
    lsr x25, x8, #48                ; side
    ubfx x9, x8, #36, #12
    ubfx x10, x8, #24, #12
    ubfx x11, x8, #12, #12
    and w12, w8, #0xfff
    ucvtf s0, w9                    ; start x, y
    ucvtf s1, w10
    ucvtf s2, w11                   ; end x, y
    ucvtf s3, w12
    fmov s16, #1.0
    FK s17, 0x3c23d70a              ; 0.01
    fadd s4, s0, s17                ; u0
    fadd s6, s2, s16
    fsub s6, s6, s17                ; u1
    fadd s5, s1, s17                ; v0
    fadd s7, s3, s16
    fsub s7, s7, s17                ; v1
    cmp w25, #2
    b.lo 76f
    fmov s18, s5
    fmov s5, s7
    fmov s7, s18
76: fmul s4, s4, s8
    fmul s5, s5, s9
    fmul s6, s6, s8
    fmul s7, s7, s9
    ; the edge of the texel the face lies on
    movi d20, #0                    ; steps
    movi d21, #0
    cmp w25, #1
    b.hi 78f
    b.eq 77f
    fadd s2, s2, s16                ; up
    fmov s21, s16
    b 80f
77: fadd s2, s2, s16                ; down
    fadd s1, s1, s16
    fadd s3, s3, s16
    fneg s21, s16
    b 80f
78: cmp w25, #2
    fadd s3, s3, s16
    fmov s20, s16
    b.eq 80f                        ; left
    fadd s0, s0, s16                ; right
    fadd s2, s2, s16
    fneg s20, s16
80: fmul s0, s0, s8
    fmul s2, s2, s8
    fmul s1, s1, s9
    fmul s3, s3, s9
    fmul s20, s20, s10
    fmul s21, s21, s10
    fsub s0, s0, s20
    fsub s2, s2, s20
    fsub s1, s1, s21
    fsub s3, s3, s21
    FK s18, 0x41800000
    fsub s1, s18, s1
    fsub s3, s18, s3
    fmov s22, #7.5
    fsub s22, s22, s10              ; min z
    fmov s23, #8.5
    fadd s23, s23, s10              ; max z
    ; from and to by side; up: y start-start, down: y end-end, left: x start-start, right: x end-end
    cmp w25, #0
    fcsel s3, s1, s3, eq
    cmp w25, #1
    fcsel s1, s3, s1, eq
    cmp w25, #2
    fcsel s2, s0, s2, eq
    cmp w25, #3
    fcsel s0, s2, s0, eq
    stp s0, s1, [sp, #EL_FROM]
    str s22, [sp, #EL_FROM + 8]
    stp s2, s3, [sp, #EL_TO]
    str s23, [sp, #EL_TO + 8]
    ADR x9, t_sides
    ldrb w1, [x9, w25, uxtw]
    add x9, sp, #EL_FACES
    add x9, x9, x1, lsl #5
    stp s4, s5, [x9, #FC_UV]
    stp s6, s7, [x9, #FC_UV + 8]
    mov x0, sp
    mov w2, w22
    mov x3, x23
    mov w4, w24
    mov x5, x21
    bl flat_face
    add x21, x21, #QD_SIZE
    b 75b
85: add w22, w22, #1
    b 1b
9:  strb w22, [x20, #IM_NFLAT]
    ADR x8, qd_buf
    ldr x8, [x8]
    sub x8, x21, x8
    mov x9, #QD_SIZE
    udiv x0, x8, x9
    LEAVE

; im_get(x0 model name) -> x0 IM*, baked on first use (item_bake.rs bake_item_model)
im_get:
    ENTER
    bl norm
    bl md_get
    bl md_resolve
    mov x19, x0
    ldr x0, [x19, #MD_IM]
    cbnz x0, 9f
    mov w0, #IM_SIZE
    bl palloc
    mov x20, x0
    str x0, [x19, #MD_IM]
    ADR x21, qd_buf
    ldr x21, [x21]
    ldr w8, [x19, #MD_RGEN]
    cbz w8, 1f
    mov x0, x19
    mov x1, x20
    mov x2, x21
    bl im_flat
    mov w22, w0
    b 5f
1:  mov x0, x19
    mov w1, #0
    mov w2, #0
    mov x3, x21
    mov w4, #MAXQD
    bl bake
    mov w22, w0
    tbz w0, #31, 5f
    CSTR x0, "builtin/missing"      ; cannot be baked: the missing model
    bl im_get
    str x0, [x19, #MD_IM]
    LEAVE
5:  mov w8, #QD_SIZE
    umull x0, w22, w8
    bl palloc
    str x0, [x20, #IM_Q]
    str w22, [x20, #IM_N]
    mov x23, x0
    ldr w8, [x19, #MD_RGEN]
    cbz w8, 6f
    mov x1, x21
    mov w8, #QD_SIZE
    umull x2, w22, w8
    bl _memcpy
    b 8f
6:  ADR x24, t_cullord              ; quads without a cull face, then by cull face
    mov w25, #7
7:  ldrb w26, [x24], #1
    mov w27, w22
    mov x28, x21
71: cbz w27, 73f
    ldrb w8, [x28, #QD_CULL]
    cmp w8, w26
    b.ne 72f
    ldp q0, q1, [x28]
    ldp q2, q3, [x28, #32]
    ldp q4, q5, [x28, #64]
    stp q0, q1, [x23], #32
    stp q2, q3, [x23], #32
    stp q4, q5, [x23], #32
72: add x28, x28, #QD_SIZE
    sub w27, w27, #1
    b 71b
73: subs w25, w25, #1
    b.ne 7b
8:  ldr w8, [x19, #MD_RGUI]         ; 1 front
    eor w8, w8, #1
    strb w8, [x20, #IM_LIGHT]
    mov x0, x19
    CSTR x1, "particle"
    bl md_tex
    cbnz x0, 81f
    ADR x0, s_missing
81: bl sprite_get
    ldr w8, [x0, #SP_TILE]
    strh w8, [x20, #IM_PART]
    mov w24, #0                     ; display contexts, the last is `none`
82: mov x0, #0
    cmp w24, #9
    b.hs 85f
    mov w8, #0                      ; the leaf-most model that mentions it
    ldr w9, [x19, #MD_NCH]
    ldr x10, [x19, #MD_CH]
83: cmp w8, w9
    b.hs 85f
    ldr x11, [x10, w8, uxtw #3]
    add x12, x11, #MD_DISP
    ldrb w12, [x12, w24, uxtw]
    add w8, w8, #1
    cbz w12, 83b
    cmp w12, #2
    b.ne 85f
    mov w13, #36
    add x0, x11, #MD_XF
    umaddl x0, w24, w13, x0
85: cmp w24, #2
    ccmp w24, #0, #4, ne
    cset w1, eq                     ; third and first person left hand
    add x2, x20, #IM_MAT
    add x2, x2, w24, uxtw #4
    add x2, x2, w24, uxtw #4
    add x2, x2, w24, uxtw #4
    add x2, x2, w24, uxtw #4
    bl disp_mat
    add w24, w24, #1
    cmp w24, #10
    b.lo 82b
    mov x0, x20
9:  LEAVE

; kv_find(x0 table of {cstr, u64}, ends with 0, x1 name) -> x0 value or -1. Clobbers x1-x5.
kv_find:
    mov x15, x30
    mov x4, x0
    mov x5, x1
1:  ldr x0, [x4], #16
    cbz x0, 9f
    mov x1, x5
    bl streq
    cbz w0, 1b
    ldur x0, [x4, #-8]
    ret x15
9:  mov x0, #-1
    ret x15

; rgb_get(x0 JSON) -> w0 colour, w1 0 or -1: an int as it is, or three floats (item_model.rs rgb)
rgb_get:
    ENTER 16
    cbz x0, 9f
    ldr w8, [x0, #JT]
    cmp w8, #J_ARR
    b.eq 1f
    cmp w8, #J_NUM
    b.ne 9f
    mov w1, #0
    bl jint
    mov w1, #0
    LEAVE
1:  mov x1, sp
    mov w2, #3
    bl jvec
    cbnz w0, 9f
    mov w0, #0xff
    FK s1, 0x437f0000               ; 255
.irp o, 0, 4, 8
    ldr s0, [sp, #\o]
    fmul s0, s0, s1
    fcvtms w8, s0
    and w8, w8, #255
    orr w0, w8, w0, lsl #8
.endr
    mov w1, #0
    LEAVE
9:  mov w1, #-1
    LEAVE

; tint_new(x0 tint JSON, x1 out {u32 1 = IQ_COLOR replaces it, u32 ARGB}) -> w0 0 or -1
; (item_model.rs TintSource; Resolve::tint without components)
tint_new:
    ENTER 528
    mov x19, x0
    mov x20, x1
    JGETN x19, "type"
    bl jstr
    cbz x0, 9f
    bl norm
    mov x1, x0
    ADR x0, t_tints
    bl kv_find
    tbnz x0, #63, 9f
    mov w21, w0
    cmp w21, #4
    b.eq 3f
    ADR x1, s_default
    CSTR x8, "value"
    cmp w21, #0
    csel x1, x8, x1, eq
    mov x0, x19
    bl jgetn
    bl rgb_get
    cbnz w1, 9f
    cmp w21, #2                     ; dye and firework keep the default as it is
    b.eq 2f
    orr w0, w0, #0xff000000
2:  cmp w21, #2
    ccmp w21, #3, #4, ne
    cset w8, eq
    stp w8, w0, [x20]
    mov w0, #0
    LEAVE
3:  JGETN x19, "temperature"        ; grass: item_render.rs grass_color
    bl jfloat
    cbnz w0, 9f
    fmov s8, s0
    JGETN x19, "downfall"
    bl jfloat
    cbnz w0, 9f
    fcvt d9, s0
    fcvt d8, s8
    CSTR x0, "assets/minecraft/textures/colormap/grass.png"
    add x1, sp, #0
    add x2, sp, #4
    bl imgread
    mov w9, #0xff00ff
    mov x22, x0
    cbz x0, 4f
    ldp w10, w11, [sp]
    mul w10, w10, w11
    fmov d2, #1.0
    MOV64 x8, 0x406fe00000000000    ; 255
    fmov d3, x8
    fmul d4, d9, d8
    fsub d0, d2, d8
    fmul d0, d0, d3
    fsub d1, d2, d4
    fmul d1, d1, d3
    fcvtzs x12, d0
    fcvtzs x13, d1
    orr x12, x12, x13, lsl #8
    cmp x12, x10
    b.hs 4f
    ldr w9, [x22, x12, lsl #2]      ; ABGR
    rev w9, w9
    lsr w9, w9, #8
4:  orr w9, w9, #0xff000000
    stp wzr, w9, [x20]
    mov x0, x22
    bl _free
    mov w0, #0
    LEAVE
9:  mov w0, #-1
    LEAVE

; inode(x0 JSON) -> x0 IN* or 0 for a definition vanilla refuses (item_model.rs ItemModelNode::decode)
inode:
    ENTER 16
    cbz x0, 9f
    mov x19, x0
    JGETN x19, "type"
    bl jstr
    cbz x0, 9f
    bl norm
    mov x1, x0
    ADR x0, t_nodes
    bl kv_find
    tbnz x0, #63, 9f
    mov w20, w0
    mov x21, #0
    JGETN x19, "transformation"
    cbz x0, 1f
    bl xform_new
    cbz x0, 9f
    mov x21, x0
1:  ; entries of the node
    ADR x8, t_lists
    ldr x1, [x8, w20, uxtw #3]
    mov x22, #0
    mov w23, #0
    cbz x1, 2f
    mov x0, x19
    bl jgetn
    mov x22, x0
    cbz x0, 15f
    ldp w8, w23, [x22, #JT]
    cmp w8, #J_ARR
    b.ne 9f
    b 2f
15: cmp w20, #IT0_MODEL             ; only `tints` may be missing
    b.ne 9f
2:  mov w24, w23
    cmp w20, #IT0_SELECT
    b.ne 3f
    mov w24, #0                     ; a case may have several values
    add x25, x22, #JSZ
    mov w26, w23
21: cbz w26, 3f
    JGETN x25, "when"
    cbz x0, 9f
    ldp w8, w9, [x0, #JT]
    cmp w8, #J_ARR
    csinc w9, w9, wzr, eq
    add w24, w24, w9
    ldr x25, [x25, #JN]
    sub w26, w26, #1
    b 21b
3:  lsl w0, w24, #4
    add w0, w0, #IN_E
    bl palloc
    mov x28, x0
    stp w20, w24, [x28]
    str x21, [x28, #IN_XF]
    add x24, x28, #IN_E             ; next entry
    add x22, x22, #JSZ
    ADR x8, Ljt
    ldrsw x9, [x8, w20, uxtw #2]
    add x8, x8, x9
    br x8
.p2align 2
Ljt:.long Li_done - Ljt, Li_model - Ljt, Li_comp - Ljt, Li_cond - Ljt, Li_sel - Ljt, Li_range - Ljt
    .long Li_spec - Ljt, Li_done - Ljt, Li_done - Ljt

Li_model:
    JGETN x19, "model"
    bl jstr
    cbz x0, 9f
    bl im_get
    str x0, [x28, #IN_A]
1:  cbz w23, Li_done
    mov x0, x22
    mov x1, x24
    bl tint_new
    cbnz w0, 9f
    add x24, x24, #8
    ldr x22, [x22, #JN]
    sub w23, w23, #1
    b 1b
Li_comp:
1:  cbz w23, Li_done
    mov x0, x22
    bl inode
    cbz x0, 9f
    str x0, [x24], #8
    ldr x22, [x22, #JN]
    sub w23, w23, #1
    b 1b
Li_cond:
    ADR x0, t_conds
    bl iprop
    tbnz x0, #63, 9f
    str w0, [x28, #IN_P]
    JGETN x19, "on_true"
    bl inode
    cbz x0, 9f
    str x0, [x28, #IN_A]
    JGETN x19, "on_false"
    bl inode
    cbz x0, 9f
    str x0, [x28, #IN_B]
    b Li_done
Li_sel:
    cbz w23, 9f
    ADR x0, t_selects
    bl iprop
    tbnz x0, #63, 9f
    str w0, [x28, #IN_P]
1:  cbz w23, Li_fall
    JGETN x22, "model"
    bl inode
    cbz x0, 9f
    mov x25, x0
    JGETN x22, "when"
    ldp w8, w26, [x0, #JT]
    add x27, x0, #JSZ
    cmp w8, #J_ARR
    csel x27, x27, x0, eq
    csinc w26, w26, wzr, eq
2:  cbz w26, 3f
    mov x0, x27
    bl jstr
    cbz x0, 9f
    bl norm
    bl pstr
    stp x0, x25, [x24], #16
    ldr x27, [x27, #JN]
    sub w26, w26, #1
    b 2b
3:  ldr x22, [x22, #JN]
    sub w23, w23, #1
    b 1b
Li_range:
    ADR x0, t_ranges
    bl iprop
    tbnz x0, #63, 9f
    str w0, [x28, #IN_P]
    fmov s0, #1.0
    JGETN x19, "scale"
    cbz x0, 1f
    bl jfloat
    cbnz w0, 9f
1:  str s0, [x28, #IN_F]
    fmov s0, #1.0
    JGETN x19, "period"
    cbz x0, 2f
    bl jfloat
    cbnz w0, 9f
    fcmp s0, #0.0
    b.ls 9f
2:  str s0, [x28, #IN_S]
    JGETN x19, "remaining"
    mov w1, #0
    bl jbool
    ldr w8, [x28, #IN_P]
    cmp w8, #IQ_USETICKS
    ccmp w0, #1, #0, eq
    b.ne 3f
    mov w8, #0x100                  ; what is left of the use instead
    str w8, [x28, #IN_P]
3:  cbz w23, Li_fall
    JGETN x22, "model"
    bl inode
    cbz x0, 9f
    mov x25, x0
    JGETN x22, "threshold"
    bl jfloat
    cbnz w0, 9f
    ; insert in ascending order, after equal ones
    mov x9, x24
    add x10, x28, #IN_E
4:  cmp x9, x10
    b.ls 5f
    ldur s1, [x9, #-16]
    fcmp s1, s0
    b.le 5f
    ldp x11, x12, [x9, #-16]
    stp x11, x12, [x9], #-16
    b 4b
5:  fmov w8, s0
    stp x8, x25, [x9]
    add x24, x24, #16
    ldr x22, [x22, #JN]
    sub w23, w23, #1
    b 3b
Li_fall:
    JGETN x19, "fallback"
    cbz x0, Li_done
    bl inode
    cbz x0, 9f
    str x0, [x28, #IN_B]
    b Li_done
Li_spec:
    JGETN x19, "base"
    bl jstr
    cbz x0, 9f
    bl im_get
    str x0, [x28, #IN_A]
    JGETN x19, "model"
    mov x25, x0
    JGETN x25, "type"
    bl jstr
    cbz x0, 9f
    bl norm
    bl pstr
    str x0, [x28, #IN_S]
.irp k, texture, kind, color
    JGETN x25, "\k"
    bl jstr
    cbnz x0, 1f
.endr
    b 2f
1:  bl norm
    bl pstr
    str x0, [x28, #IN_S + 8]
2:  JGETN x25, "pose"
    bl jstr
    cbz x0, Li_done
    bl pstr
    str x0, [x28, #IN_S + 16]
Li_done:
    mov x0, x28
    LEAVE
9:  mov x0, #0
    LEAVE

; iprop(x0 table; inode's x19 JSON) -> x0 value of its `property` or -1
iprop:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    JGETN x19, "property"
    bl jstr
    cbz x0, 9f
    bl norm
    mov x1, x0
    ldr x0, [sp, #16]
    bl kv_find
    ldp x29, x30, [sp], #32
    ret
9:  mov x0, #-1
    ldp x29, x30, [sp], #32
    ret

; items_init: every item's definition. The default `item_model` component is the item's own name.
items_init:
    ENTER 528
    CSTR x0, "builtin/missing"
    bl im_get
    ADR x8, im_missing
    str x0, [x8]
    mov w0, #SEC_ITEMS
    add x1, sp, #512
    bl _pack_sec
    cbz x0, 9f
    mov x19, x0
    ldr x8, [sp, #512]
    lsr x20, x8, #6                 ; IT_SIZE
    lsl x0, x20, #3
    bl palloc
    mov x21, x0
    ADR x8, it_tab
    str x0, [x8]
    ADR x8, it_n
    str w20, [x8]
1:  cbz x20, 9f
    ldr w8, [x19, #IT_NAME]
    PSTR x0, w8
    bl norm
    mov x22, x0
    CSTR x1, "air"
    bl streq
    cbnz w0, 3f                     ; no layers at all
    mov x0, sp
    CSTR x1, "items/"
    mov x2, x22
    CSTR x3, ".json"
    bl mkpath
    bl jread
    CSTR x1, "model"
    bl jgetn
    bl inode
    cbnz x0, 2f
    ADR x0, in_missing
2:  str x0, [x21]
3:  add x21, x21, #8
    add x19, x19, #IT_SIZE
    sub x20, x20, #1
    b 1b
9:  LEAVE

; _model_item(w0 item, w1 display, const IQ *q or NULL, IL *out, w4 cap) -> w0 layers (item_model.rs
; append_layers, item_bake.rs layer_matrix). MT.
FN _model_item
    ENTER IC_SIZE
    mov w19, w0
    mov w20, w1
    ADR x8, iq_plain
    cmp x2, #0
    csel x2, x8, x2, eq
    stp x3, x2, [sp]
    stp w4, wzr, [sp, #IC_CAP]
    cmp w20, #9
    mov w8, #9
    csel w8, w20, w8, ls
    stp w8, wzr, [sp, #IC_DISP]
    ldr w8, [x2, #IQ_DATE]          ; "MM-dd"
    mov w9, #100
    udiv w10, w8, w9
    msub w11, w10, w9, w8
    mov w9, #10
    udiv w12, w10, w9
    msub w10, w12, w9, w10
    udiv w13, w11, w9
    msub w11, w13, w9, w11
    add w12, w12, #'0'
    strb w12, [sp, #IC_DATE]
    add w10, w10, #'0'
    strb w10, [sp, #IC_DATE + 1]
    mov w8, #'-'
    strb w8, [sp, #IC_DATE + 2]
    add w13, w13, #'0'
    strb w13, [sp, #IC_DATE + 3]
    add w11, w11, #'0'
    strb w11, [sp, #IC_DATE + 4]
    strb wzr, [sp, #IC_DATE + 5]
    mov w0, w19
    mov x1, sp
    bl item_eval
    ldr w0, [sp, #IC_N]
    LEAVE

; item_eval(w0 item, x1 IC)
item_eval:
    ADR x8, it_n
    ldr w8, [x8]
    cmp w0, w8
    b.hs 9f
    ADR x8, it_tab
    ldr x8, [x8]
    ldr x0, [x8, w0, uxtw #3]
    mov x2, x1
    ADR x1, t_ident
    cbnz x0, node_eval
9:  ret

; node_eval(x0 IN, x1 f32 parent[16], x2 IC): adds the layers of one node (Resolve::node)
node_eval:
    ENTER 64
    mov x19, x0
    mov x20, x1
    mov x21, x2
    ldr x2, [x19, #IN_XF]
    cbz x2, 1f
    mov x0, sp
    bl m4_mul
    mov x20, sp
1:  ldr x22, [x21, #IC_Q]
    ldp w8, w23, [x19]
    add x24, x19, #IN_E
    cmp w8, #IT0_COMPOSITE
    b.eq 20f
    cmp w8, #IT0_COND
    b.eq 30f
    cmp w8, #IT0_SELECT
    b.eq 40f
    cmp w8, #IT0_RANGE
    b.eq 50f
    cmp w8, #IT0_EMPTY
    b.eq 99f
    cmp w8, #IT0_SELITEM
    b.eq 80f
    ; ---- a layer: model, special or missing
    ldp w9, w10, [x21, #IC_CAP]
    cmp w10, w9
    b.hs 99f
    add w11, w10, #1
    str w11, [x21, #IC_N]
    ldr x25, [x21, #IC_OUT]
    mov w11, #IL_SIZE
    umaddl x25, w10, w11, x25
    ldr x26, [x19, #IN_A]
    cmp w8, #IT0_MISSING
    b.ne 2f
    ADR x26, im_missing
    ldr x26, [x26]
2:  mov w9, #1                      ; missing
    cmp w8, #IT0_MODEL
    csel w9, wzr, w9, eq
    mov w10, #2
    cmp w8, #IT0_SPECIAL
    csel w9, w10, w9, eq
    ldr x11, [x26, #IM_Q]
    ldr w12, [x26, #IM_N]
    csel x11, xzr, x11, eq
    csel w12, wzr, w12, eq
    str x11, [x25, #IL_QUADS]
    stp w12, w9, [x25, #IL_COUNT]
    ldrb w11, [x26, #IM_LIGHT]
    strb w11, [x25, #IL_LIGHT]
    ldrb w11, [x26, #IM_NFLAT]
    strb w11, [x25, #IL_NFLAT]
    ldrh w11, [x26, #IM_PART]
    strh w11, [x25, #IL_PARTICLE]
    ldr x11, [x26, #IM_FLAT]
    str x11, [x25, #IL_FLAT]
    ldrh w11, [x26, #IM_FLAT + 8]
    str w11, [x25, #IL_FLAT + 8]
    ldp x11, x12, [x19, #IN_S]
    ldr x13, [x19, #IN_S + 16]
    cmp w9, #2
    csel x11, x11, xzr, eq
    csel x12, x12, xzr, eq
    csel x13, x13, xzr, eq
    stp x11, x12, [x25, #IL_SPECIAL]
    str x13, [x25, #IL_SPARG2]
    str xzr, [x25, #IL_SPARG2 + 8]
    movi v0.16b, #255
    stp q0, q0, [x25, #IL_TINTS]
    cmp w8, #IT0_MODEL
    b.ne 5f
    ldr w12, [x22, #IQ_COLOR]
    orr w13, w12, #0xff000000
    mov w9, #0
    add x14, x25, #IL_TINTS
3:  cmp w9, w23
    b.hs 5f
    cmp w9, #8
    b.hs 5f
    ldp w10, w11, [x24], #8
    cbz w10, 4f
    cmp w12, #0
    csel w11, w13, w11, ne
4:  str w11, [x14, w9, uxtw #2]
    add w9, w9, #1
    b 3b
5:  add x0, x25, #IL_MAT
    ldr w8, [x21, #IC_DISP]
    add x1, x26, #IM_MAT
    lsl w8, w8, #6
    add x1, x1, x8
    mov x2, x20
    bl m4_mul
    LEAVE
    ; ---- composite
20: cbz w23, 99f
    ldr x0, [x24], #8
    mov x1, x20
    mov x2, x21
    bl node_eval
    sub w23, w23, #1
    b 20b
    ; ---- condition
30: ldr w8, [x19, #IN_P]
    ldr w9, [x22, #IQ_FLAGS]
    ldr w10, [x22, #IQ_SELITEM]
    and w9, w9, #0xffff
    cmp w10, #0
    mov w10, #IQF_SELITEM
    csel w10, w10, wzr, ne
    orr w9, w9, w10
    ldp x0, x10, [x19, #IN_A]
    tst w9, w8
    csel x0, x0, x10, ne
    b 90f
    ; ---- select
40: bl select_value
    mov x25, x0
    ldr x0, [x19, #IN_B]
    cbz x25, 90f
41: cbz w23, 42f
    ldp x0, x26, [x24], #16
    mov x1, x25
    bl streq
    mov w8, w0
    mov x0, x26
    cbnz w8, 90f
    sub w23, w23, #1
    b 41b
42: ldr x0, [x19, #IN_B]
    b 90f
    ; ---- range dispatch
50: ldr w8, [x19, #IN_P]
    movi d0, #0
    cbz w8, 53f
    cmp w8, #0x100
    b.eq 51f
    ldr s0, [x22, x8]
    cmp w8, #IQ_USECYCLE
    b.ne 53f
    ldr s1, [x19, #IN_S]            ; ticks left, modulo the period
    bl _fmodf
    b 53f
51: ldr s0, [x22, #IQ_USECYCLE]
53: ldr s1, [x19, #IN_F]
    fmul s0, s0, s1
    ldr x0, [x19, #IN_B]
    fcmp s0, s0
    b.vs 90f                        ; NaN takes the fallback
54: cbz w23, 90f
    ldr s1, [x24]
    fcmp s1, s0
    b.gt 90f
    ldr x0, [x24, #8]
    add x24, x24, #16
    sub w23, w23, #1
    b 54b
    ; ---- the item a bundle shows
80: ldr w0, [x22, #IQ_SELITEM]
    ldr w8, [x21, #IC_DEPTH]
    cbz w0, 99f
    cbnz w8, 99f
    mov w8, #1
    str w8, [x21, #IC_DEPTH]
    ADR x8, iq_plain
    str x8, [x21, #IC_Q]
    mov x1, x21
    bl item_eval
    str x22, [x21, #IC_Q]
    str wzr, [x21, #IC_DEPTH]
    LEAVE
90: ADR x8, in_missing
    cmp x0, #0
    csel x0, x8, x0, eq
    mov x1, x20
    mov x2, x21
    bl node_eval
99: LEAVE

; select_value(node_eval's x19 IN, x21 IC, x22 IQ) -> x0 cstr or 0 (Resolve::select_value). Clobbers
; x1-x3, x8, x9.
select_value:
    ldr w8, [x19, #IN_P]
    cmp w8, #SEL_DISPLAY
    b.eq 1f
    cmp w8, #SEL_TRIM
    b.eq 2f
    cmp w8, #SEL_BSTATE
    b.eq 3f
    cmp w8, #SEL_DATE
    b.eq 4f
    cmp w8, #SEL_DIM
    b.eq 5f
    cmp w8, #SEL_CHARGE
    b.eq 6f
0:  mov x0, #0
    ret
1:  ldr w8, [x21, #IC_DISP]
    ADR x9, t_ctx
    CSTR x0, "none"
    cmp w8, #9
    b.hs 7f
    ldr x0, [x9, w8, uxtw #3]
7:  ret
2:  ldr x0, [x22, #IQ_TRIM]
    cbz x0, 0b
    b norm
3:  ldr x0, [x22, #IQ_BSTATE]
    ret
4:  add x0, x21, #IC_DATE
    ret
5:  ldr w8, [x22, #IQ_DIM]
    ADR x9, iq_plain                ; no level known
    cmp x22, x9
    b.eq 0b
    cmp w8, #3
    b.hs 0b
    ADR x9, t_dims
    ldr x0, [x9, w8, uxtw #3]
    ret
6:  ldr w8, [x22, #IQ_CHARGE]
    cmp w8, #3
    b.hs 0b
    ADR x9, t_charge
    ldr x0, [x9, w8, uxtw #3]
    ret

.section __TEXT,__const
.p2align 4
t_middle:   .float 1,0,0,0, 0,1,0,0, 0,0,1,0, -0.5,-0.5,-0.5,1
t_ident:    .float 1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1
iq_plain:   .space IQ_SIZE
s_default:  .asciz "default"
t_sides:    .byte FACE_UP, FACE_DOWN, FACE_EAST, FACE_WEST
t_cullord:  .byte 255, FACE_NORTH, FACE_SOUTH, FACE_EAST, FACE_WEST, FACE_UP, FACE_DOWN
.macro KV s, v
.section __TEXT,__cstring,cstring_literals
Lkv\@: .asciz "\s"
.section __DATA,__const
    .quad Lkv\@, \v
.endm
.macro KP s
.section __TEXT,__cstring,cstring_literals
Lkp\@: .asciz "\s"
.section __DATA,__const
    .quad Lkp\@
.endm
.section __DATA,__const
.p2align 4
in_missing: .space IN_E             ; IT0_MISSING
t_nodes:
    KV "model", IT0_MODEL
    KV "composite", IT0_COMPOSITE
    KV "condition", IT0_COND
    KV "select", IT0_SELECT
    KV "range_dispatch", IT0_RANGE
    KV "special", IT0_SPECIAL
    KV "empty", IT0_EMPTY
    KV "bundle/selected_item", IT0_SELITEM
    .quad 0
t_lists:                            ; the array each node type has
    .quad 0
    KP "tints"
    KP "models"
    .quad 0
    KP "cases"
    KP "entries"
    .quad 0, 0, 0
t_tints:                            ; 2 and 3 take the stack's colour
    KV "constant", 0
    KV "custom_model_data", 1
    KV "team", 1
    KV "dye", 2
    KV "firework", 2
    KV "potion", 3
    KV "grass", 4
    .quad 0
t_conds:                            ; IQ_FLAGS bits; 0 is never true here
    KV "using_item", 1
    KV "broken", 2
    KV "fishing_rod/cast", 4
    KV "has_component", 8
    KV "damaged", 16
    KV "selected", 32
    KV "carried", 64
    KV "view_entity", 128
    KV "bundle/has_selected_item", IQF_SELITEM
    KV "custom_model_data", 0
    KV "extended_view", 0
    KV "keybind_down", 0
    KV "component", 0
    .quad 0
t_selects:                          ; 0 has no value here
    KV "display_context", SEL_DISPLAY
    KV "trim_material", SEL_TRIM
    KV "block_state", SEL_BSTATE
    KV "local_time", SEL_DATE
    KV "context_dimension", SEL_DIM
    KV "charge_type", SEL_CHARGE
    KV "custom_model_data", 0
    KV "main_hand", 0
    KV "context_entity_type", 0
    KV "component", 0
    .quad 0
t_ranges:                           ; IQ field; 0 is the number 0
    KV "crossbow/pull", IQ_PULL
    KV "use_duration", IQ_USETICKS
    KV "use_cycle", IQ_USECYCLE
    KV "compass", IQ_COMPASS
    KV "time", IQ_TIME
    KV "damage", IQ_DAMAGE
    KV "count", IQ_COUNT
    KV "custom_model_data", 0
    KV "bundle/fullness", IQ_FULLNESS
    KV "cooldown", 0
    .quad 0
t_dims:
    KP "overworld"
    KP "the_nether"
    KP "the_end"
t_charge:
    KP "none"
    KP "arrow"
    KP "rocket"
.zerofill __DATA,__bss,key_buf,(FLAT_KEYS * 8),4
.zerofill __DATA,__bss,im_missing,8,3
.zerofill __DATA,__bss,it_tab,8,3
.zerofill __DATA,__bss,it_n,8,3
.text
; ITEMS-END

; ---------------------------------------------------------------- tables
.section __TEXT,__const
.p2align 4
t_jit:      .double 0, 0,  0.25, 0,  0.125, 0
            .double 0.25, 0.10000000149011612,  0.25, 0.20000000298023224   ; f32 0.1 and 0.2
t_rgb:      .long 0xffffff, -1, -1, -1, 0x80a755, 0x619961, -1, 0xe0c71c, 0x208030
pow10:      .float 1, 10, 100, 1000, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10
s_mc:       .asciz "minecraft:"
s_true:     .asciz "true"
s_false:    .asciz "false"
s_null:     .asciz "null"
s_us:       .asciz "_"
s_none:     .asciz ""
s_missing:  .asciz "missingno"
; the unit vector of each direction (down, up, north, south, west, east), four bytes apart
t_unit:     .byte 0,-1,0,0, 0,1,0,0, 0,0,-1,0, 0,0,1,0, -1,0,0,0, 1,0,0,0
; bake.rs corner order: 0 = from, 1 = to on x, y, z
t_corn:     .byte 0,0,1, 0,0,0, 1,0,0, 1,0,1
            .byte 0,1,0, 0,1,1, 1,1,1, 1,1,0
            .byte 1,1,0, 1,0,0, 0,0,0, 0,1,0
            .byte 0,1,1, 0,0,1, 1,0,1, 1,1,1
            .byte 0,1,0, 0,0,0, 0,0,1, 0,1,1
            .byte 1,1,1, 1,0,1, 1,0,0, 1,1,0
; resolve.rs builtin models
J_MISSING:  .ascii "{\"textures\":{\"particle\":\"missingno\",\"missingno\":\"missingno\"},\"elements\":[{\"from\":[0,0,0],\"to\":[16,16,16],\"faces\":{"
.irp d, down, up, north, south, west
            .ascii "\"\d\":{\"uv\":[0,0,16,16],\"cullface\":\"\d\",\"texture\":\"#missingno\"},"
.endr
            .asciz "\"east\":{\"uv\":[0,0,16,16],\"cullface\":\"east\",\"texture\":\"#missingno\"}}}]}"
J_GENERATED: .asciz "{\"gui_light\":\"front\",\"textures\":{\"particle\":\"#layer0\"}}"
J_NOSTATE:  .asciz "{\"model\":\"builtin/missing\"}"

; pointer tables
.macro PTRS name, list:vararg
.section __DATA,__const
.p2align 3
\name:
.irp s, \list
.section __TEXT,__cstring,cstring_literals
Lptr\@_\s: .asciz "\s"
.section __DATA,__const
    .quad Lptr\@_\s
.endr
    .quad 0
.endm
PTRS t_mips, auto, mean, cutout, strict_cutout, dark_cutout
PTRS t_dirs, down, up, north, south, west, east
PTRS t_ctx, thirdperson_lefthand, thirdperson_righthand, firstperson_lefthand, firstperson_righthand, head, gui, ground, fixed, on_shelf
; {name, u8 tint of index 0, of index 1, rule: 1 + power, 2 + age}, ends with a null name
.macro TNT t0, t1, rule, list:vararg
.irp s, \list
.section __TEXT,__cstring,cstring_literals
Ltnt_\s: .asciz "\s"
.section __DATA,__const
    .quad Ltnt_\s
    .byte \t0, \t1, \rule, 0, 0, 0, 0, 0
.endr
.endm
.p2align 3
t_tint:     ; mesher.rs block tint table
    TNT TINT_GRASS, 0, 0, large_fern, tall_grass, fern, short_grass, potted_fern, bush, grass_block, sugar_cane
    TNT 0, TINT_GRASS, 0, pink_petals, wildflowers
    TNT TINT_SPRUCE, 0, 0, spruce_leaves
    TNT TINT_BIRCH, 0, 0, birch_leaves
    TNT TINT_FOLIAGE, 0, 0, oak_leaves, jungle_leaves, acacia_leaves, dark_oak_leaves, mangrove_leaves, vine
    TNT TINT_DRYFOLIAGE, 0, 0, leaf_litter
    TNT TINT_WATER, 0, 0, water_cauldron
    TNT TINT_REDSTONE, 0, 1, redstone_wire
    TNT TINT_STEM_ATT, 0, 0, attached_melon_stem, attached_pumpkin_stem
    TNT TINT_STEM, 0, 2, melon_stem, pumpkin_stem
    TNT TINT_LILYPAD, 0, 0, lily_pad
    .quad 0, 0
; {name, jitter class} for t_jit; the first three are vanilla's SpeleothemBlocks
t_joff:
.macro JOF class, list:vararg
.irp s, \list
.section __TEXT,__cstring,cstring_literals
Ljof_\s: .asciz "\s"
.section __DATA,__const
    .quad Ljof_\s, \class
.endr
.endm
    JOF 2, pointed_dripstone, sulfur_spike, icicle
    JOF 3, small_dripleaf
    JOF 4, short_grass, fern, short_dry_grass, tall_dry_grass
    .quad 0, 0

.globl _model_keep
.zerofill __DATA,__bss,_model_keep,1,3
.macro BSS name, size, align=4
.zerofill __DATA,__bss,\name,\size,\align
.endm
BSS a_tmp, 32
BSS a_perm, 32
BSS a_bq, 32
BSS z_base, 16
BSS z_ents, 8
BSS z_end, 8
BSS z_strm, 112
BSS z_ready, 8
BSS h_zip, 16
BSS h_spr, 16
BSS h_model, 16
BSS sp_missing, 8
BSS tl_n, 16
BSS tl_sp, (3 * MAXTILE * 8)
BSS an_cnt, 16
BSS an_tab, (MAXTILE * 8)
BSS an_buf, (64 * 64 * 4)
BSS an_ptr, 8
BSS tl_side, 16
BSS n_big, 4
BSS packs, 4                        ; how many resource packs there are
BSS sp_all, 8
BSS su_tab, 8
BSS su_head, 8
BSS su_tail, 8
BSS pa_key, 32
BSS pa_pal, 32
BSS z_over, 8
BSS mi_armed, 4
BSS mi_jmp, 192
BSS t_or, (64 * OR_SIZE)
BSS bc_tab, 8
BSS bc_n, 8
BSS qd_buf, 8
BSS pk_str, 8
BSS pk_prop, 8
BSS pk_pval, 8
BSS pk_st, 8
BSS n_states, 8
BSS st_tab, 8
BSS sl_missing, SL_SIZE
