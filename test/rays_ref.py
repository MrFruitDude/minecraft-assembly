"""Works out what test/t_rays.s must have drawn, from Horizon's entity.wgsl (overlays 37 and 38) and gfx.rs ("Dragon death
rays": added times alpha, depth written, back faces culled). Every pixel; 1 of 255 may differ, none on a slanted edge."""
import math, struct
def bmp(p):
    d = open(p, 'rb').read(); w, h = struct.unpack_from('<ii', d, 18); h = -h
    return w, h, [[(d[54+4*(y*w+x)+2], d[54+4*(y*w+x)+1], d[54+4*(y*w+x)]) for x in range(w)] for y in range(h)]
WALL = (0x10, 0x20, 0x30)
Z = .75
O, P1, P2 = (0, -1), (1, -1), (1, 1)
far = lambda p: math.sqrt(p[0] ** 2 + p[1] ** 2 + Z * Z)
bad = lit = gone = 0; worst = 0.0
for name in 'clear', 'fog':
    w, h, got = bmp(f'build/t_rays/{name}.bmp')
    if (w, h) != (128, 64): print('FAIL size of', name); bad += 1
    for y in range(h):
        for x in range(w):
            e = WALL
            px, py = (x + .5) / w * 2 - 1, 1 - (y + .5) / h * 2
            if x < 64:
                if 100 >= 4 * x: e = (4 * x, 4 * y, 200)
                else: gone += 1
            else:
                b2 = (py + 1) / 2; b1 = px - b2; b0 = 1 - px      # weights of P2, P1 and O
                if abs(b1) < .02: continue                    # its slanted edge
                if b1 > 0:
                    lit += 1
                    fog = 0 if name == 'clear' else min(max(b0 * far(O) + b1 * far(P1) + b2 * far(P2) - .5, 0), 1)
                    c = [255 * (1 - fog), 255 * b0 * (1 - fog), 255 * (1 - fog)]
                    a = 128 / 255 * b0 * (1 - fog)
                    e = tuple(min(255, k + v * a) for k, v in zip(WALL, c))
            d = max(abs(a - b) for a, b in zip(got[y][x], e)); worst = max(worst, d)
            if d > 1:
                bad += 1
                if bad < 6: print('FAIL', name, x, y, got[y][x], e)
print(f'rays: {lit} pixels with a ray, {gone} dissolved, {bad} wrong, largest difference {worst:.2f} of 255')
raise SystemExit(bad > 0)
