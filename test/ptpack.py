"""Odd resource packs for test/t_ptpack.s, below build/t_ptpack/pk/<n>: everything is made up here.
 0 pictures and lists of ordinary shape, four times as large   1 more large pictures than any texture holds
 2 broken and strange files   3 a list of thousands, 1,200 different pictures"""
import os, random, re, struct, sys, zlib
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = ROOT + "/build/t_ptpack/pk/"
TYPES = [m[1] for m in re.findall(r"^TY (\w+), (\w+), k_", open(ROOT + "/src/particle.s").read(), re.M)]
rnd = random.Random(4)


def png(w, h, kind=6):
    n = {6: 4, 2: 3, 0: 1}[kind]
    row = b"\0" + bytes([rnd.randrange(256) for _ in range(n)]) * w
    part = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    return (b"\x89PNG\r\n\x1a\n" + part(b"IHDR", struct.pack(">2I5B", w, h, 8, kind, 0, 0, 0)) +
            part(b"IDAT", zlib.compress(row * h, 9)) + part(b"IEND", b""))


def put(n, name, data):
    p = "%s%d/assets/minecraft/%s" % (OUT, n, name)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    open(p, "wb").write(data)


def lst(n, ty, names):
    put(n, "particles/%s.json" % ty, ('{"textures":[%s]}' % ",".join('"%s"' % k for k in names)).encode())


def check():
    """what the client made of them: every picture whole and in its own place, and which are left out"""
    import io, json
    import numpy as np
    from PIL import Image
    data, off, bad = open(ROOT + "/build/t_ptpack/out.bin", "rb").read(), 0, 0
    for n in range(4):
        w, h, npic, quads = struct.unpack_from("<4I", data, off)
        rec = np.frombuffer(data, "<u2", 768 * 8, off + 16).reshape(768, 8)
        off += 16 + 768 * 16
        pix = np.frombuffer(data, np.uint8, w * h * 4, off).reshape(h, w, 4)
        off += w * h * 4
        names, room = [], 4096                      # in the order they are met
        for ty in TYPES:
            f = "%s%d/assets/minecraft/particles/%s.json" % (OUT, n, ty)
            try:
                l = json.loads(open(f, "rb").read())["textures"]
                l = [k for k in l if isinstance(k, str) and 0 < len(k) < 128] if isinstance(l, list) else []
            except (ValueError, TypeError, KeyError, UnicodeDecodeError):
                l = []
            for k in l:
                k = k.split(":")[-1]
                if room and (k in names or len(names) < 768):
                    room -= 1
                    names += [k] * (k not in names)
        if n == 2:                                  # a list cut off in the middle counts as far as it goes: only the two
            sizes = {tuple(r[2:4]): r for r in rec[:npic].tolist()}         # pictures of use count, found by their size
            print("pack 2: %d pictures, only %s in the atlas" % (npic, sorted(k for k in sizes if k[0])))
            for size in ((2047, 1), (1, 1)):
                x, y = sizes.get(size, (0, 0))[:2]
                f = "%s2/assets/minecraft/textures/particle/%s.png" % (OUT, {1: "a4", 2047: "a6"}[size[0]])
                if size not in sizes or not (pix[y:y + 1, x:x + size[0]] == np.asarray(Image.open(f).convert("RGBA"))).all():
                    bad += 1
                    print("pack 2: the picture %s is not there" % (size,))
            continue
        used = np.zeros((h, w), bool)
        out = 0
        if npic != len(names):
            bad += 1
            print("pack %d has %d pictures, expected %d" % (n, npic, len(names)))
        for k, r in zip(names, rec):
            x, y, a, b, fr = (int(v) for v in r[:5])
            try:
                im = np.asarray(Image.open(io.BytesIO(open("%s%d/assets/minecraft/textures/particle/%s.png" % (OUT, n, k), "rb").read())).convert("RGBA"))
            except Exception:
                im = None
            if a == 0:
                out += 1
                fits = im is not None and im.shape[1] < 2048 and im.shape[0] <= 512
                if fits and n != 1:
                    bad += 1
                    print("pack %d: %s %s is left out" % (n, k, im.shape))
                continue
            if im is None:
                bad += 1
                print("pack %d: %s was read, Pillow refuses it" % (n, k))
                continue
            for i in range(fr):
                x0 = x + i * (a + 1)
                box = np.s_[y:y + b, x0:x0 + a]
                if y + b > h or x0 + a > w or used[box].any() or not (pix[box] == im[i * b:(i + 1) * b]).all():
                    bad += 1
                    print("pack %d: %s is wrong in the atlas" % (n, k))
                    break
                used[box] = True
        print("pack %d: %d pictures, %d left out, atlas %d x %d, %d quads" % (n, npic, out, w, h, quads))
    if not bad: os.remove(ROOT + "/build/t_ptpack/out.bin")
    sys.exit("%d wrong" % bad if bad else 0)


if sys.argv[1:] == ["check"]:
    check()
for i, ty in enumerate(TYPES):
    k = 1 + i % 5
    lst(0, ty, ["minecraft:own_%d_%d" % (i, j) for j in range(k)])
    for j in range(k):
        put(0, "textures/particle/own_%d_%d.png" % (i, j), png(32, 32 * (1 + 15 * (i % 9 == 0)), rnd.choice((6, 2, 0))))
    lst(1, ty, ["big_%d_%d" % (i, j) for j in range(6)])
    for j in range(6):
        put(1, "textures/particle/big_%d_%d.png" % (i, j), png(511 - (i + j) % 7, 512 - i % 3))
    names = ["a%d" % rnd.randrange(12) for _ in range(rnd.randrange(0, 6))] + ["missing_%d" % i, "x" * 126, "x" * 300, "../../x", ""]
    rnd.shuffle(names)
    lst(2, ty, names)
    if i % 4 == 0:
        put(2, "particles/%s.json" % ty, rnd.choice((b"", b"{", b"[]", b'{"textures":{}}', b'{"textures":[1,null,[]]}', b'{"textures":"a1"}',
                                                     b'{"textures":[]}', b'\xff\xfe\0', b'{"textures":["a1","a2"')))
    lst(3, ty, ["many_%d" % rnd.randrange(1200) for _ in range(3000 if i == 3 else 12)])
a = png(16, 16)
for i, d in enumerate((b"", a[:40], a[:-20], a[:60] + b"\0" * 20 + a[80:], png(1, 1), png(1, 4096), png(2047, 1), png(2048, 3), png(3000, 2),
                       png(4, 4097), png(7, 600), png(1023, 1023))):
    put(2, "textures/particle/a%d.png" % i, d)
for i in range(1200):
    put(3, "textures/particle/many_%d.png" % i, png(rnd.randrange(1, 40), rnd.randrange(1, 40)))
