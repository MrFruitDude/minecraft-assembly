"""Structures with their inhabitants in the real test build, each entity once, and who may spawn in them.
usage: e2e_structure.py OUTDIR [PART...]     exit 0 when every check passed.  E2E_BIN=... picks the test build. Seed 1234, places from
test/sg_locate.py. Parts, each in a world of its own, any order: killed village outpost outpost_loaded bastion fortress fortress_loaded
monument hut city chambers locate proto; all of them without a name. `village` leaves OUTDIR/world for test/sg_load.py."""
import glob, os, shutil, sys, time
from collections import Counter
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import sg_saves as S

OUT = os.path.abspath(sys.argv[1])
os.environ['DIM_OPEN'] = '1'            # players cannot enter the Nether yet (DIMS_OPEN in dimension.s); test builds can
LOOSE = 'item', 'falling_block', 'arrow', 'experience_orb'      # come and go: gravel over new caves falls and lands
VILLAGE, OUTPOST, FORT, BASTION = (800, -480), (-1728, 1200), (224, 128), (-416, -432)
MONUMENT, HUT, CITY, CHAMBERS = (208, 208), (-496, 1904), (208, 960), (208, 336)
MONSTERS = set('zombie husk drowned zombie_villager zombie_horse skeleton stray bogged parched creeper spider cave_spider enderman witch slime silverfish guardian '
               'pillager'.split())
bad, W = [], os.path.join(OUT, 'world')


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)


# ---- what lies on the disk
def records(world, kind):
    for f in sorted(glob.glob(os.path.join(world, '**', kind, '*.mca'), recursive=True)):
        for at in S.places(f):
            yield os.path.relpath(f, world).split('/')[2], S.chunk_at(f, at)


def born(world):
    """what the generator left in the chunks' records: gone once the entities are on disk themselves"""
    return [(d, e) for d, c in records(world, 'region') for e in c.get('entities', [])]


def saved(world):
    def deep(e): return [e] + [q for p in e.get('Passengers', []) for q in deep(p)]
    return [(d, q) for d, c in records(world, 'entities') for e in c.get('Entities', []) for q in deep(e)]


def types(l): return dict(sorted(Counter(e['id'][10:] for _, e in l).items()))
def lasting(l): return {k: n for k, n in types(l).items() if k not in LOOSE}
RAW = 'minecraft:cushion',      # camps' cushions: no entity of this game yet, their NBT is kept as the generator made it
def key(e): return tuple(e['UUID']) if e['id'] not in RAW else (e['id'],) + tuple(e['Pos'])
def ids(l): return Counter(key(e) for _, e in l)
def near(l, dim, at, r=112): return [(d, e) for d, e in l if d == dim and abs(e['Pos'][0] - at[0]) < r and abs(e['Pos'][2] - at[1]) < r]
def pieces(world, dim, kind):
    return [k['BB'] for d, c in records(world, 'region') if d == dim
            for s in [c.get('structures', {}).get('starts', {}).get('minecraft:' + kind)] if s for k in s.get('Children', [])]
def around(boxes): return [min(b[i] for b in boxes) for i in range(3)] + [max(b[i] for b in boxes) for i in range(3, 6)]
def inside(q, boxes, more=1): return any(all(b[i] - more <= q['pos'][i] < b[i + 3] + 1 + more for i in range(3)) for b in boxes)


def common(name, l, world):
    twice = [k for k, n in ids(l).items() if n > 1]
    check(name + ': every UUID once', not twice, twice[:4])
    left = Counter(e['id'] for _, e in l if 'horizon:finalize' in e and e['id'] not in RAW)
    check(name + ': all were finalized', not left, dict(left))
    b = born(world)
    check(name + ': no list left in the chunks', not b, types(b))


# ---- the running game
def start(name, *args):
    g = Game(OUT, W, '--seed', '1234', '--creative', '--radius', '7', *args, name=name)
    g.send('spawning 0'); g.ready(); g.send('fly 1'); return g


def go(g, at, y, dim='overworld'):
    g.send('chat /execute in minecraft:%s run tp @s %d %d %d' % (dim, at[0], y, at[1])); g.wait(3)
    t = g.ready(); g.wait(30); return t


def look_at(g, kind, name):
    e = [q for q in g.ents() if q['type'] in kind]
    if e:
        x, y, z = e[0]['pos']
        g.send('tp %f %f %f' % (x + 3, y + 2.5, z + 3)); g.wait(2); g.ready(); g.aim(x, y + 1, z); g.wait(2); g.shot(name)
    return Counter(q['type'] for q in e)


