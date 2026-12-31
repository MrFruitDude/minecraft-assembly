; Test of the item pictures that show what the player does with a stack of their own: the rod whose hook is out, a bow or crossbow
; being drawn, a loaded crossbow, the selected slot (own_items in screens.s, own in gui.s). fishing.s and explode.s are made up here.
; One picture: build/t_gui/854_inuse.bmp.
;   TN=inuse tools/t.sh screens gui text assets font json pack item menu recipe options nbt rng model gfx snbt ime ../test/stub_gui
.include "test.inc"
.include "parity.inc"
.set CAP, 60000
.set UI_INV, 24
.set UI_VIT, 32
.set UI_FLAGS, 64
.set UI_MAXHP, 72
.set IQ_FLAGS, 0                    ; as in gui.s
.set IQ_CHARGE, 4
.set IQ_PULL, 8
.set IQ_USETICKS, 12
.set IQ_USECYCLE, 16
.set OFFHAND, 40*SK_SIZE
.globl _win_state
.zerofill __DATA,__bss,_win_state,192,4
.zerofill __DATA,__bss,verts,CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,vit,VT_SIZE,4
.zerofill __DATA,__bss,copy,SK_SIZE,4
.zerofill __DATA,__bss,hook,8,3
.zerofill __DATA,__bss,asked,4,2
.zerofill __DATA,__bss,now,8,3
.zerofill __DATA,__bss,nw,64,4
.section __DATA,__data
.p2align 2
.globl _xpl_player_id
_xpl_player_id: .long 77
.text
.p2align 2
; _fish_of(w0 entity id) -> x0 their hook or 0
.globl _fish_of
_fish_of:
    ADR x9, asked
    str w0, [x9]
    ADR x9, hook
    ldr x0, [x9]
    ret
; put(x0 SK*, x1 id, x2 components as text or 0)
put:
    ENTER 48
    mov x19, x0
    mov x20, x2
    mov x21, x1
    bl _item_clear
    mov x0, x21
    bl _item_find
    mov w1, w0
    mov x0, x19
    mov w2, #1
    bl _item_set
    cbz x20, 9f
    ADR x21, nw
    mov x0, x21
    bl _nbtw_init
    mov x0, x20
    mov x1, x21
    bl _snbt_comps
    CHECK "components", xzr
    mov x0, sp
    ldp x1, x2, [x21]
    bl _nbtr_root
    mov x0, x19
    mov x1, sp
    bl _item_comp_set
    mov x0, x21
    bl _nbtw_free
9:  LEAVE
.macro PUT off, item, comps:vararg
    ADR x0, iv
    add x0, x0, #\off
    CSTR x1, "minecraft:\item"
    mov x2, #0
.ifnb \comps
    CSTR x2, \comps
.endif
    bl put
