"""What makes a village, in the real test build: golems that defend it and come back to it, children who play tag and jump
on beds, a stray villager who walks to it, gifts for its hero.
usage: e2e_villagervillage.py OUTDIR [PACK] [defend|back|stray|tag|bed|gift]     exit 0 when every check passed.  E2E_BIN=... picks the test build."""
import glob, os, shutil, struct, sys, zlib
from e2e_play import *
import nbtfile

NAMES = ['defend', 'back', 'stray', 'tag', 'bed', 'gift']
OUT = os.path.abspath(sys.argv[1])
PARTS = [a for a in sys.argv[2:] if a in NAMES]
PACK = [x for a in sys.argv[2:] if a.endswith('.pack') for x in ('--pack', os.path.abspath(a))]
if not PARTS: PARTS = NAMES
bad, Y = [], 150
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
WORLD = os.path.join(OUT, 'world')
Y1 = Y + 1


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok:
        bad.append(name)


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
                n, = struct.unpack_from('>I', d, at * 4096)
                b = d[at * 4096 + 5:at * 4096 + 4 + n]
                b = zlib.decompress(b, 47) if d[at * 4096 + 4] != 3 else b
                r += [e for e in plain(nbtfile.read(b))['Entities'] if e['id'] == 'minecraft:villager']
    return r


def start(name, *args):
    g = Game(OUT, WORLD, *PACK, *args, name=name); g.ready(); g.send('spawning 0'); return g


def reopen(name):
    global G
    check('saved and closed (%s)' % name, G.quit() == 0)
    v = saved()
    G = start(name)
    for _ in range(40):
        if len(G.ents('villager')) == len(v): break
        G.wait(5)
    return v


def cmd(line): G.send('chat /' + line); G.wait(2)
def floor(): return [e for e in G.ents('item') if e['pos'][1] > Y]
def bed(x, z): cmd('setblock %d %d %d minecraft:red_bed[part=foot,facing=east]' % (x, Y1, z)); cmd('setblock %d %d %d minecraft:red_bed[part=head,facing=east]' % (x + 1, Y1, z))
def clear():
    for z in (0, 32): cmd('fill 1 %d %d 15 %d %d minecraft:air' % (Y1, max(z, 1), Y + 3, min(z + 31, 62)))
    cmd('kill @e[type=!player]'); G.wait(30); cmd('kill @e[type=!player]'); G.wait(5)
    cmd('gamemode creative')
def villager(x, z, job='none', more=''):
    cmd('summon minecraft:villager %s %d %s {Xp:1,VillagerData:{type:"minecraft:plains",profession:"minecraft:%s",level:1}%s}' % (x, Y1, z, job, more))
def wall(): cmd('fill 1 %d 15 15 %d 15 minecraft:stone' % (Y1, Y + 3))        # keeps them near
def dist(a, b): return sum((p - q) ** 2 for p, q in zip(a, b)) ** .5
def village():
    """a villager with a bed in the first 16 blocks of the hall"""
    bed(3, 4); villager(6.5, 5.5)
    for _ in range(60):
        G.wait(10)
        if G.ents('villager') and dist(G.ents('villager')[0]['pos'], (3.5, Y1, 4.5)) < 2: break
    G.wait(100)


# a hall of 15 by 62 blocks
G = start('first', '--seed', '42', '--creative')
G.send('tp 8.5 %d 8.5' % (Y + 12)); G.ready()
cmd('gamerule advance_time false'); cmd('gamerule mob_griefing false'); cmd('time set 3000')
for z in (0, 32):
    cmd('fill 0 %d %d 16 %d %d minecraft:stone' % (Y - 1, z, Y + 4, z + 31))
    cmd('fill 1 %d %d 15 %d %d minecraft:air' % (Y1, max(z, 1), Y + 6, min(z + 31, 62)))


def defend():
    clear(); G.send('tp 8.5 %d 8.5' % Y1); cmd('difficulty normal')
    cmd('clear @s'); G.send('give minecraft:netherite_sword 1'); cmd('effect give @s minecraft:strength 600 4')
    # a pen of 8 by 8 blocks: a golem looks for villagers and for whom they hate within 10
    for a in ('4 %d 4 13 %d 4', '4 %d 13 13 %d 13', '4 %d 4 4 %d 13', '13 %d 4 13 %d 13'): cmd('fill %s minecraft:stone' % (a % (Y1, Y + 3)))
    cmd('summon minecraft:iron_golem 11.5 %d 6.5' % Y1)
    for x in (6.5, 10.5): villager(x, 11.5)
    G.wait(20); cmd('gamemode survival'); G.wait(400); print('      in hand:', G.inv())
    check('a golem leaves a stranger alone', G.vit()['health'] == 20, G.vit())
    for _ in range(60):
        v = [e for e in G.ents('villager') if e['health'] > 0]        # one that falls over is still there
        if len(v) < 2: break
        p = min(v, key=lambda e: dist(e['pos'], G.pos()))['pos']
        at = (p[0], Y1, p[2] - 1.8 if p[2] > 8.5 else p[2] + 1.8)
        # the sword and its sweep must not meet the golem: it would strike for its own sake
        if min(dist(e['pos'], q) for e in G.ents('iron_golem') for q in (at, p)) < 3.5: G.wait(10); continue
        G.send('tp %f %d %f' % at); G.wait(2)
        p = min(G.ents('villager'), key=lambda e: dist(e['pos'], G.pos()))['pos']; G.aim(p[0], p[1] + 1.2, p[2]); G.wait(1); G.click(LEFT); G.wait(14)
    check('one villager is killed', len([e for e in G.ents('villager') if e['health'] > 0]) == 1, G.ents('villager'))
    check('nobody touched the golem', [e['health'] for e in G.ents('iron_golem')] == [100], G.ents('iron_golem'))
    hurt = -1
    for i in range(100):
        G.wait(5)
        if G.vit()['health'] < 20: hurt = i; break
    check('the golem strikes the murderer', hurt >= 0, (G.vit(), G.pos(), G.ents('iron_golem'), G.ents('villager'))); print('      after %d ticks, health %s' % (5 * hurt + 5, G.vit()['health'])); G.shot('defend')
    cmd('kill @e[type=minecraft:iron_golem]'); cmd('gamemode creative')
    v = reopen('defend')
    print('      Gossips:', [x.get('Gossips') for x in v])
    check('the other one saw the murder', any(g['Type'] == 'major_negative' for x in v for g in x.get('Gossips', [])), v and v[0].get('Gossips'))


