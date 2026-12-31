"""Vehicles in the real test build, with the keys and buttons of a player: a pool in the air, 17 wide and 60 long.
usage: E2E_BIN=<copy of the test build> e2e_vehicle.py OUTDIR [PART..]     exit 0 when every check passed
Parts: boat break save land chest mobs; minecarts: ride pick hopper power tnt cartsave"""
import glob, gzip, json, os, shutil, struct, sys, zlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1])
bad = []
PARTS = sys.argv[2:]
def part(n): return not PARTS or n in PARTS
Y = 150                                 # the bottom of the pool; the water's surface is at Y + 3 - 1/9
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
G = Game(OUT, os.path.join(OUT, 'world'), '--seed', '42', '--creative', name='vehicle')


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok:
        bad.append(name)


def cmd(line): G.send('chat /' + line)
def ents(kind): return [e for e in G.ents(kind) if e['pos'][1] > Y - 8]
def near(a, b, d): return abs(a - b) <= d
def hold(item, n=1): cmd('clear'); cmd('give @s minecraft:%s %d' % (item, n)); G.tap(DIGITS[0]); G.wait(2)
def use(x, y, z, wait=3): G.aim(x, y, z); G.wait(1); G.click(RIGHT); G.wait(wait)
def left(): return [(i, n) for i, n, _ in G.inv().values()]


def fresh(mode='survival'):
    if G.screen(): G.tap(ESC); G.wait(2)
    G.input(0)
    cmd('gamemode creative'); cmd('time set noon'); G.send('fly 1'); G.send('tp 8.5 %d 3.5' % (Y + 9)); G.ready()
    cmd('kill @e[type=!player]')
    cmd('fill 0 %d 0 16 %d 60 minecraft:stone' % (Y, Y)); cmd('fill 0 %d 0 16 %d 60 minecraft:stone' % (Y + 1, Y + 2))
    cmd('fill 1 %d 4 15 %d 59 minecraft:water' % (Y + 1, Y + 2)); cmd('fill 0 %d 0 16 %d 60 minecraft:air' % (Y + 3, Y + 9))
    cmd('clear'); G.send('fly 0'); G.send('tp 8.5 %d 3.5' % (Y + 3)); G.wait(5); G.look(0, 30); cmd('gamemode ' + mode); G.wait(3)


SURF = Y + 3 - 1 / 9


def boat():
    print('-- a boat on the water')
    fresh(); hold('oak_boat', 2)
    use(8.5, SURF, 6.0)
    b = ents('oak_boat')
    check('a click puts it down', len(b) == 1, b)
    check('one is used up', left() == [('oak_boat', 1)] or left() == [('minecraft:oak_boat', 1)], left())
    if not b: return
    check('where the look met the water', near(b[0]['pos'][0], 8.5, .05) and near(b[0]['pos'][2], 6.0, .1) and near(b[0]['pos'][1], SURF, .4), b)
    G.shot('boat')
    G.wait(20)
    p = ents('oak_boat')[0]['pos']
    use(p[0], p[1] + .3, p[2])
    q, p = G.pos(), ents('oak_boat')[0]['pos']
    check('a click gets in', near(q[0], p[0], .01) and near(q[2], p[2], .01) and q[1] < SURF + .3, (q, p))
    G.look(0, 10); G.wait(2); G.shot('aboard')
    G.input(FWD); G.wait(60)
    a = G.pos(); G.wait(10); c = G.pos()
    check('forward', c[2] > 20, c)
    check('8 blocks a second', near((c[2] - a[2]) / 10, .4, .002), (c[2] - a[2]) / 10)
    G.input(FWD | STRAFE_L); G.wait(1); G.shot('turning'); G.wait(9); d = G.pos()
    check('to the left', d[0] > c[0] + .2, (c, d))
    p = ents('oak_boat')[0]['pos']; q = G.pos()
    check('the player is where the boat is', math.dist(p, q) < .5, (p, q))
    G.input(0); G.wait(40)
    n = len(ents('oak_boat')); G.look(0, 60); G.click(RIGHT); G.click(LEFT); G.wait(3)
    check('a click aboard does nothing to the boat', len(ents('oak_boat')) >= 1 and math.dist(G.pos(), ents('oak_boat')[0]['pos']) < .5, ents('oak_boat'))
    G.input(SNEAK); G.wait(1); G.input(0); G.wait(15)
    q = G.pos(); p = min((e['pos'] for e in ents('oak_boat')), key=lambda e: math.dist(e, q))
    check('sneaking gets out, on top of the boat', near(q[1], p[1] + .5625, .02) and math.dist(p, q) < 1.2, (q, p))
    G.look(0, 60); G.wait(2); G.shot('on_top')
    G.input(FWD); G.wait(15); G.input(0); G.wait(10)
    check('and one can walk off it', G.pos()[1] < p[1] + .3, (G.pos(), p))


