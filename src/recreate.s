; recreate.s: Re-Create, the button of the world list: Create New World with the choices of a world that is there.
; Horizon (horizon-client/src): title.rs (Mode::Select, 15), title/create_world.rs (of_world), save.rs (read_root, of_generator),
; save/preset_generation.rs (valid_world_gen_settings, read_saved_preset, from_settings); horizon-client-core/src/gamerules.rs.
;   _rc_load(const WE*) -> x0 RC*, or 0: the world cannot be read, and the screen that says so is open
;   _rc_rules()            after _rui_fresh: the rules of the world that is being created are those of the last _rc_load
;   _rc_packs()            after _dps_fresh: its data packs too, with what its level.dat says about them (dpsel.s)
;   _rc_read(cstr world folder, RC*, i32 *rules) -> w0 1, or 0
; Only reads. Not here: the packs of experiments, the layers of a flat world and dimensions other than the presets' own,
; rules we do not know.
.include "macros.inc"
.include "contract.inc"
.include "ui.inc"
.include "recreate.inc"

.set TAG_BYTE, 1                    ; nbt.s
.set TAG_INT, 3
.set TAG_LONG, 4
.set TAG_DOUBLE, 6
.set TAG_STRING, 8
.set TAG_LIST, 9
.set TAG_COMPOUND, 10
.set NV_COUNT, 20
.set NV_SIZE, 48
.set NI_SIZE, 32

.set ST_MODE, 4                     ; u16
.set ST_LEN, 96                     ; i64
.set ST_SIZE, 144
.set S_REG, 0x8000
.set MAX_NBT, 64<<20
.set PATHS, 2048
.set RL_NAME, 0                     ; options.s
.set RL_TYPE, 16                    ; u32 0 switch, 1 number
.set MAXR, 64                       ; rulesui.s
.set RC_NAMES, 1024

.zerofill __DATA,__bss,rc,RC_SIZE,4
.zerofill __DATA,__bss,rc_rules,4*MAXR,3
.set MAXPACK, 512                   ; as in dpsel.s
.zerofill __DATA,__bss,rc_at,PATHS,3        ; the folder of the last _rc_load
.zerofill __DATA,__bss,rc_id,PATHS,3
.zerofill __DATA,__bss,rc_ids,2*8*MAXPACK,3

.macro GETK out, from, key          ; NVs on the frame -> w0 type or 0
    add x0, sp, #\out
    add x1, sp, #\from
    CSTR x2, "\key"
    bl _nbtr_get
.endm

