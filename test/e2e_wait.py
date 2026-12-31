"""A search for a map inside a tick while the window goes on drawing, in the real test build.
usage: e2e_wait.py OUTDIR     exit 0 when every check passed.  E2E_BIN=... picks the test build.
The same play without such frames three times (what differs between those is chance) and with them once. They must
end with the same things in the same places, and no frame may change what the tick reads (`waits` counts those that did)."""
import glob, gzip, json, os, shutil, struct, subprocess, sys, zlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1])
BIN = os.environ.get('E2E_BIN') or os.path.join(ROOT, 'build/minecraft-asm-harness')
bad, Y = [], 150
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % str(seen)[:600]), flush=True)
    if not ok: bad.append(name)
def plain(v):
    if isinstance(v, tuple): v = v[1]
    if isinstance(v, dict): return {n: plain(x) for n, x in v.items()}
    return [plain(x) if isinstance(x, tuple) else x for x in v] if isinstance(v, list) else v
def saved(world):
    """every file of the world, unpacked: {name: value}"""
    r = {}
    for f in sorted(glob.glob(os.path.join(world, '**/*'), recursive=True)):
        n = os.path.relpath(f, world)
        if os.path.isdir(f) or n.endswith('.lock'): continue
        d = open(f, 'rb').read()
        if f.endswith('.mca'):
            for i in range(1024 if len(d) >= 8192 else 0):
                at = struct.unpack_from('>I', d, 4 * i)[0] >> 8
                if at:
                    k, = struct.unpack_from('>I', d, at * 4096)
                    b = d[at * 4096 + 5:at * 4096 + 4 + k]
                    b = zlib.decompress(b, 47) if d[at * 4096 + 4] != 3 else b
                    r['%s %d' % (n, i)] = plain(nbtfile.read(b))
        elif f.endswith('.dat'): r[n] = plain(nbtfile.read(gzip.open(f).read()))
        elif f.endswith('.json'): r[n] = json.loads(d)
    return r
def flat(v, at=''):
    if isinstance(v, dict):
        for k in v: yield from flat(v[k], at + '/' + str(k))
    elif isinstance(v, list) and v and isinstance(v[0], (dict, list)):
        for i, x in enumerate(v): yield from flat(x, '%s/%d' % (at, i))
    else: yield at, v
def differ(a, b):
    a, b = dict(flat(a)), dict(flat(b))
    return {k for k in a.keys() | b.keys() if a.get(k) != b.get(k)}


def base():
    """the world all plays start from: nothing grows in it, and what was still flowing has come to rest"""
    world = os.path.join(OUT, 'base')
    G = Game(OUT, world, '--seed', '1234', '--creative', name='base'); G.ready()
    cmd = lambda l: (G.send('chat /' + l), G.wait(2))
    cmd('gamerule random_tick_speed 0'); G.send('spawning 0'); G.wait(3)
    G.send('tp 0.5 %d 0.5' % (Y + 12)); G.ready()
    cmd('gamerule advance_time false'); cmd('time set noon'); cmd('gamerule advance_weather false')
    cmd('fill -8 %d -8 8 %d 8 minecraft:stone' % (Y - 1, Y + 3)); cmd('fill -7 %d -7 7 %d 7 minecraft:air' % (Y + 1, Y + 6))
    cmd('kill @e[type=!player]'); G.send('tp 0.5 %d 0.5' % (Y + 1)); cmd('gamemode survival'); cmd('clear')
    cmd('setblock 0 %d 3 minecraft:chest[facing=north]{LootTable:"minecraft:chests/shipwreck_map",LootTableSeed:77L}' % (Y + 1))
    # company: things that move while the tick waits
    for i, m in enumerate(('cow', 'sheep', 'armor_stand', 'chicken')):
        cmd('summon minecraft:%s %d.5 %d -5.5 {NoAI:1b}' % (m, i * 2 - 4, Y + 1))
    cmd('summon minecraft:villager 4.5 %d 4.5 {NoAI:1b,Xp:70,VillagerData:{type:"minecraft:plains",profession:"minecraft:cartographer",level:3}}' % (Y + 1))
    G.wait(200)
    check('the world to start from: saved and closed', G.quit() == 0); G.kill()


def play(name, waits, turn=(0, 0), slow=0):
    world = os.path.join(OUT, name)
    shutil.copytree(os.path.join(OUT, 'base'), world)
    G = Game(OUT, world, name=name); G.ready(); G.send('spawning 0'); G.wait(5)
    if waits: G.ask('waits 1 %g %g %d' % (*turn, slow), 'waits:')
    n = {}
    def did():
        a = G.ask('waits %d %g %g %d' % (waits, *turn, slow), 'waits:').split(); return int(a[1]), int(a[3])
    G.aim(0.5, Y + 1.6, 3.5); G.wait(1); look = G.ask('cam')
    G.click(RIGHT); n['chest'] = did()
    m = G.menu(); n['menu'] = m; n['look'] = (look, G.ask('cam')); G.shot(name + '_chest')
    G.tap(ESC); G.wait(3)
    G.send('tp 4.5 %d 2.5' % (Y + 1)); G.wait(3); G.aim(4.5, Y + 2.2, 4.5); G.wait(1)
    G.click(RIGHT); n['trade'] = did()
    m = G.menu(); n['offers'] = m; G.shot(name + '_trade')
    G.tap(ESC); G.wait(20); n['later'] = did()
    if waits: G.send('waitmap ' + os.path.join(OUT, name + '.map'))
    G.wait(1)                                   # every play has the same number of ticks
    n['pos'] = G.pos()
    check('%s: saved and closed' % name, G.quit() == 0); G.kill()
    return n, saved(world)


