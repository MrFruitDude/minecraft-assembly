# Reference for test/t_lightning.s, written from Horizon's gfx/lightning.rs (geometry) and
# game/entities/lightning.rs (tick_one_bolt, bolt_fire). Writes build/t_lightning/ref.bin.
#   uv run --no-project --with numpy python3 test/lightning_ref.py
import os, random, struct
import numpy as np
F = np.float32
M48 = (1 << 48) - 1
class Legacy:                                           # LegacyRandom
    def __init__(s, seed): s.s = (seed ^ 0x5DEECE66D) & M48
    def next(s, bits):
        s.s = (s.s * 0x5DEECE66D + 11) & M48
        v = s.s >> (48 - bits)
        return v - (1 << bits) if bits == 32 and v >> 31 else v
    def bound(s, n):
        if n & (n - 1) == 0: return (n * s.next(31)) >> 31
        while True:
            u = s.next(31); r = u % n
            if u - r + n - 1 < 1 << 31: return r
    def long(s):
        v = ((s.next(32) << 32) + s.next(32)) & (1 << 64) - 1
        return v - (1 << 64) if v >> 63 else v
    def float(s): return s.next(24)

def geometry(seed):
    out, r = [], Legacy(seed)
    xs, zs, xo, zo = [F(0)] * 8, [F(0)] * 8, F(0), F(0)
    for i in range(7, -1, -1):
        xs[i], zs[i] = xo, zo
        xo = F(xo + F(r.bound(11) - 5)); zo = F(zo + F(r.bound(11) - 5))
    for layer in range(4):
        r = Legacy(seed)
        for branch in range(3):
            trunk = branch == 0
            start = 7 - branch
            end = 0 if trunk else start - 2
            sx, sz = F(xs[start] - xo), F(zs[start] - zo)
            for seg in range(start, end - 1, -1):
                ex, ez = sx, sz
                spread = 11 if trunk else 31
                sx = F(sx + F(r.bound(spread) - spread // 2)); sz = F(sz + F(r.bound(spread) - spread // 2))
                top = bottom = F(F(.1) + F(F(layer) * F(.2)))
                if trunk:
                    top = F(top * F(F(F(seg) * F(.1)) + F(1)))
                    bottom = F(bottom * F(F(F(F(seg) - F(1)) * F(.1)) + F(1)))
                y = F(seg * 16)
                for rx, rz, lx, lz in ((-1, -1, 1, -1), (1, -1, 1, 1), (1, 1, -1, 1), (-1, 1, -1, -1)):
                    out += [(sx + F(rx) * bottom, y, sz + F(rz) * bottom), (ex + F(rx) * top, y + F(16), ez + F(rz) * top),
                            (ex + F(lx) * top, y + F(16), ez + F(lz) * top), (sx + F(lx) * bottom, y, sz + F(lz) * bottom)]
    return np.array(out, F)

def trace(rng_seed, visual, difficulty):                # on a flat stone floor, the bolt at the middle of block 0 64 0
    r, ticks, fires, burning = Legacy(rng_seed), [], 0, []
    seed = r.long(); flashes = r.bound(3) + 1; life = 2
    def fire(extra):
        spots = [(0, 64, 0)] + [tuple(b + r.bound(3) - 1 for b in (0, 64, 0)) for _ in range(extra)]
        n = 0
        for p in spots:                                 # air, and a sturdy top below: only right on the floor
            if p[1] == 64 and p not in burning: burning.append(p); n += 1
        return n
    while True:
        flash = 0
        if life == 2:
            r.float(); r.float()
            if not visual and difficulty >= 2: fires += fire(4)
        life -= 1
        if life < 0:
            if flashes == 0: break
            if life < -r.bound(10):
                flashes -= 1; life = 1; seed = r.long()
                if not visual: fires += fire(0)
        if life >= 0: flash = 2
        ticks.append((life, flashes, seed, fires, flash))
    return ticks, burning

os.makedirs('build/t_lightning', exist_ok=True)
random.seed(5)
seeds = [0, 1, -1, 42, 1 << 63 - 1, -(1 << 63)] + [random.randrange(-(1 << 63), 1 << 63) for _ in range(58)]
runs = [(random.randrange(1 << 48), v, d) for v in (0, 1) for d in (1, 2, 3) for _ in range(60)]
with open('build/t_lightning/ref.bin', 'wb') as f:
    f.write(struct.pack('<II', len(seeds), len(runs)))
    for s in seeds:
        g = geometry(s); assert g.shape == (896, 3)
        f.write(struct.pack('<q', s) + g.tobytes())
    n = 0
    for s, v, d in runs:
        t, b = trace(s, v, d); n += len(t)
        f.write(struct.pack('<qIIII', s, v, d, len(t), len(b)))
        for life, flashes, seed, fires, flash in t: f.write(struct.pack('<iiqII', life, flashes, seed, fires, flash))
        for p in b: f.write(struct.pack('<iii', *p))
        if len(b) & 1: f.write(bytes(4))
print(len(seeds), 'shapes,', len(runs), 'bolts,', n, 'ticks')
