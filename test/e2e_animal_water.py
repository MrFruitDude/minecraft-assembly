"""Water animals in the real test build: a glass tank in the air, 16 wide and 4 deep.
usage: E2E_BIN=<copy of the test build> e2e_animal_water.py OUTDIR [PART.. | all]     exit 0 when every check passed
Without parts: the ones in ROUND, about a minute, with two of the six kinds of bucket. all: every part, about three minutes.
Parts: axolook hunt thanks love dead tadpole looks school land puffer squid buckets dispenser egg natural lush dolphin toy treasure frog tongue frogspawn allay fetch music nautilus charge"""
import glob, gzip, os, shutil, struct, sys, time, zlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1])
PARTS = sys.argv[2:]
bad = []
Y = 150                                 # the floor of the tank; water from Y + 1 to Y + 4
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
G = Game(OUT, os.path.join(OUT, 'world'), '--seed', '42', '--creative', name='game')
KINDS = 'tropical_fish pufferfish glow_squid cod salmon axolotl dolphin frog tadpole allay nautilus zombie_nautilus'.split()


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)
def cmd(line): G.send('chat /' + line)
def ents(kind): return [e for e in G.ents(kind) if e['pos'][1] > Y - 8]
def hold(item, n=1): cmd('clear'); cmd('give @s minecraft:%s %d' % (item, n)); G.tap(DIGITS[0]); G.wait(2)
def left(): return sorted((i.replace('minecraft:', ''), n) for i, n, _ in G.inv().values())
def summon(kind, x, y, z, nbt=''): cmd(('summon minecraft:%s %s %s %s %s' % (kind, x, y, z, nbt)).rstrip())


def tank(mode='creative'):
    """A fresh tank, x 0 to 16, z 4 to 12; the player stands on a ledge south of it and looks through the glass"""
    G.ready(); G.send('spawning 0'); G.input(0); cmd('gamerule send_command_feedback false'); cmd('effect give @s minecraft:night_vision infinite 0 true')
    cmd('gamemode creative'); cmd('time set noon'); cmd('weather clear'); G.send('fly 1'); G.send('tp 8.5 %d 1.5' % (Y + 8)); G.ready()
    cmd('kill @e[type=!player]'); G.wait(25)
    cmd('fill 0 %d 0 16 %d 12 minecraft:smooth_quartz' % (Y, Y)); cmd('fill 0 %d 4 16 %d 12 minecraft:glass' % (Y + 1, Y + 4))
    cmd('fill 1 %d 5 15 %d 11 minecraft:water' % (Y + 1, Y + 4)); cmd('fill 0 %d 0 16 %d 3 minecraft:air' % (Y + 1, Y + 6))
    G.send('fly 0'); G.send('tp 8.5 %d 1.5' % (Y + 1)); G.wait(5); G.look(0, 0); cmd('gamemode ' + mode); G.wait(5)


def plain(v):
    if isinstance(v, tuple): v = v[1]
    if isinstance(v, dict): return {n: plain(x) for n, x in v.items()}
    return [plain(x) if isinstance(x, tuple) else x for x in v] if isinstance(v, list) else v
def saved():
    r = []
    for f in sorted(glob.glob(os.path.join(OUT, 'world/**/entities/*.mca'), recursive=True)):
        d = open(f, 'rb').read()
        for i in range(1024 if len(d) >= 8192 else 0):
            at = struct.unpack_from('>I', d, i * 4)[0] >> 8
            if at:
                n, kind = struct.unpack_from('>IB', d, at * 4096); b = d[at * 4096 + 5:at * 4096 + 4 + n]
                r += plain(nbtfile.read(zlib.decompress(b) if kind == 2 else gzip.decompress(b) if kind == 1 else b))['Entities']
    return r
def reopen():
    """Saves, reads the files, opens the world again"""
    global G
    G.input(0)
    if G.screen(): G.tap(ESC); G.wait(1)
    check('saved and closed', G.quit() == 0)
    r = saved()
    G = Game(OUT, os.path.join(OUT, 'world'), name='again'); G.ready(); G.send('spawning 0'); G.wait(5)
    return r


def var(shape, pattern, base, dye): return shape | pattern << 8 | base << 16 | dye << 24


LOOKS = [var(0, 0, 1, 0), var(0, 1, 0, 7), var(0, 5, 4, 11), var(1, 0, 14, 0), var(1, 3, 3, 9), var(1, 5, 10, 4)]


def dive(z=5.4): G.send('fly 1'); G.send('tp 8.5 %.2f %.2f' % (Y + 1.2, z)); G.wait(4); G.look(0, 0); G.wait(2)


def looks():
    print('-- looks'); tank()
    for i, v in enumerate(LOOKS):
        summon('tropical_fish', 6 + i, Y + 2.2, 8, '{Variant:%d,NoAI:1b,Rotation:[90f,0f]}' % v)
    for i in range(3): summon('pufferfish', 6.5 + 2 * i, Y + 3.2, 8.3, '{PuffState:%d,NoAI:1b,Rotation:[90f,0f]}' % i)
    G.wait(10); dive(); G.shot('looks')
    check('all there', len(ents('tropical_fish')) == 6 and len(ents('pufferfish')) == 3, G.ents())
    r = reopen()
    check('kinds saved', sorted(e['Variant'] for e in r if e['id'] == 'minecraft:tropical_fish') == sorted(LOOKS), [e.get('Variant') for e in r])
    check('puffing saved', sorted(e['PuffState'] for e in r if e['id'] == 'minecraft:pufferfish') == [0, 1, 2], [e.get('PuffState') for e in r])
    check('and back', len(ents('tropical_fish')) == 6 and len(ents('pufferfish')) == 3, G.ents())
    G.shot('looks_again')


