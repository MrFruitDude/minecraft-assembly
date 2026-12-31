"""Works out what test/t_swirl.s must have drawn, from Horizon's fs_energy_swirl: the picture moved and repeated within
itself, times 128 / 255, added to the wall; clear texels add nothing. Every pixel; 1 of 255 may differ."""
import struct
def bmp(p):
    d = open(p, 'rb').read(); w, h = struct.unpack_from('<ii', d, 18); h = -h
    return w, h, [[(d[54+4*(y*w+x)+2], d[54+4*(y*w+x)+1], d[54+4*(y*w+x)]) for x in range(w)] for y in range(h)]
WALL = (0x20, 0x40, 0x80)
bad = added = 0; worst = 0.0
for name in 'front', 'behind':
    w, h, got = bmp(f'build/t_swirl/{name}.bmp')
    if (w, h) != (128, 64): print('FAIL size of', name); bad += 1
    for y in range(h):
        for x in range(w):
            e = WALL
            tx, ty = int(((x + .5) / w + .25) % 1 * 64), int(((y + .5) / h + .375) % 1 * 32)
            if name == 'front' and tx % 8 != 7:
                e = tuple(min(255, a + b * 128 / 255) for a, b in zip(WALL, (4 * tx, 8 * ty, 128))); added += 1
            d = max(abs(a - b) for a, b in zip(got[y][x], e)); worst = max(worst, d)
            if d > 1:
                bad += 1
                if bad < 5: print('FAIL', name, x, y, got[y][x], e)
print(f'swirl: {added} pixels with shell, {bad} wrong, largest difference {worst:.2f} of 255')
