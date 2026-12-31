; Treasure and explorer maps: a loot table or a cartographer asks for the way to a structure, and the stack becomes a map of
; the place with a mark on it. Called on the main thread. The search itself runs on a thread of its own while the window is
; played in: the tick that asked waits for it, and the window goes on drawing, as with Horizon's server thread.
; Follows, below reference/horizon/crates/horizon-client/src: game/blocks/maps/mod.rs (materialize_exploration_map,
; render_biome_preview, target_decoration), vanillagen.rs (locate_for_map and the file of what maps pointed at), merchant.rs.
;
;   _mf_init()        after _maps_init and _al_init: puts the two functions below where loot.s and villager.s look
;   _mf_enter()       a world is entered: what maps of the last one pointed at goes
;   _mw_frame_fn      fn(): draws one frame from inside the waiting tick and changes nothing the tick reads. 0: none, the
;                     search runs where it is asked for
;   _mw_on            u32, 1 while a tick runs that may be waited in so. 0 while it is waited: a frame starts no second wait
;   _mw_search        _sg_locate, waited for in this way: /locate too
;   _mw_grace         u64 ns a search may take before the first such frame
;
; A structure a map has pointed at is passed over by the next map that asks for new ones. Horizon also passes over starts whose
; saved `references` are above 0, which only matters in a world where vanilla's own maps were used: not here.
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "worldgen.inc"
.include "structure.inc"
.include "maps.inc"

; loot.s
.set LC_POS, 8
.set LC_FLAGS, 72
.set LM_DEST, 0
.set LM_DECOR, 8
.set LM_ZOOM, 16
.set LM_RADIUS, 20
.set LM_SKIP, 24
.set VE_MAP, 24                 ; villager.s
.set ED_SIZE, 32                ; work.s: {key, value, bytes, type}
.set TAG_INT, 3
.set TAG_COMPOUND, 10

.set MAXSD, 256
.set PATH_CAP, 1024
.set GRID, 128
.set ORANGE, 15                 ; MapColor
.set BROWN, 26
.set LOW, 0                     ; MapColor.Brightness
.set NORMAL, 1
.set HIGH, 2
.set LOWEST, 3

.macro LDX r, v
    adrp x\r, \v@PAGE
    ldr x\r, [x\r, \v@PAGEOFF]
.endm
.macro LDW r, v
    adrp x\r, \v@PAGE
    ldr w\r, [x\r, \v@PAGEOFF]
.endm
.macro STX r, v, t
    adrp \t, \v@PAGE
    str x\r, [\t, \v@PAGEOFF]
.endm
.macro STW r, v, t
    adrp \t, \v@PAGE
    str w\r, [\t, \v@PAGEOFF]
.endm

; a structure a map pointed at
.set RF_SD, 0                   ; i32
.set RF_CX, 4
.set RF_CZ, 8
.set RF_SIZE, 12

.globl _mw_frame_fn, _mw_on, _mw_grace
.zerofill __DATA,__common,_mw_frame_fn,8,3
.zerofill __DATA,__common,_mw_on,4,2
.data
.p2align 3
_mw_grace: .quad 50000000       ; one tick
.zerofill __DATA,__bss,mf_refs,8,3
.zerofill __DATA,__bss,mf_n,4,2
.zerofill __DATA,__bss,mf_dim,4,2               ; LVL_DIM + 1 the list is for, 0 not read
.zerofill __DATA,__bss,mf_wet,GRID*GRID,4       ; 1 where the biome is one of water_on_map_outlines

.section __DATA,__const
.p2align 3
dims:
    .irp d, overworld, the_nether, the_end
    .section __TEXT,__cstring,cstring_literals
771: .asciz "\d"
    .section __DATA,__const
    .quad 771b
    .endr
.text
.p2align 2