def school():
    print('-- a school'); tank()
    for i in range(6): summon('tropical_fish', 3 + 2 * i, Y + 2.5, 8.5)
    G.wait(2); a = {e['id']: e['pos'] for e in ents('tropical_fish')}; far = []
    for i in range(8):
        G.wait(40); e = ents('tropical_fish'); far.append(max(math.dist(p['pos'], q['pos']) for p in e for q in e))
        if i == 5: dive(); m = [sum(p['pos'][k] for p in e) / len(e) for k in range(3)]; G.aim(*m); G.wait(2); G.shot('school')
    b = {e['id']: e['pos'] for e in ents('tropical_fish')}
    check('all alive in the water', len(b) == 6 and all(Y + 1 <= p[1] <= Y + 5 and 1 <= p[0] <= 16 and 5 <= p[2] <= 12 for p in b.values()), b)
    check('they swim', sum(math.dist(a[i], b[i]) > 1 for i in b) >= 4, (a, b))
    print('      widest distance in the school every 2 s:', ' '.join('%.1f' % f for f in far))


def land():
    print('-- out of the water'); tank()
    for i, k in enumerate(('tropical_fish', 'pufferfish', 'glow_squid')): summon(k, 5 + 3 * i, Y + 1, 2.5)
    top = {}
    for i in range(60):
        G.wait(1)
        for e in ents(None): top[e['type']] = max(top.get(e['type'], 0), e['pos'][1])
    G.look(0, 30); G.shot('land')
    check('fish hop', top.get('tropical_fish', 0) > Y + 1.3 and top.get('pufferfish', 0) > Y + 1.3, top)
    check('a squid does not', top.get('glow_squid', 0) < Y + 1.2, top)
    G.wait(300); h = {e['type']: e['health'] for e in ents(None)}
    check('no air: they lose health', h.get('tropical_fish', 0) < 3 and h.get('glow_squid', 0) < 10, h)
    G.wait(200)
    check('and die', not ents('tropical_fish') and not ents('pufferfish') and not ents('glow_squid'), ents(None))


def puffer():
    print('-- a pufferfish and a player'); tank('survival')
    cmd('gamerule natural_health_regeneration false'); G.send('tp 8.5 %d 8.5' % (Y + 1)); G.wait(5)
    cmd('fill 7 %d 7 9 %d 11 minecraft:glass hollow' % (Y + 1, Y + 4)); cmd('fill 8 %d 8 8 %d 10 minecraft:water' % (Y + 1, Y + 3)); G.wait(5)
    cmd('give @s minecraft:turtle_helmet'); h0 = G.vit()
    summon('pufferfish', 8.5, Y + 1.5, 9.6); G.wait(3)
    h = [G.vit()]
    for i in range(12): G.wait(10); h.append(G.vit())
    print('      before', h0); print('      then', h)
    G.look(0, 20); G.wait(2); G.shot('puffer')
    check('it stings', h[-1] != h0, h[-1])
    r = reopen()
    check('it is blown up', [e['PuffState'] for e in r if e['id'] == 'minecraft:pufferfish'] == [2], [e for e in r if e['id'] == 'minecraft:pufferfish'])


def squid():
    print('-- glow squid'); tank(); summon('glow_squid', 8.5, Y + 2, 8.5, '{NoGravity:1b}'); cmd('effect clear @s'); cmd('time set midnight'); G.wait(30); dive(5.2)
    e = ents('glow_squid')[0]['pos']; G.aim(e[0], e[1] + .4, e[2]); G.wait(1); G.shot('squid_sparks')
    cmd('damage @e[type=glow_squid,limit=1,sort=nearest] 1 minecraft:player_attack by @s'); G.wait(2); G.shot('squid_ink'); tank(); cmd('effect clear @s'); cmd('time set midnight')
    for i in range(3): summon('glow_squid', 4 + 4 * i, Y + 2.5, 7.5)
    G.wait(20); dive(); a = {e['id']: e['pos'] for e in ents('glow_squid')}; G.shot('squid')
    G.wait(60); G.shot('squid_later'); b = {e['id']: e['pos'] for e in ents('glow_squid')}
    check('they swim', len(b) == 3 and all(math.dist(a[i], b[i]) > .2 for i in b), (a, b))
    p = list(b)[0]; cmd('damage @e[type=glow_squid,limit=1,sort=nearest] 1 minecraft:player_attack by @s'); G.wait(3); G.shot('squid_hurt')
    check('one is hurt', min(e['health'] for e in ents('glow_squid')) == 9, ents('glow_squid'))
    r = reopen()
    d = sorted(e['DarkTicksRemaining'] for e in r if e['id'] == 'minecraft:glow_squid')
    check('its light is out', len(d) == 3 and d[0] == 0 and 80 < d[2] <= 100, d)


