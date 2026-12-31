"""Weather and the particles of other creatures in the real test build: one game, about a minute.
usage: e2e_weather.py OUTDIR     exit 0 when every check passed.  E2E_BIN=... picks the test build.

Seed 1234 has a straight border of snowy plains (west) and plains (east) at x -864, z 860 to 915, and a desert around
4900, -1428. The platforms float at y 150, where plains are still warm enough for rain.
What falls is looked for in the picture: straight up, two pictures three ticks apart differ only where something falls.
(Edges of clouds move too: up to some 700 pixels of 112,000. Rain moves 18,000, snow 6,700.)
Lightning sent by the weather comes to a chunk once in 100,000 ticks: 169 chunks for some 10,000 ticks give a dozen tries. Each
bolt is checked for the biome it came down in. Farmland asks the same function (FX_RAINAT) and tells for every place."""
STILL, FALLS = 1500, 4000
import os, shutil, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1])
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
bad, T0, B = [], time.time(), Blocks()
Y, S = 150, 151                                                 # the floor, and what stands on it
DRY = ('desert', 'savanna', 'savanna_plateau', 'eroded_badlands', 'snowy_plains', 'frozen_river')


def check(name, ok, seen=''):
    print('%5.1f %s  %s   %s' % (time.time() - T0, 'ok  ' if ok else 'FAIL', name, str(seen)[:200]), flush=True)
    if not ok: bad.append(name)
def cmd(line, n=1): G.send('chat /' + line); G.wait(n)
def at(x, y, z):
    s = G.state(x, y, z); return B.name(s), B.props(s)
def name(x, y, z): return at(x, y, z)[0]
def parts(): return G.num('parts')
def heard(word):
    G.log.flush(); return open(os.path.join(OUT, 'weather.log')).read().count('< heard minecraft:' + word)
def biome(x, y, z, *names):
    """Is the biome there one of these? Asked with /execute, answered by a block"""
    m = (int(X), Y - 6, int(Z)); cmd('setblock %d %d %d minecraft:stone' % m)
    for n in names: cmd('execute if biome %d %d %d minecraft:%s run setblock %d %d %d minecraft:glass' % ((x, y, z, n) + m))
    return name(*m) == 'glass'
def falling(tag, x, z):
    """Pixels of the upper middle that change in three ticks, looking straight up"""
    cmd('tp @s %.1f %d %.1f 0 -90' % (x + .5, S, z + .5), 3)
    a = G.shot(tag + '_up1')[2]; G.wait(3); b = G.shot(tag + '_up2')[2]
    n = 0
    for y in range(0, 200):
        i, j = (y * 960 + 200) * 4, (y * 960 + 760) * 4
        if a[i:j] != b[i:j]: n += sum(abs(a[k] - b[k]) + abs(a[k + 1] - b[k + 1]) + abs(a[k + 2] - b[k + 2]) > 24 for k in range(i, j, 4))
    return n
def bolts(limit, want):
    """Waits for lightning of the weather: where it came down, and how many of those places have no rain"""
    seen, wrong = {}, []
    for n in range(0, limit, 2):
        G.wait(2)
        for e in G.ents('lightning_bolt'):
            if e['id'] not in seen:
                seen[e['id']] = p = tuple(math.floor(v) for v in e['pos'])
                if biome(*p, *DRY): wrong.append(p)
        if len(seen) >= want: break
    return n + 2, seen, wrong
def platform(x, z, top):
    global X, Z
    X, Z = x, z
    G.send('tp %.1f %d %.1f' % (x + .5, S + 3, z + .5)); G.send('fly 1'); G.ready()
    cmd('fill %d %d %d %d %d %d minecraft:stone' % (x - 20, Y - 4, z - 12, x + 20, Y - 1, z + 20))
    cmd('fill %d %d %d %d %d %d minecraft:%s' % (x - 20, Y, z - 12, x + 20, Y, z + 20, top)); G.send('fly 0'); G.wait(8)
