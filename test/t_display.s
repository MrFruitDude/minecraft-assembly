; Tests of src/display.s through the real entsave.s and entity.s, with texts of NBT as /summon and /data have them.
;   python3 -I test/display_ref.py > build/t_display/rows.inc
;   ASFLAGS=-Wa,-defsym,REAL_ENTITY=1 tools/t.sh display entsave entity item pack rng nbt json jmath snbt nbtree options ../test/stub_level
; Expected values: Horizon's own tests in game/entities/text_displays.rs, text_display.rs and crates/horizon-assets/src/math.rs
; (svd_decompose), its defaults, sums by hand, and test/display_ref.py for matrices. Components are only counted here: every one
; that was made must be freed. Nothing is written to disk.
.include "test.inc"
.include "parity.inc"
.include "score.inc"
.include "nbtree.inc"
.set DISPLAY_DEFS_ONLY, 1
.include "../display.s"
.include "../../test/save_path.inc"
.set NV_PTR, 0
.set NV_END, 8
.set NV_TYPE, 16
.set NV_SIZE, 48

.data
.p2align 3
Llvl:                               ; LVL
    .long -64, 384, 0, 1
    .long 1, 2
    .quad 100, 0
    .long 0, 0
    .quad 1234, 0
    .quad 0x5DEECE66D^42, 0, 0, 0
    .quad 0, 0
    .space LVL_SIZE-112
.zerofill __DATA,__bss,wr,64,4
.zerofill __DATA,__bss,root,NV_SIZE,3
.zerofill __DATA,__bss,shown,DSH_SIZE,3
.zerofill __DATA,__bss,comps,4,2        ; made and not freed
.zerofill __DATA,__bss,rides,4,2
.zerofill __DATA,__bss,fields,64,3
.zerofill __DATA,__bss,worst,4,2
.section __DATA,__const
.p2align 3
.include "build/t_display/rows.inc"
.set MX_EACH, 12+16+56*2+64
.text
.p2align 2

; what stands aside
FN _phys_collide
    brk #1
FN _veh_of
    ADR x9, rides
    ldr w0, [x9]
    ret