NBT = {'tropical_fish': '{Variant:%d,Health:2f}' % LOOKS[4], 'pufferfish': '{Health:2f}', 'cod': '{Health:2f}', 'salmon': '{Health:2f,type:"large"}',
       'axolotl': '{Health:2f,Variant:4,Age:-5000}', 'tadpole': '{Health:2f,Age:5000}'}


def buckets():
    print('-- buckets')
    for kind, nbt in NBT.items():
        if not PARTS and kind not in ('salmon', 'axolotl'): continue
        tank('survival'); G.send('tp 8.5 %d 4.5' % (Y + 5)); G.wait(8)
        hold('water_bucket'); summon(kind, 8.5, Y + 4.1, 5.9, nbt[:-1] + ',NoAI:1b}'); G.wait(5)
        e = ents(kind)
        if len(e) != 1: check(kind + ' is there', False, e); continue
        p = e[0]['pos']; G.aim(p[0], p[1] + .15, p[2]); G.wait(1); G.shot('bucket_' + kind); G.click(RIGHT); G.wait(3)
        check(kind + ' goes into the bucket', not ents(kind) and left() == [(kind + '_bucket', 1)], (left(), ents(kind)))
        cmd('fill 7 %d 0 9 %d 2 minecraft:smooth_quartz' % (Y + 1, Y + 4)); G.wait(2); G.aim(8.5, Y + 5, 1.5); G.wait(1); G.click(RIGHT); G.wait(3)
        e = ents(kind)
        check(kind + ' comes out again', len(e) == 1 and e[0]['health'] == 2 and left() == [('bucket', 1)], (e, left()))
        r = [e for e in reopen() if e['id'] == 'minecraft:' + kind]
        check(kind + ' is saved as one from a bucket', len(r) == 1 and r[0].get('FromBucket') == 1 and r[0].get('NoAI') == 1, r)
        if kind == 'tropical_fish': check('with its looks', r and r[0]['Variant'] == LOOKS[4], r)
        if kind == 'salmon': check('with its size', r and r[0]['type'] == 'large', r)
        if kind == 'axolotl': check('blue and young', r and r[0]['Variant'] == 4 and -5000 <= r[0]['Age'] < -4000, r)
        if kind == 'tadpole': check('as old as it was', r and 5000 <= r[0]['Age'] < 6000, r)


def dispenser():
    print('-- a dispenser'); tank()
    cmd('setblock 8 %d 2 minecraft:dispenser[facing=up]{Items:[{Slot:0b,id:"minecraft:tropical_fish_bucket",count:1,components:{"minecraft:tropical_fish/pattern":"betty","minecraft:tropical_fish/base_color":"red","minecraft:tropical_fish/pattern_color":"white","minecraft:bucket_entity_data":{Health:1.5f}}}]}' % (Y + 1))
    G.wait(2); cmd('setblock 9 %d 2 minecraft:redstone_block' % (Y + 1)); G.wait(10)
    e = ents('tropical_fish'); check('out comes a fish', len(e) == 1 and e[0]['health'] == 1.5, G.ents())
    G.send('tp 5.5 %d 1.5' % (Y + 1)); G.aim(8.5, Y + 2, 2.5); G.wait(2); G.shot('dispenser')
    r = [e for e in reopen() if e['id'] == 'minecraft:tropical_fish']
    check('a red and white betty', len(r) == 1 and r[0]['Variant'] == var(1, 4, 14, 0) and r[0]['FromBucket'] == 1, r)


def egg():
    print('-- spawn eggs')
    for kind in ('tropical_fish', 'pufferfish', 'glow_squid'):
        tank(); hold(kind + '_spawn_egg'); G.aim(8.5, Y + 1, 3.5); G.wait(1); G.click(RIGHT); G.wait(2)
        check(kind + ' from an egg', len(ents(kind)) == 1, G.ents())


def natural():
    print('-- warm ocean')
    # an ocean of our own: 64 x 64 of water from y 40 to 62 in the warm ocean's biome, 40 blocks from the player
    G.ready(); cmd('gamemode creative'); G.send('spawning 0'); G.send('fly 1'); G.send('tp 0.5 80 0.5'); G.ready()
    for x in range(-48, 48, 16):
        for z in range(-48, 48, 16):
            cmd('fill %d 40 %d %d 62 %d minecraft:water' % (x, z, x + 15, z + 15)); cmd('fill %d 63 %d %d 70 %d minecraft:air' % (x, z, x + 15, z + 15))
            cmd('fillbiome %d 40 %d %d 63 %d minecraft:warm_ocean' % (x, z, x + 15, z + 15))
    G.wait(5); check('water', G.state(20, 50, 20) == G.state(-20, 60, 20) and G.state(20, 50, 20) > 0, G.state(20, 50, 20)); G.send('spawning 1'); n = {}
    for i in range(30):
        G.wait(40)
        n = {k: len(G.ents(k)) for k in ('tropical_fish', 'pufferfish', 'glow_squid', 'dolphin', 'squid')}
    print('      after 60 s:', n); G.look(0, 60); G.shot('natural')
    check('tropical fish live there', n['tropical_fish'] > 0, n)


