"""One life in the real test build, start to finish, with only what a player has: moving, looking, two mouse
buttons and the screens. Nothing is given by command. Teleports only save the walk. Run by e2e_survival.sh.
usage: e2e_survival.py OUTDIR [SEED]     exit 0 when every check passed"""
import gzip, os, shutil, struct, sys, traceback
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
from e2e_places import THIN, places

OUT = os.path.abspath(sys.argv[1])
SEED = sys.argv[2] if len(sys.argv) > 2 else '42'
# Found in the new world by e2e_places.py: a tree with a trunk of five, its foot; where the player stands before it; its kind
TREE = SITE = WOOD = HOME = None
B = Blocks()
bad = []
G = None
GREW = []                               # places where grass spread over the dirt while it was dug
CRACKS = []                             # how much of the picture they change
LEAVES = []                             # ticks for each leaf block that was in the way


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok:
        bad.append(name)
    return ok


def f32(v): return struct.unpack('<f', struct.pack('<f', v))[0]


def dig_ticks(speed, hardness, right_tool=True):
    """MultiPlayerGameMode.continueDestroyBlock: f32 progress added once a tick until it is 1"""
    step, p, n = f32(f32(speed / hardness) / (30 if right_tool else 100)), 0.0, 0
    while p < 1:
        p, n = f32(p + step), n + 1
    return n


def name(c): return B.name(G.state(*c))


