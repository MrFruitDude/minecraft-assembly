"""An easy raid in the real test build, from the ominous bottle to Hero of the Village, on a stone floor in the air.
usage: e2e_raid.py OUTDIR     exit 0 when every check passed.  E2E_BIN=... picks the test build.
The village is one villager with a composter and a bell in the walls of a glass cell. Raiders fall to a sword hit where the hero has to be earned, the others to /kill."""
import glob, gzip, os, shutil, struct, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1])
bad, Y = [], 150
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
WORLD = os.path.join(OUT, 'world')
KINDS = ('pillager', 'vindicator', 'evoker', 'witch', 'ravager', 'illusioner')
T0 = time.time()


def start(name, *args):
    g = Game(OUT, WORLD, *args, name=name); g.ready(); g.send('spawning 0'); return g


def check(name, ok, seen=''):
    print('%5.1f %s  %s%s' % (time.time() - T0, 'ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % str(seen)[:600]), flush=True)
    if not ok: bad.append(name)


def plain(v):
    if isinstance(v, tuple): v = v[1]
    if isinstance(v, dict): return {n: plain(x) for n, x in v.items()}
    return [plain(x) if isinstance(x, tuple) else x for x in v] if isinstance(v, list) else v


def cmd(line, n=2): G.send('chat /' + line); G.wait(n)
def raiders(): return [e for e in G.ents() if e['type'] in KINDS]
def short(l): return [(e['id'], e['type'], [round(v) for v in e['pos']], e['health']) for e in l]
def raids():
    r = []
    for f in glob.glob(os.path.join(WORLD, '**/raids.dat'), recursive=True):
        r.append(plain(nbtfile.read(gzip.decompress(open(f, 'rb').read()))))
    return r
def player():
    f = glob.glob(os.path.join(WORLD, '**/players/**/*.dat'), recursive=True)
    return plain(nbtfile.read(gzip.decompress(open(f[0], 'rb').read()))) if f else {}
def effects(): return {e['id'][10:]: e for e in player().get('active_effects', [])}


def until(what, limit, step=10):
    """ticks until what() is true, or None"""
    for n in range(0, limit, step):
        if what(): return n
        G.wait(step)
    return None


def reopen(name):
    global G
    check('saved and closed before %s' % name, G.quit() == 0)
    r = raids()
    G = start(name)
    return r


G = start('first', '--seed', '42', '--creative')
G.send('tp 8.5 %d 8.5' % (Y + 12)); G.ready()
cmd('gamerule advance_time false'); cmd('time set noon'); cmd('difficulty easy')
# large enough that the waves, which come up to 104 blocks from the middle, find ground at the village's height
for x in range(-128, 160, 32):
    for z in range(-128, 160, 32):
        cmd('fill %d %d %d %d %d %d minecraft:stone' % (x, Y, z, x + 31, Y, z + 31), 1)
G.wait(20)
cmd('kill @e[type=!player]'); G.send('tp 8.5 %d 5.5' % (Y + 1))
cmd('fill 7 %d 7 9 %d 9 minecraft:glass' % (Y + 1, Y + 3)); cmd('fill 8 %d 8 8 %d 8 minecraft:air' % (Y + 1, Y + 2))
cmd('setblock 7 %d 8 minecraft:composter' % (Y + 1)); cmd('setblock 9 %d 8 minecraft:bell' % (Y + 1))
cmd('summon minecraft:villager 8.5 %d 8.5 {PersistenceRequired:1b}' % (Y + 1)); G.wait(200)
check('one villager', len(G.ents('villager')) == 1, G.ents())
cmd('gamemode survival'); cmd('effect give @s minecraft:resistance infinite 255 true')
cmd('effect give @s minecraft:saturation infinite 0 true')

# ---- the bottle
cmd('clear'); cmd('give @s minecraft:ominous_bottle[ominous_bottle_amplifier=0]'); G.tap(DIGITS[0])
check('the bottle is in the hand', sum(n for _, n, _ in G.inv().values()) == 1, G.inv())
G.look(0, -60); G.buttons(RIGHT); G.wait(45); G.buttons(0); G.wait(3)
check('it was drunk', not G.inv(), G.inv())
G.shot('omen')
r = reopen('second')
e = effects()
check('in a village it is Raid Omen now', 'raid_omen' in e and 'bad_omen' not in e, e)
check('of 30 seconds', 480 < e.get('raid_omen', {}).get('duration', 0) <= 600, e)
check('its place is in the player\'s file', len(player().get('raid_omen_position', [])) == 3, player().get('raid_omen_position'))

# ---- the raid
t = until(lambda: bool(raiders()), 1500)
check('a wave comes', t is not None, G.ents())
G.wait(20); G.shot('wave1')
seen, before = [], raiders()
r = reopen('third')
d = r[0]['data'] if r else {}
check('one raid in raids.dat', len(d.get('raids', [])) == 1, r)
print('      ' + str(d))
check('the raiders are back after loading', until(lambda: len(raiders()) == len(before) > 0, 300) is not None, (short(before), short(raiders())))   # their chunks come after the player's
G.wait(20); G.shot('loaded')
cmd('give @s minecraft:netherite_sword[enchantments={"minecraft:sharpness":255}]'); G.tap(DIGITS[0])


def strike():
    """one raider beside the player, and the sword"""
    p = G.pos(); k = raiders()
    if not k: return False
    k = min(k, key=lambda q: math.dist(q['pos'], p))
    cmd('tp @s %f %f %f' % (k['pos'][0], k['pos'][1], k['pos'][2] - 2), 1)
    for _ in range(25):                     # it walks: beside it again before every blow
        n = [q for q in raiders() if q['id'] == k['id']]
        if not n or n[0]['health'] <= 0: return True
        q = n[0]['pos']; cmd('tp @s %f %f %f' % (q[0], q[1], q[2] - 1.5), 1); G.wait(12)
        n = [q for q in raiders() if q['id'] == k['id']]
        if n: q = n[0]['pos']; G.aim(q[0], q[1] + 1, q[2]); G.click(LEFT); G.wait(2)
    return False


check('a raider falls to the sword', strike(), short(raiders()))
won = False
for wave in range(1, 6):
    k = raiders(); seen.append(sorted(q['type'] for q in k)); print('      wave %d: %s' % (wave, ' '.join(seen[-1])))
    for q in KINDS: cmd('kill @e[type=minecraft:%s]' % q, 1)
    G.wait(25)
    cmd('tp @s 8.5 %d 5.5' % (Y + 1))
    G.shot('between%d' % wave)
    if until(lambda: bool(raiders()), 700) is None: won = True; break
    G.wait(5); G.shot('wave%d' % (wave + 1))
check('an easy raid has three waves', won and len(seen) == 3, seen)
G.shot('victory')
r = reopen('fourth')
e = effects()
check('Hero of the Village', 'hero_of_the_village' in e, e)
print('      ' + str(r))
G.wait(700); G.shot('after')
check('it quits cleanly', G.quit() == 0)
r = raids()
check('the raid is gone from the file', r and not r[0]['data'].get('raids'), r)
print('%d checks failed: %s' % (len(bad), bad) if bad else 'all passed')
sys.exit(bool(bad))
