; Test of the toasts: src/toast.s. test/toast_ref.py makes random days of toasts (build/t_toast/cases.bin), this plays them and
; writes what was where to build/t_toast/got.bin, and the script compares that with its own rules. Pictures of some moments go to
; build/t_toast/<name>.bmp.
;   python3 test/toast_ref.py make; TN=toast tools/t.sh gui text assets font json pack item recipe options nbt rng model gfx netbuf language ../test/stub_gui; python3 test/toast_ref.py check
; PACK=path takes another pack than build/pack/26.4.1.pack.
.set TOAST_ALONE, 1                 ; srvpack.s and rpload.s are played here
.include "../toast.s"
.include "test.inc"
.set CAP, 20000
.set GU_DEPTH_, 56                  ; gui.s
.set OUTMAX, 0x4000000

.globl _lang_sel, _ui_lang          ; screens.s, for language.s
.zerofill __DATA,__common,_lang_sel,8,3
.zerofill __DATA,__common,_ui_lang,8,3
.globl _ui, _adv_queue, _adv_queued, _adv_world
.zerofill __DATA,__common,_ui,UI_SIZE,4
.zerofill __DATA,__common,_adv_queue,8*ADV_QUEUE,3
.zerofill __DATA,__common,_adv_queued,4,2
.zerofill __DATA,__common,_adv_world,4,2
.zerofill __DATA,__bss,verts,CAP*4*HV_SIZE,4
.zerofill __DATA,__bss,fpar,FP_SIZE,4
.zerofill __DATA,__bss,path,256,4
.zerofill __DATA,__bss,now,8,3
.zerofill __DATA,__bss,row,8,3
.zerofill __DATA,__bss,len,8,3
.zerofill __DATA,__bss,heard,4*8,3
.zerofill __DATA,__bss,heardn,4,2
.zerofill __DATA,__bss,outp,8,3
.zerofill __DATA,__bss,outb,8,3
.zerofill __DATA,__bss,quads,4,2
.zerofill __DATA,__bss,tls,2*MAX_LINE*TL_SIZE,3
.zerofill __DATA,__bss,pnow,SRG_SIZE,3  ; what srvpack.s would say
.zerofill __DATA,__bss,lfail,4,2
.zerofill __DATA,__bss,some,16,2        ; recipes with one display each

.macro IS name, a, b
    mov w9, \a
    cmp w9, \b
    cset x0, eq
    CHECK "\name", x9
.endm
.macro PASS ms
    MOV64 x0, \ms*1000000
    bl frame
.endm
.macro SHOT name
    CSTR x0, "\name"
    bl shot
.endm
; EV kind, "name": an event of advance.s
.macro EV kind, name
    CSTR x0, "minecraft:\name"
    .if \kind
    bl _recipe_find
    .else
    bl number_of
    .endif
    mov w1, w0
    mov w0, #\kind
    bl event
.endm

