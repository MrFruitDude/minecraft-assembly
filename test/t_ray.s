; Tests for ray.s. Expected values: Horizon's own unit tests, its fixtures, and arithmetic by hand.
;   tools/t.sh ray world level blocks pack
.include "test.inc"
.include "testold.inc"

.zerofill __DATA,__bss,hit,48,3
.zerofill __DATA,__bss,player,PL_SIZE,3
.zerofill __DATA,__bss,point,32,3
.zerofill __DATA,__bss,cells,16+64*12,3     ; u64 count, u64 stop, then x,y,z per visit

.section __DATA,__const
    .p2align 3
; box min, max; start; end; face or -1; point
.set CR_SIZE, 128
clip_cases:
    ; the six faces of a cube at negative coordinates
    .double -3,-3,-3,-2,-2,-2,  -2.5,-5,-2.5,  -2.5,-1,-2.5
    .quad FACE_DOWN
    .double -2.5,-3,-2.5
    .double -3,-3,-3,-2,-2,-2,  -2.5,0,-2.5,  -2.5,-4,-2.5
    .quad FACE_UP
    .double -2.5,-2,-2.5
    .double -3,-3,-3,-2,-2,-2,  -2.5,-2.5,-5,  -2.5,-2.5,-1
    .quad FACE_NORTH
    .double -2.5,-2.5,-3
    .double -3,-3,-3,-2,-2,-2,  -2.5,-2.5,0,  -2.5,-2.5,-4
    .quad FACE_SOUTH
    .double -2.5,-2.5,-2
    .double -3,-3,-3,-2,-2,-2,  -5,-2.5,-2.5,  -1,-2.5,-2.5
    .quad FACE_WEST
    .double -3,-2.5,-2.5
    .double -3,-3,-3,-2,-2,-2,  0,-2.5,-2.5,  -4,-2.5,-2.5
    .quad FACE_EAST
    .double -2,-2.5,-2.5
    ; from inside; ending on the face; starting on the face
    .double 0,0,0,1,1,1,  0.5,0.5,0.5,  2,0.5,0.5
    .quad -1
    .double 0,0,0
    .double 0,0,0,1,1,1,  -1,0.5,0.5,  0,0.5,0.5
    .quad -1
    .double 0,0,0
    .double 0,0,0,1,1,1,  0,0.5,0.5,  1,0.5,0.5
    .quad -1
    .double 0,0,0
    ; a corner hit on all three planes at once goes to X, the first axis
    .double 0,0,0,1,1,1,  -1,-1,-1,  1,1,1
    .quad FACE_WEST
    .double 0,0,0
    ; 5e-8 past the edge still hits, 2e-7 does not
    .double 0,0,0,1,1,1,  -1,1.00000005,0.5,  1,1.00000005,0.5
    .quad FACE_WEST
    .double 0,1.00000005,0.5
    .double 0,0,0,1,1,1,  -1,1.0000002,0.5,  1,1.0000002,0.5
    .quad -1
    .double 0,0,0
    ; a delta of 5e-8 counts as parallel
    .double 0,0,0,1,1,1,  -0.00000001,0.5,0.5,  0.00000004,0.5,0.5
    .quad -1
    .double 0,0,0
    .quad 0x7ff8000000000000        ; NaN box
    .double 0,0,1,1,1,  -1,0.5,0.5,  1,0.5,0.5
    .quad -1
    .double 0,0,0
clip_cases_end:

; start; end; stop after n visits (0 = never); visits; 8 cells
.set TR_SIZE, 48+16+96
trav_cases:
    .double 0.5,0.5,0.5,  1.5,1.5,1.5           ; corner ties: z, y, x
    .quad 0, 4
    .long 0,0,0, 0,0,1, 0,1,1, 1,1,1
    .space 48
    .double 0.5,0.5,0.5,  1.5,1.5,1.5           ; stopped early
    .quad 2, 2
    .long 0,0,0, 0,0,1
    .space 72
    .double 1.5,2.5,3.5,  1.5,2.5,3.5           ; equal ends
    .quad 0, 0
    .space 96
    .double -0.0,0,0,  0,0,0                    ; not equal in Java: 4 visits of one cell
    .quad 0, 4
    .space 96
    .double 0.5,0.5,0.5,  -2.5,0.5,0.5
    .quad 0, 4
    .long 0,0,0, -1,0,0, -2,0,0, -3,0,0
    .space 48
    .double -16.5,70.5,-15.5,  -14.5,70.5,-16.5 ; chunk borders at x=-16 and z=-16
    .quad 0, 4
    .long -17,70,-16, -16,70,-16, -16,70,-17, -15,70,-17
    .space 48
    .double 0.5,0.5,0.5,  2,0.5,0.5             ; an end on a border reaches the next cell
    .quad 0, 3
    .long 0,0,0, 1,0,0, 2,0,0
    .space 60
    .double 0.5,1,0.5,  0.5,0.5,0.5             ; a start on a border begins behind it
    .quad 0, 2
    .long 0,1,0, 0,0,0
    .space 72
    .double 0,0,0
    .quad 0x7ff8000000000000                    ; NaN
    .double 1,1
    .quad 0, 0
    .space 96
    .quad 0xfff0000000000000                    ; -infinity
    .double 0,0,  1,1,1
    .quad 0, 0
    .space 96
    .double 1.7e308,0,0,  -1.7e308,0,0          ; the difference overflows
    .quad 0, 0
    .space 96
trav_cases_end:

; block x,y,z,id; eye; direction; reach; point; hit, face
.set PR_SIZE, 104
pick_cases:
.macro PICK x, y, z, id, ex, ey, ez, dx, dy, dz, reach, px, py, pz, ok, face
    .long \x, \y, \z, \id
    .double \ex, \ey, \ez, \dx, \dy, \dz, \reach, \px, \py, \pz
    .long \ok, \face
.endm
    ; six faces of the block in the corner of chunk (-2,-2); east and south rays cross borders
    PICK -17,70,-17,B_STONE, -16.5,66.5,-16.5, 0,1,0, 4,  -16.5,70,-16.5, 1,FACE_DOWN
    PICK -17,70,-17,B_STONE, -16.5,74.5,-16.5, 0,-1,0, 4, -16.5,71,-16.5, 1,FACE_UP
    PICK -17,70,-17,B_STONE, -16.5,70.5,-20.5, 0,0,1, 4,  -16.5,70.5,-17, 1,FACE_NORTH
    PICK -17,70,-17,B_STONE, -16.5,70.5,-12.5, 0,0,-1, 4, -16.5,70.5,-16, 1,FACE_SOUTH
    PICK -17,70,-17,B_STONE, -20.5,70.5,-16.5, 1,0,0, 4,  -17,70.5,-16.5, 1,FACE_WEST
    PICK -17,70,-17,B_STONE, -12.5,70.5,-16.5, -1,0,0, 4, -16,70.5,-16.5, 1,FACE_EAST
    ; from negative to positive chunks, diagonal
    PICK 0,64,0,B_STONE, -2,66.5,0.5, 1,-1,0, 4,          0,64.5,0.5, 1,FACE_WEST
    PICK 0,64,0,B_STONE, -0.5,66,0.5, 1,-1,0, 4,          0.5,65,0.5, 1,FACE_UP
    ; world bottom and top
    PICK 5,-64,5,B_BEDROCK, 5.5,-60,5.5, 0,-1,0, 4,       5.5,-63,5.5, 1,FACE_UP
    PICK 5,319,5,B_STONE, 5.5,316,5.5, 0,1,0, 4,          5.5,319,5.5, 1,FACE_DOWN
    PICK 5,319,5,B_STONE, 5.5,323,5.5, 0,-1,0, 4,         5.5,320,5.5, 1,FACE_UP
    ; exactly at reach; from inside; not selectable; half slab from above and over it
    PICK -17,70,-17,B_STONE, -20.5,70.5,-16.5, 1,0,0, 3.5, 0,0,0, 0,0
    PICK -17,70,-17,B_STONE, -16.5,70.5,-16.5, 1,0,0, 4,   0,0,0, 0,0
    PICK -17,70,-17,B_WATER, -20.5,70.5,-16.5, 1,0,0, 4,   0,0,0, 0,0
    PICK -17,70,-17,B_OAK_SLAB, -16.5,74.5,-16.5, 0,-1,0, 8, -16.5,70.5,-16.5, 1,FACE_UP
    PICK -17,70,-17,B_OAK_SLAB, -20.5,70.75,-16.5, 1,0,0, 8, 0,0,0, 0,0