def lush():
    print('-- a flooded cave with a floor of clay, lush caves up to y 50, ocean above')
    G.ready(); cmd('gamemode creative'); G.send('spawning 0'); G.send('fly 1'); G.send('tp 0.5 80 0.5'); G.ready()
    for x in range(-48, 48, 16):
        for z in range(-48, 48, 16):
            a = (x, z, x + 15, z + 15)
            cmd('fill %d 39 %d %d 39 %d minecraft:clay' % a); cmd('fill %d 40 %d %d 49 %d minecraft:water' % a); cmd('fill %d 50 %d %d 50 %d minecraft:stone' % a)
            cmd('fillbiome %d 36 %d %d 50 %d minecraft:lush_caves' % a)
    G.wait(5); G.send('spawning 1'); n = 0
    for i in range(30):
        G.wait(40); n = max(n, len(G.ents('axolotl')))
        if n > 1: break
    r = of(reopen(), 'axolotl'); print('      after %d s: %d' % (2 * i + 2, n))
    r = [e for e in r if 39 < e['Pos'][1] < 50]                         # the world has lush caves of its own below
    check('axolotls live there', r, n)
    check('in the common colours', all(e['Variant'] < 4 for e in r), [e['Variant'] for e in r])


def of(r, kind): return [e for e in r if e['id'] == 'minecraft:' + kind]
def pool(mode='creative'):
    """The tank, with the player in the water"""
    tank(mode); cmd('gamerule natural_health_regeneration false'); cmd('effect give @s minecraft:water_breathing infinite 0 true'); G.send('fly 1' if mode == 'creative' else 'fly 0')


def axolook():
    print('-- axolotls'); tank()
    for i in range(5):
        summon('axolotl', 4.5 + 2 * i, Y + 2.2, 8, '{Variant:%d,NoAI:1b,Rotation:[90f,0f]}' % i)
        summon('axolotl', 4.5 + 2 * i, Y + 3.4, 8, '{Variant:%d,Age:-24000,NoAI:1b,Rotation:[90f,0f]}' % i)
    summon('tadpole', 8.5, Y + 1.6, 7, '{NoAI:1b,Rotation:[90f,0f]}')
    G.wait(15); dive(); G.shot('axolotls')
    r = reopen()
    check('all colours saved', sorted((e['Variant'], e['Age'] < 0) for e in of(r, 'axolotl')) == [(i, b) for i in range(5) for b in (False, True)], of(r, 'axolotl'))
    check('and back', len(ents('axolotl')) == 10 and len(ents('tadpole')) == 1, ents(None))
    tank(); summon('axolotl', 7, Y + 1, 2.6, '{Variant:1}'); summon('axolotl', 10, Y + 1, 2.6, '{Variant:3,Age:-24000}'); G.wait(12); G.look(0, 40); G.wait(1); G.shot('axolotl_land')


def hunt():
    print('-- an axolotl hunts'); pool()
    summon('axolotl', 4, Y + 2, 8.5, '{Variant:0}'); summon('tropical_fish', 12, Y + 2, 8.5); dive(5.2); n = 0
    while ents('tropical_fish') and n < 60:
        G.wait(10); n += 1; e = ents('axolotl')[0]['pos']; G.aim(e[0], e[1] + .2, e[2])
        if n == 4: G.wait(1); G.shot('hunt')
    check('the fish is dead', not ents('tropical_fish'), ents(None)); print('      after %.1f s' % (n / 2))
    summon('cod', 12, Y + 2, 8.5); G.wait(200)
    check('then it has enough', [e['health'] for e in ents('cod')] == [3], ents(None))
    m = of(reopen(), 'axolotl')[0]['Brain']['memories']; print('      it remembers', m)
    check('and that is saved', 0 < m.get('minecraft:has_hunting_cooldown', {}).get('ttl', 0) <= 2400, m)


def thanks():
    print('-- it thanks a player'); pool('survival')
    G.send('tp 8.5 %d 8.5' % (Y + 1)); cmd('effect give @s minecraft:mining_fatigue 1000 0'); G.wait(3)
    summon('axolotl', 4, Y + 2, 8.5); summon('drowned', 10, Y + 1, 8.5); n = 0
    while n < 80 and ents('drowned')[0]['health'] >= 20: G.wait(5); n += 1
    check('it goes for a drowned', ents('drowned')[0]['health'] < 20, ents(None))
    cmd('damage @e[type=drowned,limit=1] 100 minecraft:player_attack by @s'); G.wait(30); G.shot('thanks'); G.input(0)
    check('saved and closed', G.quit() == 0); e = {}
    for f in glob.glob(os.path.join(OUT, 'world/**/*.dat'), recursive=True):
        t = plain(nbtfile.read(gzip.open(f).read())); t = t.get('Data', t).get('Player', t)
        if 'active_effects' in t: e = {x['id'][10:]: x['duration'] for x in t['active_effects']}
    print('      effects', e); check('regeneration, and no more mining fatigue', 0 < e.get('regeneration', 0) <= 100 and 'mining_fatigue' not in e, e)


def rim(mode='survival'):
    """The tank, with the player on its southern rim, in reach of what floats at (8.5, Y + 4.1, 5.9)"""
    tank(mode); G.send('tp 8.5 %d 4.5' % (Y + 5)); G.wait(8)
