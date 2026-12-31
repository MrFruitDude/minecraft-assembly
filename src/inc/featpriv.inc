; Private to decorate.s, feat_eval.s, feat_ore.s and feat_tree.s. Others use feature.inc.
.ifndef FEATPRIV_INC
.set FEATPRIV_INC, 1
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "worldgen.inc"
.include "feature.inc"

; Every compiled object starts with the address of its evaluator, called with
; (x0 DW*, x1 XR*, x2 object, w3 x, w4 y, w5 z, w6 ...).
.set OB_FN, 0
; int, float and height providers: the bounds, a constant has both equal
.set IP_MIN, 8          ; i32, i32, f32 for floats
.set IP_MAX, 12
.set IP_A, 16           ; two words of the kind's own
.set IP_B, 20
.set IP_PTR, 24
.set IP_SIZE, 32
; weighted list inside an object
.set WL_N, 16           ; u32 entries
.set WL_TOTAL, 20       ; u32 sum of the weights
.set WL_ENT, 24         ; {u32 running sum, u32 value, ptr} per entry
.set WLE_SIZE, 16

; block sets: u64[DD_NWORDS]
.set DD_NWORDS, 64      ; u32 words of a block set
.set DD_BWORDS, 68      ; u32 words per entry of DD_BMASK
.set DD_PLACED, 72      ; PF*[MAXREG]: placed features by registry id, NULL until somebody asks for one
.set DD_FEATS, 80       ; CF*[MAXREG]: configured features
.set DD_CAVE, 88        ; u32 state cave_air
.set MAXREG, 1024
.set DD_NBIOMES, 92     ; u32
.set DD_BMASK, 96       ; u64[DD_BWORDS] per biome and step: features of the biome, index (biome*nsteps + step)
.set DD_TEMP, 104       ; TN*: temperature noises
.set DD_CTX, 112        ; i32 lowest y, height and sea level that height anchors count from
.set DD_BLOCK, 128      ; the current memory block: next free byte, bytes left
.set DD_LEFT, 136
.set DD_MEM, 144        ; u64 bytes taken in all
.set DD_BIOMES, 152     ; const BI*
.set DD_STATES, 160     ; const ST*
.set DD_BLOCKS, 168     ; const BK*
.set DD_SNOW, 176       ; u32 default states of snow and bedrock
.set DD_BEDROCK, 180
.set DD_QUIET, 184       ; u8[2] per state: what updateShape does (feat_surv.s)

; DW, private part
.set DW_X0, 120         ; i32 lowest block x and z of the nine chunks
.set DW_Z0, 124
.set DW_FP, 264         ; frame that _dc_fail returns through, 0 = none
.set DW_SEED, 280       ; i64 decoration seed of the chunk
.set DW_TMP, 288        ; scratch: base, next free byte, end
.set DW_TMPTOP, 296
.set DW_TMPEND, 304
.set DW_CHUNKS, 320     ; u64 chunks and features done, for statistics
.set DW_NFEAT, 328
.set DW_CAVE, 200       ; u32 states cave_air and air
.set DW_AIR, 204
.set DW_GEN, 336         ; u32 1 inside _dc_chunk: ticks asked for start at once (dc_tick)
.set DW_BX, 344         ; private to feat_surv.s. sgplace.s swaps BX_GEN in it: test/sg_place.py after a change here

.set SFL_PPSELF, 1<<30  ; marks its own position for a later update (mushrooms)
.set SFL_PPABOVE, 1<<31 ; marks the block above (soul sand, magma)

; PL: one run of a placed feature's modifiers. A modifier gets (x0 DW*, x1 XR*, x2 object, w3 x, w4 y, w5 z,
; x6 PL*, w7 number of the next modifier) and calls or jumps to pl_next once per position it gives -> w0 any placed.
.set PL_PF, 0           ; PF*
.set PL_TOP, 8          ; PF* for the biome filter, 0 in a nested feature
.set PL_SIZE, 16

; TN: temperature noises, PN[5]: three of the frozen modifier, biome info, height
.set TN_INFO, 3*PN_SIZE
.set TN_HEIGHT, 4*PN_SIZE
.set TN_SIZE, 5*PN_SIZE

; DS: features of a step, in order
.set DS_N, 0            ; u32
.set DS_LIST, 8         ; PF**
.set DS_SIZE, 16

; PF: a placed feature
.set PF_NMODS, 0        ; u32 modifiers
.set PF_INDEX, 4        ; u32 scratch of the feature sort
.set PF_CF, 8           ; CF*
.set PF_NAME, 16        ; cstr or NULL
.set PF_BIOMES, 24      ; u64[4]: biomes that list this feature (for the biome filter)
.set PF_MODS, 56        ; object*[]
; CF: a configured feature
.set CF_PLACE, 0        ; place function
.set CF_CFG, 8
.set CF_NAME, 16        ; type name
.set CF_SIZE, 32

; out = next long of the XR at p. Uses x9-x11, \out must not be one of them.
.macro XRN out, p
    ldp x9, x10, [\p, #XR_LO]
    add \out, x9, x10
    ror \out, \out, #(64-17)
    add \out, \out, x9
    eor x10, x10, x9
    ror x11, x9, #(64-49)
    eor x11, x11, x10
    eor x11, x11, x10, lsl #21
    ror x10, x10, #(64-28)
    stp x11, x10, [\p, #XR_LO]
.endm

; An entry of a table of types: name and compile function. End a table with TYPEND.
.macro TYP name, fn
    .section __TEXT,__cstring,cstring_literals
Ltyp\@: .asciz "minecraft:\name"
    .section __DATA,__const
    .quad Ltyp\@, \fn
.endm
.macro TYPEND
    .quad 0, 0
    .text
.endm

; x0 = new object of \size bytes whose evaluator is \fn. DD* in \dd.
.macro NEWOBJ dd, size, fn
    mov x0, \dd
    mov w1, #\size
    ADR x2, \fn
    bl _dk_obj
.endm
; Field of the JSON object \jn: \get is _jd_i32, _jd_f32, ... Panics when it is missing.
.macro JGET jn, key, get
    mov x0, \jn
    CSTR x1, "\key"
    bl _jd_need
    bl \get
.endm
; Optional field: x0 = JN* or NULL
.macro JOPT jn, key
    mov x0, \jn
    CSTR x1, "\key"
    bl _jd_get
.endm
; x1 = JN* of a required field, x0 = \dd: ready for an _fc_* call
.macro JARG dd, jn, key
    mov x0, \jn
    CSTR x1, "\key"
    bl _jd_need
    mov x1, x0
    mov x0, \dd
.endm
.endif