.text
.p2align 2
; ---- advance.s and soundev.s
FN _adv_rec
    LDV x9, row
    ldr w10, [x9, #AH_ADV]
    add x9, x9, x10, lsl #2
    ubfiz x0, x0, #6, #32
    add x0, x9, x0
    ret
FN _adv_icon
    ENTER
    mov x19, x1
    bl _adv_rec
    ldr w1, [x0, #AD_ICON]
    mov x0, x19
    mov w2, #1
    bl _item_set
    LEAVE
FN _se_play_ui
    ADR x9, heardn
    ldr w10, [x9]
    cmp w10, #8
    b.hs 1f
    add w11, w10, #1
    str w11, [x9]
    ADR x9, heard
    str w0, [x9, w10, uxtw #2]
1:  mov w0, #0
    ret

; ---- srvpack.s and rpload.s
FN _srp_progress
    ADR x9, pnow
    ldp q0, q1, [x9]
    stp q0, q1, [x0]
    ldr w0, [x9, #SRG_NO]
    ldr w9, [x9, #SRG_STATE]
    cmp w9, #0
    csel w0, w0, wzr, ne
    ret
FN _rl_failed
    ADR x9, lfail
    ldr w0, [x9]
    str wzr, [x9]
    ret

; crc(cstr or 0) -> w0
crc:cbz x0, 1f
    ENTER
    mov x19, x0
    bl _strlen
    mov w2, w0
    mov x1, x19
    mov x0, #0
    bl _crc32
    LEAVE
1:  mov w0, #0
    ret

; number_of(cstr id) -> w0 index or -1
number_of:
    ENTER
    mov x19, x0
    mov w20, #0
1:  LDV x9, row
    ldr w9, [x9, #AH_NADV]
    cmp w20, w9
    b.hs 8f
    mov w0, w20
    bl _adv_rec
    ldr w0, [x0, #AD_NAME]
    bl _pack_str
    mov x1, x19
    bl _strcmp
    cbz w0, 9f
    add w20, w20, #1
    b 1b
8:  mov w20, #-1
9:  mov w0, w20
    LEAVE
; event(w0 kind, w1 index)
event:
    ENTER
    mov w19, w0
    mov w20, w1
    cmp w1, #0
    cset x0, ge
    CHECK "the event's name", x19
    LDV w9, _adv_queued
    and w10, w9, #ADV_QUEUE-1
    ADR x11, _adv_queue
    add x11, x11, w10, uxtw #3
    stp w19, w20, [x11]
    add w9, w9, #1
    STV w9, _adv_queued
    LEAVE

; frame(x0 ns since the last)
frame:
    ENTER
    LDV x7, now
    add x7, x7, x0
    STV x7, now
    STV wzr, heardn
    ADR x0, verts
    mov w1, #CAP
    mov w2, #854
    mov w3, #480
    mov w4, #2
    mov w5, #0
    mov w6, #0
    bl _gui_begin
    CKCALL _toast_draw
    ADR x9, _gui
    ldr w9, [x9, #GU_DEPTH_]
    cmp w9, #0
    cset x0, eq
    CHECK "pushes and pops", x9
    bl _gui_end
    STV w0, quads
    LEAVE
shot:
    ENTER 16
    mov x19, x0
    mov x0, #0
    bl frame
    ADR x20, fpar
    str w0, [x20, #FP_HUDQUADS]
    ADR x9, verts
    str x9, [x20, #FP_HUD]
    mov x0, x20
    bl _gfx_frame
    str x19, [sp]
    ADR x0, path
    mov x1, #256
    CSTR x2, "build/t_toast/%s.bmp"
    bl _snprintf
    ADR x0, path
    bl _gfx_capture
    LEAVE

; ---- the script's days. Words: 0 the end; 1 frame, us; 2 advancement, frame 0..2; 3 recipes, n; 4 another world;
; 5 multiplier in tenths; 6 F1, on; 7 clear; 8 the packs of a server: number, state, count, total, failed, i64 bytes, i64 all;
; 9 packs could not be used; 10 a toast of the system: SY_*, ms, with a message
put:LDV x9, outp
    str w0, [x9], #4
    STV x9, outp
    ret
days:
    ENTER SK_SIZE
    CSTR x0, "build/t_toast/cases.bin"
    ADR x1, len
    bl _rt_read_file
    cbnz x0, 1f
    mov x0, #0
    CHECK "no cases: run test/toast_ref.py make first", #0
    LEAVE
1:  mov x19, x0
    ADR x20, some
.irp r, furnace, chest, ladder, stick
    CSTR x0, "minecraft:\r"
    bl _recipe_find
    str w0, [x20], #4
.endr
    MOV64 x0, OUTMAX
    bl _malloc
    STV x0, outb
    STV x0, outp
2:  ldr w20, [x19], #4
    cbz w20, 9f
    cmp w20, #2
    b.lo 3f
    b.eq 4f
    cmp w20, #4
    b.lo 5f
    b.eq 6f
    cmp w20, #6
    b.lo 7f
    b.eq 8f
    cmp w20, #8
    b.eq 81f
    cmp w20, #9
    b.eq 82f
    cmp w20, #10
    b.eq 83f
    CKCALL _toast_clear
    b 2b
81: ADR x9, pnow
    ldp w10, w11, [x19], #8
    str w10, [x9, #SRG_NO]
    str w11, [x9, #SRG_STATE]
    ldp w10, w11, [x19], #8
    stp w10, w11, [x9, #SRG_COUNT]
    ldr w10, [x19], #4
    str w10, [x9, #SRG_FAILED]
    ldp x10, x11, [x19], #16
    stp x10, x11, [x9, #SRG_BYTES]
    b 2b
82: mov w9, #1
    STV w9, lfail
    b 2b
83: ldp w0, w3, [x19], #8
    ldr w9, [x19], #4
    CSTR x1, "a title"
    CSTR x2, "a message"
    cmp w9, #0
    csel x2, x2, xzr, ne
    MOV32 w4, SY_RED
    CKCALL _toast_system
    b 2b
4:  stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov w9, #1
    stp w9, w9, [sp]
    ldr w0, [x19], #4
    mov x1, sp
    CSTR x2, "a title"
    CKCALL _toast_advancement
    b 2b
5:  ldr w1, [x19], #4
    ADR x0, some
    CKCALL _toast_recipes
    b 2b
6:  LDV w9, _adv_world
    add w9, w9, #1
    STV w9, _adv_world
    b 2b
7:  ldr w9, [x19], #4
    ucvtf d0, w9
    fmov d1, #10.0
    fdiv d0, d0, d1
    ADR x9, _ui
    ldr x0, [x9, #UI_OPT]
    LDV w1, ts_opt
    bl _opt_set_d
    b 2b
8:  ldr w9, [x19], #4
    cmp w9, #0
    mov w10, #UF_WORLD
    mov w11, #UF_WORLD|UF_NOHUD
    csel w10, w10, w11, eq
    ADR x9, _ui
    str w10, [x9, #UI_FLAGS]
    b 2b
3:  ldr w0, [x19], #4
    mov w9, #1000
    umull x0, w0, w9
    bl frame
    LDV w0, quads
    cmp w0, #0
    cset w0, ne
    bl put
    LDV w0, heardn
    bl put
    mov w21, #0
31: LDV w9, heardn
    cmp w21, w9
    b.hs 32f
    ADR x9, heard
    ldr w12, [x9, w21, uxtw #2]
    ADR x9, ts_snd                  ; which of the three
    ldp w10, w11, [x9]
    mov w0, #2
    cmp w12, w11
    csinc w0, w0, wzr, ne
    cmp w12, w10
    csel w0, w0, wzr, ne
    bl put
    add w21, w21, #1
    b 31b
32: LDV w0, ts_n
    bl put
    mov w21, #0
33: LDV w9, ts_n
    cmp w21, w9
    b.hs 35f
    TOAST x22, w21
    add w21, w21, #1
    ldr w0, [x22, #TS_KIND]
    bl put
    ldr w0, [x22, #TS_SLOT]
    bl put
    ldr w0, [x22, #TS_PORTION]
    bl put
    ldr w0, [x22, #TS_FULLY]
    bl put
    mov w0, #0
    ldr w9, [x22, #TS_KIND]
    cbz w9, 34f
    mov x0, x22
    bl turn
34: bl put
    b 33b
35: LDV w0, sy_n
    bl put
    ADR x22, sy
    mov w21, #0
36: ldr w9, [x22, #TS_ON]
    cbz w9, 37f
    mov w0, w21
    bl put
    ldr w0, [x22, #TS_SLOT]
    bl put
    ldr w0, [x22, #TS_PORTION]
    bl put
    ldr w0, [x22, #TS_FULLY]
    bl put
    ldr x0, [x22, #TS_TITLE]
    bl crc
    bl put
    ldr x0, [x22, #TS_MSG]
    bl crc
    bl put
37: add x22, x22, #TS_SIZE
    add w21, w21, #1
    cmp w21, #SY_N
    b.lo 36b
    b 2b
9:  CSTR x0, "build/t_toast/got.bin"
    LDV x1, outb
    LDV x2, outp
    sub x2, x2, x1
    bl _rt_write_file
    cmp w0, #0
    cset x0, eq
    CHECK "writes what it got", #0
    LEAVE

; every recipe with a display: it makes something and has a station
every:
    ENTER SK_SIZE
    mov w0, #SEC_RECIPES
    mov x1, sp
    bl _pack_sec
    mov x21, x0
    ldr x20, [sp]
    mov w9, #RC_SIZE
    udiv x20, x20, x9
    mov w19, #0
    mov w22, #0
1:  stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    mov w0, w19
    mov x1, sp
    CKCALL shown_as
    ldrb w9, [x21, #RC_TYPE]
    cmp w9, #RT_SPECIAL             ; never learned
    b.eq 2f
    cmp w9, #RT_BREWING
    b.eq 2f
    cmp w0, #0
    ldr w9, [sp]
    ccmp w9, #0, #4, ne
    ccmp w1, #0, #4, ne
    cset x0, ne
    add w22, w22, #1
    CHECK "a recipe's toast", x19
2:  mov x0, sp
    bl _item_clear
    add x21, x21, #RC_SIZE
    add w19, w19, #1
    cmp w19, w20
    b.lo 1b
    mov w9, #1000
    cmp w22, w9
    cset x0, hi
    CHECK "many recipes", x22
    LEAVE

FN _main
    ENTER
    mov w0, #120
    bl _alarm
    bl _assets_open
    cbz w0, 1f
    CSTR x0, "SKIP: no Minecraft install"
    bl _puts
    b 99f
1:  CSTR x0, "PACK"
    bl _getenv
    CSTR x9, "build/pack/26.4.1.pack"
    cmp x0, #0
    csel x0, x9, x0, eq
    bl _pack_open
    cbz w0, 2f
3:  CSTR x0, "SKIP: no pack with advancements"
    bl _puts
    b 99f
2:  CSTR x0, "mcasm/advancements"
    ADR x1, len
    bl _json_file
    cbz x0, 3b
    STV x0, row
    bl _recipe_init
    bl _model_init
    bl _gui_open
    bl _text_open
    bl _opt_new
    ADR x9, _ui
    str x0, [x9, #UI_OPT]
    mov w10, #UF_WORLD
    str w10, [x9, #UI_FLAGS]
    mov x0, #0
    mov w1, #854
    mov w2, #480
    bl _gfx_init
    ADR x19, fpar
    MOV32 w9, 0x3f800000
    str w9, [x19, #FP_DAY]
    MOV32 w9, 0x3e99999a
    stp w9, w9, [x19, #FP_FOG]
    stp w9, w9, [x19, #FP_SKYTOP]
    MOV64 x9, 100000000000
    STV x9, now
    mov w9, #7
    STV w9, _adv_world

    ; nothing to do
    PASS 1
    LDV w9, quads
    IS "no toast, no quads", w9, #0
    LDV w9, ts_open
    IS "nor a name looked up before the first", w9, #1
    ; what advance.s says
    EV 0, "story/mine_stone"
    EV 0, "nether/all_effects"
    EV 0, "adventure/kill_a_mob"
    EV 1, "map_cloning"
    PASS 1
    LDV w9, ts_n
    IS "four of them", w9, #4
    LDV w9, rv_n
    IS "one for each number of maps", w9, #8
    LDV w9, heardn
    IS "the challenge is heard", w9, #1
    ADR x9, heard
    ldr w9, [x9]
    ADR x10, ts_snd
    ldr w10, [x10, #8]
    IS "and by its own sound", w9, w10
    LDV w9, quads
    IS "outside for now", w9, #0
    PASS 10
    PASS 300
    SHOT "coming"
    PASS 400
    PASS 100
    SHOT "there"
    EV 1, "furnace"
    PASS 5
    LDV w9, rv_n
    IS "it joins", w9, #9
    LDV w9, ts_n
    IS "the same toast", w9, #4
    PASS 2000
    PASS 2600
    PASS 700
    LDV w9, ts_n
    IS "the recipes stay longer", w9, #1
    PASS 2000
    PASS 700
    LDV w9, ts_n
    IS "all gone", w9, #0
    LDV x9, rv
    cmp x9, #0
    cset x0, eq
    CHECK "and what the recipes held", #0
    ; every recipe that can be told
    bl every
    ; stations
.irp r, iron_ingot_from_smelting_raw_iron, stone_slab_from_stone_stonecutting, bolt_armor_trim_smithing_template_smithing_trim, cooked_beef_from_campfire_cooking
    EV 1, "\r"
    PASS 1
    PASS 1
    PASS 700
    SHOT "\r"
    STV wzr, _adv_queued
    LDV w9, _adv_world
    add w9, w9, #1
    STV w9, _adv_world
.endr
    ; a long title
    stp xzr, xzr, [sp, #-SK_SIZE]!
    stp xzr, xzr, [sp, #16]
    mov w9, #1
    stp w9, w9, [sp]
    mov w0, #1
    mov x1, sp
    CSTR x2, "A title that nobody can say in one breath, not even twice"
    CKCALL _toast_advancement
    add sp, sp, #SK_SIZE
    PASS 1
    PASS 1
    PASS 601
    PASS 700
    SHOT "long_label"
    PASS 700
    PASS 1000
    SHOT "long_title"
    PASS 6000
    PASS 1000
    PASS 1
    ; the system's
.macro SAY id, ms, title, msg, color
    mov w0, #\id
    CSTR x1, "\title"
    CSTR x2, "\msg"
    mov w3, #\ms
    MOV32 w4, \color
    CKCALL _toast_system
.endm
.macro ROWS id, title, msg, w, h
    ADR x0, sy+TS_SIZE*\id
    ADR x1, tls
    CKCALL sy_rows
    lsl x0, x0, #32
    orr x0, x0, x1, lsl #24
    orr x0, x0, x2, lsl #12
    orr x0, x0, x3
    MOV64 x9, (\title<<32)|(\msg<<24)|(\w<<12)|\h
    cmp x0, x9
    cset x0, eq
    CHECK "rows and size", #\id
.endm
    LDV w9, sy_n
    IS "none yet", w9, #0
    SAY SY_INSECURE, SYT_LONG, "Short", "One row", SY_YELLOW
    SAY SY_CHUNK_LOAD, SYT_SHORT, "Red and longer than the two hundred pixels that one row may have", "and this has more than two hundred pixels as well, which makes three of them in the end, as one can see", SY_RED
    mov w9, #1
    STV w9, lfail
    ADR x9, pnow
    mov w10, #1
    mov w11, #SRGS_LOADING
    str w10, [x9, #SRG_NO]
    str w11, [x9, #SRG_STATE]
    mov w11, #2
    stp w10, w11, [x9, #SRG_COUNT]
    mov x10, #1280
    mov x11, #-1
    stp x10, x11, [x9, #SRG_BYTES]
    PASS 1
    PASS 700
    ROWS SY_INSECURE, 1, 1, 190, 32
    ROWS SY_LOAD_FAIL, 1, 0, 190, 32
    ADR x0, sy+TS_SIZE*SY_CHUNK_LOAD
    ADR x1, tls
    bl sy_rows
    add w9, w0, w1
    sub w9, w9, #1
    mov w10, #12
    mov w11, #20
    madd w9, w9, w10, w11
    cmp w9, w3
    ccmp w0, #2, #0, eq
    ccmp w1, #3, #0, eq
    cset x0, eq
    CHECK "a long one grows", x1
    LDV w9, sy_n
    IS "four", w9, #4
    SHOT "system"
    ADR x9, pnow
    str wzr, [x9, #SRG_STATE]
    PASS 1
    LDV w9, sy_n
    IS "the connection is over", w9, #3
    PASS 5000
    PASS 700
    LDV w9, sy_n
    IS "the long one stays", w9, #1
    PASS 5000
    PASS 700
    LDV w9, sy_n
    IS "and goes", w9, #0
    bl days
    bl _toast_clear
99: CSTR x0, "toast"
    bl _t_done
    LEAVE
