"""What villagers do when the bell rings and in a raid, in the real test build: they hide at a bed and come out again; before
a wave they go to the bell and ring it, while it is out they hide in the house, after the victory they celebrate outside.
usage: e2e_villagerraid.py OUTDIR [bell|raid]     exit 0 when every check passed.  E2E_BIN=... picks the test build."""
import os, shutil, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1])
PARTS = sys.argv[2:] or ['bell', 'raid']
bad, Y = [], 150
Y1 = Y + 1
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
KINDS = ('pillager', 'vindicator', 'evoker', 'witch', 'ravager')


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)


def cmd(line, n=2): G.send('chat /' + line); G.wait(n)
def folk(): return [e['pos'] for e in sorted(G.ents('villager'), key=lambda e: e['id'])]
def flat(a, x, z): return ((a[0] - x) ** 2 + (a[2] - z) ** 2) ** .5
def bed(x, z): cmd('setblock %d %d %d minecraft:red_bed[part=foot,facing=east]' % (x, Y1, z)); cmd('setblock %d %d %d minecraft:red_bed[part=head,facing=east]' % (x + 1, Y1, z))
def villager(x, z): cmd('summon minecraft:villager %s %d %s {Xp:1,VillagerData:{type:"minecraft:plains",profession:"minecraft:none",level:1}}' % (x, Y1, z))
def raiders(): return [e for e in G.ents() if e['type'] in KINDS and e['health'] > 0]


G = Game(OUT, os.path.join(OUT, 'world'), '--seed', '42', '--creative', '--radius', '12', name='game'); G.ready(); G.send('spawning 0')
G.send('tp 8.5 %d 8.5' % (Y + 12)); G.ready()
cmd('gamerule advance_time false'); cmd('gamerule mob_griefing false'); cmd('time set 3000'); cmd('difficulty easy')


def strike():
    """one raider falls to the player's sword: only who fought is a hero after the victory"""
    cmd('clear @s'); cmd('give @s minecraft:netherite_sword[enchantments={"minecraft:sharpness":255}]'); G.tap(DIGITS[0])
    for _ in range(40):
        G.wait(13); at = G.pos(); k = min(raiders(), key=lambda e: flat(e['pos'], at[0], at[2])); q = k['pos']
        cmd('tp @s %f %f %f' % (q[0], q[1], q[2] - 1.5), 1); now = {e['id']: e['pos'] for e in raiders()}
        if k['id'] in now: q = now[k['id']]; G.aim(q[0], q[1] + 1, q[2]); G.click(LEFT); G.wait(1)
        if k['id'] not in {e['id'] for e in raiders()}: return True
    return False


def gift():
    """a villager near the hero throws something within 6,600 ticks -> what, after how many"""
    cmd('clear @s')
    for i in range(1500):
        G.wait(5); f = [e for e in G.ents('item') if e['pos'][1] > Y and all(abs(e['pos'][k] - 16) < 60 for k in (0, 2))]
        if G.inv(): return [n for n, _, _ in G.inv().values()], 5 * i
        if f: G.send('tp %f %d %f' % (f[0]['pos'][0], Y1, f[0]['pos'][2]))       # it falls short of the player
        elif i % 4 == 0: e = folk()[0]; G.send('tp %f %d %f' % (e[0] + (2 if e[0] < 8 else -2), Y1, e[2]))
    return [], 7500


def bell():
    cmd('fill 0 %d 0 31 %d 31 minecraft:stone' % (Y - 8, Y + 4))   # deep: a stroll ends on the ground or is lifted out of it
    cmd('fill 1 %d 1 30 %d 30 minecraft:air' % (Y1, Y + 6))
    cmd('kill @e[type=!player]', 30); bed(3, 3); cmd('setblock 26 %d 26 minecraft:bell' % Y1)
    G.send('tp 26.5 %d 23.5' % Y1); villager(20.5, 20.5); villager(22.5, 16.5); G.wait(100)
    before = []
    for _ in range(40): G.wait(10); before.append(max(flat(p, 4.5, 3.5) for p in folk()))
    check('they do not sit at the bed by themselves', max(before) > 6, before)
    cmd('kill @e[type=minecraft:villager]', 30); villager(20.5, 20.5); villager(22.5, 16.5); G.wait(20)
    G.send('tp 26.5 %d 24.0' % Y1); G.aim(26.5, Y1 + .6, 26.4); G.wait(2); G.click(RIGHT); G.wait(4); G.shot('rung')
    way = []
    for _ in range(100): G.wait(10); way.append([round(flat(p, 4.5, 3.5), 1) for p in folk()])
    there = [i for i, w in enumerate(way) if max(w) < 4.2]
    print('      distance to the bed every 100 ticks:', way[::10])
    check('the bell sends them to the bed', there and there[0] < 30, way[::3]); G.shot('hidden')
    check('they stay while they hide', there and all(max(w) < 5 for w in way[there[0]:29]), way[::3])
    for i in range(400):                    # they may stand there and talk first
        if max(max(w) for w in way[32:]) > 6: break
        G.wait(10); way.append([round(flat(p, 4.5, 3.5), 1) for p in folk()])
    check('and come out again', max(max(w) for w in way[32:]) > 6, way[::3]); print('      out after %d ticks' % (10 * len(way)))


