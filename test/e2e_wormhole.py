"""Portals as wormholes in the real test build: switched off it is the game without the mod; switched on a sphere stands where the portal was, the
blocks are as before and nothing else is saved.
usage: E2E_BIN=<test build> BASE_BIN=<the same without the mod> e2e_wormhole.py OUTDIR [PART...]     exit 0 when every check passed
Without PART: the world is made, then all parts run, three games at once and the two with distant terrain after them. Each part is a program of
its own, a minute or less. With PART: only those, in the world that is there; `start` makes only the world. Leaves the pictures in OUTDIR/pictures/PART/VIEW.png.
  base1 base2 off on   one script, tick for tick: without the mod twice, switched off, switched on. Compared at the end
  air ground sunk wall turned large, and ground_lod sunk_lod
                       a portal each, with the mod, against a world without it in which the portal really is gone and the hole filled: outside the
                       mouth the pictures have to be the same
  open                 every single frame while it opens and while it closes: never neither portal nor mouth
  travel               on foot through it and back without a stop (more of that: e2e_whcross.py), the look back, a portal that breaks, what is saved
  walk                 in survival against the hidden frame: its sides, its lowest row, its top, and when it comes back around him
  particles            the purple ones are not seen
  noexit               no saved exit: the ordinary portal
  time                 of a frame"""
import glob, gzip, hashlib, json, math, os, re, shutil, statistics, subprocess, sys, time, zlib
for d in (os.path.dirname(os.path.abspath(__file__)), os.path.join(os.getcwd(), 'test')): sys.path.append(d)
from e2e_play import *
from dimgame import records, put_record
import nbtfile

TOP = os.path.abspath(sys.argv[1]); START = os.path.join(TOP, 'start', 'world'); PICS = os.path.join(TOP, 'pictures'); bad = []
MOD, BASE = os.environ['E2E_BIN'], os.environ['BASE_BIN']
names = Blocks(); OUT = TOP
os.environ['DIM_OPEN'] = '1'
GRASS, DIRT, AIR = 'grass_block', 'dirt', 'air'
# x and y of the first portal block, blocks wide and high, axis, what the frame's lowest row looks like afterwards, how many are hidden
PORTALS = dict(air=(100, 160, 2, 3, 'x', AIR, 20), ground=(130, 161, 2, 3, 'x', AIR, 24), sunk=(160, 160, 2, 3, 'x', GRASS, 18), wall=(190, 160, 2, 3, 'x', GRASS, 20),
               turned=(220, 160, 2, 3, 'z', GRASS, 20), large=(250, 161, 4, 5, 'x', AIR, 48))
SAME = ('base1', 'base2', 'off', 'on')
Z = 100


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)
    return ok


def play(world, name, binary=MOD, on=False, *args, size=(1280, 720), radius=8, lod=False, particles=2):
    """A home of its own. on: False, True as it is by itself, 'flat' without a bend outside the mouth, so that nothing but the mouth may change. particles 2: hardly any. How many there are hangs on how fast the chunks came, all else repeats"""
    for k in ('MCASM_WORMHOLES', 'MCASM_WORMHOLE_LENSING', 'MCASM_LOD', 'MCASM_LOD_WAIT'): os.environ.pop(k, None)
    if on: os.environ['MCASM_WORMHOLES'] = '1'
    if on == 'flat': os.environ['MCASM_WORMHOLE_LENSING'] = '0'
    if lod: os.environ.update(MCASM_LOD='1000', MCASM_LOD_WAIT='1')
    os.makedirs(OUT + '/home', exist_ok=True); open(OUT + '/home/options.txt', 'w').write('particles:%d\n' % particles)
    g = Game(OUT, world, '--no-audio', '--radius', str(radius), *args, size=size, name=name, binary=binary)
    g.ready(); g.send('fly 1'); g.send('spawning 0'); g.send('time 6000'); return g


