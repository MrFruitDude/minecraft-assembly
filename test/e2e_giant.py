"""The giant in the real test build, and how fast far monsters vanish, against the numbers of Horizon's ai.rs, drops.rs and species.rs.
usage: e2e_giant.py OUTDIR     exit 0 when every check passed.  E2E_BIN=... picks the test build."""
import os, re, shutil, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1])
bad, Y = [], 150
S = Y + 1
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
T0 = time.time()


def check(name, ok, seen=''):
    print('%5.1f %s  %s%s' % (time.time() - T0, 'ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % str(seen)[:300]), flush=True)
    if not ok: bad.append(name)
def cmd(line, n=2): G.send('chat /' + line); G.wait(n)
def giant(): e = G.ents('giant'); return e[0] if e else None
def heard(): G.log.flush(); return re.findall(r'^< heard (\S+) ', open(os.path.join(OUT, 'giant.log'), errors='replace').read(), re.M)
def clean(): cmd('kill @e[type=!player]', 25); cmd('kill @e[type=!player]', 5)


G = Game(OUT, os.path.join(OUT, 'world'), '--seed', '42', '--creative', name='giant'); G.ready(); G.send('spawning 0')
G.send('tp 0.5 %d 0.5' % (Y + 12)); G.ready()
cmd('gamerule advance_time false'); cmd('time set noon'); cmd('difficulty easy')
for x in range(-64, 64, 32):
    for z in range(-64, 64, 32): cmd('fill %d %d %d %d %d %d minecraft:stone' % (x, Y, z, x + 31, Y, z + 31), 1)
clean(); cmd('tp @s 0.5 %d 0.5' % S); cmd('gamemode survival'); cmd('effect give @s minecraft:resistance infinite 4 true')

cmd('summon minecraft:giant 0.5 %d 12.5' % (S + 3)); G.wait(40); e = giant()
check('it falls to the ground', e and abs(e['pos'][1] - S) < .01, e)
check('with 100 health', e and e['health'] == 100, e)
G.look(0, -10); G.wait(2); G.shot('giant')
cmd('summon minecraft:villager 3.5 %d 12.5 {NoAI:1b}' % S); G.wait(200); f = giant()
check('it goes nowhere and is after nobody', e and f and f['pos'] == e['pos'] and f['rest'][:2] == ['target', '0'], (e, f))
G.send('sounds'); x0 = G.vit(); cmd('damage @e[type=minecraft:giant,limit=1] 10 minecraft:player_attack by @s', 15); f = giant()
check('a blow of 10 leaves 90, and it does not hit back', f and f['health'] == 90 and f['rest'][:2] == ['target', '0'], f)
cmd('experience set @s 0 levels', 1); cmd('experience set @s 0 points', 1)
cmd('damage @e[type=minecraft:giant,limit=1] 200 minecraft:player_attack by @s', 1)
check('it dies', giant() is None or giant()['health'] == 0, giant())
h = [k.split(':')[-1] for k in heard()]; check('the hostile pair is heard', 'entity.hostile.hurt' in h and 'entity.hostile.death' in h, h)
G.wait(25); check('and is gone', giant() is None, giant()); cmd('tp @s 0.5 %d 12.5' % S, 80); v = G.vit()
check('five experience', v['level'] == 0 and abs(v['xp'] - 5 / 7) < .01, (x0, v)); cmd('tp @s 0.5 %d 0.5' % S); clean()
cmd('summon minecraft:giant 0.5 %d 12.5 {PersistenceRequired:1b}' % S); check('one stands', giant()); cmd('difficulty peaceful', 5)
check('none in peaceful, not even a persistent one', giant() is None, giant()); cmd('difficulty easy')

# Within 128 blocks of the player: beyond that they go at once. Mob.checkDespawn: idle for 600 ticks (3 a tick in the light), beyond 32 blocks, one chance in 800 a tick, once
N = 100
cmd('tp @s -55.5 %d -55.5' % S)
for kind in ('giant', 'illusioner'):
    for i in range(N): G.send('chat /summon minecraft:%s %.1f %d %.1f {NoAI:1b}' % (kind, 1.5 + i % 10 * 3.5, S, 1.5 + i // 10 * 3.5)); (i % 10 == 9) and G.wait(1)
    G.wait(150); a = len(G.ents(kind)); check('%s: all there before 600' % kind, a == N, a)
    G.wait(850); n = len(G.ents(kind)); p = (1 - 1 / 800) ** 800      # 200 ticks until the first throw; two throws a tick would leave p * p
    print('       %d of %d left, %.0f expected' % (n, N, N * p)); check('%s: they vanish at vanilla\'s pace' % kind, N * (p - .13) < n < N * (p + .16), n); clean()
G.wait(5); check('it quits cleanly', G.quit() == 0)
print('%d checks failed: %s' % (len(bad), bad) if bad else 'all passed')
sys.exit(bool(bad))
