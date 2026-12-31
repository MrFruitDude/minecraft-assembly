; postfx.inc: a chain of effects over the finished world, postfx.s to gfx.s and look_fs of world.metal
.set PX_N, 0                ; u32 passes
.set PX_TARGETS, 4          ; u32 pictures, the world's among them: 0
.set PX_PASS, 16            ; PQ[PX_MOST]
.set PX_MOST, 16
.set PX_MOSTTARGETS, 8
.set PQ_KIND, 0             ; u32 LK_*
.set PQ_FLAGS, 4            ; u32 1 the first picture is turned and scaled, 2 it is smooth, 4 the second is
.set PQ_IN, 8               ; u32 which picture is read
.set PQ_BLUR, 12            ; u32 the second, spiderclip's
.set PQ_OUT, 16             ; u32 which is written: another one
.set PQ_VS, 32              ; f32[8] scale, offset, degrees
.set PQ_FS, 64              ; f32[16] the fragment shader's block as std140 has it
.set PQ_SIZE, 128
.set PX_SIZE, PX_PASS+PX_MOST*PQ_SIZE
.set LK_INVERT, 0
.set LK_BLIT, 1
.set LK_BITS, 2
.set LK_CONVOLVE, 3
.set LK_BLUR, 4
.set LK_SPIDER, 5