def break_():
    print('-- blows')
    fresh(); hold('spruce_boat'); use(8.5, SURF, 6.0); G.wait(10)
    n = 0
    while ents('spruce_boat') and n < 40:     # each blow 10, wearing off by 1 a tick
        p = ents('spruce_boat')[0]['pos']; G.aim(p[0], p[1] + .3, p[2]); G.wait(1); G.click(LEFT); G.wait(2); n += 1
    check('fists break it', not ents('spruce_boat') and n > 1, n)
    G.wait(5)
    check('it drops its item', len(ents('item')) == 1 or 'spruce_boat' in str(left()), (ents('item'), left()))
    fresh('creative'); hold('birch_boat'); use(8.5, SURF, 6.0); G.wait(5)
    check('creative keeps the item', 'birch_boat' in str(left()), left())
    p = ents('birch_boat')[0]['pos']; G.aim(p[0], p[1] + .3, p[2]); G.wait(1); G.click(LEFT); G.wait(3)
    check('one blow in creative, no item', not ents('birch_boat') and not ents('item'), (ents('birch_boat'), ents('item')))


def by(how):
    """Centimetres of the statistics file"""
    f = glob.glob(os.path.join(OUT, 'world/players/stats/*.json'))
    return json.load(open(f[0]))['stats'].get('minecraft:custom', {}).get('minecraft:%s_one_cm' % how, 0) if f else 0


def save():
    global G
    print('-- saved')
    fresh(); hold('bamboo_raft'); use(8.5, SURF, 6.5); G.wait(30)
    p = ents('bamboo_raft')[0]['pos']
    G.input(0)
    check('saved and closed', G.quit() == 0)
    was = by('boat'), by('walk_on_water')
    G = Game(OUT, os.path.join(OUT, 'world'), name='vehicle2'); G.ready(); G.wait(20)
    r = ents('bamboo_raft')
    check('the raft is still there', len(r) == 1 and math.dist(r[0]['pos'], p) < .1, (r, p))
    if not r: return
    p = r[0]['pos']; use(p[0], p[1] + .3, p[2])
    G.input(FWD); G.wait(30); G.input(0)
    check('and can be rowed', G.pos()[2] > p[2] + 5, G.pos())
    G.wait(60); G.last = G.pos()[2]
    G.shot('raft')
    check('saved and closed aboard', G.quit() == 0)
    c, w = by('boat') - was[0], by('walk_on_water') - was[1]; d = (G.last - p[2]) * 100
    check('the way counts as one by boat', abs(c - d) < 100 and w <= 0, (c, d, w))
    G = Game(OUT, os.path.join(OUT, 'world'), name='vehicle3'); G.ready(); G.wait(20)
    check('one raft, not two', len(ents('bamboo_raft')) == 1, ents('bamboo_raft'))


def land():
    print('-- on land')
    fresh(); cmd('fill 0 %d 0 16 %d 60 minecraft:stone' % (Y + 1, Y + 2)); G.wait(3)
    hold('cherry_chest_boat'); use(8.5, Y + 3, 6.0); G.wait(5)
    b = ents('cherry_chest_boat')
    check('a chest boat on the ground', len(b) == 1 and near(b[0]['pos'][1], Y + 3, .001), b)
    if not b: return
    p = b[0]['pos']; use(p[0], p[1] + .3, p[2])
    check('one gets in', math.dist(G.pos(), p) < .6, (G.pos(), p))
    G.input(FWD); G.wait(40); G.input(0)
    z = G.pos()[2]
    check('it crawls on stone', p[2] + .5 < z < p[2] + 8, (p, z))
    G.look(0, 20); G.shot('land')
    G.input(SNEAK); G.wait(1); G.input(0); G.wait(5)
    check('gets out beside it', near(G.pos()[1], Y + 3, .001), G.pos())
    p = ents('cherry_chest_boat')[0]['pos']; q = G.pos()
    d = max(abs(p[0] - q[0]), abs(p[2] - q[2]))
    check('and out of its box', d > .6875 + .3 - .01, (p, q))
    G.aim(*p); G.input(FWD | SPRINT); G.wait(15); G.input(0)
    q = G.pos(); p = ents('cherry_chest_boat')[0]['pos']
    check('a boat is solid', max(abs(p[0] - q[0]), abs(p[2] - q[2])) > .6875 + .3 - .01, (p, q))