def bed(x, z):
    """What rain and snow change: a cauldron, farmland, water. With a roof over the same things four blocks on"""
    for r in (0, 5):
        cmd('setblock %d %d %d minecraft:cauldron' % (x, S, z + r))
        cmd('setblock %d %d %d minecraft:farmland[moisture=1]' % (x + 2, Y, z + r))
        cmd('setblock %d %d %d minecraft:water' % (x + 8, Y, z + r))        # farmland drinks from four blocks away
    cmd('fill %d %d %d %d %d %d minecraft:stone' % (x - 1, S + 3, z + 4, x + 9, S + 3, z + 6))
def seen(x, z, r=0): return [at(x, S, z + r), at(x + 2, Y, z + r), at(x + 8, Y, z + r), at(x - 1, S, z + r)]
GONE = ('dirt', 'grass_block')                                   # dry farmland, and what grows over it
def calm(limit=300):
    """Waits until the last particle is gone"""
    for _ in range(limit):
        if parts() == 0: break
        G.wait(1)
    return parts()
def quick(ticks): cmd('gamerule random_tick_speed 1000'); G.wait(ticks); cmd('gamerule random_tick_speed 3')


G = Game(OUT, os.path.join(OUT, 'world'), '--seed', '1234', '--creative', '--radius', '6', name='weather')
try:
    G.ready(); G.send('spawning 0'); G.send('sounds')
    cmd('gamerule advance_time false'); cmd('time set noon'); cmd('weather clear')

    # ---- the border of snow and rain
    platform(-864, 888, 'grass_block')
    check('snowy plains on one side, plains on the other', biome(-876, Y, 888, 'snowy_plains') and biome(-852, Y, 888, 'plains'))
    cold, warm = (-880, 892), (-856, 892)
    bed(*cold); bed(*warm)
    n0 = falling('fair', -854, 886); calm(); r0 = heard('weather.rain'); p0 = parts()
    check('fair weather: nothing falls, no sound, no particles', n0 < STILL and r0 == 0 and p0 == 0, (n0, r0, p0))
    cmd('weather rain 100000t', 125)
    up = falling('rain', -854, 886); G.wait(20); r1, p1 = heard('weather.rain'), parts()
    check('rain falls', up > FALLS, (n0, up)); check('it is heard', r1 > 0, r1); check('it splashes', p1 > 10, p1)
    cmd('tp @s -863.5 %d 884.5 0 5' % S, 3); G.shot('border')
    up = falling('snow', -876, 884); check('snow falls', up > FALLS, up)
    cmd('tp @s -882.5 %d 884.5' % S, 15); r1 = heard('weather.rain'); G.wait(60)    # rain is heard from 10 blocks away
    check('and is silent', heard('weather.rain') == r1, (r1, heard('weather.rain')))
    cmd('fill -860 %d 880 -850 %d 890 minecraft:stone' % (S + 3, S + 3), 4)
    n = falling('roof', -855, 885); check('dry under a roof', n == 0, n)
    cmd('fill -860 %d 880 -850 %d 890 minecraft:air' % (S + 3, S + 3))
    quick(800)
    for _ in range(8):                                          # one rain in twenty that hits a cauldron stays in it, one snow in ten
        if seen(*warm)[0][0] != 'cauldron' and seen(*cold)[0][0] != 'cauldron': break
        quick(400)
    c, f, w, g = seen(*warm)
    check('rain fills a cauldron with water', c[0] == 'water_cauldron', c); check('wets farmland', f == ('farmland', {'moisture': '7'}), f)
    check('leaves water and ground alone', w[0] == 'water' and g[0] == 'air', (w, g))
    c, f, w, g = seen(*cold)
    check('snow fills a cauldron with powder snow', c[0] == 'powder_snow_cauldron', c); check('lies down', g[0] == 'snow', g)
    check('water freezes', w[0] == 'ice', w); check('snow does not wet farmland, nor may lightning strike', f[0] in GONE, f)
    for side in (cold, warm):
        c, f, w, g = seen(*side, 5)
        check('none of it under a roof', f[0] in GONE and (c[0], w[0], g[0]) == ('cauldron', 'water', 'air'), (c, f, w, g))
    cmd('tp @s -863.5 %d 882.5 0 25' % S, 3); G.shot('after')

    # ---- thunder
    cmd('gamerule spawn_mobs false'); G.send('spawning 1')       # lightning is drawn in the tick that spawns
    cmd('weather thunder 100000t', 110); t = time.time()
    n, at_, wrong = bolts(20000, 8)
    check('lightning comes down where it rains, never in the snow', len(at_) >= 8 and not wrong, '%d bolts in %d ticks, %.1f s: %s' % (len(at_), n, time.time() - t, list(at_.values())))

    # ---- it ends
    cmd('weather clear', 130); G.wait(10); r1 = heard('weather.rain')
    n = falling('clear', -854, 886); G.wait(30)
    check('it stops', n < STILL and heard('weather.rain') == r1, (n, r1, heard('weather.rain')))
    check('the snow stays', seen(*cold)[3][0] == 'snow', seen(*cold)[3])

    # ---- creatures: on the grass of the plains, nothing else gives off particles there. Water does (specks), so it goes
    G.send('spawning 0'); cmd('fill %d %d %d %d %d %d minecraft:stone replace minecraft:water' % (X - 20, Y - 4, Z - 12, X + 20, Y, Z + 20))
    def still():
        cmd('kill @e[type=!player]', 25); cmd('kill @e[type=!player]', 25); n = calm()
        if n: check('nothing left over', False, n)
        return n
    def most(ticks, what=lambda: True):
        """The most particles seen while something holds"""
        m = 0
        for _ in range(ticks):
            G.wait(1)
            if what(): m = max(m, parts())
        return m
    cmd('tp @s -855.5 %d 880.5 0 20' % S, 3); n = still(); check('no particles now', n == 0, n)
    cmd('summon minecraft:pig -855.5 %d 884.5 {NoAI:1b}' % S); n = most(20); check('a pig alone has none', n == 0, n)
    cmd('effect give @e[type=pig] minecraft:strength 60 0 true'); n = most(20); check('nor with a hidden effect', n == 0, n)
    a = G.shot('pig')[2]
    cmd('effect clear @e[type=pig]'); cmd('effect give @e[type=pig] minecraft:strength 60'); n = most(50); b = G.shot('swirl')[2]
    gold = [sum(p[i] > 150 and p[i + 1] > 110 and p[i + 2] < 60 for i in range(0, 300 * 960 * 4, 4)) for p in (a, b)]
    check('strength swirls around it in its gold', n > 0 and gold[1] > gold[0] + 20, (n, gold)); still()

    def moving(kind):
        last = [None]
        def f():
            e = G.ents(kind); p = e[0]['pos'] if e else None
            r = bool(p and last[0] and math.hypot(p[0] - last[0][0], p[2] - last[0][2]) > 0.02); last[0] = p; return r
        return f
    cmd('summon minecraft:iron_golem -855.5 %d 884.5 {NoAI:1b}' % S); n = most(20); check('an iron golem that stands makes no dust', n == 0, n); still()
    cmd('summon minecraft:husk -850.5 %d 884.5 {NoAI:1b,Silent:1b}' % S); cmd('summon minecraft:iron_golem -858.5 %d 884.5' % S)
    n = most(60, moving('iron_golem')); G.shot('golem'); check('one that walks does', n > 0, n); still()
    cmd('summon minecraft:rabbit -855.5 %d 885.5 {NoAI:1b,Silent:1b}' % S); cmd('effect give @e[type=rabbit] minecraft:resistance infinite 4 true')
    n, went = 0, []
    for _ in range(6):                                          # it picks its prey by chance, and rushes the last four blocks
        cmd('summon minecraft:cat -855.5 %d 889.2' % S); n = most(100, moving('cat')); went.append([(e['pos'], e['rest'][:2]) for e in G.ents('cat')])
        if n: break
        cmd('kill @e[type=cat]', 25); calm()
    G.shot('cat'); check('dust behind a cat that rushes at a rabbit', n > 0, (n, went)); still()

    def pool(what):
        cmd('fill -856 %d 884 -853 %d 895 minecraft:%s' % (Y - 2, Y, what), 60 if what == 'water' else 1)
    def mean(ticks):
        n = 0
        for _ in range(ticks): G.wait(1); n += parts()
        return n / ticks
    pool('water'); n0 = mean(40); m0 = most(20)
    cmd('summon minecraft:glow_squid -854.5 %d 887.5' % (Y - 1), 20); n = mean(40); check('a glow squid glows', n > n0 + 6, (n0, n))
    cmd('tp @s -854.5 %d 882.5 0 45' % S, 2); G.shot('squid'); n = parts()
    cmd('damage @e[type=minecraft:glow_squid,limit=1] 1 minecraft:player_attack by @s'); m = most(4); check('and squirts ink when hurt', m >= n + 20, (n, m)); G.shot('ink')
    cmd('kill @e[type=!player]', 100); n = most(20)
    cmd('summon minecraft:dolphin -854.5 %d 885.5 {Motion:[0.0,0.0,1.2]}' % (Y - 1), 0); way = []
    for _ in range(8): G.wait(1); way.append((parts(), [round(e['pos'][2], 2) for e in G.ents('dolphin')]))
    G.shot('dolphin'); check('a fast dolphin leaves a trail', max(w[0] for w in way) >= n + 8, (n, way))
    pool('dirt'); still()

    # ---- what other modules give off: one look at each (pictures), and that there is something
    def show(tag, ticks, want=1, first=None, eye=None):
        """Watches for some ticks (eye: looks at that creature), takes a picture at the most particles so far"""
        m = 0
        for _ in range(ticks):
            G.wait(1); n = parts(); e = G.ents(eye) if eye else None
            if e: G.aim(*e[0]['pos'])
            if n >= max(want, m * 1.3): G.shot(tag)
            m = max(m, n)
        check(first or tag, m >= want, m); return m
    here = (-854.5, S, 904.5); spot = '%.1f %d %.1f' % here
    cmd('tp @s -854.5 %d 900.5 0 15' % S, 3); still()
    cmd('summon minecraft:breeze %s {NoAI:1b}' % spot); n = show('breeze', 20, first='crumbs under a breeze that stands'); check('few', n < 60, n); still()
    cmd('summon minecraft:iron_golem -846.5 %d 904.5 {NoAI:1b}' % S); cmd('effect give @e[type=iron_golem] minecraft:resistance infinite 4 true')
    cmd('summon minecraft:breeze -862.5 %d 904.5' % S); show('breeze_runs', 300, 70, 'many when it slides', 'breeze')
    for _ in range(300):                                        # it leaps: a picture of the first ticks
        e = G.ents('breeze')
        if e and S + .1 < e[0]['pos'][1] < S + 2: G.aim(*e[0]['pos']); G.wait(1); G.shot('breeze_jump'); break
        G.wait(1)
    check('a breeze leaps', os.path.exists(os.path.join(OUT, 'breeze_jump.png'))); still()
    cmd('item replace entity @s weapon.mainhand with minecraft:ender_eye 8'); cmd('tp @s -854.5 %d 900.5 0 -50' % S, 3)
    G.click(RIGHT); G.wait(3); e = G.ents('eye_of_ender'); check('an eye flies', len(e) == 1, e); show('eye', 30, 6, 'portal sparks behind it', 'eye_of_ender'); still()
    pool('water'); cmd('tp @s -854.5 %d 887.5 0 -50' % (Y - 2), 3); n = most(40); G.click(RIGHT); m = most(5); G.shot('eye_water'); check('bubbles behind it in water', m >= n + 6, (n, m)); pool('dirt'); still()
    cmd('item replace entity @s weapon.mainhand with minecraft:air'); cmd('tp @s -854.5 %d 900.5 0 15' % S, 3); still()

    cmd('summon minecraft:evoker_fangs %s' % spot); show('fangs', 24, 12, 'crits of the fangs'); still()
    cmd('summon minecraft:ravager %s {StunTick:40}' % spot); show('ravager', 40, 1, 'a stunned ravager')
    show('roar', 25, 10, 'and its roar'); still()
    for who in ('evoker', 'illusioner'):
        cmd('summon minecraft:iron_golem -850.5 %d 905.5 {NoAI:1b}' % S); cmd('effect give @e[type=iron_golem] minecraft:resistance infinite 4 true')
        cmd('summon minecraft:%s %s' % (who, spot)); show(who, 200, 2, 'spells of the ' + who)
        if who == 'illusioner':
            cmd('damage @e[type=minecraft:illusioner,limit=1] 1 minecraft:player_attack by @s'); show('images', 20, 16, 'clouds when its images jump')
        still()
    for i in range(40): G.send('chat /summon minecraft:witch %.1f %d %.1f {Silent:1b}' % (-859.5 + i % 10, S, 902.5 + i // 10))
    cmd('tp @s -854.5 %d 896.5 0 5' % S, 3); m = 0
    for _ in range(600):                                        # each once in 1,333 ticks
        G.wait(1); m = max(m, parts())
        if m >= 10: G.shot('witch'); break
    check('magic over the hat of a witch', m >= 10, m); still()
    cmd('tp @s -854.5 %d 900.5 0 15' % S, 3); cmd('setblock -854 %d 903 minecraft:bell' % S); cmd('summon minecraft:pillager -852.5 %d 905.5 {NoAI:1b,Silent:1b}' % S)
    G.aim(-853.5, S + .5, 903.5); G.wait(1); G.click(RIGHT); show('bell', 110, 1, 'a bell shows where raiders are')
    cmd('setblock -854 %d 903 minecraft:air' % S); still()
    cmd('tp @s -854.5 %d 900.5 0 15' % S, 3); cmd('setblock -854 %d 904 minecraft:sculk_sensor' % S, 50); cmd('summon minecraft:pig -849.5 %d 904.5' % (S + 4)); show('vibration', 120, 1, 'a vibration on its way')
    cmd('setblock -854 %d 904 minecraft:air' % S); still()
    cmd('setblock -854 %d 904 minecraft:sculk_catalyst' % Y); cmd('summon minecraft:cow %s' % spot, 5); cmd('kill @e[type=cow]'); show('catalyst', 30, 1, 'a soul leaves the catalyst')
    cmd('setblock -854 %d 904 minecraft:grass_block' % Y); still()

    cmd('tp @s -854.5 %d 900.5 0 15' % S, 3); cmd('summon minecraft:warden %s {Silent:1b}' % spot)
    show('warden_digs', 1500, 100, 'dust where a warden digs itself in, a minute later'); still()
    cmd('fill -855 %d 905 -854 %d 906 minecraft:stone' % (S, S + 5)); cmd('summon minecraft:iron_golem -854.0 %d 906.0 {NoAI:1b}' % (S + 6))
    cmd('effect give @e[type=iron_golem] minecraft:resistance infinite 4 true'); cmd('summon minecraft:warden -850.5 %d 903.5 {Silent:1b}' % S, 5)
    cmd('damage @e[type=minecraft:warden,limit=1] 1 minecraft:mob_attack by @e[type=minecraft:iron_golem,limit=1]')
    show('boom', 500, 8, 'the boom of a warden that cannot get there', 'warden')
    cmd('fill -855 %d 905 -854 %d 906 minecraft:air' % (S, S + 5)); still()

    # ---- the desert
    platform(4900, -1428, 'sand'); check('a desert', biome(4900, Y, -1428, 'desert'))
    here = (4902, -1424); bed(*here); cmd('weather rain 100000t', 125); r1 = heard('weather.rain')
    n = falling('desert', 4890, -1432); G.wait(40); check('nothing falls in a desert, nothing is heard', n < STILL and heard('weather.rain') == r1, n)
    quick(400); c, f, w, g = seen(*here)
    check('all stays dry, and no lightning may strike', f[0] in GONE and (c[0], w[0], g[0]) == ('cauldron', 'water', 'air'), (c, f, w, g))
    G.send('spawning 1'); cmd('weather thunder 100000t', 110); n, at_, wrong = bolts(4000, 99)
    check('no bolt of the weather in a desert', not wrong, '%d bolts in %d ticks: %s' % (len(at_), n, list(at_.values())))
    cmd('weather clear'); check('it quits cleanly', G.quit() == 0)
except Dead as e:
    check('the game lives', False, e)
finally:
    G.kill()
    shutil.rmtree(os.path.join(OUT, 'world'), ignore_errors=True)
print('%d checks failed: %s' % (len(bad), bad) if bad else 'all passed', '%.0f s' % (time.time() - T0))
if not bad:                                                     # the pictures of creatures stay, to be looked at
    for f in os.listdir(OUT):
        if f.endswith(('_up1.png', '_up2.png', '.log', '.err', '.pipe')): os.remove(os.path.join(OUT, f))
sys.exit(bool(bad))
