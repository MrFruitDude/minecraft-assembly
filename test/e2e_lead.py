"""Leads in the real test build, with the keys and buttons of a player, on a stone floor in the air.
usage: E2E_BIN=<copy of the test build> e2e_lead.py OUTDIR [PART..]     exit 0 when every check passed
Parts: force hand fence mobs boat no shears save late.  The numbers of `force` are those of a 26.4.1 server, which Horizon keeps in
mobs/leash/fence_leash_force_tests.rs. Leads are counted everywhere: in the hand, on the ground, on mobs, over saves and kills."""
import glob, gzip, math, os, shutil, struct, sys, time, zlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1])
PARTS = [p for p in sys.argv[2:] if p] or ['force', 'hand', 'fence', 'mobs', 'boat', 'no', 'shears', 'rules', 'save', 'late']
bad, Y, T0 = [], 200, time.time()
S = Y + 1
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
WORLD = os.path.join(OUT, 'world')
B = Blocks()
STILL = 'NoAI:1b,PersistenceRequired:1b,'


def check(name, ok, seen=''):
    print('%5.1f %s  %s%s' % (time.time() - T0, 'ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % str(seen)[:500]), flush=True)
    if not ok: bad.append(name)
def cmd(line, n=1): G.send('chat /' + line); G.wait(n)
def until(what, limit, step=2):
    for n in range(0, limit, step):
        if what(): return n
        G.wait(step)
    return None
def plain(v):
    if isinstance(v, tuple): v = v[1]
    if isinstance(v, dict): return {n: plain(x) for n, x in v.items()}
    return [plain(x) if isinstance(x, tuple) else x for x in v] if isinstance(v, list) else v
def saved():
    """every entity of the region files"""
    r = []
    for f in glob.glob(os.path.join(WORLD, '**', 'entities', '*.mca'), recursive=True):
        b = open(f, 'rb').read()
        for i in range(1024 if len(b) >= 8192 else 0):
            at = struct.unpack_from('>I', b, i * 4)[0] >> 8
            if not at: continue
            n, = struct.unpack_from('>I', b, at * 4096)
            r += plain(nbtfile.read(zlib.decompress(b[at * 4096 + 5:at * 4096 + 4 + n]))).get('Entities', [])
    return r
def ropes(): return {e['Tags'][0]: e['leash'] for e in saved() if 'leash' in e and e.get('Tags')}
def start(name, *args):
    g = Game(OUT, WORLD, *args, name=name); g.ready(); g.send('spawning 0'); return g
def reopen(name, how='quit'):
    global G
    if how == 'quit': check('saved and closed (%s)' % name, G.quit() == 0)
    else: G.send('save'); G.wait(5); G.ready(); G.kill()
    G = start(name)
    until(lambda: ents('pig'), 300, 5)


def fresh(mode='survival'):
    G.input(0); G.buttons(0)
    cmd('gamemode creative'); cmd('tp @s 8.5 %d 0.5' % S)
    cmd('kill @e[type=!player]', 25); cmd('kill @e[type=!player]', 5)
    cmd('fill -8 %d -16 48 %d 24 air' % (S, S + 4)); cmd('clear'); cmd('gamemode ' + mode, 3); G.tap(DIGITS[0])
def pig(tag, x, z=6.5, nbt=STILL, kind='pig'): cmd('summon minecraft:%s %s %d %s {%sTags:["%s"]}' % (kind, x, S, z, nbt, tag))
def give(what, n=1): cmd('give @s minecraft:%s %d' % (what, n), 2)
def use(x, y, z, wait=3): G.aim(x, y, z); G.wait(1); G.click(RIGHT); G.wait(wait)
def ents(kind=None): return [e for e in G.ents(kind) if e['pos'][1] > Y - 3]        # animals live on the ground far below
def click(kind, n=0, up=.4):
    """from two blocks away: a hand reaches three"""
    e = ents(kind)[n]['pos']; cmd('tp @s %f %d %f' % (e[0], S, e[2] - 2.2)); e = ents(kind)[n]['pos']; use(e[0], e[1] + up, e[2])
def post(): cmd('tp @s 11.5 %d 1.3' % S); use(11.5, S + .8, 3.5)
def at(kind, n=0): e = ents(kind); return e[n]['pos'] if len(e) > n else None
def yes(line):
    """does this /execute reach its end?"""
    cmd('setblock 0 %d -30 stone' % Y, 1); cmd('execute %s run setblock 0 %d -30 gold_block' % (line, Y), 2)
    return B.name(G.state(0, Y, -30)) == 'gold_block'
def held(tag, by): return yes('as @e[tag=%s,limit=1] on leasher if entity @s[type=minecraft:%s]' % (tag, by))
def leads():
    """all that lie about come into the bag: how many leads there are now"""
    cmd('gamemode survival'); cmd('tp @e[type=item,x=-60,y=195,z=-60,dx=160,dy=25,dz=160] @s'); G.wait(45); return G.count('lead')
def items(): return len(ents('item'))
def sneak(on): G.input(SNEAK if on else 0); G.wait(2)


# ---------------------------------------------------------------- the pull of a 26.4.1 server
def force():
    fresh('creative'); cmd('tp @s 28.5 %d 8.5' % S)
    for x in (8, 40): cmd('setblock %d %d 0 oak_fence' % (x, S))
    N = 'NoAI:1b,PersistenceRequired:1b,Health:10f,Rotation:[0f,0f],Motion:[0d,0d,0d],leash:[I;%d,201,0],'
    pig('taut', '16.5', '0.5', N % 8); T = ['taut'] * 7
    for i in range(7):
        G.send('chat /data modify storage lead:t m%d set from entity @e[tag=taut,limit=1] Motion' % i)
        G.send('chat /data modify storage lead:t y%d set from entity @e[tag=taut,limit=1] Rotation' % i); G.wait(1)
    pig('slack', '43.5', '0.5', N % 40); G.wait(6)
    G.send('chat /data modify storage lead:t slack set from entity @e[tag=slack,limit=1] Motion'); G.wait(2)
    check('the knot is there', len(ents('leash_knot')) == 2, ents())
    e = at('leash_knot')
    check('in the middle of the fence', e and e[0] % 1 == .5 and abs(e[1] - S - .375) < .006 and e[2] == .5, e)      # printed with two digits
    G.aim(16, S, .5); G.wait(2); G.shot('force')
    reopen('force2')
    d = {}
    for f in glob.glob(os.path.join(WORLD, '**/command_storage*.dat'), recursive=True) + glob.glob(os.path.join(WORLD, '**/lead/*.dat'), recursive=True):
        d = plain(nbtfile.read(gzip.decompress(open(f, 'rb').read())))['data'].get('contents', {}).get('t', d)
    m = [d.get('m%d' % i) for i in range(7)]; y = [d.get('y%d' % i, [None])[0] for i in range(7)]
    want = {1: ([-0.48261553211124286, 0.0, -0.027147122962104232], 9.049041), 2: ([-0.8951502207101971, 0.0, -0.05025718128089012], 25.982414),
            5: ([-1.7079170557947108, 0.0, -0.0728594131259877], 100.52992)}
    k = m.index(want[1][0]) - 1 if want[1][0] in m else None
    check('the first tick pulls as vanilla\'s', k is not None, m)
    if k is not None:
        for t, (v, a) in want.items():
            check('motion after tick %d to the last bit' % t, m[t + k] == v, m[t + k])
            check('and its yaw', abs(y[t + k] - a) < 1e-5, y[t + k])
    check('a slack one is left alone', d.get('slack') == [0.0, 0.0, 0.0], d.get('slack'))


# ---------------------------------------------------------------- by hand
def hand():
    fresh(); pig('a', '8.5', '3.5'); give('lead', 2)
    click('pig')
    check('a click with a lead takes the pig', held('a', 'player'))
    check('one lead is gone', G.count('lead') == 1, G.inv())
    G.wait(3); G.shot('held')
    cmd('clear'); click('pig')
    check('a click with the empty hand lets go', not held('a', 'player'))
    check('and the lead falls', leads() == 1, (ents(), G.inv()))
    fresh(); pig('a', '8.5', '4.5', 'PersistenceRequired:1b,'); give('lead'); click('pig')
    check('a pig with a mind too', held('a', 'player'))
    cmd('tp @s 17.5 %d 4.5' % S, 1); far = at('pig')
    n = until(lambda: math.dist(at('pig'), G.pos()) < 6.5, 200)
    check('it comes along', n is not None, (far, at('pig'), G.pos()))
    check('without a new lead', held('a', 'player') and G.count('lead') == 0 and items() == 0, ents())
    p = at('pig'); cmd('tp @s %f %d 4.5' % (p[0] + 14, S), 3)
    check('beyond twelve blocks it tears', not held('a', 'player'), (at('pig'), G.pos()))
    check('and lies on the ground, once', items() == 1 and leads() == 1, (ents(), G.inv()))
    fresh('creative'); pig('a', '8.5', '3.5'); give('lead'); click('pig'); click('pig')
    check('in creative nothing falls', items() == 0 and not held('a', 'player') and G.count('lead') == 1, (ents(), G.inv()))


# ---------------------------------------------------------------- fences
def three(knot=True):
    fresh(); cmd('setblock 11 %d 3 oak_fence' % S); give('lead', 3)
    for i, x in enumerate((6.5, 8.5, 10.5)): pig('p%d' % i, str(x), '3.5')
    for i in range(3): click('pig', i)
    cmd('clear')
    if knot: post()
def fence():
    three()
    check('one knot for three', len(ents('leash_knot')) == 1 and all(held('p%d' % i, 'leash_knot') for i in range(3)), ents())
    G.aim(9, S + .5, 4.5); G.wait(2); G.shot('fence')
    cmd('tp @s 11.5 %d 1.3' % S); k = at('leash_knot'); use(k[0], k[1] + .2, k[2])
    check('a click on the knot takes them back', all(held('p%d' % i, 'player') for i in range(3)))
    check('and the knot goes', not ents('leash_knot'), ents())
    post()
    check('and on again', all(held('p%d' % i, 'leash_knot') for i in range(3)) and len(ents('leash_knot')) == 1, ents())
    pig('q', '9.5', '2.5'); give('lead'); click('pig', 3); post()
    check('a fourth comes to the same knot', len(ents('leash_knot')) == 1 and held('q', 'leash_knot'), ents())
    k = at('leash_knot'); G.aim(k[0], k[1] + .2, k[2]); G.wait(1); G.click(LEFT); G.wait(4)
    check('a blow at the knot', not ents('leash_knot') and not held('p0', 'leash_knot'), ents())
    check('gives four leads', leads() == 4, (ents(), G.inv()))
    three(); cmd('setblock 11 %d 3 air' % S)
    n = until(lambda: not any(held('p%d' % i, 'leash_knot') for i in range(3)), 140, 5)
    print('      without its fence the knot %s after %s ticks: %s' % ('went' if n is not None else 'stayed', n, ents()))
    if n is not None: check('and three leads lie there', leads() == 3, (ents(), G.inv()))
    three(); cmd('kill @e[type=leash_knot]', 5)
    check('a killed knot lets go of three leads', leads() == 3 and not ents('leash_knot'), (ents(), G.inv()))
    three(knot=False); give('stone'); post()
    check('with something else in the hand as well', held('p0', 'leash_knot'), ents())


# ---------------------------------------------------------------- mobs hold mobs
def mobs():
    fresh(); give('lead', 2); pig('a', '6.5', '3.5'); pig('b', '8.5', '4.5'); cmd('summon minecraft:cow 10.5 %d 3.5 {%sTags:["c"]}' % (S, STILL))
    click('pig', 0); click('pig', 1); sneak(True); click('cow', up=.8); sneak(False)
    check('sneaking hands both to the cow', held('a', 'cow') and held('b', 'cow'), ents())
    check('nothing falls', items() == 0 and G.count('lead') == 0, (ents(), G.inv()))
    G.aim(8.5, S + .5, 4); G.wait(2); G.shot('mobs')
    cmd('kill @e[type=cow]', 25)
    check('without the cow they are free', not held('a', 'cow') and not held('b', 'cow'))
    check('and two leads lie there', leads() == 2, (ents(), G.inv()))


def boat():
    fresh(); give('lead'); cmd('summon minecraft:oak_boat 8.5 %d 4.5 {Tags:["a"]}' % S, 5)
    sneak(False); click('oak_boat', up=.2)
    check('a boat takes a lead', held('a', 'player') and G.count('lead') == 0, (G.inv(), G.pos()))
    p = at('oak_boat'); cmd('tp @s 8.5 %d %f' % (S, p[2] - 9)); G.wait(30); q = at('oak_boat')
    check('it slides along', q[2] < p[2] - .3, (p, q, G.pos())); G.aim(*q); G.wait(2); G.shot('boat')
    cmd('kill @e[type=oak_boat]', 5)
    check('gone, its lead is there', leads() == 1, (ents(), G.inv()))
    fresh(); give('lead'); cmd('summon minecraft:oak_boat 8.5 %d 4.5 {Tags:["a"]}' % S, 5); pig('p', '6.5', '3.5'); click('pig')
    sneak(True); click('oak_boat', up=.2); sneak(False)
    check('a boat holds a pig', held('p', 'oak_boat'), ents())
    fresh(); cmd('setblock 11 %d 3 oak_fence' % S); give('lead'); cmd('summon minecraft:oak_boat 8.5 %d 4.5 {Tags:["a"]}' % S, 5)
    click('oak_boat', up=.2); post()
    check('and hangs on a fence', held('a', 'leash_knot'), ents())


def no():
    for kind in ('villager', 'zombie', 'turtle', 'panda', 'wandering_trader', 'bat', 'iron_golem', 'cow', 'wolf', 'fox', 'bee', 'squid', 'hoglin'):
        cmd('kill @e[type=!player]', 2); fresh('creative'); cmd('gamemode survival'); give('lead', 1)
        pig('a', '8.5', '3.0', STILL + 'Invulnerable:1b,', kind); click(kind)
        G.tap(ESC) if G.screen() else None; G.wait(2)
        ok = kind in ('iron_golem', 'cow', 'wolf', 'fox', 'bee', 'squid', 'hoglin')
        check('%s: %s' % (kind, 'yes' if ok else 'no'), held('a', 'player') == ok and G.count('lead') == (0 if ok else 1), (G.inv(), ents()))


def shears():
    fresh(); give('lead'); pig('a', '8.5', '3.5'); click('pig'); give('shears'); G.tap(DIGITS[0])
    click('pig')
    check('shears cut it', not held('a', 'player'), G.inv())
    inv = list(G.inv().values())
    check('and wear by one', any(i == 'shears' and d == 1 for i, _, d in inv), inv)
    check('the lead falls', leads() == 1, (ents(), G.inv()))
    fresh(); give('lead'); pig('a', '8.5', '3.5'); click('pig')
    cmd('setblock 8 %d 3 dispenser[facing=up]{Items:[{Slot:0b,id:"minecraft:shears",count:1}]}' % Y, 3)
    cmd('setblock 8 %d 3 redstone_block' % (Y - 1), 10)
    check('a dispenser\'s too', not held('a', 'player') and leads() == 1, (ents(), G.inv()))
    cmd('setblock 8 %d 3 stone' % (Y - 1)); cmd('setblock 8 %d 3 stone' % Y)


def layout():
    fresh(); cmd('setblock 11 %d 3 oak_fence' % S); give('lead', 4)
    pig('fence', '10.5', '4.5'); pig('held', '6.5', '4.5'); pig('mine', '8.5', '4.5')
    cmd('summon minecraft:cow 4.5 %d 3.5 {%sTags:["cow"]}' % (S, STILL))
    click('pig', 0); post()
    click('pig', 1); sneak(True); click('cow', up=.8); sneak(False)
    click('pig', 2); G.wait(3)
def tied(): return held('fence', 'leash_knot'), held('held', 'cow'), held('mine', 'player')
def save():
    layout()
    check('one on the fence, one at the cow, one in the hand', tied() == (True, True, True) and G.count('lead') == 1, (tied(), G.inv()))
    for name, how in (('quit', 'quit'), ('kill', 'kill'), ('again', 'quit')):
        reopen(name, how)
        until(lambda: tied() == (True, True, True), 100, 10)
        r = ropes()
        check('%s: three in the file' % name, sorted(r) == ['fence', 'held', 'mine'], r)
        check('%s: the fence as its block' % name, r.get('fence') == [11, S, 3], r)
        check('%s: the others by who holds them' % name, all(len(r.get(k, {}).get('UUID', [])) == 4 for k in ('held', 'mine')), r)
        check('%s: all three are held again' % name, tied() == (True, True, True), (tied(), ents()))
        G.wait(120)
        check('%s: nothing fell, one in the bag' % name, items() == 0 and G.count('lead') == 1 and tied() == (True, True, True), (tied(), ents(), G.inv()))
        check('%s: one knot' % name, len(ents('leash_knot')) == 1, ents())
    check('no knot in the file', not [e for e in saved() if e['id'].endswith('leash_knot')])
    G.shot('save')


def late():
    fresh(); pig('orphan', '8.5', '5.5', STILL + 'leash:{UUID:[I;1,2,3,4]},')
    G.wait(90)
    check('it waits for its holder', items() == 0, ents())
    reopen('late2')
    check('the file keeps who it waits for', ropes().get('orphan') == {'UUID': [1, 2, 3, 4]}, ropes())
    n = until(lambda: items() or G.count('lead'), 200, 2)
    print('      after %s ticks' % n)
    G.wait(110)
    check('after a hundred ticks it lies there, once', leads() == 1, (ents(), G.inv()))
    reopen('late3'); G.wait(120)
    check('and only once', leads() == 1 and not ropes(), (ents(), G.inv(), ropes()))
    fresh(); cmd('execute positioned 8.5 %d 5.5 run summon minecraft:leash_knot ~ ~ ~' % S); G.wait(120)
    check('a summoned knot without a fence goes', not ents('leash_knot'), ents())


def rules():
    for off, want in ((None, 1), ('entity_drops', 0), ('block_drops', 1), ('mob_drops', 1)):
        fresh(); give('lead'); pig('a', '8.5', '3.5'); click('pig'); ok = held('a', 'player')
        if off: cmd('gamerule %s false' % off)
        cmd('kill @e[type=pig]', 25); n = leads()
        if off: cmd('gamerule %s true' % off)
        check('a led pig dies%s: %d lead' % (' without ' + off if off else '', want), ok and n == want, (ok, n, ents()))


G = start('first', '--seed', '42', '--creative')
G.send('tp 8.5 %d 0.5' % (Y + 12)); G.ready()
cmd('gamerule advance_time false'); cmd('time set noon'); cmd('difficulty easy'); cmd('gamerule random_tick_speed 0')
for x in (-32, 0, 32):
    for z in (-32, 0): cmd('fill %d %d %d %d %d %d minecraft:stone' % (x, Y, z, x + 31, Y, z + 31))
G.wait(10)
try:
    for p in PARTS:
        print('-- ' + p, flush=True)
        try: globals()[p]()
        except (TypeError, IndexError, KeyError) as e: check('%s went to its end' % p, False, '%s line %d' % (e, sys.exc_info()[2].tb_next.tb_lineno))
    check('it quits cleanly', G.quit() == 0)
except Dead as e:
    check('the game lives', False, e)
finally:
    G.kill()
print('%d checks failed: %s' % (len(bad), bad) if bad else 'all passed')
sys.exit(bool(bad))
