"""A village as the generator makes it, in the real test build: its villagers find work, beds and the bell, sleep at night,
work and meet by day, none is lost, and what a tick of the game costs with and without them.
usage: e2e_villagertown.py OUTDIR     exit 0 when every check passed.  E2E_BIN=... picks the test build. Seed 1234."""
import glob, os, shutil, struct, sys, time, zlib
from collections import Counter
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1])
bad, T0 = [], time.time()
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
WORLD = os.path.join(OUT, 'world')
AT = 800, -480


def check(name, ok, seen=''):
    print('%5.1f %s  %s%s' % (time.time() - T0, 'ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)


def plain(v):
    if isinstance(v, tuple): v = v[1]
    if isinstance(v, dict): return {n: plain(x) for n, x in v.items()}
    return [plain(x) if isinstance(x, tuple) else x for x in v] if isinstance(v, list) else v


def saved():
    r = []
    for f in glob.glob(os.path.join(WORLD, '**/entities/*.mca'), recursive=True):
        d = open(f, 'rb').read()
        for i in range(1024 if len(d) >= 8192 else 0):
            at = struct.unpack_from('>I', d, 4 * i)[0] >> 8
            if at:
                n, = struct.unpack_from('>I', d, at * 4096); b = d[at * 4096 + 5:at * 4096 + 4 + n]
                b = zlib.decompress(b, 47) if d[at * 4096 + 4] != 3 else b
                r += [e for e in plain(nbtfile.read(b))['Entities'] if e['id'] == 'minecraft:villager']
    return r


def start(name):
    g = Game(OUT, WORLD, '--seed', '1234', '--creative', '--radius', '7', name=name)
    g.send('spawning 0'); g.ready(); g.send('fly 1'); g.send('tp %d 120 %d' % AT); g.wait(3); g.ready(); g.wait(30)
    g.look(45, 45); return g


def cmd(line): G.send('chat /' + line); G.wait(2)
def run(n):
    """n ticks -> milliseconds for each"""
    t = time.time(); k = n
    while k > 0: G.wait(min(k, 50)); k -= 50; G.ents('villager')
    return (time.time() - t) * 1000 / n


def reopen(name):
    global G
    check('saved and closed (%s)' % name, G.quit() == 0); v = saved(); G = start(name); return v


def held(v, what): return [tuple(e['Brain']['memories'][what]['value']['pos']) for e in v if what in e.get('Brain', {}).get('memories', {})]


G = start('first'); cmd('gamerule advance_time false'); cmd('time set 2000'); cmd('difficulty peaceful')
n = len(G.ents('villager')); check('the generator made villagers', n > 3, n)
ms = run(1500); G.shot('day')
v = reopen('second'); grown = [e for e in v if e.get('Age', 0) >= 0]
jobs = Counter(e['VillagerData']['profession'][10:] for e in v)
home, job, meet = (held(v, 'minecraft:' + k) for k in ('home', 'job_site', 'meeting_point'))
print('      %d villagers, %d grown: %s' % (len(v), len(grown), dict(jobs)))
print('      %d have a bed, %d a job site, %d the bell' % (len(home), len(job), len(meet)))
check('none is lost', len(v) >= n, (n, len(v)))
check('work was found', len(job) >= 1 and all(e['VillagerData']['profession'] != 'minecraft:none' for e in v if 'minecraft:job_site' in e['Brain']['memories']), jobs)
check('no two share a job site or a bed', len(set(job)) == len(job) and len(set(home)) == len(home), (job, home))
check('most have a bed', len(home) * 2 >= len(v), len(home))
cmd('time set 9500'); G.wait(20); run(900); G.shot('meeting')
if meet:
    m = Counter(meet).most_common(1)[0][0]; d = sorted(((e['pos'][0] - m[0]) ** 2 + (e['pos'][2] - m[2]) ** 2) ** .5 for e in G.ents('villager'))
    print('      in the afternoon, blocks from the bell:', [round(x) for x in d]); check('they meet at the bell', d[len(d) // 3] < 16, d)
cmd('time set 13000'); night = run(1500); G.shot('night')
v = reopen('third'); asleep = [e for e in v if 'sleeping_pos' in e or 'SleepingX' in e]
print('      asleep: %d of %d with a bed' % (len(asleep), len(held(v, 'minecraft:home'))))
check('at night they sleep', len(asleep) * 2 >= len(held(v, 'minecraft:home')) > 0, len(asleep))
cmd('time set 2000'); day2 = run(400)
b = G.ents('villager'); check('all are still there', len(b) >= n, len(b))
cmd('kill @e[type=minecraft:villager]'); G.wait(40); empty = run(400)
print('      a tick: %.2f ms by day, %.2f at night, %.2f the next day; %.2f without the villagers' % (ms, night, day2, empty))
check('a villager costs less than half a millisecond', (day2 - empty) / max(len(b), 1) < .5, (day2 - empty) / max(len(b), 1))
check('it quits cleanly', G.quit() == 0)
if not bad and not os.environ.get('KEEP_WORLD'): shutil.rmtree(os.path.join(OUT, 'world'))      # it is of use only after a failure
print('villager town:', 'all passed' if not bad else '%d failed' % len(bad)); sys.exit(bool(bad))
