; How a tile's mip levels are made (mip.s). _model_tile_mips fills it
.set MS_NATIVE, 0       ; u32 its own side before it was enlarged, 0: as it is
.set MS_STRAT, 4        ; u32 0 auto, 1 mean, 2 cutout, 3 strict cutout, 4 dark cutout
.set MS_BIAS, 8         ; f32
.set MS_FLAGS, 12       ; u32 MSF_*
.set MSF_HOLES, 1       ; has a fully transparent texel
.set MSF_ITEM, 2        ; a picture of an item
.set MS_SIZE, 16
