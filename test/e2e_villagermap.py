"""Buying explorer maps from cartographers in the real test build, with mouse and keys.
usage: e2e_villagermap.py OUTDIR     exit 0 when every check passed.  E2E_BIN=... picks the test build.
What a map costs is read from the villager's own saved offers. Where it must point is what a real server of the game answered
to /locate in the same world (build/t_sg/located_1234.json), as in e2e_treasure.py, which looks at the offers alone."""
import glob, gzip, json, os, shutil, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile, struct, zlib

OUT = os.path.abspath(sys.argv[1])
WORLD = os.path.join(OUT, 'world')
KNOWN = {n: (x, z) for n, d, x, z, _ in json.load(open(os.path.join(ROOT, 'build/t_sg/located_1234.json'))) if d == 'overworld'}
bad, Y = [], 150
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
# level, kind of villager, experience it has: two of its level's trades each
FOLK = [(2, 'desert', 10), (3, 'plains', 70), (3, 'plains', 70), (5, 'plains', 250)]
MARK = {'ocean_monument_map': 'monument', 'buried_trial_chambers_map': 'trial_chambers', 'woodland_mansion_map': 'mansion',
        'jungle_pyramid_map': 'jungle_temple', 'plains_village_map': 'village_plains', 'savanna_village_map': 'village_savanna'}
KEY = {'ocean_monument_map': 'minecraft:monument', 'buried_trial_chambers_map': 'minecraft:trial_chambers', 'woodland_mansion_map': 'minecraft:mansion',
       'jungle_pyramid_map': 'minecraft:jungle_pyramid', 'plains_village_map': 'minecraft:village_plains', 'savanna_village_map': 'minecraft:village_savanna'}


