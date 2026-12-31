"""The creaking and its heart in the real test build: a heart by day and by night, its comparator, the gaze, its blow, resin, saved and opened
again, morning, the heart taken away; then the hearts of a generated pale garden.
usage: E2E_BIN=<copy of the test build> e2e_creaking.py OUTDIR     exit 0 when every check passed; the world is deleted then"""
import math, os, shutil, sys
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1]); W = os.path.join(OUT, 'world'); bad = []; Y = 150; names = Blocks()
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
ONE = '@e[type=minecraft:creaking,limit=1]'


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)


def play(name, *args):
    g = Game(OUT, W, '--radius', '4', *args, size=(480, 270), name=name); g.ready(); g.send('spawning 0'); return g


def cmd(*lines):
    for l in lines: G.send('chat /' + l)
def creakings(): return G.ents('creaking')
def health(): return G.vit()['health']
def until(what, n, t=1):
    for i in range(n):
        if what(): return True
        G.wait(t)
    return False
def heart(): return names.props(G.state(0, Y + 1, 0)).get('creaking_heart_state')
def powered(): return names.props(G.state(1, Y + 1, 0)).get('powered')
def clumps(): return sum(names.name(s) == 'resin_clump' for s in G.states((x, y, z) for y in range(Y, Y + 4) for x, z in ((1, 0), (-1, 0), (0, 1), (0, -1), (0, 0))))
def face():
    p = creakings()
    if p: G.aim(p[0]['pos'][0], p[0]['pos'][1] + 2, p[0]['pos'][2])
def away():
    x, _, z = creakings()[0]['pos']; a, b, c = G.pos(); G.aim(2 * a - x, b + 1.6, 2 * c - z)


G = play('one', '--seed', '42', '--creative')
cmd('gamerule natural_health_regeneration false', 'gamerule advance_time false', 'difficulty normal', 'time set 6000', 'tp @s 0.5 %d 8.5' % (Y + 5)); G.send('fly 1'); G.wait(20); G.ready()
cmd('fill -20 %d -20 20 %d 20 minecraft:air' % (Y, Y + 8), 'fill -20 %d -20 20 %d 20 minecraft:stone' % (Y - 1, Y - 1)); G.wait(3)
cmd('fill 0 %d 0 0 %d 0 minecraft:pale_oak_log[axis=y]' % (Y, Y + 2), 'setblock 1 %d 0 minecraft:stone' % Y,
    'setblock 0 %d 0 minecraft:creaking_heart[axis=y]' % (Y + 1), 'setblock 1 %d 0 minecraft:comparator[facing=west]' % (Y + 1)); G.wait(60)
check('by day the heart sleeps', heart() == 'dormant' and not creakings(), (heart(), creakings())); check('and its comparator is off', powered() == 'false', powered())
cmd('time set 18000'); check('at night it calls a creaking', until(creakings, 300), heart()); G.wait(100)
check('one, and it is awake', len(creakings()) == 1 and heart() == 'awake', (heart(), creakings())); check('the comparator is on', powered() == 'true', powered())

G.send('fly 0'); cmd('tp @s 0.5 %d 8.5' % Y, 'gamemode survival', 'tp %s 0.5 %d 14.5' % (ONE, Y)); G.wait(2); h = health()
for _ in range(40): face(); G.wait(1)                       # the gaze wakes and then holds it
at = creakings()[0]['pos']
for _ in range(40): face(); G.wait(1)
check('looked at it stands still', creakings()[0]['pos'] == at and health() == h, (at, creakings(), h, health())); G.shot('gaze')
t = G.ticks
for _ in range(200):
    away(); G.wait(1)
    if health() < h: break
check('not looked at it comes and hits for 3', round(h - health(), 2) == 3, (h, health(), creakings())); print('      after %d ticks' % (G.ticks - t))
cmd('gamemode creative', 'damage %s 5 minecraft:player_attack by @s' % ONE); G.wait(5)
check('a hit does nothing to it', len(creakings()) == 1 and creakings()[0]['health'] == 1, creakings())
check('but its heart bleeds resin', until(clumps, 120), clumps()); print('      %d clumps' % clumps()); G.wait(100)

i = creakings()[0]['pos']; check('closed', G.quit() == 0)
G = play('two'); check('opened: it is there', until(creakings, 40), creakings()); G.wait(120)
check('and still the only one', len(creakings()) == 1 and heart() == 'awake', (heart(), creakings()))
cmd('time set 6000'); check('in the morning it goes', until(lambda: not creakings(), 200) and until(lambda: heart() == 'dormant', 60), (heart(), creakings()))
cmd('time set 18000'); check('the next night brings another', until(creakings, 300), heart())
cmd('setblock 0 %d 0 minecraft:air' % (Y + 1)); check('without its heart it falls apart', until(lambda: not creakings(), 100), creakings())

# a pale garden: /locate only tells the distance here, so three places give the way, and again from there until it is near
cmd('scoreboard objectives add v dummy')


def distance(x, z):
    cmd('scoreboard players set d v -1', 'execute positioned %d 100 %d store result score d v run locate biome minecraft:pale_garden' % (x, z)); lo, hi = -1, 8191
    def least(n):
        cmd('setblock 5 %d 5 minecraft:air' % Y, 'execute if score d v matches %d.. run setblock 5 %d 5 minecraft:stone' % (n, Y)); G.wait(1); return names.name(G.state(5, Y, 5)) == 'stone'
    while lo < hi:
        m = (lo + hi + 1) // 2
        lo, hi = (m, hi) if least(m) else (lo, m - 1)
    return lo


x = z = 0; d = distance(0, 0)
for _ in range(8):
    if d < 24: break
    s = max(32, d // 4); a, b = distance(x + s, z), distance(x, z + s)
    dx, dz = (d * d - a * a + s * s) / (2 * s), (d * d - b * b + s * s) / (2 * s)
    x, z = round(x + dx), round(z + dz); d = distance(x, z)
check('a pale garden', 0 <= d < 24, (x, z, d)); print('      at %d %d' % (x, z))
if 0 <= d < 24:
    cmd('time set 18000'); seen = 0
    for n, (i, j) in enumerate(sorted(((i, j) for i in range(-4, 5) for j in range(-4, 5)), key=lambda p: p[0] ** 2 + p[1] ** 2)):
        G.send('fly 1'); at = x + 40 * i, z + 40 * j
        cmd('tp @s %d 120 %d' % at); G.wait(2); G.ready(); cmd('execute positioned %d 0 %d positioned over motion_blocking run tp @s ~ ~ ~' % at)      # a heart calls for a player within 32 blocks
        if until(creakings, 16, 5): seen = n + 1; break
    check('its generated hearts call theirs', seen, 'none in 81 places'); print('      at place %d' % seen)
    if seen: face(); G.wait(3); G.shot('garden')
check('ends well', G.quit() == 0)
if not bad: shutil.rmtree(W, ignore_errors=True)
print('%d failed' % len(bad) if bad else 'all ok'); sys.exit(bool(bad))