def feed(e, item, n=1): hold(item, n); G.aim(e['pos'][0], e['pos'][1] + .15, e['pos'][2]); G.wait(1); G.click(RIGHT); G.wait(3); return left()


def love():
    print('-- two axolotls'); rim()
    cmd('fill 7 %d 5 9 %d 7 minecraft:glass' % (Y + 1, Y + 3))
    for a in ('6 %d 5 6 %d 8', '10 %d 5 10 %d 8', '7 %d 8 9 %d 8'): cmd('fill ' + a % (Y + 1, Y + 5) + ' minecraft:glass')
    for a in ('6 %d 3 7 %d 4', '9 %d 3 10 %d 4', '8 %d 3 8 %d 3'): cmd('fill ' + a % (Y + 5, Y + 7) + ' minecraft:glass')  # not over the rim either
    for x in (7.8, 9.2): summon('axolotl', x, Y + 4.1, 6.2, '{Variant:2}')
    G.wait(3)
    for i in range(2):
        for k in range(6):                                              # they swim about: again when the click misses
            seen = feed(ents('axolotl')[i], 'tropical_fish_bucket')
            if seen == [('water_bucket', 1)]: break
            cmd('kill @e[type=tropical_fish]'); G.wait(22)
        check('it eats from the bucket', seen == [('water_bucket', 1)], seen)
    G.shot('love'); n = 0
    while n < 60 and len(ents('axolotl')) < 3: G.wait(10); n += 1
    check('a young one', len(ents('axolotl')) == 3, ents(None)); G.wait(5); G.look(0, 50); G.wait(1); G.shot('love_child')
    r = of(reopen(), 'axolotl'); check('small, its parents rest', sorted((e['Age'] > 0) - (e['Age'] < 0) for e in r) == [-1, 1, 1], [e['Age'] for e in r])


def dead():
    print('-- playing dead'); pool(); dive(5.6); seen = False; a = b = None
    for i in range(20):
        if not ents('axolotl') or ents('axolotl')[0]['health'] < 2: cmd('kill @e[type=axolotl]'); G.wait(25); summon('axolotl', 8.5, Y + 2, 8.5, '{Variant:3,Health:6f}'); G.wait(3)
        cmd('damage @e[type=axolotl,limit=1] 1 minecraft:mob_attack by @s'); G.wait(60); a = ents('axolotl')[0]['pos']; G.wait(10); b = ents('axolotl')[0]['pos']
        if math.dist(a, b) < .01: seen = True; break
    check('after some hits it lies still', seen, (a, b)); print('      at hit', i + 1); G.aim(b[0], b[1] + .2, b[2]); G.wait(2); G.shot('dead')
    m = of(reopen(), 'axolotl')[0]; print('      health', m['Health'], 'effects', m.get('active_effects'), 'memories', m['Brain'])
    check('and heals', any(e['id'] == 'minecraft:regeneration' for e in m.get('active_effects', [])), m)
    check('saved', 0 < m['Brain']['memories'].get('minecraft:play_dead_ticks', {}).get('value', 0) <= 200, m['Brain'])
    G.wait(220); a = ents('axolotl')[0]['pos']; G.wait(100); b = ents('axolotl')[0]['pos']; check('then it swims again', math.dist(a, b) > .3, (a, b))


def tadpole():
    print('-- a tadpole grows up'); rim(); summon('tadpole', 8.5, Y + 4.1, 5.9, '{Age:21000,NoAI:1b,CustomName:"Kaulquappe"}'); G.wait(5); n = feed(ents('tadpole')[0], 'slime_ball', 3)
    check('it eats', n == [('slime_ball', 2)], n); r = of(reopen(), 'tadpole')
    check('and is a tenth older', len(r) == 1 and 21280 <= r[0]['Age'] < 21400, r)
    cmd('kill @e[type=tadpole]'); G.wait(25); summon('tadpole', 8.5, Y + 4.1, 6.5, '{Age:23980,CustomName:"Kaulquappe"}'); G.wait(15)
    check('not yet', len(ents('tadpole')) == 1 and not ents('frog'), ents(None)); G.wait(10)
    check('a frog', len(ents('frog')) == 1 and not ents('tadpole'), ents(None)); G.look(0, 40); G.wait(2); G.shot('frog')
    r = of(reopen(), 'frog'); check('with its name, and it stays', r and r[0].get('CustomName') == 'Kaulquappe' and r[0].get('PersistenceRequired') == 1, r)


def effects():
    """The player's effects as saved: id -> ticks. Closes the game"""
    G.input(0); check('saved and closed', G.quit() == 0); e = {}
    for f in glob.glob(os.path.join(OUT, 'world/**/*.dat'), recursive=True):
        t = plain(nbtfile.read(gzip.open(f).read())); t = t.get('Data', t).get('Player', t)
        if 'active_effects' in t: e = {x['id'][10:]: x['duration'] for x in t['active_effects']}
    return e