FN _name_comp
    ldr w9, [x0, #NV_TYPE]
    cmp w9, #8
    b.lo 1f
    ldp x9, x10, [x0]
    sub x1, x10, x9
    mov x0, x9
    b _sb_comp
1:  mov x0, #0
    ret
FN _sb_comp
    ENTER
    mov x19, x0
    mov x20, x1
    add x0, x1, #CT_DATA
    bl _rt_alloc
    mov x21, x0
    str w20, [x0, #CT_LEN]
    add x0, x0, #CT_DATA
    mov x1, x19
    mov x2, x20
    bl _memcpy
    ADR x9, comps
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    mov x0, x21
    LEAVE
FN _sb_comp_free
    ADR x9, comps
    ldr w10, [x9]
    sub w10, w10, #1
    str w10, [x9]
    b _rt_free

; made(cstr) -> x0 EN*: summoned
made:
    ENTER
    mov x20, x0
    ADR x0, wr
    bl _nbtw_init
    mov x0, x20
    ADR x1, wr
    CKCALL _snbt_compound
    cbz w0, 9f
    ADR x0, root
    ADR x9, wr
    ldp x1, x2, [x9]
    bl _nbtr_root
    cbz w0, 9f
    ADR x0, Llvl
    ADR x1, root
    CKCALL _entsave_summon
9:  LEAVE
; tree(EN*) -> x0 NT*: what a save has of it
tree:
    ENTER
    mov x20, x0
    ADR x19, wr
    mov x0, x19
    bl _nbtw_init
    mov x0, x19
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x19
    CSTR x1, "e"
    mov x2, x20
    CKCALL _entsave_put
    mov x0, x19
    bl _nbtw_end
    ldp x0, x1, [x19]
    bl _nt_parse
    CSTR x1, "e"
    bl _nt_get
    LEAVE
; merged(x20 EN*, cstr) -> x0 EN*: /data merge entity, as gamecmd.s does it
merged:
    ENTER
    mov x21, x0
    mov x0, x20
    bl tree
    mov x22, x0
    mov x0, x21
    bl _nt_snbt
    mov x1, x0
    mov x0, x22
    bl _nt_merge
    ldr w23, [x20, #EN_ID]
    mov x0, x20
    bl _ent_forget
    mov x0, x22
    bl _nt_bytes
    mov x2, x1
    mov x1, x0
    ADR x0, root
    bl _nbtr_root
    ADR x0, Llvl
    ADR x1, root
    CKCALL _entsave_summon
    mov x24, x0
    mov w1, w23
    bl _ent_set_id
    mov x0, x24
    LEAVE
.macro MAKE snbt:vararg
    CSTR x0, \snbt
    bl made
    mov x20, x0
.endm
.macro MERGE snbt:vararg
    CSTR x0, \snbt
    bl merged
    mov x20, x0
.endm
; has(x20 EN*, cstr expected) -> w0 1: all this is in its compound; same(.., x1 key): exactly this under the key
has:
    ENTER
    mov x21, x0
    mov x0, x20
    bl tree
    mov x22, x0
    mov x0, x21
    bl _nt_snbt
    mov x1, x22
    bl _nt_match
    LEAVE
same:
    ENTER
    mov x21, x0
    mov x23, x1
    mov x0, x20
    bl tree
    mov x1, x23
    bl _nt_get
    mov x22, x0
    cbz x0, 8f
    mov x0, x21
    bl _nt_snbt
    cbz x0, 8f
    mov x1, x22
    bl _nt_eq
    LEAVE
8:  mov w0, #0
    LEAVE
.macro HAS text, snbt:vararg
    CSTR x0, \snbt
    bl has
    CHECK "\text", #0
.endm
.macro SAME text, key, snbt:vararg
    CSTR x0, \snbt
    CSTR x1, "\key"
    bl same
    CHECK "\text", #0
.endm
.macro LACKS text, key
    mov x0, x20
    bl tree
    CSTR x1, "\key"
    bl _nt_get
    cmp x0, #0
    cset w0, eq
    CHECK "\text", #0
.endm
.macro OK text, cond
    cset w0, \cond
    CHECK "\text", #0
.endm
.macro IS text, reg, want
    MOV32 w10, \want
    cmp \reg, w10
    OK "\text", eq
.endm
.macro LOOK t
    fmov s0, \t
    bl look
.endm
; look(s0 partial): shown, from yaw and pitch 0
look:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x20
    ADR x1, shown
    movi d1, #0
    movi d2, #0
    CKCALL _disp_shown
    ldp x29, x30, [sp], #16
    ret
.macro F32 text, off, want              ; bits
    ADR x9, shown
    ldr w9, [x9, #\off]
    IS "\text", w9, \want
.endm
.macro F64 text, off, want
    ADR x9, shown
    ldr d0, [x9, #\off]
    MOV64 x10, \want
    fmov d1, x10
    fcmp d0, d1
    OK "\text", eq
.endm
; time(w0 ticks): so many game ticks, each with its own
time:
    ENTER
    mov w21, w0
1:  ADR x9, Llvl
    ldr x10, [x9, #LVL_TIME]
    add x10, x10, #1
    str x10, [x9, #LVL_TIME]
    mov x0, x20
    CKCALL _disp_tick
    subs w21, w21, #1
    b.ne 1b
    LEAVE
.macro TICK n=1
    mov w0, #\n
    bl time
.endm
; put(d0, d1, d2; x20): where it belongs from now on
.macro PUT x, y, z
    MOV64 x9, \x
    MOV64 x10, \y
    MOV64 x11, \z
    stp x9, x10, [x20, #EN_POS]
    str x11, [x20, #EN_POS+16]
.endm
.macro META ix, ser, a, b=0, c=0, d=0
    ADR x3, fields
    MOV64 x9, \a
    MOV64 x10, \b
    stp x9, x10, [x3]
    MOV64 x9, \c
    MOV64 x10, \d
    stp x9, x10, [x3, #16]
    mov x0, x20
    mov w1, #\ix
    mov w2, #\ser
    CKCALL _disp_meta
.endm
.macro COMPS text, want
    ADR x9, comps
    ldr w9, [x9]
    IS "\text", w9, \want
.endm
.macro RECORDS text, want
    GOT x9, _disp_records
    ldr w9, [x9]
    IS "\text", w9, \want
.endm
.macro BORN name
    CSTR x0, "{id:\name,Pos:[0d,0d,0d]}"
    bl made
    mov x20, x0
    CKCALL _disp_born
.endm

.set D_HALF, 0x3fe0000000000000
.set D_1, 0x3ff0000000000000
.set D_2, 0x4000000000000000
.set D_4, 0x4010000000000000
.set D_8, 0x4020000000000000
.set D_9, 0x4022000000000000
.set D_64, 0x4050000000000000
.set D_65_8, 0x4050733333333333
.set F_HALF, 0x3f000000
.set F_1, 0x3f800000
.set F_2, 0x40000000
.set F_4, 0x40800000
.set F_90, 0x42b40000

; what a save has: defaults, all values, and what is wrong
saves:
    ENTER
    MAKE "{id:text_display,Pos:[8.5d,64d,8.5d]}"
    cmp x20, #0
    OK "a text display is summoned", ne
    HAS "defaults", "{billboard:'fixed',interpolation_duration:0,teleport_duration:0,view_range:1f,shadow_radius:0f,shadow_strength:1f,width:0f,height:0f,glow_color_override:-1}"
    HAS "defaults of a text", "{text:'',line_width:200,text_opacity:-1b,background:1073741824,alignment:'center',shadow:0b,see_through:0b,default_background:0b}"
    SAME "no shape is the identity", "transformation", "{translation:[0f,0f,0f],left_rotation:[0f,0f,0f,1f],scale:[1f,1f,1f],right_rotation:[0f,0f,0f,1f]}"
    LACKS "no brightness", "brightness"
    LACKS "no start_interpolation", "start_interpolation"
    LOOK #0.0
    IS "it is one", w0, 1
    F32 "kind text", DSH_KIND, DK_TEXT
    F32 "as bright as it is there", DSH_BRIGHT, 0xffffffff
    F32 "line width 200", DSH_LINEW, 200
    F32 "opacity -1", DSH_OPAC, 0xffffffff
    F64 "it stands at 8.5", DSH_POS, 0x4021000000000000

    MAKE "{id:text_display,Pos:[0d,0d,0d],text:{text:'hi',color:'red'},line_width:80,text_opacity:-26,background:-65536,alignment:'left',shadow:1b,see_through:1,default_background:1b,billboard:'center',interpolation_duration:7,teleport_duration:80,view_range:2,shadow_radius:0.5d,shadow_strength:0.25f,width:3f,height:4f,glow_color_override:255,brightness:{block:3,sky:12},start_interpolation:5}"
    HAS "all there", "{text:{text:'hi',color:'red'},line_width:80,text_opacity:-26b,background:-65536,alignment:'left',shadow:1b,see_through:1b,default_background:1b,billboard:'center',interpolation_duration:7,teleport_duration:59,view_range:2f,shadow_radius:0.5f,shadow_strength:0.25f,width:3f,height:4f,glow_color_override:255,brightness:{block:3,sky:12}}"
    LACKS "the start is not saved", "start_interpolation"
    TICK
    LOOK #0.0
    F32 "3 and 12", DSH_BRIGHT, 0xc00030
    F32 "all flags and left", DSH_FLAGS, 15
    F32 "opacity -26", DSH_OPAC, 0xffffffe6
    F32 "red behind", DSH_BACK, 0xffff0000
    F32 "range 2", DSH_RANGE, F_2
    F32 "radius", DSH_SRAD, F_HALF
    F32 "glows blue", DSH_GLOW, 255
    ADR x9, shown
    ldr x9, [x9, #DSH_TEXT]
    cmp x9, #0
    OK "it has its text", ne

    MAKE "{id:text_display,Pos:[0d,0d,0d],text:[],alignment:'middle',billboard:7,teleport_duration:-4,brightness:{block:16,sky:3},transformation:{translation:[1f,2f,3f],scale:[2f,2f,2f],left_rotation:[0f,0f,0f,1f]},width:'x'}"
    HAS "wrong ones are the defaults", "{text:'',alignment:'center',billboard:'fixed',teleport_duration:0,width:0f}"
    LACKS "too bright is none", "brightness"
    SAME "three of four parts are none", "transformation", "{translation:[0f,0f,0f],left_rotation:[0f,0f,0f,1f],scale:[1f,1f,1f],right_rotation:[0f,0f,0f,1f]}"
    MAKE "{id:text_display,Pos:[0d,0d,0d],transformation:[1f,0f,0f,0f,0f,1f,0f,0f,0f,0f,1f,0f,0f,0f,0f]}"
    SAME "15 numbers are none", "transformation", "{translation:[0f,0f,0f],left_rotation:[0f,0f,0f,1f],scale:[1f,1f,1f],right_rotation:[0f,0f,0f,1f]}"
    MAKE "{id:text_display,Pos:[0d,0d,0d],alignment:'right',transformation:{translation:[-0f,2,-1.5d],scale:[1f,-1f,0f],left_rotation:[0f,0f,0f,2f],right_rotation:[0f,3f,0f,4f]}}"
    HAS "right", "{alignment:'right'}"
    SAME "lists of any number, unit rotations, no -0", "transformation", "{translation:[0f,2f,-1.5f],left_rotation:[0f,0f,0f,1f],scale:[1f,-1f,0f],right_rotation:[0f,0.6f,0f,0.8f]}"
    ; angle -pi about (0, 0, 2): the axis keeps its length, sin(pi/2) * 2 = 2, cos = 0
    MAKE "{id:block_display,Pos:[0d,0d,0d],transformation:{translation:[0f,0f,0f],scale:[1f,1f,1f],left_rotation:{angle:-3.1415927f,axis:[0f,0f,2f]},right_rotation:[0f,0f,0f,2f]}}"
    TICK
    HAS "no state is air", "{block_state:'minecraft:air'}"
    mov x0, x20
    bl tree
    CSTR x1, "transformation"
    bl _nt_get
    CSTR x1, "left_rotation"
    bl _nt_get
    mov x1, #0
    mov x2, #200
    bl _nt_text
    CSTR x1, "[0.0f,0.0f,2.0f,"
    mov x2, #16
    bl _strncmp
    cmp w0, #0
    OK "axis and angle", eq

    MAKE "{id:block_display,Pos:[0d,0d,0d],block_state:{Name:'minecraft:oak_stairs',Properties:{facing:'south',half:'top'}}}"
    LOOK #0.0
    F32 "kind block", DSH_KIND, DK_BLOCK
    ADR x9, shown
    ldr w21, [x9, #DSH_STATE]
    mov w0, w21
    CSTR x1, "facing"
    bl _st_get_str
    CSTR x1, "south"
    bl _strcmp
    cmp w0, #0
    OK "faces south", eq
    mov w0, w21
    CSTR x1, "half"
    bl _st_get_str
    CSTR x1, "top"
    bl _strcmp
    cmp w0, #0
    OK "is on top", eq
    MAKE "{id:block_display,Pos:[0d,0d,0d],block_state:{Name:'minecraft:stone'}}"
    LOOK #0.0
    ADR x9, shown
    ldr w9, [x9, #DSH_STATE]
    cmp w9, #0
    OK "stone", gt
    LACKS "a block has no text", "text"

    MAKE "{id:item_display,Pos:[0d,0d,0d],item:{id:'minecraft:diamond_sword',count:1},item_display:'gui'}"
    HAS "an item", "{item:{id:'minecraft:diamond_sword',count:1},item_display:'gui'}"
    LOOK #0.0
    F32 "kind item", DSH_KIND, DK_ITEM
    F32 "gui", DSH_CTX, 6
    MERGE "{item_display:'on_shelf'}"
    TICK
    LOOK #0.0
    F32 "on a shelf", DSH_CTX, 9
    MERGE "{item_display:'thirdperson_lefthand'}"
    HAS "left hand", "{item_display:'thirdperson_lefthand'}"
    MAKE "{id:item_display,Pos:[0d,0d,0d]}"
    HAS "no item", "{item_display:'none'}"
    LACKS "no item at all", "item"
    LEAVE

; 16 numbers are taken apart as MatrixUtil.svdDecompose does; math.rs has the bits
shapes:
    ENTER
    MAKE "{id:item_display,Pos:[0d,0d,0d],transformation:[2f,0f,0f,1f,0f,3f,0f,-2f,0f,0f,.5f,.25f,0f,0f,0f,1f]}"
    SAME "scaled", "transformation", "{translation:[1f,-2f,.25f],left_rotation:[0f,0f,0f,1f],scale:[2f,3f,.5f],right_rotation:[0f,0f,0f,1f]}"
    MAKE "{id:item_display,Pos:[0d,0d,0d],transformation:[0f,-1f,0f,.5f,1f,0f,0f,0f,0f,0f,1f,0f,0f,0f,0f,1f]}"
    SAME "a quarter turn", "transformation", "{translation:[.5f,0f,0f],left_rotation:[0f,0f,0.70710677f,0.70710677f],scale:[0.99999994f,0.99999994f,1f],right_rotation:[0f,0f,0f,1f]}"
    MAKE "{id:item_display,Pos:[0d,0d,0d],transformation:[1f,.5f,0f,0f,0f,1f,0f,0f,.25f,0f,2f,3f,0f,0f,0f,2f]}"
    SAME "sheared", "transformation", "{translation:[0f,0f,1.5f],left_rotation:[0.008022323f,0.04512704f,0.32995287f,0.942884f],scale:[0.63730145f,0.38816732f,1.0105933f],right_rotation:[-0.024107965f,-0.08208887f,-0.44251576f,0.8926703f]}"
    LEAVE

; Horizon's RemoteTextDisplay tests
glides:
    ENTER
    BORN text_display
    TICK
    META 8, 1, 0
    META 9, 1, 4
    META 10, 1, 2
    META 11, 39, F_4, 0, 0
    TICK
    LOOK #0.5
    F32 "half a tick of four: 0.5", DSH_MX+48, F_HALF
    PUT D_2, 0, 0
    MOV32 w9, F_90
    str w9, [x20, #EN_YAW]
    TICK
    LOOK #1.0
    F64 "half way there", DSH_POS, D_1
    LOOK #0.5
    F64 "between the ticks", DSH_POS, D_HALF
    TICK
    LOOK #1.0
    F64 "there", DSH_POS, D_2
    LOOK #0.0
    ; two of four ticks after its start: x is 2, turned by 45 degrees at the start of this tick
    ADR x9, shown
    ldp s0, s1, [x9, #DSH_MX+48]
    ldr s2, [x9, #DSH_MX+56]
    fmul s0, s0, s0
    fmul s2, s2, s2
    fadd s0, s0, s2
    fsqrt s0, s0
    fmov s1, #2.0
    fabd s0, s0, s1
    MOV32 w9, 0x35800000
    fmov s1, w9
    fcmp s0, s1
    OK "two ticks later: 2", mi
    ADR x9, shown
    ldr s0, [x9, #DSH_MX+48]                ; 2 cos 45
    MOV32 w9, 0x3fb504f3
    fmov s1, w9
    fabd s0, s0, s1
    MOV32 w9, 0x35800000
    fmov s1, w9
    fcmp s0, s1
    OK "turned by 45", mi

    ; a handle's teleport with four ticks: 2 after one, 8 after four
    BORN text_display
    META 10, 1, 4
    TICK
    PUT D_8, 0, 0
    TICK
    LOOK #1.0
    F64 "a quarter", DSH_POS, D_2
    TICK 3
    LOOK #1.0
    F64 "all of it", DSH_POS, D_8

    ; without a duration it jumps
    BORN text_display
    TICK
    PUT D_8, 0, 0
    TICK
    LOOK #0.0
    F64 "a jump", DSH_POS, D_8

    ; a move and then a shorter duration in the same tick: the move has the old one
    BORN text_display
    META 10, 1, 4
    TICK
    PUT D_8, 0, 0
    META 10, 1, 0
    TICK
    LOOK #1.0
    F64 "the old duration counts", DSH_POS, D_2

    ; it rides
    BORN text_display
    META 10, 1, 3
    PUT D_9, D_64, D_9
    ADR x9, rides
    mov w10, #5
    str w10, [x9]
    TICK
    PUT 0, D_65_8, 0
    TICK
    PUT 0, D_65_8, 0
    TICK
    PUT D_1, D_65_8, 0
    LOOK #0.5
    F64 "seat to seat", DSH_POS, D_HALF
    F64 "its height", DSH_POS+8, D_65_8
    ADR x9, rides
    str wzr, [x9]
    LEAVE

; the numbers between two shapes
blends:
    ENTER
    BORN text_display
    TICK
    META 8, 1, 0
    META 9, 1, 2
    META 18, 3, F_2
    META 19, 3, 0x3e800000
    META 26, 0, 40
    META 25, 1, 0x80ff0001
    TICK
    LOOK #0.0
    F32 "radius 0 at first", DSH_SRAD, 0
    TICK
    LOOK #0.0
    F32 "radius 1", DSH_SRAD, F_1
    F32 "strength 0.625", DSH_SSTR, 0x3f200000
    F32 "opacity -1 to 40: 19", DSH_OPAC, 19          ; -1 + floor(20.5)
    F32 "channels", DSH_BACK, 0x607f0000              ; 40 + (80 - 40) / 2, floor(127.5), 0, floor(0.5)
    TICK
    LOOK #0.0
    F32 "strength 0.25", DSH_SSTR, 0x3e800000
    F32 "there", DSH_BACK, 0x80ff0001
    ; a new one on its way starts from where it is seen
    BORN text_display
    TICK
    META 8, 1, 0
    META 9, 1, 4
    META 18, 3, F_4
    TICK 3
    LOOK #0.0
    F32 "2 of 4", DSH_SRAD, F_2
    META 8, 1, 0
    META 18, 3, 0
    TICK
    LOOK #0.0
    F32 "on from 2", DSH_SRAD, F_2
    TICK 2
    LOOK #0.0
    F32 "back to 1", DSH_SRAD, F_1
    ; a delay
    BORN text_display
    TICK
    META 8, 1, 3
    META 9, 1, 1
    META 18, 3, F_4
    TICK 4
    LOOK #0.0
    F32 "waits", DSH_SRAD, 0
    LOOK #0.5
    F32 "then goes", DSH_SRAD, F_2
    ; wrong ones change nothing
    META 18, 1, 5
    META 11, 3, F_1
    META 28, 0, 1
    META 7, 0, 1
    META 24, 1, 80
    META 27, 0, 24
    TICK
    LOOK #1.0
    F32 "radius stays", DSH_SRAD, F_4
    F32 "no translation", DSH_MX+48, 0
    F32 "line width 80", DSH_LINEW, 80
    F32 "left and right", DSH_FLAGS, 24
    META 11, 39, 0x7fc00000
    TICK 9
    LOOK #1.0
    F32 "what is no number is not drawn", DSH_FINITE, 0
    LEAVE

; /data merge entity
merges:
    ENTER
    MAKE "{id:text_display,Pos:[0d,0d,0d],text:'a',interpolation_duration:4}"
    TICK
    LOOK #0.0
    F32 "finite", DSH_FINITE, 1
    MERGE "{start_interpolation:0,shadow_radius:4f}"
    TICK
    LOOK #0.0
    F32 "0 at the start", DSH_SRAD, 0
    TICK
    LOOK #0.0
    F32 "1 later", DSH_SRAD, F_1
    TICK 4
    LOOK #0.0                               ; it goes on from what was seen last
    MERGE "{start_interpolation:0,shadow_radius:0f}"
    TICK
    LOOK #0.0
    F32 "again from 4", DSH_SRAD, F_4
    TICK 2
    LOOK #0.0
    F32 "2 of 4", DSH_SRAD, F_2
    TICK 4
    MERGE "{shadow_radius:4f}"
    TICK
    LOOK #0.0
    F32 "without a start: at once", DSH_SRAD, F_4
    HAS "the text is still there", "{text:'a'}"
    MERGE "{Pos:[8d,0d,0d]}"
    TICK
    LOOK #0.0
    F64 "moved at once", DSH_POS, D_8
    MERGE "{teleport_duration:4}"
    TICK
    MERGE "{Pos:[0d,0d,0d]}"
    TICK 2
    LOOK #1.0
    F64 "half way back", DSH_POS, D_4
    ; one that was away for a while starts anew
    ADR x9, Llvl
    ldr x10, [x9, #LVL_TIME]
    add x10, x10, #50
    str x10, [x9, #LVL_TIME]
    MERGE "{interpolation_duration:4,shadow_radius:1f}"
    TICK
    LOOK #0.0
    F32 "as it is saved", DSH_SRAD, F_1
    F64 "where it belongs", DSH_POS, 0
    LEAVE

; texts are shared and freed
texts:
    ENTER
    CKCALL _disp_clear
    RECORDS "none known", 0
    COMPS "none held", 0
    BORN text_display
    ADR x21, abc
    ADR x3, fields
    mov x9, #6
    stp x21, x9, [x3]
    mov x0, x20
    mov w1, #23
    mov w2, #5
    CKCALL _disp_meta
    COMPS "one", 1
    TICK
    COMPS "still one", 1
    ADR x3, fields
    mov x9, #5
    stp x21, x9, [x3]
    mov x0, x20
    mov w1, #23
    mov w2, #5
    CKCALL _disp_meta
    COMPS "old and new", 2
    LOOK #0.0
    ADR x9, shown
    ldr x9, [x9, #DSH_TEXT]
    ldr w9, [x9, #CT_LEN]
    IS "the old one is seen", w9, 6
    TICK
    COMPS "the new one", 1
    LOOK #0.0
    ADR x9, shown
    ldr x9, [x9, #DSH_TEXT]
    ldr w9, [x9, #CT_LEN]
    IS "and seen", w9, 5
    RECORDS "one known", 1
    ; many come and go: records of those that are gone are dropped
    mov w21, #400
1:  BORN block_display
    mov x0, x20
    bl _ent_remove
    mov x0, x20
    bl _ent_forget
    ADR x9, Llvl
    ldr x10, [x9, #LVL_TIME]
    add x10, x10, #1
    str x10, [x9, #LVL_TIME]
    subs w21, w21, #1
    b.ne 1b
    GOT x9, _disp_records
    ldr w9, [x9]
    cmp w9, #200
    OK "not 400 records", lt
    CKCALL _disp_clear
    RECORDS "none left", 0
    COMPS "none left over", 0
    MAKE "{id:pig,Pos:[0d,0d,0d]}"
    LOOK #0.0
    IS "a pig is none", w0, 0
    RECORDS "nor is it known", 0
    LEAVE
.section __TEXT,__const
abc: .byte 8, 0, 3
    .ascii "abcd"
.text
.p2align 2

; the rows of display_ref.py
matrices:
    ENTER
    ADR x21, mx_rows
    mov w22, #0
1:  BORN item_display
    ldp s0, s1, [x21, #12]
    stp s0, s1, [x20, #EN_YAW]
    mov x0, x20
    CKCALL _disp_born
    ldr w9, [x21]
    ADR x3, fields
    str x9, [x3]
    mov x0, x20
    mov w1, #15
    mov w2, #0
    CKCALL _disp_meta
    add x0, x21, #28
    bl shape
    TICK
    META 8, 1, 0
    META 9, 1, 4
    add x0, x21, #28+56
    bl shape
    ldr w0, [x21, #4]
    add w0, w0, #1
    bl time
    mov x0, x20
    ADR x1, shown
    ldr s0, [x21, #8]
    ldp s1, s2, [x21, #20]
    CKCALL _disp_shown
    ADR x9, shown
    add x10, x21, #28+112
    mov w11, #16
    movi d3, #0
2:  ldr s0, [x9], #4
    ldr s1, [x10], #4
    fabd s0, s0, s1
    fmax s3, s3, s0
    subs w11, w11, #1
    b.ne 2b
    ADR x9, worst
    ldr s0, [x9]
    fmax s0, s0, s3
    str s0, [x9]
    MOV32 w9, 0x37a7c5ac                    ; 2e-5
    fmov s0, w9
    fcmp s3, s0
    cset w0, mi
    CHECK "matrix", x22
    add x21, x21, #MX_EACH
    add w22, w22, #1
    cmp w22, #MX_ROWS
    b.lo 1b
    ADR x9, worst
    ldr s0, [x9]
    fcvt d0, s0
    str d0, [sp, #-16]!
    CSTR x0, "worst difference of a matrix %g\n"
    bl _printf
    add sp, sp, #16
    LEAVE
; shape(x0 f32[14]; x20): 11 to 14
shape:
    ENTER
    mov x21, x0
.irp r, 0, 1, 2, 3
    ADR x3, fields
  .irp k, 0, 1, 2, 3
    .if \r < 2
      .if \k < 3
    ldr w9, [x21, #\r*12+\k*4]
      .endif
    .else
    ldr w9, [x21, #24+(\r-2)*16+\k*4]
    .endif
    str x9, [x3, #\k*8]
  .endr
    mov x0, x20
    mov w1, #11+\r
    mov w2, #39+(\r>>1)
    CKCALL _disp_meta
.endr
    LEAVE

nomem:
    brk #2
FN _main
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP display: no build/pack/26.4.1.pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  bl _ent_init
    bl _entsave_init
    CKCALL _display_init
    IS "init", w0, 0
    ADR x0, nomem
    bl _nt_begin
    bl saves
    bl shapes
    bl glides
    bl blends
    bl merges
    bl texts
    bl matrices
    CSTR x0, "display"
    bl _t_done
    LEAVE
