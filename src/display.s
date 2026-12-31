; Text, block and item displays: what they show, how they glide and change shape, their tags in a save, and what a server
; says of them. entmodel.s draws them from _disp_shown.
; Ported from reference/horizon crates/horizon-client/src: game/entities/text_displays.rs (RemoteTextDisplay), text_display.rs
; (TextDisplayData, display_data, text_display_data, transformation), game/world/persist/display.rs (write_display_nbt),
; game/world/persist.rs (transformation_tag) and crates/horizon-assets/src/math.rs (svd_decompose, normalize_quaternion,
; quaternion_from_axis_angle).
;
;   _display_init() -> 0 or -1               after _entsave_init
;   _disp_born(EN*)                          a server put it into the world: nothing is known of it yet
;   _disp_meta(EN*, w1 index, w2 serializer, x3 const u64 fields[])   an entry of its data (8 to 27) from a server
;   _disp_advance(EN*, w1 1 = it rides something)   a tick of one that a server moves; EN_POS and EN_YAW are where it heads
;   _disp_shown(const EN*, DSH *out, s0 partial, s1 yaw, s2 pitch of the camera) -> w0 1, 0 it is no display
;   _disp_seat(const EN*, f64 now[3], f64 before[3]) -> w0 1: where it is in this and in the last tick
;   _disp_clear()                            forgets all
; Main thread. A record is found by the UUID, because /data takes an entity away and puts it back with other data. EN_POS is
; always where a display belongs; on its way there it is only in its record.
; An item display's stack is EN_STACK. docs/PARITY-entmodel.md has what is missing.
; Another file gets only the constants with  .set DISPLAY_DEFS_ONLY, 1  and  .include "../display.s"

; DSH: what is to be drawn
.set DSH_MX, 0                       ; f32[16], by columns: its shape, without where it is
.set DSH_POS, 64                     ; f64[3]
.set DSH_BRIGHT, 88                  ; i32 block light << 4 | sky light << 20, -1 = as bright as it is there
.set DSH_KIND, 92                    ; u32 DK_*
.set DSH_STATE, 96                   ; i32 block state, -1 none
.set DSH_CTX, 100                    ; u32 how the item is held: 0 none, 1 and 2 third person left and right, 3 and 4 first person,
.set DSH_TEXT, 104                   ; CT* or 0                             5 head, 6 gui, 7 ground, 8 fixed, 9 on_shelf
.set DSH_LINEW, 112                  ; i32
.set DSH_BACK, 116                   ; u32 ARGB
.set DSH_OPAC, 120                   ; i32 -128..127, a byte
.set DSH_FLAGS, 124                  ; u32 DTF_*
.set DSH_SRAD, 128                   ; f32
.set DSH_SSTR, 132                   ; f32
.set DSH_RANGE, 136                  ; f32
.set DSH_WIDTH, 140                  ; f32, 0 = it is never out of view to the side
.set DSH_HEIGHT, 144                 ; f32
.set DSH_GLOW, 148                   ; i32 RGB, -1 = its team's
.set DSH_ORDER, 152                  ; u64: the order in which displays came into the world
.set DSH_FINITE, 160                 ; u32 1 = DSH_MX has only numbers in it
.set DSH_SIZE, 176
.set DK_TEXT, 0
.set DK_BLOCK, 1
.set DK_ITEM, 2
.set DTF_SHADOW, 1
.set DTF_THROUGH, 2
.set DTF_DEFBACK, 4                 ; the background of the options
.set DTF_LEFT, 8
.set DTF_RIGHT, 16

.ifndef DISPLAY_DEFS_ONLY
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "score.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.set NW_BUF, 0
.set NW_SIZE, 32
.set NV_PTR, 0
.set NV_TYPE, 16
.set NV_COUNT, 20
.set NV_SIZE, 48
.set NI_SIZE, 32
.set TAG_FLOAT, 5
.set TAG_DOUBLE, 6
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10

; DD: the synched data
.set DD_DELAY, 0                    ; i32 8
.set DD_DUR, 4                      ; i32 9
.set DD_TELE, 8                     ; i32 10
.set DD_TRANS, 12                   ; f32[3] 11
.set DD_SCALE, 24                   ; f32[3] 12
.set DD_LEFT, 36                    ; f32[4] 13
.set DD_RIGHT, 52                   ; f32[4] 14
.set DD_BILL, 68                    ; u32 15
.set DD_BRIGHT, 72                  ; i32 16
.set DD_RANGE, 76                   ; f32 17
.set DD_SRAD, 80                    ; f32 18
.set DD_SSTR, 84                    ; f32 19
.set DD_WIDTH, 88                   ; f32 20
.set DD_HEIGHT, 92                  ; f32 21
.set DD_GLOW, 96                    ; i32 22
.set DD_LINEW, 100                  ; i32 24
.set DD_BACK, 104                   ; i32 25
.set DD_OPAC, 108                   ; i32 26
.set DD_FLAGS, 112                  ; u32 27
.set DD_STATE, 116                  ; i32 23 of a block display
.set DD_CTX, 120                    ; u32 24 of an item display
.set DD_NUMS, 128                   ; up to here only numbers
.set DD_TEXT, 128                   ; TX* or 0: 23 of a text display
.set DD_SIZE, 144
; TX: a text that more than one DD may have
.set TX_REFS, 0
.set TX_CT, 8
; DP: a display
.set DP_NEXT, 0
.set DP_EN, 8
.set DP_UUID, 16
.set DP_ID, 32
.set DP_KIND, 36
.set DP_BITS, 40
.set DPB_DIRTY, 0                    ; bits: what is shown changed
.set DPB_START, 1                    ; id 8 came
.set DPB_DUR, 2                      ; id 9 came
.set DPB_INIT, 3
.set DPB_RIDES, 4
.set DP_LAST, 44                    ; f32 lastProgress
.set DP_AGE, 48                     ; i64
.set DP_START, 56                   ; i64
.set DP_DURN, 64                    ; i32
.set DP_STEPS, 68                   ; i32
.set DP_ORDER, 72
.set DP_STAMP, 80                   ; LVL_TIME of its last tick
.set DP_LVL, 88
.set DP_POS, 96                     ; f64[3]
.set DP_PREV, 120
.set DP_TPOS, 144
.set DP_ROT, 168                    ; f32[2] yaw, pitch
.set DP_OROT, 176
.set DP_TROT, 184
.set DP_DATA, 192
.set DP_SHOWN, 336
.set DP_FROM, 480
.set DP_SIZE, 624
.set BUCKETS, 1024
.zerofill __DATA,__bss,dp_tab,BUCKETS*8,3
.zerofill __DATA,__bss,dp_count,4,2
.zerofill __DATA,__bss,dp_limit,4,2         ; so many records before the next sweep
.zerofill __DATA,__bss,dp_order,8,3
.zerofill __DATA,__bss,dp_types,12,2        ; entity types by DK_*
.globl _disp_records
.set _disp_records, dp_count

.section __TEXT,__const
.p2align 3
dd_new:
    .long 0, 0, 0
    .float 0, 0, 0,  1, 1, 1,  0, 0, 0, 1,  0, 0, 0, 1
    .long 0, -1
    .float 1, 0, 1, 0, 0
    .long -1, 200, 0x40000000, -1, 0, -1, 0, 0
    .quad 0, 0
.if . - dd_new - DD_SIZE
    .error "dd_new"
.endif
q_one:  .float 0, 0, 0, 1
.text
.p2align 2

.macro FC r, v
    .section __TEXT,__literal4,4byte_literals
    .p2align 2
lfc\@: .float \v
    .text
    adrp x17, lfc\@@PAGE
    ldr \r, [x17, lfc\@@PAGEOFF]
.endm

; _display_init() -> 0, or -1 when the pack knows no displays
FN _display_init
    ENTER
    CSTR x0, "text_display block_display item_display"
    ADR x1, _disp_nbt_read
    ADR x2, _disp_nbt_write
    mov w3, #0
    bl _entsave_register_named
    cmp w0, #3
    b.ne 8f
    ADR x20, dp_types
.irp n, text, block, item
    CSTR x0, "minecraft:\n\()_display"
    bl _ent_find
    str w0, [x20], #4
    ADR x1, _disp_tick
    ADR x2, _disp_hurt
    mov x3, #0
    bl _ent_register
.endr
    mov w0, #0
    LEAVE
8:  mov w0, #-1
    LEAVE

; ================================================================ records

