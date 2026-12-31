"""Game rules chosen on the way to a new world, with the mouse and the keys only: Create New World, More, Game Rules; then the
world has them, in the game and in its file, and the next new world begins with the defaults again.
usage: e2e_gamerules.py OUTDIR     exit 0 when every check passed (the worlds are deleted then)"""
import glob, gzip, os, shutil, struct, sys, traceback
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1])
SAVES = os.path.join(OUT, 'home/saves')
CMD, KEY_A = 2, 0
TITLE, WORLDS, CREATE, PAUSE = 1, 2, 3, 19                          # SC_* of ui.inc
W, H = 427, 240                                                     # GUI pixels at scale 2
bad = []


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok:
        bad.append(name)


def nbt(path):
    """A gzip NBT file as dicts and lists"""
    d, at = gzip.open(path).read(), 0
    def take(f):
        nonlocal at
        v = struct.unpack_from('>' + f, d, at); at += struct.calcsize('>' + f)
        return v[0]
    def text():
        nonlocal at
        n = take('H'); at += n
        return d[at - n:at].decode()
    def val(t):
        if t < 7: return take(' bhiqfd'[t])
        if t in (7, 11, 12): return [take({7: 'b', 11: 'i', 12: 'q'}[t]) for _ in range(take('i'))]
        if t == 8: return text()
        if t == 9:
            k = take('b')
            return [val(k) for _ in range(take('i'))]
        r = {}
        while (k := take('b')):
            n = text(); r[n] = val(k)
        return r
    t = take('b'); text()
    return val(t)


def rules(folder): return nbt(os.path.join(SAVES, folder, 'data/minecraft/game_rules.dat'))['data']


def play(g):
    def click(x, y):
        g.send('mouse %d %d' % (x * 2, y * 2)); g.wait(1)
        g.send('mdown 0 0'); g.wait(1); g.send('mup 0 0'); g.wait(1)
    def typed(text):
        g.tap(KEY_A, CMD); g.send('type ' + text); g.wait(1)
    def to_title():
        g.tap(ESC); g.wait(1)
        click((W - 212) // 2 + 100, (H - 166) // 4 + 156); g.wait(3)
        check('at the title', g.screen() == TITLE, g.screen())
    def create(name):
        click(W // 2, H // 4 + 58)
        if g.screen() == WORLDS:
            click(W // 2 + 80, H - 42)
        check('the create screen', g.screen() == CREATE, g.screen())
        typed(name)
        click(337, 10)                                              # More
    def rule(name, value=None):
        """Searches for it; a switch is clicked, a number typed"""
        click(W // 2, 24); typed(name)
        click(298, 75)
        if value is not None:
            typed(str(value))
    def begin():
        click(130, H - 17)
        g.ready(); g.wait(5)
        check('the world opens', g.screen() == 0, g.screen())

    g.ready(); g.wait(3)
    to_title()
    print('-- a world with rules of its own')
    create('Ruled')
    g.shot('more')
    click(W // 2, 51)
    here = g.screen()
    check('Game Rules opens', here not in (0, TITLE, WORLDS, CREATE), here)
    g.shot('rules')
    rule('keep_inventory'); rule('advance_time'); rule('random_tick_speed', 12)
    g.shot('number')
    click(130, H - 17)
    check('Done leads back', g.screen() == CREATE, g.screen())
    click(W // 2, 51); rule('pvp'); g.tap(ESC); g.wait(1)
    check('Escape leads back', g.screen() == CREATE, g.screen())
    begin()
    clock = [g.ask('clock') for _ in range(2) if g.wait(20) is None]
    clock = [c.split() for c in clock]                          # "clock GAME of day TIME day N"
    check('the day stands still while the game goes on', clock[0][4] == clock[1][4] and clock[0][1] != clock[1][1], clock)
    g.send('give minecraft:apple 5'); g.wait(1)
    g.send('hurt 1000'); g.wait(5); g.send('respawn'); g.wait(5)
    check('the inventory is kept', g.count('apple') == 5, g.inv())
    to_title()
    r = rules('Ruled')
    check('the file has the three', (r['minecraft:keep_inventory'], r['minecraft:advance_time'], r['minecraft:random_tick_speed']) == (1, 0, 12), r)
    check('and not what Escape dropped', r['minecraft:pvp'] == 1, r)
    print('-- the next one begins with the defaults')
    create('Plain')
    click(W // 2, 51); click(130, H - 17)
    begin(); to_title()
    p = rules('Plain')
    check('defaults', (p['minecraft:keep_inventory'], p['minecraft:advance_time'], p['minecraft:random_tick_speed']) == (0, 1, 3), p)
    check('all else is the same in both', {k for k in r if r[k] != p[k]} == {'minecraft:keep_inventory', 'minecraft:advance_time', 'minecraft:random_tick_speed'},
          {k: (r[k], p[k]) for k in r if r[k] != p[k]})
    check('the script ends cleanly', g.quit() == 0)


shutil.rmtree(OUT, ignore_errors=True)
os.makedirs(SAVES)
g = Game(OUT, os.path.join(SAVES, 'First'), '--seed', '7', '--radius', '4', size=(854, 480), name='rules')
try:
    play(g)
except Exception:
    traceback.print_exc(); bad.append('the script')
finally:
    if g.p.poll() is None: g.kill()
if not bad:
    shutil.rmtree(os.path.join(OUT, 'home'))
print('%d failed' % len(bad))
sys.exit(1 if bad else 0)
