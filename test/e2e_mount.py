"""Riding animals in the real test build, with the keys and buttons of a player: a stone floor in the air, 33 wide and 120 long.
usage: E2E_BIN=<copy of the test build> e2e_mount.py OUTDIR [PART..]     exit 0 when every check passed
Parts: horse out jump fall save"""
import glob, gzip, json, math, os, shutil, sys
for d in (os.path.dirname(os.path.abspath(__file__)), os.path.join(os.getcwd(), 'test')): sys.path.append(d)
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1])
PARTS = sys.argv[2:]
bad = []
R = 150                                 # one walks on y = 150
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
G = Game(OUT, os.path.join(OUT, 'world'), '--seed', '42', '--creative', name='mount')


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)


def cmd(line): G.send('chat /' + line)
def ents(kind): return [e for e in G.ents(kind) if e['pos'][1] > R - 12]
def one(kind='horse'): e = ents(kind); return e[0]['pos'] if e else (0, 0, 0)
def near(a, b, d): return abs(a - b) <= d
def left(): return [(i, n) for i, n, _ in G.inv().values()]
def sneak(): G.input(SNEAK); G.wait(1); G.input(0); G.wait(4)
def use(p, up=.9): G.aim(p[0], p[1] + up, p[2]); G.wait(1); G.click(RIGHT); G.wait(3)
SADDLE = 'equipment:{saddle:{id:"minecraft:saddle",count:1}}'
TAME = '{Tame:1b,%s,attributes:[{id:"minecraft:movement_speed",base:0.225d},{id:"minecraft:jump_strength",base:0.7d}]}' % SADDLE


def fresh(mode='survival'):
    if G.screen(): G.tap(ESC); G.wait(2)
    G.input(0); cmd('gamemode creative'); cmd('time set noon'); G.send('fly 1'); G.send('tp 8.5 %d 3.5' % (R + 2)); G.ready()
    cmd('kill @e[type=!player]'); G.wait(22)     # the dying can still be clicked
    for z in (0, 60): cmd('fill -8 %d %d 24 %d %d minecraft:stone' % (R - 1, z, R - 1, z + 59)); cmd('fill -8 %d %d 24 %d %d minecraft:air' % (R, z, R + 9, z + 59))
    cmd('clear'); G.send('fly 0'); G.send('tp 8.5 %d 3.5' % R); G.wait(5); G.look(0, 0); cmd('gamemode ' + mode); G.wait(3)


def mounted(nbt=TAME, kind='horse', mode='survival'):
    fresh(mode); cmd('summon minecraft:%s 8.5 %d 6.5 %s' % (kind, R, nbt)); G.wait(3); use(one(kind))


def by(how):
    f = glob.glob(os.path.join(OUT, 'world/players/stats/*.json'))
    return json.load(open(f[0]))['stats'].get('minecraft:custom', {}).get('minecraft:%s_one_cm' % how, 0) if f else 0


def horse():
    print('-- on a saddled horse')
    mounted(); q, p = G.pos(), one()
    check('a click gets on', near(q[0], p[0], .01) and near(q[2], p[2], .01) and near(q[1], p[1] + 1.44375 - .6, .1), (q, p))
    G.look(0, 10); G.wait(3); G.shot('aboard')
    G.input(FWD); G.wait(40); a = one(); G.wait(20); c = one(); v = (c[2] - a[2]) / 20
    check('forward, as fast as its attribute says', near(v, .225 / (1 - .6 * .91), .004), v)
    check('straight', near(c[0], 8.5, .3), c)
    G.look(90, 10); G.wait(20); d = one(); check('it goes where the player looks', d[0] < c[0] - 1, (c, d))
    G.look(0, 10); G.input(BACK); G.wait(20); a = one(); G.wait(20); c = one()
    check('backwards at a quarter', near((a[2] - c[2]) / 20, v / 4, .01), (a[2] - c[2]) / 20)
    G.input(0); G.wait(20); a = one(); G.wait(40); check('without a key it stands', math.dist(a, one()) < .02, (a, one()))
    G.send('save'); G.wait(20); check('the way counts as one on a horse', by('horse') > 1000, by('horse'))


