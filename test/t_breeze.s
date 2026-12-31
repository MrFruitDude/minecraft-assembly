; Tests of the breeze in src/hostile.s on the stand-ins of test/stub_hostile.s.
;   TN=breeze tools/t.sh hostile rng nbt pack jmath ray blocks ../test/stub_worldlog ../test/stub_hostile
; The expected numbers come from test/t_breeze_ref.py, a second transcription of Horizon's breeze.rs and
; monster_brain.rs: 28 scenes of 2000 ticks, and of every tick its pose, memories, running behaviours, both
; randoms, place, way, looks, shots, animations, every sound (which, how loud, how high, where) and what the path
; finder, the lines of sight and the search for targets were asked. They are kept as a running hash every 250 ticks.
; BZ_TRACE=n prints all of scene n, as "t_breeze_ref.py trace n" does; the first line that differs is the fault.
; Apart from the scenes: its flight through the air on ladders, slippery ground and with levitation, the thud of a
; fall, atan2 at the seams of fdlibm, damage and deflection.
; The pack is build/pack/26.4.1.pack, made from the player's own install; without it the test skips.
.include "test.inc"
.include "parity.inc"
.set AI_DEFS_ONLY, 1
.include "../aicore.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
; from hostile.s
.set HD_A, 280
.set HD_B, 284
.set HD_C, 292
.set HD_D, 296
.set HD_E, 300
.set HD_FUSE, 304
.set HD_RADIUS, 308
.set HX_AMB, 592
.set HX_FALL, 608
.set BZ_FLAGS, 0
.set BZ_SHOOT, 4
.set BZ_NEAR, 16
.set BZ_HURTAT, 48
.set BZ_POSITIVES, 52
.set BZ_ENDS, 56
.set BZ_COOL, 76
.set BZ_WALK, 80
.set BZ_JT, 96
.set BZ_SINCE, 108
.set BZ_ORDER, 112
.set BZ_WHIRL, 120
; a row of Lscenes
.set SC_SEED, 0
.set SC_ID, 4
.set SC_X, 8
.set SC_Y, 12
.set SC_Z, 16
.set SC_YAW, 20
.set SC_SEE, 24
.set SC_PATH, 28
.set SC_WATER, 32
.set SC_MOVE, 36
.set SC_HURT, 40
.set SC_GOLEM, 44
.set SC_DIFF, 48
.set SC_RIDES, 52
.set SC_PATCH, 56
.set SC_BOOST, 60
.set SC_AT, 64                  ; its own x, the ground's y, its z
.set SC_LEV, 76
.set SC_SIZE, 80
.set WORDS, 35
.set ATANS, 21
.set THUDS, 7

.zerofill __DATA,__bss,Lrow,8,3
.zerofill __DATA,__bss,Lgolem,8,3
.zerofill __DATA,__bss,Lnav,16,3                ; ticks a slide still takes, _nav_start and _nav_stop calls seen
.zerofill __DATA,__bss,Ljumped,8,3
.zerofill __DATA,__bss,Lw,WORDS*8,3
.zerofill __DATA,__bss,Lkinds,32,3              ; states of stone, slab, magma, honey, cactus, water, wall
.zerofill __DATA,__bss,Lrider,AI_SIZE,3         ; the mind of a golem that sits in something
.zerofill __DATA,__bss,Lfell,8,3                ; f64 height at the start of the tick
.zerofill __DATA,__bss,Ltrace,8,3

.section __TEXT,__const
.p2align 3
; patches: kind, then the low and the high corner of the cells it fills
Lpatches: .long 0, Lp1 - Lpatches, Lp2 - Lpatches, Lp3 - Lpatches, Lp4 - Lpatches, Lp5 - Lpatches, Lp6 - Lpatches, Lp7 - Lpatches
    .long Lp8 - Lpatches, Lp9 - Lpatches, Lp10 - Lpatches, Lp11 - Lpatches
Lp1: .long 1, 4, 0, -32, 31, 0, 31, -1
Lp2: .long 2, 6, -1, -32, 31, -1, 31, -1
Lp3: .long 3, -3, 0, -3, 3, 0, 3, -1
Lp4: .long 4, 12, 0, -32, 20, 0, 31, 4, -20, 0, -32, -12, 0, 31, -1
Lp5: .long 0, -4, 3, -4, 4, 3, 4, -1
Lp6: .long 5, -8, 2, -8, 8, 3, 8, -1
Lp7: .long 0, -32, -30, -32, 31, -1, 31, 0, -32, 24, -32, 31, 24, 31, -1
Lp8: .long 0, -32, 1, -32, -3, 1, 31, 0, 3, 4, -32, 31, 4, 31, 0, -2, 5, -32, 2, 5, 31, 0, -32, 6, -32, 31, 6, 31, -1
Lp9: .long 0, 3, 14, -32, 31, 14, 31, -1
Lp10: .long 6, 3, 0, -32, 31, 0, 31, -1
Lp11: .long 0, -32, 0, -32, 31, 2, 31, -1
.p2align 3
; y, x and Math.atan2(y, x) as a JVM computed them (trig.rs, fdlibm_atan2_matches_java_math_atan2)
Latan:
    .quad 0x4036c1a1555ddb90, 0x40b1a89b60fc338e, 0x3f749e66db543fc4
    .quad 0xbfc9752ac321b894, 0x3f3d80a505d0aa2b, 0xbff918b5f001ade8
    .quad 0x4013fbdac7d52a8f, 0x4043e369b0fa3aad, 0x3fbffc728a3272d5
    .quad 0x3fd89fe141e1eea2, 0x3fcfd23d2fa01b78, 0x3fefe8a13ebea603
    .quad 0xbf815cc85b3c5c7a, 0x40b1ab07dd5012f3, 0xbebf72476f1c300d
    .quad 0xbf6decaf388fcf29, 0x3ffbedddfbfb829e, 0xbf6124a1265c6efd
    .quad 0xbfeb43b46f5bbbfc, 0xc0057a5b64b11a12, 0xc006aca11bc899f9
    .quad 0x3fd0d1695a72bc5c, 0x3fa34c15b3f8f245, 0x3ff6da7c56d44150
    .quad 0xc00e3df263d3716a, 0x4002565c34839cb6, 0xbff069572866761a
    .quad 0xbf22b9569c9c365e, 0xbffb7bf36ef636e8, 0xc00921cfba70e58c
    .quad 0x40001bca146d16b0, 0xc074c72be81b2112, 0x40091593dd9f4b9d
    .quad 0xbf58f46b45074b90, 0x3f752f2393097fe7, 0xbfd25467b1734764
    .quad 0x40aa8c9dfed35afe, 0x401d5279f1fc1595, 0x3ff919256ef21d22
    .quad 0x3f304a34e8c07c8b, 0xbf346080834c6bae, 0x4003bcd457a3e152
    .quad 0x407bc14a1749ce5b, 0x3fa94314f9e58f65, 0x3ff92186d3893ce6
    .quad 0xbf4c9156e5163833, 0xc0b2c3a07f21df29, 0xc00921fb3be82bfe
    .quad 0xc001fda2a9c29687, 0xc07917504bff0cb1, 0xc009168273a10702
    .quad 0xc06911a6f4f07751, 0xbfce4df079fb6418, 0xbff926d12f47ff9f
    .quad 0xc044ef11007719e6, 0xbf9984e712cc5687, 0xbff9246b79ec6a20
    .quad 0xbfecf1294a501faa, 0x409b7de1660f155a, 0xbf40d815260dd369
    .quad 0xc0a7a9f851863c31, 0xc03b3bd7d7a8f4a8, 0xbff946cee06eebe8