.text
.p2align 2
; load(cstr folder, cstr file, cstr key, NV *out) -> x0 bytes for _free, or 0. out is that compound of the file
.set L_PATH, 16
.set L_ST, L_PATH+PATHS
.set L_NV, L_ST+ST_SIZE
load:
    ENTER L_NV+NV_SIZE
    mov x19, x2
    mov x20, x3
    stp x0, x1, [sp]
    add x0, sp, #L_PATH
    mov x1, #PATHS
    CSTR x2, "%s/%s"
    bl _snprintf
    cmp w0, #PATHS
    b.hs 8f
    add x0, sp, #L_PATH
    add x1, sp, #L_ST
    bl _stat
    cbnz w0, 8f
    ldrh w9, [sp, #L_ST+ST_MODE]    ; nothing that open could wait for
    and w9, w9, #0xf000
    cmp w9, #S_REG
    b.ne 8f
    ldr x9, [sp, #L_ST+ST_LEN]
    lsr x9, x9, #26                 ; MAX_NBT
    cbnz x9, 8f
    add x0, sp, #L_PATH
    mov x1, sp
    bl _rt_read_file
    cbz x0, 9f
    mov x21, x0
    ldr x1, [sp]
    mov x2, sp
    mov x3, #MAX_NBT
    bl _nbt_inflate
    mov x22, x0
    mov x0, x21
    bl _free
    cbz x22, 8f
    add x0, sp, #L_NV
    mov x1, x22
    ldr x2, [sp]
    bl _nbtr_root
    cbz w0, 7f
    mov x0, x20
    add x1, sp, #L_NV
    mov x2, x19
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    mov x0, x22
    b.eq 9f
7:  mov x0, x22
    bl _free
8:  mov x0, #0
9:  LEAVE

; number(const NV *compound, cstr key, x2 default) -> x0, w1 1 when it is there. save.rs number: any number tag
number:
    ENTER NV_SIZE
    mov x20, x2
    mov x2, x1
    mov x1, x0
    mov x0, sp
    bl _nbtr_get
    cbz w0, 8f
    cmp w0, #TAG_DOUBLE
    b.hi 8f
    cmp w0, #TAG_LONG
    mov x0, sp
    b.hi 1f
    bl _nbtr_int
    b 2f
1:  bl _nbtr_num
    fcvtzs x0, d0
2:  mov w1, #1
    b 9f
8:  mov x0, x20
    mov w1, #0
9:  LEAVE

; dims(const NV *settings) -> w0 1: valid_world_gen_settings: a seed, and dimensions with an overworld, each with a type and a
; generator that has one
.set D_ALL, 0
.set D_ONE, D_ALL+NV_SIZE
.set D_GEN, D_ONE+NV_SIZE
.set D_V, D_GEN+NV_SIZE
.set D_IT, D_V+NV_SIZE
dims:
    ENTER D_IT+NI_SIZE
    mov x19, x0
    CSTR x1, "seed"
    mov x2, #0
    bl number
    cbz w1, 8f
    add x0, sp, #D_ALL
    mov x1, x19
    CSTR x2, "dimensions"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    GETK D_ONE, D_ALL, "minecraft:overworld"
    cbz w0, 8f
    add x0, sp, #D_IT
    add x1, sp, #D_ALL
    bl _nbtr_iter
1:  add x0, sp, #D_IT
    add x1, sp, #D_ONE
    bl _nbtr_next
    cbz w0, 7f
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    GETK D_V, D_ONE, "type"
    cmp w0, #TAG_COMPOUND
    b.eq 2f
    cmp w0, #TAG_STRING
    b.ne 8f
    ldr w9, [sp, #D_V+NV_COUNT]
    cbz w9, 8f
2:  GETK D_GEN, D_ONE, "generator"
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    GETK D_V, D_GEN, "type"
    cmp w0, #TAG_STRING
    b.ne 8f
    ldr w9, [sp, #D_V+NV_COUNT]
    cbz w9, 8f
    add x0, sp, #D_V
    CSTR x1, "minecraft:flat"
    bl _nbtr_is
    cbz w0, 1b
    GETK D_V, D_GEN, "settings"
    cmp w0, #TAG_COMPOUND
    b.eq 1b
8:  mov w0, #0
    b 9f
7:  mov w0, #1
9:  LEAVE

; which(const NV *string, cstr table[], w2 count) -> w0 its number, or -1
which:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    mov w22, #0
1:  mov x0, x19
    ldr x1, [x20, w22, uxtw #3]
    bl _nbtr_is
    cbnz w0, 2f
    add w22, w22, #1
    cmp w22, w21
    b.lo 1b
    mov w22, #-1
2:  mov w0, w22
    LEAVE
.macro NAMES name, texts:vararg
.section __DATA,__const
.p2align 3
\name:
.irp t, \texts
.section __TEXT,__cstring,cstring_literals
9:  .asciz "\t"
.section __DATA,__const
    .quad 9b
.endr
.text
.endm
NAMES presets, "minecraft:normal", "minecraft:flat", "minecraft:large_biomes", "minecraft:amplified", "minecraft:single_biome_surface"
NAMES levels, "peaceful", "easy", "normal", "hard"

; preset(const NV *settings) -> w0 CW_TYPE: the name it was saved with, else what the overworld's generator is
.set P_A, 0
.set P_GEN, NV_SIZE
.set P_V, 2*NV_SIZE
preset:
    ENTER 3*NV_SIZE
    mov x19, x0
    add x0, sp, #P_V
    mov x1, x19
    CSTR x2, "horizon:world_preset"
    bl _nbtr_get
    cmp w0, #TAG_STRING
    b.ne 1f
    add x0, sp, #P_V
    ADR x1, presets
    mov w2, #5
    bl which
    tbz w0, #31, 9f
1:  add x0, sp, #P_A
    mov x1, x19
    CSTR x2, "dimensions"
    bl _nbtr_get
    GETK P_A, P_A, "minecraft:overworld"
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    GETK P_GEN, P_A, "generator"
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    GETK P_V, P_GEN, "type"
    add x0, sp, #P_V
    CSTR x1, "minecraft:flat"
    bl _nbtr_is
    cbnz w0, 9f                     ; 1 is Superflat
    GETK P_V, P_GEN, "settings"
    cmp w0, #TAG_STRING
    b.ne 8f
    add x0, sp, #P_V
    ADR x1, presets
    mov w2, #4
    bl which
    cmp w0, #2
    b.eq 9f
    cmp w0, #3
    b.eq 9f
    add x0, sp, #P_V
    CSTR x1, "minecraft:overworld"
    bl _nbtr_is
    cbz w0, 9f
    GETK P_A, P_GEN, "biome_source"
    cmp w0, #TAG_COMPOUND
    b.ne 8f
    GETK P_V, P_A, "type"
    cmp w0, #TAG_STRING
    b.ne 8f
    add x0, sp, #P_V
    CSTR x1, "minecraft:fixed"
    bl _nbtr_is
    lsl w0, w0, #2
    b 9f
8:  mov w0, #0
9:  LEAVE

; read_rules(cstr folder, i32 *vals): the saved ones over the defaults. from_nbt_with_registry: under its full name or the bare
; one, only with the tag of its type and in its range
.set R_ALL, 16
.set R_V, R_ALL+NV_SIZE
.set R_NAME, R_V+NV_SIZE
read_rules:
    ENTER R_NAME+128
    mov x19, x0
    mov x20, x1
    mov x0, x20
    bl _rules_init
    mov x0, x19
    CSTR x1, "data/minecraft/game_rules.dat"
    CSTR x2, "data"
    add x3, sp, #R_ALL
    bl load
    mov x21, x0
    cbz x0, 9f
    bl _rule_count
    mov w22, w0
    mov w23, #0
1:  cmp w23, w22
    b.hs 8f
    mov w0, w23
    bl _rule_info
    ldr x24, [x0, #RL_NAME]
    ldr w25, [x0, #RL_TYPE]
    str x24, [sp]
    add x0, sp, #R_NAME
    mov x1, #128
    CSTR x2, "minecraft:%s"
    bl _snprintf
    add x0, sp, #R_V
    add x1, sp, #R_ALL
    add x2, sp, #R_NAME
    bl _nbtr_get
    cbnz w0, 2f
    add x0, sp, #R_V
    add x1, sp, #R_ALL
    mov x2, x24
    bl _nbtr_get
2:  mov w9, #TAG_BYTE
    mov w10, #TAG_INT
    cmp w25, #0
    csel w9, w9, w10, eq
    cmp w0, w9
    b.ne 4f
    add x0, sp, #R_V
    bl _nbtr_int
    cmp x0, #0
    cset w9, ne
    cmp w25, #0
    csel x2, x9, x0, eq
    mov x0, x20
    mov w1, w23
    bl _rule_set
4:  add w23, w23, #1
    b 1b
8:  mov x0, x21
    bl _free
9:  LEAVE

.set F_DATA, 0                      ; Data of level.dat
.set F_FILE, F_DATA+NV_SIZE         ; world_gen_settings.dat
.set F_OLD, F_FILE+NV_SIZE          ; Data's own WorldGenSettings, of an older world
.set F_V, F_OLD+NV_SIZE
.set F_SIZE, F_V+NV_SIZE
FN _rc_read
    ENTER F_SIZE
    mov x19, x0
    mov x20, x1
    mov x21, x2
    CSTR x1, "level.dat"
    CSTR x2, "Data"
    add x3, sp, #F_DATA
    bl load
    cbnz x0, 1f
    mov x0, x19                     ; read_level_dat
    CSTR x1, "level.dat_old"
    CSTR x2, "Data"
    add x3, sp, #F_DATA
    bl load
    cbz x0, 9f
1:  mov x22, x0
    CSTR x1, "World"                ; the name when there is none
    add x0, x20, #RC_NAME
    mov x2, #RC_NAMES
    bl _strlcpy
    GETK F_V, F_DATA, "LevelName"
    cmp w0, #TAG_STRING
    b.ne 2f
    ldr w9, [sp, #F_V+NV_COUNT]
    add x0, x9, #1
    bl _rt_alloc
    mov x23, x0
    add x0, sp, #F_V
    mov x1, x23
    ldr w2, [sp, #F_V+NV_COUNT]
    add x2, x2, #1
    bl _nbtr_str
    cmp x0, #0
    csel x3, x0, xzr, ge
    add x0, x20, #RC_NAME
    mov x1, #RC_NAMES
    mov x2, x23
    bl _nb_utf8                     ; cut after a whole character
    mov x0, x23
    bl _free
2:  add x0, sp, #F_DATA
    CSTR x1, "GameType"
    mov x2, #0
    bl number
    cmp x0, #1
    cset w23, eq
    lsl w23, w23, #1                ; CW_MODE: 2 creative, all others are survival
    add x0, sp, #F_DATA
    CSTR x1, "hardcore"             ; before difficulty_settings
    mov x2, #0
    bl number
    mov x24, x0
    add x0, sp, #F_DATA
    CSTR x1, "Difficulty"
    mov x2, #2
    bl number
    cmp x0, #3
    mov w25, #2
    csel w25, w0, w25, ls
    GETK F_V, F_DATA, "difficulty_settings"
    cmp w0, #TAG_COMPOUND
    b.ne 3f
    add x0, sp, #F_V
    CSTR x1, "hardcore"
    mov x2, #0
    bl number
    mov x24, x0
    mov w25, #2
    GETK F_V, F_V, "difficulty"
    cmp w0, #TAG_STRING
    b.ne 3f
    add x0, sp, #F_V
    ADR x1, levels
    mov w2, #4
    bl which
    cmp w0, #0
    csel w25, w25, w0, lt
3:  cmp x24, #0
    csinc w23, w23, wzr, eq         ; 1 hardcore, whatever GameType is
    stp w23, w25, [x20, #RC_MODE]
    mov w24, #0                     ; title.rs: only a byte counts
    GETK F_V, F_DATA, "allowCommands"
    cmp w0, #TAG_BYTE
    b.ne 4f
    add x0, sp, #F_V
    bl _nbtr_int
    cmp x0, #0
    cset w24, ne
4:  str w24, [x20, #RC_CHEATS]

    mov x0, x19                     ; the seed: from the file, or from Data, or 0
    CSTR x1, "data/minecraft/world_gen_settings.dat"
    CSTR x2, "data"
    add x3, sp, #F_FILE
    bl load
    mov x23, x0
    GETK F_OLD, F_DATA, "WorldGenSettings"
    cmp w0, #TAG_COMPOUND
    cset w24, eq
    cbz x23, 5f
    add x0, sp, #F_FILE
    CSTR x1, "seed"
    mov x2, #0
    bl number
    cbnz w1, 6f
5:  mov x0, #0
    cbz w24, 6f
    add x0, sp, #F_OLD
    CSTR x1, "seed"
    mov x2, #0
    bl number
6:  mov x1, x0
    add x0, x20, #RC_SEED
    bl _rt_itoa

    mov w9, #1                      ; WorldGen::default
    stp wzr, w9, [x20, #RC_TYPE]
    str wzr, [x20, #RC_BONUS]
    cbz x23, 7f                     ; the first of the two that is whole
    add x25, sp, #F_FILE
    mov x0, x25
    bl dims
    cbnz w0, 71f
7:  cbz w24, 8f
    add x25, sp, #F_OLD
    mov x0, x25
    bl dims
    cbz w0, 8f
71: mov x0, x25
    bl preset
    str w0, [x20, #RC_TYPE]
    mov x0, x25
    CSTR x1, "generate_structures"
    mov x2, #1
    bl number
    cmp x0, #0
    cset w9, ne
    str w9, [x20, #RC_STRUCT]
    mov x0, x25
    CSTR x1, "bonus_chest"
    mov x2, #0
    bl number
    cmp x0, #0
    cset w9, ne
    str w9, [x20, #RC_BONUS]
8:  mov x0, x23
    bl _free
    mov x0, x22
    bl _free
    mov x0, x19
    mov x1, x21
    bl read_rules
    mov w0, #1
9:  LEAVE

.ifndef RC_TEST
FN _rc_load
    ENTER 16+PATHS
    ldr x19, [x0, #WE_FOLDER]
    bl _lists_saves
    stp x0, x19, [sp]
    add x0, sp, #16
    mov x1, #PATHS
    CSTR x2, "%s/%s"
    bl _snprintf
    cmp w0, #PATHS
    b.hs 8f
    add x1, sp, #16
    ADR x0, rc_at
    bl _strcpy
    ADR x20, rc
    add x0, sp, #16
    mov x1, x20
    ADR x2, rc_rules
    bl _rc_read
    cbz w0, 8f
    mov x0, x20
    b 9f
8:  CSTR x0, "selectWorld.recreate.error.title"
    bl _gui_tr
    mov x19, x0
    CSTR x0, "selectWorld.recreate.error.text"
    bl _gui_tr
    mov x1, x0
    mov x0, x19
    bl _wm_alert
    mov x0, #0
9:  LEAVE

; DataPacks of level.dat: Enabled and Disabled. save.rs data_pack_config
.set P_DATA, 0
.set P_DP, NV_SIZE
.set P_L, NV_SIZE*2
.set P_E, NV_SIZE*3
.set P_I, NV_SIZE*4
.set P_N, P_I+NI_SIZE
.set P_SIZE, P_N+16
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0                         ; the first label of a block must not be a weak one
.globl _dps_recreate
.weak_definition _dps_recreate
_dps_recreate:                      ; without dpsel.s
    ret
.text
FN _rc_packs
    ENTER P_SIZE
    stp xzr, xzr, [sp, #P_N]
    ADR x19, rc_at
.irp f, "level.dat", "level.dat_old"
    mov x0, x19
    CSTR x1, "\f"
    CSTR x2, "Data"
    add x3, sp, #P_DATA
    bl load
    cbnz x0, 1f
.endr
    b 9f
1:  mov x20, x0
    add x0, sp, #P_DP
    add x1, sp, #P_DATA
    CSTR x2, "DataPacks"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    b.ne 5f
    mov w21, #0                     ; 0 Enabled, 1 Disabled
2:  CSTR x2, "Enabled"
    CSTR x9, "Disabled"
    cmp w21, #0
    csel x2, x2, x9, eq
    add x0, sp, #P_L
    add x1, sp, #P_DP
    bl _nbtr_get
    cmp w0, #TAG_LIST
    b.ne 4f
    add x0, sp, #P_I
    add x1, sp, #P_L
    bl _nbtr_iter
3:  add x0, sp, #P_I
    add x1, sp, #P_E
    bl _nbtr_next
    cbz w0, 4f
    cmp w0, #TAG_STRING
    b.ne 3b
    add x22, sp, #P_N
    ldr w23, [x22, w21, uxtw #2]
    cmp w23, #MAXPACK
    b.hs 4f
    add x0, sp, #P_E
    ADR x1, rc_id
    mov x2, #PATHS
    bl _nbtr_str
    tbnz x0, #63, 3b
    ADR x0, rc_id
    bl _strdup
    ADR x9, rc_ids
    ubfiz x10, x21, #12, #1
    add x9, x9, x10
    str x0, [x9, w23, uxtw #3]
    add w23, w23, #1
    str w23, [x22, w21, uxtw #2]
    b 3b
4:  add w21, w21, #1
    cmp w21, #2
    b.lo 2b
5:  mov x0, x20
    bl _free
9:  mov x0, x19
    ADR x1, rc_ids
    add x3, x1, #8*MAXPACK
    ldp w2, w4, [sp, #P_N]
    GOT x16, _dps_recreate
    blr x16
    ADR x21, rc_ids
    mov w22, #0
6:  add x9, sp, #P_N
    ldr w20, [x9, w22, uxtw #2]
    ubfiz x9, x22, #12, #1
    add x19, x21, x9
7:  cbz w20, 8f
    sub w20, w20, #1
    ldr x0, [x19], #8
    bl _free
    b 7b
8:  add w22, w22, #1
    cmp w22, #2
    b.lo 6b
    LEAVE

FN _rc_rules
    ENTER
    bl _rui_given
    mov x19, x0
    bl _rule_count
    lsl x2, x0, #2
    mov x0, x19
    ADR x1, rc_rules
    bl _memcpy
    LEAVE
.endif
