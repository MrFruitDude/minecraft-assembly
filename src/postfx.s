; What a spectator sees through a creeper, a spider or an enderman: a chain of effects over the finished world, before
; the HUD. Ported from reference/horizon/crates: horizon-client-render/src/spectator_shaders.rs (whose eyes have one),
; post_chain.rs (reading a chain, std140), horizon-client/src/game/network/remote_camera.rs check_entity_post_effect and
; toggle_spectator_post_effect, game/interface/perspective.rs apply_camera_type. Main thread only.
;
;   _pfx_watch(w0 entity type, -1 none)   the camera has gone to one of these. In a guest's turn nothing happens
;   _pfx_toggle()                         key.toggleSpectatorShaderEffects, F4
;   _pfx_frame()                          before each frame of a world: _gfx_look says what gfx.s puts over it
;   _pfx_load(cstr name, PX *out) -> 1    reads assets/minecraft/post_effect/<name>.json, a resource pack's first
;
; The numbers of a chain come from the player's own files. Shaders: the six that the three chains name (look_fs of
; world.metal, after Horizon's post_chain.wgsl). A chain with anything else is not drawn, as one that does not compile.
.include "macros.inc"
.include "contract.inc"
.include "postfx.inc"

.comm _gfx_look, 8, 3                   ; gfx.s: PX* for this frame, or 0. It takes it back to 0
.comm _view_mode, 4, 2                  ; view.s: 0 first person
.comm _srv_who, 4, 2                    ; serve.s

.zerofill __DATA,__bss,px_chain,PX_SIZE,4
.zerofill __DATA,__bss,px_names,PX_MOSTTARGETS*64,4
.zerofill __DATA,__bss,px_types,16,2    ; the entity types of px_who, + 1
.zerofill __DATA,__bss,px_path,128,4    ; the loader's
.zerofill __DATA,__bss,px_word,64,4
.zerofill __DATA,__bss,px_jv,JV_SIZE,3
.section __DATA,__data
.p2align 2
px_type:   .long -1                     ; whose eyes
px_have:   .long 0                      ; px_chain is theirs. spectated_post_effect
px_active: .long 0                      ; spectated_effect_active
px_third:  .long 0                      ; seen from outside in the last frame
.section __DATA,__const
.p2align 3
.macro STR_ text
    .section __TEXT,__cstring,cstring_literals
Lpx\@: .asciz "\text"
    .section __DATA,__const
    .quad Lpx\@
.endm
px_who: ; spectator_shaders.rs VANILLA
    STR_ "minecraft:creeper"
    STR_ "creeper"
    STR_ "minecraft:spider"
    STR_ "spider"
    STR_ "minecraft:cave_spider"
    STR_ "spider"
    STR_ "minecraft:enderman"
    STR_ "invert"
px_shaders: ; in the order of LK_*: its name and that of its block
    STR_ "post/invert"
    STR_ "InvertConfig"
    STR_ "post/blit"
    STR_ "BlitConfig"
    STR_ "post/bits"
    STR_ "BitsConfig"
    STR_ "post/color_convolve"
    STR_ "ColorConfig"
    STR_ "post/box_blur"
    STR_ "BlurConfig"
    STR_ "post/spiderclip"
    STR_ "SpiderConfig"
    .quad 0
.text
.p2align 2

; ---------------------------------------------------------------- whose eyes

FN _pfx_watch
    ADR x9, _srv_who
    ldr w9, [x9]
    cbnz w9, 1f
    ADR x9, px_type
    str w0, [x9]
    mov w0, #1                          ; remote_set_camera asks as if in first person
    b Lcheck
1:  ret

FN _pfx_toggle
    ADR x9, px_active
    ldr w10, [x9]
    eor w10, w10, #1
    str w10, [x9]
    ret

FN _pfx_frame
    ENTER
    ADR x9, _view_mode
    ldr w9, [x9]
    cmp w9, #0
    cset w19, ne
    ADR x9, px_third
    ldr w10, [x9]
    cmp w10, w19
    b.eq 1f
    str w19, [x9]
    eor w0, w19, #1
    bl Lcheck
1:  ADR x9, px_have
    ldp w10, w11, [x9]                  ; and px_active
    tst w10, w11
    ADR x10, px_chain
    csel x10, x10, xzr, ne
    ADR x9, _gfx_look
    str x10, [x9]
    LEAVE