; REF BEGIN
.set SCENES, 28
.set TICKS, 2000
.set CHUNK, 250
; own seed, id, player x, 4 y, z, yaw, see, path, water, move, hurt every, golem, difficulty, rides, patch, boost,
; x, floor, z, levitation
Lscenes:
    .long 1, 1, 10, 0, 0, 90, 0, 1, 0, 0, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0    ; 0 a player ten blocks away
    .long 2, 77, 3, 0, 1, -40, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0    ; 1 a player three blocks away
    .long 3, 5, 9, 0, 3, 10, 0, 1, 0, 1, 0, 0, 3, 0, 0, 0, 0, 0, 0, 0    ; 2 a player that walks about
    .long 4, 6, 10, 0, 0, 0, 1, 1, 0, 0, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0    ; 3 seen for forty ticks
    .long 5, 123456, 8, 0, -8, 200, 2, 1, 0, 1, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0    ; 4 seen now and then
    .long 6, 9, 10, 0, 0, 90, 0, 1, 1, 1, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0    ; 5 in and out of the water
    .long 7, 10, 12, 0, 5, 0, 0, 9, 0, 1, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0    ; 6 ways that end or are not there
    .long 8, 11, 10, 0, 0, 0, 1, 1, 0, 0, 61, 0, 2, 0, 0, 0, 0, 0, 0, 0    ; 7 hurt by a player it cannot see
    .long 9, 12, 12, 0, 4, 0, 0, 1, 0, 1, 50, 1, 2, 0, 0, 0, 0, 0, 0, 0    ; 8 a golem that is nearer
    .long 10, 13, 10, 0, 0, 0, 0, 1, 0, 2, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0    ; 9 a player in creative now and then
    .long 11, 14, 11, 9, 0, 45, 0, 1, 0, 0, 0, 0, 2, 1, 1, 0, 0, 0, 0, 0    ; 10 slabs, a rider up high
    .long 12, 15, 4, 0, 0, 90, 0, 1, 0, 1, 0, 0, 2, 0, 2, 0, 0, 0, 0, 0    ; 11 magma
    .long 13, 16, 9, 0, 0, 90, 0, 9, 0, 1, 0, 0, 2, 0, 3, 0, 0, 0, 0, 0    ; 12 honey
    .long 14, 17, 8, 5, 0, 90, 0, 1, 0, 1, 0, 0, 2, 0, 4, 0, 0, 0, 0, 0    ; 13 cacti
    .long 15, 18, 10, 0, 0, 90, 0, 9, 0, 0, 0, 0, 2, 0, 5, 0, 0, 0, 0, 0    ; 14 under a low roof
    .long 16, 19, 10, 0, 0, 90, 0, 1, 0, 0, 7, 0, 2, 0, 6, 0, 0, 0, 0, 0    ; 15 under water that hangs
    .long 17, 20, 10, 60, 0, 90, 0, 1, 0, 0, 0, 0, 2, 0, 7, 0, 0, 0, 0, 0    ; 16 a player over a drop, under a roof
    .long 18, 21, 24, 0, 0, 90, 0, 2, 0, 0, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0    ; 17 a player as far away as it looks
    .long 19, 22, 16, 0, 0, 90, 0, 2, 0, 0, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0    ; 18 a player as far away as it shoots, no way there
    .long 20, 23, 2, 40, 0, 90, 0, 1, 0, 0, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0    ; 19 a player right above
    .long 21, 24, 9, 60, 0, 90, 0, 1, 0, 0, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0    ; 20 a player high up, nothing below
    .long 22, 25, 8, 0, 3, 90, 0, 1, 0, 1, 0, 0, 2, 0, 8, 0, 0, 0, 0, 0    ; 21 roofs of several heights
    .long 23, 26, 9, 60, 0, 90, 0, 1, 0, 0, 0, 0, 2, 0, 9, 0, 0, 0, 0, 0    ; 22 a player on a high floor
    .long 24, 27, 9, 8, 0, 90, 0, 1, 0, 1, 0, 0, 2, 0, 10, 0, 0, 0, 0, 0    ; 23 walls
    .long 25, 28, 16, 13, 14, 90, 0, 1, 0, 0, 0, 0, 2, 0, 11, 0, 26, 3, 26, 0    ; 24 on higher ground, far from the middle
    .long 26, 29, 20, 0, 9, 0, 0, 1, 0, 0, 50, 2, 1, 0, 0, 2, 0, 0, 0, 0    ; 25 a golem in a cart, jump boost
    .long 27, 30, 9, 0, 3, 90, 0, 1, 2, 1, 0, 0, 2, 0, 0, 1, 0, 0, 0, 0    ; 26 long under water, jump boost
    .long 28, 31, 10, 0, 2, 90, 0, 1, 0, 1, 0, 0, 2, 0, 0, 0, 0, 0, 0, 2    ; 27 lifted
.p2align 3
Lhash:
; 0: 38 shots, 259 sounds, 0 slides, poses [0, 1, 2, 3]
    .quad 0xb718d366676eb0ec, 0x933d2910ce150f66, 0x95a660c5a7b038f9, 0xe08c895980d7927a
    .quad 0xe973a93bd6497b8b, 0x6b4cfc88d3fe1d05, 0xf88ce6f73415ffb9, 0x07f5a3ee11922ffc
; 1: 40 shots, 258 sounds, 3 slides, poses [0, 1, 2, 3, 4]
    .quad 0xf9e7d34074503d07, 0x0bca23918d0e2488, 0x3492d8994dde6e68, 0x89716d1bf85ee178
    .quad 0x208e892b8c3594d9, 0x957a0f26c3cf3ab6, 0xebebc207ed1a33ea, 0xe56dc0cc4dffa1ec
; 2: 36 shots, 263 sounds, 2 slides, poses [0, 1, 2, 3, 4]
    .quad 0x09e34eea28930128, 0x6c206e6ad61808e3, 0x342f679c022a26e5, 0x466727c7246ff880
    .quad 0x3566862aa839c138, 0xdb12678ccd508888, 0xf98e46ce6a105fcb, 0xfb7e09be8b9140e2
; 3: 4 shots, 93 sounds, 19 slides, poses [0, 1, 2, 3, 4]
    .quad 0x821c7c4cc98eadce, 0x7e023cbf11286e29, 0xaa433fa11244e8cb, 0xc215f226f8a8282f
    .quad 0x290ed1fbf19411ba, 0xdbb7be0342c43339, 0x87b57a160b5a1c01, 0x6977b69d4b6098eb
; 4: 43 shots, 251 sounds, 23 slides, poses [0, 1, 2, 3, 4]
    .quad 0xa4cd41350caa1f33, 0xe220ad3a2c9c4920, 0x5a5326edc5796d3b, 0x42b1e2916588a3dd
    .quad 0x24f87bc0b9ab2f43, 0x409e251bd426a01b, 0x00dd571f8ae437ec, 0xbdc68e622bcc1931
; 5: 37 shots, 248 sounds, 0 slides, poses [0, 1, 2, 3]
    .quad 0x5ff20aa4668d6b14, 0xf94a6c134f4d5f6e, 0x9bed185465b923b4, 0x7d3a815242d3cbff
    .quad 0x1eac13de70a5c7c1, 0xb8a7c4cb9b77bd5b, 0x3395081be3afa8c7, 0x75a4f058baeeb1c2
; 6: 32 shots, 249 sounds, 2 slides, poses [0, 1, 2, 3, 4]
    .quad 0xe0786db2dbbe0525, 0x9c64a904e882a936, 0xadb0933d682f750b, 0x48acdeb7833c6d23
    .quad 0xd0a4fba4a3e8f724, 0xfcb70a027cf4d3da, 0xd69690f2b089fdaa, 0xb63e29d91b6eaae4
; 7: 3 shots, 91 sounds, 27 slides, poses [0, 1, 2, 3, 4]
    .quad 0xb01735d35f60fb8e, 0x18916ff62456cce2, 0x0bd83513d26b31aa, 0xf58db06e4ec4de1a
    .quad 0xd0aad4a1a2377211, 0xdd0b5c9e10e9581f, 0x2fda64924f13c3c9, 0x94c6dd8e9de6e6db
; 8: 35 shots, 251 sounds, 3 slides, poses [0, 1, 2, 3, 4]
    .quad 0x9dda909651278b30, 0x230723da4ae612c8, 0x9160048ffc7c21c6, 0x95f6c8fd0c67dd98
    .quad 0xd225e2f325ffb49d, 0x1f91b1eecbc24e14, 0x92adf5a5d38fc3c5, 0x49b4c499f23a48a6
; 9: 31 shots, 231 sounds, 16 slides, poses [0, 1, 2, 3, 4]
    .quad 0x1ddde8236c2cb201, 0x2bff9fb9407e77f2, 0xf0284da893fba4c6, 0xa78eb7160b581e18
    .quad 0x61063f6490b83b22, 0xc606b0b52c4b5d0b, 0xf52fedf2cbe9f0f0, 0x90dbfb58c8d38adf
; 10: 38 shots, 258 sounds, 0 slides, poses [0, 1, 2, 3]
    .quad 0x056eca93ee5664bf, 0xd8cb2059d58b7198, 0x5837262ddd9583c8, 0x661f30e09e3812fe
    .quad 0x578a5193dbd0b5b5, 0x9a1026bafa8e1138, 0x3977250a30f8e599, 0xd677de7c124ebb07
; 11: 44 shots, 254 sounds, 25 slides, poses [0, 1, 2, 3, 4]
    .quad 0x542a4c5b8a181bea, 0x9d20e62a953f6455, 0x3bcbca381c4f621b, 0xf18c4f81f654268d
    .quad 0xb5640c5059dae063, 0x2edde12aa33a8ac8, 0xb51321e6fa93df48, 0x593388b3f19ba197
; 12: 30 shots, 216 sounds, 12 slides, poses [0, 1, 2, 3, 4]
    .quad 0x72b1c450b4a5e877, 0x87f9674388c61bc7, 0x8d6ff0152d314cca, 0x19afb735afba503a
    .quad 0x372abc27adff1350, 0x2797be13fe4f690f, 0x3b6f5ee2883b5c53, 0xe9d1ba58768f2360
; 13: 43 shots, 246 sounds, 21 slides, poses [0, 1, 2, 3, 4]
    .quad 0x6afcc45506590134, 0x2c89f6d05c17d03b, 0xf82139159d530ef4, 0xa8e357523e4af49e
    .quad 0x077c0735e605e224, 0xb2f476ce16383d77, 0x9ae933fb51dd4bb7, 0x7b26e3b122be3702
; 14: 37 shots, 249 sounds, 2 slides, poses [0, 1, 2, 3, 4]
    .quad 0xda9fc969a6287a8c, 0x9161a622d5bf3836, 0xb344780f4c4a719d, 0x014d7dd5f7fbad2f
    .quad 0xb642213f92edd249, 0xd210913749b9e2b5, 0xee70bb54f8310351, 0xdedfb6f9a405d3b0
