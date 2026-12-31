"""Mending, Thorns, suspicious stew, Frost Walker, Impaling, Bane of Arthropods, the mace, goat horns and the four potions of 1.21 in the running test build, on numbers of
Horizon's items/enchant_effects.rs, items/consume.rs, items/mace.rs, items/potions.rs and enchant.rs.
usage: e2e_enchfx.py OUTDIR [PART..]     exit 0 when every check passed.  E2E_BIN=... picks the test build."""
import glob, gzip, os, shutil, struct, sys, time, zlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1]); PARTS = sys.argv[2:]
bad, Y = [], 150
S = Y + 1
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
WORLD = os.path.join(OUT, 'world')
T0 = time.time(); B = Blocks()


def check(name, ok, seen=''):
    print('%5.1f %s  %s%s' % (time.time() - T0, 'ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % str(seen)[:400]), flush=True)
    if not ok: bad.append(name)
def cmd(line, n=2): G.send('chat /' + line); G.wait(n)
def one(kind):
    e = G.ents(kind); return e[0] if e else None
def until(what, limit, step=1):
    for n in range(0, limit, step):
        if what(): return n
        G.wait(step)
    return None
def clean():
    cmd('gamemode creative', 1); cmd('kill @e[type=!player]', 25); cmd('kill @e[type=!player]', 5); cmd('clear', 1)
    cmd('effect clear @s', 1); cmd('tp @s 0.5 %d 0.5' % S, 1); cmd('effect give @s minecraft:instant_health 1 10 true'); G.look(0, 0)
def give(item): cmd('give @s minecraft:' + item, 2); G.tap(DIGITS[0])
def at(x, y, z): return B.name(G.state(x, y, z))
def plain(v):
    if isinstance(v, tuple): v = v[1]
    if isinstance(v, dict): return {n: plain(x) for n, x in v.items()}
    return [plain(x) if isinstance(x, tuple) else x for x in v] if isinstance(v, list) else v
def saved(kind):
    """what the world's files hold of a kind"""
    r = []
    for f in glob.glob(os.path.join(WORLD, '**', 'entities', '*.mca'), recursive=True):
        b = open(f, 'rb').read()
        for i in range(1024 if len(b) >= 8192 else 0):
            o = struct.unpack_from('>I', b, i * 4)[0] >> 8
            if o:
                n, how = struct.unpack_from('>IB', b, o * 4096)
                r += plain(nbtfile.read(zlib.decompress(b[o * 4096 + 5:o * 4096 + 4 + n]))).get('Entities', [])
    return [e for e in r if e['id'] == 'minecraft:' + kind]
def slot(name): return next((v for v in G.inv().values() if v[0] == name), None)
def worn(item):
    """into the hand and on with a right click"""
    give(item); G.look(0, -60); G.click(RIGHT); G.wait(4)


def mending():
    give('diamond_sword[damage=100,enchantments={"minecraft:mending":1}]')
    cmd('gamemode survival'); x0 = G.vit()
    cmd('summon minecraft:experience_orb 0.5 %d 0.5 {Value:10}' % S, 1); G.wait(20)
    check('10 points mend 20', slot('diamond_sword') == ('diamond_sword', 1, 80), G.inv())
    x1 = G.vit(); check('and leave no experience', (x1['level'], x1['xp']) == (x0['level'], x0['xp']), (x0, x1))
    clean(); give('diamond_sword[damage=6,enchantments={"minecraft:mending":1}]'); cmd('gamemode survival')
    cmd('summon minecraft:experience_orb 0.5 %d 0.5 {Value:10}' % S, 1); G.wait(20); x2 = G.vit()
    check('whole again, what is left over is the player\'s', slot('diamond_sword')[2] == 0 and (x2['level'], x2['xp']) > (x0['level'], x0['xp']), (G.inv(), x2))

def thorns():
    cmd('time set midnight'); worn('diamond_chestplate[enchantments={"minecraft:thorns":255}]')
    cmd('gamemode survival'); h = G.vit()['health']
    cmd('summon minecraft:zombie 0.5 %d 2.0' % S, 1)
    n = until(lambda: G.vit()['health'] < h, 200); z = one('zombie')
    check('a zombie that hits is hit by the thorns', n is not None and z and 14 <= z['health'] < 20, (n, z, G.vit()))
    cp = slot('diamond_chestplate'); check('the piece wears by 2 for it and by 1 for the blow', cp and cp[2] == 3, cp)
    n = until(lambda: not G.ents('zombie'), 900); check('and they kill it in the end', n is not None, one('zombie'))
    cmd('time set noon')

def stew():
    give('suspicious_stew[suspicious_stew_effects=[{id:"minecraft:levitation",duration:60}]]')
    cmd('gamemode survival'); y = G.pos()[1]; G.buttons(RIGHT); G.wait(40); G.buttons(0)
    top = max((G.wait(1), G.pos()[1])[1] for _ in range(50))
    check('the stew\'s flower lifts the player', top > y + 1.5, (y, top)); check('a bowl is left', slot('bowl') is not None, G.inv())

def frost():
    cmd('fill 4 %d -3 12 %d 3 minecraft:water' % (Y, Y)); cmd('fill 4 %d -3 12 %d 3 minecraft:stone' % (Y - 1, Y - 1))
    worn('diamond_boots[enchantments={"minecraft:frost_walker":2}]'); cmd('gamemode survival'); G.walk_to(7.5, 0.5, limit=80)
    p = G.pos(); check('water freezes under the feet', at(7, Y, 0) == 'frosted_ice' and p[1] >= S, (at(7, Y, 0), p))
    G.shot('frost'); cmd('tp @s 0.5 %d 0.5' % S, 1); cmd('fill -2 %d -2 2 %d 2 minecraft:magma_block' % (Y, Y)); h = G.vit()['health']; G.wait(60)
    check('magma does not burn who wears it', G.vit()['health'] == h, G.vit())
    cmd('clear'); G.wait(30); check('it does without', G.vit()['health'] < h, G.vit())
    cmd('fill -2 %d -2 2 %d 2 minecraft:stone' % (Y, Y))
    n = until(lambda: at(7, Y, 0) == 'water', 1500, 10); check('the ice melts again', n is not None, at(7, Y, 0)); cmd('fill 4 %d -3 12 %d 3 minecraft:stone' % (Y, Y))

def impaling():
    for lvl, left in ((0, 21.0), (5, 8.5)):
        give('trident' + ('[enchantments={"minecraft:impaling":%d}]' % lvl if lvl else ''))
        cmd('summon minecraft:guardian 0.5 %d 3 {NoAI:1b}' % S, 25); G.aim(0.5, S + .4, 3); G.wait(25); G.click(LEFT)
        g = one('guardian'); check('Impaling %d leaves a guardian %.1f' % (lvl, left), g and abs(g['health'] - left) < .01, g); clean()

TOUGH = 'attributes:[{id:"minecraft:max_health",base:1000.0d}],Health:1000f'
def drop(height, x, z, tall=1.95):
    """falls from that high beside who stands at x, z, and hits them on the way: -> health before, height of the blow"""
    G.wait(25); cmd('gamemode survival'); cmd('tp @s 0.5 %g 0.5' % (S + height), 1); h = G.vit()['health']
    for _ in range(80):
        y = G.pos()[1]; G.aim(x, S + tall * .8, z)
        if y < S + 2.6: break
        G.wait(1)
    G.click(LEFT); return h, y

def smash():
    give('mace'); cmd('summon minecraft:husk 0.5 %d 2.5 {NoAI:1b,%s}' % (S, TOUGH)); cmd('summon minecraft:cow 3.0 %d 2.5 {%s}' % (S, TOUGH))
    c0 = one('cow'); h, y = drop(10, .5, 2.5); v = one('husk'); hurt = v and 1000 - v['health']
    check('a smash from 7 to 10 blocks does 39 to 45', hurt and 39 <= hurt <= 45, (hurt, y, v))
    p = G.pos(); check('the player hangs in the air for a moment', y - 1.7 < p[1], (y, p))
    top = max((G.wait(1), abs(one('cow')['pos'][0] - c0['pos'][0]))[1] for _ in range(12)); check('who is near is thrown', top > 1, (top, c0))
    G.wait(20); check('and the fall does not hurt', G.vit()['health'] == h, (h, G.vit())); check('the mace wears by 1', slot('mace')[2] == 1, G.inv())

def burst():
    give('mace[enchantments={"minecraft:wind_burst":1}]'); cmd('summon minecraft:husk 0.5 %d 2.5 {NoAI:1b,%s}' % (S, TOUGH))
    h, y = drop(7, .5, 2.5); top = max((G.wait(1), G.pos()[1])[1] for _ in range(40)); check('Wind Burst throws the player up again', top > y + 3, (y, top))
    until(lambda: G.pos()[1] <= S, 60); G.wait(5); check('without fall damage', G.vit()['health'] == h, (h, G.vit()))

def breach():
    suit = ','.join('%s:{id:"minecraft:netherite_%s",count:1}' % v for v in (('head', 'helmet'), ('chest', 'chestplate'), ('legs', 'leggings'), ('feet', 'boots')))
    for lvl, want in ((0, 1.2), (4, 4.8)):
        give('mace' + ('[enchantments={"minecraft:breach":%d}]' % lvl if lvl else ''))
        cmd('summon minecraft:zombie 0.5 %d 2.5 {NoAI:1b,%s,equipment:{%s}}' % (S, TOUGH, suit), 25); G.aim(.5, S + 1.5, 2.5); G.wait(25); G.click(LEFT)
        z = one('zombie'); check('Breach %d: %.1f of 6 get through netherite' % (lvl, want), z and abs(1000 - z['health'] - want) < .01, z); clean()

def charge():
    give('wind_charge 4'); cmd('gamemode survival'); h = G.vit()['health']; G.look(0, 90); G.wait(2); G.click(RIGHT)
    top = max((G.wait(1), G.pos()[1])[1] for _ in range(30)); check('an own wind charge throws up', top > S + 3, top)
    until(lambda: G.pos()[1] <= S, 80); G.wait(5); check('and its fall does not hurt', G.vit()['health'] == h, (h, G.vit()))

def horn():
    give('goat_horn[instrument="minecraft:call_goat_horn"]'); cmd('gamemode survival'); G.look(0, 0); G.shot('horn0'); G.buttons(RIGHT); G.wait(8); G.shot('horn1')
    G.wait(20); G.buttons(0); G.wait(3); G.click(RIGHT); G.wait(3); G.shot('horn2'); a, b, c = (open(f, 'rb').read() for f in sorted(glob.glob(os.path.join(OUT, '**', '*horn[012]*'), recursive=True))[:3])
    check('the horn goes up while it calls', a != b, (len(a), len(b))); check('and it stays in the hand', slot('goat_horn') == ('goat_horn', 1, 0), G.inv())
    return lambda: check('the use counts once: the second click came in the cooldown', any('"minecraft:goat_horn":1' in open(f).read().replace(' ', '')
                         for f in glob.glob(os.path.join(WORLD, '**', 'stats', '*.json'), recursive=True)), glob.glob(os.path.join(WORLD, '**', 'stats', '*'), recursive=True))

def potions():
    def die(effect, kind='zombie'):
        """a mob with the effect dies at 3.5, 3.5 and is gone 20 ticks later"""
        cmd('summon minecraft:%s 3.5 %d 3.5 {NoAI:1b,Silent:1b}' % (kind, S), 3); cmd('effect give @e[type=minecraft:%s] minecraft:%s 60' % (kind, effect), 2); cmd('kill @e[type=minecraft:%s]' % kind, 1)
    def webs(x, z): return [(a, b, c) for a in range(x - 2, x + 3) for b in range(S - 2, S + 4) for c in range(z - 2, z + 3) if at(a, b, c) == 'cobweb']
    die('oozing'); G.wait(10); early = G.ents('slime'); G.wait(15); v = G.ents('slime')
    check('Oozing: two slimes of size 2, when the body goes', not early and len(v) == 2 and all(e['health'] == 4 for e in v), (early, v)); clean()
    die('weaving'); G.wait(25); w = webs(3, 3); check('Weaving: 2 or 3 cobwebs around', 2 <= len(w) <= 3, w)
    cmd('fill -4 %d -4 8 %d 8 minecraft:air' % (S, S + 4)); clean()
    cmd('summon minecraft:cow 5.0 %d 3.5 {%s}' % (S, TOUGH)); a = one('cow'); die('wind_charged')
    G.wait(40); b = one('cow')                     # its eyes are only 0.3 above the middle of the gust: it flies sideways
    check('Wind Charging: the gust throws who is near and does no damage', b['pos'][0] > a['pos'][0] + 1 and b['health'] == 1000, (a, b)); clean()
    for i in range(36): G.send('chat /summon minecraft:cow %d.5 %d %d.5 {NoAI:1b,%s}' % (i % 6 * 2 - 5, S, i // 6 * 2 + 3, TOUGH))
    G.wait(3); cmd('effect give @e[type=minecraft:cow] minecraft:infested 60')
    for _ in range(3): cmd('execute as @e[type=minecraft:cow] run damage @s 1', 1); G.wait(24)
    n = len(G.ents('silverfish')); check('Infestation: about a tenth of 108 blows let out 1 or 2 silverfish', 4 <= n <= 36, n); clean()
    cmd('gamemode survival'); cmd('effect give @s minecraft:oozing 60'); G.send('hurt 1000'); G.wait(4); v = G.ents('slime')
    check('a player who dies with Oozing leaves two slimes as well', len(v) == 2, (v, G.vit())); G.wait(20); check('once', len(G.ents('slime')) == 2, G.ents('slime'))
    cmd('kill @e[type=minecraft:slime]', 25); G.send('respawn'); G.ready(); G.wait(5); cmd('tp @s 0.5 %d 0.5' % S); clean()
    cmd('gamemode survival'); G.send('hurt 1000'); G.wait(10); check('and none in the next life', not G.ents('slime'), G.ents('slime')); G.send('respawn'); G.ready(); G.wait(5)

def attributes():
    def lifted(ticks=30): return max((G.wait(1), G.pos()[1])[1] for _ in range(ticks))
    def base(name, v): cmd('attribute @s minecraft:%s base set %g' % (name, v))
    def reset(name): cmd('attribute @s minecraft:%s base reset' % name)
    def own_charge(): give('wind_charge 4'); cmd('gamemode survival'); G.look(0, 90); G.wait(12); G.click(RIGHT); return lifted()
    base('explosion_knockback_resistance', 1); top = own_charge(); check('who resists the blast stays on the ground', top < S + .1, top)
    reset('explosion_knockback_resistance'); clean()
    for piece in ('boots', 'leggings'): worn('diamond_%s[enchantments={"minecraft:blast_protection":4}]' % piece); cmd('gamemode creative')
    G.tap(DIGITS[1]); cmd('item replace entity @s weapon.mainhand with minecraft:wind_charge 4'); cmd('gamemode survival'); G.look(0, 90); G.wait(12); G.click(RIGHT); top = lifted()
    check('nor does Blast Protection IV on two pieces let them fly', top < S + .1, top); clean()
    suit = 'equipment:{feet:{id:"minecraft:diamond_boots",count:1,components:{"minecraft:enchantments":{"minecraft:blast_protection":4}}},legs:{id:"minecraft:diamond_leggings",count:1,components:{"minecraft:enchantments":{"minecraft:blast_protection":4}}}}'
    cmd('summon minecraft:husk 5.0 %d 3.5 {Silent:1b,%s,%s}' % (S, TOUGH, suit)); cmd('summon minecraft:husk 2.0 %d 3.5 {Silent:1b,%s}' % (S, TOUGH)); cmd('summon minecraft:husk 3.5 %d 5.0 {Silent:1b,Tags:["firm"],%s}' % (S, TOUGH))
    cmd('attribute @e[tag=firm,limit=1] minecraft:explosion_knockback_resistance base set 1')
    a, b, c = sorted(e['id'] for e in G.ents('husk')); y = {a: 0, b: 0, c: 0}
    cmd('summon minecraft:zombie 3.5 %d 3.5 {NoAI:1b,Silent:1b}' % S, 3); cmd('effect give @e[type=minecraft:zombie] minecraft:wind_charged 60', 2); cmd('kill @e[type=minecraft:zombie]', 1)
    for _ in range(40):
        G.wait(1)
        for e in G.ents('husk'): y[e['id']] = max(y[e['id']], e['pos'][1])
    check('a husk in such armor stays down, one without it flies', y[a] < S + .1 and y[b] > S + .3, y); check('nor does one that /attribute made firm', y[c] < S + .1, y); clean()
    def hit():
        cmd('summon minecraft:cow 0.5 %d 2.5 {%s}' % (S, TOUGH), 25); z = one('cow')['pos']; G.aim(z[0], S + .8, z[2]); G.wait(20); G.click(LEFT); G.wait(12); e = one('cow')['pos']; clean()
        return ((e[0] - z[0]) ** 2 + (e[2] - z[2]) ** 2) ** .5
    near = hit(); base('attack_knockback', 5); far = hit(); reset('attack_knockback'); check('attack_knockback 5 sends a cow further', far > near + 1.5, (near, far))
    def burn():
        cmd('gamemode survival'); cmd('setblock 0 %d 0 minecraft:fire' % S, 30); cmd('setblock 0 %d 0 minecraft:air' % S, 3); h = G.vit()['health']; G.wait(70); h -= G.vit()['health']; clean(); return h
    lost = burn(); base('burning_time', 0); none = burn(); reset('burning_time'); check('burning_time 0: the fire goes out at once', lost > 0 and none == 0, (lost, none))
    # how long cows burn: a bare one, one with burning_time 0.25, one with Fire Protection IV (1 - 4 * 0.15)
    armor = 'equipment:{chest:{id:"minecraft:diamond_chestplate",count:1,components:{"minecraft:enchantments":{"minecraft:fire_protection":4}}}},'
    def cows(*xs):
        for x in xs: cmd('summon minecraft:cow %.1f %d 5.5 {NoAI:1b,%s%s}' % (x + .5, S, armor if x == 4 else '', TOUGH), 1)
        if 0 in xs: cmd('attribute @e[type=minecraft:cow,x=0.5,y=%d,z=5.5,distance=..1,limit=1] minecraft:burning_time base set 0.25' % S)
        G.wait(3)
    def burnt(ticks):                       # where a cow stands -> when it last lost health
        last, old = {}, {}
        for t in range(0, ticks + 30, 5):
            for e in G.ents('cow'):
                x = round(e['pos'][0] - .5)
                if old.get(x, e['health']) != e['health']: last[x] = t
                old[x] = e['health']
            G.wait(5)
        clean(); return last
    def among(last, full, xs=(-4, 0, 4)): return all(last.get(x, -99) in range(int(full * k) - 45, int(full * k) + 6) for x, k in ((-4, 1), (0, .25), (4, .4)) if x in xs)
    for b, full in ('fire', 160), ('lava', 300):
        cows(-4, 0, 4)
        for v in b, 'air':
            for x in -4, 0, 4: cmd('setblock %d %d 5 minecraft:%s' % (x, S, v), 0)
            G.wait(10 if v == b else 1)
        last = burnt(full); check('%s burns a mob for %d ticks, a quarter with burning_time 0.25, 0.4 with Fire Protection IV' % (b, full), among(last, full), last)
    cows(-4, 4)
    for x in -4, 4: cmd('summon minecraft:arrow %.1f %.1f 4.0 {Fire:2000s,Motion:[0.0,0.0,1.0]}' % (x + .5, S + .8), 0)
    last = burnt(100); check('a burning arrow: 100 ticks, 40 with Fire Protection IV', among(last, 100, (-4, 4)), last)
    cows(4); G.wait(3); cmd('tp @s 4.5 %d 3.0' % S); give('iron_sword[enchantments={"minecraft:fire_aspect":2}]'); G.aim(4.5, S + .8, 5.5); G.wait(15); G.click(LEFT)
    last = burnt(160); check('Fire Aspect II on Fire Protection IV: 64 of 160 ticks', last.get(4, 0) in range(20, 71), last); cmd('tp @s 0.5 %d 0.5' % S)
    G.look(0, 20); G.tap(96); G.wait(3); a = G.shot('camera4')[2]; base('camera_distance', 12); G.wait(3); b = G.shot('camera12')[2]; reset('camera_distance'); G.wait(3); c = G.shot('camera4b')[2]; G.tap(96); G.tap(96)
    d = [sum(x != y for x, y in zip(v[::97], a[::97])) for v in (b, c)]; check('camera_distance 12 looks from further away', d[0] > 4 * d[1] + 50, d)

def bane():
    give('iron_sword[enchantments={"minecraft:bane_of_arthropods":3}]'); cmd('summon minecraft:cave_spider 0.5 %d 2.5 {NoAI:1b,Health:1000f,attributes:[{id:"minecraft:max_health",base:1000.0d}]}' % S, 25)
    G.aim(0.5, S + .3, 2.5); G.wait(20); G.click(LEFT); e = one('cave_spider'); check('Bane III hits a spider for 13.5', e and abs(e['health'] - (1000 - 13.5)) < .01, e)
    return lambda: check('and slows it: Slowness IV', any(v['id'] == 'minecraft:slowness' and v.get('amplifier') == 3 and 0 < v['duration'] <= 60
                         for s in saved('cave_spider') for v in s.get('active_effects', [])), saved('cave_spider'))


G = Game(OUT, WORLD, '--seed', '42', '--creative', name='enchfx'); G.ready(); G.send('spawning 0')
G.send('tp 0.5 %d 0.5' % (Y + 12)); G.ready()
cmd('gamerule advance_time false'); cmd('time set noon'); cmd('difficulty normal'); cmd('gamerule natural_health_regeneration false')
cmd('fill -16 %d -16 15 %d 15 minecraft:stone' % (Y, Y)); G.wait(10); clean()
after = []
for part in (mending, thorns, stew, frost, impaling, smash, burst, breach, charge, horn, potions, attributes, bane):                 # bane last: its effect is read from the saved world
    if PARTS and part.__name__ not in PARTS: continue
    print(part.__name__); late = part()
    if late: after.append(late)
    if part is not bane: clean()
check('it quits cleanly', G.quit() == 0)
for late in after: late()
print('%d checks failed: %s' % (len(bad), bad) if bad else 'all passed'); sys.exit(bool(bad))