def plain(v):
    """nbtfile's (type, value) pairs without the types"""
    if isinstance(v, tuple): v = v[1]
    if isinstance(v, dict): return {n: plain(x) for n, x in v.items()}
    return [plain(x) if isinstance(x, tuple) else x for x in v] if isinstance(v, list) else v


def saved():
    """Every entity of the saved world, in the order of the files"""
    r = []
    for f in sorted(glob.glob(os.path.join(OUT, 'world/**/entities/*.mca'), recursive=True)):
        d = open(f, 'rb').read()
        for i in range(1024 if len(d) >= 8192 else 0):
            at = struct.unpack_from('>I', d, i * 4)[0] >> 8
            if at:
                n, kind = struct.unpack_from('>IB', d, at * 4096)
                b = d[at * 4096 + 5:at * 4096 + 4 + n]
                r += plain(nbtfile.read(zlib.decompress(b) if kind == 2 else gzip.decompress(b) if kind == 1 else b))['Entities']
    return r


def player(): return plain(nbtfile.read(gzip.open(glob.glob(os.path.join(OUT, 'world/players/data/*.dat'))[0]).read()))
def reopen(name):
    global G
    G.input(0)
    if G.screen(): G.tap(ESC); G.wait(1)
    check('saved and closed', G.quit() == 0)
    G = Game(OUT, os.path.join(OUT, 'world'), name=name); G.ready(); G.wait(5)
def sneak_use(x, y, z): G.aim(x, y, z); G.input(SNEAK); G.wait(2); G.click(RIGHT); G.input(0); G.wait(2)


