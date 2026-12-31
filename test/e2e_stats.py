"""The statistics of the real test build: a few deeds on a stone platform in the sky, then the world's stats file.
Every expected number is worked out by hand from the rules in reference/horizon (see docs/PARITY-stats.md).
usage: e2e_stats.py OUTDIR     exit 0 when every check passed. E2E_BIN names another build. About 20 seconds, no slot needed"""
import glob, json, os, shutil, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1])
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
WORLD = os.path.join(OUT, 'world')
B = Blocks()
X, Y, Z = 0, 200, 0                      # the platform's middle; one stands at Y + 1
bad = []


def check(name, seen, want):
    ok = seen == want
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen %s, not %s' % (seen, want)), flush=True)
    if not ok:
        bad.append(name)


def first(name): return B.named[name]['first']


def say(text):
    G.send('chat ' + text); G.wait(1)


def stats():
    G.send('save'); G.screen()
    f = glob.glob(os.path.join(WORLD, 'players', 'stats', '*.json'))
    return json.load(open(f[0]))['stats'] if len(f) == 1 else {}


def get(kind, key): return stats().get('minecraft:' + kind, {}).get('minecraft:' + key, 0)
def custom(key): return get('custom', key)


def hold(item):
    s = next(s for s, v in G.inv().items() if v[0] == item and s < 9)
    G.tap(DIGITS[s]); G.wait(3)


def stand(): G.send('tp %f %f %f' % (X + .5, Y + 1, Z + .5)); G.wait(5)


G = Game(OUT, WORLD, '--seed', '42', '--creative', '--radius', '3', '--no-audio', size=(960, 540), name='life1')
G.ready()
G.send('tp %f %f %f' % (X + .5, Y + 1, Z + .5))
for x in range(-4, 5):
    for z in range(-4, 5):
        G.send('setstate %d %d %d %d' % (X + x, Y, Z + z, first('stone')))
G.ready(); stand(); G.wait(10)
say('/gamerule spawn_mobs false')
say('/clear'); say('/gamemode survival')                # a creative world, for its cheats

print('-- blocks')
G.send('setstate %d %d %d %d' % (X + 2, Y + 1, Z, first('stone')))
G.send('give minecraft:diamond_pickaxe 1'); hold('diamond_pickaxe')
G.aim(X + 2.5, Y + 1.5, Z + .5); G.wait(1)
G.send('break'); G.wait(5)
check('a stone is mined', get('mined', 'stone'), 1)
check('the pickaxe was used', get('used', 'diamond_pickaxe'), 1)
G.walk_to(X + 2.2, Z + .5, limit=20); G.wait(25)
check('its cobblestone picked up', get('picked_up', 'cobblestone'), 1)
stand()
hold('cobblestone'); G.aim(X + 2.5, Y + 1, Z + .5); G.click(RIGHT); G.wait(5)
check('and placed', (B.name(G.state(X + 2, Y + 1, Z)), get('used', 'cobblestone')), ('cobblestone', 1))

print('-- a table')
G.send('setstate %d %d %d %d' % (X, Y + 1, Z + 2, first('crafting_table')))
G.send('give minecraft:oak_log 3'); hold('oak_log')
G.aim(X + .5, Y + 1.5, Z + 2.5); G.click(RIGHT); G.wait(2)
m = G.menu()
check('it opens', (m['open'], m['kind']), (1, 1))
G.press('table', next(s for s, v in m['slots'].items() if v[0] == 'oak_log')); G.press('table', 1)
G.press('table', 0); G.press('table', 0)
check('two logs taken as planks one by one', get('crafted', 'oak_planks'), 8)
G.press('table', 37)
G.press('table', 0, 0, 1)
check('the third with shift', get('crafted', 'oak_planks'), 12)
G.tap(KEY_E); G.wait(2)
check('opened once', custom('interact_with_crafting_table'), 1)

print('-- throwing')
G.look(180, -30)
G.send('give minecraft:stick 5'); hold('stick'); G.send('drop 1'); G.wait(2)
check('five sticks in one go', (get('dropped', 'stick'), custom('drop')), (5, 1))

print('-- jumping, falling')
stand(); G.wait(10)
j = custom('jump')
G.input(JUMP); G.wait(1); G.input(0); G.wait(20)
check('one jump', custom('jump') - j, 1)
f, t = custom('fall_one_cm'), custom('damage_taken')
G.send('tp %f %f %f' % (X + .5, Y + 5, Z + .5)); G.wait(25)
check('a fall of four blocks', custom('fall_one_cm') - f, 400)
check('hurts by one', custom('damage_taken') - t, 10)

print('-- damage')
say('/effect give @s minecraft:resistance 100 1'); G.wait(20)
a = [custom(k) for k in ('damage_taken', 'damage_resisted', 'damage_absorbed')]
G.send('hurt 5'); G.wait(25)
b = [custom(k) for k in ('damage_taken', 'damage_resisted', 'damage_absorbed')]
check('5 with Resistance II: 3 taken, 2 resisted', [q - p for p, q in zip(a, b)], [30, 20, 0])
say('/effect give @s minecraft:absorption 100 0'); G.wait(5)
G.send('hurt 10'); G.wait(25)
c = [custom(k) for k in ('damage_taken', 'damage_resisted', 'damage_absorbed')]
check('10 with Absorption I too: 2 taken, 4 resisted, 4 absorbed', [q - p for p, q in zip(b, c)], [20, 40, 40])

