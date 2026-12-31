"""Works out what test/t_outline.s must have drawn, from the formulas of Horizon's entity_outline.wgsl: silhouettes, sobel,
blur along x, blur along y (each kept in 8 bits), blend. Compares every pixel of build/t_outline/*.bmp; 2 of 255 may differ."""
import os, struct, sys
def bmp(p):
    d = open(p, 'rb').read(); w, h = struct.unpack_from('<ii', d, 18); h = -h
    return w, h, [[(d[54+4*(y*w+x)+2], d[54+4*(y*w+x)+1], d[54+4*(y*w+x)]) for x in range(w)] for y in range(h)]
WALL = (0x20, 0x40, 0x80)
RECTS = [((-.5, -.5, 0, .5), (0xFF, 0x55, 0x55)), ((-.25, -.25, .25, .75), (0xFF, 0xAA, 0x00)), ((.5, -.5, .75, 0), (255, 255, 255))]
q = lambda v: tuple(round(min(max(c, 0), 1) * 255) / 255 for c in v)
def outline(w, h):
    a = [[(0, 0, 0, 0)] * w for _ in range(h)]
    for (l, b, r, t), c in RECTS:                   # the later one is on top: no depth
        for y in range(h):
            for x in range(w):
                px, py = (x + .5) / w * 2 - 1, 1 - (y + .5) / h * 2
                if l < px < r and b < py < t: a[y][x] = tuple(v / 255 for v in c) + (1,)
    at = lambda m, x, y: m[min(max(y, 0), h-1)][min(max(x, 0), w-1)]
    def sobel(x, y):
        n = [at(a, x, y), at(a, x-1, y), at(a, x+1, y), at(a, x, y-1), at(a, x, y+1)]
        return q([sum(p[i] * p[3] for p in n) * .2 for i in range(3)] + [sum(abs(n[0][3] - p[3]) for p in n[1:])])
    s = [[sobel(x, y) for x in range(w)] for y in range(h)]
    # bilinear at -1.5: half of -2 and of -1; at 0.5: half of 0 and of 1; at 2: that texel, and it counts half
    taps = [(-2, .5), (-1, .5), (0, .5), (1, .5), (2, .5)]
    def blur(m, dx, dy):
        def one(x, y):
            v = [sum(k * at(m, x + dx*o, y + dy*o)[i] for o, k in taps) for i in range(4)]
            return q([v[0] / 2.5, v[1] / 2.5, v[2] / 2.5, v[3]])
        return [[one(x, y) for x in range(w)] for y in range(h)]
    return blur(blur(s, 1, 0), 0, -1)
bad = 0; worst = 0
for name in ('none', 'gone', 'a', 'b') + (('mask',) if os.path.exists('build/t_outline/mask.bmp') else ()):   # mask: a boat's hull, no colour
    w, h, got = bmp(f'build/t_outline/{name}.bmp')
    if (w, h) != ((96, 64) if name in ('none', 'a') else (160, 96)): print('FAIL size of', name); bad += 1
    o = outline(w, h) if name in 'ab' else None
    n = 0
    for y in range(h):
        for x in range(w):
            e = WALL
            if o:
                r = o[y][x]; e = tuple(r[i] * 255 * r[3] + WALL[i] * (1 - r[3]) for i in range(3))
            d = max(abs(e[i] - got[y][x][i]) for i in range(3)); worst = max(worst, d)
            if d > 2:
                n += 1
                if n < 4: print('FAIL', name, x, y, 'is', got[y][x], 'expected', tuple(round(v, 1) for v in e))
    bad += n
    if o: print(name, w, 'x', h, sum(o[y][x][3] > 0 for y in range(h) for x in range(w)), 'pixels of outline')
print(f'outline: {bad} wrong pixels, largest difference {worst:.2f} of 255'); sys.exit(bad > 0)