def copy(name='world'): w = os.path.join(OUT, name); shutil.copytree(START, w); return w
def cmd(g, line): g.send('chat /' + line)
def block(g, x, y, z): return names.name(g.state(int(x // 1), int(y // 1), int(z // 1)))
def eyes(g, p, at=None):
    cmd(g, 'tp @s %s %s %s' % (p[0], p[1] - 1.62, p[2])); g.wait(3); g.ready()
    if at: g.aim(*at)
def said(g, what):
    """What the mod has printed so far. The answers wait in Python's buffer until then"""
    g.screen(); g.log.flush(); return re.findall(what, open(g.log.name).read())
CROSSED = 'wormhole crossed'
SHOWN = r'wormhole shown: radius ([\d.]+), (\d+) blocks hidden at ([-\d.]+) ([-\d.]+) ([-\d.]+)'
def until(g, n, what=SHOWN):
    """Waits for the n-th time, some minutes of ticks at most"""
    for _ in range(400):
        if len(said(g, what)) >= n: break
        g.wait(20)
    return len(said(g, what)) == n
def place(p, i, j):
    x, y, w, h, axis = PORTALS[p][:5]; return (x + i, y + j, Z) if axis == 'x' else (x, y + j, Z + i)
def ring(p):
    w, h = PORTALS[p][2:4]; r = [(i, j) for i in range(-1, w + 1) for j in range(-1, h + 1) if i in (-1, w) or j in (-1, h)]
    return [c for c in r if p != 'sunk' or not (c[0] in (-1, w) and c[1] in (-1, h))]     # that one has no corners
def centre(p):
    x, y, w, h, axis = PORTALS[p][:5]; return (x + w / 2, y + h / 2, Z + .5) if axis == 'x' else (x + .5, y + h / 2, Z + w / 2)
def views(p):
    c = centre(p); k = 1.5 if p == 'large' else 1; n = (0, 1) if PORTALS[p][4] == 'x' else (1, 0); a = n[1], n[0]
    at = lambda along, up, out: (c[0] + k * (along * a[0] + out * n[0]), c[1] + k * up, c[2] + k * (along * a[1] + out * n[1]))
    v = dict(front=at(1, .1, 6.5), side=at(5.5, 1.5, 4.5), near=at(.3, .1, 2.7), back=at(-2, 1, -7), above=at(3, 4.5, 3.5), low=at(-2.5, -.6, 3))
    if p == 'wall': v['back'] = at(6, .1, 1)
    return v
VIEWS = dict(front=(101, 161.5, 106.5), side=(105.2, 163, 104.4), near=(101.4, 161.5, 103.2), away=(101, 161.5, 109.5))


def files(world):
    """{file: hash of its bytes}, {file: hash of what it says}. A region file's are the stored bytes of its chunks, by place: the time of
    writing and the order in which they were written differ from run to run. The second also without the times in level.dat"""
    raw, says = {}, {}
    for f in sorted(glob.glob(world + '/**/*', recursive=True)):
        if os.path.isdir(f): continue
        b = open(f, 'rb').read(); k = os.path.relpath(f, world)
        if f.endswith('horizon_asm_unfinished.bin'): b = b.rstrip(b'\0')      # opening it fills up the last record's room with zeros
        raw[k] = hashlib.sha256(b).hexdigest(); m = b
        if f.endswith('.mca') and len(b) >= 8192:
            m = x = b''
            for i in range(1024):
                o = int.from_bytes(b[4 * i:4 * i + 4], 'big'); p = (o >> 8) * 4096
                if not o: continue
                n = int.from_bytes(b[p:p + 4], 'big'); d = b[p + 5:p + 4 + n]
                x += b'%d:' % i + b[p:p + 4 + n]; m += b'%d:' % i + (zlib.decompress(d) if b[p + 4] == 2 else gzip.decompress(d) if b[p + 4] == 1 else d)
            raw[k] = hashlib.sha256(x).hexdigest()
        elif b[:2] == b'\x1f\x8b':
            m = gzip.decompress(b)
            if k.startswith('level.dat'):
                v = nbtfile.read(m); [v['Data'][1].pop(t, None) for t in ('LastPlayed', 'horizon_asm:saved')]; m = repr(v).encode()
        says[k] = hashlib.sha256(m).hexdigest()
    return raw, says


def differing(a, b): return sorted(k for k in a.keys() | b.keys() if a.get(k) != b.get(k))
def nether(f): return {k: v for k, v in f.items() if 'the_nether' in k}


# ---------------------------------------------------------------- the parts
def look(name):
    binary, on = BASE if name.startswith('base') else MOD, name == 'on'; w = copy(); c = centre('air')
    g = play(w, name, binary, on); g.send('levelrng 1'); cmd(g, 'kill @e[type=!player]'); eyes(g, VIEWS['front'], c); g.wait(300)
    if on: k = said(g, SHOWN); check('the mouth is there after 300 ticks, as large as the portal with its frame', [v[:2] for v in k] == [('2.25', '20')], k)
    for v, p in VIEWS.items():
        eyes(g, p, c)
        if v == 'away': g.look(0, 0)
        g.wait(30); g.shot(v)
    check('%s: ends well' % name, g.quit() == 0); json.dump(files(w), open(OUT + '/files.json', 'w'))
    if name == 'base1':                                             # a planted fault
        (f, i, n), = list(records(w, 'the_nether').values())[:1]; before = files(w)[1]; k, v = n['yPos']; n['yPos'] = k, v + 1; put_record(f, i, n)
        d = differing(before, files(w)[1]); check('one number changed in one saved chunk is noticed', d == [os.path.relpath(f, w)], d)


def compare():
    pic = lambda n, v: open(os.path.join(TOP, n, v + '.png'), 'rb').read(); F = {n: json.load(open(os.path.join(TOP, n, 'files.json'))) for n in SAME}
    noisy = differing(F['base1'][0], F['base2'][0]); loose = differing(F['base1'][1], F['base2'][1])
    d = [v for v in VIEWS if pic('base1', v) != pic('base2', v)]; check('without the mod: all four pictures repeat', not d, d)
    print('      %d files, %d with other bytes from run to run, %d that say something else: %s' % (len(F['off'][0]), len(noisy), len(loose), loose))
    check('and the saved chunks and entities', not [f for f in loose if f.endswith('.mca')], loose)
    d = [v for v in VIEWS if pic('base1', v) != pic('off', v)]; check('switched off: the same pictures, byte for byte', not d, d)
    d = [f for f in differing(F['base1'][0], F['off'][0]) if f not in noisy and not f.startswith('level.dat')]; check('the same files, byte for byte (level.dat has the time in it: next line)', not d, d)
    d = [f for f in differing(F['base1'][1], F['off'][1]) if f not in loose]; check('and the others say the same', not d, d)
    d = [v for v in VIEWS if pic('base1', v) == pic('on', v)]; check('switched on: other pictures, but the same with one\'s back to it', d == ['away'], d)
    d = [f for f in differing(F['base1'][1], F['on'][1]) if f not in loose]; check('and the same saved world', not d, d)
    d = differing(nether(files(START)[0]), nether(F['on'][0])); check('and not a byte of the Nether', nether(F['on'][0]) and not d, d)


def outside(a, b, p, c, rho):
    """How many pixels differ more than a little beside the mouth, the box around them, the largest difference; and how many differ within it"""
    (w, h, s), (_, _, t) = a, b; d = [c[i] - p[i] for i in range(3)]; far = math.sqrt(sum(v * v for v in d)); f = [v / far for v in d]
    r = [-f[2], 0, f[0]]; n = math.hypot(*r); r = [v / n for v in r]; u = [r[1] * f[2] - r[2] * f[1], r[2] * f[0] - r[0] * f[2], r[0] * f[1] - r[1] * f[0]]
    T = math.tan(math.radians(35)); box, out, within, most = None, 0, 0, 0; lim = rho * 1.01
    for y in range(h):
        i, k = s[y * w * 4:(y + 1) * w * 4], t[y * w * 4:(y + 1) * w * 4]
        if i == k: continue
        for x in range(w):
            if i[4 * x:4 * x + 3] == k[4 * x:4 * x + 3]: continue
            e, q = T * w / h * (2 * (x + .5) / w - 1), T * (1 - 2 * (y + .5) / h); m = math.sqrt(1 + e * e + q * q)
            if far * math.sqrt(1 - 1 / m / m) < lim: within += 1; continue
            v = max(abs(i[4 * x + j] - k[4 * x + j]) for j in range(3)); most = max(most, v)
            if v > 3: out += 1; box = (min(box[0], x), min(box[1], y), max(box[2], x), max(box[3], y)) if box else (x, y, x, y)
    return out, box, most, within


def shape(name):
    lod = name.endswith('_lod'); p = name.split('_')[0]; c, V = centre(p), views(p); hidden = PORTALS[p][6]; low = PORTALS[p][5]; w, h = PORTALS[p][2:4]; shots = {}
    rho = min(w, h) / 2 + 1.25
    for on in ('flat', False, True):
        g = play(copy('world_%s' % on), 'bent' if on is True else on or 'gone', MOD if on or lod else BASE, on, lod=lod); eyes(g, V['front'], c); g.wait(2)
        cells = [place(p, i, j) for i in range(-3, w + 3) for j in range(-3, h + 3)]
        if on: was = g.states(cells)
        else:
            for i in range(w):
                for j in range(h): cmd(g, 'setblock %d %d %d air' % place(p, i, j))
            for i, j in ring(p): cmd(g, 'setblock %d %d %d %s' % (*place(p, i, j), low if j < 0 else AIR))
            for i in range(-1, w + 1):                              # what died under it
                q = place(p, i, -1 if p == 'sunk' and i in (-1, w) else -2)
                if block(g, *q) == DIRT and p in ('ground', 'large', 'sunk'): cmd(g, 'setblock %d %d %d %s' % (*q, GRASS if low == AIR or q[1] == 159 else DIRT))
        here = 'wormhole shown.* at %.1f %.1f %.1f' % c
        for _ in range(40):                                         # the same ticks in all three, and time for the meshes over there
            g.wait(10)
            if on and not said(g, here): time.sleep(.1)
        g.wait(80)                                                  # the bend grows for 60 frames
        if on: k = said(g, SHOWN)[-1:]; check('%s: the mouth is there, radius %.2f, %d blocks hidden' % (name, rho, hidden), [(v[:2], tuple(map(float, v[2:]))) for v in k] == [(('%.2f' % rho, str(hidden)), c)], k)
        for v, q in V.items(): eyes(g, q, c); g.wait(12); shots[on, v] = g.shot(v if on is True else (on or 'gone') + '_' + v)
        if on:
            check('%s: the blocks are as they were' % name, g.states(cells) == was)
            n = (0, 1) if PORTALS[p][4] == 'x' else (1, 0)
            eyes(g, (c[0] + 1.2 * n[0], c[1] + .1, c[2] + 1.2 * n[1])); g.aim(c[0] - 9 * n[0], c[1], c[2] - 9 * n[1]); g.shot('inside' if on is True else 'flat_inside')
        check('%s: ends well' % name, g.quit() == 0)
    for v, q in V.items():
        out, box, most, within = outside(shots['flat', v], shots[False, v], q, c, rho)
        check('%s, %s: beside the mouth as if there were no portal (largest difference %d of 255), %d pixels of mouth' % (name, v, most, within), not out and within > 5000, '%d pixels in %s' % (out, box))
        out, box, most, within = outside(shots[True, v], shots[False, v], q, c, rho)
        if within < 1280 * 720 * .85: check('%s, %s: with its own figures the world beside it is bent' % (name, v), out > 1000 and within > 5000, (out, within))    # nearer nothing is beside it


def opening():
    """The mouth covers the middle; the upper corner of the frame stands beside it against the sky. One picture is one frame: no ticks between"""
    w = copy(); c = centre('air'); p = (101, 161.5, 107.5); g = play(w, 'open', MOD, True, size=(320, 180)); ks = 180 / 2 / math.tan(math.radians(35)) / 6.5
    spots = dict(middle=(160, 90), corner=(int(160 + 1.72 * ks), int(90 - 2.2 * ks)))
    def pixel(s, at): x, y = spots[at]; W = s[0]; return [sum(s[2][4 * ((y + j) * W + x + i) + k] for i in range(-1, 2) for j in range(-1, 2)) / 9 for k in range(3)]
    def near_(a, b, most=12): return max(abs(u - v) for u, v in zip(a, b)) < most          # the bend grows for 60 frames and moves the sky a little
    g.look(180, 0); eyes(g, p, c); first = g.shot('f'); frames = []; n = 0
    if said(g, SHOWN): check('the first picture is before it opens', False)
    while not said(g, 'wormhole ready') and g.ticks < 6000: g.wait(1); first = g.shot('f')
    while n < 12 and len(frames) < 900:                             # from here on it takes no ticks
        frames.append(g.shot('f')); n += bool(n or said(g, SHOWN))
    last = frames[-1]; black, blue = pixel(first, 'corner'), pixel(last, 'corner'); check('the frame\'s corner, then the sky', sum(black) < 150 < 400 < sum(blue), (black, blue))
    def kind(s): return ('frame' if near_(pixel(s, 'corner'), black) else 'sky' if near_(pixel(s, 'corner'), blue, 40) else '?') + '+' + ('mouth' if near_(pixel(s, 'middle'), pixel(last, 'middle')) else 'portal')
    def runs(l):
        r = []
        for k in map(kind, l):
            if not r or r[-1][0] != k: r.append([k, 0])
            r[-1][1] += 1
        return r
    r = runs([first] + frames); print('      opening, frames:', r)
    check('it opens: the portal, then the mouth, in the same frame', [k for k, _ in r] == ['frame+portal', 'sky+mouth'], r)
    cmd(g, 'setblock 100 159 100 air'); frames = []; n = 0
    while n < 12 and len(frames) < 900:
        frames.append(g.shot('f')); n += bool(n or kind(frames[-1]) in ('frame+portal',))
    r = runs(frames); print('      closing, frames:', r)          # 'portal' stands for whatever is not the mouth: here the sky within the frame
    check('it closes: the mouth, then the frame, in the same frame', [k for k, _ in r] == ['sky+mouth', 'frame+portal'], r)
    check('the portal is gone, the frame stands but for one block', [block(g, x, y, Z) for x, y in ((100, 160), (101, 162), (100, 159), (101, 159), (99, 163))] == ['air', 'air', 'air', 'obsidian', 'obsidian'])
    check('ends well', g.quit() == 0)


HERE = 'wormhole shown.* at 161.0 161.5 100.5'
def travel():
    """On foot: the sunk portal, whose floor is level with the ground"""
    w = copy(); c = centre('sunk'); g = play(w, 'travel', MOD, True, particles=0); cells = [(x, y, z) for x in range(157, 165) for y in range(157, 167) for z in range(98, 103)]
    eyes(g, (c[0], 161.62, 104.5)); check('the mouth is there', until(g, 1, HERE), said(g, SHOWN)); was = g.states(cells); g.send('fly 0'); g.look(180, 0); g.wait(10); q = g.pos(); check('he stands on the ground before it', abs(q[1] - 160) < .01, q)
    g.input(FWD); n = 0; y = []
    while n < 60 and g.pos()[0] > 100: g.wait(1); n += 1; p = g.pos(); y.append(p) if p[0] > 100 else 0; g.shot('walk%02d' % n) if p[0] > 100 and p[2] < 103.2 else 0
    g.input(0); N = g.pos(); check('he walks in and is in the Nether, after %d ticks, last at z %.2f' % (n, y[-1][2]), len(said(g, CROSSED)) == 1 and abs(N[0] - 25) < 4, N)
    m = [p[2] for p in y]; k = next((i for i, z in enumerate(m) if z < 102.76), 0); check('for the world he went up to the ball without a stop, and was beside it while he was within', k > 5 and all(a - b > .05 for a, b in zip(m[:k], m[1:k + 1])) and all(abs(z - 102.75) < .01 for z in m[k:]) and len(m) - k > 38, m)
    around = [(x, y, z) for x in range(int(N[0] // 1) - 3, int(N[0] // 1) + 4) for y in range(int(N[1] // 1) - 3, int(N[1] // 1) + 5) for z in range(int(N[2] // 1) - 3, int(N[2] // 1) + 4)]
    gate = [e for e, v in zip(around, g.states(around)) if names.name(v) == 'nether_portal']; along = names.props(g.state(*gate[0])).get('axis') == 'x'; m = [(min(e[i] for e in gate) + max(e[i] for e in gate) + 1) / 2 for i in range(3)]
    g.send('fly 1'); free = 0, 1                                    # the longer free way in front of or behind the exit
    for way in (1, -1):
        line = [(int((m[0] + (0 if along else way * k)) // 1), int(m[1] // 1), int((m[2] + (way * k if along else 0)) // 1)) for k in range(1, 7)]
        air = [names.name(v) == 'air' for v in g.states(line)]; k = air.index(False) if False in air else 6; free = max(free, (k, way))
    way = free[1]; k = 5; far = [int(v // 1) for v in (m[0] + (0 if along else way * 7), m[1], m[2] + (way * 7 if along else 0))]; near_ = [int(v // 1) for v in (m[0] + (0 if along else way * 1.5), m[1], m[2] + (way * 1.5 if along else 0))]
    wide = (3, 0) if along else (0, 3); a, b = [[f(p[0], q[0]) + s * wide[0], f(p[1], q[1]) + 2 * s, f(p[2], q[2]) + s * wide[1]] for f, s, p, q in ((min, -1, far, near_), (max, 1, far, near_))]
    cmd(g, 'fill %d %d %d %d %d %d air' % (*a, *b)); g.wait(3)       # room to stand back
    eyes(g, (m[0] + (0 if along else way * k), m[1], m[2] + (way * k if along else 0)), m)
    g.aim(*m); g.wait(20); g.shot('nether'); g.input(FWD); n = 0
    while n < 60 and g.pos()[0] < 100: g.wait(1); n += 1
    g.input(0); q = g.pos(); check('and back, after %d ticks' % n, len(said(g, CROSSED)) == 2 and math.dist(q, (c[0], 160, c[2])) < 2.4, q); check('nothing was closed or opened for it', len(said(g, 'wormhole shown')) == 1 and not said(g, 'wormhole closing'), said(g, SHOWN))
    eyes(g, (c[0], 161.62, 106.5), c); g.wait(20); g.shot('again'); check('every block around the portal is as it was', g.states(cells) == was)
    k = len(said(g, 'wormhole closing')); cmd(g, 'setblock 160 163 100 minecraft:air'); check('a frame that breaks closes it', until(g, k + 1, 'wormhole closing')); g.wait(60); g.shot('broken')
    names_ = lambda: [names.name(v) for v in g.states(cells)]
    want = [AIR if n == 'nether_portal' or e == (160, 163, 100) else n for e, n in zip(cells, (names.name(v) for v in was))]
    check('then the world is as it should be', names_() == want); check('ends well', g.quit() == 0)
    g = play(w, 'again', BASE); eyes(g, (c[0], 161.62, 106.5), c); g.wait(60); check('and so it is saved', names_() == want); a = g.shot('broken_saved'); g.quit()


def walk():
    """Each step without the mod first: there the frame stops him. With it he is in the throat as soon as his eyes meet the ball, from whichever side"""
    def ball(q, which): c = centre(which); return abs(math.dist((q[0], q[1] + 1.62, q[2]), c) - 2.25) < .13          # at its near end he is on the ball; .12: he may still be a crouch lower
    for name, binary, on in (('base', BASE, False), ('on', MOD, True)):
        g = play(copy('world_' + name), name, binary, on); cmd(g, 'gamemode survival'); g.send('fly 0')
        def go(p, yaw, n, shown=None, stop=lambda q: False):
            """From p with the feet on something, n ticks forward or until stop -> the last place in this level, the health, what he sees"""
            if on and shown:
                h = len(said(g, SHOWN)); eyes(g, (p[0], p[1] + 5, p[2])); there = lambda: any(tuple(map(float, v[2:])) == centre(shown) for v in said(g, SHOWN)[h - 1 if h else 0:])
                for _ in range(200):
                    if there(): break
                    g.wait(20)
                check('the mouth is there: %s' % shown, there(), said(g, SHOWN))
            cmd(g, 'tp @s %s %s %s' % p); g.look(yaw, 0); g.wait(5); g.input(FWD); last = None
            for i in range(n):
                g.wait(1); last = g.pos()
                if stop(last): break
            g.input(0); g.wait(1); return last
        q = go((157.5, 160, 100.5), -90, 14, 'sunk')
        check('%s: from the side he %s' % (name, 'comes into the ball' if on else 'stops at the column'), ball(q, 'sunk') if on else abs(q[0] - 158.7) < .01, q)
        if on:
            cmd(g, 'tp @s 159.5 160 100.5'); g.look(-90, 0); g.wait(30); g.shot('in_column'); v = g.vit(); check('within the hidden obsidian: no harm', v['health'] == 20, v)
            cmd(g, 'tp @s 161 160 100.5'); g.look(180, 0); g.wait(60); g.shot('in_portal')
        cmd(g, 'tp @s 157.5 160 104.5'); g.wait(3)
        q = go((131, 160, 104.5), 180, 22, 'ground')
        check('%s: at the lowest row, on the ground, he %s' % (name, 'goes on into the ball' if on else 'has to jump'), ball(q, 'ground') if on else abs(q[2] - 101.3) < .01, q)
        cmd(g, 'tp @s 131 165.4 100.5'); g.wait(20); q = g.pos(); check('%s: %s' % (name, 'from above he falls into the ball' if on else 'the top carries him'), ball(q, 'ground') if on else abs(q[1] - 165) < .01, q)
        cmd(g, 'tp @s 131 161.4 100.5'); g.wait(15); q = g.pos(); check('%s: %s' % (name, 'put within the frame he is in it too' if on else 'and so does the lowest row from above'), ball(q, 'ground') if on else abs(q[1] - 161) < .01, q)
        cmd(g, 'tp @s 131 160 104.5'); g.wait(3)
        # a tall one sticks out of its ball above and below: there the lowest row carries him and the columns let him through
        for box, what in (((289, 160, 100, 292, 171, 100), 'obsidian'), ((290, 161, 100, 291, 170, 100), 'air'), ((286, 159, 96, 295, 159, 104), 'stone')): cmd(g, 'fill %d %d %d %d %d %d %s' % (*box, what))
        cmd(g, 'setblock 290 161 100 fire'); g.wait(5); check('%s: a tall portal' % name, names.name(g.state(290, 170, 100)) == 'nether_portal')
        if on:
            cmd(g, 'tp @s 291.0 160 104.5'); g.look(180, 0); check('the mouth is there: tall', until(g, len(said(g, SHOWN)) + 1, SHOWN), said(g, SHOWN))
        cmd(g, 'tp @s 291.0 161.4 100.5'); g.wait(15); q = g.pos(); check('%s: its lowest row carries him from above' % name, abs(q[1] - 161) < .01 and abs(q[2] - 100.5) < .01, q)
        g.look(90, 0); g.input(FWD); g.wait(14); g.input(0); q = g.pos(); check('%s: and its column %s' % (name, 'lets him through' if on else 'stops him'), q[0] < 289.6 if on else abs(q[0] - 290.3) < .01, q)
        if on:
            go((157.5, 160, 104.5), 180, 1, 'sunk'); cmd(g, 'tp @s 159.5 160 100.5'); g.look(0, 0); g.wait(5); n = len(said(g, 'wormhole closing')); cmd(g, 'setblock 161 163 100 air'); check('it closes around him', until(g, n + 1, 'wormhole closing')); g.wait(10)
            a = g.vit()['health']; g.input(FWD); g.wait(12); g.input(0); q = g.pos(); v = g.vit(); check('he can walk out of the obsidian (health %s, then %s)' % (a, v['health']), q[2] > 101.29 and v['health'] > 15, q)
        check('%s: ends well' % name, g.quit() == 0)


def particles():
    """All particles on. Purple beside the frame without the mod, nowhere with it, though they live there too"""
    def purple(s, clear): w, h, p = s; return sum(1 for y in range(h) for x in range(w) if math.hypot(x - w / 2, y - h / 2) >= clear and min(p[(y * w + x) * 4], p[(y * w + x) * 4 + 2]) > p[(y * w + x) * 4 + 1] + 40)
    c = centre('air')
    for name, binary, on in (('base', BASE, False), ('on', MOD, True)):
        g = play(copy('world_' + name), name, binary, on, size=(640, 360), particles=0); n = []; eyes(g, (102, 161.6, 107), c); g.wait(300)
        if on: check('the mouth is there', len(said(g, SHOWN)) == 1)
        for v, p in dict(front=(102, 161.6, 107), side=(106.5, 163, 105), above=(104, 166, 104)).items():
            eyes(g, p, c)
            for k in range(6): g.wait(7); n.append(purple(g.shot('%s_%s%d' % (name, v, k)), 0 if on else 118))
        k = g.num('parts'); check('%s: %d particles live, purple pixels %s: %s' % (name, k, 'in 18 pictures' if on else 'beside the frame', sum(n)), k > 20 and (sum(n) == 0) == on, n)
        check('%s: ends well' % name, g.quit() == 0)


def noexit():
    s = {}
    for name, binary, on in (('base', BASE, False), ('on', MOD, True)):
        w = copy('world_' + name); [shutil.rmtree(d) for d in glob.glob(w + '/**/the_nether', recursive=True)]
        g = play(w, name, binary, on); g.send('levelrng 1'); cmd(g, 'kill @e[type=!player]'); eyes(g, VIEWS['front'], centre('air')); g.wait(300)
        for v in ('front', 'side', 'near'): eyes(g, VIEWS[v], centre('air')); g.wait(30); g.shot(name + '_' + v); s[name, v] = open(OUT + '/%s_%s.png' % (name, v), 'rb').read()
        if on: check('no exit is saved: no mouth', not said(g, 'wormhole [rsc]'))
        check('%s: ends well' % name, g.quit() == 0)
    d = [v for v in ('front', 'side', 'near') if s['base', v] != s['on', v]]; check('the ordinary portal, byte for byte', not d, d)


def timing():
    t = dict(base=[], off=[], on=[]); w = copy()
    for i in range(3):
        for name, binary, on in (('base', BASE, False), ('off', MOD, False), ('on', MOD, True))[::1 if i % 2 else -1]:
            g = play(w, 'time', binary, on, radius=6); g.wait(100); t[name].append(float(g.ask('flight 101 166 116 101 166 180 3 10').split()[6])); g.quit()
    for k, v in t.items(): print('      %s: median frame %.3f ms, runs %.3f to %.3f' % (k, statistics.median(v), min(v), max(v)))


def start():
    global OUT
    OUT = os.path.dirname(START); g = play(START, 'start', BASE, False, '--seed', '42', '--creative', size=(160, 90), radius=9)
    for r in ('advance_time false', 'advance_weather false', 'send_command_feedback false', 'random_tick_speed 0', 'spawn_mobs false'): cmd(g, 'gamerule ' + r)
    for p, (x, y, w, h, axis, low, _) in PORTALS.items():
        eyes(g, (x + .5, 176, 100.5))
        if p != 'air':
            cmd(g, 'fill %d 157 90 %d 158 110 dirt' % (x - 10, x + 11)); cmd(g, 'fill %d 159 90 %d 159 110 grass_block' % (x - 10, x + 11)); g.wait(2)
            for i in range(-1, w + 1): q = place(p, i, -2); cmd(g, 'setblock %d %d %d dirt' % q)                      # grass dies under a frame
            if p == 'sunk': [cmd(g, 'setblock %d 159 100 dirt' % q) for q in (159, 162)]
        if p == 'wall': cmd(g, 'fill 183 160 99 198 168 99 stone'); cmd(g, 'setblock 194 160 100 obsidian'); cmd(g, 'setblock 193 160 101 obsidian')      # and some that is not of the frame
        for i, j in ring(p): cmd(g, 'setblock %d %d %d obsidian' % place(p, i, j))
        cmd(g, 'setblock %d %d %d fire' % place(p, 0, 0)); g.wait(3)
        check('a lit portal: ' + p, all(block(g, *place(p, i, j)) == 'nether_portal' for i in range(w) for j in range(h)))
    cmd(g, 'tp @s 100.5 160 100.5'); g.wait(5); g.ready(); g.wait(40); g.ready(); N = g.pos(); check('in the Nether', block(g, *N) == 'nether_portal' and abs(N[0] - 12) < 20 and abs(N[2] - 12) < 20, N)
    cmd(g, 'tp @s %s %s %s' % (N[0], N[1] + 7, N[2])); g.send('fly 1'); g.wait(15); cmd(g, 'tp @s %s %s %s' % tuple(N)); g.wait(5); g.ready()
    q = g.pos(); check('and home again, out of one of them', block(g, *q) == 'nether_portal' and q[0] > 90, q); eyes(g, (101, 175, 106.5))
    g.wait(400); cmd(g, 'kill @e[type=!player]'); g.wait(30); check('the world is made', g.quit() == 0)           # until the tickets of both arrivals are gone (300 ticks, ticket.s)


PARTS = {**{n: look for n in SAME}, **{n: shape for n in (*PORTALS, 'ground_lod', 'sunk_lod')}, 'open': lambda _: opening(), 'travel': lambda _: travel(), 'walk': lambda _: walk(), 'particles': lambda _: particles(), 'noexit': lambda _: noexit(), 'time': lambda _: timing()}


def main(parts):
    """Three at once; two with distant terrain; time alone"""
    todo = [p for p in PARTS if p in parts]; running = {}; failed = []
    def fits(p):
        if not running: return True
        if p == 'time' or 'time' in running: return False
        return len(running) < (2 if '_lod' in p or any('_lod' in q for q in running) else 3)
    while todo or running:
        while todo and fits(todo[0]):
            p = todo.pop(0); running[p] = subprocess.Popen([sys.executable, '-B', os.path.abspath(__file__), TOP, '--one', p], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True), time.time()
        p, (k, t) = next(iter(running.items())); o = k.communicate()[0]; print('---- %s, %d s\n%s' % (p, time.time() - t, o), end='', flush=True); del running[p]
        if k.returncode: failed.append(p)
    return failed


if sys.argv[2:3] == ['--one']:
    n = sys.argv[3]; OUT = os.path.join(TOP, n); shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
    PARTS[n](n); d = os.path.join(PICS, n); shutil.rmtree(d, ignore_errors=True); os.makedirs(d)
    [shutil.copy(f, d) for f in glob.glob(OUT + '/*.png')]; [shutil.rmtree(f, ignore_errors=True) for f in glob.glob(OUT + '/world*') if not bad]; sys.exit(bool(bad))
if sys.argv[2:] in ([], ['start']): shutil.rmtree(TOP, ignore_errors=True); os.makedirs(PICS); start()
if bad: print('%d failed' % len(bad)); sys.exit(1)
parts = sys.argv[2:] or list(PARTS); failed = main(parts)
if all(p in parts for p in SAME): compare()
failed += bad; print('failed: %s' % failed if failed else 'all ok'); print('pictures: ' + PICS); sys.exit(bool(failed))
