"""Nobody a structure brings may be lost or come twice when the game is killed, at any moment.
usage: sg_kill.py OUTDIR [TRIALS=24] [SEED=1]      E2E_BIN=... picks the test build. Inside a queue ticket. Exit 0: all passed.
Each trial is a new world: the village at 800, -480 is made, a block is set in each of its chunks, the player leaves, so that every
record is written again without the mobs' batch, and the game is killed after 0 to 700 random ticks (the batch comes after 600) plus
some milliseconds; every third trial is killed 0 to 60 ms after the first entity file shows up, so while the batch is written. The world
is opened again, changed again, killed again at a random moment, opened once more and closed properly. Then the village must have as
many of each kind as the generator makes there, every UUID once, and no list may be left in its chunks."""
import glob, os, random, shutil, sys, time
from collections import Counter
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import sg_saves as S

OUT = os.path.abspath(sys.argv[1]); N = int((sys.argv + ['24'])[2]) if len(sys.argv) > 2 else 24
RNG = random.Random(int(sys.argv[3]) if len(sys.argv) > 3 else 1)
AT, R = (800, -480), 112
LOOSE = 'item', 'falling_block', 'arrow', 'experience_orb'
os.makedirs(OUT, exist_ok=True)


def chunks(world, kind):
    for f in glob.glob(os.path.join(world, 'dimensions/minecraft/overworld', kind, '*.mca')):
        for at in S.places(f): yield S.chunk_at(f, at)


def near(l): return [e for e in l if abs(e['Pos'][0] - AT[0]) < R and abs(e['Pos'][2] - AT[1]) < R and e['id'][10:] not in LOOSE]
def deep(e): return [e] + [q for p in e.get('Passengers', []) for q in deep(p)]
def listed(world): return near([e for c in chunks(world, 'region') for e in c.get('entities', [])])
def saved(world): return near([q for c in chunks(world, 'entities') for e in c.get('Entities', []) for q in deep(e)])
def kinds(l): return Counter(e['id'][10:] for e in l)


def again(world):
    """how many chunks of the village were written again with the glass in them"""
    n = 0
    for c in chunks(world, 'region'):
        if abs(c['xPos'] * 16 - AT[0]) < 64 and abs(c['zPos'] * 16 - AT[1]) < 64:
            n += any('tinted_glass' in str(p) for s in c.get('sections', []) for p in s.get('block_states', {}).get('palette', []))
    return n


def start(world, name):
    g = Game(OUT, world, '--seed', '1234', '--creative', '--radius', '5', name=name)
    g.send('spawning 0'); g.send('tp %d 120 %d' % AT); g.wait(1); g.ready(); g.send('fly 1'); g.wait(3)
    return g


def touch_and_leave(g, y):
    g.send('chat /fill %d %d %d %d %d %d tinted_glass' % (AT[0] - 72, y, AT[1] - 72, AT[0] + 72, y, AT[1] + 72)); g.wait(1)
    g.send('tp %d 120 %d' % (AT[0] + 480, AT[1]))


def killed(g, world, batch):
    if batch:
        t = time.time(); g.send('wait 900')
        while time.time() - t < 20 and not glob.glob(os.path.join(world, 'dimensions/minecraft/overworld/entities/*')): time.sleep(0.0005)
        ms = RNG.uniform(0, 60); time.sleep(ms / 1000); g.kill(); return 'batch+%.0fms' % ms
    n, ms = RNG.randrange(700), RNG.uniform(0, 15)
    g.wait(max(n, 1)); g.send('wait 50'); time.sleep(ms / 1000); g.kill(); return '%d+%.0fms' % (n, ms)


W = os.path.join(OUT, 'w')
shutil.rmtree(W, ignore_errors=True)
g = start(W, 'ref'); g.kill(); want = kinds(listed(W) + saved(W)); shutil.rmtree(W)
print('made there: %s' % dict(want), flush=True)
bad, lost, twice, early = 0 if want['villager'] else 1, 0, 0, Counter()
for k in range(N):
    t = time.time()
    g = start(W, 'a'); touch_and_leave(g, 200); one = killed(g, W, k % 3 == 2); n = again(W); a = len(listed(W)), len(saved(W))
    g = start(W, 'b'); touch_and_leave(g, 201); two = killed(g, W, False); b = len(listed(W)), len(saved(W))
    g = start(W, 'c'); g.wait(20); code = g.quit()
    l = saved(W); now = kinds(l); double = sum(v - 1 for v in Counter(tuple(e['UUID']) for e in l).values()); left = len(listed(W))
    less, more = sum((want - now).values()), sum((now - want).values())
    ok = not (less or more or double or left or code); bad += not ok; lost += less; twice += more + double
    early['before' if not a[1] else 'after'] += n > 0
    print('%s %2d  killed at %s, then %s; %d chunks written again; lists/saved %s, %s; lost %d, too many %d, same UUID %d, lists left %d, exit %d, %.0f s%s' %
          ('ok  ' if ok else 'FAIL', k, one, two, n, a, b, less, more, double, left, code, time.time() - t, '' if ok else ' %s' % dict(now)), flush=True)
    shutil.rmtree(W)
print('sg_kill: %d trials, %d kills, %d failed; %d lost, %d twice; killed with rewritten chunks before the batch %d, after it %d' % (N, 2 * N, bad, lost, twice, early['before'], early['after']))
sys.exit(bool(bad))