; 15: 37 shots, 246 sounds, 1 slides, poses [0, 1, 2, 3, 4]
    .quad 0x2aea13e5bab67473, 0x901f6b8a5ae040b0, 0x7089f7b6d7b11fc6, 0x7e70d0f04aced86f
    .quad 0x2a1765e7373b98fd, 0xe6e1ecf1ac3445c6, 0xd807a0b081967f24, 0x6b36180cde6a6f42
; 16: 39 shots, 236 sounds, 55 slides, poses [0, 1, 2, 4]
    .quad 0xc85b1b3138d64f60, 0x1ac082e67c8c3abe, 0x52b3bfb8d651a8ec, 0x7b890417d8e311d4
    .quad 0xee968b28c3bc4dee, 0xb13273fc676326d8, 0x64cb0e50189fa1e3, 0x2ab7941709e39d80
; 17: 0 shots, 76 sounds, 18 slides, poses [0, 4]
    .quad 0xafa41ab082e2ea3a, 0x30a44a27ce383e5f, 0xad460907090d586c, 0x89e924057249e4f6
    .quad 0x9ba0b6b794681307, 0xea6988bd99c8f5dc, 0x24feac5f67576ddd, 0x89764f51c692428b
; 18: 38 shots, 165 sounds, 38 slides, poses [0, 1, 2, 3, 4]
    .quad 0xda02c6cf7259d9da, 0x18637e8ff13b715c, 0x9e747fea7652c20c, 0xf0188f47be04507e
    .quad 0x8ba2724b36c47f15, 0x2fa3d98703f1bfa6, 0x18357a2a4b1ec42a, 0x395dbcc391d136cb
; 19: 62 shots, 235 sounds, 63 slides, poses [0, 1, 4]
    .quad 0x197c9463c9849990, 0x62728d3894b7e5a9, 0x7e46658f7480b9c8, 0x2ddebf25581a1550
    .quad 0xf7988a8a04132846, 0xacdfdf5594349885, 0x69baaad6ff1257f1, 0xd9ab2f395386e3c5
; 20: 55 shots, 240 sounds, 80 slides, poses [0, 1, 4]
    .quad 0x17c4375d313827d8, 0xbf6a52ee9718ca5d, 0xebbcabf37541e675, 0x0c36421dff0aacb3
    .quad 0xbed0bda2b3c2202f, 0x9b6ab6159355550c, 0x30b68fbace353067, 0x8b1644a7c5959cb8
; 21: 58 shots, 238 sounds, 56 slides, poses [0, 1, 2, 3, 4]
    .quad 0x41e75689987d10bc, 0xf7ac893d89cedbc5, 0xebd59bde3c771cac, 0x01d156dcf078dda2
    .quad 0xa529de6ef658a165, 0x08b07a0a930ccbf8, 0x89bc826bce8780c3, 0x1a2aa8b98da236d4
; 22: 39 shots, 242 sounds, 52 slides, poses [0, 1, 2, 3, 4]
    .quad 0xbaffe55089e6ebb3, 0x27e837b0c7875be8, 0x3a6295cb673946c9, 0xb0cf1b4d0af49184
    .quad 0x1457e00697758575, 0x057eb6f260bddc05, 0xc3c66d5ad701ffaa, 0x1bb1a23f660dee16
; 23: 32 shots, 243 sounds, 3 slides, poses [0, 1, 2, 3, 4]
    .quad 0x570c4746fcd9987b, 0xc6f4bfc98a0379f8, 0x2732245ecc2247d3, 0x006e642650b78518
    .quad 0x35f2edd1aa65a659, 0xcb2924c710716948, 0xfe3fffcad13850b5, 0xd745a308aad25cb6
; 24: 38 shots, 260 sounds, 4 slides, poses [0, 1, 2, 3, 4]
    .quad 0x3f78355718aed176, 0x624a54dab383524b, 0x747f4737742e34be, 0x77622e692bd3c6b8
    .quad 0x4dcce5b10b3eefbe, 0x9cef8f8de8e5e471, 0x6c7585e89da79c67, 0xb6e2da40a6d69a72
; 25: 35 shots, 255 sounds, 1 slides, poses [0, 1, 2, 3, 4]
    .quad 0x4ced1a65bb97c4f1, 0x5068834fe1483174, 0x3e348af794a0d6b5, 0xbfe2d14e42745ba8
    .quad 0x5e663c17ea25cd8c, 0x25ab71df3325eed6, 0x280ccfb29536b099, 0x6810a6632b682ed7
; 26: 41 shots, 282 sounds, 0 slides, poses [0, 1, 2, 3]
    .quad 0x5471964f36252508, 0xf8fe5828d7ad162f, 0xa54495ad360645da, 0xf9e956c51333f3ac
    .quad 0xb7879cbc533515dc, 0x798126d1c953eb86, 0x5a645074123a4fe7, 0xc3d4f4f1e2ce859b
; 27: 0 shots, 79 sounds, 18 slides, poses [0, 2, 3, 4]
    .quad 0x935d4635f4da697a, 0x2f5437ca9717ee9f, 0x73ad75a5e620cf1d, 0x5094ddf207c7a6e6
    .quad 0xef84e70633a9ec23, 0x8a6574dc175d16c2, 0xc4692e3eeb6b42bd, 0xb0bf20db9173caf8
.p2align 3
; ground, wall, jumping, climb, amplifier or -1; slip, speed; fall; velocity; then the push, the move, velocity and fall it leaves
Lair:
    .long 0, 0, 0, 0, -1, 0x3f19999a, 0x3f2147ae, 0
    .quad 0x4000000000000000, 0x3fd3333333333333, 0xbfe0000000000000, 0x3fc999999999999a
    .quad 0xf34c7a584d1ebdd, 0x3fd3333333333333, 0xbfe0000000000000, 0x3fc999999999999a, 0x3fd3333333333333, 0xbfe28f5c28f5c28f, 0x3fc999999999999a, 0x4000000000000000
    .long 1, 0, 0, 0, -1, 0x3f19999a, 0x3f2147ae, 0
    .quad 0x0, 0x3fd3333333333333, 0x3feccccccccccccd, 0x3fc999999999999a
    .quad 0x272bb67843607d36, 0x3fd3333333333333, 0x3feccccccccccccd, 0x3fc999999999999a, 0x3fd3333333333333, 0x3fea3d70a3d70a3e, 0x3fc999999999999a, 0x0
    .long 1, 0, 0, 0, -1, 0x3f7ae148, 0x3f2147ae, 0
    .quad 0x0, 0x3fd3333333333333, 0x3feccccccccccccd, 0xbfc999999999999a
    .quad 0x1c70ef79e4251d11, 0x3fd3333333333333, 0x3feccccccccccccd, 0xbfc999999999999a, 0x3fd3333333333333, 0x3fea3d70a3d70a3e, 0xbfc999999999999a, 0x0
    .long 1, 0, 0, 0, -1, 0x3f4ccccd, 0x3f000000, 0
    .quad 0x0, 0x0, 0x3fb999999999999a, 0x0
    .quad 0x6066217a579ec107, 0x0, 0x3fb999999999999a, 0x0, 0x0, 0x3f947ae147ae147c, 0x0, 0x0
    .long 1, 0, 0, 0, -1, 0x3f000000, 0x3f000000, 0
    .quad 0x0, 0x0, 0x3fb999999999999a, 0x0
    .quad 0x86620780f16bf54, 0x0, 0x3fb999999999999a, 0x0, 0x0, 0x3f947ae147ae147c, 0x0, 0x0
    .long 0, 0, 0, 1, -1, 0x3f19999a, 0x3f2147ae, 0
    .quad 0x4000000000000000, 0x3fd3333333333333, 0xbfe0000000000000, 0xbfc999999999999a
    .quad 0xf34c7a584d1ebdd, 0x3fc3333340000000, 0xbfc3333340000000, 0xbfc3333340000000, 0x3fc3333340000000, 0xbfcd70a3e3d70a3e, 0xbfc3333340000000, 0x0
    .long 0, 0, 0, 1, -1, 0x3f19999a, 0x3f2147ae, 0
    .quad 0x4000000000000000, 0xbfd3333333333333, 0x3fe0000000000000, 0x3fc999999999999a
    .quad 0xf34c7a584d1ebdd, 0xbfc3333340000000, 0x3fe0000000000000, 0x3fc3333340000000, 0xbfc3333340000000, 0x3fdae147ae147ae1, 0x3fc3333340000000, 0x0
    .long 0, 0, 0, 1, -1, 0x3f19999a, 0x3f2147ae, 0
    .quad 0x4000000000000000, 0x3fb999999999999a, 0xbfb999999999999a, 0x3fa999999999999a
    .quad 0xf34c7a584d1ebdd, 0x3fb999999999999a, 0xbfb999999999999a, 0x3fa999999999999a, 0x3fb999999999999a, 0xbfc70a3d70a3d70a, 0x3fa999999999999a, 0x0
    .long 0, 1, 0, 1, -1, 0x3f19999a, 0x3f2147ae, 0
    .quad 0x4000000000000000, 0x3fb999999999999a, 0xbfb999999999999a, 0x3fa999999999999a
    .quad 0xf34c7a584d1ebdd, 0x3fb999999999999a, 0xbfb999999999999a, 0x3fa999999999999a, 0x3fb999999999999a, 0x3fbeb851eb851eb9, 0x3fa999999999999a, 0x0
    .long 0, 0, 1, 1, -1, 0x3f19999a, 0x3f2147ae, 0
    .quad 0x4000000000000000, 0x3fb999999999999a, 0xbfb999999999999a, 0x3fa999999999999a
    .quad 0xf34c7a584d1ebdd, 0x3fb999999999999a, 0xbfb999999999999a, 0x3fa999999999999a, 0x3fb999999999999a, 0x3fbeb851eb851eb9, 0x3fa999999999999a, 0x0
    .long 0, 1, 1, 0, -1, 0x3f19999a, 0x3f2147ae, 0
    .quad 0x4000000000000000, 0x3fb999999999999a, 0xbfb999999999999a, 0x3fa999999999999a
    .quad 0xf34c7a584d1ebdd, 0x3fb999999999999a, 0xbfb999999999999a, 0x3fa999999999999a, 0x3fb999999999999a, 0xbfc70a3d70a3d70a, 0x3fa999999999999a, 0x4000000000000000
    .long 0, 0, 0, 0, 0, 0x3f19999a, 0x3f2147ae, 0
    .quad 0x4000000000000000, 0x3fb999999999999a, 0xbfb999999999999a, 0x3fa999999999999a
    .quad 0xf34c7a584d1ebdd, 0x3fb999999999999a, 0xbfb999999999999a, 0x3fa999999999999a, 0x3fb999999999999a, 0xbfb1eb851eb851ec, 0x3fa999999999999a, 0x4000000000000000
    .long 0, 0, 0, 0, 3, 0x3f19999a, 0x3f2147ae, 0
    .quad 0x4000000000000000, 0x3fb999999999999a, 0x3fe6666666666666, 0x3fa999999999999a
    .quad 0xf34c7a584d1ebdd, 0x3fb999999999999a, 0x3fe6666666666666, 0x3fa999999999999a, 0x3fb999999999999a, 0x3fe3333333333333, 0x3fa999999999999a, 0x4000000000000000
    .long 0, 1, 0, 1, 1, 0x3f19999a, 0x3f2147ae, 0
    .quad 0x4000000000000000, 0x3fb999999999999a, 0x3fe6666666666666, 0x3fa999999999999a
    .quad 0xf34c7a584d1ebdd, 0x3fb999999999999a, 0x3fe6666666666666, 0x3fa999999999999a, 0x3fb999999999999a, 0x3fc70a3d70a3d70a, 0x3fa999999999999a, 0x0