def chest():
    print('-- a boat with a chest')
    fresh(); cmd('fill 0 %d 0 16 %d 60 minecraft:stone' % (Y + 1, Y + 2)); G.wait(3)
    hold('oak_chest_boat'); use(8.5, Y + 3, 6.0); G.wait(5)
    b = ents('oak_chest_boat')
    check('it stands there', len(b) == 1, b)
    if not b: return
    p = b[0]['pos']; cmd('clear'); cmd('give @s minecraft:diamond 40'); cmd('give @s minecraft:iron_sword'); G.wait(2)
    sneak_use(p[0], p[1] + .3, p[2])
    m = G.menu()
    check('sneaking opens its chest', G.screen() and m['open'] and m['kind'] == 2, m)
    G.shot('chest')
    G.press('chest', 54, mods=SHIFT); G.press('chest', 55, mods=SHIFT); G.wait(1)
    m = G.menu()
    check('things go in', sorted(m['slots'].get(i, ('',))[0] for i in (0, 1)) == ['diamond', 'iron_sword'], m)
    G.tap(ESC); G.wait(2)
    check('closed', not G.menu()['open'], G.menu())
    use(p[0], p[1] + .3, p[2])
    check('a click without sneaking gets in', math.dist(G.pos(), p) < .6, (G.pos(), p))
    G.tap(KEY_E); G.wait(2); m = G.menu()
    check('the inventory key opens the chest aboard', m['open'] and m['kind'] == 2 and m['slots'].get(0, ('',))[0] == 'diamond', m)
    G.tap(ESC); G.wait(2)
    reopen('chest2')
    b = ents('oak_chest_boat'); p = b[0]['pos'] if b else (0, 0, 0)
    check('there once, with the player aboard', len(b) == 1 and math.dist(G.pos(), p) < .6, (b, G.pos()))
    v = player().get('RootVehicle')
    check('saved with the player', bool(v) and v['Entity']['id'] == 'minecraft:oak_chest_boat' and len(v['Entity'].get('Items', [])) == 2, v)
    check('and not in its chunk too', not [e for e in saved() if 'boat' in e['id']], saved())
    G.tap(KEY_E); G.wait(2); m = G.menu()
    check('the things are still in it', {i: s[:2] for i, s in m['slots'].items() if i < 27} == {0: ('diamond', 40), 1: ('iron_sword', 1)}, m)
    G.tap(ESC); G.wait(2); G.input(SNEAK); G.wait(1); G.input(0); G.wait(10)
    check('one gets out', math.dist(G.pos(), p) > .6, (G.pos(), p))
    reopen('chest3')
    b = ents('oak_chest_boat')
    check('one boat in the chunk', len(b) == 1 and not player().get('RootVehicle'), (b, player().get('RootVehicle')))
    if not b: return
    p = b[0]['pos']; sneak_use(p[0], p[1] + .3, p[2]); m = G.menu()
    check('with its things', {i: s[:2] for i, s in m['slots'].items() if i < 27} == {0: ('diamond', 40), 1: ('iron_sword', 1)}, m)
    G.send('tp %f %f %f' % (p[0] + 12, p[1], p[2])); G.wait(3)
    check('far away the chest closes', not G.menu()['open'], G.menu())
    cmd('tp @s %f %f %f' % (p[0], p[1], p[2] - 2.5)); G.wait(5); cmd('gamemode creative'); G.wait(2)
    G.aim(p[0], p[1] + .3, p[2]); G.wait(1); G.click(LEFT); G.wait(3)
    gone = not ents('oak_chest_boat')
    for i in range(20):                    # the stacks fly apart and may join again: what arrives counts
        it = ents('item')
        if not it: break
        q = it[0]['pos']; cmd('tp @s %f %f %f' % (q[0], q[1], q[2])); G.wait(8)
    check('broken in creative its things fall out', gone and G.count('diamond') == 40 and G.count('iron_sword') == 1, (it, G.inv()))
    # a loot table is drawn when somebody looks
    cmd('kill @e[type=item]'); cmd('gamemode survival'); cmd('clear')
    cmd('summon minecraft:birch_chest_boat %.1f %d %.1f {LootTable:"minecraft:chests/simple_dungeon",LootTableSeed:5L}' % (8.5, Y + 3, 6.0)); G.wait(3)
    cmd('tp @s 8.5 %d 3.5' % (Y + 3)); G.wait(3)
    sneak_use(8.5, Y + 3.3, 6.0); m = G.menu()
    n = {i: s[:2] for i, s in m['slots'].items() if i < 27}
    check('a loot table fills it', m['open'] and len(n) > 3, m)
    G.shot('loot'); G.tap(ESC); G.wait(1)
    G.send('save'); G.wait(20)
    e = [e for e in saved() if e['id'] == 'minecraft:birch_chest_boat']
    check('and is gone from the save', len(e) == 1 and 'LootTable' not in e[0] and len(e[0].get('Items', [])) == len(n), e)