def visit(name, at, y, dim='overworld'):
    """a session that only makes the place, so that the next one loads it from the disk"""
    g = start(name); go(g, at, y, dim); check('made, saved and closed', g.quit() == 0)


def watch(g, ticks, step, own):
    """natural spawning runs; id -> the entity when it was first seen, without those there before. What is not `own` goes at once,
    or the much larger land around a structure fills the cap of monsters within seconds"""
    old, first = {q['id'] for q in g.ents()}, {}
    g.send('spawning 1')
    for _ in range(0, ticks, step):
        g.wait(step); l = g.ents()
        for q in l:
            if q['id'] not in old: first.setdefault(q['id'], q)
        for t in sorted({q['type'] for q in l if q['id'] not in old} - set(own) - {'player'}): g.send('chat /kill @e[type=%s]' % t)
    g.send('spawning 0'); return first


# ---- the parts
def killed():
    """killed before its entities were ever written: they come again, once. (sg_kill.py does it at random moments)"""
    g = start('k1'); g.send('tp %d 120 %d' % VILLAGE); g.wait(1); g.ready(); g.kill()
    want = near(born(W), 'overworld', VILLAGE)
    have = near(saved(W), 'overworld', VILLAGE)
    print('      killed: in the records %s, saved already %s' % (types(want), types(have)))
    check('the generator made villagers', types(want + have).get('villager', 0) > 0, types(want))
    g = start('k2'); g.send('tp %d 120 %d' % VILLAGE); g.wait(1); g.ready(); g.wait(20)
    check('and they are back', len(g.ents('villager')) > 0, g.ents()); code = g.quit()
    check('the game ends', code == 0, code)
    now = near(saved(W), 'overworld', VILLAGE)
    check('as many as were made', lasting(now) == lasting(want + have), (types(now), types(want + have)))
    common('killed', saved(W), W); shutil.rmtree(W)
    visit('k3', VILLAGE, 120); l = near(saved(W), 'overworld', VILLAGE)
    check('the same village without a kill', lasting(l) == lasting(want + have), types(l))


def village():
    """the village and the outpost with its cage: seen, saved, opened again, visited twice"""
    g = start('w1')
    print('      village in %.0f ms' % go(g, VILLAGE, 120)); g.look(45, 45); g.wait(2); g.shot('village_above')
    print('      village:', dict(Counter(q['type'] for q in g.ents())))
    c = look_at(g, ['villager'], 'villager'); check('villagers', c['villager'] > 0, c); look_at(g, ['iron_golem'], 'golem')
    go(g, OUTPOST, 120); g.look(45, 45); g.wait(2); g.shot('outpost_above')
    print('      outpost:', dict(Counter(q['type'] for q in g.ents())))
    c = look_at(g, ['allay', 'iron_golem'], 'outpost'); check('the prisoners of the outpost', c['allay'] + c['iron_golem'] > 0, dict(c))
    code = g.quit(); check('saved and closed', code == 0, code)
    one = saved(W); common('first save', one, W)
    again(one, [(VILLAGE, 120, 'overworld'), (OUTPOST, 120, 'overworld'), (VILLAGE, 120, 'overworld')])


def again(one, places):
    g = start('w2')
    for p in places: go(g, *p)
    code = g.quit(); check('saved and closed again', code == 0, code)
    two = saved(W); common('second save', two, W)
    a, b = ids(one), ids(two)
    gone = [e for _, e in one if key(e) not in b]
    print('      after reopening: %d of %d are the same, gone %s, new %s' % (len(set(a) & set(b)), len(a), dict(Counter(e['id'][10:] for e in gone)),
          dict(Counter(e['id'][10:] for _, e in two if key(e) not in a))))
    check('nobody is lost', not [e for e in gone if e['id'][10:] not in LOOSE], [e['id'] for e in gone])


def bastion():
    g = start('b1'); go(g, BASTION, 70, 'the_nether')
    c = look_at(g, ['piglin', 'piglin_brute', 'hoglin'], 'bastion'); print('      bastion:', dict(c))
    check('piglins in the bastion', c['piglin'] > 0 and c['piglin_brute'] > 0, dict(c))
    code = g.quit(); check('saved and closed', code == 0, code)
    one = saved(W); common('first save', one, W); again(one, [(BASTION, 70, 'the_nether')])