def dolphin():
    print('-- dolphins'); tank()
    summon('dolphin', 6, Y + 2, 8, '{NoAI:1b,Rotation:[90f,0f]}'); summon('dolphin', 10.5, Y + 2.2, 7, '{Age:-24000,NoAI:1b,Rotation:[90f,0f]}')
    G.wait(10); dive(); G.shot('dolphins'); cmd('kill @e[type=dolphin]'); G.wait(25)
    G.send('fly 0'); G.send('tp 8.5 %d 1.5' % (Y + 1)); G.wait(4); G.look(0, 40)
    summon('dolphin', 8.5, Y + 1, 2.6, '{Moistness:20}'); top = 0; h = 10
    for i in range(35): G.wait(1); e = ents('dolphin'); top = max(top, e[0]['pos'][1]) if e else top
    G.shot('dolphin_land'); G.wait(10); h = [e['health'] for e in ents('dolphin')]
    check('on land it hops', top > Y + 1.5, top); check('and dries out', h and h[0] < 10, h)
    cmd('kill @e[type=dolphin]'); G.wait(25); rim(); summon('dolphin', 8.5, Y + 4.1, 5.9, '{NoAI:1b,Air:300}'); G.wait(5)
    n = feed(ents('dolphin')[0], 'cod', 3); check('it eats a cod', n == [('cod', 2)], n)
    r = of(reopen(), 'dolphin'); check('that is saved', len(r) == 1 and r[0].get('GotFish') == 1 and r[0].get('Moistness') == 2400 and r[0]['Air'] == 4800, r)


def toy():
    print('-- a dolphin and an item'); pool(); cmd('gamemode spectator')
    summon('dolphin', 4, Y + 2.5, 8.5); summon('item', 8, Y + 3, 8.5, '{Item:{id:"minecraft:cod",count:2},PickupDelay:0s}'); dive(5.2)
    first = {e['id'] for e in ents('item')}; gone = back = False; n = 0        # swimming about goes first, so it may take its time
    while n < 700 and not back:
        G.wait(3); n += 1; e = ents('item'); gone = gone or not first & {i['id'] for i in e}; back = any(i['id'] not in first for i in e)
        if n % 10 == 0 and ents('dolphin'): p = ents('dolphin')[0]['pos']; G.aim(p[0], p[1] + .2, p[2])
    check('it takes it', gone, e); check('and throws it', back, e); print('      after %.0f s of the game' % (n * 3 / 20)); G.shot('toy_thrown')


def cage(mode='creative'):
    """The tank without its water: a room of glass, 15 by 7, on dry stone"""
    tank(mode); cmd('fill 1 %d 5 15 %d 11 minecraft:air' % (Y + 1, Y + 4)); G.wait(3)


COLOURS = ('temperate', 'warm', 'cold')


def frog():
    print('-- frogs'); cage()
    for i, c in enumerate(COLOURS): summon('frog', 6 + 2.5 * i, Y + 1, 7, '{variant:"minecraft:%s",NoAI:1b,Rotation:[180f,0f]}' % c)
    G.wait(10); G.send('tp 8.5 %d 3.2' % (Y + 1)); G.wait(4); G.look(0, 15); G.wait(2); G.shot('frogs')
    r = of(reopen(), 'frog'); check('all colours saved', sorted(e['variant'] for e in r) == ['minecraft:cold', 'minecraft:temperate', 'minecraft:warm'], r)
    cmd('kill @e[type=frog]')                                       # it leaps only to where it cannot walk: onto pillars two high
    for x, z in ((6, 7), (6, 10), (8, 6), (8, 10), (11, 7), (11, 10)): cmd('fill %d %d %d %d %d %d minecraft:mud' % (x, Y + 1, z, x, Y + 2, z))
    G.wait(25); summon('frog', 8.5, Y + 1, 8.5); top = n = 0
    while n < 400 and top < Y + 2.9:
        G.wait(2); n += 1; e = ents('frog'); top = max(top, e[0]['pos'][1]) if e else top
    if top >= Y + 2.9: e = e[0]['pos']; G.aim(e[0], e[1] + .2, e[2]); G.wait(1); G.shot('frog_leap')
    check('it leaps', top >= Y + 2.9, top); print('      after %.0f s of the game' % (n / 10))


def tongue():
    print('-- frogs eat small magma cubes'); cage()
    for x in (6, 11): cmd('fill %d %d 5 %d %d 11 minecraft:glass' % (x, Y + 1, x, Y + 4))
    for x, c in zip((2.5, 7.5, 12.5), COLOURS): summon('frog', x, Y + 1, 6.5, '{variant:"minecraft:%s"}' % c); summon('magma_cube', x + 1.5, Y + 1, 9.5, '{Size:0,NoAI:1b}')
    G.wait(3); check('three small ones', len(ents('magma_cube')) == 3, ents(None)); G.look(0, 20); n = 0
    while n < 300 and ents('magma_cube'): G.wait(2); n += 1
    print('      after %.0f s of the game' % (n / 10)); G.wait(2); G.shot('froglights')
    r = sorted((e['Item']['id'][10:], e['Item']['count']) for e in of(reopen(), 'item') if e['Item']['id'].endswith('froglight'))   # not the plants the room was built over
    check('a froglight of its own colour each', r == [('ochre_froglight', 1), ('pearlescent_froglight', 1), ('verdant_froglight', 1)], r)


