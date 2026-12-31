; entmodel.s: what somebody takes flies to them. sh build/t_entmodel/flight.sh
; The way is worked out by hand from pickups.rs: ((life + partial) / 3) squared of the way from where it was to halfway up to
; the taker's eyes, which is between the last two ticks as the partial tick is. What must be seen there is the same thing drawn
; by _entm_build at that place, one tick older than when it was taken (partial tick 1).
.include "test.inc"
.include "parity.inc"
.set CAP, 512
.zerofill __DATA,__bss,frame,FP_SIZE,4
.zerofill __DATA,__bss,got,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,ref,(CAP+1)*4*EV_SIZE,4
.zerofill __DATA,__bss,ent,EN_SIZE,4
.zerofill __DATA,__bss,copy,EN_SIZE,4
.zerofill __DATA,__bss,mob,EN_SIZE,4
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,lvl,LVL_SIZE*2,4
.zerofill __DATA,__bss,known,4,2        ; the taker is there
.zerofill __DATA,__bss,comps,4,2
.zerofill __DATA,__bss,worst,4,2
.section __TEXT,__const
.p2align 3
emc: .float 30, 20, 12, 7
    .long 0
emc1: .float 30, 20, 3, 1               ; the light at some other place: must not matter
    .long 0
.p2align 3
at0: .double 0, 64, 0
; life after so many ticks, partial tick, where it must be. The taker is at 3, 64.18 with eyes 1.64 up, so 65 is halfway;
; before the third tick they go to 4
way: .double 0, 0, 0, 64, 0                                     ; it waits
    .double 0, 0.9, 0, 64, 0
    .double 1, 0, 0, 64, 0
    .double 1, 0.5, 0.083333333333333333, 64.02777777777777777, 0
    .double 2, 0, 0.33333333333333333, 64.11111111111111111, 0
    .double 2, 0.5, 0.75, 64.25, 0
    .double 3, 0, 1.33333333333333333, 64.44444444444444444, 0
    .double 3, 0.5, 2.43055555555555555, 64.69444444444444444, 0
    .double 3, 1, 4, 65, 0
    .double -1
.macro FS r, v
    MOV32 w16, \v
    fmov \r, w16
.endm
.macro FD r, v
    MOV64 x16, \v
    fmov \r, x16
.endm
.text
FN _world_get_light
    mov w0, #0xC7                       ; what emc says
    ret
FN _ent_by_id
    cmp w0, #77
    b.ne 1f
    ADR x9, known
    ldr w9, [x9]
    cbz w9, 1f
    ADR x0, mob
    ret
1:  mov x0, #0
    ret
