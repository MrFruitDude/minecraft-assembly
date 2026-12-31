"""Farmers in the real test build: harvesting and sowing, bone meal, bread and the composter, and none of it without mobGriefing.
usage: e2e_villagerfarm.py OUTDIR [PACK] [field|meal|compost]     exit 0 when every check passed.  E2E_BIN=... picks the test build."""
import glob, os, shutil, struct, sys, zlib
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1])
PARTS = [a for a in sys.argv[2:] if a in ('field', 'meal', 'compost')]
PACK = [x for a in sys.argv[2:] if a.endswith('.pack') for x in ('--pack', os.path.abspath(a))]
if not PARTS: PARTS = ['field', 'meal', 'compost']
bad, Y = [], 150
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
WORLD = os.path.join(OUT, 'world')
Y1 = Y + 1
B = Blocks()


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok:
        bad.append(name)


def plain(v):
    if isinstance(v, tuple): v = v[1]
    if isinstance(v, dict): return {n: plain(x) for n, x in v.items()}
    return [plain(x) if isinstance(x, tuple) else x for x in v] if isinstance(v, list) else v


def saved():
    r = []
    for f in glob.glob(os.path.join(WORLD, '**/entities/*.mca'), recursive=True):
        d = open(f, 'rb').read()
        for i in range(1024 if len(d) >= 8192 else 0):
            at = struct.unpack_from('>I', d, 4 * i)[0] >> 8
            if at:
                n, = struct.unpack_from('>I', d, at * 4096)
                b = d[at * 4096 + 5:at * 4096 + 4 + n]
                b = zlib.decompress(b, 47) if d[at * 4096 + 4] != 3 else b
                r += [e for e in plain(nbtfile.read(b))['Entities'] if e['id'] == 'minecraft:villager']
    return r


def start(name, *args):
    g = Game(OUT, WORLD, *PACK, *args, name=name); g.ready(); g.send('spawning 0'); return g


def reopen(name):
    global G
    check('saved and closed (%s)' % name, G.quit() == 0)
    v = saved()
    G = start(name)
    for _ in range(40):
        if len(G.ents('villager')) == len(v): break
        G.wait(5)
    return v


def cmd(line): G.send('chat /' + line); G.wait(2)
def clear():
    cmd('fill 1 %d 1 15 %d 15 minecraft:air' % (Y1, Y + 3)); cmd('fill 1 %d 1 15 %d 15 minecraft:stone' % (Y, Y))
    cmd('kill @e[type=!player]'); G.wait(30); cmd('kill @e[type=!player]'); G.wait(5)
def farmer(x, z, things, more=''):
    inv = ','.join('{id:"minecraft:%s",count:%d}' % t for t in things)
    cmd('summon minecraft:villager %s %d %s {Xp:1,VillagerData:{type:"minecraft:plains",profession:"minecraft:farmer",level:1},Inventory:[%s]%s}' % (x, Y1, z, inv, more))
def has(v, item): return sum(s.get('count', 1) for s in v.get('Inventory', []) if s['id'] == 'minecraft:' + item)
def ages(): return [int(B.props(G.state(x, Y1, z)).get('age', -1)) for x, z in PLOTS]
def level(): return int(B.props(G.state(5, Y1, 8)).get('level', -1))
PLOTS = [(x, z) for x in (7, 8, 9) for z in (7, 8, 9) if (x, z) != (8, 8)]
def field(age):
    """eight plots around water, a composter two steps off"""
    cmd('fill 7 %d 7 9 %d 9 minecraft:farmland[moisture=7]' % (Y, Y)); cmd('setblock 8 %d 8 minecraft:water' % Y)
    if age is not None:
        for x, z in PLOTS: cmd('setblock %d %d %d minecraft:wheat[age=%d]' % (x, Y1, z, age))
    cmd('setblock 5 %d 8 minecraft:composter' % Y1)


