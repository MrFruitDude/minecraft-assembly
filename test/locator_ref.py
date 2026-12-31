"""The locator bar worked out a second time from Horizon's locator_bar.rs, for test/t_locator.s.
  python3 test/locator_ref.py make     writes build/t_locator/cases.bin
  python3 test/locator_ref.py          compares build/t_locator/out.bin; deletes both when all is right
Horizon's own numbers (its unit tests) are among the cases, checked against the numbers themselves."""
import json, math, os, random, struct, sys, zipfile, zlib
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
sys.path.insert(0, 'tools/pack')
B = 'build/t_locator/'
f32 = lambda x: struct.unpack('<f', struct.pack('<f', x))[0] if abs(x) < 3.4028235e38 or x != x or math.isinf(x) else math.copysign(math.inf, x)
bits = lambda b: struct.unpack('<f', struct.pack('<I', b))[0]
RAD, DEG = f32(f32(math.pi) / 180), f32(180 / f32(math.pi))
i32 = lambda x: (x + 2**31) % 2**32 - 2**31
INF, NAN = math.inf, math.nan

# ---- the wire
def varint(v):
    v &= 0xffffffff
    o = b''
    while True:
        c = v & 127
        v >>= 7
        o += bytes([c | (128 if v else 0)])
        if not v:
            return o
text = lambda s: varint(len(s.encode())) + s.encode()

class Way:
    def __init__(s, op, who, style='minecraft:default', color=None, target=None):
        s.op, s.who, s.style, s.color, s.target = op, who, style, color, target or ('none',)
    def wire(s):
        o = varint(s.op)
        o += b'\1' + s.who.to_bytes(16, 'big') if isinstance(s.who, int) else b'\0' + text(s.who)
        o += text(s.style)
        o += b'\0' if s.color is None else b'\1' + bytes([s.color >> 16 & 255, s.color >> 8 & 255, s.color & 255])
        k = s.target[0]
        o += varint(('none', 'block', 'chunk', 'azimuth').index(k))
        return o + (struct.pack('>f', s.target[1]) if k == 'azimuth' else b''.join(varint(v) for v in s.target[1:]))
    def id(s):
        i = s.style
        return 'minecraft:' + i.lstrip(':') if ':' not in i or i[0] == ':' else i

class Ways:
    def __init__(s): s.l = []
    def apply(s, p):
        at = next((i for i, w in enumerate(s.l) if type(w.who) is type(p.who) and w.who == p.who), None)
        if p.op == 0:
            if at is not None: s.l[at] = p
            elif len(s.l) < 4096: s.l.append(p)
        elif at is None: pass
        elif p.op == 1: del s.l[at]
        elif s.l[at].target[0] == p.target[0] != 'none':
            w = s.l[at]
            s.l[at] = Way(0, w.who, w.style, w.color, p.target)

# ---- styles and pictures
class Files:
    def __init__(s):
        import export
        s.jar = zipfile.ZipFile(export.client_jar())
        s.names, s.own = set(s.jar.namelist()), {}
    def read(s, n):
        return s.own[n] if n in s.own else s.jar.read(n) if n in s.names else None

MISSING = (0, 1, ['missing'])
def style(files, name):
    ns, path = name.split(':', 1)
    raw = files.read('assets/%s/waypoint_style/%s.json' % (ns, path))
    if raw is None or '..' in name: return MISSING
    try: v = json.loads(raw)
    except ValueError: return MISSING
    if not isinstance(v, dict): return MISSING
    near, far = v.get('near_distance', 128), v.get('far_distance', 332)
    for d in near, far:
        if type(d) is not int or not 0 <= d <= 60000000: return MISSING
    sp = v.get('sprites')
    if not isinstance(sp, list) or not sp or near <= 0 or near >= far: return MISSING
    out = []
    for s in sp:
        if not isinstance(s, str): return MISSING
        a, b = s.split(':', 1) if ':' in s else ('minecraft', s)
        if not a or not b: return MISSING
        out.append('%s:hud/locator_bar_dot/%s' % (a, b))
    return near, far, out
def pick(st, d):
    near, far, l = st
    if d < near: return l[0]
    if d >= far: return l[-1]
    if len(l) == 1: return l[0]
    if len(l) == 3: return l[1]
    t = f32(f32(d - near) / f32(far - near))
    return l[1 + math.floor(f32(t * f32(len(l) - 2)))]

