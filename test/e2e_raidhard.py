"""Raids on hard and normal, riders, healing witches and defeat, in the real test build.
usage: e2e_raidhard.py OUTDIR [hard|normal|loss]     exit 0 when every check passed.  E2E_BIN=... picks the test build.
How many come: Horizon's raid.rs (SPAWNS and bonus): the least and the most of every kind and wave."""
import glob, gzip, math, os, shutil, sys, time
from collections import Counter
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

OUT, WHAT = os.path.abspath(sys.argv[1]), sys.argv[2] if len(sys.argv) > 2 else 'hard'
bad, Y = [], 150
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
WORLD, T0 = os.path.join(OUT, 'world'), time.time()
KINDS = ('pillager', 'vindicator', 'evoker', 'illusioner', 'witch', 'ravager')
#            wave 1  2  3  4  5  6  7
BASE = {'vindicator': (0, 2, 0, 1, 4, 2, 5), 'evoker': (0, 0, 0, 0, 1, 1, 2), 'pillager': (4, 3, 3, 4, 4, 4, 2),
        'witch': (0, 0, 0, 3, 0, 0, 1), 'ravager': (0, 0, 1, 0, 1, 0, 2)}


def bounds(kind, wave, hard):
    n = BASE[kind][wave - 1]
    more = {'pillager': 2 if hard else 1, 'vindicator': 2 if hard else 1, 'witch': 0 if wave <= 2 or wave == 4 else 1}.get(kind, 0)
    return n, n + more