.set AIRS, 14
.p2align 3
; y, x, atan2 at the seams of fdlibm
Lseams:
    .quad 0x3fdc000000000000, 0x3ff0000000000000, 0x3fda64eec3cc23fd
    .quad 0xbfdc000000000000, 0x3ff0000000000000, 0xbfda64eec3cc23fd
    .quad 0x3ffc000000000000, 0xc010000000000000, 0x4005d55d7bcaa899
    .quad 0xbfcc000000000000, 0x3fe0000000000000, 0xbfda64eec3cc23fd
    .quad 0x3fdbffffffffffff, 0x3ff0000000000000, 0x3fda64eec3cc23fc
    .quad 0xbfdbffffffffffff, 0x3ff0000000000000, 0xbfda64eec3cc23fc
    .quad 0x3ffbffffffffffff, 0xc010000000000000, 0x4005d55d7bcaa899
    .quad 0xbfcbffffffffffff, 0x3fe0000000000000, 0xbfda64eec3cc23fc
    .quad 0x3e20000000000000, 0x3ff0000000000000, 0x3e20000000000000
    .quad 0xbe20000000000000, 0x3ff0000000000000, 0xbe20000000000000
    .quad 0x3e40000000000000, 0xc010000000000000, 0x400921fb54042d18
    .quad 0xbe10000000000000, 0x3fe0000000000000, 0xbe20000000000000
    .quad 0x3e1fffffffffffff, 0x3ff0000000000000, 0x3e1fffffffffffff
    .quad 0xbe1fffffffffffff, 0x3ff0000000000000, 0xbe1fffffffffffff
    .quad 0x3e3fffffffffffff, 0xc010000000000000, 0x400921fb54042d18
    .quad 0xbe0fffffffffffff, 0x3fe0000000000000, 0xbe1fffffffffffff
    .quad 0x3fe6000000000000, 0x3ff0000000000000, 0x3fe345f01cce37bb
    .quad 0xbfe6000000000000, 0x3ff0000000000000, 0xbfe345f01cce37bb
    .quad 0x4006000000000000, 0xc010000000000000, 0x4004507f4d109f2a
    .quad 0xbfd6000000000000, 0x3fe0000000000000, 0xbfe345f01cce37bb
    .quad 0x3fe5ffffffffffff, 0x3ff0000000000000, 0x3fe345f01cce37ba
    .quad 0xbfe5ffffffffffff, 0x3ff0000000000000, 0xbfe345f01cce37ba
    .quad 0x4005ffffffffffff, 0xc010000000000000, 0x4004507f4d109f2a
    .quad 0xbfd5ffffffffffff, 0x3fe0000000000000, 0xbfe345f01cce37ba
    .quad 0x3ff3000000000000, 0x3ff0000000000000, 0x3febde70ed439fe7
    .quad 0xbff3000000000000, 0x3ff0000000000000, 0xbfebde70ed439fe7
    .quad 0x4013000000000000, 0xc010000000000000, 0x40022a5f18f3451e
    .quad 0xbfe3000000000000, 0x3fe0000000000000, 0xbfebde70ed439fe7
    .quad 0x3ff2ffffffffffff, 0x3ff0000000000000, 0x3febde70ed439fe6
    .quad 0xbff2ffffffffffff, 0x3ff0000000000000, 0xbfebde70ed439fe6
    .quad 0x4012ffffffffffff, 0xc010000000000000, 0x40022a5f18f3451f
    .quad 0xbfe2ffffffffffff, 0x3fe0000000000000, 0xbfebde70ed439fe6
    .quad 0x4003800000000000, 0x3ff0000000000000, 0x3ff2e75728833a54
    .quad 0xc003800000000000, 0x3ff0000000000000, 0xbff2e75728833a54
    .quad 0x4023800000000000, 0xc010000000000000, 0x3fff5c9f80051fdd
    .quad 0xbff3800000000000, 0x3fe0000000000000, 0xbff2e75728833a54
    .quad 0x40037fffffffffff, 0x3ff0000000000000, 0x3ff2e75728833a54
    .quad 0xc0037fffffffffff, 0x3ff0000000000000, 0xbff2e75728833a54
    .quad 0x40237fffffffffff, 0xc010000000000000, 0x3fff5c9f80051fdd
    .quad 0xbff37fffffffffff, 0x3fe0000000000000, 0xbff2e75728833a54
    .quad 0x4410000000000000, 0x3ff0000000000000, 0x3ff921fb54442d18
    .quad 0xc410000000000000, 0x3ff0000000000000, 0xbff921fb54442d18
    .quad 0x4430000000000000, 0xc010000000000000, 0x3ff921fb54442d19
    .quad 0xc400000000000000, 0x3fe0000000000000, 0xbff921fb54442d18
    .quad 0x440fffffffffffff, 0x3ff0000000000000, 0x3ff921fb54442d18
    .quad 0xc40fffffffffffff, 0x3ff0000000000000, 0xbff921fb54442d18
    .quad 0x442fffffffffffff, 0xc010000000000000, 0x3ff921fb54442d19
    .quad 0xc3ffffffffffffff, 0x3fe0000000000000, 0xbff921fb54442d18
    .quad 0x0000000000000000, 0x3ff0000000000000, 0x0000000000000000
    .quad 0x0000000000000000, 0xbff0000000000000, 0x400921fb54442d18
    .quad 0x0000000000000000, 0x4008000000000000, 0x0000000000000000
    .quad 0x0000000000000000, 0xc008000000000000, 0x400921fb54442d18
    .quad 0x0000000000000000, 0x0000000000000000, 0x0000000000000000
    .quad 0x0000000000000000, 0x8000000000000000, 0x400921fb54442d18
    .quad 0x8000000000000000, 0x3ff0000000000000, 0x8000000000000000
    .quad 0x8000000000000000, 0xbff0000000000000, 0xc00921fb54442d18
    .quad 0x8000000000000000, 0x4008000000000000, 0x8000000000000000
    .quad 0x8000000000000000, 0xc008000000000000, 0xc00921fb54442d18
    .quad 0x8000000000000000, 0x0000000000000000, 0x8000000000000000
    .quad 0x8000000000000000, 0x8000000000000000, 0xc00921fb54442d18
    .quad 0x4000000000000000, 0x0000000000000000, 0x3ff921fb54442d18
    .quad 0x4000000000000000, 0x8000000000000000, 0x3ff921fb54442d18
    .quad 0xc000000000000000, 0x0000000000000000, 0xbff921fb54442d18
    .quad 0xc000000000000000, 0x8000000000000000, 0xbff921fb54442d18
    .quad 0x43ac000000000000, 0x3ff8000000000000, 0x3ff921fb54442d18
    .quad 0x43ac000000000000, 0xbff8000000000000, 0x3ff921fb54442d19
    .quad 0xc3ac000000000000, 0x3ff8000000000000, 0xbff921fb54442d18
    .quad 0xc3ac000000000000, 0xbff8000000000000, 0xbff921fb54442d19
    .quad 0x43bc000000000000, 0x3ff8000000000000, 0x3ff921fb54442d18
    .quad 0x43bc000000000000, 0xbff8000000000000, 0x3ff921fb54442d19
    .quad 0xc3bc000000000000, 0x3ff8000000000000, 0xbff921fb54442d18
    .quad 0xc3bc000000000000, 0xbff8000000000000, 0xbff921fb54442d19
    .quad 0x43cc000000000000, 0x3ff8000000000000, 0x3ff921fb54442d18
    .quad 0x43cc000000000000, 0xbff8000000000000, 0x3ff921fb54442d19
    .quad 0xc3cc000000000000, 0x3ff8000000000000, 0xbff921fb54442d18
    .quad 0xc3cc000000000000, 0xbff8000000000000, 0xbff921fb54442d19
    .quad 0x43dc000000000000, 0x3ff8000000000000, 0x3ff921fb54442d18
    .quad 0x43dc000000000000, 0xbff8000000000000, 0x3ff921fb54442d19
    .quad 0xc3dc000000000000, 0x3ff8000000000000, 0xbff921fb54442d18
    .quad 0xc3dc000000000000, 0xbff8000000000000, 0xbff921fb54442d19
    .quad 0x3c4c000000000000, 0x3ff8000000000000, 0x3c42aaaaaaaaaaab
    .quad 0x3c4c000000000000, 0xbff8000000000000, 0x400921fb54442d18
    .quad 0xbc4c000000000000, 0x3ff8000000000000, 0xbc42aaaaaaaaaaab
    .quad 0xbc4c000000000000, 0xbff8000000000000, 0xc00921fb54442d18
    .quad 0x3c3c000000000000, 0x3ff8000000000000, 0x3c32aaaaaaaaaaab
    .quad 0x3c3c000000000000, 0xbff8000000000000, 0x400921fb54442d18
    .quad 0xbc3c000000000000, 0x3ff8000000000000, 0xbc32aaaaaaaaaaab
    .quad 0xbc3c000000000000, 0xbff8000000000000, 0xc00921fb54442d18
    .quad 0x3c2c000000000000, 0x3ff8000000000000, 0x3c22aaaaaaaaaaab
    .quad 0x3c2c000000000000, 0xbff8000000000000, 0x400921fb54442d18
    .quad 0xbc2c000000000000, 0x3ff8000000000000, 0xbc22aaaaaaaaaaab
    .quad 0xbc2c000000000000, 0xbff8000000000000, 0xc00921fb54442d18
    .quad 0x3c1c000000000000, 0x3ff8000000000000, 0x3c12aaaaaaaaaaab
    .quad 0x3c1c000000000000, 0xbff8000000000000, 0x400921fb54442d18
    .quad 0xbc1c000000000000, 0x3ff8000000000000, 0xbc12aaaaaaaaaaab
    .quad 0xbc1c000000000000, 0xbff8000000000000, 0xc00921fb54442d18