base()
a, wa = play('plain', 0)
b, wb = play('again', 0)
b2, wb2 = play('third', 0)
c, wc = play('drawn', 1)
print('      frames inside the ticks: chest %d, trade %d, after that %d' % (c['chest'][0], c['trade'][0], c['later'][0]), flush=True)
check('no such frames unless asked for', all(x[k][0] == 0 for x in (a, b) for k in ('chest', 'trade', 'later')), (a, b))
check('frames were drawn while the chest was opened', c['chest'][0] > 0, c['chest'])
check('and while the cartographer made offers', c['trade'][0] > 0, c['trade'])
check('no frame changed what the tick reads', c['chest'][1] == c['trade'][1] == c['later'][1] == 0, (c['chest'], c['trade'], c['later']))
check('the chest opened with its map', c['menu']['open'] and 'map' in str(c['menu']['slots']), c['menu'])
check('the same in the chest', a['menu'] == c['menu'], (a['menu'], c['menu']))
check('the merchant opened', c['offers']['open'] and c['offers']['kind'] == 18, c['offers'])
def age(w): return next(v for k, v in flat(w) if k.endswith('level.dat/Data/Time'))
check('all plays lasted equally long', age(wa) == age(wb) == age(wb2) == age(wc), [age(w) for w in (wa, wb, wb2, wc)])
chance = differ(wa, wb) | differ(wa, wb2)
def chunk(k): return re.match(r'/(.*/r\.-?\d+\.-?\d+\.mca \d+)', k)
def near(k):                                    # chunks within 3 of the player's
    x, z, i = map(int, re.search(r'r\.(-?\d+)\.(-?\d+)\.mca (\d+)', k).groups())
    return max(abs(x * 32 + i % 32), abs(z * 32 + i // 32)) <= 3
loose = {chunk(k)[1] for k in chance if chunk(k) and not near(k)}   # far chunks where chance has a hand: water and gravel still settling
def odd(w): return {k for k in differ(wa, w) - chance if not (chunk(k) and chunk(k)[1] in loose)}
seen = odd(wc)
print('      %d far chunks differ by chance and are left out' % len(loose))
print('      %d values saved; %d differ between the runs without such frames' % (len(dict(flat(wa))), len(chance)), flush=True)
for k in sorted(chance)[:12]: print('        by chance: ' + k[:150])
check('every other value is saved the same with them', not seen, sorted(seen)[:12])

d, wd = play('turned', 1, (1, 0.25), 1500)      # each search a second and a half longer
print('      look before and after: %s | %s' % d['look'])
print('      frames in a search of 1.5 s: chest %d, trade %d' % (d['chest'][0], d['trade'][0]))
check('a long search has many frames', d['chest'][0] >= 15 and d['trade'][0] >= 15, (d['chest'], d['trade']))
check('turning meanwhile: the same in the chest', a['menu'] == d['menu'], d['menu'])
own = {k for k in odd(wd) if k.startswith('/players/data/') and k.endswith('/Rotation')}    # the player did turn
check('and every other value saved the same', not odd(wd) - own, sorted(odd(wd) - own)[:12])
check('but for where the player looks', len(own) == 1, own)
check('and nothing the tick reads changed', d['chest'][1] == d['trade'][1] == 0, (d['chest'], d['trade']))
y0, p0, y1, p1 = [float(v) for s in d['look'] for v in s.split()[5:7]]
n, step = d["chest"][0], ((0.5 * 0.6 + 0.2) ** 3) * 8 * 0.15       # degrees for a motion of 1: mouse.rs turnPlayer
turned = ((y0 + n * step) + 180) % 360 - 180
check('the player looks elsewhere afterwards, by every frame', abs(turned - y1) < 0.05 and abs(min(90, p0 + n * step / 4) - p1) < 0.05, (d['look'], n, turned))
check('and does not without turning', [float(v) for v in c['look'][0].split()[1:]] == [float(v) for v in c['look'][1].split()[1:]], c['look'])

# which of the program's variables those frames changed
off = [v for v, in struct.iter_unpack('<Q', open(os.path.join(OUT, 'drawn.map'), 'rb').read())]
sym = []
for l in subprocess.run(['nm', '-n', BIN], capture_output=True, text=True).stdout.splitlines():
    w = l.split()
    if len(w) == 3 and w[1] in 'bBdDsS': sym.append((int(w[0], 16), w[2]))
o = [l.split() for l in subprocess.run(['otool', '-l', BIN], capture_output=True, text=True).stdout.splitlines()]
seg = next(int(b[1], 16) for a, b in zip(o, o[1:]) if a == ['segname', '__DATA'] and b[0] == 'vmaddr')
at, names = [s for s, _ in sym], {}
for v in off:
    i = bisect.bisect_right(at, seg + v + 15) - 1; names.setdefault(sym[i][1], []).append(seg + v - sym[i][0])
print('      variables such frames (or threads beside them) changed: ' + ', '.join('%s+%d(%d)' % (n, min(o), len(o)) for n, o in sorted(names.items())))
print('%d failed' % len(bad) if bad else 'all passed')
sys.exit(bool(bad))