def check(name, ok, seen=''):
    print('%5.1f %s  %s%s' % (time.time() - T0, 'ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % str(seen)[:600]), flush=True)
    if not ok: bad.append(name)
def cmd(line, n=1): G.send('chat /' + line); G.wait(n)
def raiders(): return [e for e in G.ents() if e['type'] in KINDS and e['health'] > 0]
def kill():
    for q in KINDS: cmd('kill @e[type=minecraft:%s]' % q, 0)
    G.wait(25)
def until(what, limit, step=10):
    for n in range(0, limit, step):
        if what(): return n
        G.wait(step)
    return None
def plain(v):
    if isinstance(v, tuple): v = v[1]
    if isinstance(v, dict): return {n: plain(x) for n, x in v.items()}
    return [plain(x) if isinstance(x, tuple) else x for x in v] if isinstance(v, list) else v
def raids():
    f = glob.glob(os.path.join(WORLD, '**/raids.dat'), recursive=True)
    return plain(nbtfile.read(gzip.decompress(open(f[0], 'rb').read())))['data'].get('raids', []) if f else []


G = Game(OUT, WORLD, '--seed', '42', '--creative', name=WHAT); G.ready(); G.send('spawning 0')
G.send('tp 8.5 %d 8.5' % (Y + 12)); G.ready()
cmd('gamerule advance_time false'); cmd('time set noon'); cmd('difficulty ' + ('hard' if WHAT == 'hard' else 'normal'))
EDGE = int(os.environ.get('EDGE', 128))           # a wave comes up to 104 blocks away; off the floor it would stand 80 lower, too far, and leave
for x in range(-EDGE, EDGE, 32):
    for z in range(-EDGE, EDGE, 32): cmd('fill %d %d %d %d %d %d minecraft:stone' % (x, Y, z, x + 31, Y, z + 31))
G.wait(20)
cmd('kill @e[type=!player]'); G.send('tp 8.5 %d 5.5' % (Y + 1))
cmd('fill 7 %d 7 9 %d 9 minecraft:glass' % (Y + 1, Y + 3)); cmd('fill 8 %d 8 8 %d 8 minecraft:air' % (Y + 1, Y + 2))
cmd('setblock 7 %d 8 minecraft:composter' % (Y + 1)); cmd('setblock 9 %d 8 minecraft:bell' % (Y + 1))
cmd('summon minecraft:villager 8.5 %d 8.5 {PersistenceRequired:1b}' % (Y + 1)); G.wait(200)
cmd('gamemode survival'); cmd('effect give @s minecraft:resistance infinite 255 true')
cmd('effect give @s minecraft:saturation infinite 0 true'); cmd('effect give @s minecraft:bad_omen 100', 3)
cmd('effect clear @s minecraft:raid_omen'); cmd('effect give @s minecraft:raid_omen 1')      # Bad Omen left the place, 30 seconds become one

if WHAT == 'loss':
    check('a wave comes', until(raiders, 900) is not None, G.ents())
    kill(); cmd('tp @s 8.5 %d 5.5' % (Y + 1)); check('and the second, with vindicators', until(lambda: [e for e in raiders() if e['type'] == 'vindicator'], 900) is not None, G.ents())
    G.shot('wave'); cmd('kill @e[type=minecraft:villager]'); cmd('setblock 9 %d 8 minecraft:air' % (Y + 1))
    G.wait(60); G.shot('defeat')
    k = sorted(raiders(), key=lambda e: e['type'] != 'vindicator'); check('the raiders live on', len(k) >= 4, k)
    if k: cmd('tp @s %f %d %f' % (k[0]['pos'][0], Y + 1, k[0]['pos'][2] - 4)); cmd('gamemode creative'); G.aim(k[0]['pos'][0], Y + 2, k[0]['pos'][2]); G.wait(3); G.shot('cheer')
    G.wait(700); check('it quits cleanly', G.quit() == 0)
    check('the raid is over', not raids(), raids())
else:
    hard, n, rode = WHAT == 'hard', 0, {}
    while n < 9 and until(raiders, 900) is not None:
        n += 1; G.wait(3); k = raiders(); c = Counter(e['type'] for e in k)
        want = {q: bounds(q, n, hard) for q in BASE} if n <= 7 else {}
        check('wave %d: %s' % (n, ' '.join('%d %s' % (v, q) for q, v in sorted(c.items()))),
              want and all(a <= c[q] <= b + (q in ('pillager', 'vindicator', 'evoker')) * (2 if n >= 5 else 0) for q, (a, b) in want.items()), want)
        up = {}                                 # by id: the ravagers of a wave come on the same spot
        if os.environ.get('SHOW'): print('      ', [(e['id'], e['type'], [round(v, 1) for v in e['pos']]) for e in k])
        for r in (e for e in k if e['type'] == 'ravager'):
            up.update({e['id']: e['type'] for e in k if e['type'] != 'ravager' and math.dist(e['pos'][::2], r['pos'][::2]) < 0.8 and 1 < e['pos'][1] - r['pos'][1] < 3})
        rode[n] = list(up.values())
        if rode[n]:
            r = next(e for e in k if e['type'] == 'ravager'); x, y, z = r['pos']
            cmd('gamemode creative'); cmd('tp @s %f %f %f' % (x + 5, y, z)); G.aim(x, y + 1.5, z); G.wait(2); G.shot('riders%d' % n)
            G.wait(40); k = raiders()
            r = next(e for e in k if e['id'] == r['id'])
            on = [e for e in k if e['type'] != 'ravager' and math.dist(e['pos'][::2], r['pos'][::2]) < 0.8 and 1 < e['pos'][1] - r['pos'][1] < 3]
            check('they ride on for 40 ticks (it went %.1f blocks)' % math.dist(r['pos'], (x, y, z)), len(on) >= 1, k)
            cmd('kill @e[type=minecraft:ravager]', 45)
            down = [e for e in raiders() if e['id'] in [q['id'] for q in on]]
            check('and stand when it is dead', down and all(abs(e['pos'][1] - Y - 1) < 0.6 for e in down), down); cmd('gamemode survival')
        if c['witch'] >= 2:                     # a wounded pillager between witches: nobody but a witch can heal it
            cmd('gamemode creative'); w = next(e for e in k if e['type'] == 'witch'); p = next(e for e in k if e['type'] == 'pillager')
            for q in ('vindicator', 'evoker', 'ravager'): cmd('kill @e[type=minecraft:%s]' % q, 0)
            cmd('execute as @e[type=minecraft:pillager] run damage @s 21 minecraft:generic')
            low = [e['health'] for e in raiders() if e['type'] == 'pillager']; best = low; flew = 0
            for _ in range(60):
                G.wait(10); e = G.ents(); flew = max(flew, sum(q['type'] == 'splash_potion' for q in e))
                best = [q['health'] for q in e if q['type'] == 'pillager']
                if flew and max(best or [0]) > max(low): break
            check('a witch heals the wounded', flew and low and max(low) <= 4 and max(best or [0]) > max(low), (low, best, flew)); G.shot('heal'); cmd('gamemode survival')
        kill(); cmd('tp @s 8.5 %d 5.5' % (Y + 1))
    check('%s has %d waves' % (WHAT, 7 if hard else 5), n == (7 if hard else 5), n)
    check('who rides: a pillager in wave 5' + (', an evoker and a vindicator in wave 7' if hard else ''),
          rode.get(3) == [] and rode.get(5) == ['pillager'] and (not hard or sorted(rode.get(7, [])) == ['evoker', 'vindicator']), rode)
    G.shot('victory'); G.wait(650); check('it quits cleanly', G.quit() == 0); check('the raid is over', not raids(), raids())
print('%d checks failed: %s' % (len(bad), bad) if bad else 'all passed')
sys.exit(bool(bad))