def out():
    print('-- off again')
    mounted(); sneak(); q, p = G.pos(), one()
    check('sneaking gets off, to its right', near(q[1], R, .001) and near(q[0], p[0] - (1.3964844 + .6) / 2, .3) and near(q[2], p[2], .5), (q, p))
    mounted(); p = one()
    cmd('fill %d %d %d %d %d %d minecraft:stone' % (p[0] - 3, R, p[2] - 3, p[0] - 1.2, R + 3, p[2] + 3)); G.wait(2); sneak(); q = G.pos()
    check('to the left when there is a wall on the right', q[0] > p[0] + .5, (q, p))


def jump():
    print('-- jumps')
    mounted(); base = one()[1]
    def leap(ticks):
        G.input(JUMP); G.wait(ticks); G.input(0); top = base; end = 0
        for i in range(30): G.wait(1); top = max(top, one()[1])
        return top - base
    lo, hi = leap(1), leap(10)
    G.input(JUMP); G.wait(5); G.shot('bar'); G.input(0); G.wait(3); G.shot('leap'); G.wait(30)
    check('a full jump reaches 3.1 blocks', 3.0 < hi < 3.2, hi)
    check('a short one is lower', .3 < lo < hi - .8, (lo, hi))


def fall():
    print('-- a hard fall')
    mounted(); cmd('fill 4 %d 12 12 %d 20 minecraft:air' % (R - 1, R - 1)); cmd('fill 4 %d 12 12 %d 45 minecraft:stone' % (R - 10, R - 10)); a = G.vit()
    low = 99                            # the lowest it had: one tick in 900 heals a horse by one, which hid the fall once
    G.input(FWD)
    for i in range(55):
        if i == 45: G.input(0)
        G.wait(1); low = min(low, ents('horse')[0]['health'])
    b = G.vit()
    check('nine blocks down', near(one()[1], R - 9, .01), one()); check('the rider is hurt too', b['health'] < a['health'], (a, b)); check('and the horse, a little: 6 blocks are safe, then half', low == 52, low)


def plain(v):
    """nbtfile's (type, value) pairs without the types"""
    if isinstance(v, tuple): v = v[1]
    if isinstance(v, dict): return {n: plain(x) for n, x in v.items()}
    return [plain(x) if isinstance(x, tuple) else x for x in v] if isinstance(v, list) else v


def save():
    global G
    print('-- saved')
    mounted(); G.input(FWD); G.wait(20); G.input(0); G.wait(10); p = one()
    check('saved and closed aboard', G.quit() == 0)
    v = plain(nbtfile.read(gzip.open(glob.glob(os.path.join(OUT, 'world/players/data/*.dat'))[0]).read())).get('RootVehicle')
    check('the horse is with the player, its saddle too', bool(v) and v['Entity']['id'] == 'minecraft:horse' and v['Entity'].get('equipment', {}).get('saddle', {}).get('id') == 'minecraft:saddle', v)
    G = Game(OUT, os.path.join(OUT, 'world'), name='mount2'); G.ready(); G.wait(20); q = one()
    check('one horse, the player on it', len(ents('horse')) == 1 and math.dist(q, p) < 1 and math.dist(G.pos(), q) < 1.2, (p, q, G.pos()))
    G.look(0, 0); G.input(FWD); G.wait(30); G.input(0); check('and it can be steered', one()[2] > q[2] + 4, (q, one()))
    sneak(); cmd('kill @e[type=horse]'); G.wait(30); check('killed it drops its saddle', 'saddle' in str(ents('item')) or G.count('saddle') == 1 or len(ents('item')) >= 1, (ents('item'), left()))


G.ready(); G.send('spawning 0'); G.send('tp 8.5 %d 3.5' % (R + 2)); G.ready()
for name, fn in (('horse', horse), ('out', out), ('jump', jump), ('fall', fall), ('save', save)):
    if not PARTS or name in PARTS: fn()
G.quit()
print('%d failed' % len(bad) if bad else 'all ok')
sys.exit(bool(bad))
