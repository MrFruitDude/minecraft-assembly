"""Land animals in the real test build: a walled meadow in the air, with the clicks and commands of a player.
usage: E2E_BIN=<copy of the test build> e2e_animal_land.py OUTDIR [PART..]     exit 0 when every check passed
A part is a function below without arguments, or the first letters of several: fox = fox1, fox2, .. Several parts
run in a game each, JOBS of them (1) side by side."""
import glob, gzip, json, os, re, shutil, struct, subprocess, sys, zlib
from concurrent.futures import ThreadPoolExecutor
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1])
bad = []
ALL = re.findall(r'^def ([a-z_]+\d+)\(\)', open(__file__).read(), re.M)
PARTS = [n for n in ALL if any(n.startswith(a) for a in sys.argv[2:] or [''])]
if len(PARTS) > 1:
    def one(n):
        r = subprocess.run([sys.executable, __file__, os.path.join(OUT, n), n], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        print(r.stdout, end='', flush=True)
        return r.returncode
    with ThreadPoolExecutor(int(os.environ.get('JOBS', 1))) as x: sys.exit(1 if any(x.map(one, PARTS)) else 0)
Y = 150                                 # the meadow's grass; everything stands on Y + 1
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
WORLD = os.path.join(OUT, 'world')
def start(): return Game(OUT, WORLD, '--seed', '42', '--creative', name='animals')
G = start()
BLK = Blocks()


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok:
        bad.append(name)


def cmd(line): G.send('chat /' + line.strip())
def ents(kind): return [e for e in G.ents(kind) if e['pos'][1] > Y - 8]
def near(a, b, d): return abs(a - b) <= d
def hold(item, n=1): cmd('clear'); cmd('give @s minecraft:%s %d' % (item, n)); G.tap(DIGITS[0]); G.wait(2)
def left(): return [(i.replace('minecraft:', ''), n) for i, n, _ in G.inv().values()]
def summon(kind, x, z, tags='', y=Y + 1): cmd('summon minecraft:%s %s %s %s %s' % (kind, x, y, z, tags)); G.wait(1)
def block(x, y, z, b): cmd('setblock %d %d %d minecraft:%s' % (x, y, z, b))


def until(ok, limit=400, step=5):
    """Lets the game run until ok() answers with something true; that, or None"""
    for _ in range(0, limit, step):
        r = ok()
        if r: return r
        G.wait(step)
    return ok() or None


def click(kind, wait=2, n=0, up=.4, button=RIGHT, done=None, tries=12):
    """A click at the middle of the n-th of a kind, from two blocks away; again until done() is true"""
    for _ in range(tries if done else 1):
        e = ents(kind)
        if len(e) <= n: return False
        p = e[n]['pos']; G.send('tp %f %f %f' % (p[0], Y + 1, max(1.5, p[2] - 2))); G.wait(1)
        e = ents(kind)
        if len(e) <= n: return False
        p = e[n]['pos']; G.aim(p[0], p[1] + up, p[2]); G.click(button); G.wait(wait)
        if done and done(): return True
    return not done


def fresh(mode='creative', time='noon', ground='grass_block'):
    if G.screen(): G.tap(ESC); G.wait(2)
    G.input(0)
    cmd('gamemode creative'); cmd('time set ' + time); cmd('gamerule spawn_mobs false'); G.send('fly 1')
    G.send('tp 8.5 %d 3.5' % (Y + 9)); G.ready()
    cmd('kill @e[type=!player]'); G.wait(24); cmd('kill @e[type=!player]')
    cmd('fill 0 %d 0 24 %d 24 minecraft:air' % (Y + 1, Y + 8))
    cmd('fill 0 %d 0 24 %d 24 minecraft:%s' % (Y, Y, ground))
    for a in ('0 %d 0 24 %d 0', '0 %d 24 24 %d 24', '0 %d 0 0 %d 24', '24 %d 0 24 %d 24'):
        cmd('fill ' + a % (Y + 1, Y + 4) + ' minecraft:glass')
    cmd('fill 0 %d 0 24 %d 24 minecraft:glass' % (Y + 5, Y + 5))
    cmd('clear'); G.send('fly 0'); G.send('tp 8.5 %d 3.5' % (Y + 1)); G.wait(5); G.look(0, 10)
    cmd('gamemode ' + mode); G.wait(3); MODE[0] = mode
MODE = ['creative']


def plain(v):
    t, c = v
    return {k: plain(e) for k, e in c.items()} if t == 'C' else [plain(e) for e in c] if t == 'L' else c


def saved(kind):
    """What the region files hold of a kind, after a save. NBT without its type letters"""
    r = []
    for f in glob.glob(os.path.join(WORLD, '**', 'entities', '*.mca'), recursive=True):
        d = open(f, 'rb').read()
        for i in range(1024):
            at = struct.unpack_from('>I', d, i * 4)[0]
            if not at: continue
            n, z = struct.unpack_from('>IB', d, (at >> 8) * 4096)
            b = d[(at >> 8) * 4096 + 5:(at >> 8) * 4096 + 4 + n]
            for e in plain(('C', nbtfile.read(zlib.decompress(b) if z == 2 else b)))['Entities']:
                if e['id'] == 'minecraft:' + kind and e['Pos'][1] > Y - 8: r.append(e)
    return r


def me():
    """The player as the world's file has it, without ending the game"""
    G.send('save'); G.wait(20); G.ready()
    fs = glob.glob(os.path.join(WORLD, 'players', 'data', '*.dat')) + glob.glob(os.path.join(WORLD, 'playerdata', '*.dat')) + [os.path.join(WORLD, 'level.dat')]
    t = plain(('C', nbtfile.read(gzip.open(fs[0]).read()))); t = t.get('Data', t)
    return t.get('Player', t)
def mine(): return 'Owner:[I;%d,%d,%d,%d]' % tuple(me()['UUID'])


def stored(kind):
    """The same without ending the game"""
    G.send('save'); G.wait(20); G.ready()
    return saved(kind)
def mouth(e): return e.get('equipment', {}).get('mainhand', {}).get('id', '')[10:]


def again():
    """Ends the game, which saves it, and starts it on the same world"""
    global G
    code = G.quit(); check('the game saved and ended', code == 0, code)
    G = start(); G.ready(); G.wait(10); cmd('gamemode ' + MODE[0]); G.wait(3)      # start() asks for creative


def bee1():
    print('-- bee: flies, pollinates')
    fresh()
    for x in range(6, 11): block(x, Y + 1, 12, 'dandelion')
    summon('bee', 8.5, 10.5)
    y = [ents('bee')[0]['pos'][1] for _ in range(20) if G.wait(5) or True]
    check('flies', max(y) > Y + 1.5, y)
    G.look(0, 0); G.shot('bee')
    G.wait(600)
    G.shot('bee_later')
    p = ents('bee')
    check('is still there, inside the walls', len(p) == 1 and 0 < p[0]['pos'][0] < 25 and 0 < p[0]['pos'][2] < 25, p)


def bee2():
    print('-- bee: breeding with flowers')
    fresh('survival')
    summon('bee', 7.5, 6.5, '{NoGravity:1b}'); summon('bee', 9.5, 6.5)
    hold('dandelion', 8)
    n = until(lambda: len([e for e in ents('bee') if math.dist(e['pos'], G.pos()) < 4]) == 2, 300)
    check('come to the flower in the hand', n, ents('bee'))
    n = lambda: sum(k for _, k in left())
    for i in (0, 1): click('bee', n=i, up=.3, done=lambda: n() == 7 - i)
    check('each takes one', n() == 6, left())
    check('a third bee is born', until(lambda: len(ents('bee')) == 3, 300), ents('bee'))


def bee3():
    print('-- bee: anger and the sting')
    fresh('survival')
    summon('bee', 8.5, 6.5)
    h = G.vit()['health']
    G.wait(5)
    check('was hit', click('bee', up=.3, button=LEFT, done=lambda: ents('bee')[0]['health'] < 10), ents('bee')); G.shot('bee_angry')
    check('stings the player', until(lambda: G.vit()['health'] < h, 300), G.vit())
    check('keeps its hands off after it', until(lambda: len(ents('bee')) == 0, 1300, 20), ents('bee'))


def bee4():
    print('-- bee: saved and read')
    fresh()
    summon('bee', 8.5, 8.5, '{HasNectar:1b,HasStung:1b,CropsGrownSincePollination:3,TicksSincePollination:77,'
           'CannotEnterHiveTicks:55,flower_pos:[I;3,%d,3],hive_pos:[I;4,%d,4],Age:-5000,NoAI:1b}' % (Y, Y))
    G.wait(3); again()
    s = saved('bee')
    check('one bee in the files', len(s) == 1, s)
    if s:
        s = s[0]
        check('with its own fields', (s.get('HasNectar'), s.get('HasStung'), s.get('CropsGrownSincePollination')) == (1, 1, 3), s)
        check('its places', (s.get('flower_pos'), s.get('hive_pos')) == ([3, Y, 3], [4, Y, 4]), s)
    check('it is in the game again', len(ents('bee')) == 1, ents('bee'))


def bee5():
    print('-- bee: into the hive and out again')
    fresh('creative', 'day')
    block(12, Y + 1, 14, 'beehive[facing=north]'); empty = G.state(12, Y + 1, 14)
    summon('bee', 9.5, 9.5, '{HasNectar:1b}'); summon('bee', 14.5, 9.5, '{HasNectar:1b}')
    G.look(-20, 0); G.wait(20); G.shot('bee_hive')
    check('both go in with their nectar', until(lambda: not ents('bee'), 1500, 10), ents('bee'))
    check('they come out after two minutes', until(lambda: len(ents('bee')) == 2, 3200, 20), ents('bee'))
    G.shot('bee_out')
    check('the hive holds more honey', G.state(12, Y + 1, 14) != empty, empty)
    cmd('time set night')
    check('at night they go in without', until(lambda: not ents('bee'), 2500, 10), ents('bee'))
    G.wait(700); check('and stay', not ents('bee'), ents('bee'))
    again(); check('are not lost by a restart', not ents('bee'), ents('bee'))
    cmd('time set day')
    check('and come out in the morning', until(lambda: len(ents('bee')) == 2, 1500, 20), ents('bee'))


def advanced(name):
    """Is this advancement done, from the world's file"""
    G.send('save'); G.screen(); f = glob.glob(os.path.join(WORLD, 'players', 'advancements', '*.json'))
    return len(f) == 1 and json.load(open(f[0])).get('minecraft:' + name, {}).get('done', False)


def genes(e): return e.get('MainGene'), e.get('HiddenGene')


def panda1():
    print('-- panda: sits down to eat, its genes')
    fresh()
    summon('panda', 8.5, 12.5, '{MainGene:"lazy",HiddenGene:"normal",CanPickUpLoot:1b}'); G.wait(10); summon('item', 10.5, 14.5, '{Item:{id:"minecraft:bamboo",count:5}}')
    check('takes all the bamboo', until(lambda: [mouth(e) for e in stored('panda')] == ['bamboo'], 600, 20), stored('panda'))
    check('nothing is left on the ground', not stored('item'), stored('item'))
    p = ents('panda')[0]['pos']; G.send('tp %f %d %f' % (p[0], Y + 1, p[2] - 4)); G.look(0, 15)
    G.wait(60); G.shot('panda_eats')
    check('has eaten or dropped it in the end', until(lambda: [mouth(e) for e in stored('panda')] == [''], 6000, 40), stored('panda'))
    summon('panda', 12.5, 12.5, '{MainGene:"weak",HiddenGene:"weak"}')
    check('a weak one has 10 health', sorted(e['health'] for e in ents('panda')) == [10, 20], ents('panda'))
    for i in range(4):      # food that is there before the panda: its first tick must not send it for it, it would find no way and stay
        fresh(); cmd('summon item 10.5 %d 14.5 {Item:{id:"minecraft:bamboo",count:5}}' % (Y + 1)); G.wait(12); summon('panda', 8.5, 12.5, '{MainGene:"lazy",HiddenGene:"lazy",CanPickUpLoot:1b}')
        a = ents('panda')[0]['pos']; G.wait(80); b = ents('panda')[0]['pos']; check('goes for food that lay there first, %d' % i, not ents('item') or abs(a[0] - b[0]) > .3, (a, b, ents('item')))


def panda2():
    print('-- panda: breeding needs bamboo')
    fresh('survival')
    summon('panda', 7.5, 6.5, '{MainGene:"brown",HiddenGene:"brown"}'); summon('panda', 10.5, 6.5, '{MainGene:"brown",HiddenGene:"brown"}')
    hold('bamboo', 8)
    n = lambda: sum(k for _, k in left())
    for i in (0, 1): click('panda', n=i, up=.6, done=lambda: n() == 7 - i, tries=40)
    check('each takes one', n() == 6, left())
    G.wait(120); check('no young without bamboo about', len(ents('panda')) == 2, ents('panda'))
    G.shot('panda_sad')
    for x in (6, 8, 10): block(x, Y, 10, 'dirt'); block(x, Y + 1, 10, 'bamboo')
    check('a cub is born', until(lambda: len(ents('panda')) == 3, 600), ents('panda')); G.shot('panda_cub')
    s = [e for e in stored('panda') if e['Age'] < 0]
    check('with a gene of each', len(s) == 1 and genes(s[0]) != ('normal', 'normal'), s)


def panda3():
    print('-- panda: rolls, hits back once, gets up, saving')
    fresh()
    summon('panda', 12.5, 12.5, '{MainGene:"playful",HiddenGene:"playful"}')
    high = 0
    for i in range(1200):
        G.wait(1); p = ents('panda')[0]['pos']
        if p[1] > Y + 1.2 and high < Y + 1.2: G.send('tp %f %d %f' % (p[0], Y + 1, p[2] - 4)); G.look(0, 10); G.wait(2); G.shot('panda_rolls')
        high = max(high, p[1])
        if high > Y + 1.2 and i > 40: break
    check('a playful one rolls', high > Y + 1.2, high)
    fresh('survival')
    summon('panda', 8.5, 6.5, '{MainGene:"aggressive",HiddenGene:"normal"}')
    h = G.vit()['health']
    check('was hit', click('panda', up=.6, button=LEFT, done=lambda: ents('panda')[0]['health'] < 20), ents('panda'))
    check('an aggressive one bites', until(lambda: G.vit()['health'] < h, 400), G.vit())
    fresh()
    summon('panda', 8.5, 8.5, '{MainGene:"worried",HiddenGene:"weak",NoAI:1b,Age:-3000}')
    G.wait(3); again()
    s = saved('panda')
    check('one panda in the files with its genes', [genes(e) for e in s] == [('worried', 'weak')], s)


def fox1():
    print('-- fox: picks things up, eats')
    fresh()
    summon('fox', 8.5, 12.5, '{CanPickUpLoot:1b}'); summon('item', 10.5, 14.5, '{Item:{id:"minecraft:sweet_berries",count:3}}')
    check('takes one of three berries', until(lambda: [mouth(e) for e in stored('fox')] == ['sweet_berries'], 400, 20), stored('fox'))
    check('two are left on the ground', [e['Item']['count'] for e in stored('item')] == [2], stored('item'))
    G.look(0, 10); G.shot('fox')
    cmd('kill @e[type=item]')
    check('eats it after 30 seconds', until(lambda: [mouth(e) for e in stored('fox')] == [''], 1200, 40), stored('fox'))


def fox2():
    print('-- fox: berry bush')
    fresh()
    block(12, Y + 1, 12, 'sweet_berry_bush[age=3]'); full = G.state(12, Y + 1, 12)
    summon('fox', 8.5, 12.5, '{CanPickUpLoot:1b}')
    check('picks the berries', until(lambda: G.state(12, Y + 1, 12) != full, 3000, 20))
    G.wait(20)
    check('has one in its mouth', [mouth(e) for e in stored('fox')] == ['sweet_berries'], stored('fox'))
    check('the others drop', sum(e['Item']['count'] for e in stored('item')) in (1, 2, 3, 4), stored('item'))


def fox3():
    print('-- fox: hunting')
    fresh('creative', 'night')
    summon('fox', 4.5, 4.5); summon('chicken', 18.5, 18.5, '{NoAI:1b}')
    check('targets the chicken', until(lambda: ents('fox')[0]['rest'][1] == '1', 400), ents('fox'))
    high = Y; G.send('fly 1'); G.send('tp 14.5 %d 18.5' % (Y + 1)); G.look(-90, 10)
    for i in range(500):
        G.wait(1)
        f = ents('fox')
        if not ents('chicken'): break
        if f[0]['pos'][1] > Y + 1.8 and high < Y + 1.8: G.shot('fox_pounce')
        high = max(high, f[0]['pos'][1])
    check('jumps at it', high > Y + 1.8, high)
    check('kills it', until(lambda: not ents('chicken'), 1200, 20), ents('chicken'))


def fox4():
    print('-- fox: sleeps in the shade by day')
    fresh('creative', 'day')
    cmd('fill 0 %d 0 24 %d 24 minecraft:stone' % (Y + 5, Y + 5))
    summon('fox', 12.5, 12.5)
    check('falls asleep', until(lambda: [e['Sleeping'] for e in stored('fox')] == [1], 1200, 40), stored('fox'))
    p = ents('fox')[0]['pos']; G.send('tp %f %d %f' % (p[0], Y + 1, p[2] - 2)); G.look(0, 30); G.wait(5); G.shot('fox_sleeps')
    cmd('gamemode survival')
    check('a player wakes it', until(lambda: [e['Sleeping'] for e in stored('fox')] == [0], 200, 20), stored('fox'))
    p = ents('fox')[0]['pos']; far = lambda: math.dist(ents('fox')[0]['pos'], G.pos())
    check('and it runs away', until(lambda: far() > 8, 300), (far(), ents('fox')))


def fox5():
    print('-- fox: breeding, trust')
    fresh('survival')
    G.input(SNEAK)
    summon('fox', 7.5, 6.5, '{Type:"snow",NoAI:0b}'); summon('fox', 9.5, 6.5, '{Type:"snow"}')
    hold('sweet_berries', 8)
    n = lambda: sum(k for _, k in left())
    for i in (0, 1): click('fox', n=i, up=.3, done=lambda: n() == 7 - i, tries=40)
    check('each takes one', n() == 6, left())
    check('a kit is born', until(lambda: len(ents('fox')) == 3, 400), ents('fox')); G.shot('fox_kit')
    s = [e for e in stored('fox') if e['Age'] < 0]
    check('it is white and trusts the player', [(e['Type'], len(e['Trusted'])) for e in s] == [('snow', 1)], s)
    G.input(0)


def fox6():
    print('-- fox: drops, saving')
    fresh('survival')
    summon('fox', 8.5, 5.5, '{equipment:{mainhand:{id:"minecraft:emerald",count:1}},Health:1f}')
    click('fox', button=LEFT, up=.3, done=lambda: not ents('fox') or ents('fox')[0]['health'] <= 0)
    G.wait(5)
    check('drops what it held', until(lambda: 'emerald' in [i for i, _ in left()] + [e['Item']['id'][10:] for e in stored('item')], 60), (left(), stored('item')))
    fresh()
    summon('fox', 8.5, 8.5, '{Type:"snow",Sitting:1b,Crouching:1b,CanPickUpLoot:1b,Trusted:[[I;1,2,3,4],[I;5,6,7,8]],NoAI:1b,equipment:{mainhand:{id:"minecraft:egg",count:1}}}')
    G.wait(3); again()
    s = saved('fox')
    check('one fox in the files', len(s) == 1, s)
    check('with its fields', [(e['Type'], e['Sitting'], e['Crouching'], e['Sleeping'], e['Trusted'], mouth(e), e['CanPickUpLoot']) for e in s]
          == [('snow', 1, 1, 0, [[1, 2, 3, 4], [5, 6, 7, 8]], 'egg', 1)], s)
    check('it is in the game again', len(ents('fox')) == 1, ents('fox'))


def goat1():
    print('-- goat: milk, feeding, saved data')
    fresh('survival')
    summon('goat', 8.5, 6.5, '{NoAI:1b,HasLeftHorn:0b}')
    hold('bucket')
    click('goat', up=.6, done=lambda: 'milk_bucket' in dict(left()))
    check('a bucket gives milk', left() == [('milk_bucket', 1)], left())
    G.shot('goat_onehorn')
    fresh()
    summon('goat', 8.5, 8.5, '{NoAI:1b,IsScreamingGoat:1b,HasRightHorn:0b,Brain:{memories:{"minecraft:long_jump_cooling_down":{value:777}}}}')
    summon('goat', 12.5, 8.5, '{NoAI:1b,Age:-9000}')
    G.wait(3); again()
    s = sorted(saved('goat'), key=lambda e: e['Age'])
    seen = [(e['IsScreamingGoat'], e['HasLeftHorn'], e['HasRightHorn'], e['Age'] < 0) for e in s]
    check('both are in the files with their fields', seen == [(0, 1, 1, True), (1, 1, 0, False)], s)
    m = [e['Brain']['memories'].get('minecraft:long_jump_cooling_down', {}).get('value', -1) for e in s]
    check('and the pause of the leap', m[0] == -1 and 0 < m[1] <= 777, m)


def goat2():
    print('-- goat: the ram')
    fresh('creative')
    summon('chicken', 12.5, 12.5, '{NoAI:1b,Health:4f}'); summon('goat', 10.5, 16.5, '{Health:10f}')
    G.send('fly 1'); G.send('tp 18.5 %d 12.5' % (Y + 2)); G.look(90, 15)
    hp = lambda: [e['health'] for e in ents('chicken')]
    seen = []
    G.wait(590)                                 # its first try comes while it still falls: then it waits 600 ticks
    for i in range(200):
        G.wait(1); g = ents('goat')[0]; seen.append((g['pos'], hp()))
        if hp() != [4]: break
        if i in (25, 35): G.shot('goat_ram%d' % i)
    check('it hits the chicken for 2', hp() == [2], (hp(), seen[-1]))
    far = max(math.hypot(p[0] - 12.5, p[2] - 12.5) for p, _ in seen[-25:])
    check('from 4 to 7 blocks away', 3.4 < far < 8, far)
    line = [p for p, _ in seen[-6:]]
    check('in a straight line', min(max(p[0] for p in line) - min(p[0] for p in line), max(p[2] for p in line) - min(p[2] for p in line)) < .6, line)
    G.wait(3); c = ents('chicken')[0]['pos']
    print('    the chicken is at', c)
    n = hp(); G.wait(300)
    check('then it has to wait', hp() == n, hp())


def goat3():
    print('-- goat: loses a horn')
    fresh('creative')
    cmd('fill 0 %d 0 24 %d 24 minecraft:glass' % (Y + 1, Y + 3)); cmd('fill 4 %d 12 20 %d 12 minecraft:air' % (Y + 1, Y + 3))
    cmd('fill 20 %d 12 20 %d 12 minecraft:oak_log' % (Y + 1, Y + 3))
    # a chick right before the log, which nothing hurts. Whether the goat meets it or the log first depends on where
    # its steps end, so it starts from another spot each time; one that screams tries again soon
    summon('chicken', 19.95, 12.5, '{NoAI:1b,Age:-24000,Invulnerable:1b}'); summon('goat', 14.5, 12.5, '{IsScreamingGoat:1b}')
    G.send('fly 1'); G.send('tp 12.5 %d 7.5' % (Y + 4)); G.look(-20, 40)
    for i in range(9):
        cmd('tp @e[type=goat] %.1f %d 12.5' % (12.1 + i * .1, Y + 1))
        if until(lambda: ents('item'), 340, 10): break
    check('a horn drops', ents('item'), (ents('goat'), ents('chicken')))
    G.wait(5); G.shot('goat_horn')
    i = [e['Item'] for e in stored('item')]; s = stored('goat')
    check('it is a goat horn', [e['id'] for e in i] == ['minecraft:goat_horn'], i)
    check('one is left', [e['HasLeftHorn'] + e['HasRightHorn'] for e in s] == [1], s)
    u = [e & 0xffffffff for e in s[0]['UUID']]; h = u[0] ^ u[1] ^ u[2] ^ u[3]        # java.util.Random of the UUID's hash
    seed = ((h - (h >> 31 << 32)) ^ 0x5DEECE66D) & (1 << 48) - 1
    tune = ('admire', 'call', 'yearn', 'dream')[(seed * 0x5DEECE66D + 11 & (1 << 48) - 1) >> 46]
    check('with the tune of its UUID', i[0].get('components', {}).get('minecraft:instrument') == 'minecraft:%s_goat_horn' % tune, (i, tune))


def goat4():
    print('-- goat: the long jump')
    fresh('creative')
    cmd('fill 0 %d 0 24 %d 24 minecraft:air' % (Y + 5, Y + 5))
    cmd('fill 0 %d 0 24 %d 24 minecraft:air' % (Y + 6, Y + 14))
    top = Y + 9                                 # so high that the ground is out of its reach
    for x in (10, 15): cmd('fill %d %d 11 %d %d 13 minecraft:stone' % (x, Y + 1, x + 1, top - 1))
    summon('goat', 10.9, 12.5, '{IsScreamingGoat:0b}', y=top)
    G.send('fly 1'); G.send('tp 13.5 %d 5.5' % (top + 2)); G.look(0, 15)
    seen = []
    for i in range(1600):
        G.wait(1); p = ents('goat')[0]['pos']; seen.append(p)
        if len(seen) > 1 and p[1] > top + .8 and seen[-2][1] <= top + .8: G.shot('goat_leap')
        if p[1] < top - .5: break
        if p[0] > 14.5 and abs(p[1] - top) < .01: break
    check('it leaps', max(p[1] for p in seen) - top > 1.3, seen[-1])
    check('onto the other rock', seen[-1][0] > 14.5 and abs(seen[-1][1] - top) < .01, seen[-1])
    G.wait(10)
    check('unharmed', [e['health'] for e in ents('goat')] == [10], ents('goat'))


def low(): cmd('fill 0 %d 0 24 %d 24 minecraft:glass' % (Y + 3, Y + 5))       # a low roof, so that nothing flies out of reach


def parrot1():
    print('-- parrot: taming, sitting, saved data')
    fresh('survival'); low()
    summon('parrot', 8.5, 6.5); hold('wheat_seeds', 64)
    def seeds(): return dict(left()).get('wheat_seeds', 0)
    fed, last = 0, 64
    for _ in range(90):
        n = seeds()
        click('parrot', up=.5, done=lambda: seeds() < n, tries=8)
        if seeds() == n: break
        fed += 1
    e = stored('parrot')[0]
    check('tamed with seeds, one each', 0 < fed < 64 and e.get('Owner') == me()['UUID'], (fed, e.get('Owner'), me()['UUID']))
    cmd('clear')
    v = e['Variant']; own = mine()                      # without AI, or it is on the shoulder before the click; one in the air does not listen
    cmd('kill @e[type=!player]'); G.wait(24); summon('parrot', 8.5, 6.5, '{NoAI:1b,OnGround:1b,Variant:%d,%s}' % (v, own))
    sits = lambda: stored('parrot')[0]['Sitting']
    for k in (1, 0): check('a click makes it %s' % ('stand', 'sit')[k], click('parrot', up=.5, done=lambda: sits() == k), sits())
    cmd('kill @e[type=!player]'); G.wait(24); summon('parrot', 8.5, 6.5, '{Sitting:1b,Variant:%d,%s}' % (v, own))
    G.wait(20); p = ents('parrot')[0]['pos']; G.send('tp %f %d %f' % (p[0], Y + 1, max(1, p[2] - 2))); G.aim(p[0], p[1] + .4, p[2]); G.wait(2); G.shot('parrot_sits')
    G.wait(100); q = ents('parrot')[0]['pos']
    check('it stays where it sits', max(abs(a - b) for a, b in zip(p, q)) < .1, (p, q))
    again(); e = saved('parrot')
    check('it is in the files as it was', [(e['Variant'], e['Sitting'], len(e['Owner'])) for e in e] == [(v, 1, 4)], e)


def parrot2():
    print('-- parrot: a cookie is poison, colours')
    fresh('survival')
    summon('parrot', 8.5, 6.5, '{NoAI:1b,Variant:3}'); hold('cookie', 2)
    click('parrot', up=.5); G.wait(2)
    check('the cookie is eaten', left() == [('cookie', 1)], left())
    h = ents('parrot')[0]['health']; G.wait(60)
    check('and poisons it', not ents('parrot') or ents('parrot')[0]['health'] < h, ents('parrot'))
    fresh(); hold('cookie', 2)
    summon('parrot', 8.5, 6.5, '{NoAI:1b}'); click('parrot', up=.5)
    check('from one in creative it dies', bool(until(lambda: not [e for e in ents('parrot') if e['health'] > 0], 40)), ents('parrot'))
    fresh()
    for i in range(5): summon('parrot', 6.5 + i, 8.5, '{NoAI:1b,Variant:%d}' % i)
    G.send('tp 8.5 %d 5.5' % (Y + 1)); G.look(0, 25); G.wait(3); G.shot('parrot_colours')
    fresh()
    for i in range(12): summon('parrot', 3.5 + i, 12.5)
    v = [e['Variant'] for e in stored('parrot')]
    check('summoned ones differ', len(set(v)) > 2 and set(v) <= set(range(5)), v)


def parrot3():
    print('-- parrot: follows, sits on a shoulder')
    fresh('survival'); low(); own = mine()
    summon('parrot', 20.5, 20.5, '{Variant:1,%s}' % own)
    d = lambda: min([math.hypot(e['pos'][0] - G.pos()[0], e['pos'][2] - G.pos()[2]) for e in ents('parrot')] or [0])
    check('comes to its owner', until(lambda: d() < 4, 400), d())
    def touch():
        e = ents('parrot')
        if not e: return True
        if e[0]['pos'][1] < Y + 2: G.send('tp %f %d %f' % (e[0]['pos'][0], Y + 1, e[0]['pos'][2]))
    G.wait(100); check('and onto the shoulder', until(touch, 400), ents('parrot'))
    m = me(); left_, right_ = m.get('ShoulderEntityLeft', {}), m.get('ShoulderEntityRight', {})
    check('the left one', left_.get('id') == 'minecraft:parrot' and left_.get('Variant') == 1 and not right_, (left_, right_))
    G.tap(122); G.look(0, 5); G.tap(96); G.wait(3); G.shot('parrot_shoulder_back'); G.tap(96); G.wait(3); G.shot('parrot_shoulder_front'); G.tap(96); G.tap(122)
    again()
    check('it is there after loading', me().get('ShoulderEntityLeft', {}).get('Variant') == 1 and not ents('parrot'), me().get('ShoulderEntityLeft'))
    summon('parrot', G.pos()[0], G.pos()[2], '{Variant:4,%s}' % own)
    G.wait(100); check('a second one takes the other', until(touch, 400), ents('parrot'))
    check('the right one', me().get('ShoulderEntityRight', {}).get('Variant') == 4, me().get('ShoulderEntityRight'))
    G.tap(122); G.tap(96); G.wait(3); G.shot('parrot_two'); G.tap(96); G.tap(96); G.tap(122)
    G.wait(20); cmd('fill 0 %d 0 24 %d 24 minecraft:air' % (Y + 3, Y + 4)); p = G.pos(); G.send('tp %f %f %f' % (p[0], Y + 3, p[2]))
    check('a fall sends both off', until(lambda: len(ents('parrot')) == 2, 40, 1), ents('parrot'))
    m = me(); check('with nothing left on the shoulders', not [k for k in m if 'Shoulder' in k], ([(k, v) for k, v in m.items() if 'Shoulder' in k], ents('parrot')))
    check('and still its owner', [e.get('Owner') == me()['UUID'] for e in stored('parrot')] == [True, True], stored('parrot'))


def parrot4():
    print('-- parrot: dances, flies to a tree')
    fresh('survival'); low(); own = mine()
    block(8, Y + 1, 7, 'jukebox'); summon('parrot', 10.5, 7.5, '{Sitting:1b,Variant:0,%s}' % own); summon('parrot', 6.5, 7.5, '{NoAI:1b,Variant:2}')
    hold('music_disc_cat'); G.send('tp 8.5 %d 4.5' % (Y + 1)); G.wait(2); G.aim(8.5, Y + 1.5, 7.5); G.click(RIGHT); G.wait(5)
    check('the record is in', left() == [], left())
    G.look(0, 35); G.tap(122)
    for i in range(4): G.wait(4); G.shot('parrot_dance%d' % i)
    G.aim(8.5, Y + 1.5, 7.5); G.click(RIGHT); G.wait(10); G.look(0, 35); G.shot('parrot_still'); G.tap(122)
    fresh()
    cmd('fill 12 %d 12 12 %d 12 minecraft:oak_log' % (Y + 1, Y + 3)); cmd('fill 10 %d 10 14 %d 14 minecraft:oak_leaves[persistent=true]' % (Y + 3, Y + 3))
    for i in range(3): summon('parrot', 9.5 + i, 9.5)
    seen = []
    for _ in range(150): G.wait(10); seen += [e['pos'][1] for e in ents('parrot')]
    check('they rest on the leaves', any(near(y, Y + 4, .02) for y in seen), max(seen))
    check('all are well', len(ents('parrot')) == 3, ents('parrot'))


def beach(mode='creative'):
    """Sand with a pool in it, two deep, from z 14 on"""
    fresh(mode, ground='stone')
    cmd('fill 0 %d 0 24 %d 24 minecraft:stone' % (Y - 4, Y)); cmd('fill 1 %d 1 23 %d 23 minecraft:sand' % (Y - 1, Y)); cmd('fill 1 %d 14 23 %d 23 minecraft:water' % (Y - 1, Y))


def turtle1():
    print('-- turtle: an egg, the way home, digging')
    beach('survival'); G.send('tp 3.5 %d 2.5' % (Y + 1)); G.look(-45, 30)
    summon('turtle', 12.5, 5.5, '{home_pos:[I;12,%d,6]}' % (Y + 1)); summon('turtle', 14.5, 5.5, '{home_pos:[I;12,%d,6]}' % (Y + 1))
    G.shot('turtles'); hold('seagrass', 8)
    n = lambda: sum(k for i, k in left() if i == 'seagrass')
    for k in (0, 1):
        a = n(); click('turtle', n=k, up=.2, done=lambda: n() < a)
    check('two take the seagrass', n() == 6, left())
    G.tap(DIGITS[1])  # Empty hand so the mate does not follow us across the nest.
    egg = lambda: [e['has_egg'] for e in stored('turtle')]
    check('one gets an egg, no child comes', until(lambda: sorted(egg()) == [0, 1], 400, 20), egg())
    G.send('tp 3.5 %d 2.5' % (Y + 1)); G.look(-45, 30); G.shot('turtle_egg')
    i = egg().index(1); hold('seagrass', 8); click('turtle', n=i, up=.2); G.wait(3)
    check('the mother leaves the seagrass in hand', n() == 8, left())
    G.tap(DIGITS[1])
    find = lambda: [(x, z) for x in range(4, 21) for z in range(1, 24) if BLK.name(G.state(x, Y + 1, z)) == 'turtle_egg']
    G.send('tp 3.5 %d 2.5' % (Y + 1)); G.look(-45, 30)
    # A bumped turtle can spend 1,200 ticks trying to reach its first patch
    # of sand before choosing another (aicore.s, Lmb_cont). Allow one retry
    # and the 200 digging ticks. Keep the same location and egg checks.
    for t in range(120):
        G.wait(20)
        if t % 12 == 0:
            print('      digging at tick', (t + 1) * 20, [e['pos'] for e in ents('turtle')], flush=True)
            G.shot('turtle_digs%d' % (t // 12))
        if find(): break
    f = find(); check('she lays it on the sand near home', len(f) == 1 and math.hypot(f[0][0] - 12, f[0][1] - 6) < 11, f)
    check('one to four', f and 1 <= int(BLK.props(G.state(f[0][0], Y + 1, f[0][1]))['eggs']) <= 4, f and BLK.props(G.state(f[0][0], Y + 1, f[0][1])))
    check('and has none left', egg() == [0, 0], egg()); G.shot('turtle_laid')


def turtle2():
    print('-- turtle: to the water, swims, saved data')
    beach(); summon('turtle', 12.5, 8.5, '{Health:20f}')
    inwater = lambda: ents('turtle')[0]['pos'][2] > 14 and ents('turtle')[0]['pos'][1] < Y + .8
    check('walks into the water', until(inwater, 1200, 10), ents('turtle'))
    p = [ents('turtle')[0]['pos'] for _ in range(60) if G.wait(5) or True]
    check('swims about', max(a[0] for a in p) - min(a[0] for a in p) + max(a[2] for a in p) - min(a[2] for a in p) > 2, p[::10])
    p = ents('turtle')[0]['pos']; G.send('fly 1'); G.send('tp %f %d %f' % (p[0], Y + 3, p[2] - 3)); G.look(0, 45); G.shot('turtle_swims')
    beach(); summon('turtle', 5.5, 5.5, '{NoAI:1b,has_egg:1b,home_pos:[I;1,2,3]}'); summon('turtle', 9.5, 5.5, '{NoAI:1b,Age:-9000}')
    G.wait(3); again(); s = sorted(saved('turtle'), key=lambda e: e['Age'])
    check('both are in the files', [(e['has_egg'], e['home_pos'], e['Age'] < 0) for e in s] == [(0, [9, Y + 1, 5], True), (1, [1, 2, 3], False)], s)
    beach(); summon('turtle', 14.5, 8.5, '{NoAI:1b,Age:-30}'); G.wait(45)
    check('a grown one leaves a scute', [e['Item']['id'] for e in stored('item')] == ['minecraft:turtle_scute'], stored('item'))
    cmd('kill @e[type=!player]'); block(8, Y + 1, 5, 'turtle_egg[eggs=3,hatch=2]'); cmd('time set 21100'); cmd('gamerule random_tick_speed 2000')
    check('eggs hatch', until(lambda: len(ents('turtle')) == 3, 600), ents('turtle')); cmd('gamerule random_tick_speed 3')
    s = stored('turtle'); check('with the egg as their home', [(e['home_pos'], e['Age'] < -23000) for e in s] == [([8, Y + 1, 5], True)] * 3, s)
    G.look(0, 25); G.send('tp 8.5 %d 2.5' % (Y + 1)); cmd('time set noon'); G.wait(3); G.shot('turtle_babies')


def heard(): G.log.flush(); return re.findall(r'^< heard (\S+) volume ([\d.]+)', open(glob.glob(os.path.join(OUT, '*.log'))[0], errors='replace').read(), re.M)


def step1():
    print('-- footsteps, strokes, amethyst')
    fresh(); G.send('sounds')
    for kind, tags, sound, volume, ground in (
            ('cow', '', 'entity.cow.step', '0.15', 'stone'), ('polar_bear', '', 'entity.polar_bear.step', '0.15', 'stone'),
            ('iron_golem', '', 'entity.iron_golem.step', '1.00', 'stone'), ('cat', '', 'block.stone.step', '0.15', 'stone'),
            ('horse', '', 'entity.horse.step', '0.15', 'stone'), ('horse', '', 'entity.horse.step_wood', '0.15', 'oak_planks'),
            ('zombie', '{equipment:{head:{id:"minecraft:iron_helmet"}}}', 'entity.zombie.step', '0.15', 'stone'),
            ('turtle', '{Age:-9000}', 'entity.turtle.shamble_baby', '0.15', 'stone'), ('cow', '', 'block.amethyst_block.chime', None, 'amethyst_block')):
        cmd('kill @e[type=!player]'); cmd('fill 0 %d 0 24 %d 24 minecraft:%s' % (Y, Y, ground)); G.send('tp 8.5 %d 8.5' % (Y + 5)); G.wait(25)
        n = len(heard())
        for i in range(4): summon(kind, 6.5 + 3 * i, 9.5, tags)
        ok = until(lambda: [v for k, v in heard()[n:] if k.endswith(sound)], 900, 20)
        check('%s on %s: %s' % (kind, ground, sound), ok and volume in (None, ok[0]), sorted(set(heard()[n:])))
    cmd('kill @e[type=!player]'); cmd('fill 1 %d 1 23 %d 23 minecraft:water' % (Y + 1, Y + 3)); G.send('tp 8.5 %d 8.5' % (Y + 9)); G.wait(25); n = len(heard())
    for i in range(3): summon('turtle', 6.5 + 3 * i, 9.5)
    check('a turtle swims', until(lambda: [k for k, v in heard()[n:] if k.endswith('entity.turtle.swim')], 900, 20), sorted(set(heard()[n:])))


def bear1():
    print('-- polar bear: hits back, rears up, forgives')
    fresh('survival'); cmd('difficulty normal'); G.send('tp 8.5 %d 3.5' % (Y + 1))
    summon('polar_bear', 8.5, 9.5); h = G.vit()['health']; G.wait(120)
    check('a lone one leaves the player be', G.vit()['health'] == h and 'anger_end_time' in stored('polar_bear')[0], G.vit())
    check('was hit', click('polar_bear', up=.7, button=LEFT, done=lambda: ents('polar_bear')[0]['health'] < 30), ents('polar_bear'))
    seen, hits, last = 0, [], G.vit()['health']
    for i in range(200):
        G.wait(1); v = G.vit()['health']; p = ents('polar_bear')[0]['pos']
        if v < last: hits.append(last - v)
        elif not seen and hits: G.send('tp 8.5 %d 12.5' % (Y + 1)) if i % 40 == 39 else None
        last = v
        if len(hits) == 1 and not seen: G.aim(p[0], p[1] + 1, p[2]); G.wait(12); G.shot('bear_rears'); seen = 1; last = G.vit()['health']
        if len(hits) > 1: break
    check('its blow takes six', hits and hits[0] == 6, hits)
    s = stored('polar_bear')[0]; check('it is angry for a while', s['anger_end_time'] > 0, s)
    cmd('gamemode creative'); G.wait(5); s = stored('polar_bear')[0]
    check('and forgives who is in creative mode', s['anger_end_time'] == -1, s)


def bear2():
    print('-- polar bear: cubs, foxes, saved data')
    fresh('survival'); cmd('difficulty normal'); h = G.vit()['health']
    summon('polar_bear', 10.5, 12.5); summon('polar_bear', 12.5, 12.5, '{Age:-9000}'); G.send('tp 9.5 %d 6.5' % (Y + 1)); G.look(-15, 5)
    check('one with a cub attacks', until(lambda: G.vit()['health'] < h, 600), G.vit()); G.shot('bear_cub')
    fresh('survival'); cmd('difficulty normal'); summon('polar_bear', 18.5, 18.5); summon('polar_bear', 8.5, 6.5, '{Age:-9000}')
    baby = lambda: min(ents('polar_bear'), key=lambda e: e['id'] if 0 else abs(e['pos'][0] - 8.5) + abs(e['pos'][2] - 6.5))
    a = [i for i, e in enumerate(ents('polar_bear')) if e['pos'][0] < 14][0]
    h = G.vit()['health']; check('the cub was hit', click('polar_bear', n=a, up=.4, button=LEFT, done=lambda: ents('polar_bear')[a]['health'] < 30), ents('polar_bear'))
    check('and the grown one comes', until(lambda: G.vit()['health'] < h, 600), G.vit())
    s = {e['Age'] < 0: e['anger_end_time'] for e in stored('polar_bear')}
    check('only the grown one is angry', s[False] > 0 and s[True] <= 0, s)
    fresh(); summon('polar_bear', 6.5, 6.5); summon('fox', 9.5, 9.5, '{Type:"snow",NoAI:1b}')
    check('hunts a fox', until(lambda: not ents('fox') or ents('fox')[0]['health'] < 10, 900), ents('fox'))
    fresh('survival'); cmd('difficulty normal'); summon('polar_bear', 8.5, 14.5, '{anger_end_time:99999999L,angry_at:[I;%d,%d,%d,%d]}' % tuple(me()['UUID'])); h = G.vit()['health']
    check('one with an old grudge attacks', until(lambda: G.vit()['health'] < h, 600), G.vit())

def drops(): return sorted((e['Item']['id'][10:], e['Item']['count']) for e in stored('item'))


def mooshroom1():
    print('-- mooshroom: bowl, flower, bucket, shears')
    fresh('survival')
    summon('mooshroom', 8.5, 6.5, '{NoAI:1b}'); hold('bowl')
    click('mooshroom', up=.8, done=lambda: 'mushroom_stew' in dict(left()))
    check('a bowl gives stew', left() == [('mushroom_stew', 1)], left())
    hold('bucket'); click('mooshroom', up=.8, done=lambda: 'milk_bucket' in dict(left()))
    check('a bucket gives milk', left() == [('milk_bucket', 1)], left())
    cmd('kill @e[type=!player]'); G.wait(24); cmd('kill @e[type=!player]'); summon('mooshroom', 8.5, 6.5, '{Type:"brown",NoAI:1b}'); hold('allium', 2)
    click('mooshroom', up=.8, done=lambda: left() == [('allium', 1)])
    s = stored('mooshroom')[0]
    check('a brown one eats a flower', s['Type'] == 'brown' and [e['id'] for e in s.get('stew_effects', [])] == ['minecraft:fire_resistance'], s)
    click('mooshroom', up=.8); check('only one', left() == [('allium', 1)], left()); G.shot('mooshroom_brown')
    hold('bowl'); click('mooshroom', up=.8, done=lambda: 'suspicious_stew' in dict(left()))
    check('then the bowl gives suspicious stew', left() == [('suspicious_stew', 1)], left())
    i = [e for e in me()['Inventory'] if e['id'] == 'minecraft:suspicious_stew']
    e = i and i[0].get('components', {}).get('minecraft:suspicious_stew_effects')
    check('of that flower', e and [v['id'] for v in e] == ['minecraft:fire_resistance'], i)
    check('and it has forgotten it', 'stew_effects' not in stored('mooshroom')[0], stored('mooshroom'))
    cmd('kill @e[type=!player]'); summon('mooshroom', 8.5, 9.5, '{NoAI:1b,Health:7f}'); hold('shears')
    click('mooshroom', up=.8, done=lambda: ents('cow')); G.wait(3)
    c = ents('cow'); check('shears make a cow of it', len(c) == 1 and not ents('mooshroom') and c[0]["health"] == 10, c)              # a conversion does not carry its health over
    G.shot('mooshroom_shorn')
    n = sum(k for i, k in left() if i == 'red_mushroom') + sum(k for i, k in drops() if i == 'red_mushroom')
    check('and five mushrooms', n == 5, (left(), drops()))
    check('the shears wear', [d for i, _, d in G.inv().values() if i.endswith('shears')] == [1], G.inv())


def mooshroom2():
    print('-- mooshroom: lightning, calf, saved data')
    fresh(); summon('mooshroom', 8.5, 12.5, '{Health:10f}'); cmd('summon minecraft:lightning_bolt 8.5 %d 12.5' % (Y + 1)); G.wait(8)
    s = stored('mooshroom'); check('lightning makes it brown', [e['Type'] for e in s] == ['brown'], s)
    fresh('survival'); G.input(SNEAK); summon('mooshroom', 7.5, 6.5, '{Type:"brown"}'); summon('mooshroom', 9.5, 6.5, '{Type:"brown"}'); hold('wheat', 8)
    n = lambda: sum(k for _, k in left())
    for i in (0, 1): click('mooshroom', n=i, up=.8, done=lambda: n() == 7 - i, tries=40)
    check('a calf is born', until(lambda: len(ents('mooshroom')) == 3, 400), (left(), ents('mooshroom'))); G.shot('mooshroom_calf'); G.input(0)
    fresh(); summon('mooshroom', 8.5, 8.5, '{NoAI:1b,Type:"brown",stew_effects:[{id:"minecraft:night_vision",duration:99},{id:"minecraft:poison"}]}'); G.wait(3); again()
    s = saved('mooshroom'); check('its fields are in the file', [(e['Type'], e['stew_effects']) for e in s] == [('brown', [{'id': 'minecraft:night_vision', 'duration': 99}, {'id': 'minecraft:poison'}])], s)


def turn(yaw, pitch, now):
    """The head turns slowly, two degrees a tick at most: nothing takes fright. now = where it looks, renewed"""
    yaw = now[0] + (yaw - now[0] + 180) % 360 - 180
    n = max(1, math.ceil(max(abs(yaw - now[0]), abs(pitch - now[1])) / 2)); a = list(now)
    for i in range(1, n + 1): G.look(a[0] + (yaw - a[0]) * i / n, a[1] + (pitch - a[1]) * i / n); G.wait(1)
    now[:] = yaw, pitch


def ocelot1():
    print('-- ocelot: shy, trusts for fish')
    fresh('survival'); G.send('tp 8.5 %d 8.5' % (Y + 1)); summon('ocelot', 12.5, 8.5)
    at = lambda: [ents('ocelot')[0]['pos'][i] for i in (0, 2)]
    far = lambda: math.hypot(at()[0] - 8.5, at()[1] - 8.5)
    check('runs from the player', until(lambda: far() > 9, 300), ents('ocelot')); G.shot('ocelot')
    hold('cod', 32); now = [0, 10]; G.look(*now)
    trust = lambda: stored('ocelot')[0]['Trusting']; n = lambda: sum(k for _, k in left()); sat = fed = 0; last = at()
    for i in range(900):
        G.wait(3); p = at(); still, last = math.hypot(p[0] - last[0], p[1] - last[1]) < .01, p
        if not still or far() > 2.9: continue
        sat += 1; a = n(); turn(math.degrees(math.atan2(-(p[0] - 8.5), p[1] - 8.5)), math.degrees(math.atan2(1.62 - .35, far())), now)
        if sat == 1: G.shot('ocelot_comes')
        G.click(RIGHT); G.wait(1)
        if n() < a:
            fed += 1
            if trust(): break
    check('comes and sits still for fish', sat > 0, ents('ocelot')); print('    fish given:', fed)
    check('and trusts in the end', trust() == 1, (sat, left(), stored('ocelot')))
    hold('stick'); G.wait(5); cmd('tp @e[type=ocelot] 11.5 %d 8.5' % (Y + 1)); G.wait(60)
    check('then it no longer runs', far() < 9, ents('ocelot'))
    again(); check('that is saved', [e['Trusting'] for e in saved('ocelot')] == [1], saved('ocelot'))


def ocelot2():
    print('-- ocelot: hunts chickens')
    fresh(); G.send('fly 1'); G.send('tp 8.5 %d 1.5' % (Y + 4)); G.look(0, 25)
    summon('chicken', 8.5, 14.5, '{NoAI:1b}'); summon('ocelot', 8.5, 7.5)
    ok = lambda: not ents('chicken') or ents('chicken')[0]['health'] < 4
    for i in range(300):
        G.wait(4)
        if i % 25 == 5 and i < 90: G.shot('ocelot_hunts%d' % (i // 25))
        if ok(): break
    check('it hurts the chicken', ok(), (ents('chicken'), ents('ocelot')))
    check('and kills it', until(lambda: not ents('chicken'), 300), ents('chicken'))


def armadillo1():
    print('-- armadillo: rolls up, armour, brush')
    fresh('survival'); state = lambda: stored('armadillo')[0]['state']
    summon('armadillo', 12.5, 8.5); G.send('tp 9.5 %d 3.5' % (Y + 1)); G.wait(100)
    check('a walking player leaves it calm', state() == 'idle', state()); G.look(-30, 15); G.shot('armadillo')
    for i in range(6): p = ents('armadillo')[0]['pos']; G.walk_to((4.5, 20.5)[i % 2], min(22, p[2] + 2), near=1, limit=80, sprint=True)
    check('a sprinting one makes it roll up', state() in ('rolling', 'scared'), state())
    p = ents('armadillo')[0]['pos']; G.send('tp %f %d %f' % (p[0], Y + 1, max(1.5, p[2] - 2.5))); G.wait(2); G.aim(p[0], p[1] + .3, p[2]); G.shot('armadillo_ball')
    hold('iron_sword'); G.wait(20); h = ents('armadillo')[0]['health']
    click('armadillo', up=.3, button=LEFT); G.wait(2); d = h - ents('armadillo')[0]['health']
    check('the ball takes (6 - 1) / 2', near(d, 2.5, .06), (h, d))
    check('it unrolls after a while', until(lambda: state() == 'idle', 500, 40), state())
    cmd('kill @e[type=!player]'); summon('armadillo', 12.5, 12.5); summon('zombie', 15.5, 12.5, '{NoAI:1b,equipment:{head:{id:"minecraft:iron_helmet"}}}')
    check('a zombie frightens it too', until(lambda: state() != 'idle', 200, 20), state())
    cmd('kill @e[type=!player]'); summon('armadillo', 8.5, 6.5, '{NoAI:1b}'); hold('brush')
    worn = lambda: [d for i, _, d in G.inv().values() if i.endswith('brush')]
    click('armadillo', up=.3, done=lambda: worn() != [0]); G.wait(3)
    check('the brush takes a scute', ('armadillo_scute', 1) in left() + drops(), (left(), drops()))
    check('and wears by 16', worn() == [16], G.inv())


def armadillo2():
    print('-- armadillo: young, saved data')
    fresh('survival'); summon('armadillo', 7.5, 6.5); summon('armadillo', 9.5, 6.5); hold('spider_eye', 8)
    n = lambda: sum(k for _, k in left())
    for i in (0, 1): click('armadillo', n=i, up=.3, done=lambda: n() == 7 - i, tries=40)
    check('a young one is born', until(lambda: len(ents('armadillo')) == 3, 500), (left(), ents('armadillo'))); G.shot('armadillo_young')
    fresh(); summon('armadillo', 8.5, 8.5, '{NoAI:1b,state:"scared",scute_time:4321}'); summon('armadillo', 12.5, 8.5, '{scute_time:3}')
    G.wait(3); again(); s = sorted(saved('armadillo'), key=lambda e: e['state'])
    check('state and time are in the file', len(s) == 2 and s[1]['state'] == 'scared' and 4200 < s[1]['scute_time'] <= 4321, s)
    check('the other shed its scute', ('armadillo_scute', 1) in drops(), drops())
    G.look(-10, 20); G.shot('armadillo_saved')


def sniffer1():
    print('-- sniffer: sniffs, digs, keeps the places')
    fresh(); G.send('sounds'); G.send('fly 1'); G.send('tp 12.5 %d 1.5' % (Y + 4)); G.look(0, 25); summon('sniffer', 12.5, 12.5)
    seen = {}
    for i in range(900):
        G.wait(5)
        if ents('item'): break
        if i % 4: continue
        for k in {k.split('.')[-1] for k, _ in heard() if 'sniffer' in k or k.endswith('.hit')} - set(seen):
            seen[k] = i; p = ents('sniffer')[0]['pos']; G.send('tp %f %d %f' % (p[0], Y + 4, max(1.5, p[2] - 5))); G.look(0, 40); G.wait(2); G.shot('sniffer_' + k)
    check('a seed comes out', [k for k, n in drops()] in (['torchflower_seeds'], ['pitcher_pod']), (drops(), seen)); G.shot('sniffer_seed')
    check('after the sounds of it', {'searching', 'digging', 'hit'} <= set(seen) and 'drop_seed' in {k.split('.')[-1] for k, _ in heard()}, (seen, {k for k, _ in heard()}))      # whether it scents before is left to chance
    G.wait(150); at = lambda s: [e['Brain']['memories'].get('minecraft:sniffer_explored_positions', {}).get('value') for e in s]
    a = at(stored('sniffer')); check('the place is saved', a[0] and a[0][0]['dimension'] == 'minecraft:overworld' and a[0][0]['pos'][1] == Y, a)
    again(); G.wait(5); b = at(stored('sniffer')); check('and read again', b[0] and b[0][-len(a[0]):] == a[0], (a, b))


def sniffer2():
    print('-- sniffer: love gives an egg')
    fresh('survival'); summon('sniffer', 7.5, 7.5); summon('sniffer', 11.5, 7.5); hold('torchflower_seeds', 8)
    n = lambda: sum(k for i, k in left() if i == 'torchflower_seeds')
    for i in (0, 1): click('sniffer', n=i, up=.9, done=lambda: n() == 7 - i, tries=40)
    check('both take seeds', n() == 6, left())
    egg = lambda: 'sniffer_egg' in [i for i, _ in left() + (drops() if ents('item') else [])]
    check('an egg lies there', until(egg, 600, 20), (left(), ents('sniffer'))); G.shot('sniffer_egg')
    check('and no young one', len(ents('sniffer')) == 2, ents('sniffer'))
    s = stored('sniffer'); check('both rest', all(5000 < e['Age'] <= 6000 for e in s), s)
    fresh(); summon('sniffer', 8.5, 9.5, '{Age:-9000}'); G.wait(20); G.shot('sniffer_young')


def boxes():
    """What the chests of the meadow hold after a save: {(x, y, z): {slot: (item, count)}}"""
    G.send('save'); G.wait(20); G.ready(); r = {}
    for f in glob.glob(os.path.join(WORLD, '**', 'region', '*.mca'), recursive=True):
        d = open(f, 'rb').read()
        for i in range(1024):
            at = struct.unpack_from('>I', d, i * 4)[0]
            if not at: continue
            n, z = struct.unpack_from('>IB', d, (at >> 8) * 4096)
            b = d[(at >> 8) * 4096 + 5:(at >> 8) * 4096 + 4 + n]
            for e in plain(('C', nbtfile.read(zlib.decompress(b) if z == 2 else b))).get('block_entities', []):
                if e['y'] > Y - 8: r[e['x'], e['y'], e['z']] = {i['Slot']: (i['id'][10:], i['count']) for i in e.get('Items', [])}
    return r


def golem1():
    print('-- copper golem: carries from the copper chest to the chest, through a door')
    fresh(); G.send('sounds'); G.send('fly 1'); G.send('tp 8.5 %d 2.5' % (Y + 4)); G.look(0, 35); W = Y + 1
    block(5, W, 8, 'copper_chest{Items:[{Slot:2b,id:"minecraft:cobblestone",count:20}]}'); block(11, W, 8, 'chest'); block(12, W, 8, 'chest')
    summon('copper_golem', 8.5, 9.5); G.wait(20); G.shot('golem'); seen = {}
    def watch():
        for k in {k for k, _ in heard() if 'golem' in k or 'chest' in k} - set(seen): seen[k] = 1; G.wait(3); G.shot('golem_%d' % len(seen))
        return 'minecraft:entity.copper_golem.item_drop' in seen
    c = lambda b, *p: b.get(p, {}); there = lambda b: {**c(b, 11, W, 8), **c(b, 12, W, 8)}; way = []
    def trip(): watch(); way.append(boxes()); return there(way[-1])
    check('it takes from one and gives to the other', until(trip, 1500, 3), seen)
    check('16 of the 20 are in the chest', c(way[-1], 5, W, 8) == {2: ('cobblestone', 4)} and there(way[-1]) == {0: ('cobblestone', 16)}, way[-1])
    check('the rest comes with the next trip', until(lambda: trip() == {0: ('cobblestone', 20)}, 1500, 3), way[-1])
    until(lambda: watch() or 'minecraft:block.chest.close' in seen, 60, 3)
    check('chests and golem were heard', len([k for k in seen if 'chest' in k]) >= 2 and len([k for k in seen if 'golem' in k]) >= 2, seen)
    G.shot('golem_done')
    fresh(); cmd('fill 0 %d 10 24 %d 10 minecraft:stone' % (W, W + 3)); block(8, W, 10, 'oak_door[half=lower,facing=south]'); block(8, W + 1, 10, 'oak_door[half=upper,facing=south]')
    block(8, W, 6, 'copper_chest{Items:[{Slot:0b,id:"minecraft:iron_ingot",count:3}]}'); block(8, W, 15, 'chest'); summon('copper_golem', 10.5, 7.5)
    G.send('fly 1'); G.send('tp 14.5 %d 2.5' % (Y + 5)); G.look(35, 30)
    is_open = lambda: BLK.props(G.state(8, W, 10)).get('open') == 'true'
    check('it opens the door on its way', until(is_open, 1500, 2)); G.shot('golem_door')
    check('and shuts it behind it', until(lambda: not is_open(), 200, 2)); G.wait(300)
    b = boxes(); check('the iron came through', b.get((8, W, 15)) == {0: ('iron_ingot', 3)}, b)


def golem2():
    print('-- copper golem: built, waxed, scraped, shorn, a statue')
    fresh('survival'); W = Y + 1; block(8, W, 7, 'exposed_copper'); hold('carved_pumpkin'); G.send('tp 8.5 %d 4.5' % W); G.wait(2)
    G.aim(8.5, W + 1, 7.5); G.click(RIGHT); G.wait(4); s = stored('copper_golem')
    check('a pumpkin on copper makes one', len(s) == 1 and s[0]['weather_state'] == 'exposed', (s, left()))
    check('and a chest of its copper', BLK.name(G.state(8, W, 7)) == 'exposed_copper_chest', BLK.name(G.state(8, W, 7))); G.shot('golem_built')
    cmd('kill @e[type=!player]'); block(8, W, 7, 'air'); G.wait(25); cmd('kill @e[type=item]')      # the copper it leaves
    one = lambda: stored('copper_golem')[0]
    summon('copper_golem', 8.5, 7.5, '{NoAI:1b,weather_state:"weathered",equipment:{saddle:{id:"minecraft:poppy",count:1},mainhand:{id:"minecraft:cobblestone",count:5}}}')
    G.wait(3); G.look(0, 20); G.shot('golem_flower')
    hold('honeycomb', 2); click('copper_golem'); check('honeycomb waxes it', one()['next_weather_age'] == -2 and left() == [('honeycomb', 1)], (one(), left()))
    hold('iron_axe'); click('copper_golem'); a = one(); check('an axe takes the wax off', a['next_weather_age'] >= -1 and a['weather_state'] == 'weathered', a)
    click('copper_golem'); a = one(); check('and then a stage', a['weather_state'] == 'exposed', a)
    worn = lambda: [d for _, _, d in G.inv().values()]; check('the axe wore twice', worn() == [2], G.inv())
    hold('shears'); click('copper_golem'); G.wait(12); got = left() + (drops() if ents('item') else [])
    check('shears take the flower', ('poppy', 1) in got and 'saddle' not in one().get('equipment', {}) and worn()[:1] == [1], (got, one(), G.inv()))
    cmd('clear'); G.wait(2); click('copper_golem'); G.wait(20); got = left() + (drops() if ents('item') else [])
    check('an empty hand gets what it carries', ('cobblestone', 5) in got and 'mainhand' not in one().get('equipment', {}), (got, one()))
    cmd('kill @e[type=!player]'); summon('copper_golem', 8.5, 7.5, '{NoAI:1b,Rotation:[90f,0f],weather_state:"oxidized",next_weather_age:1L}'); G.wait(5)
    check('in the end it is a statue', until(lambda: not ents('copper_golem'), 3000, 20)); st = G.state(8, W, 7)
    check('that looks its way', BLK.name(st) == 'oxidized_copper_golem_statue' and BLK.props(st).get('facing') == 'west', (BLK.name(st), BLK.props(st))); G.shot('golem_statue')
    block(8, W, 7, 'copper_golem_statue[facing=north]'); hold('iron_axe'); G.send('tp 8.5 %d 5' % W); G.wait(1); G.aim(8.5, W + .5, 7.5); G.click(RIGHT); G.wait(3)
    check('an axe wakes a clean one', len(ents('copper_golem')) == 1 and BLK.name(G.state(8, W, 7)) == 'air' and worn() == [1], (ents('copper_golem'), BLK.name(G.state(8, W, 7)), G.inv())); G.shot('golem_awake')


def golem3():
    print('-- copper golem: the iron golem\'s flower, saved data')
    fresh(); summon('copper_golem', 12.5, 12.5, '{NoAI:1b}')
    for i in range(12): summon('iron_golem', 7.5 + i % 4 * 3.2, 9.5 + i // 4 * 3)
    has = lambda: stored('copper_golem')[0].get('equipment', {}).get('saddle', {}).get('id')
    check('it gets a poppy', until(has, 8000, 200) == 'minecraft:poppy', has()); cmd('kill @e[type=iron_golem]'); G.wait(25)
    G.send('tp 12.5 %d 9.5' % (Y + 1)); G.look(0, 15); G.wait(2); G.shot('golem_poppy')
    a = stored('copper_golem')[0]; again(); G.wait(3); b = stored('copper_golem')[0]
    check('and keeps it with its age', all(a.get(k) == b.get(k) for k in ('equipment', 'next_weather_age', 'weather_state', 'drop_chances')) and a['next_weather_age'] > 500000, (a, b))
    cmd('gamemode survival'); cmd('kill @e[type=copper_golem]'); G.wait(5); check('it drops it when it dies', ('poppy', 1) in drops() + left(), (drops(), left()))


def cube(i=0): return stored('sulfur_cube')[i]
def inside(e): return e.get('equipment', {}).get('body', {}).get('id', '')[10:]


def wolfarmor1():
    print('-- wolf armor: on, hit, mended, off, saved, broken')
    fresh('survival'); G.send('sounds'); own = mine(); summon('wolf', 8.5, 7.5, '{%s,Sitting:1b,attributes:[{id:"minecraft:max_health",base:40d}],Health:20f}' % own); G.wait(3)
    def worn():
        b = stored('wolf')[0].get('equipment', {}).get('body'); return b and (b['id'][10:], b.get('components', {}).get('minecraft:damage', 0))
    names = lambda: {k[10:] for k, _ in heard()}
    hold('wolf_armor'); click('wolf'); check('the armor is on', worn() == ('wolf_armor', 0) and left() == [], (worn(), left())); G.look(0, 20); G.shot('wolf_armor')
    cmd('damage @e[type=wolf,limit=1] 20 minecraft:mob_attack'); G.wait(12); e = ents('wolf')[0]; w = worn()
    check('it takes the hit', e['health'] == 20 and w == ('wolf_armor', 19), (e, w)); check('one hears it', {'item.armor.equip_wolf', 'item.wolf_armor.damage', 'item.wolf_armor.crack'} <= names(), names()); q = ents('wolf')[0]['pos']; G.send('tp %f %d %f' % (q[0], Y + 1, max(1.5, q[2] - 2.5))); G.wait(1); q = ents('wolf')[0]['pos']; G.aim(q[0], q[1] + .5, q[2]); G.wait(1); G.shot('wolf_armor_cracked')
    cmd('data merge entity @e[type=wolf,limit=1] {Sitting:1b}'); G.wait(2); hold('armadillo_scute', 3); click('wolf'); w = worn(); check('a scute mends an eighth', w == ('wolf_armor', 11) and left() == [('armadillo_scute', 2)], (w, left()))
    again(); G.wait(3); check('and it is there again', worn() == ('wolf_armor', 11), worn())
    hold('shears'); click('wolf'); G.wait(3); got = [i for i, _ in left()] + [i for i, _ in drops()]
    check('shears take it off', worn() is None and 'wolf_armor' in got and [d for i, _, d in G.inv().values() if 'shears' in i] == [1], (worn(), got, G.inv()))
    check('which counts as an advancement', advanced('husbandry/remove_wolf_armor'))
    cmd('kill @e[type=item]'); hold('wolf_armor[dyed_color=3447003]'); click('wolf'); G.wait(3); dye = lambda: stored('wolf')[0].get('equipment', {}).get('body', {}).get('components', {}).get('minecraft:dyed_color')
    check('a dyed one keeps its colour', worn() == ('wolf_armor', 0) and dye() == 3447003, (worn(), dye())); G.look(0, 20); G.shot('wolf_armor_dyed'); again(); G.wait(3); check('in the save too', dye() == 3447003, dye())
    hold('shears'); click('wolf'); G.wait(3); check('and comes off again', worn() is None, worn())
    cmd('kill @e[type=item]'); hold('wolf_armor'); click('wolf'); cmd('damage @e[type=wolf,limit=1] 200 minecraft:mob_attack'); G.wait(12); G.shot('wolf_armor_broken')
    check('a great blow breaks it, not the wolf', worn() is None and len(ents('wolf')) == 1 and ents('wolf')[0]['health'] == 20, (worn(), ents('wolf')))
    hold('wolf_armor'); click('wolf'); cmd('kill @e[type=wolf]'); G.wait(5); check('it falls when the wolf dies', ('wolf_armor', 1) in drops(), drops())


def cube1():
    print('-- sulfur cube: hops, eats, swallows, shears, bucket')
    fresh(); G.send('sounds'); summon('sulfur_cube', 6.5, 12.5); summon('sulfur_cube', 10.5, 12.5, '{Size:0,Age:-24000}'); hold('stick')
    G.wait(8); G.look(0, 25); G.shot('cube'); at = {e['id']: e['pos'] for e in ents('sulfur_cube')}; G.wait(300); now = {e['id']: e['pos'] for e in ents('sulfur_cube')}
    check('both hop about', len(at) == 2 and all(abs(at[i][0] - now[i][0]) + abs(at[i][2] - now[i][2]) > .5 for i in at), (at, now))
    names = {k for k, _ in heard()}; check('heard big and small', any('sulfur_cube.' in k and 'small' not in k for k in names) and any('small_sulfur_cube.' in k for k in names), names)
    e = sorted(stored('sulfur_cube'), key=lambda e: e['Size']); check('sizes and health', [(a['Size'], a['Health']) for a in e] == [(0, 4.0), (1, 8.0)] or [(a['Size'], a['Health']) for a in e] == [(0, 4.0), (0, 4.0)], [(a['Size'], a['Health'], a['Age']) for a in e])
    fresh('survival'); summon('sulfur_cube', 8.5, 7.5, '{NoAI:1b,Size:0,Age:-24000}'); hold('slime_ball', 3); a = cube()['Age']; click('sulfur_cube', up=.2); b = cube()['Age']
    check('a slime ball grows a small one by a tenth', left() == [('slime_ball', 2)] and 2300 <= b - a <= 2500, (a, b, left()))
    cmd('kill @e[type=!player]'); G.wait(25); summon('sulfur_cube', 8.5, 7.5, '{Size:1,Age:0,NoAI:1b}'); hold('dirt', 3); click('sulfur_cube'); e = cube()
    check('a big one swallows dirt', inside(e) == 'dirt' and left() == [('dirt', 2)], (e, left())); G.look(0, 25); G.shot('cube_dirt')
    click('sulfur_cube'); check('but not twice', left() == [('dirt', 2)], left())
    hold('magma_block'); click('sulfur_cube'); G.wait(15); e = cube(); check('another one takes its place', inside(e) == 'magma_block' and 'dirt' in str(drops()) + str(left()), (e, left(), drops())); G.shot('cube_magma')
    hold('shears'); click('sulfur_cube'); e = cube(); check('shears get it out', inside(e) == '' and [d for _, _, d in G.inv().values() if d] == [1] and e['pickup_timer'] == 100, (e, G.inv()))
    cmd('kill @e[type=item]'); hold('tnt'); click('sulfur_cube'); cmd('data merge entity @e[type=sulfur_cube,limit=1] {CustomName:"Blob",Health:5f}'); hold('bucket'); click('sulfur_cube'); G.wait(3)
    check('it fits into a bucket', left() == [('sulfur_cube_bucket', 1)] and not ents('sulfur_cube'), (left(), ents('sulfur_cube'))); G.shot('cube_bucket')
    G.send('tp 8.5 %d 4.5' % (Y + 1)); G.aim(8.5, Y + 1, 7.5); G.click(RIGHT); G.wait(5); e = stored('sulfur_cube')
    check('and comes out as it was', len(e) == 1 and inside(e[0]) == 'tnt' and e[0]['Health'] == 5 and 'Blob' in str(e[0].get('CustomName')) and e[0]['from_bucket'] == 1 and e[0].get('NoAI') == 1, e)
    a = cube(); again(); G.wait(3); b = cube(); keys = ('Size', 'Health', 'Age', 'from_bucket', 'fuse', 'equipment', 'CustomName', 'pickup_timer')
    check('and stays so in the save', all(a.get(k) == b.get(k) for k in keys), [(k, a.get(k), b.get(k)) for k in keys]); G.shot('cube_again')


def cube2():
    print('-- sulfur cube: blows, bounces, picks up, splits, burns')
    fresh('survival'); G.send('sounds'); summon('sulfur_cube', 8.5, 6.5, '{Size:1,Age:0,Rotation:[0f,0f],equipment:{body:{id:"minecraft:oak_planks",count:1}}}'); G.wait(12); hold('stick')
    e = ents('sulfur_cube')[0]; G.send('tp 8.5 %d 4.2' % (Y + 1)); G.wait(1); G.aim(e['pos'][0], e['pos'][1] + .4, e['pos'][2]); G.click(LEFT); track = []
    for _ in range(40): G.wait(1); e = ents('sulfur_cube')[0]; track.append(e['pos'][1:])
    check('a blow sends it away unharmed', e['health'] == 8 and track[-1][1] > 8, (e, track))
    ys = [t[0] for t in track]; tops = sum(1 for a, b, c in zip(ys, ys[1:], ys[2:]) if a < b >= c); check('it bounces more than once', tops >= 2, ys)
    G.wait(3); names = {k for k, _ in heard()}; check('the hit and the bounce are heard', {'minecraft:entity.sulfur_cube.bouncy.hit', 'minecraft:entity.sulfur_cube.bounce'} <= names, names)
    fresh('survival'); summon('sulfur_cube', 8.5, 12.5, '{Size:1,Age:0}'); cmd('summon item 11.5 %d 14.5 {Item:{id:"minecraft:oak_planks",count:3},PickupDelay:0}' % (Y + 1))
    check('it goes for planks and swallows one', until(lambda: inside(cube()) == 'oak_planks', 2400, 60), cube()); check('two stay', ('oak_planks', 2) in drops(), drops())
    cmd('data merge entity @e[type=sulfur_cube,limit=1] {CustomName:"Blob"}'); cmd('kill @e[type=sulfur_cube]'); G.wait(30); e = stored('sulfur_cube')
    check('two small ones come out of it', [(a['Size'], a['Age'] < 0, inside(a), 'Blob' in str(a.get('CustomName'))) for a in e] == [(0, True, '', True)] * 2, e); check('and its block', sum(n for i, n in drops() if i == 'oak_planks') == 3, drops())
    G.look(0, 20); G.shot('cube_split')
    fresh('survival'); summon('pig', 8.5, 10.5, '{NoAI:1b}'); summon('sulfur_cube', 8.9, 10.5, '{Size:1,Age:0,equipment:{body:{id:"minecraft:magma_block",count:1}}}'); G.wait(25)
    check('a hot one burns a pig', ents('pig')[0]['health'] < 10, ents('pig')); h = G.vit(); e = ents('sulfur_cube')[0]['pos']; G.send('tp %f %d %f' % (e[0], Y + 1, e[2] - .9)); G.wait(6)
    check('and a player that touches it', G.vit() != h, (h, G.vit()))


def cube3():
    print('-- sulfur cube: TNT, redstone, dispensers')
    W = Y + 1
    fresh('survival'); summon('sulfur_cube', 8.5, 12.5, '{Size:1,Age:0,equipment:{body:{id:"minecraft:tnt",count:1}}}'); G.wait(2); hold('flint_and_steel'); click('sulfur_cube'); G.send('tp 2 %d 2' % W); e = cube()
    check('flint lights the TNT in it', 60 < e['fuse'] < 120 and [d for _, _, d in G.inv().values()] == [1] and e.get('Invulnerable') == 1, (e, G.inv())); G.wait(10); G.look(-35, 15); G.shot('cube_lit')
    G.wait(110); check('it blew up, without young', not ents('sulfur_cube'), ents('sulfur_cube')); check('and left a hole', any(BLK.name(G.state(8 + a, Y, 12 + b)) == 'air' for a in (-1, 0, 1) for b in (-1, 0, 1))); G.shot('cube_hole')
    fresh(); summon('sulfur_cube', 8.5, 12.5, '{Size:1,Age:0,equipment:{body:{id:"minecraft:tnt",count:1}}}'); G.wait(3); p = [e for e in ents('sulfur_cube') if e['health'] > 0][0]['pos']
    for a in (-1, 0, 1):
        for b in (-1, 0, 1): block(int(p[0]) + a, Y, int(p[2]) + b, 'redstone_block')
    G.wait(6); lit = [e for e in stored('sulfur_cube') if e['Health'] > 0]; check('redstone lights it', len(lit) == 1 and lit[0]['fuse'] > 0, lit); cmd('kill @e[type=sulfur_cube]')
    def shoot(item, tag='', n=1):
        """A dispenser at 6 that looks east at the cube at 7 and gets a pulse"""
        block(6, W, 10, 'dispenser[facing=east]{Items:[{Slot:0b,id:"minecraft:%s",count:%d}]}' % (item, n)); block(5, W, 10, 'redstone_block'); G.wait(12); block(5, W, 10, 'air'); G.wait(4)
        return boxes().get((6, W, 10))
    fresh('survival'); summon('sulfur_cube', 7.5, 10.5, '{Size:1,Age:0,NoAI:1b}')
    r = shoot('white_wool', n=2); check('a dispenser feeds it', inside(cube()) == 'white_wool' and r == {0: ('white_wool', 1)}, (cube(), r))
    r = shoot('tnt'); check('TNT too, and the wool comes out', inside(cube()) == 'tnt' and not r and ('white_wool', 1) in drops() and not ents('tnt'), (cube(), r, drops())); G.look(0, 25); G.shot('cube_dispenser')
    cmd('kill @e[type=item]'); shoot('shears'); check('and shears it', inside(cube()) == '' and ('tnt', 1) in drops(), (cube(), drops()))
    cmd('kill @e[type=item]'); shoot('tnt'); shoot('flint_and_steel'); e = cube(); check('and lights it', e['fuse'] > 60 and inside(e) == 'tnt', e); G.wait(130); check('which blows up', not ents('sulfur_cube'), ents('sulfur_cube'))


def thrown1():
    print('-- what the player throws and an animal takes counts: a sulfur cube with TNT')
    fresh('survival'); summon('sulfur_cube', 8.5, 12.5, '{Size:1,Age:0}')
    cmd('summon item 8.5 %d 12.5 {Item:{id:"minecraft:tnt",count:1},PickupDelay:0}' % (Y + 1)); check('a cube takes TNT that lay there', until(lambda: inside(cube()) == 'tnt', 1200, 20), cube())
    check('that does not count', not advanced('husbandry/uh_oh'))
    cmd('kill @e[type=!player]'); G.wait(25); cmd('kill @e[type=!player]'); hold('tnt', 2); G.look(0, 0); G.tap(KEY_Q); G.wait(3); check('one TNT is thrown', left() == [('tnt', 1)] and ('tnt', 1) in drops(), (left(), drops()))
    G.send('tp 2 %d 2' % (Y + 1)); summon('sulfur_cube', 8.5, 12.5, '{Size:1,Age:0}'); check('a cube takes it', until(lambda: inside(cube()) == 'tnt', 1200, 20), (cube(), drops())); check('and that counts', advanced('husbandry/uh_oh')); G.shot('thrown')


def lead1():
    print('-- on a lead: mooshroom, pets, armadillo, bee, copper golem')
    W = Y + 1; tie = 'leash:[I;12,%d,12]' % W; at = lambda k: ents(k)[0]['pos']; post = lambda k: math.hypot(at(k)[0] - 12.5, at(k)[2] - 12.5)
    fresh('survival'); block(12, W, 12, 'oak_fence'); summon('mooshroom', 10.5, 10.5, '{NoAI:1b,Silent:1b,Age:3000,%s}' % tie); G.wait(3); hold('shears')
    click('mooshroom', up=.8); G.wait(3); m = stored('mooshroom')
    check('shears cut the lead first', len(m) == 1 and 'leash' not in m[0] and not ents('cow') and ('lead', 1) in drops() + left(), (m, drops(), left()))
    click('mooshroom', up=.8, done=lambda: ents('cow')); c = stored('cow'); check('and then make a cow of it', len(c) == 1 and 'leash' not in c[0], c)
    check('is as silent, and its breeding pause goes on', c and c[0].get('Silent') == 1 and 2000 < c[0].get('Age', 0) < 3000, c)
    fresh(); own = mine(); G.send('tp 2.5 %d 2.5' % W); summon('wolf', 21.5, 21.5, '{Tame:1b,%s}' % own)
    check('a free wolf comes to its owner', until(lambda: math.dist(at('wolf'), G.pos()) < 6, 300), at('wolf'))
    fresh(); block(12, W, 12, 'oak_fence'); G.send('tp 1.5 %d 1.5' % W); summon('wolf', 13.5, 13.5, '{Tame:1b,%s,%s}' % (own, tie)); G.wait(5); G.wait(300)
    check('one that is tied up stays there', post('wolf') < 7.5 and stored('wolf')[0].get('leash') == [12, W, 12], (at('wolf'), stored('wolf'))); G.look(-45, 15); G.shot('lead_wolf')
    fresh('survival'); low(); block(12, W, 12, 'oak_fence'); summon('parrot', 11.5, 11.5, '{%s,%s}' % (own, tie)); G.wait(110)
    for _ in range(20): p = at('parrot') if ents('parrot') else G.pos(); G.send('tp %f %d %f' % (p[0], W, p[2])); G.wait(5)
    check('a tied parrot does not go onto the shoulder', len(ents('parrot')) == 1, me().get('ShoulderEntityLeft'))
    fresh(); block(12, W, 12, 'oak_fence'); summon('armadillo', 11.5, 11.5, '{%s}' % tie); summon('zombie', 13.5, 11.5, '{NoAI:1b,equipment:{head:{id:"minecraft:iron_helmet"}}}')
    st = []; until(lambda: st.append(stored('armadillo')[0]['state']), 200, 20)
    check('an armadillo on a lead does not roll up', set(st) == {'idle'}, st)
    fresh(); block(12, W, 12, 'oak_fence'); summon('bee', 10.5, 8.5, '{NoAI:1b,%s}' % tie, W + 1)
    G.wait(5); check('the bee hangs on the fence', stored('bee')[0].get('leash') == [12, W, 12], stored('bee'))
    cmd('kill @e[type=!player]'); G.wait(24); cmd('kill @e[type=!player]'); block(10, W + 1, 10, 'bee_nest[facing=north]'); summon('bee', 10.5, 8.5, '{HasNectar:1b,hive_pos:[I;10,%d,10],%s}' % (W + 1, tie), W + 1)
    check('one with nectar goes into its nest', until(lambda: not ents('bee'), 1500, 10), ents('bee')); G.wait(3); check('and leaves the lead outside', drops() == [('lead', 1)], drops())
    fresh(); block(8, W, 12, 'oak_fence'); block(5, W, 10, 'copper_chest{Items:[{Slot:0b,id:"minecraft:cobblestone",count:20}]}'); block(11, W, 10, 'chest')
    summon('copper_golem', 8.5, 10.5, '{leash:[I;8,%d,12]}' % W); G.wait(1500); b = boxes()
    check('a golem on a lead carries nothing', b.get((5, W, 10)) == {0: ('cobblestone', 20)} and not mouth(stored('copper_golem')[0]), (b, stored('copper_golem')))
    for rule, want in (('true', [('lead', 1)]), ('false', [])):
        fresh(); cmd('gamerule entity_drops ' + rule); block(12, W, 12, 'oak_fence'); summon('copper_golem', 10.5, 10.5, '{NoAI:1b,weather_state:"oxidized",next_weather_age:1L,%s}' % tie)
        G.wait(5); check('it turns into a statue', until(lambda: not ents('copper_golem'), 4000, 20), ents('copper_golem')); G.wait(3); check('entity_drops %s: leads that fall' % rule, drops() == want, drops())
    cmd('gamerule entity_drops true')


def cat1():
    print('-- a cat and its sleeping owner')
    W = Y + 1; at = lambda: ents('cat')[0]['pos']; fresh('survival'); own = mine(); cmd('gamerule advance_time true')
    block(12, W, 11, 'red_bed[part=foot,facing=south]'); block(12, W, 12, 'red_bed[part=head,facing=south]')
    summon('cat', 16.5, 8.5, '{Tame:1b,%s}' % own); gifts = []; seen = 0; G.tap(96)          # from behind, so that the bed is in the picture
    for night in range(12):
        cmd('time set 14000'); cmd('clear'); G.send('tp 12.5 %d 9.5' % W); G.wait(3); G.aim(12.5, W + .5, 11.3); G.wait(1); G.click(RIGHT); G.wait(5)
        if not night: check('the player sleeps', abs(G.pos()[2] - 12.5) < .1, G.pos())
        came = until(lambda: math.dist(at(), G.pos()) < 1.6, 80, 4)
        if not night: check('the cat comes to the foot of the bed', came, (at(), G.pos())); G.wait(25); G.shot('cat_bed')
        G.wait(110); check('morning %d: up again' % night, abs(G.pos()[2] - 12.5) > .1 or abs(G.pos()[0] - 12.5) > .1, G.pos())
        G.wait(5); got = drops() + left(); print('   ', drops(), left(), at()); gifts.append(got)     # one that falls beside the bed is picked up at once
        if drops() and not seen: G.shot('cat_gift'); seen = 1
        cmd('kill @e[type=item]')
    check('one thing at most a morning', all(len(g) < 2 and (not g or g[0][1] == 1) for g in gifts), gifts)
    n = sum(map(len, gifts)); check('seven mornings of ten bring something', 5 <= n <= 11, (n, gifts))      # outside that by chance: 1 in 40
    G.wait(40); check('and it stands or walks about', len(ents('cat')) == 1, ents('cat'))
    G.tap(96); G.tap(96); cmd('gamerule advance_time false')


def cat2():
    print('-- how the cat lies there: a picture in the light')
    W = Y + 1; fresh('survival'); own = mine(); cmd('gamerule advance_time true'); cmd('effect give @s minecraft:night_vision infinite 0 true')
    block(12, W, 11, 'red_bed[part=foot,facing=south]'); block(12, W, 12, 'red_bed[part=head,facing=south]')
    summon('cat', 14.5, 8.5, '{Tame:1b,%s}' % own); cmd('time set 14000'); G.send('tp 12.5 %d 9.5' % W); G.wait(3); G.aim(12.5, W + .5, 11.3); G.wait(1); G.click(RIGHT); G.wait(5)
    lies = lambda: math.dist(ents('cat')[0]['pos'], G.pos()) < 1.6; check('it comes', until(lies, 60, 4), (ents('cat'), G.pos()))
    G.wait(24); G.tap(122); G.tap(96); G.wait(1); G.shot('cat_lies_back'); G.tap(96); G.wait(1); G.shot('cat_lies_front'); check('still there', lies(), ents('cat'))
    G.tap(96); G.tap(122); cmd('effect clear @s'); cmd('gamerule advance_time false')


try:
    G.ready()
    for n in PARTS: globals()[n]()
    G.quit()
finally:
    G.kill()
    shutil.rmtree(WORLD, ignore_errors=True)
print('%d failed' % len(bad))
sys.exit(1 if bad else 0)
