"""The rest of a villager's life in the real test build: crops other than wheat, gossip passed on, wheat shared, rising as a
zombie villager on Normal and by each kind of killer.
usage: e2e_villagerrest.py OUTDIR [crops|talk|share|normal]     exit 0 when every check passed.  E2E_BIN=... picks the test build."""
import glob, os, shutil, struct, sys, zlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

NAMES = ['crops', 'talk', 'share', 'normal']
OUT = os.path.abspath(sys.argv[1])
PARTS = [a for a in sys.argv[2:] if a in NAMES] or NAMES
bad, Y, PACK = [], 150, []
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
def villager(x, z, job='none', things=(), more=''):
    inv = ','.join('{id:"minecraft:%s",count:%d}' % t for t in things)
    cmd('summon minecraft:villager %s %d %s {Xp:1,VillagerData:{type:"minecraft:plains",profession:"minecraft:%s",level:1},Inventory:[%s]%s}' % (x, Y1, z, job, inv, more))
def has(v, item): return sum(s.get('count', 1) for s in v.get('Inventory', []) if s['id'] == 'minecraft:' + item)
def job(v): return v['VillagerData']['profession'][10:]


G = start('first', '--seed', '42', '--creative')
G.send('tp 8.5 %d 8.5' % (Y + 12)); G.ready()
cmd('gamerule advance_time false'); cmd('gamerule random_tick_speed 0'); cmd('time set 3000')
cmd('fill 0 %d 0 16 %d 16 minecraft:stone' % (Y - 8, Y + 4)); cmd('fill 1 %d 1 15 %d 15 minecraft:air' % (Y1, Y + 6)); G.send('tp 14.5 %d 14.5' % Y1)


def crops():
    clear(); ripe = {'carrots': 7, 'potatoes': 7, 'beetroots': 3}
    plots = {(x, z): ('carrots', 'potatoes', 'beetroots')[x - 7] for x in (7, 8, 9) for z in (7, 8, 9) if (x, z) != (8, 8)}
    # HarvestFarmland selects the 3x3 area around the farmer. Give it a
    # dry centre with all eight plots in reach and water just outside.
    cmd('fill 7 %d 7 9 %d 9 minecraft:farmland[moisture=7]' % (Y, Y))
    cmd('setblock 8 %d 8 minecraft:stone' % Y)
    cmd('setblock 10 %d 8 minecraft:water' % Y)
    cmd('setblock 5 %d 8 minecraft:composter' % Y1)
    for (x, z), c in plots.items(): cmd('setblock %d %d %d minecraft:%s[age=%d]' % (x, Y1, z, c, ripe[c]))
    G.send('levelrng 77')
    villager(8.5, 8.5, 'farmer')
    left = dict(plots)
    for ticks in range(10, 6001, 10):
        G.wait(10)
        for p, c in list(left.items()):
            s = G.state(p[0], Y1, p[1])
            if B.name(s).split(':')[-1] != c or int(B.props(s).get('age', -1)) != ripe[c]: del left[p]
        if not left: break
    check('ripe carrots, potatoes and beetroots are harvested', not left, left)
    print('      after %d ticks' % ticks)
    sown = []
    for i in range(200):
        G.wait(20)
        states = [G.state(x, Y1, z) for x, z in plots]
        # Random ticks are off. A surviving ripe crop cannot count as a new planting.
        sown = [B.name(s).split(':')[-1] for s in states if int(B.props(s).get('age', -1)) == 0]
        if len(sown) >= 7: break
    check('and sown again', len(sown) >= 7, sown); print('      ', sown)
    v = reopen('crops')[0]; print('      it carries', {s['id'][10:]: s.get('count', 1) for s in v.get('Inventory', [])})


def talk():
    clear(); villager(6.5, 6.5, more=',Gossips:[{Target:[I;1,2,3,4],Type:"major_negative",Value:100},{Target:[I;5,6,7,8],Type:"major_positive",Value:20}]'); villager(8.5, 6.5)
    G.wait(10000); v = reopen('talk')     # who begins the talk is the one who hears, then 1200 ticks pass: a coin's toss each time
    g = sorted(sorted((x['Target'][0], x['Type'], x['Value']) for x in e.get('Gossips', [])) for e in v)
    print('      ', g)
    check('what is bad is passed on, a little weaker', any(len(x) == 1 and x[0] == (1, 'major_negative', 90) for x in g), g)
    check('and thanks for a cure are not', sum(any(y[1] == 'major_positive' for y in x) for x in g) == 1, g)


def share():
    clear(); villager(6.5, 6.5, 'farmer', [('wheat', 40)]); villager(8.5, 6.5, 'cleric'); G.wait(900); v = reopen('share')
    print('      ', [(job(e), [(s['id'][10:], s.get('count', 1)) for s in e.get('Inventory', [])]) for e in v])
    f, c = ([e for e in v if job(e) == k][0] for k in ('farmer', 'cleric'))
    check('a farmer gives away half its wheat', has(f, 'wheat') < 40 and has(c, 'wheat') + has(f, 'wheat') + sum(1 for e in G.ents('item')) >= 20 and has(c, 'wheat') > 0, v)


def infections(difficulty, columns):
    clear(); cmd('time set 18000'); cmd('difficulty ' + difficulty); cmd('fill 1 %d 1 13 %d 13 minecraft:stone' % (Y1, Y + 3))
    kinds = 'zombie', 'husk', 'drowned', 'zombie_villager'; cells = [(x, z, kinds[j]) for x in columns for j, z in enumerate((1, 4, 7, 10))]
    for x, z, k in cells: cmd('fill %d %d %d %d %d %d minecraft:air' % (x, Y1, z, x, Y1 + 1, z + 1))
    for x, z, k in cells:
        cmd('summon minecraft:villager %s %d %s {Health:1f,Tags:["v"]}' % (x + .5, Y1, z + .5)); cmd('summon minecraft:%s %s %d %s {IsBaby:0b,PersistenceRequired:1b}' % (k, x + .5, Y1, z + 1.5))
    for i in range(200):
        G.wait(10)
        if not [e for e in G.ents('villager') if e['health'] > 0]: break
    G.wait(25); check('all are killed', not G.ents('villager'), G.ents('villager'))
    at = [(int(e['pos'][0]), int(e['pos'][2])) for e in G.ents('zombie_villager')]; n = {}
    for x, z, k in cells: n[k] = n.get(k, 0) + sum(p[0] == x and p[1] in (z, z + 1) for p in at) - (k == 'zombie_villager')
    print('     ', difficulty, 'conversions out of', len(columns), 'each', n)
    return n


def normal():
    # Each attacker flips its own coin on Normal. Even a working kind has a 1/64
    # chance of converting none of its six victims. Test every kind on Hard.
    n = infections('normal', (1, 3, 5, 7, 9, 11))
    check('about half of them rise', 5 <= sum(n.values()) <= 19, n)
    n = infections('hard', (1,))
    check('by every kind of killer on hard', all(count == 1 for count in n.values()), n)
    n = infections('easy', (1,))
    check('none rise on easy', all(count == 0 for count in n.values()), n)


for part in PARTS: globals()[part]()
check('it quits cleanly', G.quit() == 0)
if not bad and not os.environ.get('KEEP_WORLD'): shutil.rmtree(os.path.join(OUT, 'world'))      # it is of use only after a failure
print('villager rest:', 'all passed' if not bad else '%d failed' % len(bad)); sys.exit(bool(bad))
