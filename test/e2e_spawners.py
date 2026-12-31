"""A level's custom spawners in the real test build: pillager patrols, the wandering trader's visits, cats of a village, sieges;
and what the trader does by itself: it walks to the bell, drinks at dusk and dawn, runs from zombies, leaves in time.
And the bell that shows raiders.
usage: e2e_spawners.py OUTDIR [patrol|trader|life|bell|village]...     exit 0 when every check passed.  E2E_BIN=... picks the test build.
The clocks run a hundred times as fast (`spawning 100`). Numbers: Horizon's patrol.rs, wandering_trader.rs, cat_spawner.rs, village_siege.rs."""
import glob, gzip, math, os, shutil, struct, sys, time, zlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1])
PARTS = [p for p in sys.argv[2:] if p] or ['patrol', 'trader', 'life', 'bell', 'village']
bad, Y, T0 = [], 150, time.time()
S = Y + 1
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
WORLD = os.path.join(OUT, 'world')


def check(name, ok, seen=''):
    print('%5.1f %s  %s%s' % (time.time() - T0, 'ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % str(seen)[:500]), flush=True)
    if not ok: bad.append(name)
def cmd(line, n=1): G.send('chat /' + line); G.wait(n)
def until(what, limit, step=2):
    for n in range(0, limit, step):
        if what(): return n
        G.wait(step)
    return None
def plain(v):
    if isinstance(v, tuple): v = v[1]
    if isinstance(v, dict): return {n: plain(x) for n, x in v.items()}
    return [plain(x) if isinstance(x, tuple) else x for x in v] if isinstance(v, list) else v
def saved(kind):
    r = []
    for f in glob.glob(os.path.join(WORLD, '**', 'entities', '*.mca'), recursive=True):
        b = open(f, 'rb').read()
        for i in range(1024 if len(b) >= 8192 else 0):
            at = struct.unpack_from('>I', b, i * 4)[0] >> 8
            if not at: continue
            n, = struct.unpack_from('>I', b, at * 4096)
            r += plain(nbtfile.read(zlib.decompress(b[at * 4096 + 5:at * 4096 + 4 + n]))).get('Entities', [])
    return [e for e in r if e['id'] == 'minecraft:' + kind]
def clock():
    f = glob.glob(os.path.join(WORLD, '**/wandering_trader.dat'), recursive=True)
    return plain(nbtfile.read(gzip.decompress(open(f[0], 'rb').read())))['data'] if f else {}
def start(name, *args):
    g = Game(OUT, WORLD, *args, name=name); g.ready(); g.send('spawning 0'); return g
def reopen(name, kind=None):
    global G
    check('saved and closed (%s)' % name, G.quit() == 0)
    G = start(name)
    if kind: until(lambda: G.ents(kind), 300, 5)
def clean(): cmd('kill @e[type=!player]', 25); cmd('kill @e[type=!player]', 25)
def flat(e, x=0.5, z=0.5): return math.hypot(e['pos'][0] - x, e['pos'][2] - z)


G = start('first', '--seed', '42', '--creative')
G.send('tp 0.5 %d 0.5' % (Y + 12)); G.ready()
cmd('gamerule advance_time false'); cmd('time set noon'); cmd('difficulty easy')
for x in range(-96, 96, 32):
    for z in range(-96, 96, 32): cmd('fill %d %d %d %d %d %d minecraft:stone' % (x, Y, z, x + 31, Y, z + 31))
G.wait(10); clean(); cmd('tp @s 0.5 %d 0.5' % S)


def patrol():
    G.send('spawning 100'); G.wait(1500)
    check('no patrol before the sixth day', not G.ents('pillager'), G.ents())
    cmd('time set 138000'); G.wait(1500)
    check('and none in the dark', not G.ents('pillager'), G.ents())
    cmd('time set 121000')
    n = until(lambda: G.ents('pillager'), 12000); G.send('spawning 0'); k = G.ents('pillager')
    print('      after %s ticks: %s' % (n, [[round(v) for v in e['pos']] for e in k]))
    check('a patrol of two or three on easy', 2 <= len(k) <= 3, k)
    check('24 to 47 blocks away to both sides', k and 24 <= abs(k[0]['pos'][0]) <= 48 and 24 <= abs(k[0]['pos'][2]) <= 48, k)
    check('close together', all(math.dist(a['pos'], k[0]['pos']) <= 14 for a in k), k)
    if k: G.send('tp %f %d %f' % (k[0]['pos'][0], S, k[0]['pos'][2] - 5)); G.aim(k[0]['pos'][0], S + 1, k[0]['pos'][2]); G.wait(3); G.shot('patrol')
    p = [e['pos'] for e in k]; G.send('tp 0.5 %d 0.5' % S); G.wait(300)
    check('it goes its way', any(math.dist(a, b['pos']) > 5 for a, b in zip(p, G.ents('pillager'))), G.ents('pillager'))
    reopen('patrol', 'pillager'); k = saved('pillager')
    check('one leads it, all patrol', sum(e.get('PatrolLeader', 0) for e in k) == 1 and all(e.get('Patrolling') for e in k), k)
    check('with the banner on its head', [('banner' in str(e.get('equipment', {}).get('head', {}))) == bool(e.get('PatrolLeader')) for e in k] == [True] * len(k), k)
    clean(); cmd('time set noon'); G.send('tp 0.5 %d 0.5' % S)


def trader():
    cmd('setblock 20 %d 8 minecraft:bell' % S); cmd('gamerule spawn_patrols false')
    G.send('spawning 100')
    n = until(lambda: G.ents('wandering_trader'), 30000); G.send('spawning 0'); k = G.ents('wandering_trader')
    print('      after %s ticks: %s' % (n, [[round(v, 1) for v in e['pos']] for e in k]))
    check('a trader comes', len(k) == 1, G.ents())
    if not k: return
    check('within 48 blocks of the bell', max(abs(k[0]['pos'][0] - 20), abs(k[0]['pos'][2] - 8)) <= 48, k)
    d0 = flat(k[0], 20.5, 8.5); way = [d0]
    until(lambda: way.append(flat(G.ents('wandering_trader')[0], 20.5, 8.5)) or way[-1] < 3, 3000, 20)
    check('it walks to the bell', min(way) < 3, way[::5])
    e = G.ents('wandering_trader')[0]['pos']; G.send('tp %f %d %f' % (e[0], S, e[2] - 3)); G.wait(1); e = G.ents('wandering_trader')[0]['pos']; G.aim(e[0], e[1] + 1.4, e[2]); G.wait(1); G.shot('trader')
    G.wait(400); d = [flat(G.ents('wandering_trader')[0], 20.5, 8.5) for _ in range(20) if G.wait(20) or True]
    check('and stays about it', max(d) < 26, d)
    reopen('trader', 'wandering_trader'); e = (saved('wandering_trader') or [{}])[0]
    check('it goes after two days', 48000 - 6000 < e.get('DespawnDelay', 0) < 48000, e)
    check('its home is the bell', e.get('home_pos') == [20, S, 8] and e.get('home_radius') == 16, e)
    check('it has arrived', 'wander_target' not in e, e)
    c = clock(); print('      ', c); check("the clock's file", c.get('spawn_chance') == 25 and 0 < c.get('spawn_delay', 0) <= 24000, c)
    clean()


def life():
    cmd('summon minecraft:wandering_trader 0.5 %d 6.5 {DespawnDelay:60}' % S); G.wait(40)
    check('a short stay', len(G.ents('wandering_trader')) == 1, G.ents()); G.wait(30)
    check('is over in time', not G.ents('wandering_trader'), G.ents())
    cmd('summon minecraft:wandering_trader 0.5 %d 6.5' % S); cmd('summon minecraft:husk 3.5 %d 6.5 {NoAI:1b}' % S)
    d = []
    until(lambda: d.append(math.dist(G.ents('wandering_trader')[0]['pos'], G.ents('husk')[0]['pos'])) or d[-1] > 8, 200, 5)
    check('it runs from a husk', d[-1] > 8, d); cmd('kill @e[type=minecraft:husk]', 25)
    e = G.ents('wandering_trader')[0]['pos']; G.send('tp %f %d %f' % (e[0], S, e[2] - 4)); G.wait(2)
    cmd('attribute @e[type=minecraft:wandering_trader,limit=1] minecraft:movement_speed base set 0')
    e = G.ents('wandering_trader')[0]['pos']; G.aim(e[0], e[1] + 1.4, e[2])
    cmd('time set 18000', 12); G.shot('drinks'); G.wait(50); G.shot('unseen')
    reopen('night', 'wandering_trader'); e = (saved('wandering_trader') or [{}])[0]
    f = {x['id'][10:]: x for x in e.get('active_effects', [])}
    check('at night it drinks itself invisible', 3000 < f.get('invisibility', {}).get('duration', 0) <= 3600, e)
    check('and its hand is empty again', not e.get('equipment', {}).get('mainhand'), e)
    cmd('time set noon', 60); G.shot('seen')
    reopen('day', 'wandering_trader'); e = (saved('wandering_trader') or [{}])[0]
    check('by day milk ends it', not e.get('active_effects'), e)
    clean()


def bell():
    cmd('setblock 0 %d 3 minecraft:bell' % S); G.send('tp 0.5 %d 0.5' % S)
    cmd('summon minecraft:pillager 0.5 %d 20.5 {NoAI:1b}' % S); cmd('summon minecraft:vindicator -20.5 %d 44.5 {NoAI:1b}' % S)
    cmd('summon minecraft:pillager 0.5 %d 60.5 {NoAI:1b}' % S); cmd('summon minecraft:cow 4.5 %d 12.5 {NoAI:1b}' % S)
    G.aim(0.5, S + .6, 3.4); G.wait(2); G.click(RIGHT); G.wait(54); G.look(0, 5); G.wait(1); G.shot('glow')
    reopen('bell', 'pillager')
    f = {k: [('glowing' in str(e.get('active_effects', ''))) for e in sorted(saved(k), key=lambda e: e['Pos'][2])] for k in ('pillager', 'vindicator', 'cow')}
    check('the bell shows raiders within 48 blocks, nobody else', f == {'pillager': [True, False], 'vindicator': [True], 'cow': [False]}, f)
    cmd('setblock 0 %d 3 minecraft:air' % S); clean()


def village():
    G.send('tp 0.5 %d 0.5' % S)
    for i in range(6):
        x, z = (-20, -4, 12)[i % 3], (-14, 12)[i // 3]
        cmd('setblock %d %d %d minecraft:red_bed[part=foot,facing=east]' % (x, S, z)); cmd('setblock %d %d %d minecraft:red_bed[part=head,facing=east]' % (x + 1, S, z))
        cmd('summon minecraft:villager %d.5 %d %d.5' % (x, S, z + 2))
    G.wait(400); cmd('gamerule spawn_patrols false'); cmd('gamerule spawn_wandering_traders false')
    G.send('spawning 100'); n = until(lambda: G.ents('cat'), 6000); k = G.ents('cat')
    print('      a cat after %s ticks: %s' % (n, [[round(v) for v in e['pos']] for e in k]))
    check('a cat comes to six beds', len(k) == 1, G.ents())
    check('8 to 31 blocks away to both sides', k and all(7 <= abs(v) <= 33 for v in k[0]['pos'][::2]), k)
    # a new one needs fewer than five within 48 blocks of ITS place; on the other side of the player there may be more
    old, most = {e['id'] for e in k}, 0
    for _ in range(750):
        G.wait(2); k = G.ents('cat')
        for e in (e for e in k if e['id'] not in old):
            old.add(e['id']); most = max(most, sum(o is not e and max(abs(o['pos'][i] - e['pos'][i]) for i in (0, 2)) < 47 for o in k))
    print('      %d cats, the last came to at most %d others' % (len(k), most)); check('a cat comes to at most four others', len(k) >= 5 and most == 4, (len(k), most))
    if k: e = k[0]['pos']; G.send('tp %f %d %f' % (e[0], S, e[2] - 3)); G.wait(1); e = G.ents('cat')[0]['pos']; G.aim(e[0], e[1] + .3, e[2]); G.wait(1); G.shot('cat')
    cmd('kill @e[type=minecraft:cat]'); G.send('spawning 2'); G.send('tp 0.5 %d 0.5' % S)
    cmd('gamemode creative'); seen, tries = {}, 0
    while tries < 150 and not seen:
        tries += 1; cmd('time set 1000', 2); cmd('time set 18000'); cmd('time set 18001', 4)
        seen = {e['id']: e['pos'] for e in G.ents('zombie')}
    for _ in range(60): G.wait(2); seen = {**{e['id']: e['pos'] for e in G.ents('zombie')}, **seen}
    print('      a siege in night %d, %d zombies' % (tries, len(seen)))
    check('a siege of up to twenty zombies', 10 <= len(seen) <= 20, seen)
    m = [sum(p[i] for p in seen.values()) / max(len(seen), 1) for i in (0, 2)]
    check('they come from one place', all(abs(p[0] - m[0]) < 17 and abs(p[2] - m[1]) < 17 for p in seen.values()), seen)
    if seen: G.send('tp %f %d %f' % (m[0], S + 4, m[1] - 14)); G.aim(m[0], S, m[1]); G.wait(2); G.shot('siege')
    G.wait(400); check('and no more that night', not {e['id'] for e in G.ents('zombie')} - set(seen), len(G.ents('zombie')))
    cmd('time set 1000'); clean()


for part in PARTS: globals()[part]()
check('it quits cleanly', G.quit() == 0)
print('%d checks failed: %s' % (len(bad), bad) if bad else 'all passed'); sys.exit(bool(bad))