def raid():
    for x in range(-128, 160, 32):          # a wave comes as far as 101 blocks from the village's middle, about 19 8
        for z in range(-128, 160, 32):
            cmd('fill %d %d %d %d %d %d minecraft:stone' % (x, Y - 8 if -32 <= x <= 32 and -32 <= z <= 32 else Y, z, x + 31, Y, z + 31), 1); cmd('fill %d %d %d %d %d %d minecraft:air' % (x, Y1, z, x + 31, Y1 + 6, z + 31), 1)
    G.wait(20); cmd('kill @e[type=!player]', 30)
    ends = [G.state(x, Y, z) for x in (-128, 159) for z in (-128, 159)]; check('the floor is there to its corners', len(set(ends)) == 1 and ends[0] == G.state(9, Y, 9), ends)
    # a house with a door in its western wall, eleven blocks from the bell
    cmd('fill 20 %d 4 27 %d 11 minecraft:oak_planks' % (Y1, Y1 + 3)); cmd('fill 21 %d 5 26 %d 10 minecraft:air' % (Y1, Y1 + 2))
    cmd('setblock 20 %d 8 minecraft:oak_door[half=lower,facing=east]' % Y1); cmd('setblock 20 %d 8 minecraft:oak_door[half=upper,facing=east]' % (Y1 + 1))
    bed(24, 6); bed(24, 9); cmd('setblock 9 %d 8 minecraft:bell' % Y1)
    G.send('tp 9.5 %d 2.5' % Y1); villager(16.5, 7.5); villager(16.5, 9.5); G.wait(300)
    inside = lambda p: 20.5 < p[0] < 27 and 4.5 < p[2] < 11
    cmd('effect give @e[type=minecraft:villager] minecraft:resistance infinite 255 true')
    cmd('gamemode survival'); cmd('effect give @s minecraft:resistance infinite 255 true'); cmd('effect give @s minecraft:saturation infinite 0 true')
    cmd('effect give @s minecraft:bad_omen 1000 0'); G.wait(560)
    # Raid Omen lasts 600 ticks, then 300 before the first wave
    near, shots = [], 0
    for i in range(80):
        G.wait(5); f = folk(); near.append([round(flat(p, 9.5, 8.5), 1) for p in f])
        if min(near[-1]) < 3 and shots < 12 and i % 2 == 0:
            G.send('tp 9.5 %d 4.5' % Y1); G.aim(9.5, Y1 + .6, 8.5); G.wait(1); G.shot('ring%02d' % shots); shots += 1
        if raiders(): break
    print('      distance to the bell every 25 ticks:', near[::5])
    check('before the wave they go to the bell', min(min(n) for n in near) < 3, near)
    check('a wave comes', bool(raiders()), G.ents())
    won, wave = False, 0
    while wave < 6:
        wave += 1; hid = -1
        for i in range(60):
            G.wait(10)
            if all(inside(p) for p in folk()): hid = i; break
        print('      wave %d: %s, in the house after %d ticks' % (wave, ' '.join(sorted(e['type'] for e in raiders())), 10 * hid + 10))
        check('they hide in the house from wave %d' % wave, hid >= 0, (folk(), [(e['type'], e['pos']) for e in raiders()]))
        if wave == 1: G.send('tp 22.5 %d 7.5' % Y1); p = folk()[0]; G.aim(p[0], p[1] + 1, p[2]); G.wait(2); G.shot('house'); G.send('tp 9.5 %d 2.5' % Y1)
        if wave == 1: check('a raider falls to the sword', strike(), raiders()); G.send('tp 9.5 %d 2.5' % Y1)
        for k in KINDS: cmd('kill @e[type=minecraft:%s]' % k, 1)
        more = False; out, rockets, high = 0, set(), 0
        for i in range(140):
            G.wait(5)
            if raiders(): more = True; break
            r = G.ents('firework_rocket')
            if r and not rockets: G.aim(*r[0]['pos']); G.wait(1); G.shot('rocket')
            rockets |= {e['id'] for e in r}; high = max([high] + [e['pos'][1] - Y1 for e in r]); out = max(out, sum(not inside(p) for p in folk()))
        if not more: won = True; break
    check('the raid is won after three waves', won and wave == 3, wave)
    check('they come out to celebrate', out == 2, folk())
    check('with rockets', rockets and high > 3, (rockets, high)); print('      %d rockets, up to %.1f blocks' % (len(rockets), high))
    G.wait(400); way = []
    # two villagers without work stand and talk for up to 2,000 ticks at a time
    for _ in range(250):
        G.wait(20); way.append(folk())
        if len({tuple(round(v) for v in w[0]) for w in way}) > 3: break
    check('and go on living', len(way[-1]) == 2 and len({tuple(round(v) for v in w[0]) for w in way}) > 3, way)
    cmd('kill @e[type=minecraft:item]', 5); what, when = gift(); print('      thrown after %d ticks: %s' % (when, what)); G.shot('gift')
    check('a gift for the hero', len(what) == 1, what)


for part in PARTS: globals()[part]()
check('it quits cleanly', G.quit() == 0)
if not bad and not os.environ.get('KEEP_WORLD'): shutil.rmtree(os.path.join(OUT, 'world'))      # it is of use only after a failure
print('villager raid:', 'all passed' if not bad else '%d failed' % len(bad)); sys.exit(bool(bad))
