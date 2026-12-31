"""Through the wormhole in the real test build (src/whcross.s, src/whway.s): he walks or flies into the ball, along the throat and out in the other
dimension, or back out of it.
usage: E2E_BIN=<test build> [START=<world of e2e_wormhole.py start>] e2e_whcross.py OUTDIR [PART...]     exit 0 when every check passed. Some minutes
Without START the world is made first (BASE_BIN as there). Three games at once, each part is a program of its own. Pictures stay in OUTDIR/PART.
  aligned turned   there and home, walking, flying, slantwise, off the axis, from the side, backwards: the picture just before and just after he
                   comes in, passes the middle and goes out is the same, one block of flight is one block of throat, and he comes out where
                   the geodesic says
  uneven           in survival through portals whose floors differ, sneaking, to and fro over the middle
  stay             standing in it as long as he likes, thrown into it and out of it by command, and out again on the same side
  length           /wormhole throat: at once, also within, remembered, and MCASM_WORMHOLE_THROAT before it; and through one of 32 and of 0.01
  wall             somebody has built where he would come out: he is led beside it. All of it built up: that end is a wall, and he can go back
  odd              falling, gliding, with the inventory or a chest open, in a boat (which no portal takes), with distant terrain
  reopen           saved and closed within, on either side of the middle and thrown into it: opened again he stands beside the ball, and stays there
  saved            how long the save after a crossing takes until all of it is on the disk
  kill             the game is killed at some moment after he went through with things in both levels: nothing is there twice or not at all
  time             of every frame of the way, 1920x1080, radius 16"""
import glob, gzip, math, os, re, shutil, struct, subprocess, sys, time, zlib
for d in (os.path.dirname(os.path.abspath(__file__)), os.path.join(os.getcwd(), 'test')): sys.path.append(d)
from e2e_play import *
import nbtfile

TOP = os.path.abspath(sys.argv[1]); START = os.environ.get('START') or os.path.join(TOP, 'start', 'world'); bad = []; names = Blocks()
AT = dict(ground=(131, 162.5, 100.5), sunk=(161, 161.5, 100.5), turned=(220.5, 161.5, 101), large=(252, 163.5, 100.5))      # of e2e_wormhole.py
CROSSED = 'wormhole crossed'


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)
    return ok