pick_cases_end:
.text

; Test callback: logs the cell. Returns the visit number at the stop count, else 0.
    .p2align 2
log_cell:
    ldp x9, x10, [x0]
    cmp x9, #64
    b.hs 1f
    add x11, x9, x9, lsl #1
    add x11, x0, x11, lsl #2
    stp w1, w2, [x11, #16]
    str w3, [x11, #24]
1:  add x9, x9, #1
    str x9, [x0]
    cmp x9, x10
    csel x0, x9, xzr, eq
    ret

; same3(a, b) -> x0 = 1 when three doubles have the same bits
same3:
    ldp x9, x10, [x0]
    ldr x11, [x0, #16]
    ldp x12, x13, [x1]
    ldr x14, [x1, #16]
    cmp x9, x12
    ccmp x10, x13, #0, eq
    ccmp x11, x14, #0, eq
    cset x0, eq
    ret

; run_traverse(start, end, stop, expected cells, w4 expected visits) -> x0 = 1 when all agree
run_traverse:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x3
    sxtw x20, w4
    mov x21, x2
    ADR x3, cells
    stp xzr, x2, [x3]
    ADR x2, log_cell
    CKCALL _ray_traverse
    ADR x9, cells
    ldr x10, [x9], #16
    cmp x0, x21                     ; returns the callback's value
    ccmp x10, x20, #0, eq
    b.ne 8f
    add x10, x10, x10, lsl #1
1:  cbz x10, 7f
    ldr w11, [x9], #4
    ldr w12, [x19], #4
    sub x10, x10, #1
    cmp w11, w12
    b.eq 1b
8:  mov x0, #0
    b 9f
7:  mov x0, #1
9:  ldp x19, x20, [sp, #16]
    ldr x21, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; load(path, name, record size) -> x0 = bytes or NULL after printing SKIP, x1 = records
load:
    ENTER 32
    mov x19, x1
    mov x20, x2
    add x1, sp, #16
    bl _rt_read_file
    mov x21, x0
    cbz x0, 1f
    ldr x22, [sp, #16]
    udiv x23, x22, x20
    msub x9, x23, x20, x22          ; whole records, at least one
    cmp x9, #0
    ccmp x23, #0, #4, eq
    cset x0, ne
    CHECK "fixture size", x22
    stp x19, x23, [sp]
    CSTR x0, "%s: %ld records\n"
    bl _printf
    mov x0, x21
    mov x1, x23
    b 2f
1:  str x19, [sp]
    CSTR x0, "SKIP %s\n"
    bl _printf
    mov x0, #0
    mov x1, #0
2:  LEAVE

.macro SETB x, y, z, id
    mov w0, #\x
    mov w1, #\y
    mov w2, #\z
    mov w3, #\id
    bl _o_set
.endm
; Block at x,y,z must be id
.macro ISB name, x, y, z, id
    mov w0, #\x
    mov w1, #\y
    mov w2, #\z
    bl _o_get
    cmp w0, #\id
    cset x0, eq
    CHECK "\name", #\y
.endm
.macro HIT x, y, z, face
    ADR x0, hit
    mov w9, #\x
    mov w10, #\y
    stp w9, w10, [x0]
    mov w9, #\z
    mov w10, #\face
    stp w9, w10, [x0, #8]
.endm
.macro BREAK name, x, y, z, want
    HIT \x, \y, \z, FACE_UP
    CKCALL _edit_break
    bl _o_id
    cmp w0, #\want
    cset x0, eq
    CHECK "\name", #\y
.endm
; Place id on a face of x,y,z and expect the return value
.macro PLACE name, x, y, z, face, id, want
    HIT \x, \y, \z, \face
.if \id < NUM_BLOCKS
    OLDST 1, \id
.else
    mov w1, #40000
.endif
    ADR x2, player
    CKCALL _edit_place
    cmp w0, #\want
    cset x0, eq
    CHECK "\name", #\y
.endm
; Place on a face, expect success and the block in the given cell, then clear it
.macro PLACE_AT name, x, y, z, face, id, tx, ty, tz
    PLACE "\name", \x, \y, \z, \face, \id, 1
    ISB "\name (cell)", \tx, \ty, \tz, \id
    SETB \tx, \ty, \tz, B_AIR
.endm
.macro PLAYER x, y, z, flags
    ADR x9, player
    MOV64 x10, \x
    MOV64 x11, \y
    stp x10, x11, [x9, #PL_POS]
    MOV64 x10, \z
    str x10, [x9, #PL_POS+16]
    mov w10, #\flags
    str w10, [x9, #PL_FLAGS]
.endm
; bits of the doubles used for player positions
.set F8_3,   0x402099999999999a     ; 8.3
.set Fround, 0x4002666666666666     ; 2.3, minus 0.3 is just below 2
.set F8_5,   0x4021000000000000
.set F70,    0x4051800000000000
.set F70_5,  0x4051a00000000000
.set F1000,  0x408f400000000000
.set Fm16,   0xc030000000000000     ; -16.0

FN _main
    ENTER
    bl _o_init

    ; --- _aabb_clip
    ADR x19, clip_cases
    mov x20, #0
1:  mov x0, x19
    add x1, x19, #48
    add x2, x19, #72
    ADR x3, point
    stp xzr, xzr, [x3]
    str xzr, [x3, #16]
    CKCALL _aabb_clip
    ldr x9, [x19, #96]
    sxtw x0, w0
    cmp x0, x9
    cset x0, eq
    CHECK "clip face", x20
    ADR x0, point                   ; stays zero on a miss
    add x1, x19, #104
    bl same3
    CHECK "clip point", x20
    add x19, x19, #CR_SIZE
    add x20, x20, #1
    ADR x9, clip_cases_end
    cmp x19, x9
    b.lo 1b

    ADR x0, path_clip
    CSTR x1, "clip.bin"
    mov x2, #128
    bl load
    mov x19, x0
    mov x21, x1
    mov x20, #0
    cbz x0, 3f
2:  mov x0, x19
    add x1, x19, #48
    add x2, x19, #72
    ADR x3, point
    stp xzr, xzr, [x3]
    str xzr, [x3, #16]
    CKCALL _aabb_clip
    mov w22, w0
    cmp w0, #0
    cset x9, ge
    ldr x10, [x19, #96]
    cmp x9, x10
    cset x0, eq
    CHECK "clip.bin hit", x20
    ADR x0, point
    add x1, x19, #104
    bl same3
    CHECK "clip.bin point", x20
    ; The fixture has no face, but the point must lie on the plane of the one returned
    tbnz w22, #31, 4f
    ADR x9, face_plane
    add x9, x9, w22, uxtw #1
    ldrb w10, [x9]
    ldrb w11, [x9, #1]
    ldr d0, [x19, x10, lsl #3]
    ADR x9, point
    ldr d1, [x9, x11, lsl #3]
    fabd d0, d0, d1
    ADR x9, tiny
    ldr d1, [x9]
    fcmp d0, d1
    cset x0, mi
    CHECK "clip.bin face", x20
4:  add x19, x19, #128
    add x20, x20, #1
    cmp x20, x21
    b.lo 2b
3:
    ; --- _ray_traverse
    ADR x19, trav_cases
    mov x20, #0
1:  mov x0, x19
    add x1, x19, #24
    ldr x2, [x19, #48]
    add x3, x19, #64
    ldr w4, [x19, #56]
    bl run_traverse
    CHECK "traverse", x20
    add x19, x19, #TR_SIZE
    add x20, x20, #1
    ADR x9, trav_cases_end
    cmp x19, x9
    b.lo 1b

    ADR x0, path_traverse
    CSTR x1, "traverse.bin"
    mov x2, #440
    bl load
    mov x19, x0
    mov x21, x1
    mov x20, #0
    cbz x0, 3f
2:  mov x0, x19
    add x1, x19, #24
    mov x2, #0
    add x3, x19, #56
    ldr w4, [x19, #48]
    bl run_traverse
    CHECK "traverse.bin", x20
    add x19, x19, #440
    add x20, x20, #1
    cmp x20, x21
    b.lo 2b
3:
    ; --- A world of 4x4 empty chunks around the origin
    mov w19, #-2
1:  mov w20, #-2
2:  mov w0, w19
    mov w1, w20
    bl _chunk_new
    bl _world_insert
    add w20, w20, #1
    cmp w20, #2
    b.lt 2b
    add w19, w19, #1
    cmp w19, #2
    b.lt 1b

    ; --- _ray_pick, one block at a time
    ADR x19, pick_cases
    mov x20, #0
1:  ldp w0, w1, [x19]
    ldp w2, w3, [x19, #8]
    bl _o_set
    ADR x21, hit
    mov x9, #-1
    str x9, [x21, #HT_FACE]
    add x0, x19, #16
    add x1, x19, #40
    ldr d0, [x19, #64]
    mov x2, x21
    CKCALL _ray_pick
    ldp w22, w23, [x19, #96]
    cmp w0, w22
    cset x0, eq
    CHECK "pick result", x20
    ldr w9, [x21, #HT_FACE]
    cbnz w22, 2f
    cmn w9, #1                      ; a miss leaves the hit alone
    cset x0, eq
    CHECK "pick miss untouched", x20
    b 3f
2:  cmp w9, w23
    ldr x9, [x21, #HT_X]
    ldr x10, [x19]
    ccmp x9, x10, #0, eq
    ldr w9, [x21, #HT_Z]
    ldr w10, [x19, #8]
    ccmp w9, w10, #0, eq
    cset x0, eq
    CHECK "pick face and block", x20
    add x0, x21, #HT_POINT
    add x1, x19, #72
    bl same3
    CHECK "pick point", x20
3:  ldp w0, w1, [x19]
    ldr w2, [x19, #8]
    mov w3, #B_AIR
    bl _o_set
    add x19, x19, #PR_SIZE
    add x20, x20, #1
    ADR x9, pick_cases_end
    cmp x19, x9
    b.lo 1b

    ; Past a torch, through water and into the block behind them, across the border at x=-16
    SETB -18, 70, -17, B_WATER
    SETB -17, 70, -17, B_TORCH
    SETB -16, 70, -17, B_STONE
    ADR x0, eye_past_torch
    ADR x1, dir_east
    fmov d0, #8.0
    ADR x2, hit
    CKCALL _ray_pick
    ADR x9, hit
    ldp w10, w11, [x9]
    ldr w12, [x9, #HT_FACE]
    cmp w0, #1
    ccmn w10, #16, #0, eq
    ccmp w12, #FACE_WEST, #0, eq
    cset x0, eq
    CHECK "pick past a torch", #0
    ; The nearer of two blocks wins
    SETB -17, 70, -17, B_STONE
    ADR x0, eye_past_torch
    ADR x1, dir_east
    fmov d0, #8.0
    ADR x2, hit
    CKCALL _ray_pick
    ADR x9, hit
    ldr w10, [x9]
    cmp w0, #1
    ccmn w10, #17, #0, eq
    cset x0, eq
    CHECK "pick nearest", #0

    ; --- _edit_break. Water at -18 stays where it is.
    BREAK "break stone", -17, 70, -17, B_STONE
    ISB "broken", -17, 70, -17, B_AIR
    ISB "water stays", -18, 70, -17, B_WATER
    ISB "neighbour stays", -16, 70, -17, B_STONE
    BREAK "break air", -17, 70, -17, 0
    BREAK "break water", -18, 70, -17, 0
    ISB "water unbroken", -18, 70, -17, B_WATER
    SETB -18, 70, -17, B_LAVA
    BREAK "break lava", -18, 70, -17, 0
    SETB -18, 70, -17, B_AIR
    BREAK "break across border", -16, 70, -17, B_STONE
    SETB 3, -64, -1, B_BEDROCK
    BREAK "break bedrock", 3, -64, -1, 0
    ISB "bedrock stays", 3, -64, -1, B_BEDROCK
    BREAK "missing chunk", 500, 70, 0, 0
    BREAK "above the world", 0, 320, 0, 0
    BREAK "below the world", 0, -65, 0, 0
    ; plants, torches, snow and cactus columns above fall, up to the first block that stands alone
    SETB -1, 64, -1, B_SAND
    SETB -1, 65, -1, B_CACTUS
    SETB -1, 66, -1, B_CACTUS
    SETB -1, 67, -1, B_CACTUS
    SETB -1, 68, -1, B_STONE
    BREAK "break cactus", -1, 66, -1, B_CACTUS
    ISB "cactus below", -1, 65, -1, B_CACTUS
    ISB "cactus above", -1, 67, -1, B_AIR
    ISB "stone stays up", -1, 68, -1, B_STONE
    SETB -1, 66, -1, B_CACTUS
    BREAK "break sand", -1, 64, -1, B_SAND
    ISB "cactus 1", -1, 65, -1, B_AIR
    ISB "cactus 2", -1, 66, -1, B_AIR
    SETB -1, 68, -1, B_AIR
.macro FALLS id
    SETB -1, 64, -1, B_GRASS_BLOCK
    SETB -1, 65, -1, \id
    BREAK "break under \id", -1, 64, -1, B_GRASS_BLOCK
    ISB "\id falls", -1, 65, -1, B_AIR
.endm
    FALLS B_TORCH
    FALLS B_SHORT_GRASS
    FALLS B_DANDELION
    FALLS B_POPPY
    FALLS B_SNOW
    SETB 2, 319, 2, B_STONE
    BREAK "break at the top", 2, 319, 2, B_STONE

    ; --- _edit_place on six faces, across borders in both directions
    PLAYER F1000, F70, F1000, 0
    SETB -17, 70, -17, B_STONE
    PLACE_AT "place down",  -17,70,-17, FACE_DOWN,  B_OAK_PLANKS, -17,69,-17
    PLACE_AT "place up",    -17,70,-17, FACE_UP,    B_OAK_PLANKS, -17,71,-17
    PLACE_AT "place north", -17,70,-17, FACE_NORTH, B_OAK_PLANKS, -17,70,-18
    PLACE_AT "place south", -17,70,-17, FACE_SOUTH, B_OAK_PLANKS, -17,70,-16
    PLACE_AT "place west",  -17,70,-17, FACE_WEST,  B_OAK_PLANKS, -18,70,-17
    PLACE_AT "place east",  -17,70,-17, FACE_EAST,  B_OAK_PLANKS, -16,70,-17
    SETB 0, 70, 0, B_STONE
    PLACE_AT "place north over 0", 0,70,0, FACE_NORTH, B_STONE, 0,70,-1
    PLACE_AT "place west over 0",  0,70,0, FACE_WEST,  B_STONE, -1,70,0
    ; ids, occupied cells, world limits, missing chunks
    PLACE "place air", 0,70,0, FACE_UP, B_AIR, 0
    PLACE "place unknown id", 0,70,0, FACE_UP, NUM_BLOCKS, 0
    SETB 1, 70, 0, B_DIRT
    PLACE "place into dirt", 0,70,0, FACE_EAST, B_STONE, 0
    ISB "dirt stays", 1, 70, 0, B_DIRT
    SETB 1, 70, 0, B_AIR
    SETB 0, 319, 0, B_STONE
    PLACE "place over the top", 0,319,0, FACE_UP, B_STONE, 0
    PLACE_AT "place at the top", 0,319,0, FACE_WEST, B_STONE, -1,319,0
    SETB 0, 319, 0, B_AIR
    SETB 0, -64, 0, B_BEDROCK
    PLACE "place under the bottom", 0,-64,0, FACE_DOWN, B_STONE, 0
    PLACE_AT "place at the bottom", 0,-64,0, FACE_SOUTH, B_STONE, 0,-64,1
    SETB 31, 70, 0, B_STONE
    PLACE "place in a missing chunk", 31,70,0, FACE_EAST, B_STONE, 0
    ; replaceable cells: the hit cell itself, and water behind a face
    SETB 0, 71, 0, B_SHORT_GRASS
    PLACE "replace grass", 0,71,0, FACE_NORTH, B_STONE, 1
    ISB "grass replaced", 0, 71, 0, B_STONE
    ISB "neighbour untouched", 0, 71, -1, B_AIR
    SETB 0, 71, 0, B_SHORT_GRASS
    PLACE "same block again", 0,71,0, FACE_UP, B_SHORT_GRASS, 0
    SETB 0, 71, 0, B_WATER
    PLACE_AT "replace water", 0,70,0, FACE_UP, B_GLASS, 0,71,0
    ; support
    PLACE_AT "torch on stone", 0,70,0, FACE_UP, B_TORCH, 0,71,0
    PLACE "torch on a wall", 0,70,0, FACE_EAST, B_TORCH, 0
    PLACE "torch on a ceiling", 0,70,0, FACE_DOWN, B_TORCH, 0
    SETB 1, 69, 0, B_WATER
    PLACE "torch over water", 0,70,0, FACE_EAST, B_TORCH, 0
    SETB 1, 69, 0, B_STONE
    PLACE_AT "torch beside a wall", 0,70,0, FACE_EAST, B_TORCH, 1,70,0
    PLACE "cactus on stone", 0,70,0, FACE_UP, B_CACTUS, 0
    SETB 0, 70, 0, B_SAND
    PLACE "cactus on sand", 0,70,0, FACE_UP, B_CACTUS, 1
    PLACE_AT "cactus on cactus", 0,71,0, FACE_UP, B_CACTUS, 0,72,0
    SETB 0, 71, 0, B_AIR

    ; --- The player's box: x and z +-0.3, y 70.5 to 72.3, or 72.0 when sneaking
    PLAYER F8_5, F70_5, F8_5, 0
    SETB 9, 70, 8, B_STONE
    SETB 9, 71, 8, B_STONE
    SETB 9, 72, 8, B_STONE
    PLACE "at the feet", 9,70,8, FACE_WEST, B_STONE, 0
    ISB "feet still free", 8, 70, 8, B_AIR
    PLACE "at the body", 9,71,8, FACE_WEST, B_STONE, 0
    PLACE "at the head", 9,72,8, FACE_WEST, B_STONE, 0
    SETB 9, 73, 8, B_STONE
    PLACE_AT "over the head", 9,73,8, FACE_WEST, B_STONE, 8,73,8
    PLACE_AT "slab under the feet", 9,70,8, FACE_WEST, B_OAK_SLAB, 8,70,8
    SETB 8, 70, 8, B_STONE
    PLACE_AT "torch in the body", 9,71,8, FACE_WEST, B_TORCH, 8,71,8
    SETB 8, 70, 8, B_AIR
    PLAYER F8_5, F70_5, F8_5, PF_SNEAK
    PLACE_AT "over a sneaking head", 9,72,8, FACE_WEST, B_STONE, 8,72,8
    PLACE "at a sneaking body", 9,71,8, FACE_WEST, B_STONE, 0
    ; 8.3 - 0.3 touches x=8 from the east; standing on y=70 touches the cell below
    PLAYER F8_3, F70, F8_5, 0
    SETB 6, 70, 8, B_STONE
    PLACE_AT "touching a wall", 6,70,8, FACE_EAST, B_STONE, 7,70,8
    SETB 6, 69, 8, B_STONE
    PLACE_AT "touching, one lower", 6,69,8, FACE_EAST, B_STONE, 7,69,8
    SETB 9, 69, 8, B_STONE
    PLACE_AT "under the feet", 9,69,8, FACE_WEST, B_STONE, 8,69,8
    ; the same with a position that rounds to a hair inside the cell
    PLAYER Fround, F70, F8_5, 0
    SETB 0, 70, 8, B_STONE
    PLACE_AT "touching, rounded", 0,70,8, FACE_EAST, B_STONE, 1,70,8
    ; standing on the corner of four chunks blocks all four cells
    PLAYER Fm16, F70, Fm16, 0
    SETB -17, 70, -17, B_AIR
    SETB -18, 70, -17, B_STONE
    SETB -18, 70, -16, B_STONE
    SETB -15, 70, -17, B_STONE
    SETB -15, 70, -16, B_STONE
    PLACE "corner nw", -18,70,-17, FACE_EAST, B_STONE, 0
    PLACE "corner sw", -18,70,-16, FACE_EAST, B_STONE, 0
    PLACE "corner ne", -15,70,-17, FACE_WEST, B_STONE, 0
    PLACE "corner se", -15,70,-16, FACE_WEST, B_STONE, 0

    CSTR x0, "ray"
    bl _t_done
    LEAVE

.section __TEXT,__const
    .p2align 3
eye_past_torch: .double -20.5, 70.5, -16.125
dir_east:       .double 1, 0, 0
tiny:           .double 1.0e-9
; per face: index of its plane in the box, then the axis
face_plane:     .byte 1,1, 4,1, 2,2, 5,2, 0,0, 3,0
path_clip:      .asciz "test/fixtures/clip.bin"
path_traverse:  .asciz "test/fixtures/traverse.bin"