def outpost(loaded=False):
    """natural spawning asks the structures (_sg_spawns): pillagers at the outpost, which nothing else brings"""
    if loaded: visit('o0', OUTPOST, 130)
    g = start('o1'); g.send('chat /time set noon'); go(g, OUTPOST, 130); g.send('spawning 1'); n = []
    for _ in range(4):
        g.wait(400); n.append(len([q for q in g.ents('pillager') if abs(q['pos'][0] - OUTPOST[0]) < 60 and abs(q['pos'][2] - OUTPOST[1]) < 60]))
    print('      pillagers after 400, 800, 1200, 1600 ticks: %s' % n)
    check('pillagers come', max(n) > 0, n); look_at(g, ['pillager'], 'pillager'); check('it ends', g.quit() == 0)


def fortress(loaded=False):
    if loaded: visit('f0', FORT, 110, 'the_nether')
    g = start('f1'); go(g, FORT, 110, 'the_nether'); own = {'wither_skeleton', 'blaze'}
    first = {k: q for k, q in watch(g, 4000, 100, own).items() if q['type'] in own}; n = Counter(q['type'] for q in first.values())
    check('wither skeletons and blazes come', set(n) == own, dict(n))
    look_at(g, ['wither_skeleton'], 'wither_skeleton'); look_at(g, ['blaze'], 'blaze'); check('it ends', g.quit() == 0)
    b = pieces(W, 'the_nether', 'fortress'); out = [q for q in first.values() if not inside(q, b)]
    print('      %s in 4000 ticks, %d of %d first seen inside a piece' % (dict(n), len(first) - len(out), len(first)))
    check('most of them inside', len(out) * 4 <= len(first), [q['pos'] for q in out[:6]])


def monument():
    """three elder guardians come with it; in its box only guardians spawn, and they spawn nowhere else"""
    g = start('m1'); go(g, MONUMENT, 100); c = Counter(q['type'] for q in g.ents()); check('three elder guardians', c['elder_guardian'] == 3, dict(c))
    first = watch(g, 1600, 5, ['guardian', 'elder_guardian']); look_at(g, ['guardian'], 'guardian'); look_at(g, ['elder_guardian'], 'elder_guardian')
    check('it ends', g.quit() == 0); b = around(pieces(W, 'overworld', 'monument'))
    l = [q for q in first.values() if q['type'] == 'guardian']; out = [q for q in l if not inside(q, [b], 3)]
    other = [(q['type'], q['pos']) for q in first.values() if q['type'] in MONSTERS - {'guardian'} and inside(q, [b], -2)]
    print('      %d guardians in 1600 ticks, %d outside its box; all: %s' % (len(l), len(out), dict(Counter(q['type'] for q in first.values()))))
    check('guardians come', len(l) > 0); check('only in its box', not out, [q['pos'] for q in out[:5]]); check('and no other monster there', not other, other[:5])
    s = near(saved(W), 'overworld', MONUMENT); check('three elder guardians saved', types(s).get('elder_guardian') == 3, types(s)); common('monument', saved(W), W)


def hut():
    """a witch and a cat come with it, and only witches spawn in its box"""
    g = start('h1'); g.send('chat /time set midnight'); go(g, (HUT[0] + 40, HUT[1]), 90); c = Counter(q['type'] for q in g.ents())
    check('a witch and a cat', (c['witch'], c['cat']) == (1, 1), dict(c)); look_at(g, ['witch'], 'witch'); go(g, (HUT[0] + 40, HUT[1]), 90)
    first = {}
    for _ in range(6):                  # always night; the witches go too, or those around the hut fill the cap
        g.send('chat /time set midnight')
        for k, q in watch(g, 3000, 20, ['cat']).items(): first.setdefault(k, q)
    check('it ends', g.quit() == 0)
    b = around(pieces(W, 'overworld', 'swamp_hut')); l = [q for q in first.values() if q['type'] in MONSTERS and inside(q, [b], 0)]
    print('      the hut %s; first seen in it in 18000 ticks: %s; everywhere: %s' % (b, dict(Counter(q['type'] for q in l)), dict(Counter(q['type'] for q in first.values()))))
    check('witches spawn in the hut', any(q['type'] == 'witch' for q in l)); check('and nothing else', all(q['type'] == 'witch' for q in l), [(q['type'], q['pos']) for q in l])
    s = saved(W); common('hut', s, W); check('the cat is saved', types(near(s, 'overworld', HUT)).get('cat') == 1, types(s))