# ---- colours
def brightness(c, v):
    a, r, g, b = c >> 24, c >> 16 & 255, c >> 8 & 255, c & 255
    rnd = lambda x: math.floor(f32(x * 255) + 0.5)
    hi, lo = max(r, g, b), min(r, g, b)
    mk = lambda r, g, b: a << 24 | r << 16 | g << 8 | b
    sat = f32((hi - lo) / hi) if hi else 0.0
    if sat == 0: return mk(rnd(v), rnd(v), rnd(v))
    cr, cg, cb = (f32((hi - x) / (hi - lo)) for x in (r, g, b))
    h = f32(cb - cg) if r == hi else f32(f32(2 + cr) - cb) if g == hi else f32(f32(4 + cg) - cr)
    h = f32(h / 6)
    if h < 0: h = f32(h + 1)
    seg = f32(f32(h - math.floor(h)) * 6)
    off = f32(seg - math.floor(seg))
    p = rnd(f32(v * f32(1 - sat)))
    q = rnd(f32(v * f32(1 - f32(sat * off))))
    t = rnd(f32(v * f32(1 - f32(sat * f32(1 - off)))))
    f = rnd(v)
    k = int(seg)
    return c if k > 5 else mk(*[(f, t, p), (q, f, p), (p, f, t), (p, q, f), (t, p, f), (f, p, q)][k])
def hashed(who):
    if isinstance(who, int):
        x = who >> 64 ^ who & 2**64 - 1
        return x >> 32 ^ x & 0xffffffff
    h, u = 0, who.encode('utf-16-le')
    for i in range(0, len(u), 2):
        h = h * 31 + int.from_bytes(u[i:i + 2], 'little') & 0xffffffff
    return h
def tint(w): return 0xff000000 | w.color if w.color is not None else brightness(0xff000000 | hashed(w.who), f32(0.9))

# ---- Mth.atan2
ASIN = [math.asin(i / 256) for i in range(257)]
ACOS = [math.cos(a) for a in ASIN]
d2l = lambda d: struct.unpack('<q', struct.pack('<d', d))[0]
l2d = lambda l: struct.unpack('<d', struct.pack('<q', l))[0]
def atan2(y, x):
    q = x * x + y * y
    if q != q: return NAN
    ny, nx = y < 0, x < 0
    y, x = -y if ny else y, -x if nx else x
    st = y > x
    if st: x, y = y, x
    r = l2d(6910469410427058090 - (d2l(q) >> 1))
    r *= 1.5 - 0.5 * q * r * r
    x *= r; y *= r
    bias = l2d(4805340802404319232)
    yp = bias + y
    i = d2l(yp) & 0xffffffff
    s = yp - bias
    sd = y * ACOS[i] - x * s
    th = ASIN[i] + (6 + sd * sd) * sd * 0.16666666666666666
    if st: th = math.pi / 2 - th
    if nx: th = math.pi - th
    return -th if ny else th

# ---- the bar
def wrap(a):
    a = f32(math.fmod(a, 360))
    if a >= 180: a = f32(a - 360)
    if a < -180: a = f32(a + 360)
    return a
def fl(x): return math.floor(x)
class View:
    def __init__(s, w=427, h=240, me=9, epos=(.5, 64., .5), cpos=(.5, 65.62, .5), yaw=0., pitch=0., fov=70., ents=()):
        s.w, s.h, s.me, s.epos, s.cpos, s.ents = w, h, me, epos, cpos, {u: (b, e) for u, b, e in reversed(ents)}
        s.yaw, s.pitch, s.fov, s.list = f32(yaw), f32(pitch), f32(fov), ents