class G(Game):
    def __init__(s, name, radius=8, size=(480, 270), world=None):
        s.dir = os.path.join(TOP, name); w = world or s.dir + '/world'
        os.environ.update(MCASM_WORMHOLES='1', DIM_OPEN='1'); os.makedirs(s.dir + '/home', exist_ok=True); o = s.dir + '/home/options.txt'
        if not os.path.exists(o): open(o, 'w').write('particles:2\n')
        if not world: shutil.copytree(START, w)
        super().__init__(s.dir, w, '--no-audio', '--radius', str(radius), size=size, name=name)
        s.portal = None; s.ready(); s.send('fly 1'); s.send('spawning 0'); s.send('time 6000')
    def cmd(s, line): s.send('chat /' + line)
    def said(s, what): s.screen(); s.log.flush(); return re.findall(what, open(s.log.name).read())
    def yaw(s): return float(s.ask('cam').split()[5])
    def tp(s, p, yaw, pitch=0): s.cmd('tp @s %.4f %.4f %.4f' % tuple(p)); s.wait(2); s.ready(); s.look(yaw, pitch); s.wait(1)
    def mouth(s, portal, p, yaw, pitch=0, fly=0):
        """He stands at p once the portal's mouth is there and all of its bend"""
        here = 'wormhole shown.* at %.1f %.1f %.1f' % AT[portal]; s.send('fly 1')
        if s.run(0, 1)[-1][1]: s.cmd('execute in overworld run tp @s %.4f %.4f %.4f' % tuple(p)); s.wait(5); s.portal = None
        s.tp(p, yaw, pitch)
        for _ in range(600):
            last = s.said('wormhole shown.*|wormhole closing|wormhole crossed')[-1:]
            if last and re.search(here, last[0]) or s.portal == portal and last and 'crossed' in last[0]: break      # it stays when he comes home
            s.wait(10); time.sleep(.02)
        else: check('the mouth is there: ' + portal, False, last)
        s.portal = portal; s.rho = float(s.said(r'wormhole shown.*radius ([\d.]+)')[-1]); s.wait(70); s.send('fly %d' % fly); s.tp(p, yaw, pitch)
    def run(s, keys, ticks, frames=3, pics=None):
        """-> of every frame: number, dimension, ms of the tick, ms of the frame, x, y, z of the eyes, within the throat (roll, (n), l), else None, and what was drawn:
        for the frame, for pictures of his own level and for those of the far one, each (the levels its sections are of as 1 << dimension, sections, tiles of distant terrain)"""
        if pics: shutil.rmtree(s.dir + '/' + pics, ignore_errors=True); os.makedirs(s.dir + '/' + pics)
        s.input(keys); s.send('run %s %d %d' % (s.dir + '/' + pics + '/f' if pics else '-', ticks, frames)); r = []; w = d = None
        while True:
            a = s.readline(600).split()
            if a[:1] == ['run']: s.input(0); return r
            if a[:1] == ['within:']: w = float(a[2]), tuple(map(float, a[4:7])), float(a[8])
            if a[:1] == ['drawn:']: d = [tuple(map(int, a[k:k + 3])) for k in (2, 6, 10)]
            if a[:1] == ['frame']: r.append((int(a[1]), int(a[3]), float(a[5]), float(a[7]), *map(float, a[9:12]), w, d)); w = d = None
    def go(s, keys, most=400, after=3):
        """Until he is out of the throat again"""
        r = []
        for _ in range(most // 5):
            r += s.run(keys, 5); w = [k for k, a in enumerate(r) if a[7]]
            if w and len(r) - w[-1] > 3 * after: break
        return r


def crossing(r): return next((i for i in range(1, len(r)) if r[i][1] != r[i - 1][1]), None)
def within(r): return [i for i, a in enumerate(r) if a[7]]
def angle(a, b): c = math.dist(a, b) / 2; return 2 * math.asin(min(1, c))
def least(f, a, b):
    for _ in range(90):
        c, d = a + (b - a) * .382, a + (b - a) * .618
        if f(c) < f(d): b = d
        else: a = c
    return (a + b) / 2
def rim(p, n, dl):
    """Where on the sphere the shortest way goes over from the place p outside (from the centre, in radii) to n, dl radii within -> that place, length"""
    u = math.hypot(*p); u = [v / u for v in p]; full = angle(u, n)
    at = lambda t: u if full < 1e-9 else [(a * math.sin(full - t) + b * math.sin(t)) / math.sin(full) for a, b in zip(u, n)]
    f = lambda t: math.dist(p, at(t)) + math.hypot(dl, full - t); t = least(f, 0, full); return at(t), f(t)
def turns(n): x, y, z = n; return (x, y, -z), (-x, y, z), (z, y, x), (-z, y, -x)      # what n may be in the other level: whg_matrix
def clear(g):
    """Room and a floor around the exit he has just come out of: where there is none he is led aside, which is no geodesic. -> its centre"""
    c = gate(g); q = [int(v // 1) for v in g.pos()]; p = [(q[0] + x, q[1] + y, q[2] + z) for x in range(-5, 6) for y in range(-4, 7) for z in range(-5, 6)]
    p = [e for e, v in zip(p, g.states(p)) if names.name(v) == 'nether_portal']; (x0, y, z0), (x1, _, z1) = map(min, zip(*p)), map(max, zip(*p)); k = 9
    for a, b in (((x0 - k, z0 - k), (x1 + k, z0 - 2)), ((x0 - k, z1 + 2), (x1 + k, z1 + k)), ((x0 - k, z0 - 1), (x0 - 2, z1 + 1)), ((x1 + 2, z0 - 1), (x1 + k, z1 + 1))) + ((((x0 - 1, z0 - 1), (x1 + 1, z0 - 1)), ((x0 - 1, z1 + 1), (x1 + 1, z1 + 1))) if z0 == z1 else (((x0 - 1, z0 - 1), (x0 - 1, z1 + 1)), ((x1 + 1, z0 - 1), (x1 + 1, z1 + 1)))):
        g.cmd('fill %d %d %d %d %d %d air' % (a[0], y, a[1], b[0], y + 9, b[1])); g.cmd('fill %d %d %d %d %d %d netherrack' % (a[0], y - 1, a[1], b[0], y - 1, b[1]))
    g.wait(20); return c
def way(a, b, centre, rho, half):
    """The length of the way between two frames, blocks. The throat is a cylinder: dl^2 + dn^2; and outside is as it is"""
    f = lambda a: [(v - c) / rho for v, c in zip(a[4:7], centre[a[1]])]; i, o = a[7], b[7]
    if not i and not o: return math.dist(a[4:7], b[4:7])
    if i and o: return rho * (math.hypot(i[2] - o[2], angle(i[1], o[1])) if a[1] == b[1] else math.hypot(i[2] + o[2], min(angle(t, o[1]) for t in turns(i[1]))))
    return rho * (rim(f(a), o[1], half - o[2]) if o else rim(f(b), i[1], half - i[2]))[1]
def alike(a, b):
    """-> mean difference of two pictures, and the least there is when one is moved by some pixels"""
    (w, h, p), (_, _, q) = read_bmp(a), read_bmp(b)
    def off(dx, dy):
        n = t = 0
        for y in range(8, h - 8, 3):
            for x in range(8, w - 8, 3):
                i, j = (y * w + x) * 4, ((y + dy) * w + x + dx) * 4; t += abs(p[i] - q[j]) + abs(p[i + 1] - q[j + 1]) + abs(p[i + 2] - q[j + 2]); n += 3
        return t / n
    return off(0, 0), min(off(*d) for d in ((3, 0), (-3, 0), (0, 3), (0, -3)))


def gate(g):
    """Where the exit's centre is, from its blocks. He has just come through"""
    p = [int(v // 1) for v in g.pos()]; c = [(p[0] + x, p[1] + y, p[2] + z) for x in range(-4, 5) for y in range(-3, 6) for z in range(-4, 5)]
    c = [e for e, v in zip(c, g.states(c)) if names.name(v) == 'nether_portal']; return [(min(e[i] for e in c) + max(e[i] for e in c) + 1) / 2 for i in range(3)]


def same_pictures(what, d, r):
    """Before and after each of the three moments, a ten thousandth of a tick apart: they differ less than two frames in a row there"""
    for name, f in zip(('coming in', 'in the middle', 'going out'), sorted(glob.glob(d + '/f*b.bmp'))):
        k = int(re.search(r'f(\d+)b', f)[1]); m, moved = alike(f, f[:-5] + 'a.bmp'); near = max(alike(d + '/f%04d.bmp' % i, d + '/f%04d.bmp' % (i + 1))[0] for i in (k - 2, k) if os.path.exists(d + '/f%04d.bmp' % (i + 1)))
        check('%s, %s: the same picture just before and just after (mean difference %.1f of 255, moved by 3 pixels %.1f, from one frame to the next %.1f)' % (what, name, m, moved, near), m < 9 and m < max(1.3 * near, 3) and m < moved, (m, moved, near))


def ways(part, portal, cases, half=4):
    g = G(part); here = AT[portal]; turned = portal == 'turned'
    g.mouth(portal, (here[0] + 5.5, 160, here[2]) if turned else (here[0], 160, here[2] + 5.5), 90 if turned else 180); g.go(FWD); there = clear(g); centre = {0: here, 1: there}
    for name, off, up, away, turn, pitch, keys, ticks, fly, home in cases:
        # away: before the plane, off: beside the axis, seen in his direction. turn: how he looks, 0 along the axis
        face = 90 if turned else 180; p = (here[0] + away, 160 + up, here[2] - off) if turned else (here[0] + off, 160 + up, here[2] + away)
        g.mouth(portal, p, face + turn, pitch, fly)
        for to in ('in', 'home')[:1 + home]:
            what = '%s, %s, %s' % (portal, name, to); d = '%s_%s' % (name, to); r = g.run(keys, ticks, 3, d); i = crossing(r); w = within(r)
            if not check(what + ': he is through', i and sum(a[1] != b[1] for a, b in zip(r, r[1:])) == 1 and w and w[0] > 6 and w[-1] < len(r) - 2 and w == list(range(w[0], w[-1] + 1)), (i, w[:1], w[-1:], g.pos())): break
            s = [way(a, b, centre, g.rho, half) for a, b in zip(r, r[1:])]
            # each tick the speed becomes a part of itself and some more: the same two numbers before, within and after
            k = [sum(s[q:q + 3]) for q in range(2, w[-1] - 1, 3)]; a = b = 0; x, y = k[:-1], k[1:]
            if fly:
                mx, my = sum(x) / len(x), sum(y) / len(y); a = sum((u - mx) * (v - my) for u, v in zip(x, y)) / sum((u - mx) ** 2 for u in x); b = my - a * mx; e = max(abs(v - a * u - b) for u, v in zip(x, y))
                check(what + ': a block of flight is a block of throat, from before it to the last tick of it (%.6f off at most)' % e, e < 2e-5 and .9 < a < .92, (a, b, e))
                v = [q - c for q, c in zip(r[w[0] - 1][4:7], r[w[0] - 2][4:7])]; o = [(q - c) / g.rho for q, c in zip(r[w[0] - 1][4:7], here if to == 'in' else there)]; m = math.hypot(*v); v = [q / m for q in v]
                q = sum(x * y for x, y in zip(o, v)); t = -q - math.sqrt(q * q - sum(x * x for x in o) + 1); o = [x + t * y for x, y in zip(o, v)]; c = -sum(x * y for x, y in zip(o, v))
                turn_ = sum(angle(a[7][1], b[7][1]) if a[1] == b[1] else min(angle(z, b[7][1]) for z in turns(a[7][1])) for a, b in zip(r[w[0]:], r[w[0] + 1:w[-1] + 1])); e = way(r[w[-1]], r[w[-1] + 1], centre, g.rho, half)
                full = 2 * half * math.tan(math.acos(min(1, c))); done = (2 * half - (half - r[w[0]][7][2]) - (half - r[w[-1]][7][2])) / (2 * half)
                check(what + ': he is led round by the length times the slant, %.1f degrees' % math.degrees(full), abs(turn_ - full * done) < .02, (math.degrees(turn_), math.degrees(full * done)))
            else: check(what + ': as fast within as before and after', max(abs(v - k[-1]) for v in k[3:]) < .012, ['%.3f' % v for v in k])
            u = [q - c for q, c in zip(r[w[-1] + 2][4:7], r[w[-1] + 1][4:7])]; look = math.radians(g.yaw() + (180 if keys & BACK else 0))
            if math.hypot(u[0], u[2]) > .03 and not keys & (STRAFE_L | STRAFE_R): check(what + ': he goes out the way he looks', abs(math.remainder(math.atan2(-u[0], u[2]) - look, math.tau)) < .05, (math.degrees(math.atan2(-u[0], u[2])), math.degrees(look)))
            same_pictures(what, g.dir + '/' + d, r); g.wait(12)
            if to == 'in' and home and fly:                         # from where he would have come out, had he flown through the very middle
                n = max(((1, 0), (-1, 0), (0, 1), (0, -1)), key=lambda n: n[0] * r[w[-1]][7][1][0] + n[1] * r[w[-1]][7][1][2]); g.tp((there[0] + 5 * n[0], there[1] - 1.5, there[2] + 5 * n[1]), math.degrees(math.atan2(n[0], -n[1])))
            elif home: g.look(g.yaw() + 180, pitch); g.wait(1)
    check(portal + ': ends well', g.quit() == 0)


def aligned():
    ways('aligned', 'sunk', (('walk', 0, 0, 4, 0, 0, FWD, 112, 0, 1), ('fly', 0, 0, 5.5, 0, 0, FWD, 58, 1, 1), ('sprintfly', 0, .1, 7.5, 0, 0, FWD | SPRINT, 42, 1, 0), ('slant', 1.2, 0, 4.2, -14, 3, FWD, 64, 1, 0),
                  ('walkslant', 1.5, 0, 3.6, -20, 10, FWD, 150, 0, 0), ('backwards', 0, 0, 4, 180, 0, BACK, 112, 0, 0), ('sideways', 0, 0, 4, 90, 0, STRAFE_L, 64, 1, 0)))
def turned():
    ways('turned', 'turned', (('walk', 0, 0, 5.5, 0, 0, FWD, 122, 0, 1), ('fly', 0, .2, 5.5, 0, 0, FWD | SPRINT, 40, 1, 0), ('slant', 1, 0, 4, -12, -3, FWD, 64, 1, 0), ('offaxis', -.5, .2, 5, 0, 0, FWD, 66, 1, 0)))


def uneven():
    g = G('uneven', size=(160, 90)); g.mouth('ground', (131, 160, 105), 180); g.cmd('gamemode survival')
    for portal, away in (('ground', 4.5), ('large', 5.5)):
        if portal == 'large': g.cmd('gamemode creative'); g.mouth('large', (252, 160, 106), 180); g.cmd('gamemode survival')
        for to in ('in', 'home'):
            r = g.go(FWD); i = crossing(r); w = within(r)
            if check('%s, %s: he is through' % (portal, to), i and w[-1] < len(r) - 6, g.pos()):
                y = [b[5] - a[5] for a, b in zip(r, r[1:]) if a[1] == b[1]]; check('%s, %s: up or down as on a slope, no step' % (portal, to), max(map(abs, y)) < .16, max(map(abs, y)))
            g.wait(10); y = g.yaw(); g.look(y + 180, 0); g.wait(1)
        check(portal + ': no harm', g.vit()['health'] == 20, g.vit())
    g.cmd('gamemode creative'); g.mouth('sunk', (161, 160, 103.2), 180); g.cmd('gamemode survival'); r = g.run(FWD, 30)
    while not crossing(r): r = g.run(FWD, 1)
    n = len(g.said(CROSSED))
    for k in range(6): g.run(FWD if k % 2 else BACK, 9)
    check('to and fro six times: %d ways through' % (len(g.said(CROSSED)) - n), len(g.said(CROSSED)) - n == 6); r = g.go(FWD | SNEAK, 700); check('and sneaking out', within(r) and not r[-1][7], g.pos()); check('no harm', g.vit()['health'] == 20, g.vit()); check('uneven: ends well', g.quit() == 0)


def stay():
    g = G('stay', size=(160, 90)); g.mouth('sunk', (161, 160, 103.5), 180); g.cmd('gamemode survival'); g.run(FWD, 25); a = g.run(0, 8)[-1]; check('he stops within, before the middle', a[7] and a[1] == 0 and 1 < a[7][2] < 3.9, a); g.wait(400)
    b = g.run(0, 1)[-1]; check('after 400 ticks he is there still', b[7] and math.dist((*a[7][1], a[7][2]), (*b[7][1], b[7][2])) < 1e-3 and not g.said(CROSSED), (a, b))
    r = g.go(BACK, 60); check('and goes out where he came from', g.pos()[2] > 102.5 and not crossing(r), g.pos())
    g.run(FWD, 30); g.look(g.yaw() + 180, 0); r = g.go(FWD, 80); check('he turns round and walks out', g.pos()[2] > 102.5 and not crossing(r), g.pos())
    g.look(180, 0); g.wait(1); g.tp((161, 160, 100.5), 180); g.wait(300); q = g.run(0, 1)[-1]; check('thrown into the very middle of the ball: he is at its edge and stays', q[7] and q[1] == 0 and q[7][2] == 4 and not g.said(CROSSED), q)
    r = g.go(FWD, 200); check('and walks through, no ordinary trip', not r[-1][7] and len(g.said(CROSSED)) == 1 and r[-1][1] == 1, g.pos())
    g.mouth('sunk', (161, 160, 103.5), 180); n = len(g.said(CROSSED)); g.run(FWD, 25); g.cmd('tp @s 150.0 160.0 110.0'); g.wait(3); q = g.run(0, 1)[-1]; check('a command takes him out', not q[7] and math.dist(q[4:7:2], (150, 110)) < .1 and len(g.said(CROSSED)) == n, q); check('no harm', g.vit()['health'] == 20, g.vit()); check('stay: ends well', g.quit() == 0)


def length():
    g = G('length', size=(320, 180)); kept = lambda: ''.join(re.findall(r'horizonWormholeThroat:\d+', open(g.dir + '/home/options.txt').read())); g.mouth('sunk', (161, 160, 104), 180)
    for t in ('', ' throat', ' throat x', ' throat -1', ' throat 33', ' throat 4z', 's'): g.cmd('wormhole' + t); g.wait(1)
    g.run(FWD, 40); a = g.run(0, 10)[-1][7]; check('8 radii, and nothing kept of it', a and not kept(), (a, kept()))
    for T in (32, 2, 4.5, 8, .01, 4.5):
        g.cmd('wormhole throat %s' % T); b = g.run(0, 1)[-1][7]; check('%s radii at once, he stays at his part of the way' % T, b and abs(b[2] / T - a[2] / 8) < 1e-5 and math.dist(a[1], b[1]) < 1e-5, (a, b))
    check('and it is remembered', kept() == 'horizonWormholeThroat:450', kept()); check('length: closed', g.quit() == 0); w = g.dir + '/world'
    def far(T, keys, n):
        g.mouth('sunk', (161, 160.2, 105), 180, 0, 1); r = g.run(keys, n); i = crossing(r); f = [a[7][2] for a in r if a[7]]; return check('through one of %s radii' % T, i and f and max(f) <= T / 2 + 1e-6 and (max(f) > .9 * T / 2 or T < 1) and not r[-1][7], (i, f[:1], g.pos()))
    g = G('length', size=(320, 180), world=w); far(4.5, FWD, 50); check('length: closed again', g.quit() == 0); os.environ['MCASM_WORMHOLE_THROAT'] = '32'
    g = G('length', size=(320, 180), world=w); far(32, FWD | SPRINT, 110); check('the environment does not change what he chose', kept() == 'horizonWormholeThroat:450', kept()); check('length: and again', g.quit() == 0); os.environ['MCASM_WORMHOLE_THROAT'] = '0.01'
    g = G('length', size=(320, 180), world=w); far(.01, FWD, 30); check('length: ends well', g.quit() == 0); del os.environ['MCASM_WORMHOLE_THROAT']


def wall():
    g = G('wall', size=(160, 90)); g.mouth('sunk', (161, 160, 104.5), 180); g.go(FWD); c = gate(g); x, y, z = [int(v // 1) for v in c]; g.cmd('gamemode creative')
    g.cmd('fill %d %d %d %d %d %d stone' % (x - 1, y - 3, z - 5, x + 1, y + 4, z - 2)); g.mouth('sunk', (161, 160, 104.5), 180); g.cmd('gamemode survival'); r = g.go(FWD); p = g.run(0, 1)[-1]
    check('stone where he would come out: he is led beside it', crossing(r) and not p[7] and p[1] == 1, p); g.wait(40); check('no harm', g.vit()['health'] == 20, g.vit()); g.cmd('gamemode creative')
    g.cmd('fill %d %d %d %d %d %d stone replace air' % (x - 5, y - 5, z - 5, x + 5, y + 5, z + 5)); g.mouth('sunk', (161, 160, 104.5), 180); g.cmd('gamemode survival'); r = g.run(FWD, 180); p = r[-1]
    check('all of it built up: that end is a wall', crossing(r) and p[7] and p[7][2] > 3.9, p); check('no harm in it', g.vit()['health'] == 20, g.vit()); g.look(g.yaw() + 180, 0); r = g.go(FWD, 200); check('and he goes back', crossing(r) and not r[-1][7] and r[-1][1] == 0, r[-1])
    check('wall: ends well', g.quit() == 0)


def odd():
    g = G('odd', size=(160, 90))
    def home(): g.cmd('gamemode creative'); g.mouth('sunk', (161, 160.3, 104.5), 180, fly=1)
    home(); g.tp((161.2, 167, 100.5), 180); g.cmd('gamemode survival'); g.send('fly 0'); r = g.go(0, 90); i = crossing(r); w = within(r); check('falling in from above', i, g.pos())
    if i: s = [way(a, b, {0: AT['sunk'], 1: (0, 0, 0)}, g.rho, 4) for a, b in zip(r[:w[-1]], r[1:])]; check('as fast within as he fell', max(abs(v - s[w[0] - 2]) for v in s[w[0] + 3:]) < .08, s[w[0] - 3:w[0] + 6])
    g.wait(20); check('no harm but that of the fall', g.vit()['health'] > 18, g.vit()); g.cmd('gamemode creative'); g.cmd('wormhole throat 2')
    home(); g.tp((161, 160.2, 104), 180); g.input(FWD | SPRINT); g.wait(5); was = g.inv(); g.tap(KEY_E); n = g.screen(); r = g.run(0, 24); check('with the inventory open, which stays open', crossing(r) and n and g.screen() == n, (g.pos(), n, g.screen())); g.tap(KEY_E); check('with all that is in it', g.inv() == was and g.screen() == 0, g.inv())
    home(); g.cmd('setblock 163 160 103 chest{Items:[{Slot:0b,id:"minecraft:diamond",count:5},{Slot:1b,id:"minecraft:emerald",count:7}]}'); g.cmd('clear @s'); g.cmd('give @s gold_ingot 3')
    def chest(): g.tp((161, 160.2, 104.8), 180); g.aim(163.5, 160.5, 103.9); g.click(RIGHT); g.wait(2); m = g.menu(); return m
    g.tp((161, 160.2, 106.3), 180); g.input(FWD | SPRINT); g.wait(7); g.input(0); g.aim(163.5, 160.5, 103.9); g.click(RIGHT); g.wait(1); g.press('chest', 0); held = g.menu()['carried'][1]; r = g.run(0, 36); check('with a chest open and its diamonds on the cursor', crossing(r) and held == 5 and g.screen() == 0, (held, g.screen(), g.pos()))
    check('which he has then', g.count('diamond') == 5 and g.count('gold_ingot') == 3, g.inv()); home(); m = chest()['slots']; check('and the chest has not', {k: v[:2] for k, v in m.items() if k < 27} == {1: ('emerald', 7)}, m); g.tap(KEY_E); g.cmd('setblock 163 160 103 air'); g.cmd('wormhole throat 8')
    home(); g.cmd('gamemode survival'); g.cmd('item replace entity @s armor.chest with elytra'); g.send('fly 0'); g.tp((161, 170, 118), 180, 10)
    for k in (JUMP, 0, JUMP, 0): g.input(k); g.wait(1)
    r = g.go(0, 90); i = crossing(r); w = within(r); check('gliding in', i, g.pos()); check('no harm', g.vit()['health'] > 18, g.vit())
    home(); g.cmd('clear @s'); g.send('fly 0'); g.cmd('summon oak_boat 161.0 160.0 105.5 {Rotation:[180f,0f]}'); g.wait(3); g.tp((161, 160, 107.7), 180); b = g.ents('oak_boat')[-1]['pos']; g.aim(b[0], b[1] + .3, b[2]); g.click(RIGHT); g.wait(3); g.look(180, 0); n = len(g.said(CROSSED))
    r = g.run(FWD, 66); p = g.pos(); check('in a boat he goes past it, as past any portal, boat and all', len(g.said(CROSSED)) == n and 90 < p[2] < 99.5 and abs(g.ents('oak_boat')[-1]['pos'][2] - p[2]) < 1, p); check('odd: ends well', g.quit() == 0)
    os.environ.update(MCASM_LOD='1000', MCASM_LOD_WAIT='1'); shutil.rmtree(os.path.join(TOP, 'odd_lod'), ignore_errors=True); g = G('odd_lod', size=(320, 180)); g.mouth('sunk', (161, 160, 104.5), 180)
    for to in ('in', 'home', 'in', 'home'): check('distant terrain, ' + to, crossing(g.go(FWD)), g.pos()); g.wait(5); g.look(g.yaw() + 180, 0); g.wait(5)
    g.shot('lod'); check('with distant terrain: ends well', g.quit() == 0)


def sides():
    """With distant terrain: no picture has anything of the level it does not show. The level is the one its sections were taken from"""
    os.environ.update(MCASM_LOD='1000', MCASM_LOD_WAIT='1'); rays = os.environ.get('MCASM_RT')
    for ray in '01':
        os.environ['MCASM_RT'] = ray; shutil.rmtree(os.path.join(TOP, 'sides' + ray), ignore_errors=True); g = G('sides' + ray, size=(320, 180), radius=6)
        for T in ('0.01', '8', '32'):
            g.cmd('wormhole throat ' + T); g.mouth('sunk', (161, 160.1, 105.5), 180, fly=1); g.wait(20)
            for to, here, there in (('into the Nether', 0, 1), ('back', 1, 0)):
                r = g.go(FWD, after=20)[1:]; i = crossing(r); what = '%s, throat %s, rays %s: ' % (to, T, 'on' if ray == '1' else 'off')      # the first one has what was drawn before it
                if not check(what + 'he is through', i and all(a[8] for a in r), g.pos()): break
                wrong = [(a[0], a[1], a[8]) for a in r if a[8][0][0] & ~(1 << a[1]) or a[8][1][0] & ~(1 << a[1]) or a[8][2][0] >> a[1] & 1]
                check(what + 'sections only of the level each picture shows', not wrong, (len(wrong), wrong[:3]))
                wrong = [(a[0], a[1], a[8]) for a in r if any(tiles and level != 1 for level, _, tiles in a[8])]
                check(what + 'distant terrain only in pictures of the overworld', not wrong, (len(wrong), 'of', len(r), wrong[:3]))
                both = {here: r[:i], there: r[i:]}; n = {(d, k): [sum(a[8][k][j] for a in q) for j in (1, 2)] for d, q in both.items() for k in (0, 1, 2)}
                check(what + 'and all of them were there', n[0, 0][1] and n[0, 1][1] and n[1, 2][1] and all(n[d, k][0] for d in (0, 1) for k in (0, 1, 2)), n)
                if to == 'back': break
                # a long throat leads him out above or beside the middle, from where straight back is past the mouth: he goes back from before its middle, with room around it
                w = within(r)[-1]; p = r[min(w + 6, len(r) - 1)][4:7]; g.tp((p[0], p[1] - 1.62, p[2]), g.yaw()); c = clear(g); n = r[w][7][1]; n = max(((1, 0), (-1, 0), (0, 1), (0, -1)), key=lambda a: a[0] * n[0] + a[1] * n[2])
                g.tp((c[0] + 5 * n[0], c[1] - 1.5, c[2] + 5 * n[1]), math.degrees(math.atan2(n[0], -n[1]))); g.wait(20)
        check('sides, rays %s: ends well' % ray, g.quit() == 0)
    os.environ.pop('MCASM_RT') if rays is None else os.environ.update(MCASM_RT=rays)


def reopen():
    w = os.path.join(TOP, 'reopen', 'world'); shutil.copytree(START, w)
    for name, dim, ticks in (('a part of the way in', 0, 35), ('just before the middle', 0, 50), ('past the middle', 1, 70), ('nearly out', 1, 88), ('thrown into it', 0, 0)):
        g = G('reopen', size=(160, 90), world=w); g.wait(20); g.mouth('sunk', (161, 160, 104.5), 180); ticks or g.tp((161, 160, 100.5), 180); r = g.run(FWD, ticks) if ticks else []; a = (r + g.run(0, 1))[-1]; q = g.quit(); check(name + ': he is within', a[7] and a[1] == dim and q == 0, a)
        g = G('reopen', size=(160, 90), world=w); v = [g.run(0, 1)[-1]]; n = a[7][1] if a[7] else (0, 0, 1); c = [p - g_ * 2.25 for p, g_ in zip(a[4:7], n)]
        for _ in range(300):
            v += g.run(0, 1)
            if g.said('wormhole shown'): break
            time.sleep(.01)
        v += g.run(0, 60); at = [(p - o) for p, o in zip(v[-1][4:7], c)]; far = math.hypot(*at)
        check('%s: opened again he stands beside the ball, on that side of it, and stays' % name, {b[1] for b in v} == {dim} and 2.2 < far < 4.5 and angle([p / far for p in at], n) < 1 and max(math.dist(b[4:7:2], v[-1][4:7:2]) for b in v) < .02 and bool(g.said('wormhole shown')) and not g.said(CROSSED), (a, v[0], v[-1])); check('closed again', g.quit() == 0)


def lying(w):
    """-> how many diamonds lie in the saved levels, and how many he carries"""
    n = {}
    for d in ('overworld', 'the_nether'):
        n[d] = 0
        for f in glob.glob(w + '/dimensions/minecraft/%s/entities/*.mca' % d):
            b = open(f, 'rb').read()
            for i in range(min(1024, len(b) // 4)):
                o, = struct.unpack_from('>I', b, 4 * i)
                if not o: continue
                p = (o >> 8) * 4096; k, kind = struct.unpack_from('>IB', b, p); q = b[p + 5:p + 4 + k]
                n[d] += sum(e['Item'][1]['count'][1] for _, e in nbtfile.read(zlib.decompress(q) if kind == 2 else gzip.decompress(q))['Entities'][1] if e['id'][1] == 'minecraft:item' and e['Item'][1]['id'][1] == 'minecraft:diamond')
    return n


def level_at(w): return os.stat(w + '/level.dat').st_mtime_ns
def whole(w, then): return os.path.isdir(w + '/horizon_asm_set') or level_at(w) != then      # a save newer than then is on the disk, all of it (docs/WORMHOLES.md, "Saving")


def kill():
    """His ten diamonds are saved. He leaves three here and two there, and it dies. Both levels and he are saved as one set: all as before or all as it is now, nothing between (test/set_kill.py kills at every step of it).
    Which of the two is what the disk says when it is dead, not how many ticks went by: the save goes on with the frames and the disk, and here ticks take no time"""
    seen = {}; base = os.path.join(TOP, 'kill', 'base'); shutil.copytree(START, base); g = G('kill', size=(160, 90), world=base, radius=6)
    g.tp((161, 164, 112), 180); g.cmd('clear @s'); g.cmd('give @s diamond 10'); g.wait(5); check('kill: the world is made', g.count('diamond') == 10 and g.quit() == 0)
    for k, wait in enumerate((0, 20, 39, 40, 41, 42, 43, 45, 50, 60, 90, 200, 700)):
        w = os.path.join(TOP, 'kill', 'w%d' % k); shutil.copytree(base, w); g = G('kill', size=(160, 90), world=w, radius=6)
        g.mouth('sunk', (161, 160, 104.5), 180); g.cmd('gamemode survival'); g.wait(620); then = level_at(w)                    # so long there is no second save
        g.cmd('summon item 165 160 106 {Item:{id:"minecraft:diamond",count:3},PickupDelay:32767}'); g.cmd('clear @s diamond 3'); g.wait(2)
        r = g.go(FWD, after=1); ok = crossing(r); p = g.pos(); g.cmd('summon item %.1f %.1f %.1f {Item:{id:"minecraft:diamond",count:2},PickupDelay:32767}' % (p[0] + 2, p[1] + 1, p[2])); g.cmd('clear @s diamond 2')
        g.wait(max(0, wait - (len(r) - within(r)[-1]) // 3)); time.sleep(.3 if wait > 100 else 0); g.screen(); g.p.kill(); g.p.wait(); now = whole(w, then)
        g = G('kill', size=(160, 90), world=w, radius=6); has = g.count('diamond'); p = g.pos(); q = g.quit(); n = lying(w); v = (has, n['overworld'], n['the_nether'], 'there' if p[0] < 100 else 'here')
        seen.setdefault(v, []).append(wait); shutil.rmtree(w); want = (5, 3, 2, 'there') if now else (10, 0, 0, 'here')
        check('killed %d ticks after: %s' % (wait, {(10, 0, 0, 'here'): 'all as it was before', (5, 3, 2, 'there'): 'all as it is now'}.get(v, '?')), ok and q == 0 and v == want, (v, q, 'a newer save was whole' if now else 'no newer save was whole'))
    check('some died before and some after', (10, 0, 0, 'here') in seen and (5, 3, 2, 'there') in seen, seen); check('long after it he is saved', 700 in seen.get((5, 3, 2, 'there'), []), seen)
    print('      carried, lying here, lying there, he is: %s' % seen)


def chunks(w):
    """How many chunks the world has on the disk, and how many of them are newer than what is given back by the call before"""
    r = {}
    for f in glob.glob(w + '/**/*.mca', recursive=True):
        b = open(f, 'rb').read(8192)
        if len(b) == 8192: r.update({(f, i): b[4 * i:4 * i + 4] + b[4096 + 4 * i:4100 + 4 * i] for i in range(1024) if any(b[4 * i:4 * i + 4])})
    return r


def saved():
    """How long it takes from the way out until the save is whole on the disk, as he plays: 20 ticks a second and three frames each"""
    for radius in (6, 16):
        name = 'saved%d' % radius; w = os.path.join(TOP, name, 'world'); g = G(name, size=(480, 270), radius=radius); g.mouth('sunk', (161, 160, 104.5), 180)
        for k in range(3):
            if k: g.mouth('sunk', (161, 160, 104.5), 180)
            g.wait(620); time.sleep(2); g.wait(5); then = level_at(w); had = chunks(w); r = g.go(FWD, after=1); t0 = time.time(); n = 0
            while not whole(w, then) and n < 1200: g.run(0, 1); n += 1; time.sleep(max(0, t0 + n / 20 - time.time()))
            print('      radius %d: whole %d ticks, %d frames, %.2f s after he is out' % (radius, n, 3 * n, time.time() - t0), end=''); time.sleep(1); g.wait(3); now = chunks(w); new = sum(had.get(k) != v for k, v in now.items()); print('; %d chunks written, %d on the disk before' % (new, len(had))); check('radius %d, %d: he is saved within ten seconds, or a second more for each hundred chunks' % (radius, k), crossing(r) and n < 200 + new / 5, (n, new))
        check(name + ': ends well', g.quit() == 0); shutil.rmtree(w, ignore_errors=True)


def timing():
    """Beside it he flies the same way past the ball, in turns, as other programs use the machine too"""
    g = G('time', radius=16, size=(1920, 1080)); g.mouth('sunk', (161, 160.1, 107), 180, fly=1); g.wait(300); g.ready(); past, some = [], {}
    def ms(r): return [a[2] + a[3] for a in r]
    for T in (8, 32):
        g.cmd('wormhole throat %d' % T)
        for k in range(3):
            for side in (0, 90):
                g.tp((156, 160.1, 107), 180 + side); keys = STRAFE_L if side else FWD; r = g.run(keys, 30, 6); check('past %d' % k, not crossing(r)); past += ms(r); g.mouth('sunk', (161, 160.1, 107), 180 + side, fly=1); g.wait(20)
                r = g.run(keys, 60 if T == 8 else 150, 6); i, w, m = crossing(r), within(r), ms(r); check('through %d' % k, i); what = '%d radii, looking %s' % (T, 'sideways' if side else 'ahead')
                if not i: continue
                some.setdefault(what + ', before it', []).extend(m[:w[0]]); some.setdefault(what + ', within', []).extend(m[w[0]:w[-1] + 1]); some.setdefault('at the three moments', []).extend(m[w[0] - 1:w[0] + 2] + m[i - 1:i + 2] + m[w[-1]:w[-1] + 3])
    for what, v in (('past it', past), *some.items()): v.sort(); print('      %s, %d frames: median %.2f ms, one in twenty over %.2f, one in a hundred over %.2f, longest %.2f' % (what, len(v), v[len(v) // 2], v[-len(v) // 20], v[-len(v) // 100], v[-1]))
    g.cmd('wormhole throat 8'); every = sorted(sum(some.values(), [])); print('      load %.0f' % os.getloadavg()[0]); slow = [sorted(v)[-len(v) // 100] for v in (every, past)]; check('one frame in a hundred takes no longer than 8 ms, or twice as long as past it', slow[0] < max(8, 2 * slow[1]), slow); check('time: ends well', g.quit() == 0)


PARTS = dict(aligned=aligned, turned=turned, uneven=uneven, stay=stay, length=length, wall=wall, odd=odd, sides=sides, reopen=reopen, kill=kill, saved=saved, time=timing)
if sys.argv[2:3] == ['--one']:
    n = sys.argv[3]; shutil.rmtree(os.path.join(TOP, n), ignore_errors=True); os.makedirs(os.path.join(TOP, n)); PARTS[n]()
    if not bad: shutil.rmtree(os.path.join(TOP, n, 'world'), ignore_errors=True)
    sys.exit(bool(bad))
os.makedirs(TOP, exist_ok=True)
if not os.path.isdir(START) and subprocess.call([sys.executable, '-B', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'e2e_wormhole.py'), TOP, 'start'], env=dict(os.environ, BASE_BIN=os.environ.get('BASE_BIN', os.environ['E2E_BIN']))): sys.exit('no world')
todo = [p for p in PARTS if p in (sys.argv[2:] or PARTS)]; running = {}; failed = []
while todo or running:
    while todo and len(running) < 3 and not (running and {'time', 'saved'} & {todo[0], *running}): p = todo.pop(0); running[p] = subprocess.Popen([sys.executable, '-B', os.path.abspath(__file__), TOP, '--one', p], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True), time.time()
    p, (k, t) = next(iter(running.items())); o = k.communicate()[0]; print('---- %s, %d s\n%s' % (p, time.time() - t, o), end='', flush=True); del running[p]
    if k.returncode: failed.append(p)
print('failed: %s' % failed if failed else 'all ok'); sys.exit(bool(failed))
