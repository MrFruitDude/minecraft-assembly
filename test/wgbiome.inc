; Shared by the worldgen tests that need biomes. x0 = WG*: _cm_init from the pack's report or the loose file.
.section __TEXT,__cstring,cstring_literals
Lcf0: .asciz "build/bench/horizon/horizon-macos-arm64/.local/datagen/out/reports/biome_parameters/minecraft/overworld.json"
Lcf1: .asciz "build/bench/horizon/horizon-macos-arm64/.local/datagen/out/reports/biome_parameters/minecraft/nether.json"
.text
Lclimate:
    ENTER 32
    mov x19, x0
    ldr w20, [x0, #WG_DIM]
    mov x1, #0
    cmp w20, #2
    b.eq 1f
    ADR x0, Lcf0
    ADR x9, Lcf1
    cmp w20, #1
    csel x0, x9, x0, eq
    mov x1, sp
    bl _rt_read_file
    mov x1, x0
    ldr x2, [sp]
1:  mov x0, x19
    CKCALL _cm_init
    LEAVE