FN _ent_eye_y
    ldr d0, [x0, #EN_POS+8]
    FD d1, 0x3ffa3d70a3d70a3d           ; 1.64
    fadd d0, d0, d1
    ret
.macro FACT cond, what, idx=wzr
    cset w9, \cond
    mov w2, \idx
    mov x0, x9
    CHECK "\what", x2
.endm
; make(x0 type's name, x1 item or 0, w2 count): `ent` at (0, 64, 0)
make:
    ENTER
    mov x20, x1
    mov w21, w2
    bl _ent_find
    mov w22, w0
    cmp w0, #0
    FACT ge, "the type is known"
    ADR x19, ent
    mov x0, x19
    mov x1, #EN_SIZE
    bl _bzero
    str w22, [x19, #EN_TYPE]
    mov w9, #7
    str w9, [x19, #EN_ID]
    mov w9, #EF2_ALIVE
    str w9, [x19, #EN_FLAGS]
    mov w9, #31
    str w9, [x19, #EN_AGE]
    MOV32 w9, 0x42080000                ; 34 and 12 degrees, for arrows
    str w9, [x19, #EN_YAW]
    str w9, [x19, #EN_PYAW]
    MOV32 w9, 0x41400000
    str w9, [x19, #EN_PITCH]
    str w9, [x19, #EN_PPITCH]
    MOV32 w9, 0x3E800000
    stp w9, w9, [x19, #EN_WIDTH]
    ADR x9, lvl
    str x9, [x19, #EN_LEVEL]
    ADR x9, at0
    ldp q0, q1, [x9]
    str q0, [x19, #EN_POS]
    str d1, [x19, #EN_POS+16]
    str q0, [x19, #EN_PREV]
    str d1, [x19, #EN_PREV+16]
    mov w9, #40
    str w9, [x19, #EN_DATA0]            ; an orb's value, ED_D0
    cbz x20, 1f
    mov x0, x20
    bl _item_find
    mov w1, w0
    add x0, x19, #EN_STACK
    mov w2, w21
    bl _item_set
1:  LEAVE
; flights(s0 partial) -> w0 quads in got
flights:
    ENTER
    ADR x0, frame
    ADR x1, got
    mov w2, #CAP
    ADR x3, lvl
    ADR x4, emc1
    CKCALL _entm_flights
    LEAVE
; same(d8 partial, d9-d11 where): the picture is `copy` there, a tick old
same:
    ENTER
    fcvt s0, d8
    bl flights
    mov w19, w0
    ADR x9, copy
    stp d9, d10, [x9, #EN_POS]
    str d11, [x9, #EN_POS+16]
    stp d9, d10, [x9, #EN_PREV]
    str d11, [x9, #EN_PREV+16]
    ADR x0, frame
    ADR x1, ref
    mov w2, #CAP
    mov x3, x9
    fmov s0, #1.0
    ADR x4, emc
    CKCALL _entm_build
    mov w20, w0
    cmp w0, #0
    FACT gt, "the thing itself is drawn"
    cmp w19, w20
    FACT eq, "as many faces", w19
    lsl w20, w20, #2
    ADR x21, got
    ADR x22, ref
    mov w23, #0
    movi d15, #0
1:  cbz w20, 3f
.irp i, 0, 4, 8
    ldr s0, [x21, #\i]
    ldr s1, [x22, #\i]
    fabd s0, s0, s1
    fmax s15, s15, s0
.endr
    ldr q0, [x21, #12]                  ; the rest of a corner: picture, colour, light
    ldr q1, [x22, #12]
    cmeq v0.16b, v0.16b, v1.16b
    uminv b0, v0.16b
    fmov w9, s0
    ldr w10, [x21, #28]
    ldr w11, [x22, #28]
    cmp w10, w11
    ccmp w9, #0, #4, eq
    cinc w23, w23, eq
    add x21, x21, #EV_SIZE
    add x22, x22, #EV_SIZE
    sub w20, w20, #1
    b 1b
3:  cmp w23, #0
    FACT eq, "picture, colour and light", w23
    ADR x9, worst
    ldr s0, [x9]
    fmax s0, s0, s15
    str s0, [x9]
    FS s1, 0x38d1b717                   ; 1e-4
    fcmp s15, s1
    FACT ls, "every corner at its place"
    LEAVE
; flight(w0 taker): `ent` is taken, its record goes, and it flies all the way
flight:
    ENTER
    mov w19, w0
    ADR x0, copy
    ADR x1, ent
    mov x2, #EN_SIZE
    bl _memcpy
    ADR x9, copy
    stp xzr, xzr, [x9, #EN_STACK]
    stp xzr, xzr, [x9, #EN_STACK+16]
    add x0, x9, #EN_STACK
    ADR x1, ent
    add x1, x1, #EN_STACK
    bl _item_copy
    bl stand
    ADR x0, pl
    CKCALL _entm_be_tick
    ADR x0, ent
    mov w1, w19
    mov x2, #0
    CKCALL _entm_take
    ADR x0, ent                         ; what owned the stack lets it go
    add x0, x0, #EN_STACK
    bl _item_clear
    ADR x0, ent
    mov w1, #0xEE
    mov x2, #EN_SIZE
    bl _memset
    mov w20, #0                         ; ticks so far
    ADR x21, way
1:  ldr d0, [x21]
    fcvtzs w22, d0
    tbnz w22, #31, 5f
2:  cmp w20, w22
    b.hs 4f
    add w20, w20, #1
    cmp w20, #3
    b.ne 3f
    fmov d0, #4.0
    ADR x9, mob
    str d0, [x9, #EN_POS]
    ADR x9, pl
    str d0, [x9, #PL_POS]
3:  ADR x0, pl
    CKCALL _entm_be_tick
    b 2b
4:  ldp d8, d9, [x21, #8]
    ldp d10, d11, [x21, #24]
    bl same
    add x21, x21, #40
    b 1b
5:  ADR x0, pl
    CKCALL _entm_be_tick
    fmov s0, #0.5
    bl flights
    cmp w0, #0
    FACT eq, "after three ticks it is there", w0
    ADR x0, copy
    add x0, x0, #EN_STACK
    bl _item_clear
    LEAVE
; stand(): the taker at 3, 64.18, 0, as a mob and as the player
stand:
    fmov d0, #3.0
    FD d1, 0x40500b851eb851ec           ; 64.18
    movi d2, #0
    ADR x9, mob
    stp d0, d1, [x9, #EN_POS]
    str d2, [x9, #EN_POS+16]
    ADR x9, pl
    stp d0, d1, [x9, #PL_POS]
    str d2, [x9, #PL_POS+16]
    MOV32 w10, 0x3fd1eb85               ; 1.64
    str w10, [x9, #PL_EYE]
    ADR x9, known
    mov w10, #1
    str w10, [x9]
    ret
.macro TAKE by, stack=0
    ADR x0, ent
    mov w1, #\by
    mov x2, #\stack
    CKCALL _entm_take
.endm
.macro SEEN cond, n, what
    fmov s0, #0.5
    bl flights
    cmp w0, #\n
    FACT \cond, "\what", w0
.endm
FN _main
    ENTER
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbnz w0, 98f
    bl _assets_open
    cbnz w0, 98f
    bl _model_init
    cbnz w0, 98f
    bl _entm_init
    cbz w0, 0f
98: CSTR x0, "SKIP entflight: needs the game's jar and build/pack/26.4.1.pack"
    bl _puts
    b 99f
0:  ADR x0, _model_item
    ADR x1, _model_quads
    ADR x2, _model_tint_rgb
    bl _entm_set_models
    ADR x9, frame                       ; the camera
    fmov d0, #1.0
    FD d1, 0x4050800000000000           ; 66
    fmov d2, #-4.0
    stp d0, d1, [x9, #FP_CAMX]
    str d2, [x9, #FP_CAMZ]
    ADR x9, _take_fn
    ldr x9, [x9]
    ADR x10, _entm_take
    cmp x9, x10
    FACT eq, "takers find it"

.irp who, 0, 77                         ; the player at the screen, a mob
    CSTR x0, "minecraft:item"
    CSTR x1, "minecraft:diamond"
    mov w2, #40
    bl make
    mov w0, #\who
    bl flight
    CSTR x0, "minecraft:item"
    CSTR x1, "minecraft:stone"
    mov w2, #1
    bl make
    mov w0, #\who
    bl flight
    CSTR x0, "minecraft:experience_orb"
    mov x1, #0
    bl make
    mov w0, #\who
    bl flight
    CSTR x0, "minecraft:arrow"
    mov x1, #0
    bl make
    mov w0, #\who
    bl flight
    CSTR x0, "minecraft:trident"
    mov x1, #0
    bl make
    mov w0, #\who
    bl flight
.endr
    ; the taker empties the stack first and says what it was
    CSTR x0, "minecraft:item"
    CSTR x1, "minecraft:stone"
    mov w2, #1
    bl make
    bl stand
    ADR x0, ent
    add x0, x0, #EN_STACK
    ADR x1, copy
    ldp q0, q1, [x0]
    stp q0, q1, [x1]
    stp xzr, xzr, [x0]
    TAKE 77
    SEEN eq, 0, "an empty stack is seen"
    CKCALL _entm_be_clear
    ADR x0, ent
    mov w1, #77
    ADR x2, copy
    CKCALL _entm_take
    SEEN eq, 6, "a stack that is told is a block"
    ; another level's camera
    ADR x9, ent
    ADR x0, frame
    ADR x1, got
    mov w2, #CAP
    ADR x3, lvl+LVL_SIZE
    ADR x4, emc
    fmov s0, #0.5
    CKCALL _entm_flights
    cmp w0, #0
    FACT eq, "seen in another level", w0
    ; no room for more
    ADR x0, frame
    ADR x1, got
    mov w2, #0
    ADR x3, lvl
    ADR x4, emc
    fmov s0, #0.5
    CKCALL _entm_flights
    cmp w0, #0
    FACT eq, "drawn without room", w0
    ; far from the camera
    ADR x9, frame
    ldr d8, [x9, #FP_CAMX]
    FD d0, 0x4050800000000000
    str d0, [x9, #FP_CAMX]
    SEEN eq, 0, "seen from 66 blocks away"
    ADR x9, frame
    str d8, [x9, #FP_CAMX]
    CKCALL _entm_be_clear
    SEEN eq, 0, "left after the world was left"
    ; nobody to fly to
    ADR x9, known
    str wzr, [x9]
    ADR x0, ent
    mov w1, #77
    ADR x2, copy
    CKCALL _entm_take
    SEEN eq, 0, "it flies to nobody"
    ; the taker goes away meanwhile: on to where they were
    bl stand
    ADR x0, ent
    mov w1, #77
    ADR x2, copy
    CKCALL _entm_take
    ADR x9, known
    str wzr, [x9]
    ADR x0, pl
    CKCALL _entm_be_tick
    ADR x0, pl
    CKCALL _entm_be_tick
    SEEN eq, 6, "its taker is gone, it still flies"
    CKCALL _entm_be_clear
    ; two at once: both are drawn, one behind the other
    bl stand
    mov w19, #2
0:  ADR x0, ent
    mov w1, #77
    ADR x2, copy
    CKCALL _entm_take
    subs w19, w19, #1
    b.ne 0b
    ADR x0, got
    mov x1, #12*4*EV_SIZE
    bl _bzero
    SEEN eq, 12, "two blocks"
    ADR x0, got
    add x1, x0, #6*4*EV_SIZE
    mov x2, #6*4*EV_SIZE
    bl _memcmp
    cmp w0, #0
    FACT eq, "the second is drawn like the first"
    CKCALL _entm_be_clear
    ; more than there is room for, twice, so that every place is used again
    bl stand
    mov w20, #2
1:  mov w19, #300
2:  ADR x0, ent
    mov w1, #77
    ADR x2, copy
    CKCALL _entm_take
    subs w19, w19, #1
    b.ne 2b
    ADR x0, frame
    ADR x1, got
    mov w2, #CAP
    ADR x3, lvl
    ADR x4, emc
    fmov s0, #0.5
    CKCALL _entm_flights
    mov w21, w0
    cmp w21, #CAP
    FACT ls, "never more than fit", w21
    cmp w21, #400
    FACT hs, "many at once", w21
    mov w19, #4
3:  ADR x0, pl
    CKCALL _entm_be_tick
    subs w19, w19, #1
    b.ne 3b
    SEEN eq, 0, "all have arrived"
    subs w20, w20, #1
    b.ne 1b
    ; a stack's components: held while it flies, let go afterwards
    ADR x0, copy
    mov x1, #64
    bl _bzero
    mov w0, #1
    mov w1, #64
    bl _calloc
    mov x19, x0
    mov w9, #1000                       ; nobody frees this one
    str w9, [x19]
    CSTR x0, "minecraft:stone"
    bl _item_find
    ADR x9, copy
    mov w10, #1
    stp w0, w10, [x9]
    str x19, [x9, #SK_COMP]
    ADR x0, ent
    mov w1, #77
    ADR x2, copy
    CKCALL _entm_take
    ldr w0, [x19]
    cmp w0, #1001
    FACT eq, "held", w0
    CKCALL _entm_be_clear
    ldr w0, [x19]
    cmp w0, #1000
    FACT eq, "let go", w0
    ADR x9, worst
    ldr s0, [x9]
    fcvt d0, s0
    sub sp, sp, #16
    str d0, [sp]
    CSTR x0, "worst corner: %g blocks\n"
    bl _printf
    add sp, sp, #16
    CSTR x0, "entflight"
    bl _t_done
    LEAVE
99: mov w0, #0
    LEAVE