def frogspawn():
    print('-- two frogs'); cage('survival'); cmd('fill 11 %d 6 15 %d 11 minecraft:smooth_quartz' % (Y - 1, Y - 1)); cmd('fill 12 %d 7 14 %d 10 minecraft:water' % (Y, Y))
    G.send('tp 5.5 %d 8.5' % (Y + 1)); G.wait(3)
    for z in (7.5, 9.5): summon('frog', 7.5, Y + 1, z)
    G.wait(3)
    for i in range(2):
        for k in range(8):                                              # they hop about: again when the click misses
            seen = feed(ents('frog')[i], 'slime_ball', 2)
            if seen == [('slime_ball', 1)]: break
        check('it eats a slime ball', seen == [('slime_ball', 1)], seen)
    cmd('clear'); G.look(-90, 25); cells = [(x, Y + 1, z) for x in range(1, 16) for z in range(5, 12)]; n = 0; at = []; names = Blocks()
    while n < 120 and not at: G.wait(10); n += 1; at = [c for c, s in zip(cells, G.states(cells)) if names.name(s) == 'frogspawn']
    check('frogspawn on the water', at and 12 <= at[0][0] <= 14 and 7 <= at[0][2] <= 10, at); print('      after %.0f s of the game' % (n / 2)); G.shot('frogspawn')
    r = of(reopen(), 'frog'); check('no young one, and no age is saved', len(r) == 2 and not any(k in e for e in r for k in ('Age', 'ForcedAge', 'AgeLocked')), r)   # a frog saves no age: canBeABaby is false
    check('and none is with spawn any more', not any('minecraft:is_pregnant' in e['Brain']['memories'] for e in r), r)


def treasure():
    print('-- a dolphin leads'); pool('survival'); G.send('tp 8.5 %d 6.5' % (Y + 3)); summon('dolphin', 9.5, Y + 3, 9.5, '{GotFish:1b}'); t = time.time(); G.wait(1); a = time.time() - t
    G.wait(40); print('      the search took at most %.0f ms' % (a * 1000)); r = of(reopen(), 'dolphin'); check('it has looked for a treasure', len(r) == 1, r); print('      GotFish', [e['GotFish'] for e in r])



def aviary(mode='survival'):
    """The dry cage with a glass roof, the player inside"""
    cage(mode); cmd('fill 0 %d 4 16 %d 12 minecraft:glass' % (Y + 5, Y + 5)); G.send('tp 8.5 %d 6.5' % (Y + 1)); G.wait(4)
def give(item, n):
    """Gives the allay one of n: it flies about, so again when the click misses"""
    for i in range(40):
        e = ents('allay')
        if e and sum((a - b) ** 2 for a, b in zip(e[0]['pos'], G.pos())) < 9 and feed(e[0], item, n) == [(item, n - 1)]: return True
        G.wait(5)
    return False


def allay():
    print('-- an allay'); cage('survival')
    summon('allay', 8.5, Y + 2, 3.2, '{NoAI:1b,Rotation:[180f,0f]}'); G.wait(5); e = ents('allay')
    n = feed(e[0], 'diamond', 3); check('it takes one', n == [('diamond', 2)], n); n = feed(e[0], 'diamond', 3); check('and no second', n == [('diamond', 3)], n)
    cmd('clear'); G.wait(5); G.look(0, 5); G.wait(2); G.shot('allay_holds')
    r = of(reopen(), 'allay'); m = r[0]['Brain']['memories'] if r else {}
    check('what it holds and whom it likes are saved', len(r) == 1 and r[0]['equipment']['mainhand']['id'] == 'minecraft:diamond' and 'minecraft:liked_player' in m, r)
    e = ents('allay'); G.aim(*e[0]['pos']); G.wait(1); G.click(RIGHT); G.wait(3); check('an empty hand gets it back', left() == [('diamond', 1)], left())


def fetch():
    print('-- an allay fetches'); aviary(); summon('allay', 8.5, Y + 2, 8); G.wait(3)
    check('it takes a cobblestone', give('cobblestone', 2)); cmd('clear'); cmd('give @s minecraft:stick'); G.send('tp 2 %d 6' % (Y + 1)); G.wait(5)
    summon('item', 14.5, Y + 1.2, 10.5, '{Item:{id:"minecraft:cobblestone",count:3},PickupDelay:0s}'); summon('item', 14.5, Y + 1.2, 6, '{Item:{id:"minecraft:dirt",count:1},PickupDelay:0s}')
    G.look(-60, 10); n = 0; seen = False
    while n < 200 and G.count('minecraft:cobblestone') + G.count('cobblestone') < 3:
        G.wait(3); n += 1
        if not seen and len([e for e in ents('item')]) == 1: seen = True; G.shot('allay_carries')
    check('it brings all three', ('cobblestone', 3) in left(), left()); check('and leaves the dirt', len(ents('item')) == 1, ents('item')); print('      after %.0f s of the game' % (n * 3 / 20))