FN _mf_init
    ADR x9, Lloot
    ADR x10, _loot_map_fn
    str x9, [x10]
    ADR x9, Ltrade
    ADR x10, _vil_env
    str x9, [x10, #VE_MAP]
    ret

FN _mf_enter
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    LDX 0, mf_refs
    bl _free
    STX zr, mf_refs, x9
    STW zr, mf_n, x9
    STW zr, mf_dim, x9
    ldp x29, x30, [sp], #16
    ret

; Lloot(const LC*, const LM*, SK *stack) -> w0 1: LC_MAPFN of loot.s
Lloot:
    ldr w9, [x0, #LC_FLAGS]
    tbz w9, #0, 1f                  ; LCF_POS: a roll without a place finds nothing
    mov x3, x2
    add x2, x0, #LC_POS
    b _mf_make
1:  mov w0, #0
    ret

; Ltrade(SK *stack, const JV *modifier, const f64 pos[3]) -> w0 1: VE_MAP of villager.s
.set TR_LM, 0
.set TR_JV, 32
.set TR_U, 96
.set TR_DEST, 112
.set TR_DECOR, 368
.set TR_BYTES, 624
.macro FIELD name
    ldp x0, x1, [x20, #JV_PTR]
    CSTR x2, "\name"
    add x3, sp, #TR_JV
    bl _json_find
    cmp w0, #1
.endm
Ltrade:
    ENTER TR_BYTES
    mov x19, x0
    mov x20, x1
    mov x21, x2
    CSTR x9, "#minecraft:on_treasure_maps"      ; what a modifier without the field means
    CSTR x10, "minecraft:mansion"
    stp x9, x10, [sp, #TR_LM+LM_DEST]
    mov w9, #2
    mov w10, #50
    stp w9, w10, [sp, #TR_LM+LM_ZOOM]
    mov w9, #1
    str x9, [sp, #TR_LM+LM_SKIP]
    FIELD "destination"
    b.ne 1f
    add x0, sp, #TR_JV
    add x1, sp, #TR_DEST
    mov x2, #256
    bl _json_str
    cmp x0, #0
    b.le 8f
    add x9, sp, #TR_DEST
    str x9, [sp, #TR_LM+LM_DEST]
1:  FIELD "decoration"
    b.ne 2f
    add x0, sp, #TR_JV
    add x1, sp, #TR_DECOR
    mov x2, #256
    bl _json_str
    cmp x0, #0
    b.le 8f
    add x9, sp, #TR_DECOR
    str x9, [sp, #TR_LM+LM_DECOR]
2:  FIELD "zoom"
    b.ne 3f
    add x0, sp, #TR_JV
    add x1, sp, #TR_U
    bl _json_u64
    cbz w0, 3f
    ldr w9, [sp, #TR_U]
    str w9, [sp, #TR_LM+LM_ZOOM]
3:  FIELD "search_radius"
    b.ne 4f
    add x0, sp, #TR_JV
    add x1, sp, #TR_U
    bl _json_u64
    cbz w0, 4f
    ldr w9, [sp, #TR_U]
    str w9, [sp, #TR_LM+LM_RADIUS]
4:  FIELD "skip_existing_chunks"
    b.ne 5f
    ldr x9, [sp, #TR_JV+JV_PTR]
    ldrb w9, [x9]
    cmp w9, #'f'
    cset w9, ne
    str w9, [sp, #TR_LM+LM_SKIP]
5:  mov x0, #0
    mov x1, sp
    mov x2, x21
    mov x3, x19
    bl _mf_make
    LEAVE
8:  mov w0, #0
    LEAVE

; _mw_search, Lsearch: _sg_locate with its arguments and its answer
.set SR_ARGS, 0                 ; x0..x7
.set SR_RES, 64
.set SR_DONE, 68
.set SR_ATTR, 80                ; pthread_attr_t
.set SR_THREAD, 144
.set SR_SIZE, 160
.set STACK_BYTES, 0x100000      ; as the workers of jobs.s, which make structures too
.set QOS_USER_INITIATED, 0x19
FN _mw_search
Lsearch:
    LDX 9, _mw_frame_fn
    cbz x9, Lhere
    LDW 9, _mw_on
    cbz w9, Lhere
    ENTER SR_SIZE
    stp x0, x1, [sp, #SR_ARGS]
    stp x2, x3, [sp, #SR_ARGS+16]
    stp x4, x5, [sp, #SR_ARGS+32]
    stp x6, x7, [sp, #SR_ARGS+48]
    str xzr, [sp, #SR_RES]
    bl _rt_time_ns
    LDX 9, _mw_grace
    add x20, x0, x9
    add x0, sp, #SR_ATTR
    bl _pthread_attr_init
    add x0, sp, #SR_ATTR
    mov x1, #STACK_BYTES
    bl _pthread_attr_setstacksize
    add x0, sp, #SR_ATTR
    mov w1, #QOS_USER_INITIATED
    mov w2, #0
    bl _pthread_attr_set_qos_class_np
    add x0, sp, #SR_THREAD
    add x1, sp, #SR_ATTR
    ADR x2, Lsearcher
    mov x3, sp
    bl _pthread_create
    mov w21, w0
    add x0, sp, #SR_ATTR
    bl _pthread_attr_destroy
    cbnz w21, 8f                    ; no thread: here, then
    add x22, sp, #SR_DONE
1:  ldar w9, [x22]
    cbnz w9, 4f
    bl _rt_time_ns
    cmp x0, x20
    b.hs 2f
    mov w0, #100
    bl _usleep
    b 1b
2:  STW zr, _mw_on, x9
3:  LDX 9, _mw_frame_fn
    blr x9
    ldar w9, [x22]
    cbz w9, 3b
    mov w9, #1
    STW 9, _mw_on, x10
4:  ldr x0, [sp, #SR_THREAD]
    mov x1, #0
    bl _pthread_join
    ldr w0, [sp, #SR_RES]
    LEAVE
8:  ldp x0, x1, [sp, #SR_ARGS]
    ldp x2, x3, [sp, #SR_ARGS+16]
    ldp x4, x5, [sp, #SR_ARGS+32]
    ldp x6, x7, [sp, #SR_ARGS+48]
    bl _sg_locate
    LEAVE
Lhere:
    b _sg_locate

; Lsearcher(SR*): the thread
Lsearcher:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldp x0, x1, [x19, #SR_ARGS]
    ldp x2, x3, [x19, #SR_ARGS+16]
    ldp x4, x5, [x19, #SR_ARGS+32]
    ldp x6, x7, [x19, #SR_ARGS+48]
    bl _sg_locate
    str w0, [x19, #SR_RES]
.ifdef HARNESS
    LDW 0, _mw_slow
    bl _usleep
.endif
    add x9, x19, #SR_DONE
    mov w10, #1
    stlr w10, [x9]
    mov x0, #0
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _mf_make(-, const LM*, const f64 pos[3], SK *stack) -> w0 1 when the stack is a map of the nearest one now, 0: it is as it was
.set MM_WANT, 0
.set MM_OUT, MAXSD              ; i32 structure, x, y, z
.set MM_VAL, MAXSD+16           ; the mark as NBT
.set MM_ED, MM_VAL+352
.set MM_ID, MM_ED+2*ED_SIZE
.set MM_BYTES, MM_ID+16
FN _mf_make
    ENTER MM_BYTES
    mov x19, x1
    mov x20, x3
    ldr d0, [x2]
    ldr d1, [x2, #16]
    fcvtms w21, d0
    fcvtms w22, d1
    bl _gen_world
    cbz x0, 8f
    mov x23, x0
    ldr x9, [x23, #WG_STRUCT]
    cbz x9, 8f
    ldr w9, [x9, #SG_NSD]
    cmp w9, #MAXSD
    b.hi 8f
    ldr x0, [x19, #LM_DECOR]        ; it goes into a buffer
    bl _strlen
    cmp x0, #256
    b.hi 8f
    mov x9, sp
    movi v0.2d, #0
    .rept MAXSD/32
    stp q0, q0, [x9], #32
    .endr
    mov x0, x23
    ldr x1, [x19, #LM_DEST]
    mov x2, sp
    bl _sg_want
    cbz w0, 8f
    ldr w9, [x19, #LM_SKIP]
    cbz w9, 1f
    mov x0, x23
    bl Lread
1:  bl _gen_lend
    cbz x0, 8f
    mov x24, x0
    mov x25, x1
    mov x1, sp
    mov w2, w21
    mov w3, w22
    ldr w4, [x19, #LM_RADIUS]
    ldr w9, [x19, #LM_SKIP]
    ADR x5, Lknown
    cmp w9, #0
    csel x5, x5, xzr, ne
    mov x6, #0
    add x7, sp, #MM_OUT
    bl Lsearch
    mov w26, w0
    cbz w26, 2f
    ldr w0, [sp, #MM_OUT+4]
    ldr w1, [sp, #MM_OUT+12]
    ldr w2, [x19, #LM_ZOOM]
    mov w9, #4                      ; MapItemSavedData.createFresh takes no more
    cmp w2, w9
    csel w2, w2, w9, lo
    ldr w3, [x23, #WG_DIM]
    bl _maps_fresh
    mov x27, x0
    ldr w9, [x27, #MD_FLAGS]
    orr w9, w9, #MDF_UNLIMITED
    str w9, [x27, #MD_FLAGS]
    mov x0, x23
    mov x1, x24
    mov x2, x27
    bl Lwet
    ldr x0, [x27, #MD_COLORS]
    ADR x1, mf_wet
    bl _mf_draw
2:  mov x0, x25
    bl _gen_return
    cbz w26, 8f
    ldr w9, [x19, #LM_SKIP]
    cbz w9, 3f
    mov x0, x23
    add x1, sp, #MM_OUT
    bl Lnote
    ; {"+": {type, x, z, rotation: 180}}
3:  add x28, sp, #MM_VAL
    mov w9, #TAG_COMPOUND
    ADR x10, Lmark1
    ldp x11, x12, [x10]             ; compound "+", string "type"
    stp x11, x12, [x28]
    ldr x0, [x19, #LM_DECOR]
    bl _strlen
    mov x26, x0
    rev16 w9, w26
    strh w9, [x28, #11]
    add x0, x28, #13
    ldr x1, [x19, #LM_DECOR]
    mov x2, x26
    bl _memcpy
    add x9, x28, #13
    add x9, x9, x26
.irp n, x, z
    mov w10, #6                     ; double
    strb w10, [x9], #1
    mov w10, #0x0100
    strh w10, [x9], #2
    mov w10, #'\n'
    strb w10, [x9], #1
    .ifc \n, x
    ldr w10, [sp, #MM_OUT+4]
    .else
    ldr w10, [sp, #MM_OUT+12]
    .endif
    scvtf d0, w10
    fmov x10, d0
    rev x10, x10
    str x10, [x9], #8
.endr
    ADR x10, Lmark2
    ldp x11, x12, [x10]             ; float "rotation" 180, and two ends
    stp x11, x12, [x9]
    ldrb w11, [x10, #16]
    strb w11, [x9, #16]
    add x9, x9, #17
    sub x11, x9, x28                ; its length
    ldr w10, [x27, #MD_ID]
    rev w10, w10
    str w10, [sp, #MM_ID]
    add x1, sp, #MM_ED
    CSTR x9, "minecraft:map_id"
    add x10, sp, #MM_ID
    stp x9, x10, [x1]
    mov x9, #4
    mov x10, #TAG_INT
    stp x9, x10, [x1, #16]
    CSTR x9, "minecraft:map_decorations"
    stp x9, x28, [x1, #ED_SIZE]
    mov x10, #TAG_COMPOUND
    stp x11, x10, [x1, #ED_SIZE+16]
    mov x0, x20
    mov w2, #2
    bl _work_edit
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
.section __TEXT,__const
.p2align 3
Lmark1: .byte 10, 0, 1, '+', 8, 0, 4, 't', 'y', 'p', 'e', 0, 0, 0, 0, 0
Lmark2: .byte 5, 0, 8, 'r', 'o', 't', 'a', 't', 'i', 'o', 'n', 0x43, 0x34, 0, 0, 0, 0
.text
.p2align 2

; Lwet(const WG*, WT*, const MD*): mf_wet, the biome at sea level under every pixel
Lwet:
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w0, #4                      ; worldgen/biome
    CSTR x1, "minecraft:water_on_map_outlines"
    bl _tag_find
    mov w22, w0
    mov x0, x20
    bl _sg_worker
    mov x23, x0
    ldp w9, w10, [x21, #MD_CX]
    ldr w24, [x21, #MD_SCALE]
    mov w11, #1
    lsl w11, w11, w24
    sdiv w9, w9, w11
    sdiv w10, w10, w11
    sub w25, w9, #GRID/2
    sub w26, w10, #GRID/2
    ADR x27, mf_wet
    mov w28, #0                     ; row << 8 | column
1:  mov w0, #0
    tbnz w22, #31, 2f
    cbz x23, 2f
    mov x0, x19
    add w1, w25, w28, uxtb
    ldr w2, [x19, #WG_SEA]
    add w3, w26, w28, lsr #8
    lsl w1, w1, w24
    lsl w3, w3, w24
    mov x4, sp
    bl _cl_zoom
    mov x0, x23
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    bl _sg_biome
    mov w1, w0
    mov w0, w22
    bl _tag_has
2:  strb w0, [x27], #1
    add w28, w28, #1
    tbz w28, #7, 1b
    add w28, w28, #GRID
    lsr w9, w28, #8
    cmp w9, #GRID
    b.lo 1b
    LEAVE

; _mf_draw(u8 colours[128][128], const u8 wet[128][128]): MapItem.renderBiomePreviewMap. Water in orange waves, its shore brown;
; the outermost pixels stay empty. The colours are clear before
FN _mf_draw
    ENTER
    mov x19, x0
    mov x20, x1
    mov w22, #1                     ; z
1:  scvtf d0, w22                   ; the wave of the row
    bl _jm_sin
    fmov s1, #7.0
    fmul s0, s0, s1
    fcvtzs w23, s0
    mov w21, #1                     ; x
2:  add x9, x20, x22, lsl #7
    add x9, x9, x21
    ldurb w10, [x9, #-GRID-1]       ; how many of the eight around it are wet
    ldurb w11, [x9, #-GRID]
    add w10, w10, w11
    ldurb w11, [x9, #-GRID+1]
    add w10, w10, w11
    ldurb w11, [x9, #-1]
    add w10, w10, w11
    ldrb w11, [x9, #1]
    add w10, w10, w11
    ldrb w11, [x9, #GRID-1]
    add w10, w10, w11
    ldrb w11, [x9, #GRID]
    add w10, w10, w11
    ldrb w11, [x9, #GRID+1]
    add w10, w10, w11
    ldrb w11, [x9]
    cbz w11, 5f
    mov w12, #ORANGE<<2|LOWEST
    cmp w10, #7
    b.hi 3f
    mov w13, #ORANGE<<2|NORMAL
    mov w14, #ORANGE<<2|LOW
    cmp w10, #1
    csel w12, w14, w12, hi
    cmp w10, #5
    csel w12, w13, w12, hi
    b 7f
3:  tbnz w22, #0, 8f                ; open water: every second row
    add w9, w21, w23
    mov w10, #8
    sdiv w9, w9, w10
    mov w10, #5
    sdiv w11, w9, w10
    msub w9, w11, w10, w9
    ADR x10, Lwave
    cmp w9, #5
    b.hs 7f
    ldrb w12, [x10, w9, uxtw]
    b 7f
5:  cbz w10, 8f
    mov w12, #BROWN<<2|LOWEST
    mov w13, #BROWN<<2|NORMAL
    cmp w10, #3
    csel w12, w13, w12, hi
7:  add x9, x19, x22, lsl #7
    strb w12, [x9, x21]
8:  add w21, w21, #1
    cmp w21, #GRID-1
    b.lo 2b
    add w22, w22, #1
    cmp w22, #GRID-1
    b.lo 1b
    LEAVE
.section __TEXT,__const
Lwave: .byte ORANGE<<2|LOW, ORANGE<<2|NORMAL, ORANGE<<2|HIGH, ORANGE<<2|NORMAL, ORANGE<<2|LOW
.text
.p2align 2

; ---------------------------------------------------------------- what maps pointed at

; Lknown(-, w1 structure, w2 cx, w3 cz) -> w0 1: a map had it already. Leaf
Lknown:
    LDX 9, mf_refs
    LDW 10, mf_n
1:  cbz w10, 2f
    sub w10, w10, #1
    ldp w11, w12, [x9]
    ldr w13, [x9, #RF_CZ]
    add x9, x9, #RF_SIZE
    cmp w11, w1
    ccmp w12, w2, #0, eq
    ccmp w13, w3, #0, eq
    b.ne 1b
    mov w0, #1
    ret
2:  mov w0, #0
    ret

; Lpath(char out[PATH_CAP], w1 LVL_DIM) -> w0 > 0. Horizon's own file, so that both know what the other's maps showed
Lpath:
    stp x29, x30, [sp, #-128]!
    mov x29, sp
    str x0, [sp, #112]
    cmp w1, #2
    b.hi 8f
    ADR x9, dims
    ldr x9, [x9, w1, uxtw #3]
    str x9, [sp, #-16]!
    add x0, x29, #16
    mov x1, #96
    CSTR x2, "data/horizon_structure_references_minecraft_%s.json"
    bl _snprintf
    mov sp, x29
    ldr x0, [sp, #112]
    mov x1, #PATH_CAP
    mov w2, #SP_ROOT
    add x3, sp, #16
    bl _save_path
    ldp x29, x30, [sp], #128
    ret
8:  mov w0, #-1
    ldp x29, x30, [sp], #128
    ret

; Lput(w0 structure, w1 cx, w2 cz)
Lput:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w1, w19
    mov w2, w20
    mov w3, w21
    bl Lknown
    cbnz w0, 9f
    LDW 22, mf_n
    add w9, w22, #1
    mov w10, #RF_SIZE
    umull x1, w9, w10
    LDX 0, mf_refs
    bl _realloc
    STX 0, mf_refs, x9
    mov w10, #RF_SIZE
    umaddl x9, w22, w10, x0
    stp w19, w20, [x9]
    str w21, [x9, #RF_CZ]
    add w22, w22, #1
    STW 22, mf_n, x9
9:  LEAVE

; Lread(const WG*): the list of the dimension, [["name",x,z],...], once
Lread:
    ENTER PATH_CAP+16
    mov x19, x0
    ldr w20, [x19, #WG_DIM]
    LDW 9, mf_dim
    add w10, w20, #1
    cmp w9, w10
    b.eq 9f
    STW 10, mf_dim, x9
    STW zr, mf_n, x9
    mov x0, sp
    mov w1, w20
    bl Lpath
    cmp w0, #0
    b.le 9f
    mov x0, sp
    add x1, sp, #PATH_CAP
    bl _rt_read_file
    cbz x0, 9f
    mov x21, x0                     ; the text, x22 where it ends
    ldr x9, [sp, #PATH_CAP]
    add x22, x0, x9
    mov x23, x0
1:  bl Lquote                       ; the name
    b.hs 8f
    mov x24, x23
    bl Lquote
    b.hs 8f
    strb wzr, [x23, #-1]
    bl Lnumber
    mov w25, w0
    bl Lnumber
    mov w26, w0
    mov x0, x19
    mov x1, x24
    bl _sg_find
    tbnz w0, #31, 1b
    mov w1, w25
    mov w2, w26
    bl Lput
    b 1b
8:  mov x0, x21
    bl _free
9:  LEAVE
; behind the next quote; hs at the end. Leaf, on x22 and x23
Lquote:
1:  cmp x23, x22
    b.hs 2f
    ldrb w9, [x23], #1
    cmp w9, #'"'
    b.ne 1b
    cmn xzr, xzr                    ; lo
2:  ret
; -> w0 the next whole number. Leaf, on x22 and x23
Lnumber:
    mov w0, #0
    mov w10, #0                     ; minus
    mov w11, #0                     ; digits seen
1:  cmp x23, x22
    b.hs 3f
    ldrb w9, [x23]
    sub w12, w9, #'0'
    cmp w12, #9
    b.hi 2f
    mov w11, #10
    madd w0, w0, w11, w12
    add x23, x23, #1
    b 1b
2:  cbnz w11, 3f
    cmp w9, #'"'                    ; no number before the next name
    b.eq 3f
    cmp w9, #'-'
    csinc w10, w10, wzr, ne
    add x23, x23, #1
    b 1b
3:  cmp w10, #0
    cneg w0, w0, ne
    ret

; Lnote(const WG*, const i32 found[4]): remembers it and writes the list
Lnote:
    ENTER PATH_CAP
    mov x19, x0
    mov x20, x1
    ldr w0, [x20]
    ldr w1, [x20, #4]
    ldr w2, [x20, #12]
    asr w1, w1, #4
    asr w2, w2, #4
    bl Lput
    mov x0, sp
    ldr w1, [x19, #WG_DIM]
    bl Lpath
    cmp w0, #0
    b.le 9f
    LDW 21, mf_n
    mov w9, #160                    ; a name and two numbers
    umull x0, w21, w9
    add x0, x0, #16
    bl _malloc
    mov x22, x0
    mov w9, #'['
    strb w9, [x22]
    add x23, x22, #1
    LDX 24, mf_refs
1:  cbz w21, 2f
    sub w21, w21, #1
    mov x0, x19
    ldr w1, [x24]
    bl _sg_name
    ldpsw x9, x10, [x24, #RF_CX]
    add x24, x24, #RF_SIZE
    sub sp, sp, #32
    stp x0, x9, [sp]
    mov w11, #','
    cmp w21, #0
    csel w11, w11, wzr, ne
    str x10, [sp, #16]
    str w11, [sp, #24]
    mov x0, x23
    mov x1, #160
    CSTR x2, "[\"%.110s\",%ld,%ld]"
    bl _snprintf
    ldr w11, [sp, #24]
    add sp, sp, #32
    add x23, x23, w0, sxtw
    cbz w11, 1b
    strb w11, [x23], #1
    b 1b
2:  mov w9, #']'
    strb w9, [x23], #1
    mov x0, sp                      ; the folder is there in every world, but not in one just made
    mov w1, #'/'
    bl _strrchr
    strb wzr, [x0]
    mov x25, x0
    mov x0, sp
    bl _rt_mkdirs
    mov w9, #'/'
    strb w9, [x25]
    mov x0, sp
    mov x1, x22
    sub x2, x23, x22
    bl _rt_write_file
    mov x0, x22
    bl _free
9:  LEAVE

.ifdef HARNESS
; ---- test builds: does a frame inside a tick change what the tick reads? ----
;   _mw_before(const PL*), _mw_after(const PL*)   around such a frame
;   _mw_bad      u32: frames after which the level, the player, the menu, an entity or a block entity nearby was not as before
;   _mw_map(cstr file)   which 16 bytes of the program's own data any of them changed: u64 offsets from its data segment.
;                With a list of names that shows every variable, also those of the threads
;   _mw_slow     u32 microseconds a search takes longer, to see what happens meanwhile
.globl _mw_bad, _mw_slow
.zerofill __DATA,__common,_mw_slow,4,2
.zerofill __DATA,__common,_mw_bad,4,2
.zerofill __DATA,__bss,mw_seg,8,3
.zerofill __DATA,__bss,mw_len,8,3
.zerofill __DATA,__bss,mw_copy,8,3
.zerofill __DATA,__bss,mw_bits,8,3      ; a byte for each 16
.zerofill __DATA,__bss,mw_core,8,3      ; a byte for each page
.zerofill __DATA,__bss,mw_sum,8,3
.zerofill __DATA,__bss,mw_pl,8,3
.set PAGE, 16384
.section __DATA,__const
.p2align 3
mw_parts:
    .quad _lvl_main, LVL_SIZE, _sv_vit, VT_SIZE, _sv_menu, MN_SIZE, _sv_inv, IV_SIZE, _sv_hand, 176, _ent_g, 8704, _sv_open, 4, _sv_dead, 4, 0, 0
.text
.p2align 2
; Lcrc(x0 sum, x1 bytes, x2 how many, whole words) -> x0
Lcrc:
1:  cmp x2, #8
    b.lo 2f
    ldr x9, [x1], #8
    crc32x w0, w0, x9
    sub x2, x2, #8
    b 1b
2:  cbz x2, 3f
    ldr w9, [x1]
    crc32w w0, w0, w9
3:  ret
Lmw_ent:                            ; (EN*, sum*)
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x1
    mov x1, x0
    ldr x0, [x19]
    mov x2, #EN_SIZE
    bl Lcrc
    str x0, [x19]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; Lmw_sum(const PL*) -> x0
Lmw_sum:
    ENTER 16
    mov x1, x0
    mov x21, x0
    mov x0, #0
    mov x2, #PL_SIZE
    bl Lcrc
    ADR x20, mw_parts
1:  ldp x1, x2, [x20], #16
    cbz x1, 2f
    bl Lcrc
    b 1b
2:  str x0, [sp]
    ADR x0, _lvl_main
    ADR x1, Lmw_ent
    mov x2, sp
    bl _ent_each
    ldr d0, [x21]
    ldr d1, [x21, #16]
    fcvtms w22, d0
    fcvtms w23, d1
    asr w22, w22, #4
    asr w23, w23, #4
    mov w24, #0
3:  mov w9, #5
    udiv w10, w24, w9
    msub w11, w10, w9, w24
    add w0, w22, w11
    sub w0, w0, #2
    add w1, w23, w10
    sub w1, w1, #2
    bl _world_get_chunk
    cbz x0, 5f
    ldr x25, [x0, #CH_BE]
4:  cbz x25, 5f
    ldr x0, [sp]
    mov x1, x25
    mov x2, #BE_ITEMS
    bl Lcrc
    str x0, [sp]
    ldr x25, [x25, #BE_NEXT]
    b 4b
5:  add w24, w24, #1
    cmp w24, #25
    b.lo 3b
    ldr x0, [sp]
    LEAVE

FN _mw_before
    ENTER 16
    mov x26, x0
    ADR x19, mw_seg
    ldr x9, [x19]
    cbnz x9, 1f
    adrp x0, __mh_execute_header@GOTPAGE
    ldr x0, [x0, __mh_execute_header@GOTPAGEOFF]
    CSTR x1, "__DATA"
    mov x2, sp
    bl _getsegmentdata
    str x0, [x19]
    ldr x20, [sp]
    ADR x9, mw_len
    str x20, [x9]
    mov x0, x20
    bl _malloc
    ADR x9, mw_copy
    str x0, [x9]
    lsr x0, x20, #4
    mov x1, #1
    bl _calloc
    ADR x9, mw_bits
    str x0, [x9]
    lsr x0, x20, #14
    add x0, x0, #1
    bl _malloc
    ADR x9, mw_core
    str x0, [x9]
1:  mov x0, x26
    bl Lmw_sum
    ADR x9, mw_sum
    str x0, [x9]
    ldr x19, [x19]
    LDX 20, mw_len
    LDX 21, mw_copy
    LDX 22, mw_core
    mov x0, x19
    mov x1, x20
    mov x2, x22
    bl _mincore                     ; what was never touched stays so
    mov x23, #0
2:  lsr x9, x23, #14
    ldrb w9, [x22, x9]
    tbz w9, #0, 3f
    add x0, x21, x23
    add x1, x19, x23
    mov x2, #PAGE
    bl _memcpy
3:  add x23, x23, #PAGE
    cmp x23, x20
    b.lo 2b
    LEAVE

FN _mw_after
    ENTER
    mov x26, x0
    LDX 19, mw_seg
    LDX 20, mw_len
    LDX 21, mw_copy
    LDX 22, mw_core
    LDX 24, mw_bits
    mov x23, #0
2:  lsr x9, x23, #14
    ldrb w9, [x22, x9]
    tbz w9, #0, 5f
    add x10, x21, x23
    add x11, x19, x23
    add x12, x24, x23, lsr #4
    mov w13, #PAGE/16
3:  ldp x14, x15, [x10], #16
    ldp x16, x17, [x11], #16
    cmp x14, x16
    ccmp x15, x17, #0, eq
    b.eq 4f
    mov w9, #1
    strb w9, [x12]
4:  add x12, x12, #1
    subs w13, w13, #1
    b.ne 3b
5:  add x23, x23, #PAGE
    cmp x23, x20
    b.lo 2b
    mov x0, x26
    bl Lmw_sum
    LDX 9, mw_sum
    cmp x0, x9
    b.eq 6f
    ADR x9, _mw_bad
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
6:  LEAVE

FN _mw_map
    ENTER 16
    CSTR x1, "w"
    bl _fopen
    cbz x0, 9f
    mov x19, x0
    LDX 20, mw_len
    LDX 21, mw_bits
    mov x22, #0
1:  cmp x22, x20
    b.hs 3f
    lsr x9, x22, #4
    ldrb w9, [x21, x9]
    cbz w9, 2f
    str x22, [sp]
    mov x0, sp
    mov x1, #8
    mov x2, #1
    mov x3, x19
    bl _fwrite
2:  add x22, x22, #16
    b 1b
3:  mov x0, x19
    bl _fclose
9:  LEAVE
.endif