; Lfind(x0 EN*) -> x0 DP* or 0. Leaf, keeps x1-x8
Lfind:
    ldp x9, x10, [x0, #EN_UUID]
    eor x11, x9, x9, lsr #32
    and x11, x11, #BUCKETS-1
    ADR x12, dp_tab
    ldr x12, [x12, x11, lsl #3]
1:  cbz x12, 2f
    ldp x13, x14, [x12, #DP_UUID]
    cmp x13, x9
    ccmp x14, x10, #0, eq
    b.eq 3f
    ldr x12, [x12]
    b 1b
3:  str x0, [x12, #DP_EN]
    ldr w9, [x0, #EN_ID]
    str w9, [x12, #DP_ID]
2:  mov x0, x12
    ret

; Lkind(x0 EN*) -> w9 DK_* or 3. Leaf, clobbers x10, x11
Lkind:
    ldr w10, [x0, #EN_TYPE]
    ADR x11, dp_types
    mov w9, #0
1:  ldr w12, [x11], #4
    cmp w12, w10
    b.eq 2f
    add w9, w9, #1
    cmp w9, #3
    b.lo 1b
2:  ret

; Lrec(x0 EN*) -> x0 DP*, a fresh one when there was none; w1 1 = it is fresh. 0 for what is no display
Lrec:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    bl Lfind
    mov w1, #0
    cbnz x0, 9f
    mov x0, x19
    bl Lkind
    mov x0, #0
    cmp w9, #3
    b.eq 9f
    ADR x9, dp_count
    ldr w10, [x9]
    ADR x11, dp_limit
    ldr w11, [x11]
    cmp w10, w11
    b.lo 1f
    ldr x0, [x19, #EN_LEVEL]
    bl Lsweep
1:  mov x0, #DP_SIZE
    bl _rt_alloc
    mov x20, x0
    str xzr, [x20, #DP_DATA+DD_TEXT]
    str xzr, [x20, #DP_SHOWN+DD_TEXT]
    ldp x9, x10, [x19, #EN_UUID]
    stp x9, x10, [x20, #DP_UUID]
    eor x11, x9, x9, lsr #32
    and x11, x11, #BUCKETS-1
    ADR x12, dp_tab
    add x12, x12, x11, lsl #3
    ldr x9, [x12]
    str x9, [x20]
    str x20, [x12]
    ADR x9, dp_count
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    mov x0, x20
    mov x1, x19
    bl Lfresh
    mov x0, x20
    mov w1, #1
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lfresh(x0 DP*, x1 EN*): as RemoteTextDisplay::new. Its UUID and place in the table stay
Lfresh:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x1
    ldr x0, [x19, #DP_DATA+DD_TEXT]
    bl Ltx_drop
    ldr x0, [x19, #DP_SHOWN+DD_TEXT]
    bl Ltx_drop
    mov x0, x20
    bl Lkind
    str w9, [x19, #DP_KIND]
    str x20, [x19, #DP_EN]
    ldr w9, [x20, #EN_ID]
    str w9, [x19, #DP_ID]
    mov w9, #1<<DPB_DIRTY
    str w9, [x19, #DP_BITS]
    str wzr, [x19, #DP_LAST]
    stp xzr, xzr, [x19, #DP_AGE]
    str xzr, [x19, #DP_DURN]        ; and DP_STEPS
    ADR x9, dp_order
    ldr x10, [x9]
    add x10, x10, #1
    str x10, [x9]
    str x10, [x19, #DP_ORDER]
    ldr x9, [x20, #EN_LEVEL]
    str x9, [x19, #DP_LVL]
    cbz x9, 1f
    ldr x9, [x9, #LVL_TIME]
1:  str x9, [x19, #DP_STAMP]
    ldp x9, x10, [x20, #EN_POS]
    ldr x11, [x20, #EN_POS+16]
    ldr x12, [x20, #EN_YAW]
.irp p, DP_POS, DP_PREV, DP_TPOS
    stp x9, x10, [x19, #\p]
    str x11, [x19, #\p+16]
.endr
    str x12, [x19, #DP_ROT]
    str x12, [x19, #DP_OROT]
    str x12, [x19, #DP_TROT]
    ADR x9, dd_new
.irp p, DP_DATA, DP_SHOWN, DP_FROM
  .irp o, 0, 32, 64, 96
    ldp q0, q1, [x9, #\o]
    stp q0, q1, [x19, #\p+\o]
  .endr
    ldr q0, [x9, #128]
    str q0, [x19, #\p+128]
.endr
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lsweep(x0 LVL* now): the records whose entity is gone. One that /data is just putting back is not gone
Lsweep:
    ENTER
    mov x19, x0
    ADR x20, dp_tab
    mov w21, #BUCKETS
1:  mov x22, x20
2:  ldr x23, [x22]
    cbz x23, 5f
    cbz x19, 3f
    ldr w0, [x23, #DP_ID]
    bl _ent_by_id
    ldr x9, [x23, #DP_EN]
    cmp x0, x9
    b.eq 4f
    ldr x9, [x23, #DP_LVL]
    cmp x9, x19
    b.ne 3f
    ldr x9, [x19, #LVL_TIME]
    ldr x10, [x23, #DP_STAMP]
    sub x9, x9, x10
    cmp x9, #1
    b.ls 4f
3:  ldr x9, [x23]
    str x9, [x22]
    ldr x0, [x23, #DP_DATA+DD_TEXT]
    bl Ltx_drop
    ldr x0, [x23, #DP_SHOWN+DD_TEXT]
    bl Ltx_drop
    mov x0, x23
    bl _rt_free
    ADR x9, dp_count
    ldr w10, [x9]
    sub w10, w10, #1
    str w10, [x9]
    b 2b
4:  mov x22, x23
    b 2b
5:  add x20, x20, #8
    subs w21, w21, #1
    b.ne 1b
    ADR x9, dp_count
    ldr w10, [x9]
    lsl w10, w10, #1
    add w10, w10, #64
    ADR x9, dp_limit
    str w10, [x9]
    LEAVE
; _disp_clear()
FN _disp_clear
    mov x0, #0
    b Lsweep

; Ltx_new(x0 CT* or 0) -> x0 TX* with one owner, 0 for 0
Ltx_new:
    cbz x0, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x0, #16
    bl _rt_alloc
    mov x9, #1
    ldr x10, [sp, #16]
    stp x9, x10, [x0]
    ldp x29, x30, [sp], #32
1:  ret
; Ltx_drop(x0 TX* or 0)
Ltx_drop:
    cbz x0, 1f
    ldr x9, [x0]
    subs x9, x9, #1
    str x9, [x0]
    b.ne 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldr x0, [x0, #TX_CT]
    bl _sb_comp_free
    ldr x0, [sp, #16]
    bl _rt_free
    ldp x29, x30, [sp], #32
1:  ret

FN _disp_born
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl Lrec
    cbz x0, 1f
    cbnz w1, 1f
    ldr x1, [sp, #16]
    bl Lfresh
1:  ldp x29, x30, [sp], #32
    ret

; ================================================================ data from a server
.section __TEXT,__const
; by id - 8: serializer, how many words, offset. 23 is told apart by the kind
Lids:
.macro ID ser, n, off
    .byte \ser, \n
    .short \off
.endm
    ID 1, 1, DD_DELAY
    ID 1, 1, DD_DUR
    ID 1, 1, DD_TELE
    ID 39, 3, DD_TRANS
    ID 39, 3, DD_SCALE
    ID 40, 4, DD_LEFT
    ID 40, 4, DD_RIGHT
    ID 0, 1, DD_BILL
    ID 1, 1, DD_BRIGHT
    ID 3, 1, DD_RANGE
    ID 3, 1, DD_SRAD
    ID 3, 1, DD_SSTR
    ID 3, 1, DD_WIDTH
    ID 3, 1, DD_HEIGHT
    ID 1, 1, DD_GLOW
    ID 255, 0, 0
    ID 1, 1, DD_LINEW
    ID 1, 1, DD_BACK
    ID 0, 1, DD_OPAC
    ID 0, 1, DD_FLAGS
.text
.set RENDERS, 0x1f<<23 | 3<<18 | 0x3f<<11   ; RENDER_STATE_IDS and TEXT_RENDER_STATE_IDS

; _disp_meta(EN*, w1 index, w2 serializer, x3 const u64 fields[]): `metadata` and `show`
FN _disp_meta
    ENTER
    mov w20, w1
    mov w21, w2
    mov x22, x3
    sub w9, w1, #8
    cmp w9, #19
    b.hi 9f
    mov x23, x0
    bl Lrec
    cbz x0, 9f
    mov x19, x0
    cmp w20, #10                    ; a move that came before it still takes as long as was said before
    b.ne 1f
    mov x1, x23
    bl Lmoved
1:  ldr w24, [x19, #DP_KIND]
    cmp w20, #23
    b.lo 4f
    b.eq 2f
    cbz w24, 4f
    cmp w20, #24
    ccmp w24, #DK_ITEM, #0, eq
    ccmp w21, #0, #0, eq
    b.ne 9f
    ldrb w9, [x22]
    str w9, [x19, #DP_DATA+DD_CTX]
    b 8f
2:  cmp w24, #DK_BLOCK
    b.hi 8f                         ; play.s put the stack into EN_STACK
    b.lo 3f
    cmp w21, #14
    b.ne 9f
    ldr w9, [x22]
    str w9, [x19, #DP_DATA+DD_STATE]
    b 8f
3:  cmp w21, #5
    b.ne 9f
    ldp x0, x1, [x22]
    mov w2, #CTK_TEXT
    bl _sb_comp
    bl Ltx_new
    mov x23, x0
    ldr x0, [x19, #DP_DATA+DD_TEXT]
    bl Ltx_drop
    str x23, [x19, #DP_DATA+DD_TEXT]
    b 8f
4:  sub w9, w20, #8
    ADR x10, Lids
    add x10, x10, w9, uxtw #2
    ldrb w11, [x10]
    cmp w11, w21
    b.ne 9f
    ldrb w12, [x10, #1]
    ldrh w13, [x10, #2]
    add x10, x19, #DP_DATA
    add x10, x10, x13
    cbnz w21, 5f
    ldrsb w9, [x22]                 ; bytes: the opacity has a sign, the others have none
    cmp w20, #26
    and w11, w9, #0xff
    csel w9, w9, w11, eq
    str w9, [x10]
    b 8f
5:  ldr x9, [x22], #8
    str w9, [x10], #4
    subs w12, w12, #1
    b.ne 5b
8:  ldr w10, [x19, #DP_BITS]
    cmp w20, #8
    orr w11, w10, #1<<DPB_START
    csel w10, w11, w10, eq
    cmp w20, #9
    orr w11, w10, #1<<DPB_DUR
    csel w10, w11, w10, eq
    MOV32 w12, RENDERS
    lsr w12, w12, w20
    and w12, w12, #1
    orr w10, w10, w12               ; DPB_DIRTY
    str w10, [x19, #DP_BITS]
9:  LEAVE

; ================================================================ ticks

; Lmoved(x0 DP*, x1 EN*): move_to, when the entity belongs somewhere else than before. Leaf
Lmoved:
    ldp x9, x10, [x1, #EN_POS]
    ldr x11, [x1, #EN_POS+16]
    ldr x12, [x1, #EN_YAW]
    ldp x13, x14, [x0, #DP_TPOS]
    ldr x15, [x0, #DP_TPOS+16]
    ldr x16, [x0, #DP_TROT]
    cmp x9, x13
    ccmp x10, x14, #0, eq
    ccmp x11, x15, #0, eq
    ccmp x12, x16, #0, eq
    b.eq 1f
    stp x9, x10, [x0, #DP_TPOS]
    str x11, [x0, #DP_TPOS+16]
    str x12, [x0, #DP_TROT]
    ldr w13, [x0, #DP_DATA+DD_TELE]
    cmp w13, #0
    csel w13, w13, wzr, gt
    mov w14, #59
    cmp w13, w14
    csel w13, w13, w14, lt
    str w13, [x0, #DP_STEPS]
    cbnz w13, 1f
    stp x9, x10, [x0, #DP_POS]
    str x11, [x0, #DP_POS+16]
    stp x9, x10, [x0, #DP_PREV]
    str x11, [x0, #DP_PREV+16]
    str x12, [x0, #DP_ROT]
    str x12, [x0, #DP_OROT]
1:  ret

; Langle(s0) -> s0 the same angle in -180..180: rem_euclid
Langle:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    FC s1, 180.0
    fadd s0, s0, s1
    FC s1, 360.0
    bl _fmodf
    FC s1, 360.0
    fadd s1, s0, s1
    fcmp s0, #0.0
    fcsel s0, s1, s0, mi
    FC s1, 180.0
    fsub s0, s0, s1
    ldp x29, x30, [sp], #16
    ret

; _disp_tick(EN*): a tick in a world of our own. Nothing pushes a display, it does not fall and is not hurt
FN _disp_tick
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _ent_prev
    ldr x0, [sp, #16]
    ldr w0, [x0, #EN_ID]
    bl _veh_of
    cmp w0, #0
    cset w1, ne
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
; _disp_advance(EN*, w1 1 = it rides something): `tick`, and `ride`
FN _disp_advance
    ENTER
    mov x20, x0
    mov w21, w1
    bl Lrec
    cbz x0, 9f
    mov x19, x0
    ldr x9, [x20, #EN_LEVEL]
    str x9, [x19, #DP_LVL]
    cbz x9, 1f
    ldr x9, [x9, #LVL_TIME]
    str x9, [x19, #DP_STAMP]
1:  ldr w22, [x19, #DP_BITS]
    bfi w22, w21, #DPB_RIDES, #1
    cbnz w21, 2f
    mov x1, x20
    bl Lmoved
2:  ldr x9, [x19, #DP_AGE]
    add x9, x9, #1
    str x9, [x19, #DP_AGE]
    ldp x9, x10, [x19, #DP_POS]
    ldr x11, [x19, #DP_POS+16]
    stp x9, x10, [x19, #DP_PREV]
    str x11, [x19, #DP_PREV+16]
    ldr x9, [x19, #DP_ROT]
    str x9, [x19, #DP_OROT]
    cbz w21, 3f
    ldp x9, x10, [x20, #EN_POS]     ; its seat
    ldr x11, [x20, #EN_POS+16]
    stp x9, x10, [x19, #DP_POS]
    str x11, [x19, #DP_POS+16]
    stp x9, x10, [x19, #DP_TPOS]
    str x11, [x19, #DP_TPOS+16]
    ldr x9, [x20, #EN_YAW]
    str x9, [x19, #DP_ROT]
    str x9, [x19, #DP_TROT]
    str wzr, [x19, #DP_STEPS]
    b 5f
3:  ldr w23, [x19, #DP_STEPS]
    cbz w23, 5f
    scvtf d8, w23
    scvtf s9, w23
.irp o, 0, 8, 16
    ldr d0, [x19, #DP_TPOS+\o]
    ldr d1, [x19, #DP_POS+\o]
    fsub d0, d0, d1
    fdiv d0, d0, d8
    fadd d1, d1, d0
    str d1, [x19, #DP_POS+\o]
.endr
.irp o, 0, 4
    ldr s0, [x19, #DP_TROT+\o]
    ldr s10, [x19, #DP_ROT+\o]
    fsub s0, s0, s10
    bl Langle
    fdiv s0, s0, s9
    fadd s0, s10, s0
    str s0, [x19, #DP_ROT+\o]
.endr
    sub w23, w23, #1
    str w23, [x19, #DP_STEPS]
5:  tbz w22, #DPB_START, 6f
    ldr x9, [x19, #DP_AGE]
    ldrsw x10, [x19, #DP_DATA+DD_DELAY]
    add x9, x9, x10
    str x9, [x19, #DP_START]
6:  ldr w10, [x19, #DP_DURN]
    ldr w9, [x19, #DP_DATA+DD_DUR]
    tst w22, #1<<DPB_DUR
    csel w10, w9, w10, ne
    str w10, [x19, #DP_DURN]
    tbz w22, #DPB_DIRTY, 8f
    tbz w22, #DPB_INIT, 7f
    cmp w10, #0
    b.le 7f
    add x0, x19, #DP_FROM
    add x1, x19, #DP_SHOWN
    mov x2, x0
    ldr s0, [x19, #DP_LAST]
    bl Lblend
    b 71f
7:  add x0, x19, #DP_FROM
    add x1, x19, #DP_DATA
    mov x2, #DD_NUMS
    bl _memcpy
71: ldr x0, [x19, #DP_DATA+DD_TEXT]
    cbz x0, 72f
    ldr x9, [x0]
    add x9, x9, #1
    str x9, [x0]
72: ldr x0, [x19, #DP_SHOWN+DD_TEXT]
    bl Ltx_drop
    add x0, x19, #DP_SHOWN
    add x1, x19, #DP_DATA
    mov x2, #DD_SIZE
    bl _memcpy
    orr w22, w22, #1<<DPB_INIT
8:  bic w22, w22, #1<<DPB_DIRTY|1<<DPB_START|1<<DPB_DUR
    str w22, [x19, #DP_BITS]
9:  LEAVE

; _disp_hurt(EN*, w1 damage type, ...) -> w0 0: Display.hurtServer. Only /kill and the void take one away
FN _disp_hurt
    cmp w1, #256
    b.hs 1f
    ADR x9, _ent_g
    ldr x9, [x9, #G_DMG]
    ldr w9, [x9, w1, uxtw #2]
    tbz w9, #3, 1f                  ; DB_NOINVUL
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _ent_remove
    ldp x29, x30, [sp], #16
1:  mov w0, #0
    ret

; ================================================================ between two shapes

; Lslerp(x0 f32 out[4], x1 from, x2 to, s0 t): glam's Quat::slerp. out may be one of them
Lslerp:
    ENTER
    mov x19, x0
    fmov s8, s0
    ldr q10, [x1]
    ldr q11, [x2]
    str q10, [sp, #-32]!
    str q11, [sp, #16]
    fmul v0.4s, v10.4s, v11.4s
    faddp v0.4s, v0.4s, v0.4s
    faddp s9, v0.2s
    fcmp s9, #0.0
    b.pl 1f
    fneg v11.4s, v11.4s
    str q11, [sp, #16]
    fneg s9, s9
1:  MOV32 w9, 0x3f7ffffe            ; 1 - EPSILON
    fmov s0, w9
    fcmp s9, s0
    b.gt 2f
    fmov s0, s9
    bl _acosf
    fmov s12, s0
    fmov s1, #1.0
    fsub s1, s1, s8
    fmul s0, s0, s1
    bl _sinf
    fmov s13, s0
    fmul s0, s12, s8
    bl _sinf
    fmov s14, s0
    fmov s0, s12
    bl _sinf
    fmov s1, #1.0
    fdiv s0, s1, s0
    ldp q10, q11, [sp]
    fmul v1.4s, v10.4s, v13.s[0]
    fmul v2.4s, v11.4s, v14.s[0]
    fadd v1.4s, v1.4s, v2.4s
    fmul v1.4s, v1.4s, v0.s[0]
    b 3f
2:  fmov s1, #1.0                   ; lerp: a (1 - t) + b t, normalised
    fsub s1, s1, s8
    fmul v0.4s, v10.4s, v1.s[0]
    fmul v1.4s, v11.4s, v8.s[0]
    fadd v1.4s, v0.4s, v1.4s
    fmul v0.4s, v1.4s, v1.4s
    faddp v0.4s, v0.4s, v0.4s
    faddp s0, v0.2s
    fsqrt s0, s0
    fmov s2, #1.0
    fdiv s0, s2, s0
    fmul v1.4s, v1.4s, v0.s[0]
3:  str q1, [x19]
    LEAVE

; Lmix(w0 a, w1 b, s8 t) -> w0 a + floor(t (b - a)). Leaf
Lmix:
    scvtf s0, w0
    scvtf s1, w1
    fsub s0, s1, s0
    fmul s0, s0, s8
    fcvtms w9, s0
    add w0, w0, w9
    ret

; Lblend(x0 DD *out, x1 self, x2 from, s0 t): self.blend(from, t), the numbers only. out may be either
Lblend:
    ENTER DD_NUMS
    mov x19, x0
    mov x21, x2
    fmov s8, s0
    mov x20, sp
.irp o, 0, 32, 64, 96
    ldp q0, q1, [x1, #\o]
    stp q0, q1, [x20, #\o]
.endr
.irp o, DD_TRANS, DD_TRANS+4, DD_TRANS+8, DD_SCALE, DD_SCALE+4, DD_SCALE+8, DD_SRAD, DD_SSTR
    ldr s0, [x21, #\o]
    ldr s1, [x20, #\o]
    fsub s1, s1, s0
    fmul s1, s1, s8
    fadd s0, s0, s1
    str s0, [x20, #\o]
.endr
.irp o, DD_LEFT, DD_RIGHT
    add x0, x20, #\o
    add x1, x21, #\o
    mov x2, x0
    fmov s0, s8
    bl Lslerp
.endr
    ldr w0, [x21, #DD_OPAC]
    ldr w1, [x20, #DD_OPAC]
    bl Lmix
    sxtb w0, w0
    str w0, [x20, #DD_OPAC]
    ldr w22, [x21, #DD_BACK]
    ldr w23, [x20, #DD_BACK]
    mov w24, #0
.irp o, 0, 8, 16, 24
    ubfx w0, w22, #\o, #8
    ubfx w1, w23, #\o, #8
    bl Lmix
    orr w24, w24, w0, lsl #\o
.endr
    str w24, [x20, #DD_BACK]
.irp o, 0, 32, 64, 96
    ldp q0, q1, [x20, #\o]
    stp q0, q1, [x19, #\o]
.endr
    LEAVE

; Lprogress(x19 DP*, s0 partial) -> s0. Leaf
Lprogress:
    ldr w9, [x19, #DP_DURN]
    fmov s1, #1.0
    cmp w9, #0
    b.le 1f
    ldp x10, x11, [x19, #DP_AGE]
    sub x10, x10, x11
    scvtf s2, x10
    fadd s0, s2, s0
    scvtf s2, w9
    fdiv s0, s0, s2
    movi d2, #0
    fcmp s0, #0.0
    fcsel s0, s2, s0, mi
    fcmp s0, s1
    fcsel s0, s1, s0, gt
    ret
1:  fmov s0, s1
    ret

; Lquatm(x0 f32 out[16], x1 quaternion): Mat4::from_quat, as it is, whatever its length. Leaf
Lquatm:
    ldp s0, s1, [x1]
    ldp s2, s3, [x1, #8]
    fadd s4, s0, s0
    fadd s5, s1, s1
    fadd s6, s2, s2
    fmul s16, s0, s4                ; xx xy xz
    fmul s17, s0, s5
    fmul s18, s0, s6
    fmul s19, s1, s5                ; yy yz zz
    fmul s20, s1, s6
    fmul s21, s2, s6
    fmul s22, s3, s4                ; wx wy wz
    fmul s23, s3, s5
    fmul s24, s3, s6
    fmov s7, #1.0
    movi d25, #0
    fadd s0, s19, s21
    fsub s0, s7, s0
    fadd s1, s17, s24
    stp s0, s1, [x0]
    fsub s0, s18, s23
    stp s0, s25, [x0, #8]
    fsub s0, s17, s24
    fadd s1, s16, s21
    fsub s1, s7, s1
    stp s0, s1, [x0, #16]
    fadd s0, s20, s22
    stp s0, s25, [x0, #24]
    fadd s0, s18, s23
    fsub s1, s20, s22
    stp s0, s1, [x0, #32]
    fadd s0, s16, s19
    fsub s0, s7, s0
    stp s0, s25, [x0, #40]
    stp xzr, xzr, [x0, #48]
    str s7, [x0, #60]
    ret

; Lmul(x0 out, x1 a, x2 b): 4 x 4 by columns, out = a b. out may be either. Leaf
Lmul:
    ldp q16, q17, [x1]
    ldp q18, q19, [x1, #32]
    ldp q0, q1, [x2]
    ldp q2, q3, [x2, #32]
.irp i, 0, 1, 2, 3
    fmul v4.4s, v16.4s, v\i\().s[0]
    fmul v5.4s, v17.4s, v\i\().s[1]
    fadd v4.4s, v4.4s, v5.4s
    fmul v5.4s, v18.4s, v\i\().s[2]
    fadd v4.4s, v4.4s, v5.4s
    fmul v5.4s, v19.4s, v\i\().s[3]
    fadd v4.4s, v4.4s, v5.4s
    str q4, [x0, #\i*16]
.endr
    ret

; Lmatrix(x0 out, x1 DD*, x2 f32 entity[2], x3 f32 camera[2]): TextDisplayData::matrix. Angles are yaw and pitch in degrees
Lmatrix:
    ENTER 96                        ; [sp] a matrix, [sp,#64] a quaternion
    mov x19, x0
    mov x20, x1
    ldr w9, [x20, #DD_BILL]
    ldp s8, s9, [x2]
    ldp s0, s1, [x3]
    FC s2, 180.0
    fsub s0, s0, s2
    fneg s1, s1
    cmp w9, #1
    b.eq 1f
    cmp w9, #3
    b.eq 1f
    b 2f
1:  fmov s8, s0
2:  cmp w9, #2
    b.eq 3f
    cmp w9, #3
    b.ne 4f
3:  fmov s9, s1
4:  FC s0, 0.017453292              ; from_euler(YXZ, -yaw, pitch, 0): about y, then x
    fnmul s8, s8, s0
    fmul s9, s9, s0
    fmov s0, #0.5
    fmul s8, s8, s0
    fmul s9, s9, s0
    fmov s0, s8
    bl _sinf
    fmov s10, s0
    fmov s0, s8
    bl _cosf
    fmov s11, s0
    fmov s0, s9
    bl _sinf
    fmov s12, s0
    fmov s0, s9
    bl _cosf
    fmul s1, s11, s12
    fmul s2, s10, s0
    stp s1, s2, [sp, #64]
    fnmul s1, s10, s12
    fmul s2, s11, s0
    stp s1, s2, [sp, #72]
    mov x0, x19
    add x1, sp, #64
    bl Lquatm
    ldp q0, q1, [x19]               ; the translation
    ldr q2, [x19, #32]
    ldp s4, s5, [x20, #DD_TRANS]
    ldr s6, [x20, #DD_TRANS+8]
    fmul v0.4s, v0.4s, v4.s[0]
    fmul v1.4s, v1.4s, v5.s[0]
    fmul v2.4s, v2.4s, v6.s[0]
    fadd v0.4s, v0.4s, v1.4s
    fadd v0.4s, v0.4s, v2.4s
    fmov s1, #1.0
    mov v0.s[3], v1.s[0]
    str q0, [x19, #48]
    mov x0, sp
    add x1, x20, #DD_LEFT
    bl Lquatm
    mov x0, x19
    mov x1, x19
    mov x2, sp
    bl Lmul
    ldp q0, q1, [x19]
    ldr q2, [x19, #32]
    ldp s4, s5, [x20, #DD_SCALE]
    ldr s6, [x20, #DD_SCALE+8]
    fmul v0.4s, v0.4s, v4.s[0]
    fmul v1.4s, v1.4s, v5.s[0]
    fmul v2.4s, v2.4s, v6.s[0]
    stp q0, q1, [x19]
    str q2, [x19, #32]
    mov x0, sp
    add x1, x20, #DD_RIGHT
    bl Lquatm
    mov x0, x19
    mov x1, x19
    mov x2, sp
    bl Lmul
    LEAVE

; _disp_shown(const EN*, DSH *out, s0 partial, s1 yaw, s2 pitch of the camera) -> w0 1, 0 it is no display.
; block_item_display_geometry and text_display_geometry, up to what depends on the view
FN _disp_shown
    ENTER DD_NUMS+32                ; [sp] DD, then the entity's and the camera's angles
    mov x21, x0
    mov x20, x1
    fmov s8, s0
    stp s1, s2, [sp, #DD_NUMS+8]
    bl Lrec
    cbz x0, 9f
    mov x19, x0
    fmov s0, s8
    bl Lprogress
    str s0, [x19, #DP_LAST]
    mov x0, sp
    add x1, x19, #DP_SHOWN
    add x2, x19, #DP_FROM
    bl Lblend
    fcvt d9, s8
    add x9, x19, #DP_PREV
    add x10, x19, #DP_POS
    ldr w11, [x19, #DP_BITS]
    tbz w11, #DPB_RIDES, 1f          ; it may have got its seat after its own tick
    add x9, x21, #EN_PREV
    add x10, x21, #EN_POS
1:
.irp o, 0, 8, 16
    ldr d0, [x9, #\o]
    ldr d1, [x10, #\o]
    fsub d1, d1, d0
    fmul d1, d1, d9
    fadd d0, d0, d1
    str d0, [x20, #DSH_POS+\o]
.endr
.irp o, 0, 4
    ldr s0, [x19, #DP_ROT+\o]
    ldr s10, [x19, #DP_OROT+\o]
    fsub s0, s0, s10
    bl Langle
    fmul s0, s0, s8
    fadd s0, s10, s0
    str s0, [sp, #DD_NUMS+\o]
.endr
    add x0, x20, #DSH_MX
    mov x1, sp
    add x2, sp, #DD_NUMS
    add x3, sp, #DD_NUMS+8
    bl Lmatrix
    ldr w9, [sp, #DD_BRIGHT]
    ldr w10, [x19, #DP_KIND]
    stp w9, w10, [x20, #DSH_BRIGHT]
    ldr w9, [x19, #DP_DATA+DD_STATE]
    ldr w10, [x19, #DP_DATA+DD_CTX]
    stp w9, w10, [x20, #DSH_STATE]
    ldr x9, [x19, #DP_SHOWN+DD_TEXT]
    cbz x9, 2f
    ldr x9, [x9, #TX_CT]
2:  str x9, [x20, #DSH_TEXT]
    ldp w9, w10, [sp, #DD_LINEW]    ; and DD_BACK
    stp w9, w10, [x20, #DSH_LINEW]
    ldp w9, w10, [sp, #DD_OPAC]     ; and DD_FLAGS
    stp w9, w10, [x20, #DSH_OPAC]
    ldp w9, w10, [sp, #DD_SRAD]     ; and DD_SSTR
    stp w9, w10, [x20, #DSH_SRAD]
    ldr w9, [x19, #DP_DATA+DD_RANGE]
    ldr w10, [x19, #DP_DATA+DD_WIDTH]
    stp w9, w10, [x20, #DSH_RANGE]
    ldr w9, [x19, #DP_DATA+DD_HEIGHT]
    ldr w10, [x19, #DP_DATA+DD_GLOW]
    stp w9, w10, [x20, #DSH_HEIGHT]
    ldr x9, [x19, #DP_ORDER]
    str x9, [x20, #DSH_ORDER]
    mov w9, #1                      ; every exponent below 255
    mov w10, #16
    mov x11, x20
3:  ldr w12, [x11], #4
    ubfx w12, w12, #23, #8
    cmp w12, #255
    csel w9, wzr, w9, eq
    subs w10, w10, #1
    b.ne 3b
    str w9, [x20, #DSH_FINITE]
    mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE

FN _disp_seat
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lfind
    cbz x0, 1f
    ldp x9, x10, [x0, #DP_POS]
    ldr x11, [x0, #DP_POS+16]
    stp x9, x10, [x1]
    str x11, [x1, #16]
    ldp x9, x10, [x0, #DP_PREV]
    ldr x11, [x0, #DP_PREV+16]
    stp x9, x10, [x2]
    str x11, [x2, #16]
    mov w0, #1
1:  ldp x29, x30, [sp], #16
    ret

; ================================================================ a save

; Lnum(x0 key, w1 default; x20 compound) -> w0: `number(..) as i32`: what has a fraction is floored
Lnum:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str w1, [sp, #64]
    mov x2, x0
    mov x1, x20
    add x0, sp, #16
    bl _nbtr_get
    sub w9, w0, #1
    cmp w9, #TAG_DOUBLE-1
    b.hi 2f
    cmp w0, #TAG_FLOAT
    b.hs 1f
    add x0, sp, #16
    bl _nbtr_int
    b 3f
1:  add x0, sp, #16
    bl _nbtr_num
    fcvtms x0, d0
    b 3f
2:  ldr w0, [sp, #64]
3:  ldp x29, x30, [sp], #80
    ret
; Lreal(x0 key, w1 bits of the default; x20 compound) -> w0 bits of the f32
Lreal:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str w1, [sp, #64]
    mov x2, x0
    mov x1, x20
    add x0, sp, #16
    bl _nbtr_get
    sub w9, w0, #1
    cmp w9, #TAG_DOUBLE-1
    b.hi 2f
    add x0, sp, #16
    bl _nbtr_num
    fcvt s0, d0
    fmov w0, s0
    b 3f
2:  ldr w0, [sp, #64]
3:  ldp x29, x30, [sp], #80
    ret
; Lword(x0 key, x1 table of 24-byte names, w2 how many; x20 compound) -> w0 1 + which, 0 none of them
Lword:
    ENTER NV_SIZE+64
    mov x21, x1
    mov w22, w2
    mov x2, x0
    mov x0, sp
    mov x1, x20
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 8f
    mov x0, sp
    add x1, sp, #NV_SIZE
    mov x2, #64
    bl _nbtr_str
    tbnz x0, #63, 8f
    mov w23, #1
1:  add x0, sp, #NV_SIZE
    mov x1, x21
    bl _strcmp
    cbz w0, 9f
    add x21, x21, #24
    add w23, w23, #1
    cmp w23, w22
    b.ls 1b
8:  mov w23, #0
9:  mov w0, w23
    LEAVE
.section __TEXT,__const
.macro NAME24 n
9:  .asciz "\n"
    .space 24-(.-9b)
.endm
Lbills:
.irp n, vertical, horizontal, center
    NAME24 \n
.endr
Laligns:
    NAME24 left
    NAME24 right
Lholds:
.irp n, thirdperson_lefthand, thirdperson_righthand, firstperson_lefthand, firstperson_righthand, head, gui, ground, fixed, on_shelf
    NAME24 \n
.endr
Lfixed: .asciz "fixed"
Lcenter: .asciz "center"
Lnone:  .asciz "none"
.text
.p2align 2

; Lfloats(x0 const NV*, x1 f32 *out, w2 n) -> w0 1: a list of n numbers. out may be half written otherwise
Lfloats:
    ENTER NV_SIZE+NI_SIZE
    mov x19, x1
    mov w20, w2
    ldr w9, [x0, #NV_TYPE]
    cmp w9, #TAG_LIST
    b.ne 8f
    ldr w9, [x0, #NV_COUNT]
    cmp w9, w20
    b.ne 8f
    mov x1, x0
    add x0, sp, #NV_SIZE
    bl _nbtr_iter
1:  add x0, sp, #NV_SIZE
    mov x1, sp
    bl _nbtr_next
    sub w9, w0, #1
    cmp w9, #TAG_DOUBLE-1
    b.hi 8f
    mov x0, sp
    bl _nbtr_num
    fcvt s0, d0
    str s0, [x19], #4
    subs w20, w20, #1
    b.ne 1b
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; Lpart(x0 f32 *out, x1 const NV *transformation, x2 key, w3 0 a vector, 1 a rotation) -> w0 1
Lpart:
    ENTER NV_SIZE*2+16
    mov x19, x0
    mov w20, w3
    str wzr, [sp, #NV_TYPE]
    mov x0, sp
    bl _nbtr_get
    cbz w0, 8f
    cmp w0, #TAG_LIST
    b.ne 1f
    mov x0, sp
    mov x1, x19
    add w2, w20, #3
    bl Lfloats
    cbz w0, 9f
    cbz w20, 7f
    mov x0, x19
    bl Lunit
    b 7f
1:  cbz w20, 8f
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "axis"
    bl _nbtr_get
    cbz w0, 8f
    add x0, sp, #NV_SIZE
    add x1, sp, #NV_SIZE*2
    mov w2, #3
    bl Lfloats
    cbz w0, 9f
    add x0, sp, #NV_SIZE
    mov x1, sp
    CSTR x2, "angle"
    bl _nbtr_get
    sub w9, w0, #1
    cmp w9, #TAG_DOUBLE-1
    b.hi 8f
    add x0, sp, #NV_SIZE
    bl _nbtr_num
    fcvt s0, d0
    mov x0, x19
    add x1, sp, #NV_SIZE*2
    bl Laxis
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
9:  LEAVE

; Lunit(x0 f32[4]): normalize_quaternion. Leaf
Lunit:
    ldp s0, s1, [x0]
    ldp s2, s3, [x0, #8]
    fmul s4, s0, s0
    fmul s5, s1, s1
    fmul s6, s2, s2
    fmul s7, s3, s3
    fadd s6, s6, s7
    fadd s5, s5, s6
    fadd s4, s4, s5
    fsqrt s4, s4
    fmov s5, #1.0
    fdiv s4, s5, s4
    fmul s0, s0, s4
    fmul s1, s1, s4
    fmul s2, s2, s4
    fmul s3, s3, s4
    stp s0, s1, [x0]
    stp s2, s3, [x0, #8]
    ret
; Lsincos(s0 rad) -> s0, s1: joml_sin and cos_from_sin
Lsincos:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str s0, [sp, #16]
    fcvt d0, s0
    bl _sin
    fcvt s0, d0
    fmul s1, s0, s0
    fmov s2, #1.0
    fsub s1, s2, s1
    fsqrt s1, s1
    ldr s2, [sp, #16]
    MOV32 w9, 0x40c90fdb            ; 2 pi
    fmov s3, w9
    MOV32 w9, 0x3fc90fdb            ; pi / 2
    fmov s4, w9
    fadd s2, s2, s4
    fdiv s4, s2, s3
    fcvtzs w9, s4
    scvtf s4, w9
    fmul s4, s4, s3
    fsub s2, s2, s4
    fadd s4, s2, s3
    fcmp s2, #0.0
    fcsel s2, s4, s2, mi
    MOV32 w9, 0x40490fdb            ; pi
    fmov s4, w9
    fneg s5, s1
    fcmp s2, s4
    fcsel s1, s5, s1, ge
    ldp x29, x30, [sp], #32
    ret
; Laxis(x0 f32 out[4], s0 angle, x1 f32 axis[3]): quaternion_from_axis_angle
Laxis:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    MOV32 w9, 0x40c90fdb
    fmov s1, w9
    fcmp s0, #0.0
    b.pl 1f
    bl _fmodf
    MOV32 w9, 0x40c90fdb
    fmov s1, w9
    fadd s0, s1, s0
1:  bl _fmodf
    fmov s1, #0.5
    fmul s0, s0, s1
    bl Lsincos
    ldp x0, x1, [sp, #16]
    ldp s2, s3, [x1]
    ldr s4, [x1, #8]
    fmul s2, s2, s0
    fmul s3, s3, s0
    fmul s4, s4, s0
    stp s2, s3, [x0]
    stp s4, s1, [x0, #8]
    ldp x29, x30, [sp], #32
    ret

; ---- MatrixUtil.svdDecompose. A Mat3 is f32[3][4], by columns; a turn is s8 the sine and s9 the cosine of half its angle

; joml.useMathFma is off: every product is rounded before the sum
; Lmul3(x0 out, x1 a, x2 b): mul3. out may be either. Leaf
Lmul3:
    ldp q16, q17, [x1]
    ldr q18, [x1, #32]
    ldp q0, q1, [x2]
    ldr q2, [x2, #32]
.irp i, 0, 1, 2
    fmul v4.4s, v18.4s, v\i\().s[2]
    fmul v5.4s, v17.4s, v\i\().s[1]
    fadd v4.4s, v5.4s, v4.4s
    fmul v5.4s, v16.4s, v\i\().s[0]
    fadd v4.4s, v5.4s, v4.4s
    str q4, [x0, #\i*16]
.endr
    ret
; Lturned3(x0 out, x1 a): transpose3. Leaf
Lturned3:
.irp c, 0, 1, 2
    ldr w9, [x1, #\c*4]
    ldr w10, [x1, #\c*4+16]
    ldr w11, [x1, #\c*4+32]
    stp w9, w10, [x0, #\c*16]
    stp w11, wzr, [x0, #\c*16+8]
.endr
    ret
; Lqmul(x0 f32 a[4], x1 b): a = a b, quaternion_mul. Leaf
Lqmul:
    ldp s0, s1, [x0]
    ldp s2, s3, [x0, #8]
    ldp s4, s5, [x1]
    ldp s6, s7, [x1, #8]
    fnmul s16, s2, s5               ; w qx + (x qw + (y qz - z qy))
    fmul s20, s1, s6
    fadd s16, s20, s16
    fmul s20, s0, s7
    fadd s16, s20, s16
    fmul s20, s3, s4
    fadd s16, s20, s16
    fmul s17, s2, s4                ; w qy + (-x qz + (y qw + z qx))
    fmul s20, s1, s7
    fadd s17, s20, s17
    fmul s20, s0, s6
    fsub s17, s17, s20
    fmul s20, s3, s5
    fadd s17, s20, s17
    fmul s18, s2, s7                ; w qz + (x qy + (-y qx + z qw))
    fmul s20, s1, s4
    fsub s18, s18, s20
    fmul s20, s0, s5
    fadd s18, s20, s18
    fmul s20, s3, s6
    fadd s18, s20, s18
    fnmul s19, s2, s6               ; w qw + (-x qx + (-y qy - z qz))
    fmul s20, s1, s5
    fsub s19, s19, s20
    fmul s20, s0, s4
    fsub s19, s19, s20
    fmul s20, s3, s7
    fadd s19, s20, s19
    stp s16, s17, [x0]
    stp s18, s19, [x0, #8]
    ret
; Lgunit(s0 sine, s1 cosine) -> s8, s9: Givens::unnormalized. Leaf
Lgunit:
    fmul s2, s0, s0
    fmul s3, s1, s1
    fadd s2, s2, s3
    fsqrt s2, s2
    fmov s3, #1.0
    fdiv s2, s3, s2
    fmul s8, s2, s0
    fmul s9, s2, s1
    ret
; Lgapprox(s0 a11, s1 a12, s2 a22) -> s8, s9: approx_givens
Lgapprox:
    fsub s2, s0, s2
    fmov s3, #2.0
    fmul s2, s3, s2                 ; cosine
    fmov s0, s1                     ; sine
    fsqrt s4, s3
    fmul s4, s3, s4
    fmov s3, #3.0
    fadd s4, s3, s4
    fmul s4, s4, s0
    fmul s4, s4, s0
    fmul s5, s2, s2
    fmov s1, s2
    fcmp s4, s5
    b.mi Lgunit
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    MOV32 w9, 0x3ec90fdb            ; pi / 8
    fmov s0, w9
    bl Lsincos
    fmov s8, s0
    fmov s9, s1
    ldp x29, x30, [sp], #16
    ret
; Lgqr(s0 a1, s1 a2) -> s8, s9: qr_givens
Lgqr:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp s0, s1, [sp, #16]
    fcvt d0, s0
    fcvt d1, s1
    bl _hypot
    fcvt s2, d0
    ldp s0, s1, [sp, #16]
    MOV32 w9, 0x358637bd            ; 1e-6
    fmov s3, w9
    movi d4, #0
    fcmp s2, s3
    fcsel s4, s1, s4, gt            ; sine
    fcsel s5, s2, s3, gt
    fabs s6, s0
    fadd s5, s6, s5                 ; cosine
    fcmp s0, #0.0
    fcsel s0, s5, s4, mi
    fcsel s1, s4, s5, mi
    ldp x29, x30, [sp], #32
    b Lgunit
; Lgquat(x0 f32 out[4], w1 axis): Givens::quaternion. Leaf
Lgquat:
    stp xzr, xzr, [x0]
    str s9, [x0, #12]
    str s8, [x0, w1, uxtw #2]
    ret
; Lgmat(x0 Mat3 *out, w1 axis): Givens::matrix. Leaf
Lgmat:
    fmul s0, s9, s9
    fmul s1, s8, s8
    fsub s0, s0, s1                 ; cosine of the whole angle
    fmov s1, #2.0
    fmul s1, s1, s8
    fmul s1, s1, s9                 ; sine
    stp xzr, xzr, [x0]
    stp xzr, xzr, [x0, #16]
    stp xzr, xzr, [x0, #32]
    mov w11, #20                    ; from one place of the diagonal to the next
    fmov s2, #1.0
    mul w9, w1, w11
    str s2, [x0, w9, uxtw]
    add w12, w1, #1
    cmp w12, #3
    csel w12, w12, wzr, lo          ; a
    add w13, w12, #1
    cmp w13, #3
    csel w13, w13, wzr, lo          ; b
    mul w9, w12, w11
    str s0, [x0, w9, uxtw]
    mul w9, w13, w11
    str s0, [x0, w9, uxtw]
    lsl w9, w12, #4
    add w9, w9, w13, lsl #2
    str s1, [x0, w9, uxtw]
    fneg s1, s1
    lsl w9, w13, #4
    add w9, w9, w12, lsl #2
    str s1, [x0, w9, uxtw]
    ret

; Lsvd(x0 f32 out[14]: translation 3, scale 3, left 4, right 4, as in DD; x1 f32 m[16], by rows): svd_decompose
.set SV_A, 0                        ; Mat3
.set SV_B, 48
.set SV_G, 96
.set SV_GT, 144
.set SV_Q, 192
.set SV_RIGHT, 208
.set SV_LEFT, 224
.set SV_SIZE, 240
Lsvd:
    ENTER SV_SIZE
    mov x19, x0
    fmov s0, #1.0
    ldr s1, [x1, #60]
    fdiv s0, s0, s1
.irp r, 0, 1, 2
  .irp c, 0, 1, 2
    ldr s1, [x1, #\r*16+\c*4]
    fmul s1, s1, s0
    str s1, [sp, #SV_A+\c*16+\r*4]
  .endr
    str wzr, [sp, #SV_A+\r*16+12]
    ldr s1, [x1, #\r*16+12]
    fmul s1, s1, s0
    str s1, [x19, #\r*4]
.endr
    add x0, sp, #SV_GT
    add x1, sp, #SV_A
    bl Lturned3
    add x0, sp, #SV_B
    add x1, sp, #SV_GT
    add x2, sp, #SV_A
    bl Lmul3
    ADR x9, q_one
    ldr q0, [x9]
    str q0, [sp, #SV_RIGHT]
    str q0, [sp, #SV_LEFT]
    mov w20, #5
1:  ; step_jacobi: the two columns, the axis, which way
.macro JACOBI a, b, axis, inverse
    ldr s0, [sp, #SV_B+\a*16+\b*4]
    ldr s1, [sp, #SV_B+\b*16+\a*4]
    fmul s2, s0, s0
    fmul s3, s1, s1
    fadd s2, s2, s3
    MOV32 w9, 0x358637bd
    fmov s3, w9
    fcmp s2, s3
    b.le 2f
    fadd s1, s0, s1
    fmov s2, #0.5
    fmul s1, s2, s1
    ldr s0, [sp, #SV_B+\a*20]
    ldr s2, [sp, #SV_B+\b*20]
    bl Lgapprox
  .if \inverse
    fneg s8, s8
  .endif
    mov w1, #\axis
    bl Lrotated
2:
.endm
    JACOBI 0, 1, 2, 0
    JACOBI 0, 2, 1, 1
    JACOBI 1, 2, 0, 0
    subs w20, w20, #1
    b.ne 1b
    add x0, sp, #SV_RIGHT
    bl Lunit
    MOV64 x9, 0x3eb0c6f7a0b5ed8d    ; 1e-6
    fmov d2, x9
    ldr s0, [sp, #SV_B]
    fcvt d0, s0
    fcmp d0, d2
    cset w21, mi                    ; x is small
    ldr s0, [sp, #SV_B+20]
    fcvt d0, s0
    fcmp d0, d2
    cset w22, mi                    ; y is small
    ; rotate3: a R(right)
    ldp s0, s1, [sp, #SV_RIGHT]
    ldp s2, s3, [sp, #SV_RIGHT+8]
    fmul s4, s3, s3                 ; w2 x2 y2 z2
    fmul s5, s0, s0
    fmul s6, s1, s1
    fmul s7, s2, s2
    fmul s16, s2, s3                ; zw xy xz yw yz xw, twice
    fmul s17, s0, s1
    fmul s18, s0, s2
    fmul s19, s1, s3
    fmul s20, s1, s2
    fmul s21, s0, s3
.irp r, 16, 17, 18, 19, 20, 21
    fadd s\r, s\r, s\r
.endr
    add x9, sp, #SV_G
    fadd s22, s4, s5
    fsub s22, s22, s7
    fsub s22, s22, s6
    fadd s23, s17, s16
    fsub s24, s18, s19
    stp s22, s23, [x9]
    str s24, [x9, #8]
    fsub s22, s17, s16
    fsub s23, s6, s7
    fadd s23, s23, s4
    fsub s23, s23, s5
    fadd s24, s20, s21
    stp s22, s23, [x9, #16]
    str s24, [x9, #24]
    fadd s22, s19, s18
    fsub s23, s20, s21
    fsub s24, s7, s6
    fsub s24, s24, s5
    fadd s24, s24, s4
    stp s22, s23, [x9, #32]
    str s24, [x9, #40]
    ldp q16, q17, [sp, #SV_A]
    ldr q18, [sp, #SV_A+32]
.irp c, 0, 16, 32
    ldr q0, [x9, #\c]
    fmul v1.4s, v16.4s, v0.s[0]
    fmul v2.4s, v17.4s, v0.s[1]
    fmul v3.4s, v18.4s, v0.s[2]
    fadd v1.4s, v1.4s, v2.4s
    fadd v1.4s, v1.4s, v3.4s
    str q1, [sp, #SV_A+\c]          ; r from here on
.endr
.macro QR small, a1, a2, b1, b2, axis, inverse
    cbz \small, 2f
    ldr s0, [sp, #SV_A+\a1]
    ldr s1, [sp, #SV_A+\a2]
    fneg s1, s1
    b 3f
2:  ldr s0, [sp, #SV_A+\b1]
    ldr s1, [sp, #SV_A+\b2]
3:  bl Lgqr
  .if \inverse
    fneg s8, s8
  .endif
    mov w1, #\axis
    bl Lqrstep
.endm
    QR w21, 20, 16, 0, 4, 2, 0      ; r11, -r10 or r00, r01
    QR w21, 40, 32, 0, 8, 1, 1      ; r22, -r20 or r00, r02
    QR w22, 40, 36, 20, 24, 0, 0    ; r22, -r21 or r11, r12
    ldr w9, [sp, #SV_A]
    ldr w10, [sp, #SV_A+20]
    ldr w11, [sp, #SV_A+40]
    stp w9, w10, [x19, #12]
    str w11, [x19, #20]
    ldr q0, [sp, #SV_LEFT]
    str q0, [x19, #24]
    ldr q0, [sp, #SV_RIGHT]
    fneg v1.4s, v0.4s
    mov v1.s[3], v0.s[3]
    str q1, [x19, #40]
    LEAVE
; for the frame of Lsvd: `rotate` of step_jacobi and `qr`. w1 axis
Lrotated:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    add x0, sp, #32+SV_Q
    bl Lgquat
    add x0, sp, #32+SV_RIGHT
    add x1, sp, #32+SV_Q
    bl Lqmul
    add x0, sp, #32+SV_G
    ldr w1, [sp, #16]
    bl Lgmat
    add x0, sp, #32+SV_GT
    add x1, sp, #32+SV_G
    bl Lturned3
    add x0, sp, #32+SV_B
    mov x1, x0
    add x2, sp, #32+SV_G
    bl Lmul3
    add x0, sp, #32+SV_B
    add x1, sp, #32+SV_GT
    mov x2, x0
    bl Lmul3
    ldp x29, x30, [sp], #32
    ret
Lqrstep:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w1, [sp, #16]
    add x0, sp, #32+SV_Q
    bl Lgquat
    add x0, sp, #32+SV_LEFT
    add x1, sp, #32+SV_Q
    bl Lqmul
    add x0, sp, #32+SV_G
    ldr w1, [sp, #16]
    bl Lgmat
    add x0, sp, #32+SV_GT
    add x1, sp, #32+SV_G
    bl Lturned3
    add x0, sp, #32+SV_A
    add x1, sp, #32+SV_GT
    mov x2, x0
    bl Lmul3
    ldp x29, x30, [sp], #32
    ret

; Lshape(x0 DD*, x20 compound): "transformation", else the identity it has already
Lshape:
    ENTER NV_SIZE+64+64
    mov x19, x0
    mov x0, sp
    mov x1, x20
    CSTR x2, "transformation"
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 1f
    mov x0, sp
    add x1, sp, #NV_SIZE
    mov w2, #16
    bl Lfloats
    cbz w0, 9f
    add x0, x19, #DD_TRANS
    add x1, sp, #NV_SIZE
    bl Lsvd
    b 9f
1:  cmp w0, #TAG_COMPOUND
    b.ne 9f
.macro PART key, off, rot
    add x0, sp, #NV_SIZE+\off
    mov x1, sp
    CSTR x2, "\key"
    mov w3, #\rot
    bl Lpart
    cbz w0, 9f
.endm
    PART translation, 0, 0
    PART scale, 12, 0
    PART left_rotation, 24, 1
    PART right_rotation, 40, 1
    add x0, x19, #DD_TRANS
    add x1, sp, #NV_SIZE
    mov x2, #56
    bl _memcpy
9:  LEAVE

; Lsame(x19 DP*, x21 DD*, w0 from, w1 to) -> w0 1: these bytes are what they were. Leaf
Lsame:
    add x9, x19, #DP_DATA
1:  ldr w10, [x9, x0]
    ldr w11, [x21, x0]
    cmp w10, w11
    b.ne 2f
    add x0, x0, #4
    cmp x0, x1
    b.lo 1b
    mov w0, #1
    ret
2:  mov w0, #0
    ret
; Lsametext(x0 TX*, x1 TX*) -> w0 1
Lsametext:
    cmp x0, x1
    b.eq 1f
    cbz x0, 2f
    cbz x1, 2f
    ldr x0, [x0, #TX_CT]
    ldr x1, [x1, #TX_CT]
    ldr w2, [x0, #CT_LEN]
    ldr w9, [x1, #CT_LEN]
    cmp w2, w9
    b.ne 2f
    add x0, x0, #CT_DATA
    add x1, x1, #CT_DATA
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #1
    ret
2:  mov w0, #0
    ret

; _disp_nbt_read(EN*, const NV *compound): display_data and text_display_data. A display that /data just took out goes on as
; it was, and only what is different now makes it change its shape; "start_interpolation" always counts when it is there
FN _disp_nbt_read
    ENTER DD_SIZE+NV_SIZE
    mov x22, x0
    mov x20, x1
    mov x21, sp
    bl Lrec
    cbz x0, 9f
    mov x19, x0
    mov w23, w1                     ; 1 = a new one
    cbnz w23, 1f
    ldr x9, [x22, #EN_LEVEL]
    ldr x10, [x19, #DP_LVL]
    cmp x9, x10
    b.ne 11f
    cbz x9, 12f
    ldr x9, [x9, #LVL_TIME]
    ldr x10, [x19, #DP_STAMP]
    sub x9, x9, x10
    cmp x9, #1
    b.ls 12f
11: mov x0, x19                     ; it was away
    mov x1, x22
    bl Lfresh
    mov w23, #1
    b 1f
12: mov x0, x19
    mov x1, x22
    bl Lmoved                       ; a client hears of the move first
1:  ADR x9, dd_new
.irp o, 0, 32, 64, 96
    ldp q0, q1, [x9, #\o]
    stp q0, q1, [x21, #\o]
.endr
    stp xzr, xzr, [x21, #128]
    ldr w9, [x19, #DP_DATA+DD_DELAY]
    str w9, [x21, #DD_DELAY]
    add x0, sp, #DD_SIZE
    mov x1, x20
    CSTR x2, "start_interpolation"
    bl _nbtr_get
    mov w24, w0
    cbz w0, 2f
    CSTR x0, "start_interpolation"
    mov w1, #0
    bl Lnum
    str w0, [x21, #DD_DELAY]
2:
.macro NUM key, default, off, how=Lnum
    CSTR x0, "\key"
    MOV32 w1, \default
    bl \how
    str w0, [x21, #\off]
.endm
    NUM interpolation_duration, 0, DD_DUR
    CSTR x0, "teleport_duration"
    mov w1, #0
    bl Lnum
    cmp w0, #0
    csel w0, w0, wzr, gt
    mov w9, #59
    cmp w0, w9
    csel w0, w0, w9, lt
    str w0, [x21, #DD_TELE]
    NUM glow_color_override, 0xffffffff, DD_GLOW
    NUM view_range, 0x3f800000, DD_RANGE, Lreal
    NUM shadow_radius, 0, DD_SRAD, Lreal
    NUM shadow_strength, 0x3f800000, DD_SSTR, Lreal
    NUM width, 0, DD_WIDTH, Lreal
    NUM height, 0, DD_HEIGHT, Lreal
    CSTR x0, "billboard"
    ADR x1, Lbills
    mov w2, #3
    bl Lword
    str w0, [x21, #DD_BILL]
    mov x0, x21
    bl Lshape
    add x0, sp, #DD_SIZE
    mov x1, x20
    CSTR x2, "brightness"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 3f
    mov x25, x20
    add x20, sp, #DD_SIZE
    CSTR x0, "block"
    mov w1, #-1
    bl Lnum
    mov w26, w0
    CSTR x0, "sky"
    mov w1, #-1
    bl Lnum
    mov x20, x25
    cmp w0, #15
    ccmp w26, #15, #2, ls
    b.hi 3f
    lsl w9, w26, #4
    orr w9, w9, w0, lsl #20
    str w9, [x21, #DD_BRIGHT]
3:  ldr w9, [x19, #DP_KIND]
    cmp w9, #DK_BLOCK
    b.eq 5f
    b.hi 6f
    add x0, sp, #DD_SIZE            ; text
    mov x1, x20
    CSTR x2, "text"
    bl _nbtr_get
    cbz w0, 4f
    add x0, sp, #DD_SIZE
    bl _name_comp
    bl Ltx_new
    str x0, [x21, #DD_TEXT]
4:  NUM line_width, 200, DD_LINEW
    NUM background, 0x40000000, DD_BACK
    NUM text_opacity, 0xffffffff, DD_OPAC
    sxtb w0, w0
    str w0, [x21, #DD_OPAC]
    CSTR x0, "alignment"
    ADR x1, Laligns
    mov w2, #2
    bl Lword
    lsl w25, w0, #3                 ; 8 left, 16 right
.irp n, 0, 1, 2
  .if \n == 0
    CSTR x0, "shadow"
  .elseif \n == 1
    CSTR x0, "see_through"
  .else
    CSTR x0, "default_background"
  .endif
    mov w1, #0
    bl Lnum
    cmp w0, #0
    cset w0, ne
    orr w25, w25, w0, lsl #\n
.endr
    str w25, [x21, #DD_FLAGS]
    b 7f
5:  mov x0, x20
    CSTR x1, "block_state"
    bl _entsave_state
    str w0, [x21, #DD_STATE]
    b 7f
6:  str wzr, [sp, #DD_SIZE+NV_TYPE]
    add x0, sp, #DD_SIZE
    mov x1, x20
    CSTR x2, "item"
    bl _nbtr_get
    add x0, x22, #EN_STACK
    add x1, sp, #DD_SIZE
    bl _item_nbt_read
    CSTR x0, "item_display"
    ADR x1, Lholds
    mov w2, #9
    bl Lword
    str w0, [x21, #DD_CTX]
7:  ; what is different: as the server's data would say it
    ldr w25, [x19, #DP_BITS]
    cbz w24, 71f
    cbz w23, 70f
    ldr w9, [x21, #DD_DELAY]        ; of a new one only what is not 0 is sent
    cbz w9, 71f
70: orr w25, w25, #1<<DPB_START
71: ldr w9, [x21, #DD_DUR]
    ldr w10, [x19, #DP_DATA+DD_DUR]
    cmp w9, w10
    orr w9, w25, #1<<DPB_DUR
    csel w25, w25, w9, eq
    mov x0, #DD_TRANS
    mov x1, #DD_RANGE
    bl Lsame
    cbz w0, 72f
    mov x0, #DD_SRAD
    mov x1, #DD_WIDTH
    bl Lsame
    cbz w0, 72f
    mov x0, #DD_LINEW
    mov x1, #DD_CTX+4
    bl Lsame
    cbz w0, 72f
    ldr x0, [x21, #DD_TEXT]
    ldr x1, [x19, #DP_DATA+DD_TEXT]
    bl Lsametext
    cbnz w0, 73f
72: orr w25, w25, #1<<DPB_DIRTY
73: str w25, [x19, #DP_BITS]
    ldr x0, [x19, #DP_DATA+DD_TEXT]
    bl Ltx_drop
    add x0, x19, #DP_DATA
    mov x1, x21
    mov x2, #DD_SIZE
    bl _memcpy
9:  mov w0, #1
    LEAVE

; Lputf(x0 key or 0, w1 bits of an f32; x19 NW*): 0 for -0
Lputf:
    lsl w9, w1, #1
    cmp w9, #0
    csel w9, wzr, w1, eq
    fmov s0, w9
    mov x1, x0
    mov x0, x19
    b _nbtw_float
; Lputv(x0 key, x1 f32*, w2 n; x19 NW*): a list
Lputv:
    ENTER
    mov x20, x1
    mov w21, w2
    mov w3, w2
    mov x1, x0
    mov x0, x19
    mov w2, #TAG_FLOAT
    bl _nbtw_list
1:  ldr w1, [x20], #4
    mov x0, #0
    bl Lputf
    subs w21, w21, #1
    b.ne 1b
    LEAVE

; _disp_nbt_write(EN*, NW*): write_display_nbt
FN _disp_nbt_write
    ENTER NV_SIZE+16
    mov x20, x0
    mov x19, x1
    CSTR x1, "start_interpolation"
    bl _entsave_untag
    mov x0, x20
    bl Lrec
    cbz x0, 9f
    ldr w22, [x0, #DP_KIND]
    add x21, x0, #DP_DATA
    mov x0, x19
    CSTR x1, "transformation"
    bl _nbtw_begin
.irp p, translation, left_rotation, scale, right_rotation
    CSTR x0, "\p"
  .ifc \p, translation
    add x1, x21, #DD_TRANS
    mov w2, #3
  .endif
  .ifc \p, scale
    add x1, x21, #DD_SCALE
    mov w2, #3
  .endif
  .ifc \p, left_rotation
    add x1, x21, #DD_LEFT
    mov w2, #4
  .endif
  .ifc \p, right_rotation
    add x1, x21, #DD_RIGHT
    mov w2, #4
  .endif
    bl Lputv
.endr
    mov x0, x19
    bl _nbtw_end
.macro WORD key, off, table, none
    CSTR x1, "\key"
    ldr w9, [x21, #\off]
    ADR x2, \none
    ADR x10, \table - 24
    mov w11, #24
    umaddl x10, w9, w11, x10
    cmp w9, #0
    csel x2, x2, x10, eq
    mov x0, x19
    bl _nbtw_string
.endm
.macro INT key, off, kind=int
    ldrsw x2, [x21, #\off]
    mov x0, x19
    CSTR x1, "\key"
    bl _nbtw_\kind
.endm
.macro REAL key, off
    CSTR x0, "\key"
    ldr w1, [x21, #\off]
    bl Lputf
.endm
    WORD billboard, DD_BILL, Lbills, Lfixed
    INT interpolation_duration, DD_DUR
    INT teleport_duration, DD_TELE
    REAL view_range, DD_RANGE
    REAL shadow_radius, DD_SRAD
    REAL shadow_strength, DD_SSTR
    REAL width, DD_WIDTH
    REAL height, DD_HEIGHT
    INT glow_color_override, DD_GLOW
    ldr w23, [x21, #DD_BRIGHT]
    tbz w23, #31, 1f
    mov x0, x20
    CSTR x1, "brightness"
    bl _entsave_untag
    b 2f
1:  mov x0, x19
    CSTR x1, "brightness"
    bl _nbtw_begin
    mov x0, x19
    CSTR x1, "block"
    ubfx x2, x23, #4, #4
    bl _nbtw_int
    mov x0, x19
    CSTR x1, "sky"
    ubfx x2, x23, #20, #4
    bl _nbtw_int
    mov x0, x19
    bl _nbtw_end
2:  cmp w22, #DK_BLOCK
    b.eq 5f
    b.hi 6f
    ; the text stays as it was loaded; what is no component is an empty one
    mov x0, x20
    CSTR x1, "text"
    mov x2, sp
    bl _entsave_nbt
    cmp w0, #TAG_STRING
    b.eq 4f
    cmp w0, #TAG_LIST
    b.ne 31f
    ldr w9, [sp, #NV_COUNT]
    cbnz w9, 4f
31: cmp w0, #TAG_COMPOUND
    b.ne 3f
    ldr x9, [sp, #NV_PTR]
    ldrb w9, [x9]
    cbnz w9, 4f
3:  mov x0, x19
    CSTR x1, "text"
    CSTR x2, ""
    bl _nbtw_string
4:  INT line_width, DD_LINEW
    INT text_opacity, DD_OPAC, byte
    INT background, DD_BACK
    ldr w9, [x21, #DD_FLAGS]
    CSTR x2, "left"
    CSTR x10, "right"
    tst w9, #DTF_LEFT
    csel x2, x2, x10, ne
    ADR x10, Lcenter
    tst w9, #DTF_LEFT|DTF_RIGHT
    csel x2, x2, x10, ne
    mov x0, x19
    CSTR x1, "alignment"
    bl _nbtw_string
.macro FLAG key, bit
    ldr w2, [x21, #DD_FLAGS]
    ubfx x2, x2, #\bit, #1
    mov x0, x19
    CSTR x1, "\key"
    bl _nbtw_byte
.endm
    FLAG shadow, 0
    FLAG see_through, 1
    FLAG default_background, 2
    LEAVE
5:  ldr w0, [x21, #DD_STATE]
    bl Lputstate
    LEAVE
6:  WORD item_display, DD_CTX, Lholds, Lnone
    ldp w9, w10, [x20, #EN_STACK]
    cmp w9, #0
    ccmp w10, #0, #4, ne
    b.le 7f
    mov x0, x19
    CSTR x1, "item"
    add x2, x20, #EN_STACK
    bl _item_nbt_write
    LEAVE
7:  mov x0, x20
    CSTR x1, "item"
    bl _entsave_untag
9:  LEAVE

; Lputstate(w0 state or -1; x19 NW*): "block_state": the name of the block's default state, else {id, properties}
; (state_to_nbt, as entsave.s writes it for falling blocks)
Lputstate:
    ENTER 16
    mov w21, w0
    CSTR x20, "block_state"
    tbz w0, #31, 1f
    CSTR x2, "minecraft:air"
    b 2f
1:  bl _st_rec
    ldrh w22, [x0, #ST_BLOCK]
    mov w0, #SEC_BLOCKS
    mov x1, sp
    bl _pack_sec
    add x22, x0, x22, lsl #6        ; BK_SIZE
    ldr w0, [x22, #BK_NAME]
    bl _pack_str
    mov x2, x0
    ldr w9, [x22, #BK_DEFAULT]
    cmp w9, w21
    b.ne 3f
2:  mov x0, x19
    mov x1, x20
    bl _nbtw_string
    LEAVE
3:  mov x23, x2
    mov x0, x19
    mov x1, x20
    bl _nbtw_begin
    mov x0, x19
    CSTR x1, "id"
    mov x2, x23
    bl _nbtw_string
    mov x0, x19
    CSTR x1, "properties"
    bl _nbtw_begin
    mov w0, #SEC_PROPS
    mov x1, sp
    bl _pack_sec
    ldr w9, [x22, #BK_PROP0]
    add x23, x0, x9, lsl #4         ; PR_SIZE
    ldrh w24, [x22, #BK_NPROPS]
4:  cbz w24, 5f
    ldr w0, [x23, #PR_NAME]
    bl _pack_str
    mov x25, x0
    mov w0, w21
    mov x1, x25
    bl _st_get_str
    mov x2, x0
    mov x0, x19
    mov x1, x25
    bl _nbtw_string
    add x23, x23, #PR_SIZE
    sub w24, w24, #1
    b 4b
5:  mov x0, x19
    bl _nbtw_end
    mov x0, x19
    bl _nbtw_end
    LEAVE
.endif