def mobs():
    print('-- mobs in boats')
    fresh('creative'); cmd('fill 0 %d 0 16 %d 60 minecraft:stone' % (Y + 1, Y + 2)); G.wait(3)
    at = (8.5, Y + 3, 8.0)
    cmd('summon minecraft:oak_boat %.1f %d %.1f' % at); cmd('summon minecraft:pig %.1f %d %.1f' % at); G.wait(5)
    b, p = ents('oak_boat'), ents('pig')
    check('a pig that touches a boat gets in', len(p) == 1 and near(p[0]['pos'][0], b[0]['pos'][0], .02) and near(p[0]['pos'][2], b[0]['pos'][2], .02), (b, p))
    G.aim(*at); G.wait(1); G.shot('pig')
    G.wait(100); q = ents('pig')
    check('and stays', math.dist(q[0]['pos'], p[0]['pos']) < .05, (p, q))
    cmd('summon minecraft:pig %.1f %d %.1f' % at); G.wait(5); q = ents('pig')
    check('a second one beside it', len(q) == 2 and near(math.dist(q[0]['pos'], q[1]['pos']), .8, .25), q)
    G.shot('two_pigs')
    cmd('summon minecraft:pig 8.2 %d 8.0' % (Y + 3)); G.wait(20); q = ents('pig'); b = ents('oak_boat')[0]['pos']
    out = [e for e in q if math.hypot(e['pos'][0] - b[0], e['pos'][2] - b[2]) > .7]
    check('no room for a third', len(out) == 1, (q, b))
    G.send('save'); G.wait(20)
    e = [e for e in saved() if e['id'] == 'minecraft:oak_boat']
    check('they are saved inside the boat', len(e) == 1 and [k['id'] for k in e[0].get('Passengers', [])] == ['minecraft:pig'] * 2, e)
    check('and not beside it too', len([e for e in saved() if e['id'] == 'minecraft:pig' and e['Pos'][1] > Y]) == 1)
    reopen('mobs2'); q = ents('pig'); b = ents('oak_boat')
    check('three pigs after loading', len(q) == 3 and len(b) == 1, (q, b))
    if not b: return
    inn = [e for e in q if math.hypot(e['pos'][0] - b[0]['pos'][0], e['pos'][2] - b[0]['pos'][2]) < .7]
    G.wait(40)
    check('two of them aboard', len(inn) == 2, (q, b))
    p = b[0]['pos']; G.send('tp %f %f %f' % (p[0] + 3, p[1], p[2])); G.wait(3); G.aim(p[0] + .6, p[1] + .2, p[2]); G.wait(1); G.click(LEFT); G.wait(5)
    G.wait(100); q2 = ents('pig')
    check('broken, they walk again', not ents('oak_boat') and len(q2) == 3 and sum(math.dist(a['pos'], b['pos']) > .3 for a, b in zip(q, q2)) >= 1, (ents('oak_boat'), q, q2))
    # with the player
    cmd('kill @e[type=!player]'); G.wait(25)
    cmd('summon minecraft:oak_boat %.1f %d %.1f' % at); cmd('summon minecraft:cow %.1f %d %.1f' % at); G.wait(5)
    G.send('tp 8.5 %d 5.5' % (Y + 3)); G.wait(3); G.aim(at[0], at[1] + .3, at[2] - .5); G.wait(1); G.click(RIGHT); G.wait(3)
    b = ents('oak_boat')[0]['pos']
    check('the player gets in with a cow', math.dist(G.pos(), b) < .7 and G.pos() != b, (G.pos(), b))
    G.look(0, 10); G.wait(3); G.input(FWD); G.wait(40); G.input(0); G.wait(2)
    b, c = ents('oak_boat')[0]['pos'], ents('cow')[0]['pos']
    check('and rows it along', b[2] > at[2] + .5 and math.dist(b, c) < .8 and math.dist(b, G.pos()) < .8, (b, c, G.pos()))
    G.shot('with_cow')
    reopen('mobs3'); G.wait(3)
    b, c = ents('oak_boat'), ents('cow')
    check('all three after loading', len(b) == 1 and len(c) == 1 and math.dist(b[0]['pos'], c[0]['pos']) < .8 and math.dist(b[0]['pos'], G.pos()) < .8, (b, c, G.pos()))
    G.look(0, 10); z = G.pos()[2]; G.input(FWD); G.wait(40); G.input(0); G.wait(2)
    check('and it can be rowed', G.pos()[2] > z + .5, (z, G.pos()))
    G.input(SNEAK); G.wait(1); G.input(0); G.wait(5)
    check('the cow stays when the player gets out', math.dist(ents('oak_boat')[0]['pos'], ents('cow')[0]['pos']) < .5, (ents('oak_boat'), ents('cow')))
    cmd('kill @e[type=!player]'); G.wait(25)
    cmd('summon minecraft:oak_boat %.1f %d %.1f {Passengers:[{id:"minecraft:zombie"},{id:"minecraft:creeper"}]}' % at); G.wait(3)
    b, z, c = ents('oak_boat'), ents('zombie'), ents('creeper')
    check('summon with passengers', len(b) == len(z) == len(c) == 1 and math.dist(z[0]['pos'], b[0]['pos']) < .8 and math.dist(c[0]['pos'], b[0]['pos']) < .8, (b, z, c))
    cmd('kill @e[type=!player]')


R = Y + 3                               # rails lie on the stone of the pool's rim, filled in


def dry(mode='survival'):
    fresh(mode); cmd('fill 0 %d 0 16 %d 60 minecraft:stone' % (Y + 1, Y + 2)); G.wait(2); cmd('kill @e[type=item]'); cmd('clear'); G.wait(1)