class Shop(Game):
    def slot_at(self, kind, slot):
        """merchant: vanilla's 276 x 166 window. Slot -1 - n is the n-th trade's button"""
        if kind != 'merchant': return super().slot_at(kind, slot)
        n = slot - 3 if slot < 30 else slot - 30
        at = ((40, 20 + 20 * (-1 - slot)) if slot < 0 else ((136, 37), (162, 37), (220, 37))[slot] if slot < 3
              else (108 + n % 9 * 18, (84 + n // 9 * 18) if slot < 30 else 142))
        s = self.gui_scale(); w, h = -(-self.size[0] // s), -(-self.size[1] // s)
        return ((w - 276) // 2 + at[0] + 8) * s, ((h - 166) // 2 + at[1] + 8) * s


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)
def plain(v):
    if isinstance(v, tuple): v = v[1]
    if isinstance(v, dict): return {n: plain(x) for n, x in v.items()}
    return [plain(x) if isinstance(x, tuple) else x for x in v] if isinstance(v, list) else v
def dat(p): return plain(nbtfile.read(gzip.open(p).read()))
def start(name, *args):
    g = Shop(OUT, WORLD, *args, name=name); g.ready(); g.send('spawning 0'); g.wait(3); return g
def cmd(line): G.send('chat /' + line); G.wait(2)
def bag():
    for p in [os.path.join(WORLD, 'level.dat')] + glob.glob(os.path.join(WORLD, '**/*.dat'), recursive=True):
        d = dat(p); d = d.get('Data', {}).get('Player', d) if 'Data' in d else d
        if 'Inventory' in d: return d['Inventory']
def villagers():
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
    return sorted(r, key=lambda e: e['Pos'][0])
def recipes(v): return v.get('Offers', {}).get('Recipes', [])
def name(o): return o['sell']['id'][10:]
def ismap(o): return name(o).endswith('_map')
def mark(item): return item.get('components', {}).get('minecraft:map_decorations', {}).get('+', {})
def place(item): d = mark(item); return d.get('x'), d.get('z')
def middle(v, zoom): s = 128 << zoom; return (v + 64) // s * s + s // 2 - 64
def at(n): return 1 + 4 * n         # not below 0: the search begins in the region they stand in, and /locate was asked at 0 0
def visit(n):
    G.send('tp %.1f %d 2.5' % (at(n) + .5, Y + 1)); G.wait(3); G.aim(at(n) + .5, Y + 2.2, 4.5); G.wait(1)
    t = time.time(); G.click(RIGHT); G.wait(4); return time.time() - t
def slot(n): return G.menu()['slots'].get(n, (None, 0, 0))[:2]


G = start('first', '--seed', '1234', '--creative')
G.send('tp 0.5 %d 0.5' % (Y + 12)); G.ready()
cmd('gamerule advance_time false'); cmd('time set noon')
cmd('fill -1 %d -8 16 %d 8 minecraft:stone' % (Y - 1, Y + 3)); cmd('fill 0 %d -7 15 %d 7 minecraft:air' % (Y + 1, Y + 6))
cmd('kill @e[type=!player]'); G.send('tp 1.5 %d 0.5' % (Y + 1)); cmd('gamemode survival'); cmd('clear')
for n, (level, kind, xp) in enumerate(FOLK):
    cmd('summon minecraft:villager %.1f %d 4.5 {NoAI:1b,Xp:%d,VillagerData:{type:"minecraft:%s",profession:"minecraft:cartographer",level:%d}}' % (at(n) + .5, Y + 1, xp, kind, level)); G.wait(5)
    t = visit(n); m = G.menu()
    check('cartographer %d opens' % n, m['open'] and m['kind'] == 18, m); print('      after %.0f ms' % (1000 * t), flush=True)
    G.shot('offers%d' % n); G.tap(ESC); G.wait(3)
check('saved and closed', G.quit() == 0)
before = villagers()
check('all of them are saved', len(before) == len(FOLK), len(before))
for v, f in zip(before, FOLK): print('      level %d, %s: %s' % (f[0], f[1], '; '.join('%s%s' % (name(o), place(o['sell']) if ismap(o) else '') for o in recipes(v))), flush=True)
shop = [(n, i, o) for n, v in enumerate(before) for i, o in enumerate(recipes(v)) if ismap(o)]
check('maps are on offer', len(shop) >= 2, shop)
first = {}
for n, i, o in shop: first.setdefault(name(o), []).append(place(o['sell']))
for k, v in first.items():
    goal = KNOWN.get(KEY[k])
    if goal: check('a %s shows the nearest place' % k, goal in v, (goal, v))
    check('a %s has its mark' % k, all(mark(o['sell']).get('type') == 'minecraft:' + MARK[k] for _, _, o in shop if name(o) == k), v)

G = start('second')
bought = []
for n, i, o in shop:
    p, c = o['buy'], o.get('buyB', {})
    check('%s costs emeralds and a compass' % name(o), p['id'] == 'minecraft:emerald' and c.get('id') == 'minecraft:compass' and c.get('count', 1) == 1, o)
    many = p.get('count', 1); had = G.count(name(o))
    cmd('give @s emerald %d' % (many + 2)); cmd('give @s compass 1')
    visit(n)
    if i >= 7: G.tap(ESC); continue
    G.press('merchant', -1 - i); G.wait(2)
    check('the emeralds and the compass are laid out', slot(0) == ('emerald', many + 2) and slot(1) == ('compass', 1), G.menu())
    check('the map lies ready', slot(2) == (name(o), 1), G.menu())
    if not bought: G.shot('chosen')
    G.press('merchant', 2, mods=SHIFT); G.wait(2)
    check('paid: two emeralds are left, no compass', slot(0) == ('emerald', 2) and not slot(1)[1], G.menu())
    check('nothing more to take', not slot(2)[1], G.menu())
    G.tap(ESC); G.wait(3)
    check('the map is bought', G.count(name(o)) == had + 1 and G.count('compass') == 0, G.inv())
    bought.append(o); cmd('clear @s emerald')
G.wait(50)                                              # a level that was reached comes after 40 ticks
for k in dict.fromkeys(name(o) for o in bought):        # each kind in the hand once
    s = next(s for s, (t, _, _) in G.inv().items() if t == k)
    if s < 9: G.tap(DIGITS[s]); G.look(0, 60); G.wait(40); G.shot('held_' + k)
check('saved and closed again', G.quit() == 0)
mine = [i for i in bag() if i['id'].endswith('_map')]
check('every map is in the save', len(mine) == len(bought), mine)
want = sorted((o['sell']['id'], o['sell']['components']['minecraft:map_id'], place(o['sell'])) for o in bought)
check('they are the ones offered', sorted((i['id'], i['components']['minecraft:map_id'], place(i)) for i in mine) == want, mine)
for i in mine:
    m = dat(os.path.join(WORLD, 'data/minecraft/maps/%s.dat' % i['components']['minecraft:map_id']))['data']; x, z = place(i)
    check('the file of map %s lies around its place' % i['components']['minecraft:map_id'], (m['xCenter'], m['zCenter'], m.get('scale', 0)) == (middle(x, 2), middle(z, 2), 2), (x, z, m['xCenter'], m['zCenter']))
after = villagers()
for n, i, o in shop:
    now = recipes(after[n])[i]
    check('%s of villager %d was sold once' % (name(o), n), now.get('uses', 0) == 1 and place(now['sell']) == place(o['sell']), now)
for n, v in enumerate(after):
    check('villager %d learnt from it' % n, v['Xp'] == FOLK[n][2] + sum(o.get('xp', 1) for m, _, o in shop if m == n), v['Xp'])

G = start('third')
check('all maps are there after loading', all(G.count(k) == sum(name(o) == k for o in bought) for k in first), G.inv())
check('it quits cleanly', G.quit() == 0)
print('villagermap: %s' % ('%d failed' % len(bad) if bad else 'all passed'))
if not bad and not os.environ.get('KEEP_WORLD'): shutil.rmtree(WORLD)
sys.exit(bool(bad))