def centre(v): return [c + .5 for c in v]
def mid(c, y): return centre((i32(i32(c[0] * 16) + 8), y, i32(i32(c[1] * 16) + 8)))
def side(y): return -1 if y < -1 else 1 if y > 1 else 0
def draw(l, v, get):
    def far(w):
        k = w.target
        if k[0] == 'block': p = centre(k[1:])
        elif k[0] == 'chunk': p = mid(k[1:], fl(v.epos[1]))
        else: return INF
        return sum((a - b) * (a - b) for a, b in zip(p, v.epos))
    def spot(w):
        t = w.target[1:]
        if isinstance(w.who, int) and w.who in v.ents:
            b, eyes = v.ents[w.who]
            if sum(abs(p - q) for p, q in zip(b, t)) <= 3: return eyes
        return centre(t)
    def toward(p):
        x, z = -(v.cpos[2] - p[2]), v.cpos[0] - p[0]
        return wrap(f32(f32(f32(atan2(z, x)) * DEG) - v.yaw))
    yr, pr = f32(v.yaw * RAD), f32(v.pitch * RAD)
    sy, cy, sp, cp = math.sin(yr), math.cos(yr), math.sin(pr), math.cos(pr)
    fwd, up = (-sy * cp, -sp, cy * cp), (-sy * sp, cp, cy * sp)
    half = math.tan(f32(f32(v.fov / 2) * RAD))
    horizon = -INF if v.pitch <= -90 else INF if v.pitch >= 90 else math.tan(f32(v.pitch * RAD)) / half
    out, top = [], v.h - 29
    for d, w in sorted(((far(w), w) for w in l), key=lambda t: -t[0]):
        if w.who == v.me and isinstance(w.who, int): continue
        k = w.target
        a = NAN if k[0] == 'none' else wrap(f32(f32(k[1] * DEG) - v.yaw)) if k[0] == 'azimuth' else toward(spot(w) if k[0] == 'block' else mid(k[1:], 0))
        if a <= -60 or a > 60: continue
        x = math.ceil(f32((v.w - 9) / 2)) + (0 if a != a else fl(a * 173 / 2 / 60))
        out.append((x, top - 2, 9, 9, tint(w), pick(get(w.id()), f32(math.sqrt(f32(d))))))
        if k[0] == 'none': continue
        if k[0] == 'block':
            o = [p - q for p, q in zip(spot(w), v.cpos)]
            deep = fwd[0] * o[0] + fwd[1] * o[1] + fwd[2] * o[2]
            high = (up[0] * o[0] + up[1] * o[1] + up[2] * o[2]) * (1 / half)
            y = high / deep if deep else (math.copysign(INF, high) * math.copysign(1, deep) if high else NAN)
            back = deep < 0
            s = side(-y if back else y)
            if s == 0 and back: s = (y > 0) - (y < 0)
        else: s = side(horizon)
        if s: out.append((x + 1, top - 6 * s, 7, 5, 0xffffffff, 'minecraft:hud/locator_bar_arrow_' + ('up' if s > 0 else 'down')))
    return out

# ---- PNG
def png(w, h, px):
    ch = lambda t, d: struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d))
    raw = b''.join(b'\0' + px[y * w * 4:(y + 1) * w * 4] for y in range(h))
    return b'\x89PNG\r\n\x1a\n' + ch(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0)) + ch(b'IDAT', zlib.compress(raw)) + ch(b'IEND', b'')

class Rec:
    """Writes the cases and knows what has to come back."""
    def __init__(s):
        s.f, s.want, s.ways, s.files, s.last = open(B + 'cases.bin', 'wb'), [], Ways(), Files(), []
        s.styles = {}
    def pad(s, b): s.f.write(b + b'\0' * (-len(b) % 4))
    def get(s, n):
        if n not in s.styles: s.styles[n] = style(s.files, n)
        return s.styles[n]
    def packet(s, w):
        b = w.wire()
        s.f.write(struct.pack('<II', 1, len(b))); s.pad(b)
        ok = w.op in (0, 1, 2)
        if ok: s.ways.apply(w)
        s.want.append(('packet', ok, len(s.ways.l), (w.op, w.who if isinstance(w.who, int) else w.who[:20])))
    def clear(s): s.f.write(struct.pack('<I', 2)); s.ways = Ways()
    n = 0
    def view(s, v, exact=None):
        s.n += 1
        s.f.write(struct.pack('<IiiQQ6d3fI8xIxxxx', 3, v.w, v.h, v.me >> 64, v.me & 2**64 - 1, *v.epos, *v.cpos, v.yaw, v.pitch, v.fov, s.n, len(v.list)))
        for u, b, e in v.list: s.f.write(struct.pack('<QQ3i4x3d', u >> 64, u & 2**64 - 1, *b, *e))
        s.last = draw(s.ways.l, v, s.get)
        if exact is not None: assert [(d[0], d[1], d[5].split('/')[-1]) for d in s.last] == exact, (s.last, exact)
        s.want.append(('view', s.last))
    def bright(s, c, v, exact=None):
        s.f.write(struct.pack('<IIf', 4, c, v))
        r = brightness(c, f32(v))
        assert exact in (None, r), (hex(r), hex(exact))
        s.want.append(('bright', r, (hex(c), v)))
    def tick(s, xp, open_, kind, want):
        s.f.write(struct.pack('<IfII', 5, xp, open_, kind)); s.want.append(('tick', want, (xp, open_, kind)))
    def file(s, name, data):
        n = name.encode() + b'\0'
        s.f.write(struct.pack('<III', 7, len(n), len(data))); s.pad(n + data)
        s.files.own[name] = data; s.styles = {}
    def paint(s, tick):
        s.f.write(struct.pack('<IQIxxxx', 6, tick, len(s.last)))
        s.want.append(('paint', list(s.last), tick, dict(s.files.own)))

    def hud(s, flags, ride, jump, recent, picture=0):
        """ContextualBar::next, and which of its pictures are there"""
        creative, spec = flags & 2, flags & 4
        mount = ride == 3 and not spec
        xp = not creative and not spec
        if s.ways.l: bar = 4 if mount and jump > 0 else 1 if xp and recent else 2
        else: bar = 4 if mount else 1 if xp else 0
        s.f.write(struct.pack('<IIIffII', 8, 1 | flags, ride, jump, .4, 7, picture))
        s.want.append(('hud', bar | (0 if spec else 8) | (16 if xp else 0), (flags, ride, jump, recent, len(s.ways.l))))

