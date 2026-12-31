"""Pictures for test/t_entreload.s (`make`), and afterwards what it must have sent to the GPU (`check`): each new texel is the
mean of the ones it covers, colours weighted by alpha, alpha kept hard when it was. Made up pictures, nothing of the game's."""
import os, random, struct, sys, zlib
D = 'build/t_entreload/'
SIZES = {1: (1, 1), 2: (128, 128), 3: (100, 37), 4: (1024, 1024), 5: (64, 2048), 6: (2048, 64), 7: (96, 96)}
def picture(k):
    r = random.Random(k); w, h = SIZES[k]; soft = k in (3, 7)
    return [[(r.randrange(256), r.randrange(256), r.randrange(256), r.randrange(256) if soft else r.choice((0, 255, 255)))
             for _ in range(w)] for _ in range(h)]
def chunk(t, d): return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d))
def shrunk(p, w2, h2):
    h, w = len(p), len(p[0]); hard = all(c[3] in (0, 255) for row in p for c in row); out = []
    for y in range(h2):
        a, b = y*h//h2, (y+1)*h//h2
        for x in range(w2):
            c, d = x*w//w2, (x+1)*w//w2
            t = [p[j][i] for j in range(a, max(b, a+1)) for i in range(c, max(d, c+1))]
            s = sum(v[3] for v in t); m = s / len(t)
            col = [sum(v[k]*v[3] for v in t)/s if s else sum(v[k] for v in t)/len(t) for k in range(3)]
            out.append((*col, (255 if m >= 127.5 else 0) if hard else m))
    return out
if sys.argv[1] == 'make':
    os.makedirs(D, exist_ok=True)
    for k, (w, h) in SIZES.items():
        raw = b''.join(b'\0' + b''.join(bytes(c) for c in row) for row in picture(k))
        open(D + f'{k}.png', 'wb').write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0))
                                         + chunk(b'IDAT', zlib.compress(raw, 1)) + chunk(b'IEND', b''))
    sys.exit()
bad = 0
for k in SIZES:
    d = open(D + f'{k}.bin', 'rb').read(); at = 0; seen = set(); n = 0; sizes = {}; worst = 0; src = picture(k)
    while at < len(d):
        page, x, y, w, h = struct.unpack_from('<5I', d, at); at += 20; n += 1
        cells = {(page, i, j) for i in range(x//64, (x+w+63)//64) for j in range(y//64, (y+h+63)//64)}
        if cells & seen or page > 1 or x + w > 2048 or y + h > 2048: print('FAIL', k, 'place of', n, page, x, y, w, h); bad += 1
        seen |= cells
        if n <= 2 and ((page, x, y, w, h) != (0, 128*(n-1), 0, 128, 128)): print('FAIL', k, 'glint', page, x, y, w, h); bad += 1
        if (w, h) not in sizes:
            e = shrunk(src, w, h)
            for i, v in enumerate(e):
                g = d[at+4*i:at+4*i+4]
                if v[3] == 0 and g[3] == 0: continue
                worst = max(worst, max(abs(g[c] - v[c]) for c in range(4)))
        sizes[(w, h)] = sizes.get((w, h), 0) + 1
        at += w*h*4
    if worst > .51: print('FAIL', k, 'a texel is off by', worst); bad += 1
    print(SIZES[k], n, 'pictures,', len(seen), 'cells,', sizes, 'largest difference %.2f' % worst)
print('reload:', bad, 'wrong'); sys.exit(bad > 0)
