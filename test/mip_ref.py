#!/usr/bin/env python3
"""Checks src/mip.s _mip_chain against the rules of the game's MipmapGenerator, worked out here a second time
(reference/horizon crates/horizon-client-render/src/mipmap.rs), on pictures made up here.
    python3 -I test/mip_ref.py [seed]"""
import math, os, random, struct, subprocess, sys
from collections import deque

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
_f = struct.Struct("f")
def f(x): return _f.unpack(_f.pack(x))[0]          # an f32; a double result rounded once more is exact
def rnd(x): return math.floor(x + 0.5)

LIN = []
for i in range(256):
    x = f(i / 255.0)
    y = f(((x + 0.055) / 1.055) ** 2.4) if x >= f(0.04045) else f(x / f(12.92))
    LIN.append(rnd(f(y * 1023.0)))
SRGB = []
for i in range(1024):
    x = f(i / 1023.0)
    y = f(1.055 * x ** 0.4166666666666667 - 0.055) if x >= f(0.0031308) else f(f(12.92) * x)
    SRGB.append(rnd(f(y * 255.0)))

def coverage(px, w, ref, scale):
    if w == 1: return math.nan
    a = [min(max(f(f(p[3] / 255.0) * scale), 0.0), 1.0) for p in px]
    n = 0
    for y in range(w - 1):
        for x in range(w - 1):
            c = (a[y*w+x], a[y*w+x+1], a[y*w+w+x], a[y*w+w+x+1])
            if min(c) > ref: n += 16; continue
            if max(c) <= ref: continue
            for sy in range(4):
                fy = (sy + 0.5) / 4
                for sx in range(4):
                    fx = (sx + 0.5) / 4
                    v = f(f(c[0]*(1-fx))*(1-fy))
                    v = f(v + f(f(c[1]*fx)*(1-fy)))
                    v = f(v + f(f(c[2]*(1-fx))*fy))
                    v = f(v + f(f(c[3]*fx)*fy))
                    n += v > ref
    return f((n / 16) / ((w-1)*(w-1)))

def to_coverage(px, w, want, ref, bias):
    lo, hi, scale, best, err = 0.0, 4.0, 1.0, 1.0, math.inf
    for _ in range(5):
        now = coverage(px, w, ref, scale)
        e = abs(f(now - want))
        if e < err: err, best = e, scale
        if now < want: lo = scale
        elif now > want: hi = scale
        else: break
        scale = f(f(lo + hi) * 0.5)
    for p in px:
        a = f(f(f(f(p[3] / 255.0) * best) + bias) + f(0.025))
        p[3] = int(f(min(max(a, 0.0), 1.0) * 255.0))

def solidify(px, w):
    near, seen, q = [[0, 0, 0]] * len(px), [False] * len(px), deque()
    for x in range(w):
        for y in range(w):
            i = x + y*w
            if px[i][3]: near[i], seen[i] = px[i][:3], True; q.append(i)
    while q:
        i = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            x, y = i % w + dx, i // w + dy
            if 0 <= x < w and 0 <= y < w and not seen[x + y*w]:
                seen[x + y*w], near[x + y*w] = True, near[i]
                q.append(x + y*w)
    for i, p in enumerate(px):
        if p[3] == 0: p[:3] = near[i]

def dark(px, w):
    best, low = [255]*4, 10**9
    for x in range(w):
        for y in range(w):
            p = px[x + y*w]
            if p[3] and sum(p[:3]) < low: low, best = sum(p[:3]), list(p)
    for p in px:
        if p[3] == 0: p[:3] = [3*c // 4 for c in best[:3]]

def native(px, w, strat, bias, holes, item):
    if strat == 0: strat = 2 if holes else 1
    if not item:
        if strat in (2, 3): solidify(px, w)
        if strat == 4: dark(px, w)
    ref = f(0.3) if strat == 3 else 0.5
    want = coverage(px, w, ref, 1.0) if strat >= 2 else 0
    out = [(w, px)]
    while w > 1:
        last, h = out[-1][1], w // 2
        new = []
        for y in range(h):
            for x in range(h):
                c = [last[2*y*w + 2*x], last[2*y*w + 2*x+1], last[(2*y+1)*w + 2*x], last[(2*y+1)*w + 2*x+1]]
                if strat == 4:
                    t = [0.0]*4
                    for p in c:
                        if p[3]:
                            for k in range(4): t[k] = f(t[k] + f(LIN[p[k]] / 1023.0))
                    new.append([SRGB[math.floor(f(f(v / 4) * 1023.0))] for v in t])
                else:
                    new.append([SRGB[sum(LIN[p[k]] for p in c) // 4] for k in range(3)] + [sum(p[3] for p in c) // 4])
        w = h
        if strat >= 2: to_coverage(new, w, want, ref, bias)
        out.append((w, new))
    return out

def chain(px, w, nat, strat, bias, flags):
    def big(img, a, b): return [list(img[(y*a//b)*a + x*a//b]) for y in range(b) for x in range(b)]
    holes, item = flags & 1, flags & 2
    if nat and nat & (nat-1) == 0 and nat < w:
        small = [list(px[(y*w//nat)*w + x*w//nat]) for y in range(nat) for x in range(nat)]
        mips = native(small, nat, strat, bias, holes, item)
        out, s = [], w
        while s > nat: out.append((s, big(mips[0][1], nat, s))); s //= 2
        return out + mips
    return native([list(p) for p in px], w, strat, bias, holes, item)

def main():
    seed = int(sys.argv[1]) if len(sys.argv) > 1 else 1
    r = random.Random(seed)
    cases, data = [], b""
    for i in range(150):
        w = r.choice((1, 2, 4, 8, 16, 16, 32)) if i else 64
        nat = r.choice((0, w, w, max(1, w // 2), max(1, w // 4), 3))
        kind = r.randrange(6)
        def alpha():
            if kind == 0: return 255
            if kind == 1: return r.choice((0, 255))
            if kind == 2: return r.randrange(256)
            if kind == 3: return 255 if r.random() < 0.05 else 0
            if kind == 4: return 0
            return r.choice((0, 128, 255, 255))
        px = [[r.randrange(256), r.randrange(256), r.randrange(256), alpha()] for _ in range(w*w)]
        strat, bias = r.randrange(5), f(r.choice((0, 0, 0, 0.1, -0.2, 0.35)))
        flags = int(any(p[3] == 0 for p in px)) | r.choice((0, 0, 2))
        cases.append((px, w, nat, strat, bias, flags))
        data += struct.pack("<IIIfI", w, nat, strat, bias, flags) + b"".join(bytes(p) for p in px)
    exe = os.path.join(ROOT, "build/t_mip/run")
    out = subprocess.run([exe, "-"], input=data + bytes(4), stdout=subprocess.PIPE, check=True).stdout
    at = bad = 0
    for n, c in enumerate(cases):
        for w, img in chain(*c):
            want = b"".join(bytes(p) for p in img)
            got = out[at:at+len(want)]
            at += len(want)
            if got != want:
                bad += 1
                d = next(i for i in range(len(want)) if got[i:i+1] != want[i:i+1])
                print("case", n, c[1:], "level", w, "first difference at byte", d, got[d:d+4].hex(), want[d:d+4].hex())
                break
    if at != len(out): bad += 1; print("length", len(out), "instead of", at)
    print("mips: %d pictures, %d failures" % (len(cases), bad))
    return bad != 0
sys.exit(main())
