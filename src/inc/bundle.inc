; What bundle.s hands to the screens: BV, the contents of a bundle as its tooltip shows them (_bdl_view)
.set BV_N, 0            ; u32 stacks inside
.set BV_SHOWN, 4        ; u32 of them in BV_ITEMS, 0..12: BundleItem.getNumberOfItemsToShow
.set BV_HIDDEN, 8       ; u32 items in the others: the "+N" of the last cell, 0 = no such cell
.set BV_SEL, 12         ; i32 the chosen stack's index, -1 none
.set BV_FILL, 16        ; i32 0..94: pixels of the bar
.set BV_FULL, 20        ; u32 1 = full: the red bar and item.minecraft.bundle.full
.set BV_ROWS, 24        ; u32 rows of 4 cells, 1..3 (nothing inside: no grid, the description instead)
.set BV_ITEMS, 32       ; SK[12], the first is the next one out
.set BV_SIZE, 416