print('-- eating')
G.send('give minecraft:golden_apple 2'); hold('golden_apple'); G.look(180, -60)
G.buttons(RIGHT); G.wait(20)
check('nothing before it is eaten', get('used', 'golden_apple'), 0)
G.wait(16); G.buttons(0); G.wait(2)
check('one apple', get('used', 'golden_apple'), 1)

print('-- armour, a shield, a totem')
say('/effect clear'); say('/clear'); stand()
G.send('give minecraft:iron_helmet 1'); hold('iron_helmet'); G.look(180, -60); G.click(RIGHT); G.wait(5)
check('a helmet put on', (get('used', 'iron_helmet'), G.count('iron_helmet')), (1, 1))
say('/clear'); G.send('give minecraft:shield 1'); hold('shield')
say('/summon minecraft:pig %f %d %f {NoAI:1b,Tags:["n"]}' % (X + .5, Y + 1, Z - 2.5))
say('/summon minecraft:pig %f %d %f {NoAI:1b,Tags:["s"]}' % (X + .5, Y + 1, Z + 3.5)); G.wait(3)
G.look(180, 0); G.buttons(RIGHT); G.wait(12)
KEYS = ('damage_taken', 'damage_blocked_by_shield')
a = [custom(k) for k in KEYS]
say('/damage @s 4 minecraft:mob_attack by @e[tag=n,limit=1]'); G.wait(25)
b = [custom(k) for k in KEYS]
check('from the front: all blocked, the shield used', ([q - p for p, q in zip(a, b)], get('used', 'shield')), ([0, 40], 1))
say('/damage @s 4 minecraft:mob_attack by @e[tag=s,limit=1]'); G.wait(25)
c = [custom(k) for k in KEYS]
check('from behind: none, but used', ([q - p for p, q in zip(b, c)], get('used', 'shield')), ([40, 0], 2))
say('/damage @s 1 minecraft:magic'); G.wait(25)
check('magic goes past it', get('used', 'shield'), 2)
G.buttons(0); G.wait(2)
say('/clear'); G.send('give minecraft:totem_of_undying 1'); hold('totem_of_undying')
say('/damage @s 50 minecraft:generic'); G.wait(5)
check('a totem', (get('used', 'totem_of_undying'), custom('deaths'), G.count('totem_of_undying')), (1, 0, 0))
say('/kill @e[type=pig]'); G.wait(30); say('/effect clear'); say('/clear'); stand()
check('a command kills for nobody', custom('mob_kills'), 0)

print('-- a furnace')
G.send('setstate %d %d %d %d' % (X, Y + 1, Z + 2, first('furnace')))
say('/item replace block %d %d %d container.2 with minecraft:iron_ingot 5' % (X, Y + 1, Z + 2))
G.aim(X + .5, Y + 1.5, Z + 2.5); G.click(RIGHT); G.wait(2)
m = G.menu()
check('it opens', (m['kind'], custom('interact_with_furnace')), (3, 1))
G.press('furnace', 2, 1)
check('half of five ingots', get('crafted', 'iron_ingot'), 3)
G.press('furnace', 30); G.press('furnace', 2, 0, 1)
check('the rest with shift', get('crafted', 'iron_ingot'), 5)
G.tap(KEY_E); G.wait(2)
G.send('setstate %d %d %d 0' % (X, Y + 1, Z + 2)); say('/clear')

print('-- a pig')
stand()
G.send('give minecraft:diamond_sword 1'); hold('diamond_sword')
say('/summon minecraft:pig %f %d %f {NoAI:1b}' % (X + .5, Y + 1, Z - 1.5)); G.wait(30)
G.aim(X + .5, Y + 1.5, Z - 1.5); G.wait(2)
G.click(LEFT); G.wait(20)
check('a full blow of a diamond sword', custom('damage_dealt'), 70)
G.aim(X + .5, Y + 1.5, Z - 1.5); G.wait(1); G.click(LEFT); G.wait(5)
check('the pig had 10', custom('damage_dealt'), 100)
check('killed', (custom('mob_kills'), get('killed', 'pig'), get('used', 'diamond_sword')), (1, 1, 2))

print('-- the clocks')
p = custom('play_time'); G.wait(50)
check('50 ticks', custom('play_time') - p, 50)
check('as long as the world was open', custom('total_world_time') >= custom('play_time'), True)
check('nobody left yet', custom('leave_game'), 0)
before = stats()
check('the game ends well', G.quit(), 0)

print('-- the next day')
f = glob.glob(os.path.join(WORLD, 'players', 'stats', '*.json'))[0]
d = json.load(open(f))
check('left once', d['stats']['minecraft:custom'].get('minecraft:leave_game'), 1)
check('the file has its version', 'DataVersion' in d, True)
G = Game(OUT, WORLD, '--radius', '3', '--no-audio', size=(960, 540), name='life2')
G.ready()
now = stats()
same = lambda s: {k: v for k, v in s.items() if k != 'minecraft:custom'}
check('everything is still there', same(now), same(before))
say('/kill @s'); G.wait(5)
check('a death', custom('deaths'), 1)
check('nobody did it', stats().get('minecraft:killed_by'), None)
check('the timer starts again', custom('time_since_death') < 10, True)
G.quit()
print('stats e2e: %d failed' % len(bad))
sys.exit(1 if bad else 0)
