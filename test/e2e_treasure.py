"""Treasure and explorer maps in the real test build: from a loot table, from a cartographer, and after loading.
usage: e2e_treasure.py OUTDIR     exit 0 when every check passed.  E2E_BIN=... picks the test build.
Where the maps must point is what a real server of the game answered to /locate from the same place in the same world:
build/t_sg/located_1234.json."""
import time, glob, gzip, json, os, shutil, struct, sys, zlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1])
WORLD = os.path.join(OUT, 'world')
KNOWN = {n: (x, z) for n, d, x, z, _ in json.load(open(os.path.join(ROOT, 'build/t_sg/located_1234.json'))) if d == 'overworld'}
bad, Y = [], 150
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)
def plain(v):
    if isinstance(v, tuple): v = v[1]
    if isinstance(v, dict): return {n: plain(x) for n, x in v.items()}
    return [plain(x) if isinstance(x, tuple) else x for x in v] if isinstance(v, list) else v
def dat(p): return plain(nbtfile.read(gzip.open(p).read()))
def start(name, *args):
    g = Game(OUT, WORLD, *args, name=name); g.ready(); g.send('spawning 0'); g.wait(3); return g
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
    return r
def middle(v, zoom): s = 128 << zoom; return (v + 64) // s * s + s // 2 - 64
def points_at(what, item, zoom, mark, goal):
    """a stack in a file is a map of `goal`, and its map file too"""
    c = item.get('components', {}); i = c.get('minecraft:map_id'); d = c.get('minecraft:map_decorations', {}).get('+', {})
    check('%s points at %s' % (what, goal), (d.get('x'), d.get('z')) == goal and d.get('type') == mark and d.get('rotation') == 180, item)
    m = dat(os.path.join(WORLD, 'data/minecraft/maps/%s.dat' % i))['data']
    check('its map lies around that', (m['xCenter'], m['zCenter'], m.get('scale', 0)) == (middle(goal[0], zoom), middle(goal[1], zoom), zoom) and m.get('unlimitedTracking') == 1, {k: v for k, v in m.items() if k != 'colors'})
    shades = {c & 255 for c in m['colors']}
    check('drawn in orange and brown only', shades - {0} and all(c >> 2 in (15, 26) for c in shades - {0}), shades)


G = start('first', '--seed', '1234', '--creative')
G.send('tp 0.5 %d 0.5' % (Y + 12)); G.ready()
cmd('gamerule advance_time false'); cmd('time set noon')
cmd('fill -8 %d -8 8 %d 8 minecraft:stone' % (Y - 1, Y + 3)); cmd('fill -7 %d -7 7 %d 7 minecraft:air' % (Y + 1, Y + 6))
cmd('kill @e[type=!player]'); G.send('tp 0.5 %d 0.5' % (Y + 1)); cmd('gamemode survival'); cmd('clear')

def took(what, f):                              # how long the game stood still for a search
    t = time.time(); G.wait(6); idle = time.time() - t
    t = time.time(); f(); G.wait(6); print('      %s: %.0f ms, the same ticks without it %.0f ms' % (what, 1000 * (time.time() - t), 1000 * idle), flush=True)


took('the loot table with its map', lambda: cmd('loot give @s loot minecraft:chests/shipwreck_map'))
check('the chest of a shipwreck has a treasure map', G.count('buried_treasure_map') == 1, G.inv())
slot = next((s for s, (n, _, _) in G.inv().items() if n == 'buried_treasure_map'), 0)
G.tap(DIGITS[slot]); G.look(0, 45); G.wait(40); G.shot('treasure')

for n, x in enumerate((-4, 0, 4)):              # each offers two of its level's trades
    cmd('summon minecraft:villager %d.5 %d 4.5 {NoAI:1b,Xp:70,VillagerData:{type:"minecraft:plains",profession:"minecraft:cartographer",level:3}}' % (x, Y + 1)); G.wait(5)
    G.send('tp %d.5 %d 2.5' % (x, Y + 1)); G.wait(3); G.aim(float('%d.5' % x), Y + 2.2, 4.5); G.wait(1); took('offers of cartographer %d' % (n + 1), lambda: G.click(RIGHT))
    m = G.menu(); check('cartographer %d opens' % (n + 1), m['open'] and m['kind'] == 18, m)
    if n == 0: G.shot('cartographer')
    G.tap(ESC); G.wait(3)
check('saved and closed', G.quit() == 0)

mine = [i for i in bag() if i['id'] == 'minecraft:buried_treasure_map']
check('one treasure map saved', len(mine) == 1, mine)
if mine: points_at('the treasure map', mine[0], 1, 'minecraft:red_x', KNOWN['minecraft:buried_treasure'])
sold = [r['sell'] for v in villagers() for r in v.get('Offers', {}).get('Recipes', [])]
print('      they sell ' + ', '.join(s['id'][10:] for s in sold))
goals = {'minecraft:ocean_monument_map': ('minecraft:monument', 'minecraft:monument'), 'minecraft:buried_trial_chambers_map': ('minecraft:trial_chambers', 'minecraft:trial_chambers')}
seen = {}
for s in sold:
    if 'map' in s['id'] and s['id'] != 'minecraft:map': seen.setdefault(s['id'], []).append(s)
check('explorer maps are on offer', bool(seen), sold)
for k, v in seen.items():
    check('every %s is a map' % k[10:], all('minecraft:map_id' in s.get('components', {}) for s in v), v)
    where = [(d.get('x'), d.get('z')) for d in (s.get('components', {}).get('minecraft:map_decorations', {}).get('+', {}) for s in v)]
    check('and no two show the same place', len(set(where)) == len(where), where)
    if k in goals:                              # the villagers' files are in no order: one of them was the first
        g = KNOWN[goals[k][0]]
        check('the nearest one is %s' % (g,), g in where, where)
        if g in where: points_at(k[10:], v[where.index(g)], 2, goals[k][1], g)
f = os.path.join(WORLD, 'data/horizon_structure_references_minecraft_overworld.json')
check('what they show is noted', os.path.exists(f) and len(json.load(open(f))) == sum(map(len, seen.values())), os.path.exists(f) and open(f).read())

G = start('second')
G.tap(DIGITS[slot]); G.look(0, 45); G.wait(40); G.shot('treasure_again')
check('still there after loading', G.count('buried_treasure_map') == 1, G.inv())
check('the end is saved', G.quit() == 0)
G.kill()
print('%d failed' % len(bad) if bad else 'all passed')
sys.exit(bool(bad))