def rails(z0, z1, x=8, kind='rail', on=False):
    if on: cmd('fill %d %d %d %d %d %d minecraft:redstone_block' % (x, R - 1, z0, x, R - 1, z1))
    cmd('fill %d %d %d %d %d %d minecraft:%s[shape=north_south]' % (x, R, z0, x, R, z1, kind)); G.wait(2)
def cart(kind='minecart', z=6, x=8, nbt=''): cmd(('summon minecraft:%s %.1f %.4f %.1f %s' % (kind, x + .5, R + .0625, z + .5, nbt)).strip()); G.wait(2)
def one(kind='minecart'): e = ents(kind); return e[0]['pos'] if e else (0, 0, 0)
def by_cart(): G.send('save'); G.wait(20); return by('minecart')


def ride():
    print('-- a minecart on rails')
    dry(); rails(5, 20); rails(21, 24, kind='powered_rail', on=True); rails(25, 40)
    cmd('setblock 8 %d 41 minecraft:rail[shape=north_west]' % R); cmd('fill 1 %d 41 7 %d 41 minecraft:rail[shape=east_west]' % (R, R)); cmd('setblock 0 %d 41 minecraft:stone' % R)
    hold('minecart', 2); use(8.5, R + .05, 6.5); c = ents('minecart')
    check('a click puts it on the rail', len(c) == 1 and math.dist(c[0]['pos'], (8.5, R + .0625, 6.5)) < .01, c)
    check('one is used up', [n for _, n in left()] == [1], left())
    use(10.5, R, 6.5)
    check('not on the floor', len(ents('minecart')) == 1 and [n for _, n in left()] == [1], (ents('minecart'), left()))
    G.shot('cart'); was = by_cart()
    use(8.5, R + .4, 6.5); q = G.pos()
    check('a click gets in', near(q[0], 8.5, .01) and near(q[2], 6.5, .01) and q[1] < R + .3, q)
    G.look(0, 10); G.wait(2); G.input(FWD); G.wait(60); q = G.pos()
    check('a rider can push it slowly', q[2] > 6.6 and math.dist(q, one()) < .6, (q, one()))
    G.wait(250); G.look(20, 55); G.wait(2); G.shot('riding'); G.look(0, 10); G.wait(48)
    for i in range(20):
        if G.pos()[0] < 7.5: break
        G.wait(20)
    G.input(0); G.wait(40); q = G.pos()
    check('the powered rails bring it round the bend', q[0] < 7 and near(q[2], 41.5, .01), q)
    check('and the player with it', math.dist(q, one()) < .6, (q, one()))
    G.wait(60); q = one(); G.input(SNEAK); G.wait(1); G.input(0); G.wait(10); p = G.pos()
    check('sneaking gets out beside it', .5 < math.hypot(p[0] - q[0], p[2] - q[2]) < 2 and near(p[1], R, .1), (p, q))
    n = by_cart() - was
    check('the way counts as one by minecart', near(n, (34.5 + 8.5 - q[0]) * 100, 300), n)
    G.send('tp 14.5 %d 10.5' % R)
    # over a hill at the speed of a powered rail
    dry(); rails(5, 9, kind='powered_rail', on=True); cmd('setblock 8 %d 4 minecraft:stone' % R)
    cmd('fill 8 %d 11 8 %d 14 minecraft:stone' % (R, R)); cmd('setblock 8 %d 10 minecraft:rail[shape=ascending_south]' % R); cmd('fill 8 %d 11 8 %d 14 minecraft:rail[shape=north_south]' % (R + 1, R + 1))
    cmd('setblock 8 %d 15 minecraft:rail[shape=ascending_north]' % R); rails(16, 30); G.wait(3)
    cart(z=5); top = 0
    for i in range(60):
        G.wait(4); c = one(); top = max(top, c[1])
        if i == 5: G.look(0, 30); G.shot('hill')
        if c[2] > 20: break
    check('it starts at the block and goes over the hill', c[2] > 20 and near(top, R + 1.0625, .1), (c, top))


