"""Villagers at work in the real test build: finding a job site, losing it, sharing two of them, restocking, a save between.
usage: e2e_villagerjobs.py OUTDIR     exit 0 when every check passed.  E2E_BIN=... picks the test build.
A stone room in the air, 15 x 15 inside, with walls: villagers walk about."""
import glob, os, shutil, struct, sys, zlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1])
bad, Y = [], 150
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
WORLD = os.path.join(OUT, 'world')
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
    g = Game(OUT, WORLD, *args, name=name); g.ready(); g.send('spawning 0'); return g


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
def job(v): return v['VillagerData'].get('profession', 'minecraft:none')
def site(v):
    m = v.get('Brain', {}).get('memories', {}).get('minecraft:job_site')
    return None if m is None else tuple(m['value']['pos'])
def near(p, x, z, d): return math.hypot(p[0] - x - .5, p[2] - z - .5) < d


G = start('first', '--seed', '42', '--creative')
G.send('tp 8.5 %d 8.5' % (Y + 12)); G.ready()
cmd('gamerule advance_time false'); cmd('time set 3000')
cmd('fill 0 %d 0 16 %d 16 minecraft:stone' % (Y - 1, Y + 4)); cmd('fill 1 %d 1 15 %d 15 minecraft:air' % (Y + 1, Y + 6))
cmd('kill @e[type=!player]'); G.send('tp 14.5 %d 14.5' % (Y + 1))

# 1. a composter and a villager without a profession, in work hours
cmd('setblock 4 %d 4 minecraft:composter' % (Y + 1))
cmd('summon minecraft:villager 11.5 %d 11.5 {Tags:["a"]}' % (Y + 1)); G.wait(5)
check('a villager stands there', len(G.ents('villager')) == 1, G.ents())
came = -1
for i in range(120):
    G.wait(10)
    if near(G.ents('villager')[0]['pos'], 4, 4, 2.2):
        came = i; break
check('it walks to the composter', came >= 0, G.ents('villager'))
G.wait(40); G.shot('farmer')
v = reopen('second')
check('and is a farmer', [job(x) for x in v] == ['minecraft:farmer'], v)
check('with the composter as job site', [site(x) for x in v] == [(4, Y + 1, 4)], v)

# 2. a second villager finds nothing free: the composter's only place is taken, also after loading
cmd('summon minecraft:villager 8.5 %d 8.5 {Tags:["b"]}' % (Y + 1)); G.wait(900)
v = reopen('third')
check('a second villager stays without a job', sorted(job(x) for x in v) == ['minecraft:farmer', 'minecraft:none'], [(job(x), site(x)) for x in v])

# 3. a lectern for it
cmd('setblock 12 %d 4 minecraft:lectern' % (Y + 1)); G.wait(1200); G.shot('librarian')
v = reopen('fourth')
check('a lectern makes it a librarian', sorted((job(x), site(x)) for x in v) == [('minecraft:farmer', (4, Y + 1, 4)), ('minecraft:librarian', (12, Y + 1, 4))],
      [(job(x), site(x)) for x in v])

# 4. the composter goes: nobody has traded with the farmer yet, so it loses the profession
cmd('setblock 4 %d 4 minecraft:air' % (Y + 1)); G.wait(300)
v = reopen('fifth')
check('without its composter the farmer is jobless again', sorted((job(x), site(x)) for x in v)
      == [('minecraft:librarian', (12, Y + 1, 4)), ('minecraft:none', None)], [(job(x), site(x)) for x in v])

