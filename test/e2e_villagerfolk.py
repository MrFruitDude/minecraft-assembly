"""Villagers among themselves in the real test build: picking up food, a child, gossip and prices, calling a golem.
usage: e2e_villagerfolk.py OUTDIR [PACK] [child|gossip|golem]     exit 0 when every check passed.  E2E_BIN=... picks the test build."""
import glob, os, shutil, struct, sys, zlib
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1])
PARTS = [a for a in sys.argv[2:] if a in ('child', 'gossip', 'golem')]
PACK = [x for a in sys.argv[2:] if a.endswith('.pack') for x in ('--pack', os.path.abspath(a))]
if not PARTS: PARTS = ['child', 'gossip', 'golem']
bad, Y = [], 150
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
WORLD = os.path.join(OUT, 'world')
Y1 = Y + 1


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


def floor(): return [e for e in G.ents('item') if e['pos'][1] > Y]
def cmd(line): G.send('chat /' + line); G.wait(2)
def bread(v): return sum(s.get('count', 1) for s in v.get('Inventory', []) if s['id'] == 'minecraft:bread')
def home(v):
    m = v.get('Brain', {}).get('memories', {}).get('minecraft:home')
    return None if m is None else tuple(m['value']['pos'])
def bed(x, z): cmd('setblock %d %d %d minecraft:red_bed[part=foot,facing=east]' % (x, Y1, z)); cmd('setblock %d %d %d minecraft:red_bed[part=head,facing=east]' % (x + 1, Y1, z))
def clear():
    cmd('kill @e[type=!player]'); G.wait(30); cmd('kill @e[type=!player]'); G.wait(5)


G = start('first', '--seed', '42', '--creative')
G.send('tp 8.5 %d 8.5' % (Y + 12)); G.ready()
cmd('gamerule advance_time false'); cmd('time set 11200')       # their free time
cmd('fill 0 %d 0 16 %d 16 minecraft:stone' % (Y - 1, Y + 4)); cmd('fill 1 %d 1 15 %d 15 minecraft:air' % (Y1, Y + 6))
clear(); G.send('tp 14.5 %d 14.5' % Y1)

def child():
    global G
    # 1. two hungry villagers, bread on the floor, three beds
    for z in (2, 5, 8): bed(2, z)
    cmd('summon minecraft:villager 8.5 %d 5.5' % Y1); cmd('summon minecraft:villager 9.5 %d 7.5' % Y1); G.wait(200)
    check('without food there is no child', len(G.ents('villager')) == 2, G.ents('villager'))
    p = G.ents('villager')[0]['pos']        # they fetch only what lies within four blocks
    cmd('summon minecraft:item %f %d %f {Item:{id:"minecraft:bread",count:40}}' % (p[0] + (2 if p[0] < 8 else -2), Y1, p[2]))
    gone = -1
    for i in range(120):
        G.wait(10)
        if not floor(): gone = i; break
    check('one picks the bread up', gone >= 0, floor())
    born = -1
    for i in range(300):
        G.wait(10)
        if len(G.ents('villager')) == 3: born = i; break
    check('a child is born', born >= 0, G.ents('villager')); print('      after %d ticks' % (10 * born))
    G.wait(20); G.shot('child')
    v = reopen('second')
    kids, old = [x for x in v if x.get('Age', 0) < 0], [x for x in v if x.get('Age', 0) >= 0]
    check('one child, two parents', len(kids) == 1 and len(old) == 2, [x.get('Age') for x in v])
    check('the child is new', kids and -24000 <= kids[0]['Age'] < -23000, kids and kids[0].get('Age'))
    check('it has a bed of its own', kids and home(kids[0]) in [(3, Y1, z) for z in (2, 5, 8)] and len({home(x) for x in v}) == 3, [home(x) for x in v])
    check('the parents rest', len(old) == 2 and all(5000 < x['Age'] <= 6000 for x in old), [x.get('Age') for x in old])
    check('half was handed over, and each ate three', sorted(bread(x) for x in old) == [17, 17], [(bread(x), x.get('FoodLevel')) for x in v])


def gossip():
    global G
    # 2. gossip: a hit makes everything dearer
    clear(); cmd('time set 3000')
    offer = '{buy:{id:"minecraft:wheat",count:20},sell:{id:"minecraft:emerald",count:1},uses:0,maxUses:16,rewardExp:1b,xp:2,priceMultiplier:0.05f,demand:0,specialPrice:0}'
    cmd('summon minecraft:villager 8.5 %d 8.5 {NoAI:0b,Xp:2,VillagerData:{type:"minecraft:plains",profession:"minecraft:farmer",level:1},Offers:{Recipes:[%s]}}' % (Y1, offer)); G.wait(5)


    def at(button, reach=2):
        p = G.ents('villager')[0]['pos']
        G.send('tp %f %d %f' % (p[0], Y1, p[2] - reach if p[2] > 4 else p[2] + reach)); G.wait(3)
        p = G.ents('villager')[0]['pos']; G.aim(p[0], p[1] + 1.2, p[2]); G.wait(1); G.click(button); G.wait(4)


    cmd('gamemode survival'); at(LEFT); G.wait(20)
    check('it was hit', G.ents('villager')[0]['health'] < 20, G.ents('villager'))
    G.wait(100); at(RIGHT); check('it still trades', G.menu()['open'], G.menu()); G.shot('dear'); G.tap(ESC); G.wait(3)
    v = reopen('third')
    print('      Gossips:', v[0].get('Gossips'), 'specialPrice:', v[0]['Offers']['Recipes'][0].get('specialPrice'))
    check('it remembers the hit', [(g['Type'], g['Value']) for g in v[0].get('Gossips', [])] == [('minor_negative', 25)], v[0].get('Gossips'))
    at(RIGHT); check('and trades after loading', G.menu()['open'], G.menu()); G.tap(ESC); G.wait(3)


def golem():
    global G
    # 3. three that slept last night see a husk: they call a golem
    cmd('gamemode creative'); clear(); now = None
    cmd('fill 1 %d 1 15 %d 15 minecraft:air' % (Y1, Y + 6))
    now = int(G.time()) if hasattr(G, 'time') else 200
    for x in (5, 7, 9):
        cmd('summon minecraft:villager %d.5 %d 8.5 {Brain:{memories:{"minecraft:last_slept":{value:%dL}}}}' % (x, Y1, now))
    G.wait(5); cmd('summon minecraft:husk 7.5 %d 13.5' % Y1)
    came = -1
    for i in range(60):
        G.wait(5)
        if G.ents('iron_golem'): came = i; break
    check('an iron golem comes', came >= 0, G.ents()); print('      after %d ticks' % (5 * came + 5)); G.shot('golem')
    G.wait(300)
    check('only one', len(G.ents('iron_golem')) == 1, G.ents('iron_golem'))
    check('it kills the husk', not G.ents('husk'), G.ents('husk'))


for part in PARTS: globals()[part]()
check('it quits cleanly', G.quit() == 0)
if not bad and not os.environ.get('KEEP_WORLD'): shutil.rmtree(os.path.join(OUT, 'world'))      # it is of use only after a failure
print('villager folk:', 'all passed' if not bad else '%d failed' % len(bad)); sys.exit(bool(bad))