def pick():
    print('-- pushed, broken, with mobs')
    dry(); rails(5, 30); cart(z=8); G.send('tp 8.5 %d 5.5' % R); G.wait(3); G.look(0, 0); G.input(FWD); G.wait(25); G.input(0); c = one()
    check('a player who walks into it pushes it', c[2] > 9, c)
    cmd('kill @e[type=!player]'); cart(z=8); cmd('clear'); G.send('tp 10.5 %d 8.5' % R); G.wait(3)
    c = one(); G.aim(c[0], c[1] + .3, c[2]); G.wait(1)
    for i in range(20):                    # each blow 10, wearing off by 1 a tick; past 40 it breaks
        if not ents('minecart'): break
        G.click(LEFT); G.wait(2)
    G.wait(5); check('hit it breaks and drops itself', not ents('minecart') and ([e for e in ents('item')] or G.count('minecart') == 1), (ents('minecart'), ents('item'), left()))
    cmd('kill @e[type=!player]'); G.send('tp 3.5 %d 12.5' % R)
    cmd('summon minecraft:pig 8.5 %d 14.5 {NoAI:1b}' % R); cart(z=9, nbt='{Motion:[0.0d,0.0d,0.4d]}'); G.wait(40); p, c = one('pig'), one()
    check('a rolling cart takes a pig along', c[2] > 14.6 and math.dist(p, c) < .4, (p, c))
    G.aim(*c); G.wait(1); G.shot('pig_cart')
    cart('chest_minecart', z=25); cart(z=21, nbt='{Motion:[0.0d,0.0d,0.4d]}'); G.wait(30); z = one('chest_minecart')[2]
    check('one cart pushes another', z > 25.6, z)


def hopper():
    print('-- chest and hopper carts')
    dry(); rails(5, 9); cart('chest_minecart', z=6); G.send('tp 10.5 %d 6.5' % R); cmd('clear'); cmd('give @s minecraft:diamond 40'); G.wait(3)
    use(8.5, R + .4, 6.5); m = G.menu()
    check('a click opens the chest', m['open'] and m['kind'] == 2, m)
    G.press('chest', 54, mods=SHIFT); G.wait(1); G.shot('chest_cart'); m = G.menu(); check('things go in', m['slots'].get(0, ('',))[0] == 'diamond', m); G.tap(ESC); G.wait(2)
    # a hopper below takes from the chest cart, one above fills a hopper cart
    cmd('setblock 8 %d 6 minecraft:hopper[facing=down]' % (R - 1)); G.wait(90)
    G.send('save'); G.wait(20); e = [e for e in saved() if e['id'] == 'minecraft:chest_minecart']
    n = sum(i['count'] for i in e[0].get('Items', [])) if e else -1
    check('a hopper under the rail empties it', 20 < n < 36, e)
    cmd('kill @e[type=!player]'); cmd('setblock 8 %d 6 minecraft:stone' % (R - 1)); cmd('kill @e[type=item]')
    cmd('setblock 8 %d 8 minecraft:chest{Items:[{Slot:0b,id:"minecraft:apple",count:12}]}' % (R + 1)); cart('hopper_minecart', z=8); G.wait(30)
    G.send('tp 10.5 %d 8.5' % R); G.wait(2); use(8.5, R + .4, 8.5); m = G.menu(); top = {i: v[:2] for i, v in m['slots'].items() if i < 5}
    check('a hopper cart takes from the chest above', m['open'] and top == {0: ('apple', 12)}, m)
    G.shot('hopper_cart'); G.tap(ESC); G.wait(2)
    cmd('setblock 8 %d 8 minecraft:air' % (R + 1)); cmd('summon minecraft:item 8.5 %.1f 8.5 {Item:{id:"minecraft:stick",count:5}}' % (R + 1.2)); G.wait(20)
    use(8.5, R + .4, 8.5); m = G.menu(); check('and what lies on it', m['slots'].get(1, ('',))[0] == 'stick', m); G.tap(ESC); G.wait(1)
    cmd('kill @e[type=!player]'); cmd('kill @e[type=item]'); cmd('setblock 8 %d 8 minecraft:hopper[facing=down]{Items:[{Slot:0b,id:"minecraft:apple",count:3}]}' % (R + 1)); cart('chest_minecart', z=8); G.wait(40)
    use(8.5, R + .4, 8.5); m = G.menu(); check('a hopper above fills a chest cart', m['slots'].get(0, ('',))[:2] == ('apple', 3), m); G.tap(ESC)
    # an activator rail that is on switches the hopper cart off
    cmd('kill @e[type=!player]'); rails(12, 14, kind='activator_rail', on=True); cart('hopper_minecart', z=13); G.wait(4)
    cmd('summon minecraft:item 8.5 %.1f 13.5 {Item:{id:"minecraft:stick",count:5}}' % (R + 1.2)); G.wait(40)
    check('switched off it takes nothing', len(ents('item')) == 1, ents('item'))