def walks_back(kind):
    seen = []
    for i in range(400):
        G.wait(20)
        far = [e['pos'][2] for e in G.ents(kind)]
        seen.append(round(max(far)) if far else None)
        if far and max(far) < 32: return i, seen[::10]
    return -1, seen[::10]


def back():
    clear(); G.send('tp 8.5 %d 30.5' % Y1); village()
    cmd('summon minecraft:iron_golem 8.5 %d 58.5' % Y1); i, seen = walks_back('iron_golem')
    check('a golem goes back to the village', i >= 0, seen); print('      after %d ticks: z' % (20 * i), *seen)
    far = []
    for _ in range(100): G.wait(20); far.append(max(e['pos'][2] for e in G.ents('iron_golem')))
    check('and stays about it', max(far) < 40, max(far))


def stray():
    clear(); G.send('tp 8.5 %d 30.5' % Y1); village(); cmd('time set 1000')
    villager(8.5, 58.5); i, seen = walks_back('villager')
    check('a stray villager goes to the village', i >= 0, seen); print('      after %d ticks: z' % (20 * i), *seen); cmd('time set 3000')


def tag():
    clear(); G.send('tp 2.5 %d 2.5' % Y1); cmd('time set 3500')
    wall(); village(); grown = {e['id'] for e in G.ents('villager')}   # they run away only within a village
    for x, z in ((6.5, 9.5), (10.5, 6.5), (8.5, 11.5)): villager(x, z, more=',Age:-20000')
    near, way, old = 0, 0, None
    for i in range(400):
        G.wait(5); p = [e['pos'] for e in sorted(G.ents('villager'), key=lambda e: e['id']) if e['id'] not in grown]
        if old: way += sum(dist(a, b) for a, b in zip(p, old))
        near += min(dist(p[a], p[b]) for a, b in ((0, 1), (0, 2), (1, 2))) < 1.6; old = p
    print('      each ran %.0f blocks in 2000 ticks, a pair was within reach in %d of 400 looks' % (way / 3, near))
    check('children run after one another', way / 3 > 40 and near > 20, (way / 3, near)); G.shot('tag'); cmd('time set 3000')


def bed_():
    clear(); G.send('tp 2.5 %d 9.5' % Y1); cmd('time set 3500'); bed(7, 7); villager(10.5, 9.5, more=',Age:-20000')
    top, jumps, up = 0, 0, False
    for i in range(1500):
        G.wait(2); e = G.ents('villager')[0]['pos']
        over = 6.8 < e[0] < 9.2 and 6.8 < e[2] < 8.2 and e[1] > Y1 + .8
        if over and not up: jumps += 1; G.shot('bed') if jumps == 2 else None
        up = over; top = max(top, e[1] - Y1 if over else 0)
    check('a child jumps on the bed', jumps >= 3, (jumps, top)); print('      %d jumps in 3000 ticks, up to %.2f' % (jumps, top)); cmd('time set 3000')


def gift():
    for job, more, things in (('farmer', '', ('bread', 'pumpkin_pie', 'cookie')), ('none', ',Age:-20000', ('poppy',))):
        clear(); wall(); cmd('clear @s'); cmd('time set %d' % (1000 if more else 3000)); G.send('tp 8.5 %d 8.5' % Y1); villager(10.5, 8.5, job, more); G.wait(900)
        check('no gift for a stranger (%s)' % (more or job), not G.inv() and not floor(), (G.inv(), floor()))
        cmd('effect give @s minecraft:hero_of_the_village 600 0'); got = -1
        for i in range(400):
            G.wait(5)
            f = floor()
            if not f and i % 4 == 0:                # near it: at exactly five blocks it stops, but throws only from less than five
                e = G.ents('villager')[0]['pos']; G.send('tp %f %d %f' % (e[0] + (2 if e[0] < 8 else -2), Y1, e[2]))
            if f and got < 0: got = i; G.shot('gift')
            if f and i > got + 8: G.send('tp %f %d %f' % (f[0]['pos'][0], Y1, f[0]['pos'][2]))      # it falls short of the player
            if G.inv(): got = max(got, 0); break
        check('a gift for the hero (%s)' % (more or job), got >= 0 and all(i.split(':')[-1] in things for i, _, _ in G.inv().values()), (G.inv(), floor()))
        print('      thrown after %d ticks: %s' % (5 * got, G.inv()))
        cmd('effect clear @s')


for part in PARTS: (bed_ if part == 'bed' else globals()[part])()
check('it quits cleanly', G.quit() == 0)
if not bad and not os.environ.get('KEEP_WORLD'): shutil.rmtree(os.path.join(OUT, 'world'))      # it is of use only after a failure
print('village:', 'all passed' if not bad else '%d failed' % len(bad)); sys.exit(bool(bad))