def changed(a, b):
    """The share of the middle of two pictures (w, h, RGBA), without the crosshair, that differs"""
    (w, h, p), (_, _, q) = a, b
    at = [(y * w + x) * 4 for x in range(w // 2 - 50, w // 2 + 50) for y in range(h // 2 - 50, h // 2 + 50)
          if abs(x - w // 2) > 12 or abs(y - h // 2) > 12]
    return sum(p[i:i + 3] != q[i:i + 3] for i in at) / len(at)


def mine(c, picture=None):
    """Digs what is in the way and then the block. Ticks for the block, from a fresh press; None if not reached"""
    for _ in range(12):
        G.aim(c[0] + .5, c[1] + .5, c[2] + .5)
        h = G.hit()
        if not h['hit']:
            return None
        at, was, n = h['at'], G.state(*h['at']), 0
        whole = G.shot(picture[0] + '_not_yet') if picture and at == c else None
        G.buttons(LEFT)
        while n < 400:
            now = G.state(*at)
            if now != was:
                if (B.name(was), B.name(now)) != ('dirt', 'grass_block'):
                    break
                was = now; GREW.append(at)
            G.wait(); n += 1
            if picture and at == c and n == picture[1]:
                CRACKS.append(changed(whole, G.shot(picture[0])))
        G.buttons(0); G.wait(7)
        if at == c:
            return n if n < 400 else None
        if B.name(was).endswith('_leaves'):
            LEAVES.append(n)
    return None


def slot_of(item):
    """The hotbar slot (0..8) that has it"""
    return next((s for s, v in G.inv().items() if v[0] == item and s < 9), None)


def hold(item):
    s = slot_of(item)
    if s is not None:
        G.tap(DIGITS[s]); G.wait(5)
    return s is not None


def use(): G.click(RIGHT); G.wait(5)


def place(item, on):
    """Puts the block on top of `on`"""
    ok = hold(item)
    G.aim(on[0] + .5, on[1] + 1, on[2] + .5)
    use()
    return ok and name((on[0], on[1] + 1, on[2])) == item


def open_at(c):
    G.aim(c[0] + .5, c[1] + .6, c[2] + .5)
    use()
    return G.menu()


def close():
    G.tap(KEY_E); G.wait(1)
    return G.screen() == 0


def find(m, item, first=0):
    return next((s for s, v in m['slots'].items() if v[0] == item and s >= first), None)


GRID = {'inventory': (1, 2, 9), 'table': (1, 3, 10)}


def craft(kind, item, pattern, times=1):
    """Lays the pattern with right clicks from carried stacks, takes the result by left click, puts it away.
    pattern: rows of names or None. -> what the result slot showed"""
    first, cols, own = GRID[kind]
    for thing in sorted({t for row in pattern for t in row if t}):
        s = find(G.menu(), thing, own)
        if s is None:
            return None
        G.press(kind, s)
        for r, row in enumerate(pattern):
            for c, t in enumerate(row):
                if t == thing:
                    for _ in range(times):
                        G.press(kind, first + r * cols + c, 1)
        if G.menu()['carried'][1]:
            G.press(kind, s)
    seen = G.menu()['slots'].get(0)
    for _ in range(times):
        G.press(kind, 0)
    free = next(s for s in range(own + 27, own + 36) if s not in G.menu()['slots'] or G.menu()['slots'][s][0] == item)
    G.press(kind, free)
    return seen


def start(*args):
    global G
    G = Game(OUT, os.path.join(OUT, 'world'), *args, name='life%d' % (1 + len([f for f in os.listdir(OUT) if f.endswith('.log')])))
    G.ready()


# ---------------------------------------------------------------- the life
def chop():
    print('-- a tree')
    global TREE, SITE, WOOD, HOME
    HOME = G.pos()
    found = places(os.path.join(OUT, 'world'), HOME[0], HOME[2])
    if not check('there is a tree with a place to live beside it', found, 'none near %s' % HOME):
        return
    TREE, SITE, WOOD = found[0]
    print('      the world begins at %s, the tree at %s, %s' % (HOME, TREE, WOOD))
    check('starts with nothing', G.inv() == {}, G.inv())
    v = G.vit()
    check('starts healthy and fed', (v['health'], v['food'], v['sat'], v['level'], v['xp']) == (20, 20, 5, 0, 0), v)
    G.send('tp %f %f %f' % (SITE[0] + .5, SITE[1], SITE[2] + .5)); G.ready(); G.wait(20)
    G.look(90, 0); G.wait(1); G.shot('01_tree')
    want, times = dig_ticks(1, 2.0), []
    for k in range(5):
        times.append(mine((TREE[0], TREE[1] + k, TREE[2]), ('02_cracks', 40) if k == 0 else None))
    check('each log takes %d ticks by hand' % want, times == [want] * 5, times)
    check('cracks are drawn on the log', CRACKS and CRACKS[-1] > .05, CRACKS)
    check('leaves take %d ticks' % dig_ticks(1, .2), LEAVES and set(LEAVES) == {dig_ticks(1, .2)}, LEAVES)
    G.walk_to(TREE[0] + .9, TREE[2] + .5, limit=30); G.walk_to(*[SITE[0] + .5, SITE[2] + .5], limit=30)
    gather()
    G.send('tp %f %f %f' % (SITE[0] + .5, SITE[1], SITE[2] + .5)); G.ready(); G.wait(10)
    check('five logs picked up', G.count(WOOD + '_log') == 5, G.inv())


def craft_by_hand():
    print('-- crafting by hand')
    G.tap(KEY_E); G.wait(1)
    check('E opens the inventory', G.screen() == 22, G.screen())
    check('the inventory opens', G.screen() == 22 and G.menu()['kind'] == 0, G.screen())
    global HAD
    HAD = G.count('stick')                                          # leaves drop some, and saplings and apples: out of the hotbar
    for s, v in sorted(G.menu()['slots'].items()):
        if s >= 36 and v[0] not in (WOOD + '_log', 'stick'):
            G.press('inventory', s, 0, 1)
    seen = craft('inventory', WOOD + '_planks', [[WOOD + '_log']], 5)
    check('a log makes four planks', seen and seen[:2] == (WOOD + '_planks', 4), seen)
    check('five logs make twenty', G.count(WOOD + '_planks') == 20 and G.count(WOOD + '_log') == 0, G.inv())
    seen = craft('inventory', 'stick', [[WOOD + '_planks'], [WOOD + '_planks']])
    check('two planks make four sticks', seen and seen[:2] == ('stick', 4), seen)
    G.shot('03_inventory')
    p = WOOD + '_planks'
    seen = craft('inventory', 'crafting_table', [[p, p], [p, p]])
    check('four planks make a table', seen and seen[:2] == ('crafting_table', 1), seen)
    check('E closes it', close())
    check('14 planks, 4 sticks, 1 table', [G.count(i) for i in (p, 'stick', 'crafting_table')] == [14, 4 + HAD, 1], G.inv())


def craft_at_table():
    print('-- the table')
    p, s = WOOD + '_planks', 'stick'
    global TABLE
    TABLE = (SITE[0] + 2, SITE[1], SITE[2])
    ok = place('crafting_table', (TABLE[0], TABLE[1] - 1, TABLE[2]))
    check('the table stands', ok, name(TABLE))
    check('and left the hand', G.count('crafting_table') == 0, G.inv())
    m = open_at(TABLE)
    check('a click opens it', m['open'] and m['kind'] == 1, m)
    seen = craft('table', 'wooden_pickaxe', [[p, p, p], [None, s, None], [None, s, None]])
    check('a wooden pickaxe', seen == ('wooden_pickaxe', 1, 0), seen)
    seen = craft('table', 'wooden_sword', [[None, p, None], [None, p, None], [None, s, None]])
    check('a wooden sword', seen == ('wooden_sword', 1, 0), seen)
    seen = craft('table', 'chest', [[p, p, p], [p, None, p], [p, p, p]])
    check('a chest', seen == ('chest', 1, 0), seen)
    G.shot('04_table')
    close()
    check('1 plank and 1 stick left', [G.count(p), G.count(s)] == [1, 1 + HAD], G.inv())


def quarry():
    print('-- stone')
    global PIT
    PIT = (SITE[0], SITE[2] - 3)
    x, z = PIT
    y = next(y for y in range(90, 40, -1) if name((x, y, z)) not in THIN)
    G.send('tp %f %f %f' % (x + .5, y + 1, z + .5)); G.ready(); G.wait(10)
    G.tap(DIGITS[8]); G.wait(5)
    soil = {'grass_block': .6, 'dirt': .5}
    wrong = []
    while name((x, y, z)) in soil:
        want = dig_ticks(1, soil[name((x, y, z))])
        n = mine((x, y, z))
        if n != want and (x, y, z) not in GREW:
            wrong.append((y, n, want))
        G.wait(10); y -= 1
    check('soil takes its time by hand', not wrong, wrong)
    check('below it is stone', name((x, y, z)) == 'stone', name((x, y, z)))
    n = mine((x, y, z)); y -= 1; G.wait(15)
    want = dig_ticks(1, 1.5, False)
    check('stone by hand takes %d ticks' % want, n == want, n)
    lie = [e for e in G.ents('item') if math.dist(e['pos'], (x + .5, y, z + .5)) < 3]    # apples fall further away
    check('and drops nothing', G.count('cobblestone') == 0 and not lie, (G.inv(), lie))
    hold('wooden_pickaxe')
    want, times = dig_ticks(2, 1.5), []
    G.wait(5)
    for k in range(9):
        if name((x, y, z)) != 'stone':
            break
        times.append(mine((x, y, z), ('05_stone', 12) if k == 1 else None)); y -= 1; G.wait(12)
    check('with the pickaxe %d ticks' % want, times == [want] * 9, times)
    check('cracks are drawn on the stone', len(CRACKS) == 2 and CRACKS[-1] > .05, CRACKS)
    check('each drops cobblestone', G.count('cobblestone') == 9, G.inv())
    wear = [v[2] for v in G.inv().values() if v[0] == 'wooden_pickaxe']
    check('the pickaxe is worn by 9', wear == [9], wear)
    G.shot('06_pit')
    global HOLE
    HOLE = (x + .5, y + 1, z + .5)
    G.send('tp %f %f %f' % (SITE[0] + .5, SITE[1], SITE[2] + .5)); G.ready(); G.wait(10)


def furnace():
    print('-- the furnace')
    global OVEN
    c = 'cobblestone'
    open_at(TABLE)
    seen = craft('table', 'furnace', [[c, c, c], [c, None, c], [c, c, c]])
    check('a furnace', seen == ('furnace', 1, 0), seen)
    close()
    OVEN = (SITE[0] + 2, SITE[1], SITE[2] + 1)
    check('it stands', place('furnace', (OVEN[0], OVEN[1] - 1, OVEN[2])), name(OVEN))
    check('its face to the player', B.props(G.state(*OVEN)) == {'facing': 'west', 'lit': 'false'}, B.props(G.state(*OVEN)))
    G.send('look 270 20'); G.wait(2); G.shot('07_furnace_off')
    m = open_at(OVEN)
    check('it opens', m['open'] and m['kind'] == 3, m)
    G.press('furnace', find(m, c, 3)); G.press('furnace', 0)
    G.press('furnace', find(m, WOOD + '_planks', 3)); G.press('furnace', 1)
    n = 0
    while 2 not in G.menu()['slots'] and n < 400:
        G.wait(); n += 1
        if n == 100:
            G.shot('08_furnace_menu')
            check('it burns', B.props(G.state(*OVEN))['lit'] == 'true', B.props(G.state(*OVEN)))
    check('one stone in 200 ticks', 195 <= n <= 200, n)
    check('a plank is gone', 1 not in G.menu()['slots'], G.menu())
    before = G.vit()
    G.press('furnace', 2); G.press('furnace', 35)
    check('stone is taken', G.count('stone') == 1, G.menu())
    close(); G.wait(20); G.shot('09_furnace_lit')
    n = 0
    while B.props(G.state(*OVEN))['lit'] == 'true' and n < 200:
        G.wait(); n += 1
    check('and it goes out', n < 100, n)


def chest():
    print('-- the chest')
    global CHEST
    CHEST = (SITE[0] + 2, SITE[1], SITE[2] - 1)
    check('it stands', place('chest', (CHEST[0], CHEST[1] - 1, CHEST[2])), name(CHEST))
    m = open_at(CHEST)
    check('it opens', m['open'] and m['kind'] == 2, m)
    G.wait(12)
    G.press('chest', find(m, 'stone', 27)); G.press('chest', 4)                  # carried to the middle of the first row
    dirt = find(G.menu(), 'dirt', 27)
    G.press('chest', dirt); G.press('chest', 26, 1); G.press('chest', 13)        # one in the last slot, the rest in row two
    G.press('chest', find(G.menu(), 'wooden_pickaxe', 27), 0, 1)                 # shift: to the first free place
    G.shot('10_chest')
    global STORED
    STORED = {s: v for s, v in G.menu()['slots'].items() if s < 27}
    check('it holds what was put in', STORED.get(4) == ('stone', 1, 0) and STORED.get(0) == ('wooden_pickaxe', 1, 9)
          and STORED.get(26, (0, 0))[:2] == ('dirt', 1) and STORED.get(13, (0,))[0] == 'dirt', STORED)
    close()
    m = open_at(CHEST)
    check('and still does when opened again', {s: v for s, v in m['slots'].items() if s < 27} == STORED, m)
    close(); G.wait(12)
    G.look(270, 20); G.wait(1); G.shot('11_camp')


def points(v):
    """All the experience of a player up to level 15: 7 for level 1, two more for each one after it (Player.getXpNeededForNextLevel)"""
    return round(sum(7 + 2 * k for k in range(v['level'])) + v['xp'] * (7 + 2 * v['level']))


def follow(i): return next((e for e in G.ents() if e['id'] == i), None)


def gather(reach=9):
    for _ in range(3):
        for e in G.ents('item') + G.ents('experience_orb'):
            x, y, z = e['pos']
            if math.dist(e['pos'], G.pos()) < reach:
                G.walk_to(x, z, near=.5, limit=60); G.wait(2)
                if follow(e['id']):                                 # a step lower or behind one
                    G.send('tp %f %f %f' % (x, y + .1, z)); G.wait(3)
    G.wait(20)


def room(p):
    """A side of the zombie at p with nine blocks of level ground to step back on -> dx, dz"""
    x, y, z = (int(math.floor(v)) for v in p)
    for dx, dz in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        line = [(x + dx * k, z + dz * k) for k in range(10)]
        if all(name((a, y, b)) in THIN and name((a, y + 1, b)) in THIN and name((a, y - 1, b)) not in THIN + ('water',) for a, b in line):
            return dx, dz
    return None


def hide():
    """Down in the shaft of the quarry, where nothing comes, until the wounds are healed"""
    G.send('tp %f %f %f' % HOLE); G.ready(); G.wait(10)
    for _ in range(60):
        if G.vit()['health'] >= 19 or G.vit()['food'] < 18:
            break
        G.wait(20)


FOES = ('zombie', 'skeleton', 'creeper', 'spider', 'enderman', 'witch', 'zombie_villager', 'slime', 'drowned', 'stray', 'phantom')


def clear():
    """Peaceful for a moment: monsters in caves fill the limit, and those left over would come to the camp"""
    G.send('difficulty 0'); G.wait(3); G.send('difficulty 2'); G.wait(1)


def meet_zombie(k):
    """Up to twenty minutes of night for one to come by itself that stands alone on level ground, all others sent away each minute"""
    z = None
    hide(); G.send('time 14000'); G.send('spawning 1')
    for t in range(1200):
        if t % 300 == 0:
            G.send('time 14000')
        if t % 60 == 0:
            clear()
        G.wait(20)
        foes = [e for e in G.ents() if e['type'] in FOES and e['pos'][1] > SITE[1] - 12]
        near = [e for e in foes if e['type'] == 'zombie' and e['health'] == 20      # one that is alone
                and math.dist(e['pos'], G.pos()) < 100              # at 128 it would be gone
                and not any(o is not e and math.dist(o['pos'], e['pos']) < 32 for o in foes) and room(e['pos'])]
        if near:
            z = min(near, key=lambda e: math.dist(e['pos'], G.pos())); break
    check('zombie %d comes at night by itself' % k, z is not None, 'none in 24000 ticks')
    G.send('spawning 0')
    return z


def fight(k, again=3):
    """-> the damage of a plain full swing"""
    z = meet_zombie(k)
    if z is None:
        return None
    hold('wooden_sword')
    p = z['pos']; side = room(p) or (0, 1)
    G.send('tp %f %f %f' % (p[0] + 5 * side[0], p[1] + .1, p[2] + 5 * side[1])); G.ready()
    if k == 1:
        G.look(180, 0); G.wait(2); G.shot('12_night')
    log, last, had = [], 20.0, points(G.vit())
    G.wait(20)
    swung = -99
    for t in range(900):
        e = follow(z['id'])
        if e is None or e['health'] <= 0 or (t % 20 == 0 and G.vit()['dead']):
            break
        G.aim(e['pos'][0], e['pos'][1] + .7, e['pos'][2])         # a small one is not a block high
        if t == 10 and k == 1:
            G.shot('13_zombie')
        if math.dist(e['pos'], G.pos()) < 2.8 and t - swung >= 7:     # with the 7 ticks back: a sword needs 12.5
            G.click(LEFT); swung = t
            e = follow(z['id'])
            now = e['health'] if e else 0
            if now < last:
                log.append(round(last - now, 2)); last = now
            G.input(BACK); G.wait(7); G.input(0)                    # out of its reach until the sword is ready
        else:
            G.wait()
    if not log and again and not G.vit()['dead']:                   # it fell or something else got it first
        return fight(k, again - 1)
    e = follow(z['id'])
    check('zombie %d is beaten' % k, e is None or e['health'] <= 0, (e, G.vit()))
    full = log[:-1]                                                 # the last one takes what is left
    base = min(full) if full else 0
    check('every full swing is plain or critical', full and all(abs(v - base) < .11 or abs(v - 1.5 * base) < .16 for v in full), log)
    G.wait(5)
    if k == 1:
        G.shot('14_falling')
    G.wait(25)
    check('it is gone', follow(z['id']) is None, follow(z['id']))
    gather(); G.wait(20)
    got = points(G.vit()) - had
    check('five or more points of experience', 5 <= got <= 20, (had, G.vit()))
    print('      hits %s, experience %d, flesh %d, health %.1f' % (log, got, G.count('rotten_flesh'), G.vit()['health']))
    return base


def night():
    print('-- the night')
    swings = [fight(1), fight(2)]
    check('a wooden sword does 3.94 to a zombie without armour', any(v and abs(v - 3.94) < .1 for v in swings), swings)
    clear()
    check('two of them make a level', G.vit()['level'] >= 1, G.vit())


PREY = ('rabbit', 'cow', 'pig', 'sheep', 'chicken')
FOOD = {'rabbit': 3, 'beef': 3, 'porkchop': 3, 'mutton': 2, 'chicken': 2}    # the food points of data/minecraft/item


def beside(p):
    """A step from an animal where nothing is in the way of feet and head (in a hillside the player would suffocate), else its own place"""
    air = lambda x, y, z: G.state(math.floor(x), math.floor(y), math.floor(z)) == 0
    for dx, dz in ((0, 1.5), (1.5, 0), (0, -1.5), (-1.5, 0)):
        x, z = p[0] + dx, p[2] + dz
        if all(air(x + a, p[1] + h, z + b) for a in (-.3, .3) for b in (-.3, .3) for h in (.1, 1.1)):
            return x, p[1] + .1, z
    return p[0], p[1] + .1, p[2]


def meal():
    print('-- a meal')
    hold('wooden_sword')
    G.send('time 1000'); G.send('spawning 1'); G.wait(20)           # by day
    for _ in range(12):
        foes = [e['pos'] for e in G.ents() if e['type'] in FOES and e['pos'][1] > SITE[1] - 12]
        prey = [e for e in G.ents() if e['type'] in PREY and e['pos'][1] > SITE[1] - 12 and all(math.dist(e['pos'], f) > 24 for f in foes)]
        if not prey or any(G.count(f) for f in FOOD):
            break
        e = min(prey, key=lambda e: math.dist(e['pos'], G.pos()))
        for _ in range(60):
            e = follow(e['id'])
            if e is None or e['health'] <= 0:
                break
            if math.dist(e['pos'], G.pos()) > 2.5:
                G.send('tp %f %f %f' % beside(e['pos'])); G.wait(2); continue
            G.aim(e['pos'][0], e['pos'][1] + .2, e['pos'][2]); G.click(LEFT); G.wait(12)
        G.wait(25); gather()
    G.send('spawning 0')
    food = next((f for f in FOOD if slot_of(f) is not None), None)
    if not check('there is something to eat', food is not None, G.inv()):
        return
    hide()
    G.input(JUMP)                                                   # 80 jumps for one point of food, when nothing is left over
    for _ in range(300):
        if G.vit()['food'] <= 19:
            break
        G.wait(20)
    G.input(0); G.wait(15)
    hold(food)
    was, had = G.vit()['food'], G.count(food)
    check('hungry', was < 20, was)
    G.look(0, -70); G.wait(1); G.buttons(RIGHT); G.wait(20); G.shot('15_eating')
    check('not eaten after 20 ticks', G.count(food) == had, G.inv())
    G.wait(14); G.buttons(0); G.wait(2)
    check('one %s eaten in 32 ticks' % food, G.count(food) == had - 1, G.inv())
    check('and it feeds', was < G.vit()['food'] <= min(20, was + FOOD[food]), (was, G.vit()))


def total():
    """What the player has, however it is stacked"""
    n = {}
    for item, count, wear in G.inv().values():
        n[item, wear] = n.get((item, wear), 0) + count
    return n


def die():
    print('-- the end')
    global LOST, PLACE, LEFT_XP
    G.send('tp %f %f %f' % (SITE[0] + .5, SITE[1], SITE[2] + .5)); G.ready(); G.wait(20)
    LOST, stacks = total(), len(G.inv())
    PLACE = G.pos()
    LEFT_XP = min(100, 7 * G.vit()['level'])                        # Player.getBaseExperienceReward
    G.send('tp %f %f %f' % (PLACE[0] + 5, PLACE[1] + 60, PLACE[2])); n = 0
    while not G.vit()['dead'] and n < 200:
        G.wait(); n += 1
    check('a fall from 60 kills', G.vit()['dead'] == 1 and G.vit()['health'] == 0, G.vit())
    G.wait(2)
    check('the death screen', G.screen() == 20, G.screen())
    G.wait(20); G.shot('16_death')
    check('the hands are empty', G.inv() == {}, G.inv())
    lying = G.ents('item')
    check('everything lies on the ground', len(lying) >= stacks, (len(lying), LOST))
    PLACE = G.pos()
    s = G.gui_scale()                                               # DeathScreen: 200 wide at height / 4 + 72
    G.send('mouse %d %d' % (G.size[0] // 2, (G.size[1] // s // 4 + 72 + 10) * s)); G.wait(1)
    G.send('press 0 0'); G.wait(2)
    v = G.vit()
    check('Respawn works', G.screen() == 0 and v['dead'] == 0, (G.screen(), v))
    check('healthy again, no experience', (v['health'], v['food'], v['level'], v['xp']) == (20, 20, 0, 0), v)
    p = G.ready() and G.pos()
    check('near the world spawn', math.hypot(p[0] - HOME[0], p[2] - HOME[2]) < 20, p)
    G.shot('17_respawn')


def recover():
    print('-- getting it back')
    G.send('tp %f %f %f' % (PLACE[0], PLACE[1] + .1, PLACE[2])); G.ready(); G.wait(30)
    gather(20)
    now = total()
    check('all of it is back', all(now.get(k, 0) >= n for k, n in LOST.items()), (now, LOST))   # with what others left there
    G.shot('18_recovered')
    check('and seven points for each level', points(G.vit()) == LEFT_XP and LEFT_XP > 0, (LEFT_XP, G.vit()))


def saved_time():
    """The i64 `Time` of level.dat"""
    d = gzip.open(os.path.join(OUT, 'world', 'level.dat')).read()
    return struct.unpack_from('>q', d, d.index(b'\x04\x00\x04Time') + 7)[0]


def come_back():
    print('-- save, quit, start again')
    G.send('tp %f %f %f' % (SITE[0] + .5, SITE[1], SITE[2] + .5)); G.ready(); G.wait(20)
    G.look(-60, 15); G.wait(2)
    m = open_at(OVEN); s = find(m, 'cobblestone', 3)                # something stays in the furnace
    if s is not None:
        G.press('furnace', s); G.press('furnace', 0)
    oven = {k: v for k, v in G.menu()['slots'].items() if k < 3}
    close()
    G.tap(DIGITS[3]); G.wait(4)
    G.shot('19_before')
    was = dict(inv=G.inv(), vit=G.vit(), pos=G.pos(), hash=G.ask('hash'), table=G.state(*TABLE), oven=G.state(*OVEN), chest=G.state(*CHEST))
    check('it quits cleanly', G.quit() == 0)
    clock = saved_time()
    start('--seed', '1')
    now = dict(inv=G.inv(), vit=G.vit(), pos=G.pos(), hash=G.ask('hash'), table=G.state(*TABLE), oven=G.state(*OVEN), chest=G.state(*CHEST))
    for k in was:
        check('the same %s' % k, was[k] == now[k], (was[k], now[k]))
    G.wait(2); G.shot('20_after')
    G.send('save'); G.wait(5)
    check('the time goes on where it was', 0 < saved_time() - clock < 200, (clock, saved_time()))
    G.wait(20)
    m = open_at(CHEST)
    check('the chest holds the same', {s: v for s, v in m['slots'].items() if s < 27} == STORED, m)
    close(); G.wait(12)
    m = open_at(OVEN)
    check('the furnace holds the same', {k: v for k, v in m['slots'].items() if k < 3} == oven, (oven, m))
    close()
    G.wait(1)


def main():
    shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
    try:
        start('--seed', SEED)
        G.send('spawning 0')
        for part in (chop, craft_by_hand, craft_at_table, quarry, furnace, chest, meal, night, die, recover, come_back):
            try:
                part()
            except (TypeError, KeyError, StopIteration, NameError) as e:    # something it needs is not there
                check('%s can be played to its end' % part.__name__, False, traceback.format_exc(limit=-2))
                G.tap(ESC)
            if len([b for b in bad if 'cracks' not in b]) and part in (chop, craft_by_hand, craft_at_table, quarry):
                check('the rest can be played without that', False, 'stopped after %s' % part.__name__)
                break
            if not check('alive after %s' % part.__name__, not G.vit()['dead'], G.vit()):
                G.send('respawn'); G.wait(5)
        check('it quits cleanly again', G.quit() == 0)
    except Dead as e:
        check('the game keeps running', False, '%s\n%s' % (e, open(G.err.name).read()[-600:] if G else ''))
    finally:
        if G:
            G.kill()
    print('survival: %d failed' % len(bad) if bad else 'survival: all passed')
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