# 5. a farmer that has traded keeps its profession, and its used-up offer is filled again at work
cmd('kill @e[type=minecraft:villager]'); G.wait(30); cmd('setblock 12 %d 4 minecraft:air' % (Y + 1))
offer = '{buy:{id:"minecraft:wheat",count:20},sell:{id:"minecraft:emerald",count:1},uses:%d,maxUses:16,rewardExp:1b,xp:2,priceMultiplier:0.05f,demand:0,specialPrice:0}'
cmd(('summon minecraft:villager 8.5 %d 8.5 {Xp:2,VillagerData:{type:"minecraft:plains",profession:"minecraft:farmer",level:1},Offers:{Recipes:[' % (Y + 1)) + offer % 16 + ']}}')
G.wait(900)
v = reopen('sixth')
check('without a job site nothing is restocked', [x['Offers']['Recipes'][0].get('uses', 0) for x in v] == [16], v)
check('and the profession stays', [job(x) for x in v] == ['minecraft:farmer'], v)
cmd('setblock 4 %d 4 minecraft:composter' % (Y + 1)); G.wait(2400)
v = reopen('seventh')
o = v[0]['Offers']['Recipes'][0]
check('at its composter the offer is filled again', o.get('uses', 0) == 0, o)
check('demand is 16: all sixteen were used, none was left', o.get('demand', 0) == 16, o)
check('one restock counted', v[0].get('RestocksToday') == 1, v[0].get('RestocksToday'))

# 6. a bed: it takes it, sleeps in it at night and gets up in the morning
def place(v, name):
    m = v.get('Brain', {}).get('memories', {}).get('minecraft:' + name)
    return None if m is None else m['value']
cmd('setblock 10 %d 9 minecraft:red_bed[part=foot,facing=east]' % (Y + 1)); cmd('setblock 11 %d 9 minecraft:red_bed[part=head,facing=east]' % (Y + 1))
def taken(): return [B.props(G.state(x, Y + 1, 9)).get('occupied') for x in (10, 11)]
check('the bed stands there', taken() == ['false', 'false'], taken())
G.wait(600); cmd('time set 13000')
lay = -1
for i in range(120):
    G.wait(10)
    if taken() == ['true', 'true']:
        lay = i; break
check('at night it goes to bed: both halves are occupied', lay >= 0, (taken(), G.ents('villager')))
G.wait(40); p = G.ents('villager')[0]['pos']
# it drops an eighth of a block onto the bed, which throws it back a little (living.rs, a bed), so it comes to rest beside the middle
check('it lies on the pillow', near(p, 11, 9, 0.45) and Y + 1.4 < p[1] < Y + 1.8, p)
G.wait(20); q = G.ents('villager')[0]['pos']
check('and stays there', max(abs(a - b) for a, b in zip(p, q)) < 0.01, (p, q))
G.send('tp 11.5 %d 11.5' % (Y + 1)); G.wait(3); G.aim(p[0], p[1] + 0.1, p[2]); G.wait(2); G.shot('asleep'); G.click(RIGHT); G.wait(3)
check('asleep it does not trade', not G.menu()['open'], G.menu())
v = reopen('eighth')
check('the bed is its home', [place(x, 'home') and tuple(place(x, 'home')['pos']) for x in v] == [(11, Y + 1, 9)], v)
check('it is saved asleep', [tuple(x.get('sleeping_pos', ())) for x in v] == [(11, Y + 1, 9)], v)
G.wait(60)
check('after loading it still sleeps', taken() == ['true', 'true'] and near(G.ents('villager')[0]['pos'], 11, 9, 0.2), (taken(), G.ents('villager')))
cmd('time set 1000'); G.wait(60)
p = G.ents('villager')[0]['pos']
check('in the morning the bed is free', taken() == ['false', 'false'], taken())
check('and it stands on the floor', abs(p[1] - Y - 1) < 0.05, p)
G.shot('morning')
check('it quits cleanly', G.quit() == 0)
w = saved()
check('loaded and saved again: the same job site', [site(x) for x in w] == [(4, Y + 1, 4)], w)
check('it is awake', not any('sleeping_pos' in x for x in w), w)
print('villager jobs: %s' % ('%d failed' % len(bad) if bad else 'all passed'))
if not bad and not os.environ.get('KEEP_WORLD'): shutil.rmtree(os.path.join(OUT, 'world'))      # it is of use only after a failure
sys.exit(1 if bad else 0)