def music():
    print('-- an allay and music'); aviary(); cmd('setblock 9 %d 9 minecraft:jukebox' % (Y + 1)); cmd('setblock 5 %d 9 minecraft:note_block' % (Y + 1)); G.wait(2)
    summon('allay', 8.5, Y + 2.5, 8); G.wait(3); hold('music_disc_cat'); G.send('tp 8.5 %d 6.5' % (Y + 1)); G.wait(3); G.aim(9.5, Y + 1.5, 9); G.wait(1); G.click(RIGHT); G.wait(8)
    check('the disc is in', left() == [], left()); p = ents('allay')[0]['pos']; G.aim(p[0], p[1] + .3, p[2]); G.wait(2); G.shot('allay_dances')
    check('a shard makes two of one that dances', give('amethyst_shard', 2) and len(ents('allay')) == 2, ents('allay')); G.wait(2); G.shot('two_allays')
    check('neither at once again', feed(ents('allay')[0], 'amethyst_shard', 2) in ([('amethyst_shard', 1)], [('amethyst_shard', 2)]) and len(ents('allay')) == 2, ents('allay'))
    cmd('kill @e[type=allay]'); G.wait(25); cmd('setblock 9 %d 9 minecraft:air' % (Y + 1)); cmd('kill @e[type=item]')
    summon('allay', 7.5, Y + 2, 7.5, '{equipment:{mainhand:{id:"minecraft:cobblestone",count:1}}}'); cmd('clear'); G.send('tp 5.5 %d 6.5' % (Y + 1)); G.wait(3)
    G.aim(5.5, Y + 1.5, 9); G.wait(1); G.click(RIGHT); G.wait(20); G.send('tp 14.5 %d 6' % (Y + 1)); G.wait(3)
    summon('item', 8.5, Y + 1.2, 10.5, '{Item:{id:"minecraft:cobblestone",count:3},PickupDelay:0s}'); near = []; n = 0
    while n < 150 and sum(e.get('count', 1) for e in near) < 1: G.wait(4); n += 1; near = [e for e in ents('item') if abs(e['pos'][0] - 5.5) < 1.2 and abs(e['pos'][2] - 9.5) < 1.2]
    G.aim(5.5, Y + 2, 9.5); G.wait(30); G.shot('allay_note_block'); check('it brings them to the note block', near, ents(None)); print('      after %.0f s of the game' % (n / 5))
    r = of(reopen(), 'allay'); check('the note block is saved', len(r) == 1 and 'minecraft:liked_noteblock' in r[0]['Brain']['memories'], r)


def nautilus():
    print('-- nautiluses'); tank()
    for x, k, n in ((5, 'nautilus', ''), (8.5, 'nautilus', 'Age:-24000,'), (11.5, 'zombie_nautilus', '')): summon(k, x, Y + 2, 8, '{%sNoAI:1b,Rotation:[90f,0f]}' % n)
    G.wait(10); dive(); G.shot('nautiluses'); cmd('kill @e[type=!player]'); G.wait(25)
    rim(); summon('nautilus', 8.5, Y + 4.1, 5.9, '{NoAI:1b}'); G.wait(5); n = 0; k = 0
    while k < 60:                                                       # one fish in three tames it, the next makes it fall in love, and then it takes none
        k += 1; e = ents('nautilus')[0]
        if feed(e, 'pufferfish', 2) == [('pufferfish', 2)]: break
        n += 1
    check('tame after some fish, and one more for love', 2 <= n < 60, n); print('      %d fish' % n); G.shot('nautilus_tame')
    r = of(reopen(), 'nautilus'); check('its owner and its love are saved', len(r) == 1 and 'Owner' in r[0] and r[0].get('InLove', 0) > 0 and r[0]['Age'] == 0, r)
    check('and it is back', len(ents('nautilus')) == 1, ents(None))


def charge():
    print('-- an angry nautilus'); pool('survival'); G.send('tp 8.5 %d 6' % (Y + 2)); summon('nautilus', 8.5, Y + 2.5, 10.5); G.wait(3); a = G.vit(); n = 0
    cmd('damage @e[type=nautilus,limit=1,sort=nearest] 1 minecraft:player_attack by @s'); G.wait(1)
    while n < 200 and G.vit() == a:
        G.wait(2); n += 1; e = ents('nautilus')
        if e: G.aim(*e[0]['pos'])
        if n == 3: G.shot('nautilus_charges')
    check('it hits back', G.vit() != a, (a, G.vit())); print('      after %.0f s of the game: %s, then %s' % (n / 10, a, G.vit())); G.shot('nautilus_hit')
    r = of(reopen(), 'nautilus'); check('it is saved', len(r) == 1 and r[0]['Health'] == 14, r); print('      its brain', r and r[0].get('Brain'))


try:
    ALL = (axolook, hunt, thanks, love, dead, tadpole, looks, school, land, puffer, squid, buckets, dispenser, egg, natural, lush, dolphin, toy, treasure, frog, tongue, frogspawn, allay, fetch, music, nautilus, charge)
    ROUND = (axolook, hunt, tadpole, looks, buckets, dispenser, egg, dolphin, toy, tongue, frogspawn)
    for f in ROUND if not PARTS else ALL if PARTS == ['all'] else [f for f in ALL if f.__name__ in PARTS]:
        t = time.time(); f(); print('      %s: %.0f s' % (f.__name__, time.time() - t), flush=True)
finally:
    G.kill()
print('%d bad' % len(bad)); sys.exit(1 if bad else 0)