.set SEAMS, 96
; REF END
.section __DATA,__const
.p2align 3
Lnames: .quad Lsn0, Lsn1, Lsn2, Lsn3, Lsn4, Lsn5, Lsn6, Lsn7, Lsn8, Lsn9, 0
.section __TEXT,__cstring,cstring_literals
Lsn0: .asciz "minecraft:entity.breeze.idle_ground"
Lsn1: .asciz "minecraft:entity.breeze.idle_air"
Lsn2: .asciz "minecraft:entity.breeze.inhale"
Lsn3: .asciz "minecraft:entity.breeze.shoot"
Lsn4: .asciz "minecraft:entity.breeze.charge"
Lsn5: .asciz "minecraft:entity.breeze.jump"
Lsn6: .asciz "minecraft:entity.breeze.land"
Lsn7: .asciz "minecraft:entity.breeze.slide"
Lsn8: .asciz "minecraft:entity.breeze.whirl"
Lsn9: .asciz "minecraft:entity.breeze.deflect"
.text

; Lfill(w19 state, x20 six i32: low corner, high corner)
Lfill:
    ENTER
    ldp w21, w22, [x20]
    ldp w23, w24, [x20, #8]
    ldp w25, w26, [x20, #16]
1:  mov w27, w22
2:  mov w28, w23
3:  ADR x0, _stub_level
    mov w1, w21
    mov w2, w27
    mov w3, w28
    mov w4, w19
    mov w5, #0
    bl _lvl_set
    add w28, w28, #1
    cmp w28, w26
    b.le 3b
    add w27, w27, #1
    cmp w27, w25
    b.le 2b
    add w21, w21, #1
    cmp w21, w24
    b.le 1b
    LEAVE
; Lstart(x19 row) -> x0 EN*: the scene's world and its breeze
Lstart:
    ENTER 32
    bl _stub_ents_reset
    bl _stub_reset
    ADR x9, _stub_shot
    str xzr, [x9]
    ADR x9, _stub_goal
    stp xzr, xzr, [x9]
    str xzr, [x9, #24]
    ADR x9, _stub_idle
    mov w10, #1
    str w10, [x9]
    ADR x9, Lnav
    stp xzr, xzr, [x9]
    ADR x9, Lrow
    str x19, [x9]
    mov x27, x19
    ADR x9, _stub_inbox
    mov w10, #1
    str w10, [x9]
    MOV32 w9, 0xffffffe0            ; the ground: y -1
    mov w10, #-1
    mov w11, #31
    stp w9, w10, [sp]
    stp w9, w11, [sp, #8]
    stp w10, w11, [sp, #16]
    ADR x9, Lkinds
    ldr w19, [x9]
    mov x20, sp
    bl Lfill
    ldr w9, [x27, #SC_PATCH]
    cbz w9, 2f
    ADR x10, Lpatches
    ldr w9, [x10, w9, uxtw #2]
    add x20, x10, w9, sxtw
1:  ldr w9, [x20], #4
    tbnz w9, #31, 2f
    ADR x10, Lkinds
    ldr w19, [x10, w9, uxtw #2]
    bl Lfill
    add x20, x20, #24
    b 1b
2:  mov x19, x27
    ADR x9, _stub_level
    ldr w10, [x19, #SC_DIFF]
    str w10, [x9, #LVL_DIFFICULTY]
    CSTR x0, "minecraft:breeze"
    ldp w9, w10, [x19, #SC_AT]
    ldr w11, [x19, #SC_AT + 8]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    bl Lput
    mov x20, x0
    mov w1, #0
    movi d0, #0
    mov x2, #0
    bl _hostile_hurt                ; sets it up
    ldr w9, [x20, #EN_FLAGS]
    mov w10, #EF2_PERSIST | EF2_GROUND
    orr w9, w9, w10
    str w9, [x20, #EN_FLAGS]
    ldr s0, [x20, #EN_MAXHP]
    str s0, [x20, #EN_HEALTH]
    MOV64 x9, 0x3fb47ae147ae147b    ; 0.08
    str x9, [x20, #E_GRAV]
    str xzr, [x20, #EN_TARGET]
    ldr w9, [x19, #SC_ID]
    str w9, [x20, #EN_ID]
    ldr x9, [x20, #EN_AI]
    str wzr, [x9, #AI_USER + 124]   ; the hit that set it up is no damage
    str xzr, [x20, #EN_FALL]
    mov x0, x20                     ; its effects, one level less than the row says
    CSTR x1, "minecraft:jump_boost"
    ldr w2, [x19, #SC_BOOST]
    bl Laffect
    mov x0, x20
    CSTR x1, "minecraft:levitation"
    ldr w2, [x19, #SC_LEV]
    bl Laffect
    ADR x9, _stub_args
    MOV64 x10, 0xcbf29ce484222325
    str x10, [x9]
    ldrsw x1, [x19, #SC_SEED]
    add x0, x20, #EN_RNG
    bl _lr_seed
    ldrsw x1, [x19, #SC_SEED]
    lsl x9, x1, #3
    sub x1, x9, x1
    add x1, x1, #1
    ADR x0, _stub_level + LVL_RNG
    bl _lr_seed
    mov x21, #0
    ldr w9, [x19, #SC_GOLEM]
    cbz w9, 3f
    CSTR x0, "minecraft:iron_golem"
    fmov d0, #6.5
    movi d1, #0
    fmov d2, #2.5
    bl Lput
    mov x21, x0
    fmov s0, #30.0
    str s0, [x21, #EN_HEADYAW]
    ldr w9, [x19, #SC_GOLEM]
    cmp w9, #2
    b.ne 3f
    ADR x9, Lrider
    mov w10, #AIF_SEATED
    str w10, [x9, #AI_FLAGS]
    str x9, [x21, #EN_AI]
3:  ADR x9, Lgolem
    str x21, [x9]
    mov x0, x20
    LEAVE
; Laffect(EN*, x1 cstr effect, w2 its level from 1, 0 none)
Laffect:
    cbz w2, 1f
    ENTER
    mov x19, x0
    mov w20, w2
    mov x0, x1
    bl _eff_find
    mov w21, w0
    cmp w0, #0
    cset w0, ge
    CHECK "an effect of the scenes", x21
    ldr w9, [x19, #E_NEFF]
    add w10, w9, #1
    str w10, [x19, #E_NEFF]
    add x10, x19, #E_EFF
    add x10, x10, w9, uxtw #4
    sub w20, w20, #1
    stp w21, w20, [x10]
    LEAVE
1:  ret
; Lput(cstr type, d0-d2) -> EN*
Lput:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp d0, d1, [sp, #16]
    str d2, [sp, #32]
    bl _ent_find
    mov w1, w0
    ldp d0, d1, [sp, #16]
    ldr d2, [sp, #32]
    ADR x0, _stub_level
    bl _ent_spawn
    ldp x29, x30, [sp], #48
    ret

; Lenv(x19 row, x20 EN*, w21 tick): what the world does before the tick, as Scene.at in t_breeze_ref.py
Lenv:
    ENTER
    ADR x9, _stub_level
    str x21, [x9, #LVL_TIME]
    mov w10, #1                     ; is anything in sight?
    ldr w9, [x19, #SC_SEE]
    cbz w9, 1f
    cmp w9, #1
    b.ne 11f
    cmp w21, #40
    cset w10, lt
    b 1f
11: mov w11, #97
    udiv w12, w21, w11
    msub w12, w12, w11, w21
    cmp w12, #60
    cset w10, lt
1:  ADR x9, _stub_see
    str w10, [x9]
    ldr w10, [x19, #SC_PATH]
    ubfx w11, w21, #7, #2
    cmp w10, #9
    csel w10, w11, w10, eq
    ADR x9, _stub_path
    str w10, [x9]
    ldr w10, [x20, #EN_FLAGS]       ; water and lava
    and w10, w10, #~EF2_INWATER
    and w10, w10, #~EF2_INLAVA
    movi d0, #0
    ldr w9, [x19, #SC_WATER]
    cbz w9, 2f
    cmp w9, #2
    b.ne 20f
    mov w9, #1000                   ; 2: from 300 to 900 of every thousand
    udiv w11, w21, w9
    msub w9, w11, w9, w21
    sub w9, w9, #300
    cmp w9, #600
    b.hs 2f
    orr w10, w10, #EF2_INWATER
    fmov d0, #0.5
    b 2f
20:
    and w9, w21, #63
    cmp w9, #40
    b.hs 21f
    orr w10, w10, #EF2_INWATER
    fmov d0, #0.5
21: and w9, w21, #255
    cmp w9, #230
    b.ls 22f
    orr w10, w10, #EF2_INWATER
    fmov d0, #1.5
22: sub w9, w9, #200
    cmp w9, #10
    b.hs 2f
    orr w10, w10, #EF2_INLAVA
2:  str w10, [x20, #EN_FLAGS]
    str d0, [x20, #E_WATERH]
    mov w22, #0                     ; the player
    mov w23, #0
    ldr w24, [x19, #SC_YAW]
    ldr w9, [x19, #SC_MOVE]
    cmp w9, #1
    b.ne 3f
    mov w10, #100
    udiv w10, w21, w10
    mov w11, #7
    mul w11, w10, w11
    mov w12, #19
    udiv w13, w11, w12
    msub w22, w13, w12, w11
    sub w22, w22, #9
    add w11, w10, w10, lsl #2
    mov w12, #17
    udiv w13, w11, w12
    msub w23, w13, w12, w11
    sub w23, w23, #8
    add w11, w21, w21, lsl #1
    mov w12, #360
    udiv w13, w11, w12
    msub w11, w13, w12, w11
    add w24, w24, w11
3:  ADR x10, _ai_player
    scvtf s0, w24
    str s0, [x10, #PV_YAW]
    mov w25, #TIF_ALIVE | TIF_PLAYER | TIF_PRESENT
    cmp w9, #2
    b.ne 31f
    mov w12, #300
    udiv w13, w21, w12
    msub w11, w13, w12, w21
    cmp w11, #250
    b.lo 31f
    orr w25, w25, #TIF_CREATIVE
31: str w25, [x10, #PV_FLAGS]
    ldr w9, [x19, #SC_RIDES]
    str w9, [x10, #PV_VEHICLE]
    ADR x9, _stub_level
    str x9, [x10, #PV_LEVEL]
    ldp w11, w12, [x19, #SC_X]
    ldr w13, [x19, #SC_Z]
    add w11, w11, w22
    add w13, w13, w23
    scvtf d0, w11
    scvtf d1, w12
    scvtf d2, w13
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    fmov d3, #0.25
    fmul d1, d1, d3
    stp d0, d1, [x10, #PV_POS]
    str d2, [x10, #PV_POS + 16]
    MOV64 x9, 0x3fd3333333333333    ; 0.3
    fmov d3, x9
    MOV64 x9, 0x3ffccccccccccccd    ; 1.8
    fmov d4, x9
    fsub d5, d0, d3
    fsub d6, d2, d3
    stp d5, d1, [x10, #PV_BOX]
    fadd d5, d0, d3
    stp d6, d5, [x10, #PV_BOX + 16]
    fadd d5, d1, d4
    fadd d6, d2, d3
    stp d5, d6, [x10, #PV_BOX + 32]
    ADR x22, Lgolem                 ; the golem dies at 600
    ldr x22, [x22]
    cbz x22, 4f
    cmp w21, #600
    b.ne 4f
    mov x0, x22
    bl _ent_remove
4:  ldr w9, [x19, #SC_HURT]
    cbz w9, 5f
    udiv w10, w21, w9
    msub w10, w10, w9, w21
    add w10, w10, #1
    cmp w10, w9
    b.ne 5f
    cmp w21, #600
    mov x2, #1
    csel x2, x22, x2, lo
    cmp x22, #0
    csinc x2, x2, xzr, ne
    mov x0, x20
    mov w1, #0
    movi d0, #0
    CKCALL _hostile_hurt
5:  LEAVE

; Ldrive(EN*): the living part of its tick: the brain, then a small world to move in
Ldrive:
    ENTER
    mov x19, x0
    ldp x9, x10, [x19, #EN_POS]
    ldr x11, [x19, #EN_POS + 16]
    stp x9, x10, [x19, #EN_PREV]
    str x11, [x19, #EN_PREV + 16]
    ldr x20, [x19, #EN_AI]
    ldr x9, [x20, #AI_SPEC]
    ldr x16, [x9, #SP_CUSTOM]       ; _ck_call does not nest: _hostile_tick is being watched
    mov x1, x20
    blr x16
    ldr s0, [x19, #EN_YAW]          ; it looks elsewhere than its body
    fmov s1, #1.0
    fadd s0, s0, s1
    str s0, [x19, #EN_YAW]
    ldr w9, [x20, #AI_FLAGS]
    and w10, w9, #AIF_JUMP
    and w9, w9, #~AIF_JUMP
    str w9, [x20, #AI_FLAGS]
    ADR x11, Ljumped
    str w10, [x11]
    ADR x21, Lnav                   ; a slide: it arrives, or is stuck, in its seventh tick
    ADR x22, _stub_goal
    ldr w9, [x22, #24]
    ldr w10, [x21, #4]
    cmp w9, w10
    b.eq 1f
    str w9, [x21, #4]
    mov w9, #7
    str w9, [x21]
    ldr w9, [x20, #AI_FLAGS]
    and w9, w9, #~AIF_STUCK
    str w9, [x20, #AI_FLAGS]
1:  ldr w9, [x22, #28]
    ldr w10, [x21, #8]
    cmp w9, w10
    b.eq 2f
    str w9, [x21, #8]
    str wzr, [x21]
    ADR x9, _stub_idle
    mov w10, #1
    str w10, [x9]
2:  ldr w9, [x21]
    cbz w9, 4f
    subs w9, w9, #1
    str w9, [x21]
    b.ne 4f
    ADR x9, _stub_idle
    mov w10, #1
    str w10, [x9]
    ADR x9, _stub_path
    ldr w9, [x9]
    cmp w9, #1
    b.ne 3f
    ldr w10, [x22]
    ldr w11, [x22, #8]
    scvtf d0, w10
    scvtf d1, w11
    fmov d2, #0.5
    fadd d0, d0, d2
    fadd d1, d1, d2
    str d0, [x19, #EN_POS]
    str d1, [x19, #EN_POS + 16]
    b 4f
3:  ldr w9, [x20, #AI_FLAGS]
    orr w9, w9, #AIF_STUCK
    str w9, [x20, #AI_FLAGS]
4:  ldr w9, [x19, #HD_A]            ; a jump flies as hostile.s says, everything else falls
    cmp w9, #3
    b.ne 5f
    mov x0, x19
    ldr x16, [x19, #E_TRAVEL]
    blr x16
    b 6f
5:  ldr d0, [x19, #EN_POS + 8]
    ADR x9, Lrow
    ldr x9, [x9]
    ldr w9, [x9, #SC_AT + 4]        ; the ground
    scvtf d4, w9
    fcmp d0, d4
    b.le 6f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.ne 6f
    fmov d1, #0.5
    fsub d0, d0, d1
    str d0, [x19, #EN_POS + 8]
6:  ADR x9, Lrow
    ldr x9, [x9]
    ldr w9, [x9, #SC_AT + 4]
    scvtf d4, w9
    ldr w9, [x19, #EN_FLAGS]
    and w9, w9, #~EF2_GROUND
    ldr d0, [x19, #EN_POS + 8]
    fcmp d0, d4
    b.hi 7f
    orr w9, w9, #EF2_GROUND
    str d4, [x19, #EN_POS + 8]
    stp xzr, xzr, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL + 16]
    str w9, [x19, #EN_FLAGS]
    str xzr, [x19, #EN_FALL]
    LEAVE
7:  str w9, [x19, #EN_FLAGS]
    ldr d1, [x19, #EN_PREV + 8]
    fsub d0, d1, d0
    movi d1, #0
    fmaxnm d0, d0, d1
    ldr d1, [x19, #EN_FALL]
    fadd d0, d0, d1
    str d0, [x19, #EN_FALL]
    LEAVE

; w = what bit \bit of the flags says about it: \r or 0
.macro WHEN r, bit
    tst w25, #(1 << \bit)
    csel \r, \r, xzr, ne
.endm
.macro WHENW r, bit
    tst w25, #(1 << \bit)
    csel \r, \r, wzr, ne
.endm
; Lcode(x0 who) -> w0 0 nobody, 1 the player, 2 the golem, 3 something else
Lcode:
    cmp x0, #1
    b.ls 1f
    ADR x9, Lgolem
    ldr x9, [x9]
    cmp x0, x9
    mov w9, #3
    mov w0, #2
    csel w0, w0, w9, eq
1:  ret
; Lwords(x20 EN*): Lw = Breeze.words in t_breeze_ref.py
Lwords:
    ENTER
    ldr x21, [x20, #EN_AI]
    add x22, x21, #AI_USER
    ADR x23, Lw
    ldr w25, [x22, #BZ_FLAGS]
    ldr w9, [x20, #HD_A]
    stp w9, w25, [x23], #8
    ldr w9, [x22, #BZ_SHOOT]
    ldrh w10, [x22, #BZ_SHOOT + 4]
    stp w9, w10, [x23], #8
    MOV64 x11, 0xffffffffffff
    ldr x9, [x20, #EN_RNG]
    ADR x10, _stub_level + LVL_RNG
    ldr x10, [x10]
    and x9, x9, x11
    and x10, x10, x11
    stp x9, x10, [x23], #16
    ldp x9, x10, [x20, #EN_POS]
    ldr x11, [x20, #EN_POS + 16]
    stp x9, x10, [x23], #16
    str x11, [x23], #8
    ldp x9, x10, [x20, #EN_VEL]
    ldr x11, [x20, #EN_VEL + 16]
    stp x9, x10, [x23], #16
    str x11, [x23], #8
    ldr w9, [x20, #EN_YAW]
    ldr w10, [x20, #EN_PITCH]
    stp w9, w10, [x23], #8
    ldr x0, [x20, #EN_TARGET]
    bl Lcode
    mov w24, w0
    ldr x0, [x22, #BZ_NEAR]
    bl Lcode
    stp w24, w0, [x23], #8
    ldr w9, [x22, #BZ_POSITIVES]
    ldr w10, [x22, #BZ_COOL]
    stp w9, w10, [x23], #8
    ldp x9, x10, [x22, #BZ_WALK]
    WHEN x9, 8
    WHEN x10, 8
    stp x9, x10, [x23], #16
    ldr x9, [x22, #BZ_JT]
    ldr w10, [x22, #BZ_JT + 8]
    ldr w11, [x22, #BZ_SINCE]
    WHEN x9, 9
    WHENW w10, 9
    WHENW w11, 11
    str x9, [x23], #8
    stp w10, w11, [x23], #8
    ldr w9, [x20, #HD_B]
    ldr w10, [x20, #HD_C]
    stp w9, w10, [x23], #8
    ldr w9, [x20, #HD_D]
    ldr w10, [x20, #HD_E]
    stp w9, w10, [x23], #8
    ldr w9, [x20, #HD_FUSE]
    ldr w10, [x20, #HD_RADIUS]
    stp w9, w10, [x23], #8
    ADR x9, _stub_calls
    ldr w9, [x9, #4]
    ADR x26, _stub_shot
    ldr w10, [x26]
    stp w9, w10, [x23], #8
    cmp w10, #0
    ldr w9, [x26, #12]
    csel w9, w9, wzr, ne
    ldr w10, [x26, #8]
    csel w10, w10, wzr, ne
    stp w9, w10, [x23], #8
    ldp x9, x11, [x26, #16]
    ldr x12, [x26, #32]
    csel x9, x9, xzr, ne
    csel x11, x11, xzr, ne
    csel x12, x12, xzr, ne
    stp x9, x11, [x23], #16
    str x12, [x23], #8
    ldr w9, [x20, #HX_AMB]
    ldr w10, [x22, #BZ_WHIRL]
    stp w9, w10, [x23], #8
    ldr x9, [x22, #BZ_ORDER]
    MOV64 x11, 0xffffffffffff
    and x9, x9, x11
    str x9, [x23], #8
    ldp w9, w10, [x22, #BZ_ENDS]
    WHENW w9, 2
    WHENW w10, 3
    stp w9, w10, [x23], #8
    ldp w9, w10, [x22, #BZ_ENDS + 8]
    WHENW w9, 4
    WHENW w10, 5
    stp w9, w10, [x23], #8
    ldr w9, [x22, #BZ_ENDS + 16]
    WHENW w9, 6
    ADR x10, Ljumped
    ldr w10, [x10]
    stp w9, w10, [x23], #8
    ADR x11, _stub_goal
    ldr w9, [x11, #12]
    ldp w10, w12, [x11, #24]
    stp w9, w10, [x23], #8
    ldr w9, [x22, #BZ_HURTAT]
    stp w12, w9, [x23], #8
    ADR x9, _stub_log
    ldr x9, [x9]
    ADR x10, _stub_args
    ldr x10, [x10]
    stp x9, x10, [x23], #16
    ldr w9, [x20, #EN_BODYYAW]
    ldr w10, [x20, #EN_PYAW]
    stp w9, w10, [x23], #8
    ADR x9, Lw + WORDS * 8
    cmp x9, x23
    cset w0, eq
    cbnz w0, 1f
    CHECK "the number of words", #0
1:  LEAVE

; Lplay(w0 scene): runs it and compares the hashes
Lplay:
    ENTER 16
    mov w28, w0
    ADR x19, Lscenes
    mov w9, #SC_SIZE
    umaddl x19, w0, w9, x19
    bl Lstart
    mov x20, x0
    ADR x9, _stub_living
    ADR x10, Ldrive
    str x10, [x9]
    ADR x9, _stub_calls
    str xzr, [x9]
    MOV64 x22, 0xcbf29ce484222325
    ADR x9, _stub_log
    str x22, [x9]
    ADR x24, Lhash
    lsl w9, w28, #6
    add x24, x24, x9
    mov w21, #1
1:  bl Lenv
    mov x0, x20
    bl _stub_near
    CKCALL _hostile_tick
    bl Lwords
    ADR x9, Ltrace
    ldr w9, [x9]
    cmp w9, w28
    b.ne 2f
    bl Lprint
2:  ADR x9, Lw
    mov w10, #WORDS
    MOV64 x11, 0x100000001b3
3:  ldr x12, [x9], #8
    eor x22, x22, x12
    mul x22, x22, x11
    subs w10, w10, #1
    b.ne 3b
    mov w9, #CHUNK
    udiv w10, w21, w9
    msub w10, w10, w9, w21
    cbnz w10, 4f
    ldr x9, [x24], #8
    cmp x9, x22
    cset w0, eq
    mov w23, w0
    mov w9, #10000
    madd w10, w28, w9, w21
    CHECK "scene * 10000 + tick", x10
    cbz w23, 5f                     ; the rest differs too
4:  add w21, w21, #1
    mov w9, #TICKS
    cmp w21, w9
    b.ls 1b
5:  ADR x9, _stub_living
    str xzr, [x9]
    LEAVE
Lprint:
    ENTER 16
    str x21, [sp]
    CSTR x0, "%llu"
    bl _printf
    ADR x19, Lw
    mov w20, #WORDS
1:  ldr x9, [x19], #8
    str x9, [sp]
    CSTR x0, " %llx"
    bl _printf
    subs w20, w20, #1
    b.ne 1b
    mov w0, #10
    bl _putchar
    LEAVE

; the arc tangent the jump aims with
Lt_atan:
    ENTER
    ADR x19, Latan
    mov w20, #0
1:  ldp d0, d1, [x19]
    CKCALL _hostile_atan2
    ldr x9, [x19, #16]
    fmov x10, d0
    cmp x9, x10
    cset w0, eq
    CHECK "atan2 as Java has it", x20
    add x19, x19, #24
    add w20, w20, #1
    cmp w20, #ATANS                 ; then this test's own rows
    b.ne 2f
    ADR x19, Lseams
2:  cmp w20, #ATANS + SEAMS
    b.ne 1b
    LEAVE

; what its own travel does with one row of Lair
Lt_air:
    ENTER
    ADR x19, Lscenes
    bl Lstart
    mov x20, x0
    mov w9, #3
    str w9, [x20, #HD_A]
    ADR x19, Lair
    mov w21, #0
1:  ldr w9, [x20, #EN_FLAGS]
    mov w10, #EF2_GROUND | EF2_HCOLLIDE
    bic w9, w9, w10
    ldp w10, w11, [x19]
    orr w9, w9, w10, lsl #1
    orr w9, w9, w11, lsl #2
    str w9, [x20, #EN_FLAGS]
    ldp w10, w11, [x19, #8]
    lsl w10, w10, #8
    str w10, [x20, #E_PF]
    ADR x9, _stub_climb
    str w11, [x9]
    str wzr, [x20, #E_NEFF]
    ldr w2, [x19, #16]
    add w2, w2, #1
    mov x0, x20
    CSTR x1, "minecraft:levitation"
    bl Laffect
    ldp w10, w11, [x19, #20]
    ADR x9, _stub_slip
    str w10, [x9]
    str w11, [x20, #EN_SPEED]
    ldp x10, x11, [x19, #32]
    str x10, [x20, #EN_FALL]
    ldp x12, x13, [x19, #48]
    stp x11, x12, [x20, #EN_VEL]
    str x13, [x20, #EN_VEL + 16]
    stp xzr, xzr, [x20, #EN_POS]
    str xzr, [x20, #EN_POS + 16]
    ADR x9, _stub_args
    MOV64 x10, 0xcbf29ce484222325
    str x10, [x9]
    ldr x8, [x20, #E_TRAVEL]
    mov x0, x20
    mov x16, x8
    bl _ck_call
    ADR x9, _stub_args
    ldr x9, [x9]
    ldr x10, [x19, #64]
    cmp x9, x10
    cset w0, eq
    CHECK "the push in the air", x21
    mov w24, #0
    add x22, x19, #72
    .irp at, EN_POS, EN_POS + 8, EN_POS + 16, EN_VEL, EN_VEL + 8, EN_VEL + 16, EN_FALL
    ldr x9, [x20, #\at]
    ldr x10, [x22], #8
    cmp x9, x10
    cset w9, ne
    orr w24, w9, w24, lsl #1
    .endr
    cmp w24, #0
    cset w0, eq
    mov w9, #1000
    madd w24, w21, w9, w24
    CHECK "a flight: row * 1000 + bits of what differs", x24
    add x19, x19, #128
    add w21, w21, #1
    cmp w21, #AIRS
    b.ne 1b
    ADR x9, _stub_climb
    str wzr, [x9]
    MOV32 w10, 0x3f19999a           ; 0.6
    str w10, [x9, #4]
    LEAVE

; the thud of a fall: on the ground, after more than three blocks with those of this tick (LivingEntity.causeFallDamage)
Lt_thud:
    ENTER
    ADR x19, Lscenes
    bl Lstart
    mov x20, x0
    ADR x9, _stub_living
    ADR x10, Lland
    str x10, [x9]
    ADR x19, Lthuds
    mov w21, #0
1:  ldr x22, [x20, #EN_AI]          ; nothing else is to be heard
    mov w9, #50
    str w9, [x22, #AI_USER + BZ_WHIRL]
    mov w9, #-1000
    str w9, [x20, #HX_AMB]
    ADR x9, Lrow
    str x19, [x9]
    ldr s0, [x19]
    fcvt d0, s0
    str d0, [x20, #EN_FALL]
    ADR x9, _stub_calls
    str wzr, [x9, #4]
    mov x0, x20
    bl _stub_near
    CKCALL _hostile_tick
    ADR x9, _stub_calls
    ldr w9, [x9, #4]
    ldr w10, [x19, #12]
    cmp w9, w10
    cset w0, eq
    CHECK "the thud of a fall", x21
    add x19, x19, #16
    add w21, w21, #1
    cmp w21, #THUDS
    b.ne 1b
    ADR x9, _stub_living
    str xzr, [x9]
    LEAVE
; Lland(EN*): this tick's fall and whether the ground is there, as the row in Lrow says
Lland:
    ADR x9, Lrow
    ldr x9, [x9]
    ldp s0, s1, [x9]
    fcvt d1, s1
    str xzr, [x0, #EN_POS + 8]
    str d1, [x0, #EN_PREV + 8]
    ldr w10, [x0, #EN_FLAGS]
    and w10, w10, #~EF2_GROUND
    ldr w11, [x9, #8]
    orr w10, w10, w11, lsl #1
    str w10, [x0, #EN_FLAGS]
    ret
.section __TEXT,__const
.p2align 3
Lthuds:                             ; f32 fallen before, f32 this tick, on the ground, heard
    .float 2.5, 0.75
    .long 1, 1
    .float 2.5, 0.75
    .long 0, 0
    .float 2.5, 0.5
    .long 1, 0
    .float 3.25, 0.5
    .long 1, 1
    .float 0.0, 3.5
    .long 1, 0
    .float 3.5, -1.0
    .long 1, 0
    .float 3.0, 0.0
    .long 1, 0
.text

; damage from itself and from other breezes does not count, a zombie's does; projectiles turn back but wind charges
Lt_rest:
    ENTER
    ADR x19, Lscenes
    bl Lstart
    mov x20, x0
    CSTR x0, "minecraft:breeze"
    bl Lput0
    mov x21, x0
    CSTR x0, "minecraft:zombie"
    bl Lput0
    mov x22, x0
    .irp who, x20, x21, x22
    mov x0, x20
    mov w1, #0
    fmov s0, #1.0
    mov x2, \who
    CKCALL _hostile_hurt
    lsl w24, w24, #1
    orr w24, w24, w0
    .endr
    and w24, w24, #7
    cmp w24, #1
    cset w0, eq
    CHECK "breezes do not hurt each other", x24
    ldr s0, [x20, #EN_MAXHP]
    ldr s1, [x20, #EN_HEALTH]
    fsub s0, s0, s1
    fmov s1, #1.0
    fcmp s0, s1
    cset w0, eq
    CHECK "one hit counted", #0
    mov w24, #0
    ADR x9, _stub_calls
    str wzr, [x9, #4]
    .irp what, "arrow", "snowball", "wind_charge", "breeze_wind_charge", "fireball"
    CSTR x0, "minecraft:\what"
    bl Lput0
    mov x23, x0
    mov x2, x0
    mov x1, x20
    mov x0, #0
    CKCALL _hostile_deflect
    lsl w24, w24, #1
    orr w24, w24, w0
    mov x2, x23                     ; a zombie and the player turn nothing back
    mov x1, x22
    CKCALL _hostile_deflect
    lsl w0, w0, #8
    orr w24, w24, w0
    mov x2, x23
    mov x1, #1
    CKCALL _hostile_deflect
    lsl w0, w0, #9
    orr w24, w24, w0
    .endr
    cmp w24, #0b11001
    cset w0, eq
    CHECK "what a breeze turns back", x24
    ldr w9, [x20, #EN_ID]           ; the fireball again: turned, but in silence
    str w9, [x23, #EN_EXTRA + 72]   ; PJ_DEFL
    mov x2, x23
    mov x1, x20
    CKCALL _hostile_deflect
    ADR x9, _stub_calls
    ldr w9, [x9, #4]
    mov w24, w9
    cmp w9, #3
    ccmp w0, #1, #0, eq
    cset w0, eq
    CHECK "heard once for each", x24
    ADR x9, _stub_log               ; how it sounds: place 9 of the names, loudness and pitch 1, where the arrow is
    MOV64 x10, 0xcbf29ce484222325
    str x10, [x9]
    mov x0, #9
    MOV64 x1, 0x3f8000003f800000
    MOV64 x2, 0x3ff0000000000000
    mov x3, x2
    bl _stub_note
    MOV64 x0, 0x3ff0000000000000
    mov x1, #0
    mov x2, #0
    mov x3, #0
    bl _stub_note
    ADR x9, _stub_log
    ldr x24, [x9]
    MOV64 x10, 0xcbf29ce484222325
    str x10, [x9]
    CSTR x0, "minecraft:arrow"
    bl Lput0
    mov x2, x0
    mov x1, x20
    CKCALL _hostile_deflect
    ADR x9, _stub_log
    ldr x9, [x9]
    cmp x9, x24
    cset w0, eq
    CHECK "the sound of a shot turned back", #0
    LEAVE
Lput0:
    fmov d0, #1.0
    fmov d1, #1.0
    fmov d2, #1.0
    b Lput

.globl _main
_main:
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    mov w1, #4
    bl _access
    cbnz w0, 8f
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    bl _jm_init
    CKCALL _hostile_init
    ADR x9, _stub_names
    ADR x10, Lnames
    str x10, [x9]
    bl _stub_names_init
    ADR x9, Ltrace
    mov w10, #-1
    str w10, [x9]
    CSTR x0, "BZ_TRACE"
    bl _getenv
    cbz x0, 1f
    bl _atoi
    ADR x9, Ltrace
    str w0, [x9]
1:  ADR x19, Lkinds
    .irp kind, "stone", "oak_slab[type=bottom]", "magma_block", "honey_block", "cactus", "water", "cobblestone_wall[up=true,east=tall,west=tall,north=none,south=none]"
    CSTR x0, "minecraft:\kind"
    bl _st_find
    str w0, [x19], #4
    mov w20, w0
    cmp w0, #0
    cset w0, gt
    CHECK "a block of the scenes", x20
    .endr
    bl Lt_atan
    bl Lt_air
    bl Lt_thud
    bl Lt_rest
    mov w20, #0
2:  mov w0, w20
    bl Lplay
    add w20, w20, #1
    cmp w20, #SCENES
    b.ne 2b
    CSTR x0, "breeze"
    bl _t_done
    LEAVE
8:  CSTR x0, "SKIP breeze: no build/pack/26.4.1.pack"
    bl _puts
    mov w0, #0
    LEAVE