def power():
    print('-- the furnace cart')
    dry(); rails(5, 50); cart('furnace_minecart', z=8); hold('coal', 3); G.send('tp 8.5 %d 5.8' % R); G.wait(3)
    use(8.5, R + .4, 8.2); G.wait(3)
    check('takes coal', G.count('coal') == 2, left())
    G.wait(20); G.aim(*one('furnace_minecart')); G.wait(1); G.shot('furnace'); a = one('furnace_minecart'); G.wait(40); b = one('furnace_minecart')
    check('and drives away from the player', b[2] > a[2] + 3, (a, b))
    G.send('save'); G.wait(20); e = [e for e in saved() if e['id'] == 'minecraft:furnace_minecart']
    check('its fuel is saved', len(e) == 1 and 3300 < e[0].get('Fuel', 0) < 3600, e)


def tnt():
    print('-- the TNT cart')
    dry(); rails(5, 9); rails(10, 12, kind='activator_rail', on=True); rails(13, 16); G.send('tp 3.5 %d 25.5' % R)
    cart('tnt_minecart', z=7, nbt='{Motion:[0.0d,0.0d,0.3d]}'); G.wait(30)
    check('is still there while the fuse burns', len(ents('tnt_minecart')) == 1, ents('tnt_minecart'))
    G.aim(*one('tnt_minecart')); G.wait(1); G.shot('tnt'); G.wait(90)
    check('the activator rail sets it off', not ents('tnt_minecart'), ents('tnt_minecart'))
    at = [(x, R - 1, z) for x in range(4, 13) for z in range(7, 20)]; n = dict(zip(at, G.states(at)));
    check('it makes a hole but spares what lies under rails', sum(v == 0 for v in n.values()) > 5 and not any(v == 0 and G.state(p[0], R, p[2]) for p, v in n.items()), [p for p, v in n.items() if v == 0]); G.send('tp 8.5 %d 22.5' % (R + 4)); G.wait(5); G.aim(8.5, R, 13.5); G.wait(2); G.shot('crater')
    dry('creative'); rails(5, 9); cart('tnt_minecart', z=7); G.send('tp 8.5 %d 3.5' % R); G.wait(3); G.wait(20)
    check('without that it stays', len(ents('tnt_minecart')) == 1, ents('tnt_minecart'))


def cartsave():
    print('-- saved')
    dry(); rails(5, 30); cart(z=8); cart('chest_minecart', z=15, nbt='{Items:[{Slot:3b,id:"minecraft:apple",count:7}]}'); cart('hopper_minecart', z=20)
    G.send('tp 10.5 %d 8.5' % R); G.wait(3); use(8.5, R + .4, 8.5); reopen('cart2'); c = ents('minecart')
    check('the player sits in the cart after loading', len(c) == 1 and math.dist(G.pos(), c[0]['pos']) < .6, (G.pos(), c))
    check('the others are there once', len(ents('chest_minecart')) == len(ents('hopper_minecart')) == 1, (ents('chest_minecart'), ents('hopper_minecart')))
    v = player().get('RootVehicle'); check('saved with the player', bool(v) and v['Entity']['id'] == 'minecraft:minecart', v)
    G.look(0, 0); z = G.pos()[2]; G.input(FWD); G.wait(80); G.input(0); check('and can be moved', G.pos()[2] > z + .2, (z, G.pos()))
    G.input(SNEAK); G.wait(1); G.input(0); G.wait(5); G.send('tp 10.5 %d 15.5' % R); G.wait(3); use(8.5, R + .4, 15.5); m = G.menu()
    check('the chest still has its things', m['slots'].get(3, ('',))[:2] == ('apple', 7), m)


G.ready(); G.send('spawning 0'); G.send('tp 8.5 %d 3.5' % (Y + 9)); G.ready()
for name, fn in (('boat', boat), ('break', break_), ('save', save), ('land', land), ('chest', chest), ('mobs', mobs),
                 ('ride', ride), ('pick', pick), ('hopper', hopper), ('power', power), ('tnt', tnt), ('cartsave', cartsave)):
    if part(name): fn()
G.quit()
print('%d failed' % len(bad) if bad else 'all ok')
sys.exit(bool(bad))
