; /place feature <feature> [<pos>], /place jigsaw <pool> <target> <max_depth> [<position>], /place structure <structure> [<pos>] and
; /place template <template> [<pos>] [<rotation>] [<mirror>] [<integrity>] [<seed>] [strict]. command.s parses them and gives them to
; KC_HOOK, gamecmd.s passes them on. grow.s, sgplace.s and strblock.s do the placing. x28 is the CX of command.s, as in border.s:
; _cx_failk, _cx_failm and _cx_bpos_in do not come back after an error.
;   _plc_run(CX*, w1 C_PLACE_*, x2 LVL* the player is in, w3 1 = the source is in it too) -> x0 1, HOOK_NO for another command
;   _plc_list(user, list, w2 i) -> x0 cstr, the name of the game's i-th template; 0 past the end. For KC_LIST
; Horizon: horizon-client/src/game/administration/commands/place.rs, cmd_place, cmd_place_generated, place_pos, place_check_loaded;
; administration/structure_blocks.rs, load_settings; horizon-command/src/tree_world.rs. Main thread.
; What is simpler: docs/PARITY-command.md
.include "macros.inc"
.include "contract.inc"
.include "command.inc"
.include "structure.inc"

.set TM_SIZE, 24                    ; strblock.s: i32[3] size of a template, and TS, how one is placed
.set TS_POS, 0
.set TS_MIRROR, 12
.set TS_ROT, 16
.set TS_FLAGS, 20                   ; bit 1 strict
.set TS_INTEG, 24
.set TS_SEED, 32
.set TS_SIZE, 40

.set PL_POS, 0                      ; i32[3] the place
.set PL_TS, 16
.set PL_SIZE, 64

; this file also links without those modules: then nothing can be placed
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                         ; the linker takes the first label of a section as a strong one, weak or not
.irp f, _sg_place_jigsaw, _sg_place_structure, _tm_get, _tm_place, _grow_feature
    .globl \f
    .weak_definition \f
\f:
    mov x0, #0
    ret
.endr
.text

.macro FAIL key
    CSTR x0, "\key"
    bl _cx_failk
.endm
.macro CHUNK d, s                   ; the chunk of a block
    asr \d, \s, #4
.endm

; Lpos(x1 cstr argument): the block of that argument, which is loaded and inside the world, or the block the source stands in,
; wherever that is -> PL_POS of the caller, whose frame x27 is
Lpos:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _cx_get
    cbz x0, 1f
    add x1, x27, #PL_POS
    mov x2, #0
    bl _cx_bpos_in
    b 2f
