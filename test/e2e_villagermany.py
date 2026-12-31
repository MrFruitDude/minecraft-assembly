"""What many villagers at once cost, in the real test build: each has a bed and a job site, all share a bell.
usage: e2e_villagermany.py OUTDIR [N, 30]     exit 0 when every check passed.  E2E_BIN=... picks the test build.
A figure is the median of blocks of 25 ticks, less the median without villagers before and after; CPU time of the whole
process next to it, which other work on the machine does not lengthen as much."""
import glob, os, shutil, statistics, struct, subprocess, sys, time, zlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1]); N = int(sys.argv[2]) if len(sys.argv) > 2 else 30
bad, Y = [], 150
Y1 = Y + 1
SITES = 'composter lectern barrel fletching_table cartography_table smithing_table grindstone stonecutter loom smoker blast_furnace brewing_stand'.split()
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)


def cmd(line, n=1): G.send('chat /' + line); G.wait(n)
def cpu():
    t = subprocess.run(['ps', '-o', 'time=', '-p', str(PID)], capture_output=True, text=True).stdout.strip().split(':')
    return sum(float(v) * 60 ** i for i, v in enumerate(reversed(t)))


def settle():
    """until nothing is made in the background any more: the world around, meshes, light"""
    quiet = 0
    for i in range(80):
        a = cpu(); time.sleep(.25); quiet = quiet + 1 if cpu() - a < .02 else 0
        if quiet == 3: return True
        if i % 8 == 7: G.wait(1)
    return False


def measure(name, ticks):
    """-> ms a tick: median and slowest block by the clock, CPU"""
    r, c = [], cpu()
    for _ in range(ticks // 25):
        t = time.perf_counter(); G.wait(25); r.append((time.perf_counter() - t) * 40)
    m = statistics.median(r), max(r), (cpu() - c) * 1000 / ticks
    print('      %-34s %.3f ms a tick, slowest block %.3f, CPU %.3f' % ((name,) + m), flush=True); return m


def plain(v):
    if isinstance(v, tuple): v = v[1]
    if isinstance(v, dict): return {n: plain(x) for n, x in v.items()}
    return [plain(x) if isinstance(x, tuple) else x for x in v] if isinstance(v, list) else v


def saved():
    r = []
    for f in glob.glob(os.path.join(OUT, 'world', '**/entities/*.mca'), recursive=True):
        d = open(f, 'rb').read()
        for i in range(1024 if len(d) >= 8192 else 0):
            at = struct.unpack_from('>I', d, 4 * i)[0] >> 8
            if at:
                n, = struct.unpack_from('>I', d, at * 4096); b = d[at * 4096 + 5:at * 4096 + 4 + n]
                b = zlib.decompress(b, 47) if d[at * 4096 + 4] != 3 else b
                r += [e for e in plain(nbtfile.read(b))['Entities'] if e['id'] == 'minecraft:villager']
    return r


def summon():
    for x, z in cells: cmd('summon minecraft:villager %d.5 %d %d.5' % (x + 3, Y1, z + 2), 0)


G = Game(OUT, os.path.join(OUT, 'world'), '--seed', '42', '--creative', '--radius', '3', name='game'); G.ready(); G.send('spawning 0')
PID = next(p.pid for p in vars(G).values() if isinstance(p, subprocess.Popen))
G.send('tp 1.5 %d 1.5' % (Y + 14)); G.ready(); G.send('fly 1'); G.look(-45, 35)
cmd('gamerule advance_time false'); cmd('time set 2000'); cmd('difficulty peaceful')
for x in range(0, 64, 32):
    for z in range(0, 64, 32): cmd('fill %d %d %d %d %d %d minecraft:stone' % (x, Y - 8, z, x + 31, Y, z + 31)); cmd('fill %d %d %d %d %d %d minecraft:air' % (x, Y1, z, x + 31, Y1 + 6, z + 31))
cmd('kill @e[type=!player]', 40)
cells = [(4 + 7 * (i % 7), 4 + 7 * (i // 7)) for i in range(N)]
for i, (x, z) in enumerate(cells):
    cmd('setblock %d %d %d minecraft:red_bed[part=foot,facing=east]' % (x, Y1, z)); cmd('setblock %d %d %d minecraft:red_bed[part=head,facing=east]' % (x + 1, Y1, z))
    cmd('setblock %d %d %d minecraft:%s' % (x, Y1, z + 3, SITES[i % len(SITES)]))
cmd('setblock 25 %d 27 minecraft:bell' % Y1); G.wait(300); T = time.time(); check('the world around is made', settle()); print('      after %.0f s' % (time.time() - T))
for k in range(5): measure('nobody, warming up', 1500)
before = measure('nobody', 1500)
summon(); G.wait(1); check('%d villagers' % N, len(G.ents('villager')) == N, len(G.ents('villager')))
rows = [('they look for beds and work', measure('they look for beds and work', 600))]
G.wait(600); rows.append(('at work', measure('at work', 1500))); G.shot('day')
cmd('time set 9500', 100); rows.append(('at the bell', measure('at the bell', 1500))); G.shot('bell')
cmd('time set 13000', 5); rows.append(('to bed', measure('to bed', 400))); G.wait(400)
low = sum(e['pos'][1] > Y1 + .4 for e in G.ents('villager')); rows.append(('asleep', measure('asleep', 1500))); G.shot('night')
check('nearly all lie in a bed', low >= N * .9, low); check('none is lost', len(G.ents('villager')) == N)
cmd('kill @e[type=minecraft:villager]', 60); cmd('time set 2000', 100); settle(); after = measure('nobody again', 1500)
check('the empty world costs the same before and after', abs(before[0] - after[0]) < .08, (before, after))
b, c = (before[0] + after[0]) / 2, (before[2] + after[2]) / 2
for name, m in rows: print('      %-34s %+.3f ms a tick for %d, %.1f us each; CPU %+.3f' % (name, m[0] - b, N, (m[0] - b) * 1000 / N, m[2] - c))
check('all together cost less than a tenth of a tick', max(m[0] for _, m in rows) - b < 5, rows)
# the same again up to the work, to count in the save who had some
summon(); G.wait(1200); check('it quits cleanly', G.quit() == 0); v = saved()
work = sum('minecraft:job_site' in e['Brain']['memories'] and e['VillagerData']['profession'] != 'minecraft:none' for e in v)
home = sum('minecraft:home' in e['Brain']['memories'] for e in v)
print('      in the save: %d villagers, %d with work, %d with a bed' % (len(v), work, home))
check('nearly all have work and a bed', len(v) == N and min(work, home) >= N * .9, (len(v), work, home))
if not bad and not os.environ.get('KEEP_WORLD'): shutil.rmtree(os.path.join(OUT, 'world'))      # it is of use only after a failure
print('villager many:', 'all passed' if not bad else '%d failed' % len(bad)); sys.exit(bool(bad))
