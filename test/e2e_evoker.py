"""Evoker, vexes, fangs and illusioner in the real test build, against the numbers of Horizon's illager.rs, vex.rs, fangs.rs.
usage: e2e_evoker.py OUTDIR     exit 0 when every check passed.  E2E_BIN=... picks the test build.
On easy a player takes min(half + 1, all) of what a mob does: 5.5 of a vex's 9 (4 and its iron sword's 5). Fangs without an\nowner are no mob's: all 6."""
import glob, gzip, math, os, re, shutil, struct, sys, time, zlib
from collections import Counter
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1])
bad, Y = [], 150
S = Y + 1
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
WORLD = os.path.join(OUT, 'world')
T0 = time.time()


def check(name, ok, seen=''):
    print('%5.1f %s  %s%s' % (time.time() - T0, 'ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % str(seen)[:300]), flush=True)
    if not ok: bad.append(name)
def cmd(line, n=2): G.send('chat /' + line); G.wait(n)
def near(): return [e for e in G.ents() if e['type'] not in ('item', 'falling_block') or abs(e['pos'][1] - S) < 6]
def one(kind):
    e = G.ents(kind); return e[0] if e else None
def inventory_counts():
    counts = Counter()
    for name, n, _ in G.inv().values(): counts[name] += n
    return counts
def floor_drops():
    return [e for e in G.ents('item') if abs(e['pos'][1] - S) < 6]
def until(what, limit, step=1):
    for n in range(0, limit, step):
        if what(): return n
        G.wait(step)
    return None
def clean():
    cmd('gamemode creative', 1); cmd('kill @e[type=!player]', 25); cmd('kill @e[type=!player]', 25)
    cmd('tp @s 0.5 %d 0.5' % S); cmd('effect clear @s'); cmd('effect give @s minecraft:instant_health 1 10 true')
def still(kind):
    """it cannot walk away (glass around it would stop its sight)"""
    cmd('attribute @e[type=minecraft:%s,limit=1] minecraft:movement_speed base set 0' % kind, 1)
def plain(v):
    if isinstance(v, tuple): v = v[1]
    if isinstance(v, dict): return {n: plain(x) for n, x in v.items()}
    return [plain(x) if isinstance(x, tuple) else x for x in v] if isinstance(v, list) else v
def saved(kind):
    """what the world's files hold of a kind (the nbt= of a selector is not judged yet)"""
    r = []
    for f in glob.glob(os.path.join(WORLD, '**', 'entities', '*.mca'), recursive=True):
        b = open(f, 'rb').read()
        for i in range(1024 if len(b) >= 8192 else 0):
            at = struct.unpack_from('>I', b, i * 4)[0] >> 8
            if not at: continue
            n, how = struct.unpack_from('>IB', b, at * 4096)
            if how != 2: raise SystemExit('compression %d' % how)
            r += plain(nbtfile.read(zlib.decompress(b[at * 4096 + 5:at * 4096 + 4 + n]))).get('Entities', [])
    return [e for e in r if e['id'] == 'minecraft:' + kind]
def player():
    f = glob.glob(os.path.join(WORLD, '**/players/**/*.dat'), recursive=True)
    return plain(nbtfile.read(gzip.decompress(open(f[0], 'rb').read()))) if f else {}


def start(name, *args):
    g = Game(OUT, WORLD, *args, name=name); g.ready(); g.send('spawning 0'); return g


G = start('evoker', '--seed', '42', '--creative')
G.send('tp 0.5 %d 0.5' % (Y + 12)); G.ready()
cmd('gamerule advance_time false'); cmd('time set noon'); cmd('difficulty easy')
for x in range(-64, 64, 32):
    for z in range(-64, 64, 32): cmd('fill %d %d %d %d %d %d minecraft:stone' % (x, Y, z, x + 31, Y, z + 31), 1)
G.wait(10); clean()

# ---- vexes first, then a line of fangs
cmd('gamemode survival'); cmd('effect give @s minecraft:resistance infinite 4 true'); G.look(0, 5)
cmd('summon minecraft:evoker 0.5 %d 10.5 {attributes:[{id:"minecraft:movement_speed",base:0.0d}]}' % S, 1)
n = until(lambda: len(G.ents('vex')) > 0, 200)
v = G.ents('vex')
check('the evoker calls three vexes', len(v) == 3, (n, near()))
check('around itself', v and all(abs(e['pos'][0]) <= 3.5 and abs(e['pos'][2] - 10) <= 3.5 for e in v), v)
G.shot('vexes')
cmd('kill @e[type=minecraft:vex]')
n = until(lambda: len(G.ents('evoker_fangs')) > 0, 400)
f = G.ents('evoker_fangs')
check('then come the fangs, sixteen in a line', len(f) == 16, (n, len(f)))
if f:
    z = one('evoker')['pos'][2]        # its own vexes may have pushed it a little
    check('it still stands where it was put', abs(z - 10.5) < 0.3, z)
    d = sorted(z - e['pos'][2] for e in f)
    check('1.25 blocks apart', all(abs(a - 1.25 * (i + 1)) < 0.05 for i, a in enumerate(d)), d)
G.wait(9); G.shot('fangs')
check('they are gone after their 22 ticks and a delay of up to 15', until(lambda: not G.ents('evoker_fangs'), 60) is not None, near())
clean()
# with nobody behind them the bite is 6 on easy too
cmd('gamemode survival'); h0 = G.vit()['health']
cmd('summon minecraft:evoker_fangs 0.5 %d 0.5' % S, 1); G.wait(14)
check('fangs that nobody called take 6 on easy', abs(G.vit()['health'] - (h0 - 6)) < 0.01, (h0, G.vit()))
cmd('summon minecraft:pig 5.5 %d 0.5 {NoAI:1b}' % S); cmd('summon minecraft:evoker_fangs 5.5 %d 0.5 {Warmup:10}' % S, 1)
G.wait(12); check('Warmup is a delay', one('pig')['health'] == 10, one('pig'))
G.wait(12); check('they take 6 from a pig', one('pig')['health'] == 4, one('pig'))
clean()

# ---- close by: thirteen in two rings
cmd('gamemode survival'); cmd('effect give @s minecraft:resistance infinite 4 true')
cmd('tp @s 0.5 %d 1.2' % S)
cmd('summon minecraft:evoker 0.5 %d 3.5 {attributes:[{id:"minecraft:movement_speed",base:0.0d}]}' % S, 1)
until(lambda: G.ents('vex'), 200); cmd('kill @e[type=minecraft:vex]')
n = until(lambda: G.ents('evoker_fangs'), 400); f = G.ents('evoker_fangs')
r = sorted(round(math.dist(e['pos'][::2], one('evoker')['pos'][::2]), 2) for e in f)
check('two rings, five and eight', len(r) == 13 and all(abs(a - b) < 0.05 for a, b in zip(r, [1.5] * 5 + [2.5] * 8)), r)     # its vexes may push it a little
clean()

# ---- wololo
cmd('summon minecraft:sheep 4.5 %d 10.5 {Color:11b,NoAI:1b}' % S); cmd('summon minecraft:sheep -4.5 %d 10.5 {Color:4b,NoAI:1b}' % S)
cmd('summon minecraft:evoker 0.5 %d 10.5 {attributes:[{id:"minecraft:movement_speed",base:0.0d}]}' % S, 1)
G.look(0, 5); G.wait(30); G.shot('wololo'); G.wait(60); G.shot('red')
check('saved and closed', G.quit() == 0)
c = {e['Pos'][0]: e['Color'] for e in saved('sheep')}
check('the blue sheep is red, the yellow one is not', c == {4.5: 14, -4.5: 4}, c)
G = start('vexes'); until(lambda: len(near()) >= 3, 300, 5); clean()

# ---- the vex
cmd('summon minecraft:vex 0.5 %d 5.5 {NoAI:1b,life_ticks:20}' % (S + 1)); h = one('vex')['health']
G.wait(22); check('its time over it loses a health', one('vex')['health'] == h - 1, (h, one('vex')))
G.wait(20); check('and one more a second later', one('vex')['health'] == h - 2, one('vex'))
clean()
cmd('gamemode survival'); h0 = G.vit()['health']
wall = 'fill -2 %d 3 2 %d 3 minecraft:' % (S, S + 4); G.look(0, -5)
for go in range(12):                        # it forgets whom it has not seen for three seconds, and it drifts about as well
    cmd(wall + 'air', 1); cmd('kill @e[type=minecraft:vex]', 25); cmd('summon minecraft:vex 0.5 %d 7.5' % (S + 1), 1)
    h0 = G.vit()['health']
    until(lambda: (one('vex') or {'rest': 'xx'})['rest'][1] == '1', 100)
    cmd(wall + 'glass', 1)
    if G.vit()['health'] != h0 or not one('vex') or one('vex')['pos'][2] < 4: continue
    n = until(lambda: G.vit()['health'] != h0, 80)
    if n is not None: break
check('a vex comes through a wall and hits for 5.5', n is not None and abs(G.vit()['health'] - (h0 - 5.5)) < 0.01, (n, h0, G.vit(), one('vex')))
G.shot('vex'); cmd(wall + 'air'); clean()

# ---- what it leaves
cmd('clear'); cmd('give @s minecraft:netherite_sword[enchantments={"minecraft:sharpness":255}]'); G.tap(DIGITS[0])
cmd('summon minecraft:evoker 0.5 %d 3 {NoAI:1b}' % S, 4); G.aim(0.5, S + 1, 3); G.wait(8); G.click(LEFT); G.wait(25)
check('a sword kills it', not G.ents('evoker'), near())
cmd('tp @s 0.5 %d 3' % S); G.wait(30)
check('and it drops a totem', G.count('totem_of_undying') == 1, (G.inv(), floor_drops()))
cmd('clear'); clean()

# ---- Only the pillager's 26.4.1 loot table tests for a captain to drop an ominous bottle.
# An evoker drops a totem with or without the banner. Test both ranks for both kinds.
src = open('src/raiders.s').read()
ban = re.search(r'"\[(banner_patterns=.*)\]"', src).group(1)      # the item as a command writes it, here as its NBT
for k in ('banner_patterns', 'tooltip_display', 'item_name', 'rarity'): ban = re.sub(r'(^|,)%s=' % k, r'\1"minecraft:%s":' % k, ban)
head = ',equipment:{head:{id:"minecraft:white_banner",count:1,components:{%s}}}' % ban
for kind, worn, want in (('pillager', head, True), ('pillager', '', False), ('evoker', head, False), ('evoker', '', False)):
    cmd('clear'); cmd('give @s minecraft:netherite_sword[enchantments={"minecraft:sharpness":255}]'); G.tap(DIGITS[0])
    who = '%s, %s' % (kind, 'captain' if worn else 'only a leader')
    before, loose = inventory_counts(), floor_drops()
    check(who + ': only the sword before the kill', before == {'netherite_sword': 1} and not loose, (before, loose))
    cmd('summon minecraft:%s 0.5 %d 3 {NoAI:1b,PatrolLeader:1b%s}' % (kind, S, worn), 4)
    spawned = len(G.ents(kind)) == 1
    if worn and kind == 'evoker': G.look(0, 5); G.wait(4); G.shot('captain')
    G.aim(0.5, S + 1, 3); G.wait(8); G.click(LEFT); G.wait(25); gone = not G.ents(kind)
    cmd('tp @s 0.5 %d 3' % S); G.wait(30)
    left, loose = inventory_counts(), floor_drops()
    check('%s: %s bottle' % (who, 'a' if want else 'no'), spawned and gone and not loose and left['ominous_bottle'] == int(want), (left, loose))
    check(who + ': banner and totem drops', left['white_banner'] == int(bool(worn)) and left['totem_of_undying'] == int(kind == 'evoker'), left)
    clean()
cmd('clear')

# ---- saved and loaded: evoker, bound vexes, fangs under way
cmd('summon minecraft:evoker 0.5 %d 10.5 {NoAI:1b}' % S)
cmd('summon minecraft:vex 3.5 %d 8.5 {NoAI:1b,life_ticks:900,bound_pos:[I;3,%d,8]}' % (S + 1, S))
cmd('summon minecraft:evoker_fangs -3.5 %d 5.5 {Warmup:400}' % S)
G.wait(4); check('saved and closed', G.quit() == 0); G = start('second')
until(lambda: len(near()) >= 3, 300, 5)
check('all three are back', sorted(e['type'] for e in near()) == ['evoker', 'evoker_fangs', 'vex'], near())
G.quit(); e = (saved('vex') or [{}])[0]
check('the vex knows its place and its time', e.get('bound_pos') == [3, S, 8] and 0 < e.get('life_ticks', 0) < 900, e)
e = (saved('evoker') or [{}])[0]; check('the evoker is casting nothing', e.get('SpellTicks') == 0, e)
e = (saved('evoker_fangs') or [{}])[0]; check('the fangs still wait', 0 < e.get('Warmup', 0) < 400, e)
G = start('third'); until(lambda: len(near()) >= 3, 300, 5); clean()

# ---- the illusioner
cmd('summon minecraft:illusioner 0.5 %d 6.5 {NoAI:1b}' % S); cmd('effect give @e[type=minecraft:illusioner] minecraft:invisibility 60'); G.look(0, 5); G.wait(20); G.shot('images'); clean()
cmd('difficulty hard'); cmd('gamemode survival'); cmd('effect give @s minecraft:resistance infinite 4 true')
cmd('effect give @s minecraft:saturation infinite 0 true')
G.look(0, 5); cmd('summon minecraft:illusioner 0.5 %d 10.5' % S, 1); still('illusioner'); G.wait(70)
n = until(lambda: G.ents('arrow'), 300)
check('the illusioner shoots arrows', n is not None, near()); G.shot('bow')
G.wait(60); check('it quits cleanly', G.quit() == 0)
e = {x['id'][10:]: x for x in player().get('active_effects', [])}
check('it has blinded the player on hard', 'blindness' in e, e)
print('%d checks failed: %s' % (len(bad), bad) if bad else 'all passed')
sys.exit(bool(bad))