1:  bl _cx_from
    ldp d0, d1, [x0, #CS_X]
    ldr d2, [x0, #CS_Z]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    stp w9, w10, [x27, #PL_POS]
    str w11, [x27, #PL_POS+8]
2:  ldp x29, x30, [sp], #16
    ret

; Lloaded(x19 LVL*, w20 the source is in it, w0 cx, w1 cz, w2 cx, w3 cz the last ones): all of these chunks are there, or the
; command ends (place_check_loaded). None at all when the last one is before the first
Lloaded:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x21, x22, [sp, #16]
    stp w1, w2, [sp, #32]
    str w3, [sp, #40]
    mov w21, w0
1:  ldr w9, [sp, #36]
    cmp w21, w9
    b.gt 3f
    ldr w22, [sp, #32]
2:  ldr w9, [sp, #40]
    cmp w22, w9
    b.gt 21f
    cbz w20, Lunloaded
    mov x0, x19
    mov w1, w21
    mov w2, w22
    bl _lvl_chunk
    cbz x0, Lunloaded
    add w22, w22, #1
    b 2b
21: add w21, w21, #1
    b 1b
3:  ldp x21, x22, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

FN _plc_run
    ENTER PL_SIZE
    mov x28, x0
    mov x27, sp
    mov x19, x2
    mov w20, w3
    mov w26, w1
    cmp w1, #C_PLACE_STRUCT
    b.eq Lstructure
    cmp w1, #C_PLACE_JIG
    b.eq Ljigsaw
    cmp w1, #C_PLACE_FEAT
    b.eq Lfeature
    cmp w1, #C_PLACE_TMPL
    b.eq Ltemplate
    cmp w1, #C_PLACE_STRICT
    b.eq Ltemplate
    MOV64 x0, HOOK_NO
    LEAVE

Lfeature:
    CSTR x1, "feature"
    bl _cx_get
    ldp x23, x21, [x0, #AV_I]       ; its number, -1 for one written out; its name
.if AV_P != AV_I + 8
    .error "AV_I, AV_P"
.endif
    CSTR x1, "pos"
    bl Lpos
    ldr w0, [x27, #PL_POS]
    CHUNK w0, w0
    ldr w1, [x27, #PL_POS+8]
    CHUNK w1, w1
    add w2, w0, #1
    add w3, w1, #1
    sub w0, w0, #1
    sub w1, w1, #1
    bl Lloaded
    tbnz x23, #63, Lnogen           ; not built: a feature written out
    bl _gen_world
    cbz x0, Lnogen
    mov x0, x19
    ldp w1, w2, [x27, #PL_POS]
    ldr w3, [x27, #PL_POS+8]
    mov x4, x21
    bl _grow_feature
    cbnz w0, 1f
    FAIL "commands.place.feature.failed"
1:  CSTR x0, "commands.place.feature.success"
    b Ldone

Ljigsaw:
    CSTR x1, "pool"
    bl _cx_get
    ldr x24, [x0, #AV_P]            ; its name: only one of the registry gets this far
    CSTR x1, "target"
    bl _cx_get
    ldr x22, [x0, #AV_I]            ; a cstr
    CSTR x1, "max_depth"
    bl _cx_get
    ldr w23, [x0, #AV_I]
    CSTR x1, "position"
    bl Lpos
    ldr w0, [x27, #PL_POS]
    CHUNK w0, w0
    ldr w1, [x27, #PL_POS+8]
    CHUNK w1, w1
    mov w2, w0
    mov w3, w1
    bl Lloaded
    bl _gen_world
    cbz x0, Lnogen
    mov x0, x19
    mov x1, x24
    mov x2, x22
    mov w3, w23
    add x4, x27, #PL_POS
    mov w5, #0
    bl _sg_place_jigsaw
    cbnz w0, 1f
    FAIL "commands.place.jigsaw.failed"
1:  CSTR x0, "commands.place.jigsaw.success"
    mov x21, #0
    b Ldone

Lstructure:
    CSTR x1, "structure"
    bl _cx_get
    ldr x21, [x0, #AV_P]
    CSTR x1, "pos"
    bl Lpos
    bl _gen_world
    cbz x0, Lnogen
    mov x1, x21
    bl _sg_find
    tbnz w0, #31, 2f                ; in the registry, but nothing this generator can start
    cbz w20, Lunloaded              ; the generator is the one of the player's dimension
    mov w1, w0
    mov x0, x19
    ldr w2, [x27, #PL_POS]
    CHUNK w2, w2
    ldr w3, [x27, #PL_POS+8]
    CHUNK w3, w3
    bl _sg_place_structure
    tbnz w0, #31, Lunloaded         ; one of the chunks it reaches
    cbnz w0, 1f
2:  FAIL "commands.place.structure.failed"
1:  CSTR x0, "commands.place.structure.success"
    b Ldone

Ltemplate:
    CSTR x1, "template"
    bl _cx_get
    ldr x21, [x0, #AV_I]            ; a cstr
    CSTR x1, "pos"
    bl Lpos
    add x25, x27, #PL_TS
    stp xzr, xzr, [x25]
    stp xzr, xzr, [x25, #16]
    str xzr, [x25, #TS_SEED]        ; the clock
    ldr d0, [x27, #PL_POS]
    ldr w9, [x27, #PL_POS+8]
    str d0, [x25, #TS_POS]
    str w9, [x25, #TS_POS+8]
.irp a, rotation, mirror
    CSTR x1, "\a"
    bl _cx_get
    cbz x0, 1f
    ldr w9, [x0, #AV_I]
.ifc \a, mirror
    str w9, [x25, #TS_MIRROR]
.else
    str w9, [x25, #TS_ROT]
.endif
1:
.endr
    CSTR x1, "integrity"
    bl _cx_get
    fmov d0, #1.0
    cbz x0, 1f
    ldr d0, [x0, #AV_I]
1:  fcvt s0, d0
    str s0, [x25, #TS_INTEG]
    CSTR x1, "seed"
    bl _cx_get
    cbz x0, 1f
    ldrsw x9, [x0, #AV_I]
    str x9, [x25, #TS_SEED]
1:  cmp w26, #C_PLACE_STRICT
    cset w9, eq
    lsl w9, w9, #1
    str w9, [x25, #TS_FLAGS]
    mov x0, x21
    bl _tm_get
    mov x24, x0
    cbnz x0, 2f
    CSTR x0, "commands.place.template.invalid"
    bl _cx_msg
    mov x1, x21
    bl _cx_arg_s
    bl _cx_failm
2:  ldr w0, [x27, #PL_POS]          ; from its corner over its size, however it is turned
    ldr w1, [x27, #PL_POS+8]
    ldr w2, [x24, #TM_SIZE]
    ldr w3, [x24, #TM_SIZE+8]
    add w2, w2, w0
    add w3, w3, w1
    CHUNK w0, w0
    CHUNK w1, w1
    CHUNK w2, w2
    CHUNK w3, w3
    bl Lloaded
    mov x0, x19
    mov x1, x24
    mov x2, x25
    bl _tm_place
    cbnz w0, 1f
    FAIL "commands.place.template.failed"
1:  CSTR x0, "commands.place.template.success"

; x0 cstr the message, x21 cstr its first argument or 0. The place is its last three
Ldone:
    bl _cx_msg
    cbz x21, 1f
    mov x1, x21
    bl _cx_arg_s
1:
.irp o, 0, 4, 8
    ldrsw x1, [x27, #PL_POS+\o]
    bl _cx_arg_i
.endr
    bl _cx_ok
    mov x0, #1
    LEAVE
Lunloaded:
    FAIL "argument.pos.unloaded"
Lnogen:
    FAIL "command.failed"

FN _plc_list
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x2, [sp, #24]
    mov w0, #SEC_TPL
    mov x1, #0
    bl _pack_sec
    cbz x0, 9f
    ldr w2, [sp, #24]
    ldp w9, w10, [x0, #TH_NTPL]     ; how many, where: sorted by name
    cmp w2, w9
    mov x9, x0
    mov x0, #0
    b.hs 9f
    add x9, x9, x10
    mov w10, #TPL_BYTES
    umaddl x9, w2, w10, x9
    ldr w0, [x9, #TPL_NAME]
    bl _pack_str
9:  ldp x29, x30, [sp], #32
    ret
