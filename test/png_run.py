#!/usr/bin/env python3
"""_png_decode of src/assets.s: every colour type and depth, interlaced and not, wrong checksums, damaged files. All
pictures are made here.    python3 -I test/png_run.py [damaged pictures]; with GUARD=1 every byte too far is a crash"""
import os, random, struct, subprocess, sys, zlib
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PASSES = [(0,0,8,8),(4,0,8,8),(0,4,4,8),(2,0,4,4),(0,2,2,4),(1,0,2,2),(0,1,1,2)]
r = random.Random(5)
CH = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}
def chunk(k, d, bad=0): return struct.pack('>I', len(d)) + k + d + struct.pack('>I', zlib.crc32(k + d) ^ bad)
def paeth(a, b, c):
    p = a + b - c; q = [abs(p-a), abs(p-b), abs(p-c)]
    return (a, b, c)[q.index(min(q))]
def rows(img, w, h, t, d):              # filtered rows of samples
    bpp = max(1, CH[t]*d//8); out = b''; up = None
    for y in range(h):
        bits = 0; n = 0
        for x in range(w):
            for v in img[y][x]: bits = bits << d | v; n += d
        pad = -n % 8
        row = (bits << pad).to_bytes((n+pad)//8, 'big')
        up = up or bytes(len(row))
        f = r.randrange(5)
        o = bytearray([f])
        for i, v in enumerate(row):
            a = row[i-bpp] if i >= bpp else 0; b = up[i]; c = up[i-bpp] if i >= bpp else 0
            o.append((v - (0, a, b, (a+b)//2, paeth(a, b, c))[f]) & 255)
        out += bytes(o); up = row
    return out
def make(w, h, t, d, lace, bad=0, badz=0, trns=False):
    top = (1 << d) - 1
    pal = [tuple(r.randrange(256) for _ in range(3)) for _ in range(min(256, top+1))]
    img = [[[r.choice((0, top, r.randrange(top+1))) for _ in range(CH[t])] for _ in range(w)] for _ in range(h)]
    raw = b''
    if lace:
        for x0, y0, dx, dy in PASSES:
            part = [[img[y][x] for x in range(x0, w, dx)] for y in range(y0, h, dy)]
            if part and part[0]: raw += rows(part, len(part[0]), len(part), t, d)
    else: raw = rows(img, w, h, t, d)
    z = zlib.compress(raw)
    if badz: z = z[:-1] + bytes([z[-1] ^ 1])
    key = None; f = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, d, t, 0, 0, lace), bad)
    al = [255]*256
    if t == 3: f += chunk(b'PLTE', b''.join(bytes(p) for p in pal))
    if trns and t == 3: al[:len(pal)] = [r.randrange(256) for _ in pal]; f += chunk(b'tRNS', bytes(al[:len(pal)]))
    if trns and t in (0, 2): key = img[0][0]; f += chunk(b'tRNS', b''.join(struct.pack('>H', v) for v in key))
    cut = r.randrange(len(z)+1)
    f += chunk(b'IDAT', z[:cut]) + chunk(b'IDAT', z[cut:]) + chunk(b'IEND', b'')
    want = bytearray()
    s = lambda v: v >> 8 if d == 16 else v*255//top
    for y in range(h):
        for x in range(w):
            p = img[y][x]
            if t == 3: want += bytes(pal[p[0]] + (al[p[0]],))
            elif t in (0, 4): want += bytes([s(p[0])]*3 + [s(p[1]) if t == 4 else 0 if p == key else 255])
            else: want += bytes([s(v) for v in p[:3]] + [s(p[3]) if t == 6 else 0 if p == key else 255])
    return f, struct.pack('<II', w, h) + bytes(want)
def main():
    subprocess.run(['tools/t.sh', 'assets', 'textures', 'font', 'rng'], cwd=ROOT, env={**os.environ, 'TN': 'pngx'}, stdin=subprocess.DEVNULL, check=True, stdout=subprocess.DEVNULL)
    cases = []
    for t, ds in ((0, (1, 2, 4, 8, 16)), (2, (8, 16)), (3, (1, 2, 4, 8)), (4, (8, 16)), (6, (8, 16))):
        for d in ds:
            for lace in (0, 1):
                for w, h in ((1, 1), (2, 3), (5, 5), (8, 8), (9, 17), (16, 16), (33, 7)):
                    for trns in (0, 1): cases.append((0, *make(w, h, t, d, lace, trns=trns)))
    no = bytes(8)
    for lace in (0, 1):
        for kw in ({'bad': 1}, {'badz': 1}):
            f, want = make(16, 16, 6, 8, lace, **kw)
            cases += [(0, f, no), (1, f, want)]
    f, want = make(1, 5000, 0, 8, 0)
    cases += [(0, f, no), (1, f, want)]
    rounds = int(sys.argv[1]) if len(sys.argv) > 1 else 2000
    for i in range(rounds):              # any answer will do, but no crash
        f = bytearray(make(r.randrange(1, 20), r.randrange(1, 20), *r.choice(((0, 1), (3, 4), (6, 8), (2, 16))), r.randrange(2))[0])
        for _ in range(r.randrange(1, 4)): f[r.randrange(8, len(f))] = r.randrange(256)
        if r.random() < .3: f = f[:r.randrange(1, len(f))]
        cases.append((1, bytes(f), None))
    data = b''.join(struct.pack('<II', len(f), lax) + f for lax, f, _ in cases) + bytes(8)
    out = subprocess.run([os.path.join(ROOT, 'build/t_pngx/run')], input=data, stdout=subprocess.PIPE, check=True,
                         env={**os.environ, **({'DYLD_INSERT_LIBRARIES': '/usr/lib/libgmalloc.dylib'} if 'GUARD' in os.environ else {})}).stdout
    at = bad = 0
    for i, (_, _, want) in enumerate(cases):
        w, h = struct.unpack_from('<II', out, at)
        got = out[at:at+8+w*h*4]; at += len(got)
        if want is not None and got != want: bad += 1; print('case', i, 'size', w, h)
    bad += at != len(out)
    print('png: %d pictures, %d failures' % (len(cases), bad))
    return bad != 0
sys.exit(main())