G = start('first', '--seed', '42', '--creative')
G.send('tp 8.5 %d 8.5' % (Y + 12)); G.ready()
cmd('gamerule advance_time false'); cmd('gamerule random_tick_speed 0'); cmd('time set 3000')       # working hours; nothing grows by itself
cmd('fill 0 %d 0 16 %d 16 minecraft:stone' % (Y - 1, Y + 4)); cmd('fill 1 %d 1 15 %d 15 minecraft:air' % (Y1, Y + 6))
G.send('tp 13.5 %d 13.5' % Y1)


def harvest():
    clear(); cmd('gamerule mob_griefing false'); field(7); farmer(6.5, 6.5, []); G.wait(1200)
    check('without mobGriefing nothing is harvested', ages() == [7] * 8, ages())
    cmd('gamerule mob_griefing true')
    done = -1
    for i in range(300):
        G.wait(20)
        if 7 not in ages(): done = i; break
    check('every ripe plant is harvested', done >= 0, ages()); print('      after %d ticks' % (20 * done))
    sown = -1
    for i in range(200):
        if sum(a == 0 for a in ages()) >= 6: sown = i; break
        G.wait(20)
    check('and the field is sown again', sown >= 0, ages())
    G.send('tp 8.5 %d 12.5' % Y1); G.wait(3); G.aim(8.5, Y1, 8.5); G.wait(2); G.shot('field')
    G.wait(1500)                            # it works at the composter meanwhile
    v = reopen('field')[0]
    print('      it carries ' + ', '.join('%d %s' % (s.get('count', 1), s['id'][10:]) for s in v.get('Inventory', [])))
    check('it baked bread of its wheat', has(v, 'bread') >= 2 and has(v, 'wheat') < 3, v.get('Inventory'))


def meal():
    clear(); field(0); farmer(6.5, 6.5, [('bone_meal', 10)])
    grown = -1
    for i in range(400):
        G.wait(5)
        if any(a > 0 for a in ages()): grown = i; break
    check('bone meal makes a plant grow', grown >= 0, ages())
    p = G.ents('villager')[0]['pos']; G.send('tp %f %d %f' % (p[0], Y1, p[2] + 2.5)); G.wait(2); G.aim(p[0], p[1] + 1.2, p[2]); G.wait(1); G.shot('meal')
    G.wait(400); a = ages()
    v = reopen('meal')[0]
    check('it is used up as it works', 1 <= 10 - has(v, 'bone_meal') <= 10, v.get('Inventory'))
    # each use gives 2 to 5 stages, at most 7 in all
    check('no more grew than it used', 0 < sum(a) <= 5 * (10 - has(v, 'bone_meal')), (a, v.get('Inventory')))


def compost():
    clear(); cmd('setblock 5 %d 8 minecraft:composter' % Y1); farmer(6.5, 8.5, [('wheat_seeds', 40), ('wheat', 10)])
    up = -1
    for i in range(300):
        G.wait(10)
        if level() > 0: up = i; break
    check('seeds go into the composter', up >= 0, level()); print('      level %d after %d ticks' % (level(), 10 * up))
    v = reopen('compost')[0]
    check('twenty at most at a time', has(v, 'wheat_seeds') >= 20 and has(v, 'wheat_seeds') < 40, v.get('Inventory'))
    check('nine wheat gave three loaves', (has(v, 'bread'), has(v, 'wheat')) == (3, 1), v.get('Inventory'))
    G.wait(2400); v = reopen('compost2')[0]
    check('ten seeds are kept', has(v, 'wheat_seeds') >= 10, v.get('Inventory'))


for name in PARTS: {'field': harvest, 'meal': meal, 'compost': compost}[name]()
check('it quits cleanly', G.quit() == 0)
if not bad and not os.environ.get('KEEP_WORLD'): shutil.rmtree(os.path.join(OUT, 'world'))      # it is of use only after a failure
print('villager farm: ' + ('%d failed' % len(bad) if bad else 'all passed')); sys.exit(bool(bad))