; Lcheck(w0 1 = first person): GameRenderer.checkEntityPostEffect
Lcheck:
    ENTER
    ADR x19, px_type
    mov w20, w0
    str xzr, [x19, #4]                  ; none, and off
    cbz w20, 9f
    ldr w9, [x19]
    tbnz w9, #31, 9f
    ADR x21, px_types
    ldr w9, [x21]
    cbnz w9, 2f
    ADR x22, px_who
    mov w23, #0
1:  ldr x0, [x22], #16
    bl _ent_find
    add w0, w0, #1
    str w0, [x21, w23, uxtw #2]
    add w23, w23, #1
    cmp w23, #4
    b.lo 1b
2:  ldr w9, [x19]
    add w9, w9, #1
    mov w23, #0
3:  ldr w10, [x21, w23, uxtw #2]
    cmp w10, w9
    b.eq 4f
    add w23, w23, #1
    cmp w23, #4
    b.lo 3b
    b 9f
4:  mov w9, #1
    str w9, [x19, #8]
    ADR x9, px_who+8
    add x9, x9, x23, lsl #4
    ldr x0, [x9]
    ADR x1, px_chain
    bl _pfx_load
    str w0, [x19, #4]
9:  LEAVE

; ---------------------------------------------------------------- a chain

; PATH fmt: the value at that path of the file x19, x20 bytes, into px_jv -> w0 1 there. x23 to x26 are the text's arguments
.macro PATH fmt
    CSTR x2, "\fmt"
    bl Lfind
.endm
Lfind:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    sub sp, sp, #32
    stp x23, x24, [sp]
    stp x25, x26, [sp, #16]
    ADR x0, px_path
    mov x1, #128
    bl _snprintf
    add sp, sp, #32
    mov x0, x19
    mov x1, x20
    ADR x2, px_path
    ADR x3, px_jv
    bl _json_find
    ldp x29, x30, [sp], #16
    ret
; Lword() -> x0 the text just found, without "minecraft:", or 0
Lword:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ADR x0, px_jv
    ADR x1, px_word
    mov x2, #64
    bl _json_str
    tbnz x0, #63, 8f
    ADR x0, px_word
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    mov w9, w0
    ADR x0, px_word
    add x10, x0, #10
    cmp w9, #0
    csel x0, x10, x0, eq
    b 9f
8:  mov x0, #0
9:  ldp x29, x30, [sp], #16
    ret
; Lpicture() -> w0 number of the picture whose name was just found, a new one if need be, or -1. x22 = PX
Lpicture:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lword
    cbz x0, 8f
    mov x27, x0
    mov w28, #0
1:  ldr w9, [x22, #PX_TARGETS]
    cmp w28, w9
    b.hs 2f
    ADR x1, px_names
    add x1, x1, x28, lsl #6
    mov x0, x27
    bl _strcmp
    cbz w0, 3f
    add w28, w28, #1
    b 1b
2:  cmp w28, #PX_MOSTTARGETS
    b.hs 8f
    add w9, w9, #1
    str w9, [x22, #PX_TARGETS]
    ADR x0, px_names
    add x0, x0, x28, lsl #6
    mov x1, x27
    mov x2, #64
    bl _strlcpy
3:  mov w0, w28
    b 9f
8:  mov w0, #-1
9:  ldp x29, x30, [sp], #16
    ret
FN _pfx_load
    ENTER 16
    mov x22, x1
    str xzr, [sp]
    str xzr, [x22]
    mov x23, x0
    sub sp, sp, #16
    str x23, [sp]
    ADR x0, px_path
    mov x1, #128
    CSTR x2, "assets/minecraft/post_effect/%s.json"
    bl _snprintf
    add sp, sp, #16
    ADR x0, px_path
    add x1, sp, #8
    bl _assets_read
    cbz x0, 8f
    str x0, [sp]
    mov x19, x0
    ldr x20, [sp, #8]
    ADR x0, px_names                    ; the world's picture is the first
    CSTR x1, "main"
    mov x2, #64
    bl _strlcpy
    mov w9, #1
    str w9, [x22, #PX_TARGETS]
    mov x23, #0                         ; pass
1:  add x21, x22, #PX_PASS
    add x21, x21, x23, lsl #7
    PATH "passes|%ld|fragment_shader"
    cmp w0, #1
    b.ne 7f
    cmp x23, #PX_MOST
    b.hs 8f
    mov x0, x21
    mov x1, #PQ_SIZE
    bl _bzero
    bl Lword
    cbz x0, 8f
    mov x27, x0
    ADR x28, px_shaders
    mov w24, #0
2:  ldr x1, [x28], #16
    cbz x1, 8f
    mov x0, x27
    bl _strcmp
    cbz w0, 3f
    add w24, w24, #1
    b 2b
3:  str w24, [x21, #PQ_KIND]
    ldur x24, [x28, #-8]
    add x27, x21, #PQ_FS
    mov w28, #16
    bl Lblock
    cbz w0, 8f
    PATH "passes|%ld|vertex_shader"
    cmp w0, #1
    b.ne 8f
    bl Lword
    cbz x0, 8f
    mov x27, x0
    CSTR x1, "post/rotscale"
    bl _strcmp
    cbz w0, 4f
    mov x0, x27
    CSTR x1, "core/screentriangle"
    bl _strcmp
    cbz w0, 5f
    mov x0, x27
    CSTR x1, "core/screenquad"
    bl _strcmp
    cbnz w0, 8f
    b 5f
4:  mov w9, #1
    str w9, [x21, #PQ_FLAGS]
    CSTR x24, "RotScaleConfig"
    add x27, x21, #PQ_VS
    mov w28, #8
    bl Lblock
    cbz w0, 8f
5:  PATH "passes|%ld|output"
    cmp w0, #1
    b.ne 8f
    bl Lpicture
    tbnz w0, #31, 8f
    str w0, [x21, #PQ_OUT]
    mov x24, #0                         ; what it reads
6:  PATH "passes|%ld|inputs|%ld|sampler_name"
    cmp w0, #1
    b.ne 66f
    bl Lword
    cbz x0, 8f
    mov x27, x0
    CSTR x1, "In"
    bl _strcmp
    mov x25, #0
    cbz w0, 61f
    mov x0, x27
    CSTR x1, "Blur"
    bl _strcmp
    cbnz w0, 8f
    mov x25, #1
61: PATH "passes|%ld|inputs|%ld|target"
    cmp w0, #1
    b.ne 8f                             ; a texture of a pack
    bl Lpicture
    tbnz w0, #31, 8f
    ldr w9, [x21, #PQ_OUT]
    cmp w9, w0
    b.eq 8f                             ; nothing reads what it writes
    add x9, x21, #PQ_IN
    str w0, [x9, x25, lsl #2]
    PATH "passes|%ld|inputs|%ld|bilinear"
    cmp w0, #1
    b.ne 62f
    ADR x9, px_jv
    ldr w9, [x9, #JV_TYPE]
    cmp w9, #'t'
    b.ne 62f
    mov w9, #2
    lsl w9, w9, w25
    ldr w10, [x21, #PQ_FLAGS]
    orr w10, w10, w9
    str w10, [x21, #PQ_FLAGS]
62: add x24, x24, #1
    b 6b
66: cbz x24, 8f
    add x23, x23, #1
    b 1b
7:  cbz x23, 8f                         ; the last one gives the world back
    ldur w9, [x21, #PQ_OUT-PQ_SIZE]
    cbnz w9, 8f
    str w23, [x22, #PX_N]
    mov w19, #1
    b 9f
8:  mov w19, #0
9:  ldr x0, [sp]
    bl _free
    mov w0, w19
    LEAVE

; Lblock(x23 pass, x24 name of the block, x27 f32 *out, w28 how many fit) -> w0 1. pack_block: std140 of float, vec2-4
Lblock:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    stp x21, x22, [sp, #-16]!
    mov x21, #0                         ; floats so far
    mov x25, #0                         ; uniform
1:  bl Lkind
    tbnz w0, #31, 8f
    cbz w0, 7f
    mov w22, w0
    mov w9, #4                          ; vec3 and vec4 begin at sixteen bytes
    cmp w22, #3
    csel w9, w22, w9, lo
    sub w10, w9, #1
    add w21, w21, w10
    bic w21, w21, w10
    add w9, w21, w22
    cmp w9, w28
    b.hi 8f
    mov x26, #0
2:  bl Lnumber
    cbz w0, 8f
    str s0, [x27, w21, uxtw #2]
    add w21, w21, #1
    add x26, x26, #1
    cmp w26, w22
    b.lo 2b
    add x25, x25, #1
    b 1b
7:  cmp x25, #0                         ; the block has to be there
    cset w0, ne
    b 9f
8:  mov w0, #0
9:  ldp x21, x22, [sp], #16
    ldp x29, x30, [sp], #16
    ret
; Lkind() -> w0 how many floats uniform x25 has, 0 there is none, -1 another type
Lkind:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    PATH "passes|%ld|uniforms|%s|%ld|type"
    cmp w0, #1
    mov w0, #0
    b.ne 9f
    ADR x9, px_jv
    ldp x1, x2, [x9, #JV_PTR]
    ldr w9, [x1]                        ; "floa" or "vecN": the closing quote and more follow
    MOV32 w10, 0x616f6c66
    cmp w9, w10
    ccmp x2, #5, #0, eq
    mov w0, #1
    b.eq 9f
    and w10, w9, #0xffffff
    MOV32 w11, 0x636576
    cmp w10, w11
    ccmp x2, #4, #0, eq
    b.ne 8f
    lsr w0, w9, #24
    sub w0, w0, #'0'
    sub w9, w0, #2
    cmp w9, #2
    b.ls 9f
8:  mov w0, #-1
9:  ldp x29, x30, [sp], #48
    ret
; Lnumber() -> s0 its number x26, w0 1. w22 how many it has
Lnumber:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    CSTR x2, "passes|%ld|uniforms|%s|%ld|value|%ld"
    CSTR x9, "passes|%ld|uniforms|%s|%ld|value"
    cmp w22, #1
    csel x2, x9, x2, eq
    bl Lfind
    cmp w0, #1
    b.ne 8f
    ADR x10, px_jv
    ldr w9, [x10, #JV_TYPE]
    cmp w9, #'n'
    b.ne 8f
    ldp x1, x2, [x10, #JV_PTR]
    cmp x2, #30
    b.hi 8f
    add x0, sp, #16
    strb wzr, [x0, x2]
    bl _memcpy
    add x0, sp, #16
    mov x1, #0
    bl _strtod
    fcvt s0, d0
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #48
    ret
