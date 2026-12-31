; Reading the player's own Minecraft install, and the zip and PNG readers on hostile input:
;   tools/t.sh assets textures font gfx hud blocks jmath mesher light world pack
; Starts itself again with MallocGuardEdges. Hostile files also end right at an unreadable page, so
; one byte too many is a crash. Parts that need the install print SKIP without it.
; Pictures to look at (never in the repo, they show the game's art): build/t_assets/
;   sheet.bmp, day.bmp, night.bmp, hud.bmp, picker.bmp
; build/t_assets/run sweep FILE prints size and hash of each picture named in FILE, one per line.
.include "test.inc"
.include "testold.inc"

.set PAGE, 16384
.set ROOM, 64*PAGE                  ; largest input Lguard takes
.set SHEET_W, 680
.set SHEET_H, 820
.set SIDE, 5                        ; the scene is SIDE*SIDE chunks, the inner ones are drawn
.set SHOT_W, 1280
.set SHOT_H, 720

.zerofill __DATA,__bss,guard,8,3
.zerofill __DATA,__bss,work,ROOM,4
.zerofill __DATA,__bss,pngbuf,65536,4
.zerofill __DATA,__bss,packed,65536,4
.zerofill __DATA,__bss,tiles,NUM_TILES*1024,4
.zerofill __DATA,__bss,drawn,NUM_TILES*1024,4
.zerofill __DATA,__bss,font,128*48,4
.zerofill __DATA,__bss,font0,128*48,4
.zerofill __DATA,__bss,pixels,54+SHEET_W*SHEET_H*4,4
.zerofill __DATA,__bss,jarpath,1024,3
.zerofill __DATA,__bss,chunks,SIDE*SIDE*8,3
.zerofill __DATA,__bss,params,FP_SIZE,4
.zerofill __DATA,__bss,mats,128,4
.zerofill __DATA,__bss,draws,64*DR_SIZE,4
.zerofill __DATA,__bss,tdraws,64*DR_SIZE,4
.zerofill __DATA,__bss,ents,64*EV_SIZE,4
.zerofill __DATA,__bss,player,PL_SIZE,4
.zerofill __DATA,__bss,hudstate,HS_SIZE,4

; ---------------------------------------------------------------- a small zip, written by hand
; a.txt is stored, dir/b.txt deflated with its sizes only in the directory, as in the real jar
.section __TEXT,__const
.p2align 3
zip:
z_a:.long 0x04034b50
    .short 20, 0, 0, 0, 0
    .long 0x0d4a1185, 11, 11
    .short 5, 0
    .ascii "a.txt"
    .ascii "hello world"
.set A, 0
z_b:.long 0x04034b50
    .short 20, 8, 8, 0, 0
    .long 0, 0, 0
    .short 9, 2
    .ascii "dir/b.txt"
    .byte 0xee, 0xee
z_bd:
    .byte 0x2b,0x2e,0xc9,0xcf,0x4b,0x55,0x48,0xcc,0x4b,0x51,0x48,0xc9,0x2c,0x2a,0xd1,0x51
    .byte 0x28,0x86,0xf3,0x8b,0x81,0x04,0x32,0x1f,0x24,0xaf,0x90,0x98,0x9e,0x98,0x99,0x07,0x00
    .long 0x08074b50, 0x43283407, 33, 52
z_c1:
    .long 0x02014b50
    .short 20, 20, 0, 0, 0, 0
    .long 0x0d4a1185, 11, 11
    .short 5, 0, 0, 0, 0
    .long 0, z_a - zip
    .ascii "a.txt"
z_c2:
    .long 0x02014b50
    .short 20, 20, 8, 8, 0, 0
    .long 0x43283407, 33, 52
    .short 9, 4, 3, 0, 0
    .long 0, z_b - zip
    .ascii "dir/b.txt"
    .byte 1, 2, 3, 4
    .ascii "abc"
z_e:.long 0x06054b50
    .short 0, 0, 2, 2
    .long z_e - z_c1, z_c1 - zip
    .short 0
z_end:
    .ascii "a note"                 ; becomes the comment in one test
; Where the parts start. Plain numbers, because cmp takes no label differences.
.set B, 46
.set BD, 87
.set C1, 136
.set C2, 187
.set E, 249
.set ZLEN, 271
.if (z_b - zip != B) || (z_bd - zip != BD) || (z_c1 - zip != C1) || (z_c2 - zip != C2) || (z_e - zip != E) || (z_end - zip != ZLEN)
.error "zip offsets are wrong"
.endif
text_b: .asciz "stone and dirt, stone and sand, stone and dirt again"

; Single changes that must make an entry unreadable: offset, bytes, entry (0 a.txt, 1 dir/b.txt), value
.p2align 2
zip_cases:
.macro BAD off, bytes, entry, value
    .long \off, \bytes, \entry, \value
.endm
    BAD C1+16, 4, 0, 0x0d4a1184     ; checksum
    BAD C1+20, 4, 0, 12             ; packed and real size differ
    BAD C1+20, 4, 0, 0xffffffff
    BAD C1+24, 4, 0, 10
    BAD C1+24, 4, 0, 0xffffffff
    BAD C1+42, 4, 0, B              ; someone else's data
    BAD C1+42, 4, 0, C1-29          ; header sticks out of the file data
    BAD C1+42, 4, 0, E
    BAD C1+42, 4, 0, 0xffffffff
    BAD C1+8, 2, 0, 1               ; encrypted
    BAD C1+10, 2, 0, 8              ; not deflated
    BAD C1+10, 2, 0, 12             ; bzip2
    BAD C1+28, 2, 0, 0xffff
    BAD C1+28, 2, 0, 4
    BAD C1+30, 2, 0, 0xffff
    BAD C1+32, 2, 1, 0xffff
    BAD C1, 4, 0, 0
    BAD C1, 4, 1, 0                 ; stops at the damaged record before it
    BAD A, 4, 0, 0
    BAD A+26, 2, 0, 0xffff
    BAD A+26, 2, 0, 4
    BAD A+28, 2, 0, 0xffff
    BAD A+30+5, 1, 0, 'H'
    BAD C2+16, 4, 1, 0
    BAD C2+20, 4, 1, 32             ; stream cut off
    BAD C2+20, 4, 1, 1
    BAD C2+20, 4, 1, 0
    BAD C2+20, 4, 1, C1-BD+1        ; one byte into the directory
    BAD C2+20, 4, 1, 0xffffffff
    BAD C2+42, 4, 1, 0xffffffff
    BAD C2+24, 4, 1, 51             ; more or less comes out than announced
    BAD C2+24, 4, 1, 53
    BAD C2+24, 4, 1, 34000
    BAD C2+24, 4, 1, 0x3ffffff      ; far more than 33 bytes can hold
    BAD C2+10, 2, 1, 0
    BAD BD+5, 1, 1, 0xff
    BAD E+16, 4, 0, 0xffffffff
    BAD E+16, 4, 0, 0
    BAD E+16, 4, 0, E
    BAD E+12, 4, 0, 0xffffffff
    BAD E+12, 4, 0, 0
    BAD E+12, 4, 1, C2-C1+46        ; the second name reaches over the end
    BAD E+8, 4, 0, 0
    BAD E+8, 4, 1, 0x00010001
    BAD E+10, 2, 0, 3
    BAD E+4, 2, 0, 1                ; more disks
    BAD E+20, 2, 0, 1               ; comment that is not there
    BAD E, 4, 0, 0
zip_cases_end:

; ---------------------------------------------------------------- small PNGs, written by hand
.macro HEAD w, h, depth, type, comp=0, filt=0, lace=0
    .ascii "IHDR"
    .byte (\w)>>24&255, (\w)>>16&255, (\w)>>8&255, (\w)&255
    .byte (\h)>>24&255, (\h)>>16&255, (\h)>>8&255, (\h)&255
    .byte \depth, \type, \comp, \filt, \lace
.endm
; Case n: header at pN_h, rows with filter bytes pN_r, chunks before IDAT pN_x (each a .long length,
; type, data), pixels expected pN_p (none = must be refused)
.macro ROWS n
p\n\()_r:
.endm
.macro CHUNKS n
p\n\()_x:
.endm
.macro WANT n
p\n\()_p:
.endm
.macro CEND n
p\n\()_e:
.endm
.macro GRAY v:vararg
.irp g, \v
    .byte \g, \g, \g, 255
.endr
.endm
.set NPNG, 0
.macro PNG n, w, h, depth, type, comp=0, filt=0, lace=0
.set NPNG, NPNG+1
p\n\()_h: HEAD \w, \h, \depth, \type, \comp, \filt, \lace
.endm

    PNG 0, 10, 1, 1, 0              ; 1-bit gray, clear black
    ROWS 0
    .byte 0, 0b10110011, 0b01000000
    CHUNKS 0
    .long 2
    .ascii "tRNS"
    .byte 0, 0
    WANT 0
    .byte 255,255,255,255, 0,0,0,0, 255,255,255,255, 255,255,255,255, 0,0,0,0
    .byte 0,0,0,0, 255,255,255,255, 255,255,255,255, 0,0,0,0, 255,255,255,255
    CEND 0
    PNG 1, 5, 1, 2, 0               ; 2-bit gray, level 1 clear
    ROWS 1
    .byte 0, 0b00011011, 0b01000000
    CHUNKS 1
    .long 2
    .ascii "tRNS"
    .byte 0, 1
    WANT 1
    .byte 0,0,0,255, 85,85,85,0, 170,170,170,255, 255,255,255,255, 85,85,85,0
    CEND 1
    PNG 2, 3, 1, 4, 0
    ROWS 2
    .byte 0, 0x07, 0xf0
    CHUNKS 2
    WANT 2
    GRAY 0, 119, 255
    CEND 2
    PNG 3, 2, 1, 16, 0              ; 16-bit gray: the key compares both bytes
    ROWS 3
    .byte 0, 0x12, 0x34, 0x12, 0x35
    CHUNKS 3
    .long 2
    .ascii "tRNS"
    .byte 0x12, 0x34
    WANT 3
    .byte 0x12,0x12,0x12,0, 0x12,0x12,0x12,255
    CEND 3
    PNG 4, 2, 1, 8, 4               ; gray and alpha
    ROWS 4
    .byte 0, 9, 8, 7, 0
    CHUNKS 4
    WANT 4
    .byte 9,9,9,8, 7,7,7,0
    CEND 4
    PNG 5, 1, 1, 16, 4
    ROWS 5
    .byte 0, 9, 1, 8, 2
    CHUNKS 5
    WANT 5
    .byte 9,9,9,8
    CEND 5
    PNG 6, 3, 1, 8, 2               ; RGB, one color clear
    ROWS 6
    .byte 0, 1,2,3, 1,2,4, 3,2,1
    CHUNKS 6
    .long 6
    .ascii "tRNS"
    .byte 0,1, 0,2, 0,3
    WANT 6
    .byte 1,2,3,0, 1,2,4,255, 3,2,1,255
    CEND 6
    PNG 7, 1, 1, 16, 2
    ROWS 7
    .byte 0, 1,9, 2,9, 3,9
    CHUNKS 7
    WANT 7
    .byte 1,2,3,255
    CEND 7
    PNG 8, 1, 1, 16, 6
    ROWS 8
    .byte 0, 1,9, 2,9, 3,9, 4,9
    CHUNKS 8
    WANT 8
    .byte 1,2,3,4
    CEND 8
    PNG 9, 2, 2, 8, 6               ; filters over whole pixels: Sub, then Paeth
    ROWS 9
    .byte 1, 1,2,3,4, 1,1,1,251
    .byte 4, 1,0,0,0, 0,0,0,0
    CHUNKS 9
    WANT 9
    .byte 1,2,3,4, 2,3,4,255
    .byte 2,2,3,4, 2,3,4,255
    CEND 9
    PNG 10, 3, 7, 8, 0              ; every filter, worked out on paper
    ROWS 10
    .byte 1, 10, 5, 250
    .byte 2, 1, 2, 3
    .byte 3, 4, 4, 4
    .byte 4, 1, 1, 1
    .byte 4, 0, 200, 0
    .byte 0, 50, 100, 0
    .byte 4, 226, 5, 7
    CHUNKS 10
    WANT 10
    GRAY 10, 15, 9
    GRAY 11, 17, 12
    GRAY 9, 17, 18
    GRAY 10, 18, 19
    GRAY 10, 218, 218
    GRAY 50, 100, 0
    GRAY 20, 55, 7
    CEND 10
    PNG 11, 3, 2, 1, 3              ; palettes, some with alpha, some too short for their pixels
    ROWS 11
    .byte 0, 0b01000000
    .byte 0, 0b10100000
    CHUNKS 11
    .long 6
    .ascii "PLTE"
    .byte 1,2,3, 4,5,6
    .long 1
    .ascii "tRNS"
    .byte 7
    WANT 11
    .byte 1,2,3,7, 4,5,6,255, 1,2,3,7
    .byte 4,5,6,255, 1,2,3,7, 4,5,6,255
    CEND 11
    PNG 12, 4, 1, 2, 3
    ROWS 12
    .byte 0, 0b00011011
    CHUNKS 12
    .long 9
    .ascii "PLTE"
    .byte 1,2,3, 4,5,6, 7,8,9
    WANT 12
    .byte 1,2,3,255, 4,5,6,255, 7,8,9,255, 0,0,0,255
    CEND 12
    PNG 13, 3, 1, 4, 3
    ROWS 13
    .byte 0, 0x01, 0xf0
    CHUNKS 13
    .long 4
    .ascii "teXt"                   ; unknown, may be skipped
    .byte 1,2,3,4
    .long 6
    .ascii "PLTE"
    .byte 1,2,3, 4,5,6
    .long 2
    .ascii "tRNS"
    .byte 0, 128
    WANT 13
    .byte 1,2,3,0, 4,5,6,128, 0,0,0,255
    CEND 13
    PNG 14, 2, 1, 8, 3
    ROWS 14
    .byte 0, 1, 255
    CHUNKS 14
    .long 6
    .ascii "PLTE"
    .byte 1,2,3, 4,5,6
    WANT 14
    .byte 4,5,6,255, 0,0,0,255
    CEND 14

; Refused
.macro NOPNG n, w, h, depth, type, comp=0, filt=0, lace=0
    PNG \n, \w, \h, \depth, \type, \comp, \filt, \lace
    ROWS \n
    .byte 0, 1, 2, 3, 4
    CHUNKS \n
    WANT \n
    CEND \n
.endm
    NOPNG 15, 0, 1, 8, 6
    NOPNG 16, 1, 0, 8, 6
    NOPNG 17, 0x7fffffff, 1, 8, 6
    NOPNG 18, 0xffffffff, 0xffffffff, 8, 6
    NOPNG 19, 65535, 65535, 1, 0
    NOPNG 20, 4096, 4096, 16, 6     ; within the limits, but the file is far too small
    NOPNG 21, 4097, 1, 1, 0
    NOPNG 22, 1, 1, 3, 6
    NOPNG 23, 1, 1, 16, 3
    NOPNG 24, 1, 1, 4, 6
    NOPNG 25, 1, 1, 0, 0
    NOPNG 26, 1, 1, 40, 6
    NOPNG 27, 1, 1, 8, 1
    NOPNG 28, 1, 1, 8, 5
    NOPNG 29, 1, 1, 8, 7
    NOPNG 30, 1, 1, 8, 255
    NOPNG 31, 1, 1, 8, 6, 1         ; compression method
    NOPNG 32, 1, 1, 8, 6, 0, 1      ; filter method
    NOPNG 33, 1, 1, 8, 6, 0, 0, 2   ; an unknown way of interlacing
    NOPNG 34, 1, 2, 8, 6            ; a row missing
    NOPNG 35, 1, 1, 8, 2            ; a byte too many
    NOPNG 36, 4, 1, 8, 3            ; palette missing
.macro NOPNG2 n, type, filter
    PNG \n, 4, 1, 8, \type
    ROWS \n
    .byte \filter, 0, 0, 0, 0
    CHUNKS \n
.endm
    NOPNG2 37, 0, 5                 ; no such filter
    WANT 37
    CEND 37
    NOPNG2 38, 0, 255
    WANT 38
    CEND 38
    NOPNG2 39, 3, 0
    .long 4                         ; 4/3 colors
    .ascii "PLTE"
    .byte 1,2,3,4
    WANT 39
    CEND 39
    NOPNG2 40, 3, 0
    .long 771                       ; 257 colors
    .ascii "PLTE"
    .space 771
    WANT 40
    CEND 40
    NOPNG2 41, 3, 0
    .long 0
    .ascii "PLTE"
    WANT 41
    CEND 41
    NOPNG2 42, 3, 0
    .long 3
    .ascii "PLTE"
    .byte 1,2,3
    .long 257
    .ascii "tRNS"
    .space 257
    WANT 42
    CEND 42
    NOPNG2 43, 3, 0
    .long 1                         ; before the palette
    .ascii "tRNS"
    .byte 1
    .long 3
    .ascii "PLTE"
    .byte 1,2,3
    WANT 43
    CEND 43
    NOPNG2 44, 0, 0
    .long 3
    .ascii "tRNS"
    .byte 1,2,3
    WANT 44
    CEND 44
    NOPNG2 45, 0, 0
    .long 2
    .ascii "ABCD"                   ; unknown and needed
    .byte 1,2
    WANT 45
    CEND 45
    NOPNG2 46, 0, 0
    .long 13                        ; a second, larger header
    HEAD 2000, 2000, 8, 6
    WANT 46
    CEND 46
    NOPNG2 47, 3, 0
    .long 3
    .ascii "PLTE"
    .byte 1,2,3
    .long 3
    .ascii "PLTE"
    .byte 1,2,3
    WANT 47
    CEND 47

.section __DATA,__const
.p2align 3
.altmacro
.macro PREC n
    .quad p\n\()_h, p\n\()_r, p\n\()_x, p\n\()_p, p\n\()_e
.endm
.set i, 0
pngs:
.rept NPNG
    PREC %i
    .set i, i+1
.endr
.noaltmacro

; ---------------------------------------------------------------- real pictures
; Width, height and FNV-1a of the RGBA bytes Pillow decodes, covering every kind of PNG in the jar
.macro PIC path, w, h, hash
    .section __TEXT,__cstring,cstring_literals
Lpic\@: .asciz "assets/minecraft/textures/\path\().png"
    .section __DATA,__const
    .quad Lpic\@, \hash
    .long \w, \h
.endm
pics:
    PIC "block/stone", 16, 16, 0x8750afc995d54e21                       ; gray 8
    PIC "block/grass_block_side_overlay", 16, 16, 0x2607b7abd0a37136    ; gray 8, key
    PIC "block/water_still", 16, 512, 0x8ccef28e44508d9f                ; palette 4, alpha
    PIC "block/lava_still", 16, 320, 0xc2d739c503a6573b                 ; palette 8
    PIC "block/torch", 16, 16, 0xa5ae8edf52b26de9                       ; RGBA
    PIC "block/spruce_leaves", 16, 16, 0x1530499711e1d7bd               ; gray 8, key
    PIC "block/destroy_oit_stage_9", 16, 16, 0xa260ddca7aaf183e         ; palette 2, alpha
    PIC "font/ascii", 128, 128, 0x0a27f42ef8563a45                      ; palette 1, alpha
    PIC "entity/pig/pig_temperate", 64, 64, 0x26ad0e81e4aa87e1
    PIC "entity/sheep/sheep", 64, 32, 0x6f12f829c746a77e
    PIC "environment/clouds", 256, 256, 0x104688c3858a0de9              ; gray 1, key
    PIC "environment/celestial/sun", 32, 32, 0xf87b17ba6433db0d
    PIC "gui/sprites/hud/heart/full", 9, 9, 0xcb0e6b200a31826b
    PIC "block/oak_leaves", 16, 16, 0x6c87c68ac902f596
    PIC "block/acacia_door_bottom", 16, 16, 0x6211f9fe6bd4b7de          ; palette 8, alpha
    PIC "block/acacia_log", 16, 16, 0xca333d12ac661858                  ; palette 4
    PIC "block/black_bed_foot_up", 16, 16, 0xc9dad2b2351846fc           ; palette 2
    PIC "block/black_concrete_powder", 16, 16, 0x98a783e5b02057b3       ; RGB
    PIC "block/black_stained_glass", 16, 16, 0x26e2ad586103bfbe         ; gray and alpha
    PIC "block/fire_0", 16, 512, 0x73ef6cd59ccef63a                     ; RGB, key
    PIC "block/lightning_rod_on", 16, 16, 0x89bfa3a928539725            ; gray 1
    PIC "gui/sprites/container/slot/emerald", 16, 16, 0x9f0c7414831557a5 ; gray 2, key
    PIC "gui/sprites/friends/tab_focused", 200, 20, 0x4a93a912d5cbd35d  ; palette 1
    .quad 0

.section __TEXT,__const
; What each tile must look like, as in t_textures: o opaque, c cutout (alpha 0 and 255), t the same
; alpha everywhere, x partly clear
kinds:
    .ascii "oooooootoo", "oocc", "oooooo", "ooootooooo", "o", "ccccccc", "oo"
    .ascii "oooooooooo", "coocooooooo", "xxxxxxxxxx", "ooooo", "xxccc"
kinds_end:
; Widths of the game's font: character, advance
widths: .byte ' ',4, '!',2, '"',4, 39,2, '(',4, '*',4, ',',2, '.',2, '0',6, 'A',6, 'I',4, '@',7, 'f',5, 'i',2, 'k',5, 'l',3, 't',4, 'z',6, '{',4, '|',2, '~',7, 0
.text

; ---------------------------------------------------------------- helpers

; Lguard(x0 data, x1 len) -> a copy whose last byte is the last one before an unreadable page
Lguard:
    ENTER
    mov x19, x0
    mov x20, x1
    ADR x21, guard
    ldr x0, [x21]
    cbnz x0, 1f
    MOV32 x1, ROOM+PAGE
    mov w2, #3
    mov w3, #0x1002                 ; MAP_ANON|MAP_PRIVATE
    mov w4, #-1
    mov x5, #0
    bl _mmap
    str x0, [x21]
    MOV32 x9, ROOM
    add x0, x0, x9
    mov x1, #PAGE
    mov w2, #0
    bl _mprotect
1:  ldr x0, [x21]
    MOV32 x9, ROOM
    add x0, x0, x9
    sub x0, x0, x20
    mov x21, x0
    mov x1, x19
    mov x2, x20
    bl _memcpy
    mov x0, x21
    LEAVE

; Lentry(w0 number) -> x0 name, x1 text, x2 its length
Lentry:
    cbnz w0, 1f
    CSTR x0, "a.txt"
    CSTR x1, "hello world"
    mov x2, #11
    ret
1:  CSTR x0, "dir/b.txt"
    ADR x1, text_b
    mov x2, #52
    ret

; Lread(x0 zip, x1 len, w2 entry) -> 0 when refused, 1 when right, -1 when wrong
Lread:
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov w0, w2
    bl Lentry
    mov x21, x1
    mov x22, x2
    mov x2, x0
    mov x0, x19
    mov x1, x20
    mov x3, sp
    mov x9, #77
    str x9, [sp]
    CKCALL _zip_read
    ldr x24, [sp]
    mov x23, x0
    cbnz x0, 1f
    cmp x24, #0                     ; no bytes, no size
    csetm w19, ne
    b 2f
1:  mov w19, #-1
    cmp x24, x22
    b.ne 2f
    ldrb w9, [x23, x22]
    cbnz w9, 2f
    mov x1, x21
    mov x2, x22
    bl _memcmp
    cbnz w0, 2f
    mov w19, #1
2:  mov x0, x23
    bl _free
    mov w0, w19
    LEAVE

Ltest_zip:
    ENTER 16
    ; As it is
    mov w22, #0
1:  ADR x0, zip
    mov x1, #ZLEN
    bl Lguard
    mov x1, #ZLEN
    mov w2, w22
    bl Lread
    cmp w0, #1
    cset x0, eq
    CHECK "zip entry", x22
    add w22, w22, #1
    cmp w22, #2
    b.ne 1b
    ; With a comment after the end record
    ADR x0, zip
    mov x1, #ZLEN+6
    bl Lguard
    mov w9, #6
    mov x10, #E+20
    strh w9, [x0, x10]
    mov x1, #ZLEN+6
    mov w2, #1
    bl Lread
    cmp w0, #1
    cset x0, eq
    CHECK "zip with a comment", #0
    ; Names that are not there
.macro ABSENT name
    ADR x0, zip
    mov x1, #ZLEN
    CSTR x2, "\name"
    mov x3, sp
    CKCALL _zip_read
    cmp x0, #0
    cset x0, eq
    CHECK "absent: \name", #0
.endm
    ABSENT ""
    ABSENT "b.txt"
    ABSENT "A.txt"
    ABSENT "a.txt "
    mov x0, #0
    mov x1, #100
    CSTR x2, "a.txt"
    mov x3, #0
    CKCALL _zip_read
    cmp x0, #0
    cset x0, eq
    CHECK "no zip at all", #0
    ; Size pointer left out
    ADR x0, zip
    mov x1, #ZLEN
    CSTR x2, "a.txt"
    mov x3, #0
    CKCALL _zip_read
    mov x19, x0
    cmp x0, #0
    cset x0, ne
    CHECK "no size wanted", #0
    mov x0, x19
    bl _free

    ; One wrong field each
    ADR x19, zip_cases
    mov x20, #0
2:  ADR x0, zip
    mov x1, #ZLEN
    bl Lguard
    ldp w9, w10, [x19]
    ldp w2, w11, [x19, #8]
    cmp w10, #2
    b.hi 4f
    b.eq 3f
    strb w11, [x0, x9]
    b 5f
3:  strh w11, [x0, x9]
    b 5f
4:  str w11, [x0, x9]
5:  mov x1, #ZLEN
    bl Lread
    cmp w0, #0
    cset x0, eq
    CHECK "damaged zip refused, case", x20
    add x20, x20, #1
    add x19, x19, #16
    ADR x9, zip_cases_end
    cmp x19, x9
    b.lo 2b

    ; Cut off anywhere
    mov x20, #0
6:  ADR x0, zip
    mov x1, x20
    bl Lguard
    mov x19, x0
    mov x1, x20
    mov w2, #0
    bl Lread
    mov w21, w0
    mov x0, x19
    mov x1, x20
    mov w2, #1
    bl Lread
    orr w0, w0, w21
    cmp w0, #0
    cset x0, eq
    CHECK "truncated zip refused, length", x20
    add x20, x20, #1
    cmp x20, #ZLEN
    b.ne 6b

    ; Any byte changed: refused or still right, never something else
    mov x20, #0
7:  mov w21, #0
8:  ADR x0, zip
    mov x1, #ZLEN
    bl Lguard
    mov x19, x0
    MOV32 w9, 0xff800110
    lsl w10, w21, #3
    lsr w9, w9, w10
    ldrb w10, [x19, x20]
    eor w10, w10, w9
    strb w10, [x19, x20]
    mov x1, #ZLEN
    mov w2, #0
    bl Lread
    mov w22, w0
    mov x0, x19
    mov x1, #ZLEN
    mov w2, #1
    bl Lread
    orr w0, w0, w22                 ; negative if either is
    cmp w0, #0
    cset x0, ge
    CHECK "changed zip byte", x20
    add w21, w21, #1
    cmp w21, #4
    b.ne 8b
    add x20, x20, #1
    cmp x20, #ZLEN
    b.ne 7b
    LEAVE

; Lput(x0 end of the PNG, x1 type and data, w2 data length) -> x0 new end
Lput:
    ENTER
    mov x19, x0
    mov w20, w2
    rev w9, w2
    str w9, [x19], #4
    mov x0, x19
    add w2, w2, #4
    bl _memcpy
    mov x0, #0
    mov x1, x19
    add w2, w20, #4
    bl _crc32
    rev w0, w0
    add x19, x19, #4
    str w0, [x19, w20, uxtw]
    add x19, x19, #4
    add x0, x19, w20, uxtw
    LEAVE

; Lmake(x0 case record) -> x0 length of the PNG in pngbuf. The pixels go into two IDAT chunks.
Lmake:
    ENTER 16
    mov x19, x0
    ADR x20, pngbuf
    MOV64 x9, 0x0a1a0a0d474e5089
    str x9, [x20], #8
    mov x0, x20
    ldr x1, [x19]
    mov w2, #13
    bl Lput
    mov x20, x0
    ldp x21, x22, [x19, #16]
1:  cmp x21, x22
    b.hs 2f
    ldr w23, [x21], #4
    mov x0, x20
    mov x1, x21
    mov w2, w23
    bl Lput
    mov x20, x0
    add x21, x21, #4
    add x21, x21, x23
    b 1b
2:  mov x9, #60000
    str x9, [sp]
    ADR x21, packed
    add x0, x21, #4
    mov x1, sp
    ldp x2, x3, [x19, #8]
    sub x3, x3, x2
    bl _compress
    MOV32 w22, 0x54414449           ; IDAT
    str w22, [x21]
    mov x0, x20
    mov x1, x21
    mov w2, #5
    bl Lput
    str w22, [x21, #5]              ; over what was just written
    add x1, x21, #5
    ldr w2, [sp]
    sub w2, w2, #5
    bl Lput
    CSTR x1, "IEND"
    mov w2, #0
    bl Lput
    ADR x9, pngbuf
    sub x0, x0, x9
    LEAVE

; Lresum(x0 png, x1 len): makes the checksum of every chunk right again
Lresum:
    ENTER
    mov x19, x0
    add x20, x0, x1
    add x19, x19, #8
1:  sub x9, x20, x19
    cmp x9, #12
    b.lo 2f
    ldr w21, [x19], #4
    rev w21, w21
    sub x9, x20, x19
    sub x9, x9, #8
    cmp x21, x9
    b.hi 2f
    mov x0, #0
    mov x1, x19
    add w2, w21, #4
    bl _crc32
    rev w0, w0
    add x19, x19, #4
    str w0, [x19, x21]
    add x19, x19, x21
    add x19, x19, #4
    b 1b
2:  LEAVE

; Ldecode(x0 bytes, x1 len) -> x0 pixels, w1 width, w2 height, from a guarded copy
Ldecode:
    ENTER 16
    mov x19, x1
    bl Lguard
    mov w9, #-1
    stp w9, w9, [sp]
    mov x1, x19
    mov x2, sp
    add x3, sp, #4
    CKCALL _png_decode
    ldp w1, w2, [sp]
    LEAVE

Ltest_png:
    ENTER
    ADR x19, pngs
    mov x20, #0
1:  mov x0, x19
    bl Lmake
    mov x1, x0
    ADR x0, pngbuf
    bl Ldecode
    mov x21, x0
    ldp x23, x24, [x19, #24]        ; pixels expected
    sub x24, x24, x23
    cbnz x24, 2f
    cmp x0, #0
    ccmp w1, #0, #0, eq             ; and a size of 0
    ccmp w2, #0, #0, eq
    cset x0, eq
    CHECK "bad PNG refused, case", x20
    b 3f
2:  mov w22, #0
    cbz x0, 4f
    mul w9, w1, w2
    cmp x24, x9, lsl #2
    b.ne 4f
    ldr x9, [x19]
    ldr w9, [x9, #4]
    rev w9, w9
    cmp w9, w1
    b.ne 4f
    mov x1, x23
    mov x2, x24
    bl _memcmp
    cmp w0, #0
    cset w22, eq
4:  mov w0, w22
    CHECK "PNG pixels, case", x20
3:  mov x0, x21
    bl _free
    add x19, x19, #40
    add x20, x20, #1
    cmp x20, #NPNG
    b.lo 1b

    ; Cut off anywhere, or one byte changed: always refused, the checksums see to that
.irp n, 9, 13
    ADR x0, pngs+40*\n
    bl Lmake
    mov x19, x0
    mov x20, #0
5:  ADR x0, pngbuf
    mov x1, x20
    bl Ldecode
    cmp x0, #0
    cset x0, eq
    CHECK "truncated PNG refused, length", x20
    add x20, x20, #1
    cmp x20, x19
    b.ne 5b
    mov x20, #0
6:  mov w21, #1
7:  ADR x22, pngbuf
    ldrb w23, [x22, x20]
    eor w9, w23, w21
    strb w9, [x22, x20]
    mov x0, x22
    mov x1, x19
    bl Ldecode
    cmp x0, #0
    cset x0, eq
    CHECK "changed PNG byte refused", x20
    ; The same with right checksums reaches the code behind them. It may decode, it may not crash.
    ADR x0, work
    mov x1, x22
    mov x2, x19
    bl _memcpy
    ADR x0, work
    mov x1, x19
    bl Lresum
    ADR x0, work
    mov x1, x19
    bl Ldecode
    bl _free
    strb w23, [x22, x20]
    lsl w21, w21, #1
    cmp w21, #256
    b.ne 7b
    add x20, x20, #1
    cmp x20, x19
    b.ne 6b
.endr
    LEAVE

; ---------------------------------------------------------------- finding the jar

; Uses a folder below build/t_assets as the Minecraft folder and expects an error code
.macro FIND folder, code
    CSTR x0, "MCASM_MINECRAFT_DIR"
    CSTR x1, "build/t_assets/\folder"
    mov w2, #1
    bl _setenv
    CKCALL _assets_open
    cmp w0, #\code
    cset x0, eq
    CHECK "open \folder", #\code
    CKCALL _assets_error
    ldrb w9, [x0]
    cmp w9, #0
    cset w9, ne
    mov w10, #\code
    cmp w10, #0
    cset w10, ne
    cmp w9, w10
    cset x0, eq
    CHECK "text for \folder", #\code
.endm
.macro DIR path
    CSTR x0, "build/t_assets/\path"
    bl _rt_mkdirs
.endm
; A file of the jar's exact size that is all zeros and takes no room on the disk
.macro HOLLOW path, mode
    CSTR x0, "build/t_assets/\path"
    bl _unlink
    CSTR x0, "build/t_assets/\path"
    CSTR x1, "x"
    mov x2, #1
    bl _rt_write_file
    CSTR x0, "build/t_assets/\path"
    MOV32 x1, 42629497
    bl _truncate
    CSTR x0, "build/t_assets/\path"
    mov w1, #\mode
    bl _chmod
.endm
.macro SMALL path
    CSTR x0, "build/t_assets/\path"
    CSTR x1, "not a jar"
    mov x2, #9
    bl _rt_write_file
.endm

Ltest_find:
    ENTER
    FIND none, 1
    SMALL file
    FIND file, 1
    DIR empty
    FIND empty, 2
    DIR other/versions/1.21.1
    SMALL other/versions/1.21.1/1.21.1.jar
    SMALL other/versions/readme
    FIND other, 2
    DIR short/versions/26.4.1
    SMALL short/versions/26.4.1/26.4.1.jar
    FIND short, 3
    DIR hollow/versions/some-loader
    HOLLOW hollow/versions/some-loader/some-loader.jar, 0644
    FIND hollow, 3
    DIR locked/versions/26.4.1
    HOLLOW locked/versions/26.4.1/26.4.1.jar, 0
    FIND locked, 3
    ; Nothing is readable after a failure
    CSTR x0, "assets/minecraft/textures/block/stone.png"
    mov x1, #0
    CKCALL _assets_read
    cmp x0, #0
    cset x0, eq
    CHECK "closed after a failure", #0
    CKCALL _assets_jar
    ldrb w9, [x0]
    cmp w9, #0
    cset x0, eq
    CHECK "no jar path after a failure", #0
    ; Then every tile and the font are missing and nothing changes
    ADR x0, work
    mov w1, #0x5a
    MOV32 x2, NUM_TILES*1024+128*48
    bl _memset
    ADR x0, work
    CKCALL _assets_tiles
    ADR x0, work+NUM_TILES*1024
    CKCALL _assets_font
    ADR x9, _assets_missing
    ldr w9, [x9]
    cmp w9, #NUM_TILES+1
    cset x0, eq
    CHECK "all missing", x9
    ADR x9, work
    MOV32 x10, NUM_TILES*1024+128*48
    mov x0, #1
1:  subs x10, x10, #1
    ldrb w11, [x9, x10]
    cmp w11, #0x5a
    csel x0, x0, xzr, eq
    cbnz x10, 1b
    CHECK "missing pictures leave the tiles alone", #0
    CKCALL _assets_close
    CKCALL _assets_close

    ; The library folder, by a link to the real file, beside a damaged one
    ADR x19, jarpath
    ldrb w9, [x19]
    cbz w9, 9f
    DIR lib/libraries/com/mojang/minecraft/26.4.1
    DIR lib/versions/26.4.1
    SMALL lib/versions/26.4.1/26.4.1.jar
    CSTR x0, "build/t_assets/lib/libraries/com/mojang/minecraft/26.4.1/minecraft-26.4.1-client.jar"
    bl _unlink
    mov x0, x19
    CSTR x1, "build/t_assets/lib/libraries/com/mojang/minecraft/26.4.1/minecraft-26.4.1-client.jar"
    bl _symlink
    FIND lib, 0
    CKCALL _assets_close
9:  CSTR x0, "MCASM_MINECRAFT_DIR"
    bl _unsetenv
    LEAVE

; ---------------------------------------------------------------- the real thing

; Lpic(x0 name) -> x0 FNV-1a of the pixels or 0, w1 width, w2 height
Lpic:
    ENTER 32
    add x1, sp, #16
    CKCALL _assets_read
    mov x19, x0
    mov x20, #0
    str xzr, [sp]
    cbz x0, 1f
    ldr x1, [sp, #16]
    mov x2, sp
    add x3, sp, #4
    CKCALL _png_decode
    mov x21, x0
    cbz x0, 1f
    ldp w9, w10, [sp]
    umull x1, w9, w10
    lsl x1, x1, #2
    bl _rt_hash64
    mov x20, x0
    mov x0, x21
    bl _free
1:  mov x0, x19
    bl _free
    mov x0, x20
    ldp w1, w2, [sp]
    LEAVE

.macro MS from, to, slot            ; tenths of a millisecond
    sub x9, \to, \from
    MOV32 x10, 100000
    udiv x9, x9, x10
    mov x10, #10
    udiv x11, x9, x10
    msub x12, x11, x10, x9
    stp x11, x12, [sp, #\slot]
.endm

Ltest_real:
    ENTER 64
    ADR x0, drawn
    bl _tex_build
    ADR x0, tiles
    bl _tex_build
    ADR x0, font0
    bl _font_build
    ADR x0, font
    bl _font_build
    ; Everything the game does at its start, timed
    bl _rt_time_ns
    mov x19, x0
    CKCALL _assets_open
    mov w28, w0
    bl _rt_time_ns
    mov x20, x0
    cbz w28, 1f
    CKCALL _assets_error
    str x0, [sp]
    CSTR x0, "SKIP assets with the real files: %s\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  ADR x0, tiles
    CKCALL _assets_tiles
    mov w27, w0
    bl _rt_time_ns
    mov x21, x0
    ADR x0, font
    CKCALL _assets_font
    bl _rt_time_ns
    mov x22, x0
    MS x19, x20, 0
    MS x20, x21, 16
    MS x21, x22, 32
    CSTR x0, "open %ld.%ld ms, tiles %ld.%ld ms, font %ld.%ld ms\n"
    bl _printf
    sub x9, x22, x19
    MOV32 x10, 500000000
    cmp x9, x10
    cset x0, lo
    CHECK "loads in half a second", x9
    ADR x9, _assets_missing
    ldr w9, [x9]
    orr w9, w9, w27
    cmp w9, #0
    cset x0, eq
    CHECK "nothing missing", x9
    CKCALL _assets_error
    ldrb w9, [x0]
    cmp w9, #0
    cset x0, eq
    CHECK "no error text", #0
    CKCALL _assets_jar
    mov x1, x0
    ADR x0, jarpath
    mov x2, #1024
    bl _strlcpy
    CKCALL _assets_dir
    mov x19, x0
    bl _strlen
    mov x2, x0
    mov x1, x19
    ADR x0, jarpath
    bl _strncmp
    cmp w0, #0
    cset x0, eq
    CHECK "the jar is in the folder", #0

    ; Pixels against Pillow's
    ADR x19, pics
    mov x20, #0
2:  ldr x0, [x19]
    cbz x0, 3f
    bl Lpic
    ldr x9, [x19, #8]
    ldp w10, w11, [x19, #16]
    cmp x0, x9
    ccmp w1, w10, #0, eq
    ccmp w2, w11, #0, eq
    cset x0, eq
    CHECK "picture as Pillow decodes it", x20
    add x19, x19, #24
    add x20, x20, #1
    b 2b

    ; Every tile has changed and has the alpha the renderer expects
3:  ADR x9, kinds
    ADR x10, kinds_end
    sub x10, x10, x9
    cmp x10, #NUM_TILES
    cset x0, eq
    CHECK "kinds table length", x10
    mov x20, #0
4:  ADR x19, tiles
    add x19, x19, x20, lsl #10
    ADR x1, drawn
    add x1, x1, x20, lsl #10
    mov x0, x19
    mov x2, #1024
    bl _memcmp
    cmp w0, #0
    cset x0, ne
    CHECK "tile replaced", x20
    mov w22, #0                     ; alpha 0, 255, as the first pixel's
    mov w23, #0
    mov w24, #0
    ldrb w12, [x19, #3]
    mov w9, #0
5:  add x10, x19, w9, uxtw #2
    ldrb w10, [x10, #3]
    cmp w10, #0
    cinc w22, w22, eq
    cmp w10, #255
    cinc w23, w23, eq
    cmp w10, w12
    cinc w24, w24, eq
    add w9, w9, #1
    cmp w9, #256
    b.ne 5b
    ADR x9, kinds
    ldrb w9, [x9, x20]
    cmp w9, #'o'
    b.ne 6f
    cmp w23, #256
    b 8f
6:  cmp w9, #'c'
    b.ne 7f
    add w10, w22, w23
    cmp w22, #0
    ccmp w23, #0, #4, ne
    cset w11, ne
    mov w12, #256
    cmp w10, w12
    ccmp w11, #1, #0, eq
    b 8f
7:  cmp w9, #'t'
    b.ne 9f
    cmp w24, #256
    ccmp w23, #0, #0, eq
    ccmp w22, #0, #0, eq
    b 8f
9:  cmp w22, #256                   ; x: neither all clear nor all opaque
    cset w9, ne
    cmp w23, #256
    csel w9, w9, wzr, ne
    cmp w9, #1
8:  cset x0, eq
    CHECK "tile alpha", x20
    add x20, x20, #1
    cmp x20, #NUM_TILES
    b.ne 4b

    ; Torch: its texels are exactly x 7-8, y 6-15
    ADR x19, tiles+T_TORCH*1024
    mov x20, #0
1:  add x9, x19, x20, lsl #2
    ldrb w9, [x9, #3]
    ubfx w10, w20, #0, #4
    lsr w11, w20, #4
    sub w10, w10, #7
    cmp w10, #1
    ccmp w11, #6, #0, ls
    cset w10, hs
    cmp w9, #0
    cset w9, ne
    cmp w9, w10
    cset x0, eq
    CHECK "torch texel", x20
    add x20, x20, #1
    cmp x20, #256
    b.ne 1b
    ; Sun and moon: a body of 8x8 opaque texels, a fainter glow around it
    mov x20, #0
1:  ADR x19, tiles+T_SUN*1024
    add x9, x19, x20, lsl #2
    ldrb w21, [x9, #3]
    ubfx w10, w20, #0, #4
    ubfx w11, w20, #4, #4
    sub w10, w10, #4
    sub w11, w11, #4
    orr w10, w10, w11
    cmp w10, #8
    cset w10, lo
    cmp w21, #255
    cset w9, eq
    cmp w9, w10
    cset x0, eq
    CHECK "body in the sky", x20
    add x20, x20, #1
    cmp x20, #512
    b.ne 1b
    ; The grass side is dirt below and green above
    ADR x19, tiles+T_GRASS_SIDE*1024
    ldr w20, [x19]
    ubfx w9, w20, #0, #8
    ubfx w10, w20, #8, #8
    ubfx w11, w20, #16, #8
    cmp w10, w9
    ccmp w9, w11, #0, hi
    cset x0, hi
    CHECK "grass side is green at the top", x20
    ADR x20, tiles+T_DIRT*1024
    add x0, x19, #15*64
    add x1, x20, #15*64
    mov x2, #64
    bl _memcmp
    cmp w0, #0
    cset x0, eq
    CHECK "grass side is dirt at the bottom", #0

    ; Font
    ADR x19, widths
1:  ldrb w0, [x19], #1
    cbz w0, 2f
    mov w20, w0
    ldrb w21, [x19], #1
    CKCALL _font_width
    cmp w0, w21
    cset x0, eq
    CHECK "advance of character", x20
    b 1b
2:  mov w0, #127
    CKCALL _font_width
    cmp w0, #6
    cset x0, eq
    CHECK "box for missing characters", #127
    mov w0, #200
    CKCALL _font_width
    cmp w0, #4
    cset x0, eq
    CHECK "advance outside the font", #200
    ADR x19, font
    mov x9, #0                      ; only 0 and 255, and the space is empty
    mov w10, #0
    mov w12, #0
3:  ldrb w11, [x19, x9]
    add w13, w11, #1
    tst w13, #0xfe
    cinc w10, w10, ne
    and w14, w9, #0x78
    lsr w15, w9, #10
    orr w14, w14, w15
    cmp w14, #0
    csel w14, w11, wzr, eq
    orr w12, w12, w14
    add x9, x9, #1
    mov w14, #128*48
    cmp w9, w14
    b.ne 3b
    orr w0, w10, w12
    cmp w0, #0
    cset x0, eq
    CHECK "font image", #0
    mov w0, #1
    LEAVE

; Lsweep(x0 file with names)
Lsweep:
    ENTER 48
    mov x1, #0
    bl _rt_read_file
    mov x19, x0
    CKCALL _assets_open
    cbnz w0, 9f
    cbz x19, 9f
1:  mov x0, x19
    CSTR x1, "\n"
    bl Lline
    cbz x0, 9f
    mov x20, x0
    mov x19, x1
    bl Lpic
    str x20, [sp]
    mov w1, w1
    mov w2, w2
    stp x1, x2, [sp, #8]
    str x0, [sp, #24]
    CSTR x0, "%s %ld %ld %016lx\n"
    bl _printf
    cbnz x19, 1b
9:  LEAVE
; (x0 text) -> x0 first line or NULL when empty, x1 the rest or NULL
Lline:
    ldrb w9, [x0]
    cbz w9, 8f
    mov x1, x0
1:  ldrb w9, [x1], #1
    cbz w9, 2f
    cmp w9, #10
    b.ne 1b
    sturb wzr, [x1, #-1]
    ret
2:  mov x1, #0
    ret
8:  mov x0, #0
    ret

; ---------------------------------------------------------------- pictures to look at

; Contact sheet: tiles four times as large, ten per row, then the font. Clear parts show a checkerboard.
Ldraw_sheet:
    ENTER
    ADR x19, pixels+54
    mov w20, #0                     ; y
1:  mov w21, #0                     ; x
2:  eor w9, w20, w21
    tst w9, #8
    mov w9, #0x58
    mov w10, #0x70
    csel w9, w9, w10, eq            ; backdrop
    mov w0, #0
    mov w10, #612
    subs w10, w20, w10
    b.hs 3f
    mov w10, #68
    udiv w11, w20, w10
    msub w12, w11, w10, w20
    udiv w13, w21, w10
    msub w14, w13, w10, w21
    mov w10, #10
    madd w11, w11, w10, w13         ; tile
    cmp w11, #NUM_TILES
    b.hs 4f
    cmp w12, #64
    b.hs 4f
    cmp w14, #64
    b.hs 4f
    lsr w12, w12, #2
    lsr w14, w14, #2
    add w12, w14, w12, lsl #4
    add w12, w12, w11, lsl #8
    ADR x10, tiles
    ldr w0, [x10, w12, uxtw #2]
    b 4f
3:  lsr w10, w10, #2
    lsr w11, w21, #2
    cmp w10, #48
    b.hs 4f
    cmp w11, #128
    b.hs 4f
    add w10, w11, w10, lsl #7
    ADR x11, font
    ldrb w10, [x11, w10, uxtw]
    lsl w0, w10, #24
    orr w0, w0, #0xffffff
4:  lsr w10, w0, #24                ; over the backdrop, to BGRA
    mov w11, #255
    sub w12, w11, w10
    mov w13, #0xff000000
.irp ch, 0, 8, 16
    ubfx w14, w0, #\ch, #8
    mul w14, w14, w10
    madd w14, w12, w9, w14
    udiv w14, w14, w11
    orr w13, w13, w14, lsl #(16-\ch)
.endr
    str w13, [x19], #4
    add w21, w21, #1
    cmp w21, #SHEET_W
    b.ne 2b
    add w20, w20, #1
    cmp w20, #SHEET_H
    b.ne 1b
    ADR x0, pixels                  ; 32-bit BMP, top row first
    mov w9, #0x4d42
    strh w9, [x0]
    MOV32 w9, 54+SHEET_W*SHEET_H*4
    stur w9, [x0, #2]
    mov w9, #54
    stur w9, [x0, #10]
    mov w9, #40
    stur w9, [x0, #14]
    mov w9, #SHEET_W
    stur w9, [x0, #18]
    mov w9, #-SHEET_H
    stur w9, [x0, #22]
    MOV32 w9, 0x200001
    stur w9, [x0, #26]
    mov x1, x0
    CSTR x0, "build/t_assets/sheet.bmp"
    MOV32 x2, 54+SHEET_W*SHEET_H*4
    bl _rt_write_file
    LEAVE

; Lset(w0 x, w1 y, w2 z, w3 id): a block of the scene
Lset: b _o_set

; Llow(w0 x, w1 z) -> w0 height of the ground: steps rising to the north-east, with a pond
Llow:
    sub w9, w0, #2
    sub w10, w1, #14
    cmp w9, #9
    ccmp w10, #20, #2, lo
    mov w11, #64
    b.lo 1f
    add w11, w0, w1, lsl #1
    asr w11, w11, #4
    cmp w11, #0
    csel w11, w11, wzr, gt
    cmp w11, #5
    mov w12, #5
    csel w11, w11, w12, lt
    add w11, w11, #67
1:  mov w0, w11
    ret

; Ltree(w0 x, w1 z, w2 log, w3 leaves, w4 radius)
Ltree:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    bl Llow
    add w24, w0, #1
    mov w25, #0                     ; leaves: three layers, the top one small
1:  add w9, w25, #1
    lsr w9, w9, #1
    sub w26, w23, w9                ; radius of the layer
    neg w27, w26
2:  neg w28, w26
3:  add w0, w19, w27
    add w1, w24, w25
    add w1, w1, #3
    add w2, w20, w28
    mov w3, w22
    bl Lset
    add w28, w28, #1
    cmp w28, w26
    b.le 3b
    add w27, w27, #1
    cmp w27, w26
    b.le 2b
    add w25, w25, #1
    cmp w25, #3
    b.ne 1b
    mov w25, #0
4:  mov w0, w19
    add w1, w24, w25
    mov w2, w20
    mov w3, w21
    bl Lset
    add w25, w25, #1
    cmp w25, #5
    b.ne 4b
    LEAVE

.macro FLOAT r, v
    .section __TEXT,__const
    .p2align 2
Lf\@: .float \v
    .text
    adrp x9, Lf\@@PAGE
    ldr \r, [x9, Lf\@@PAGEOFF]
.endm
.macro FSET off, v
    FLOAT s16, \v
    str s16, [x19, #\off]
.endm
.macro VEC off, x, y, z
    FSET \off, \x
    FSET (\off+4), \y
    FSET (\off+8), \z
.endm
.set CAM_X, 14
.set CAM_Y, 79
.set CAM_Z, -11

; Lentity(x0 EV*, w1 x, w2 y, w3 z in quarter blocks from the camera, w4 size in quarters, w5 tile) -> x0
; A square facing the camera, fully lit
Lentity:
    fmov s7, #0.25
    fmov s6, #16.0
    fmov s5, wzr
    mov w9, #0
1:  add w10, w9, #1                 ; corners: right edge for 1 and 2, top edge for 2 and 3
    tbz w10, #1, 2f
    add w10, w1, w4
    fmov s2, s5
    b 3f
2:  mov w10, w1
    fmov s2, s6
3:  cmp w9, #2
    csel w11, w4, wzr, hs
    add w11, w11, w2
    fcsel s3, s5, s6, hs
    scvtf s0, w10
    scvtf s1, w11
    scvtf s4, w3
    fmul s0, s0, s7
    fmul s1, s1, s7
    fmul s4, s4, s7
    stp s0, s1, [x0]
    stp s4, s2, [x0, #EV_Z]
    stp s3, s5, [x0, #EV_V]
    mov w12, #-1
    stp w5, w12, [x0, #EV_LAYER]
    mov w12, #0xf0
    str w12, [x0, #EV_LIGHT]
    add x0, x0, #EV_SIZE
    add w9, w9, #1
    cmp w9, #4
    b.ne 1b
    ret

; Renders the scene through the real mesher, light and GPU code
Ldraw_scene:
    ENTER 128
    ; Chunks -1..3 each way, everything lit from the sky until the light is computed
    ADR x20, chunks
    mov w21, #0
1:  mov w9, #SIDE
    udiv w1, w21, w9
    msub w0, w1, w9, w21
    sub w0, w0, #1
    sub w1, w1, #1
    bl _chunk_new
    str x0, [x20, w21, uxtw #3]
    mov x22, x0
    mov w9, #CS_GENERATED
    str w9, [x22, #CH_STATE]
    MOV32 x9, CH_LIGHT
    add x0, x22, x9
    mov w1, #0xf0
    MOV32 x2, 98304
    bl _memset
    mov x0, x22
    bl _world_insert
    add w21, w21, #1
    cmp w21, #SIDE*SIDE
    b.ne 1b
    ; Ground: x and z from -16 to 63, of which 0 to 47 are drawn
    mov w21, #-16
2:  mov w22, #-16
3:  mov w0, w21
    mov w1, w22
    bl Llow
    mov w23, w0
    mov w24, #60
4:  mov w3, #B_STONE
    sub w9, w23, w24
    cmp w9, #3
    mov w10, #B_DIRT
    csel w3, w10, w3, lt
    cbnz w9, 5f
    mov w3, #B_GRASS_BLOCK
    cmp w23, #64
    mov w10, #B_SAND
    csel w3, w10, w3, eq
5:  mov w0, w21
    mov w1, w24
    mov w2, w22
    bl Lset
    add w24, w24, #1
    cmp w24, w23
    b.le 4b
    cmp w23, #64
    b.ne 6f
    mov w0, w21                     ; the pond
    mov w1, #65
    mov w2, w22
    mov w3, #B_WATER
    bl Lset
    mov w0, w21
    mov w1, #66
    mov w2, w22
    mov w3, #B_WATER
    bl Lset
    b 7f
6:  mov w9, #73                     ; scattered plants
    mul w9, w9, w21
    mov w10, #151
    madd w9, w22, w10, w9
    eor w9, w9, w9, lsr #3
    and w9, w9, #31
    mov w3, #B_SHORT_GRASS
    cmp w9, #7
    b.lo 61f
    mov w3, #B_DANDELION
    b.eq 61f
    cmp w9, #8
    mov w3, #B_POPPY
    b.ne 7f
61: mov w0, w21
    add w1, w23, #1
    mov w2, w22
    bl Lset
7:  add w22, w22, #1
    cmp w22, #64
    b.ne 3b
    add w21, w21, #1
    cmp w21, #64
    b.ne 2b
    ; All blocks but air in rows in front, then three trees
    mov w21, #1
8:  sub w9, w21, #1
    mov w10, #13
    udiv w11, w9, w10
    msub w12, w11, w10, w9
    lsl w0, w12, #1
    add w0, w0, #2
    lsl w2, w11, #1
    add w2, w2, #1
    stp w0, w2, [sp]
    mov w1, w2
    bl Llow
    add w1, w0, #1
    ldp w0, w2, [sp]
    mov w3, w21
    bl Lset
    add w21, w21, #1
    cmp w21, #NUM_BLOCKS
    b.ne 8b
.macro TREE x, z, log, leaves
    mov w0, #\x
    mov w1, #\z
    mov w2, #\log
    mov w3, #\leaves
    mov w4, #3
    bl Ltree
.endm
    TREE 34, 16, B_OAK_LOG, B_OAK_LEAVES
    TREE 21, 20, B_BIRCH_LOG, B_BIRCH_LEAVES
    TREE 28, 30, B_SPRUCE_LOG, B_SPRUCE_LEAVES
    ADR x20, chunks
    mov w21, #0
9:  ldr x0, [x20, w21, uxtw #3]
    bl _chunk_rescan
    add w21, w21, #1
    cmp w21, #SIDE*SIDE
    b.ne 9b

    mov x0, #0
    mov w1, #SHOT_W
    mov w2, #SHOT_H
    bl _gfx_init
    cbz w0, 1f
    CSTR x0, "SKIP pictures: no GPU\n"
    bl _rt_log
    LEAVE
1:  ADR x0, tiles
    mov w1, #NUM_TILES
    bl _gfx_set_atlas
    ADR x0, font
    mov w1, #128
    mov w2, #48
    bl _gfx_set_font

    ; Light, then mesh sections 7..9 (y 48 to 95) of the inner chunks
    mov w28, #0                     ; pass
    mov w25, #0                     ; draws
    mov w26, #0
2:  mov w21, #0                     ; inner chunk x, z
3:  mov w22, #0
4:  mov w0, w21
    mov w1, w22
    add x2, sp, #16
    bl _world_neighbors
    cbnz w28, 5f
    add x0, sp, #16
    bl _light_chunk
    b 8f
5:  mov w23, #7
6:  add x0, sp, #16
    mov w1, w23
    add x2, sp, #88
    bl _mesh_section
.macro UPLOAD buf, quads, list, count
    ldr w1, [sp, #88+\quads]
    cbz w1, 7f
    ldr x0, [sp, #88+\buf]
    bl _gfx_mesh_upload
    ADR x9, \list
    mov w10, \count
    add x9, x9, x10, lsl #5
    add \count, \count, #1
    str x0, [x9, #DR_BUF]
    ldr w10, [sp, #88+\quads]
    str w10, [x9, #DR_QUADS]
    lsl w10, w21, #4
    sub w10, w10, #CAM_X
    scvtf s0, w10
    lsl w10, w23, #4
    sub w10, w10, #64+CAM_Y
    scvtf s1, w10
    lsl w10, w22, #4
    sub w10, w10, #CAM_Z
    scvtf s2, w10
    stp s0, s1, [x9]
    str s2, [x9, #8]
    ldr x0, [sp, #88+\buf]
    bl _free
7:
.endm
    UPLOAD MO_OBUF, MO_OQUADS, draws, w25
    UPLOAD MO_TBUF, MO_TQUADS, tdraws, w26
    add w23, w23, #1
    cmp w23, #10
    b.ne 6b
8:  add w22, w22, #1
    cmp w22, #SIDE-2
    b.ne 4b
    add w21, w21, #1
    cmp w21, #SIDE-2
    b.ne 3b
    add w28, w28, #1
    cmp w28, #2
    b.ne 2b

    ADR x19, params
    ADR x9, draws
    str x9, [x19, #FP_DRAWS]
    str w25, [x19, #FP_NDRAWS]
    ADR x9, tdraws
    str x9, [x19, #FP_TDRAWS]
    str w26, [x19, #FP_NTDRAWS]
    ; Animal tiles and a few cracks as squares in the air
    ADR x20, ents
    str x20, [x19, #FP_ENT]
    mov x0, x20
    mov w20, #0
9:  mov w9, #6
    mul w1, w20, w9
    sub w1, w1, #28
    mov w2, #2
    mov w3, #40
    mov w4, #5
    add w5, w20, #T_PIG_SKIN
    cmp w20, #5
    b.lo 1f
    mov w5, #T_BREAK_0+3            ; over planks, twice: stages 3 and 8
    cmp w20, #7
    b.lo 1f
    mov w5, #T_BREAK_0+8
1:  sub w9, w20, #5
    cmp w9, #4
    b.hs 2f
    tbnz w9, #0, 3f                 ; the crack goes where the planks before it are
    mov w5, #T_OAK_PLANKS
    b 2f
3:  sub w1, w1, #6
2:  bl Lentity
    add w20, w20, #1
    cmp w20, #9
    b.ne 9b
    str w20, [x19, #FP_ENTQUADS]

    mov w9, #CAM_X
    scvtf d0, w9
    str d0, [x19, #FP_CAMX]
    mov w9, #CAM_Y
    scvtf d0, w9
    str d0, [x19, #FP_CAMY]
    mov w9, #CAM_Z
    scvtf d0, w9
    str d0, [x19, #FP_CAMZ]
    VEC FP_FOG, 0.72, 0.82, 1.0
    VEC FP_SKYTOP, 0.47, 0.65, 1.0
    VEC FP_SUNDIR, -0.32, 0.20, 0.9
    FSET FP_FOGSTART, 60.0
    FSET FP_FOGEND, 90.0
    FSET FP_DAY, 1.0
    FSET FP_TIME, 3.0
    ; 70 degrees, a little downwards, towards +Z
    ADR x20, mats
    mov x0, x20
    FLOAT s0, 1.2217305
    FLOAT s1, 1.7777778
    FLOAT s2, 0.05
    FLOAT s3, 512.0
    bl _mat_perspective
    add x0, x20, #64
    fmov s0, #17.0
    fmov s1, wzr
    bl _mat_view
    add x0, x19, #FP_VIEWPROJ
    mov x1, x20
    add x2, x20, #64
    bl _mat_mul
    add x0, x19, #FP_INVVP
    add x1, x19, #FP_VIEWPROJ
    bl _mat_inverse
.macro SHOOT name
    mov x0, x19
    bl _gfx_frame
    CSTR x0, "build/t_assets/\name\().bmp"
    bl _gfx_capture
    cmp w0, #0
    cset x0, eq
    CHECK "picture \name", #0
.endm
    SHOOT day
    VEC FP_FOG, 0.03, 0.04, 0.08
    VEC FP_SKYTOP, 0.01, 0.01, 0.03
    VEC FP_SUNDIR, 0.32, -0.22, -0.9
    FSET FP_DAY, 0.15
    SHOOT night
    VEC FP_FOG, 0.72, 0.82, 1.0
    VEC FP_SKYTOP, 0.47, 0.65, 1.0
    VEC FP_SUNDIR, -0.32, 0.20, 0.9
    FSET FP_DAY, 1.0
    str wzr, [x19, #FP_ENTQUADS]
    ; HUD with 6.5 hearts, then the picker
    ADR x20, player
    MOV64 x9, 0x07201b1c0c0b0102    ; one old id per byte
    add x10, x20, #PL_HOTBAR
    ADR x11, _old_state
    mov w12, #8
1:  and w13, w9, #255
    ldrh w13, [x11, w13, uxtw #1]
    strh w13, [x10], #2
    lsr x9, x9, #8
    subs w12, w12, #1
    b.ne 1b
    OLDST 9, B_PUMPKIN
    strh w9, [x10]
    fmov s0, #13.0
    str s0, [x20, #PL_HEALTH]
    ADR x21, hudstate
    fmov s0, #2.0
    str s0, [x21, #HS_NAMETIMER]
.macro HUD
    mov x0, x19
    mov x1, x20
    mov w2, #SHOT_W
    mov w3, #SHOT_H
    mov x4, x21
    bl _hud_build
.endm
    HUD
    SHOOT hud
    mov w9, #1
    str w9, [x21, #HS_OPEN]
    str w9, [x20, #PL_MODE]
    mov w9, #660
    mov w10, #400
    stp w9, w10, [x21, #HS_MX]
    HUD
    SHOOT picker
    LEAVE

; ----------------------------------------------------------------

FN _main
    ENTER 1040
    bl _o_init
    mov w19, w0
    mov x20, x1
    ; Guard pages have to be asked for before the process starts
    CSTR x0, "MallocGuardEdges"
    bl _getenv
    cbnz x0, 1f
    CSTR x0, "MallocGuardEdges"
    CSTR x1, "1"
    mov w2, #1
    bl _setenv
    CSTR x0, "MallocScribble"
    CSTR x1, "1"
    mov w2, #1
    bl _setenv
    ldr x0, [x20]
    mov x1, x20
    bl _execv
    CSTR x0, "cannot restart with MallocGuardEdges"
    bl _rt_panic
1:  cmp w19, #3
    b.ne 2f
    ldr x0, [x20, #16]
    bl Lsweep
    mov w0, #0
    LEAVE
2:  CSTR x0, "build/t_assets"
    bl _rt_mkdirs
    bl _jm_init
    bl Ltest_zip
    bl Ltest_png
    bl Ltest_real
    mov w21, w0
    cbz w0, 3f
    bl Ldraw_sheet
    bl Ldraw_scene
3:  bl Ltest_find
    CSTR x0, "assets"
    bl _t_done
    LEAVE
