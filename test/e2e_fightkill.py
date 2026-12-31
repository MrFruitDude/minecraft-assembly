"""The win over the dragon, with the game killed (SIGKILL) at random moments around a save: opened again there is one egg, one open portal, one
gateway and no dragon, whatever reached the disk.     usage: E2E_BIN=<copy of the test build> e2e_fightkill.py OUTDIR [TRIALS=30] [SEED]
Exit 0 when every check passed. Trials run in order and their temporary worlds are deleted on success."""
import gzip, math, os, random, shutil, sys, time
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

require_game_slot()
OUT = os.path.abspath(sys.argv[1]); N = int(sys.argv[2]) if len(sys.argv) > 2 else 30; SEED = int(sys.argv[3]) if len(sys.argv) > 3 else 1
os.environ['DIM_OPEN'] = '1'; shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT); names = Blocks()


class World:
    def __init__(self, name): self.name, self.dir = name, os.path.join(OUT, name); self.w = os.path.join(self.dir, 'world')
    def play(self, name, *args):
        g = self.g = Game(self.dir, self.w, '--radius', '8', '--no-audio', *args, size=(160, 90), name=name); g.ready(); g.send('fly 1'); g.send('spawning 0'); return g
    def fight(self):
        f = self.w + '/dimensions/minecraft/the_end/data/minecraft/ender_dragon_fight.dat'
        return {k: v[1] for k, v in nbtfile.read(gzip.open(f).read())['data'][1].items()} if os.path.exists(f) else {}
    def dragons(self): return [e['health'] for e in self.g.ents('ender_dragon')]
    def blocks(self, cells): return [names.name(s) for s in self.g.states(cells)]
    def until(self, what, n=80, t=10):
        for _ in range(n):
            if what(): return True
            self.g.wait(t)
        return False


def gate(i): a = 2 * (i * math.pi / 20 - math.pi); return math.floor(96 * math.cos(a)), 75, math.floor(96 * math.sin(a))


def end(g): g.send('chat /execute in minecraft:the_end run tp @s 0.5 90 -20.5'); g.wait(20); g.ready(); g.send('fly 1')


# a dragon that is about to be gone, on disk
A = World('first'); g = A.play('one', '--seed', '7', '--creative'); g.send('chat /gamerule spawn_mobs false'); end(g)
assert A.until(lambda: len(A.dragons()) == 1), 'no dragon'
g.send('chat /damage @e[type=minecraft:ender_dragon,limit=1] 1000 minecraft:player_attack by @s')
assert A.until(lambda: A.dragons() and A.dragons()[0] <= 0), 'it does not die'
last = g.ticks; LEFT = 0
g.send('save'); g.wait(2); assert g.quit() == 0
P = list(A.fight()['exit_portal_location']); GATE = gate(A.fight()['gateways'][-1])
B = World('probe'); shutil.copytree(A.w, B.w); g = B.play('one'); t = g.ticks
assert B.until(B.dragons, 60, 1) and B.until(lambda: not B.dragons(), 300, 1), 'it stays'; LEFT = g.ticks - t; g.kill(); shutil.rmtree(B.dir)
print('the win comes %d ticks after opening; portal %s, gateway %s' % (LEFT, P, GATE), flush=True)


def trial(i):
    r = random.Random('%d %d' % (SEED, i)); w = World('t%d' % i); shutil.copytree(A.w, w.w); g = w.play('one'); w.until(w.dragons, 60, 1); g.wait(max(1, LEFT - 12 - g.ticks))
    at = r.randrange(0, 25); after = r.randrange(0, 4); ms = r.choice((0, r.uniform(0, 10), r.uniform(0, 80)))
    auto = i % 2                                                                                             # every other time the save the game makes by itself, for
    if auto: g.send('chat /fill -90 10 -90 90 10 90 minecraft:glass')                                        # the pause screen: blocks and entities side by side,
    if at: g.wait(at)                                                                                        # with 144 chunks to write
    if auto: g.send('tap 53 0')
    else: g.send('save')
    if after: g.wait(after)
    elif auto: g.num('screen')
    time.sleep(ms / 1000); g.kill()
    g = w.play('two'); f = w.fight(); seen = []; won.append(f['dragon_killed'])                               # a batch that was only in the journal is there now
    how = ('auto' if auto else '') + 'save at %+d, killed %d ticks and %.0f ms later, %s' % (at - 12, after, ms, 'won' if f['dragon_killed'] else 'not won')
    d = len(w.dragons()) if w.until(w.dragons, 40, 1) else 0
    if d != (0 if f['dragon_killed'] else 1) and not (d == 0 and -7 < at - 12 <= 0): seen.append('%d dragons' % d)      # one with a few ticks left is gone before the first look
    if not w.until(lambda: not w.dragons()): seen.append('it does not die')
    g.wait(20); new = w.until(w.dragons, 14, 100)                                                                # one that is missed comes after 1200 ticks
    if new: seen.append('a new dragon')
    eggs = w.blocks([(P[0], y, P[2]) for y in range(P[1], P[1] + 12)]).count('dragon_egg')
    if eggs != 1: seen.append('%d eggs' % eggs)
    if w.blocks([(P[0] + 1, P[1], P[2])]) != ['end_portal']: seen.append('the portal is closed')
    g.send('chat /tp @s %d %d %d' % (GATE[0], GATE[1] + 10, GATE[2])); g.wait(5); g.ready()
    if w.blocks([GATE]) != ['end_gateway']: seen.append('no gateway')
    g.send('save'); g.wait(3); q = g.quit(); f = w.fight()
    if q or len(f['gateways']) != 19 or not f['previously_killed']: seen.append('exit %s, %d gateways left' % (q, len(f['gateways'])))
    if not seen: shutil.rmtree(w.dir, ignore_errors=True)
    print('%s  %2d %s%s' % ('FAIL' if seen else 'ok  ', i, how, '   seen: ' + ', '.join(seen) if seen else ''), flush=True); return bool(seen)


won = []
bad = sum(trial(i) for i in range(N))
print('%d with the win on disk, %d without' % (sum(won), N - sum(won)))
if not 0 < sum(won) < N: bad += 1; print('FAIL  both have to occur')
if not bad: shutil.rmtree(OUT, ignore_errors=True)
print('%d of %d failed' % (bad, N) if bad else 'all ok'); sys.exit(bool(bad))