.endm
.macro USE ticks, hand
    ADR x9, vit
    MOV32 w10, \ticks
    str w10, [x9, #VT_USETICKS]
    mov w10, #\hand
    str w10, [x9, #VT_USEHAND]
.endm
.macro HOOK n
    ADR x9, hook
    mov x10, #\n
    str x10, [x9]
.endm
.macro SEL n
    ADR x9, iv
    mov w10, #\n
    str w10, [x9, #IV_SELECTED]
.endm
; what the picture of a slot is told: x20 IQ*
.macro ASK off
    ADR x0, iv
    add x0, x0, #\off
    CKCALL _gui_item_query
    mov x20, x0
.endm
.macro IS name, field, want
    ldr w0, [x20, #\field]
    MOV32 w9, \want
    cmp w0, w9
    mov w10, w0
    cset x0, eq
    CHECK "\name", x10
.endm
.macro ISF name, field, num, den=1  ; f32 num / den
    ldr s0, [x20, #\field]
    MOV32 w9, \num
    scvtf s1, w9
    mov w9, #\den
    scvtf s2, w9
    fdiv s1, s1, s2
    fmov w10, s0
    fcmp s0, s1
    cset x0, eq
    CHECK "\name", x10
.endm
; frame(): one frame with the inventory's slots at the bottom
frame:
    ENTER
    ADR x9, now
    ldr x7, [x9]
    MOV32 w10, 50000000
    add x7, x7, x10
    str x7, [x9]
    ADR x0, verts
    mov w1, #CAP
    mov w2, #854
    mov w3, #480
    mov w4, #2
    mov w5, #0
    mov w6, #0
    CKCALL _gui_begin
    CKCALL _ui_hud
    CKCALL _ui_draw
    CKCALL _gui_end
    ADR x9, fpar
    str w0, [x9, #FP_HUDQUADS]
    LEAVE

FN _main
    ENTER
    mov w0, #60                     ; a loop without end ends the test
    bl _alarm
    bl _assets_open
    cbz w0, 1f
    CSTR x0, "SKIP: no Minecraft install"
    bl _rt_log
    b 99f
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbnz w0, 2f
    bl _recipe_init
    bl _model_init
2:  CKCALL _gui_open
    CKCALL _text_open
    CKCALL _ui_open
    mov x0, #0
    mov w1, #854
    mov w2, #480
    bl _gfx_init
    ADR x9, now
    MOV64 x10, 100000000000
    str x10, [x9]

    ; no inventory at all: nothing is anybody's
    PUT 0, fishing_rod
    HOOK 1
    bl frame
    ASK 0
    IS "no inventory: plain", IQ_FLAGS, 0

    adrp x19, _ui@GOTPAGE
    ldr x19, [x19, _ui@GOTPAGEOFF]
    ADR x9, iv
    str x9, [x19, #UI_INV]
    ADR x9, vit
    str x9, [x19, #UI_VIT]
    MOV32 w10, 0x41a00000           ; 20
    str w10, [x19, #UI_MAXHP]
    str w10, [x9, #VT_HEALTH]
    mov w10, #20
    str w10, [x9, #VT_FOOD]
    mov w10, #1                     ; UF_WORLD
    str w10, [x19, #UI_FLAGS]

    ; rods: 32 selected, 64 carried, 4 cast, 1 in use
    PUT OFFHAND, fishing_rod
    PUT 3*SK_SIZE, fishing_rod
    HOOK 0
    bl frame
    ASK 0
    IS "no hook: only selected", IQ_FLAGS, 96
    ASK OFFHAND
    IS "no hook: other hand", IQ_FLAGS, 0
    HOOK 1
    bl frame
    ADR x9, asked
    ldr w0, [x9]
    cmp w0, #77
    cset x0, eq
    CHECK "asks for the player's own hook", xzr
    ASK 0
    IS "cast from the selected slot", IQ_FLAGS, 100
    ASK OFFHAND
    IS "not both hands", IQ_FLAGS, 0
    ASK 3*SK_SIZE
    IS "not a third rod", IQ_FLAGS, 0
    ADR x0, copy
    CSTR x1, "minecraft:fishing_rod"
    mov x2, #0
    bl put
    ADR x0, copy
    CKCALL _gui_item_query
    mov x20, x0
    IS "not a stack that is nobody's", IQ_FLAGS, 0
    SEL 1                           ; an empty slot: the other hand's
    bl frame
    ASK OFFHAND
    IS "cast from the other hand", IQ_FLAGS, 4
    ASK 0
    IS "no longer from the first slot", IQ_FLAGS, 0
    PUT OFFHAND, stone
    bl frame
    ASK OFFHAND
    IS "a stone is not cast", IQ_FLAGS, 0
    HOOK 0

    ; a bow: 72000 ticks, the first frame sees one or a few less
    PUT SK_SIZE, bow
    PUT 2*SK_SIZE, bow
    USE 71999, 0
    bl frame
    ASK SK_SIZE
    IS "bow in use", IQ_FLAGS, 97
    ISF "one tick", IQ_USETICKS, 1
    USE 71982, 0
    bl frame
    ASK SK_SIZE
    ISF "18 ticks", IQ_USETICKS, 18
    ISF "what is left", IQ_USECYCLE, 71982
    ASK 2*SK_SIZE
    IS "its twin rests", IQ_FLAGS, 0
    ISF "and has no ticks", IQ_USETICKS, 0
    USE 0, 0
    bl frame
    ASK SK_SIZE
    IS "let go", IQ_FLAGS, 96
    ISF "ticks are gone", IQ_USETICKS, 0
    USE 72000, 0                    ; again: counted from the start
    bl frame
    ASK SK_SIZE
    ISF "drawn again", IQ_USETICKS, 0
    USE 0, 0
    bl frame

    ; crossbows
    PUT OFFHAND, crossbow
    USE 72000, 1
    bl frame
    USE 71990, 1
    bl frame
    ASK OFFHAND
    IS "crossbow in the other hand", IQ_FLAGS, 1
    ISF "10 of 25 ticks", IQ_PULL, 10, 25
    IS "not loaded yet", IQ_CHARGE, 0
    PUT OFFHAND, crossbow, "[enchantments={\"minecraft:quick_charge\":3}]"
    ASK OFFHAND
    ISF "10 of 10 with quick charge 3", IQ_PULL, 1
    PUT OFFHAND, crossbow, "[enchantments={\"minecraft:quick_charge\":7}]"
    ASK OFFHAND
    ISF "never less than one tick", IQ_PULL, 10
    PUT OFFHAND, crossbow, "[charged_projectiles=[{id:\"minecraft:arrow\",count:1}]]"
    ASK OFFHAND
    IS "loaded with an arrow", IQ_CHARGE, 1
    ISF "a loaded one is not drawn", IQ_PULL, 0
    USE 0, 0
    bl frame
    PUT 4*SK_SIZE, crossbow, "[charged_projectiles=[{id:\"minecraft:arrow\",count:1},{id:\"minecraft:firework_rocket\",count:1}]]"
    ASK 4*SK_SIZE
    IS "one rocket is enough", IQ_CHARGE, 2
    IS "loaded in any slot", IQ_FLAGS, 0
    PUT 5*SK_SIZE, crossbow, "[charged_projectiles=[]]"
    ASK 5*SK_SIZE
    IS "an empty list is not loaded", IQ_CHARGE, 0
    PUT 6*SK_SIZE, crossbow, "[charged_projectiles=[{id:\"minecraft:arrow\",count:1}]]"

    ; the picture: cast rod | drawn bow | bow | rod | rocket | crossbow | arrow, a rod in the other hand
    PUT OFFHAND, fishing_rod
    HOOK 1
    USE 72000, 0
    bl frame
    USE 71970, 0
    bl frame
    CKCALL _gui_upload
    ADR x20, fpar
    ADR x9, verts
    str x9, [x20, #FP_HUD]
    mov x0, x20
    bl _gfx_frame
    CSTR x0, "build/t_gui/854_inuse.bmp"
    bl _gfx_capture
99: CSTR x0, "inuse"
    bl _t_done
    LEAVE