def quiet(kind, at, y, whole):
    """no monster spawns by itself in its box (whole) or its pieces, as its spawn_overrides say; many do around it"""
    g = start('q1'); g.send('chat /time set midnight'); go(g, at, y); b = around(pieces(W, 'overworld', kind))
    mid = (b[0] + b[3]) // 2, (b[2] + b[5]) // 2; go(g, mid, b[4] + 30)
    boxes = pieces(W, 'overworld', kind); b = around(boxes)
    first = [q for q in watch(g, 1200, 10, []).values() if q['type'] in MONSTERS]; l = [q for q in first if inside(q, [b], -2) and (whole or inside(q, boxes, 0))]
    print('      its box %s, %d pieces; monsters in 1200 ticks: %d around it, %d in %s' % (b, len(boxes), len(first) - len(l), len(l), 'it' if whole else 'its pieces'))
    check('monsters around it', len(first) - len(l) > 0); check('none in it', not l, [(q['type'], q['pos']) for q in l[:6]])
    return g, b


def city():
    g, b = quiet('ancient_city', CITY, 20, True)
    g.send('tp %d %d %d' % ((b[0] + b[3]) // 2, b[1] + 25, (b[2] + b[5]) // 2)); g.wait(3); g.ready(); g.send('chat /effect give @s night_vision 600'); g.look(30, 25); g.wait(3); g.shot('city')
    check('it ends', g.quit() == 0); common('city', saved(W), W)


def chambers():
    """and its trial spawners work: beside one, a player in survival gets its mobs"""
    g, b = quiet('trial_chambers', CHAMBERS, 40, False)
    be = Counter(); spots = []
    for d, c in records(W, 'region'):
        for e in c.get('block_entities', []) if d == 'overworld' else []:
            if all(b[i] <= e['xyz'[i]] <= b[i + 3] for i in range(3)):
                be[e['id'][10:]] += 1
                if e['id'] == 'minecraft:trial_spawner': spots.append((e['x'], e['y'], e['z']))
    print('      block entities:', dict(be)); check('trial spawners and vaults', be['trial_spawner'] > 0 and be['vault'] > 0, dict(be))
    for c in 'difficulty normal', 'effect give @s resistance 600 4', 'effect give @s night_vision 600': g.send('chat /' + c)
    came = {}
    for x, y, z in spots[:6]:
        free = [(x + dx, y + dy, z + dz) for dy in (0, 1, -1, 2) for dx, dz in ((3, 0), (-3, 0), (0, 3), (0, -3), (2, 2), (-2, -2), (4, 1), (-4, -1))]
        g.send('chat /gamemode creative'); g.send('fly 1'); g.send('tp %d %d %d' % (x, y + 3, z)); g.wait(2); g.ready()
        st = g.states([c for f in free for c in (f, (f[0], f[1] + 1, f[2]))])
        free = [f for i, f in enumerate(free) if not st[2 * i] and not st[2 * i + 1]]
        if not free: continue
        old = {q['id'] for q in g.ents()}
        g.send('tp %.1f %d %.1f' % (free[0][0] + .5, free[0][1], free[0][2] + .5)); g.aim(x + .5, y + .5, z + .5); g.send('chat /gamemode survival')
        for _ in range(20):
            g.wait(10); new = [q for q in g.ents() if q['id'] not in old and q['type'] not in LOOSE + ('player',) and math.dist(q['pos'], (x, y, z)) < 12]
            if new: break
        if new: came[(x, y, z)] = [q['type'] for q in new]; g.shot('chambers'); break
    print('      beside a trial spawner:', came); check('its mobs come', bool(came), spots[:6])
    g.send('chat /gamemode creative'); g.wait(2); check('it ends', g.quit() == 0); common('chambers', saved(W), W)


def locate():
    """/locate in the game against the answers a Horizon server gave for this seed; "execute store" waits for its answer, so it can be timed"""
    F = os.path.join(ROOT, 'build/t_sg/located_1234.json')
    if not os.path.exists(F): return print('SKIP  no answers of the Horizon server, test/sg_server.py makes them')
    g = start('l1'); say = lambda t: g.send('chat ' + t)
    def paper(test):
        say('/clear'); g.wait(1); say('/execute %s run give @s paper' % test); g.wait(2); return any(v[0] == 'paper' for v in g.inv().values())
    say('/scoreboard objectives add n dummy'); g.wait(1); g.pos(); wrong, took = [], []
    def ask(name):
        say('/scoreboard players set v n -7'); g.wait(1); g.pos(); t = time.time()
        say('/execute in minecraft:overworld positioned 0 64 0 store result score v n run locate structure ' + name); g.wait(1); g.pos(); took.append((time.time() - t, name[10:]))
    here = [r for r in json.load(open(F)) if r[1] == 'overworld']
    for name, _, x, z, _ in here:
        ask(name); far = math.isqrt(x * x + z * z)
        if not paper('if score v n matches %d' % far): wrong.append((name, far))
    check('%d places as far away as on the server' % len(here), len(here) > 40 and not wrong, wrong)
    print('      ms, the slowest:', ', '.join('%s %.0f' % (n, t * 1000) for t, n in sorted(took, reverse=True)[:6]), '; median %.0f' % (sorted(took)[len(took) // 2][0] * 1000))
    del took[:]; ask('minecraft:ruined_portal_nether'); ask('minecraft:fortress')
    print('      ms, not in this dimension:', ', '.join('%s %.0f' % (n, t * 1000) for t, n in took))
    check('those of the Nether are answered at once', max(took)[0] < 0.1, took)
    check('it ends', g.quit() == 0)


def proto():
    """unfinished chunks of a real Horizon world, with a mineshaft's chest minecart each: they finish here, the carts come once"""
    SRC = 'build/mpserver/sg1/server/world/dimensions/minecraft/overworld/region/r.-1.-1.mca'
    P, CARTS = W, ((-18, -31), (-24, -28))
    if not os.path.exists(SRC): return print('SKIP  no world of the Horizon server with unfinished chunks')
    def carts(l): return Counter(e['LootTableSeed'] for _, e in l if e['id'] == 'minecraft:chest_minecart' and 'LootTableSeed' in e)
    theirs = {(c['xPos'], c['zPos']): c for at in S.places(SRC) for c in [S.chunk_at(SRC, at)] if (c['xPos'], c['zPos']) in CARTS}
    want = carts([(0, e) for c in theirs.values() for e in c['entities']])
    check('two unfinished chunks with a cart', len(want) == 2 and all(c['status'] == 'minecraft:features' for c in theirs.values()), want)
    def session(name, *more):
        g = Game(OUT, P, '--seed', '-9077', '--creative', '--radius', '7', name=name)
        g.send('spawning 0'); g.ready(); g.send('fly 1')
        for x, z in more: go(g, (x * 16 + 8, z * 16 + 8), 120)
        return g.quit()
    # the world is begun far away from them, so that nothing of this region is there yet
    g = Game(OUT, P, '--seed', '-9077', '--creative', '--radius', '4', name='p0'); g.send('spawning 0'); g.send('tp 3000 120 3000'); g.wait(1); g.ready(); g.quit()
    to = os.path.join(P, 'dimensions/minecraft/overworld/region', os.path.basename(SRC))
    if os.path.exists(to): print('      our own r.-1.-1.mca goes, it only holds the first moments at the spawn'); os.unlink(to)
    shutil.copy(SRC, to)
    check('p1 ends', session('p1', *CARTS) == 0); l = saved(P); one = {k: carts(l)[k] for k in want}
    check('each cart once', all(n == 1 for n in one.values()), one)
    done = {(c['xPos'], c['zPos']): c for at in S.places(to) for c in [S.chunk_at(to, at)] if (c['xPos'], c['zPos']) in CARTS}
    check('their chunks are finished', all(c['status'] == 'minecraft:full' for c in done.values()), {k: c['status'] for k, c in done.items()})
    check('and have no list any more', not any(c.get('entities') for c in done.values()))
    check('p2 ends', session('p2', *CARTS) == 0); l = saved(P); two = {k: carts(l)[k] for k in want}
    check('each cart once after reopening', all(n == 1 for n in two.values()), two)


ALL = dict(killed=killed, village=village, outpost=outpost, outpost_loaded=lambda: outpost(True), bastion=bastion, fortress=fortress, fortress_loaded=lambda: fortress(True),
           monument=monument, hut=hut, city=city, chambers=chambers, locate=locate, proto=proto)
os.makedirs(OUT, exist_ok=True)
for p in sys.argv[2:] or [q for q in ALL if q != 'village'] + ['village']:
    t, n = time.time(), len(bad); shutil.rmtree(W, ignore_errors=True); print('-- ' + p, flush=True)
    try: ALL[p]()
    except Dead as e: check(p + ' runs to its end', False, e)
    print('   %s: %d failures, %.0f s' % (p, len(bad) - n, time.time() - t), flush=True)
    if p != 'village': shutil.rmtree(W, ignore_errors=True)
print('e2e_structure: %d failures' % len(bad))
sys.exit(bool(bad))