def make():
    os.makedirs(B, exist_ok=True)
    r, R = Rec(), random.Random(142)
    # what Horizon's tests say
    T = lambda who, *t, **k: Way(0, who, target=t, **k)
    r.packet(T(1, 'block', 0, 65, 40)); r.packet(T(2, 'block', 0, 65, -40)); r.packet(T(9, 'block', 0, 65, 40))
    r.view(View(), [(209, 209, 'default_0')])
    r.clear(); r.packet(T(3, 'azimuth', f32(30 * RAD)))
    r.view(View(), [(252, 209, 'default_0' if False else 'default_3')])
    r.clear()
    r.packet(T(77, 'block', 0, 65, 140)); r.packet(T(9, 'block', 0, 65, 140)); r.packet(T(3, 'block', 0, 65, -40))
    r.view(View(me=77, epos=(.5, 64., 100.5), cpos=(.5, 65.62, 100.5)), [(209, 209, 'default_0')])
    r.clear(); r.packet(T(9, 'block', 0, 65, 40)); r.packet(T(77, 'block', 0, 65, 140))
    r.view(View(), [(209, 209, 'default_1')])
    for c, w in (0xffff0000, 0xffe60000), (0xff808080, 0xffe6e6e6): r.bright(c, .9, w)
    assert hashed(1 << 64 | 2) == 3 and hashed('ab') == 97 * 31 + 98
    d = ['default_%d' % i for i in range(4)]
    default = style(r.files, 'minecraft:default')
    for x, n in (10, 0), (128, 1), (229, 1), (230, 2), (332, 3): assert pick(default, float(x)).endswith(d[n])
    bow = style(r.files, 'minecraft:bowtie')
    for x, n in (63, 'bowtie'), (64, d[0]), (200, d[1]), (300, d[2]): assert pick(bow, float(x)).endswith(n)
    # colours: every hue, dark and bright, and by chance
    for i in range(1500): r.bright(R.choice((0xff000000, 0, 0x80000000)) | R.getrandbits(24), R.choice((.9, 1., 0., .5, R.random())))
    for c in 0, 0xffffff, 0xff00, 0xff, 0xffff00, 0xff00ff, 0xffff, 0x10000, 1: r.bright(0xff000000 | c, .9)
    # track, update, untrack; names, long ones, letters of every length
    r.clear()
    names = ['', 'a', 'Notch', 'ä', '日本語', '🐟 fish', 'x' * 32767, 'x' * 32766 + 'y']
    who = [R.getrandbits(128) for _ in range(20)] + names
    styles = ['minecraft:default', 'bowtie', ':default', 'minecraft:none', 'own:three', 'own:one', 'own:two', 'own:far', 'own:deep/er', 'own:moving', 'own:gone',
              'own:bad0', 'own:bad1', 'own:bad2', 'own:bad3', 'own:bad4', 'own:bad5', 'own:bad6', 'own:bad7', 'own:bad8', 'own:bad9', 'own:a/../three']
    J = lambda n, t: r.file('assets/own/waypoint_style/%s.json' % n, (t if isinstance(t, str) else json.dumps(t)).encode())
    J('three', {'sprites': ['default_0', 'own:blue', 'bowtie']}); J('one', {'near_distance': 1, 'far_distance': 2, 'sprites': ['own:blue']})
    J('two', {'near_distance': 5, 'sprites': ['own:blue', 'default_2']}); J('far', {'far_distance': 60000000, 'near_distance': 59999999, 'sprites': ['a', 'default_1']})
    J('deep/er', {'near_distance': 10, 'far_distance': 1000, 'sprites': ['default_%d' % (i % 4) for i in range(17)]})
    J('moving', {'sprites': ['own:moving', 'own:list', 'own:still', 'own:wide', 'own:wrong']}); J('gone', {'sprites': ['own:nowhere', 'bowtie']})
    for i, t in enumerate(['{"sprites":[]}', '{"near_distance":0,"sprites":["a"]}', '{"near_distance":-1,"sprites":["a"]}', '{"near_distance":400,"sprites":["a"]}',
                           '{"sprites":[":a"]}', '{"sprites":["ns:"]}', '{"sprites":["a"],"far_distance":60000001}', '{"sprites":["a",3]}', '{"sprites":["a"]', '{"near_distance":null,"sprites":["a"]}']):
        J('bad%d' % i, t)
    P = 'assets/own/textures/gui/sprites/hud/locator_bar_dot/%s.png'
    def pic(n, w, h, meta=None):
        r.file(P % n, png(w, h, bytes(R.getrandbits(8) for _ in range(w * h * 4))))
        if meta is not None: r.file(P % n + '.mcmeta', json.dumps(meta).encode())
    pic('blue', 9, 9); pic('moving', 9, 36, {'animation': {}}); pic('list', 8, 16, {'animation': {'frametime': 3, 'frames': [1, 0, {'index': 1, 'time': 5}, 7, {'index': 0}]}})
    pic('still', 9, 18, {'animation': {'frames': [1]}}); pic('wide', 12, 6, {'animation': {'width': 4, 'height': 3, 'frametime': 2}}); pic('wrong', 9, 18, {'animation': {'height': 5}})
    def target():
        k = R.randrange(10)
        if k < 6: return 'block', R.randrange(-400, 400), R.randrange(-64, 320), R.randrange(-400, 400)
        if k < 8: return 'chunk', R.randrange(-40, 40), R.randrange(-40, 40)
        if k < 9: return 'azimuth', f32(R.uniform(-7, 7))
        return 'none',
    def view():
        e = tuple(R.uniform(-60, 60) for _ in range(3))
        ents = []
        for w in r.ways.l:
            if isinstance(w.who, int) and w.target[0] == 'block' and R.random() < .6:
                b = tuple(c + R.randrange(-2, 3) for c in w.target[1:])
                ents.append((w.who, b, tuple(c + R.random() for c in b)))
        ents.append((R.getrandbits(128), (0, 0, 0), (0., 0., 0.)))
        return View(R.randrange(320, 1000), R.randrange(240, 600), R.choice([w.who for w in r.ways.l if isinstance(w.who, int)] + [5]), e,
                    (e[0], e[1] + 1.62, e[2]), R.choice((R.uniform(-1000, 1000), 0., 90., 180.)), R.choice((R.uniform(-90, 90), 0., 90., -90.)), R.choice((70., 30., 110., R.uniform(5, 150))), ents)
    for i in range(6000):
        r.packet(Way(R.choice((0, 0, 1, 2, 2)), R.choice(who), R.choice(styles), R.choice((None, None, R.getrandbits(24))), target()))
        if i % 3 == 0: r.view(view())
        if i % 150 == 0: r.paint(R.choice((0, 1, 9, 10, 13, 14, R.randrange(10**9))))
    # an error leaves all as it was
    bad = Way(3, 1); r.packet(bad)
    # equals keep their order; the arrows' frames
    r.clear()
    for i in range(12): r.packet(Way(0, 'n%d' % i, color=i, target=('azimuth', 0.)))
    r.packet(Way(0, 'up', color=1, target=('block', 0, 300, 20)))
    r.view(View())
    assert [d[4] & 255 for d in r.last][:12] == list(range(12))
    for t in 0, 9, 10, 13, 14, 23, 24: r.paint(t)
    # as many as there may be, and one more
    r.clear()
    for i in range(4098): r.packet(Way(0, R.getrandbits(128), 'many:s%d' % i if i % 2 else 'default', None, target()))
    r.view(view())
    for w in list(r.ways.l)[:50]: r.packet(Way(0, w.who, 'other:%d' % (w.who & 0xffff), None, w.target))
    r.view(view())
    # the experience bar's turn
    r.clear()
    t = 0; start = 0; last = 0.; seen = False
    for i in range(700):
        t += 1
        x = last if i < 5 or 250 < i < 400 or R.random() < .97 else f32(R.random())
        o, k = (1, R.choice((10, 11, 12))) if 480 < i < 490 else (0, 11)
        if x != last:
            last = x
            if seen: start = t
            seen = True
        if o and k in (10, 11): start = t
        r.tick(x, o, k, 2 if start and start + 100 > t else 0)
    # which bar stands there
    r.tick(.4, 0, 0, 2 if start and start + 99 > t else 0); t += 1
    if last != f32(.4): start = t
    r.want[-1] = ('tick', 2 if start and start + 100 > t else 0, 'before the bars')
    for places in 0, 1:
        if places: r.packet(Way(0, 'x', target=('azimuth', 0.)))
        for old in 0, 1:
            if places == 0 and old == 0:                # wait until the experience is old
                for _ in range(101): t += 1; r.tick(.4, 0, 0, 2 if start + 100 > t else 0)
            for k in range(3 * 3 * 2):
                r.hud((0, 2, 4)[k % 3], (0, 1, 3)[k // 3 % 3], (0., .5)[k // 9], old)
            if old == 0: t += 1; r.tick(.4, 1, 11, 2 | places); start = t       # an enchanting table makes it new
            else:
                for _ in range(100): t += 1; r.tick(.4, 0, 0, (2 if start + 100 > t else 0) | places)
    for i in range(9): r.packet(Way(0, 'n%d' % i, color=None, target=('block', -160 + 40 * i, 200 if i % 3 == 0 else -150 if i % 3 == 1 else 10, 100 + 40 * i)))
    r.hud(0, 0, 0., 0, 1)
    r.f.close()
    import pickle
    pickle.dump(r.want, open(B + 'want.pickle', 'wb'))
    print('%d cases' % len(r.want))

def compare():
    import pickle
    want, o, at = pickle.load(open(B + 'want.pickle', 'rb')), open(B + 'out.bin', 'rb').read(), 0
    files, bad, n = Files(), 0, {}
    def u(fmt):
        nonlocal at
        r = struct.unpack_from('<' + fmt, o, at); at += struct.calcsize('<' + fmt)
        return r
    def fail(*a):
        nonlocal bad
        bad += 1
        if bad < 12: print('FAIL', *(str(x)[:700] for x in a))
    seen, frames = {}, set()
    from_png = {}
    def pixels(name, tick, own):
        """(w, h, bytes) of what stands on the screen: Horizon's SpriteFrames"""
        if name == 'missing': return miss
        ns, p = name.split(':', 1)
        files.own = own
        f = 'assets/%s/textures/gui/sprites/%s.png' % (ns, p)
        raw = files.read(f)
        if raw is None: return miss
        if raw not in from_png: from_png[raw] = decode(raw)
        w, h, px = from_png[raw]
        m = files.read(f + '.mcmeta')
        a = m and json.loads(m).get('animation')
        if a is None: return w, h, px
        fw, fh = a.get('width'), a.get('height')
        fw, fh = (min(w, h),) * 2 if not fw and not fh else (fw or w, fh or h)
        if w % fw or h % fh: return w, h, px
        ft, cols = a.get('frametime', 1), w // fw
        tot = cols * (h // fh)
        seq = [(f['index'], f.get('time', ft)) if isinstance(f, dict) else (f, ft) for f in a['frames']] if 'frames' in a else [(i, ft) for i in range(tot)]
        seq = [s for s in seq if s[0] < tot]
        if len(seq) < 2: return w, h, px
        t = tick % sum(s[1] for s in seq)
        for i, d in seq:
            if t < d: break
            t -= d
        frames.add((name, i))
        x, y = i % cols * fw, i // cols * fh
        return fw, fh, b''.join(px[((y + j) * w + x) * 4:((y + j) * w + x + fw) * 4] for j in range(fh))
    miss = 16, 16, b''.join(struct.pack('<I', 0xfff800f8 if (x ^ y) & 8 else 0xff000000) for y in range(16) for x in range(16))
    for k, w in enumerate(want):
        n[w[0]] = n.get(w[0], 0) + 1
        if w[0] == 'packet':
            got, c = u('ii')
            if (got >= 0) != w[1] or c != w[2]: fail(k, w, got, c)
        elif w[0] in ('bright', 'tick', 'hud'):
            g, = u('I')
            if g != w[1]: fail(k, w, hex(g))
        elif w[0] == 'view':
            c, = u('I'); g = []
            for _ in range(c):
                x = u('4iI'); l, = u('I'); g.append(x + (o[at:at + l].decode(),)); at += l
            n['dots and arrows'] = n.get('dots and arrows', 0) + c
            for d in g: seen[d[5]] = seen.get(d[5], 0) + 1
            if g != w[1]:
                i = next((i for i in range(min(len(g), len(w[1]))) if g[i] != w[1][i]), min(len(g), len(w[1])))
                fail(k, 'view', len(g), len(w[1]), 'first at', i, g[i:i + 1], w[1][i:i + 1])
        else:
            c, = u('I'); l = [d for d in w[1] if d[4] >> 24]
            if c != len(l): fail(k, 'paint', c, len(l))
            for i in range(c):
                q = [u('4fII') for _ in range(4)]; fw, fh = u('2i')
                px = o[at:at + fw * fh * 4]; at += fw * fh * 4
                xs, ys = [v[0] for v in q], [v[1] for v in q]
                n['pictures'] = n.get('pictures', 0) + 1
                if i >= len(l): continue
                x, y, a, b, c4, name = l[i]
                e = pixels(name, w[2], w[3])
                abgr = c4 & 0xff00ff00 | c4 >> 16 & 255 | (c4 & 255) << 16
                at_ = (min(xs) / 2, min(ys) / 2, max(xs) / 2, max(ys) / 2)
                if at_ != (x, y, x + a, y + b) or q[0][4] != abgr or (fw, fh, px) != e: fail(k, 'picture', w[2], l[i], at_, hex(q[0][4]), fw, fh, e[:2], px == e[2])
    if at != len(o): fail('bytes left', len(o) - at)
    print(', '.join('%d %s' % (v, k) for k, v in n.items()) + '; %d kinds of picture, %d animation frames, %d failed' % (len(seen), len(frames), bad))
    if bad: sys.exit(1)
    for f in 'cases.bin', 'out.bin', 'want.pickle': os.remove(B + f)

def decode(raw):
    """RGBA of a PNG of 8 bits or less"""
    at, d, pal, tr = 8, b'', b'', b''
    while at < len(raw):
        l, t = struct.unpack_from('>I4s', raw, at); b = raw[at + 8:at + 8 + l]; at += 12 + l
        if t == b'IHDR': w, h, bd, ct = struct.unpack_from('>IIBB', b)
        elif t == b'IDAT': d += b
        elif t == b'PLTE': pal = b
        elif t == b'tRNS': tr = b
    d, ch = zlib.decompress(d), {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[ct]
    bpp, row, prev, out = max(1, ch * bd // 8), (w * ch * bd + 7) // 8, None, b''
    prev = bytearray(row)
    for y in range(h):
        f, l = d[y * (row + 1)], bytearray(d[y * (row + 1) + 1:(y + 1) * (row + 1)])
        for i in range(row):
            a, b, c = l[i - bpp] if i >= bpp else 0, prev[i], prev[i - bpp] if i >= bpp else 0
            p = a + b - c
            l[i] = l[i] + (0, a, b, (a + b) // 2, min((abs(p - a), 0, a), (abs(p - b), 1, b), (abs(p - c), 2, c))[2])[f] & 255
        prev = l
        for x in range(w):
            v = [l[x * ch + k] for k in range(ch)] if bd == 8 else [l[x * bd // 8] >> (8 - bd - x * bd % 8) & (1 << bd) - 1]
            if ct == 3: i = v[0]; out += pal[i * 3:i * 3 + 3] + (tr[i:i + 1] or b'\xff')
            elif ct == 6: out += bytes(v)
            elif ct == 2: out += bytes(v) + b'\xff'
            else: g = v[0] if bd == 8 else v[0] * 255 // ((1 << bd) - 1); out += bytes((g, g, g, v[1] if ct == 4 else 0 if tr and tr[-1] == v[0] else 255))
    return w, h, out

make() if sys.argv[1:] == ['make'] else compare()
