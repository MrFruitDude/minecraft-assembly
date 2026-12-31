"""Fishing in the real test build: cast, float, a bite, the catch, its experience, statistics and advancement, a cow on the hook, wear.
usage: E2E_BIN=<copy of the test build> e2e_fishing.py OUTDIR     exit 0 when every check passed"""
import glob, json, os, shutil, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1])
bad = []
Y = 200                                                             # the water's highest block
W = os.path.join(OUT, 'world')
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
G = Game(OUT, W, '--seed', '42', '--radius', '3', '--creative', name='fishing', size=(640, 360))


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)
def cmd(line): G.send('chat /' + line)
def rod(ench=''): cmd('item replace entity @s weapon.mainhand with minecraft:fishing_rod%s' % ench); G.wait(2)
def worn(): return [v[2] for v in G.inv().values() if v[0] == 'fishing_rod']
def hooks(): return G.ents('fishing_bobber')
def use(): G.buttons(RIGHT); G.wait(1); G.buttons(0); G.wait(5)     # the button may act again after four ticks


def bite(limit):
    """Waits until the hook floats, and then until it goes under at once: a bite pulls it down by a tenth of a block or more"""
    last, still = None, 0
    for n in range(limit):
        h = hooks()
        if not h: return None
        y = h[0]['pos'][1]
        if last is not None and still >= 3 and last - y > .1: return n
        still = still + 1 if last is not None and abs(y - last) < .05 else 0 if still < 3 else still
        last = y; G.wait(1)
    return None


try:
    G.ready(); G.send('spawning 0'); G.send('fly 1'); G.send('tp 5.5 %d -3.5' % (Y + 20)); G.ready()
    for c in ('gamerule send_command_feedback false', 'time set noon', 'weather clear', 'fill -6 %d -3 17 %d 24 minecraft:stone' % (Y - 4, Y),
              'fill -5 %d 3 16 %d 23 minecraft:water' % (Y - 3, Y), 'gamemode survival'): cmd(c)
    G.send('fly 0'); G.send('tp 5.5 %d 1.5' % (Y + 1)); G.ready(); G.wait(3); G.look(0, 0)

    # into the water
    rod('[enchantments={"minecraft:lure":3}]')
    use(); h = hooks(); check('a click casts one hook', len(h) == 1, h)
    if h: check('it flies away from the player', h[0]['pos'][2] > 3, h[0]['pos'])
    G.wait(60); h = hooks(); check('the hook still floats', len(h) == 1, h)
    if h: check('at the top of the water', Y + .4 < h[0]['pos'][1] < Y + 1.1, h[0]['pos'])
    G.shot('floats')
    use(); G.wait(1); check('a second click takes it in', not hooks(), hooks()); check('nothing caught: the rod is new', worn() == [0], worn())

    # until fish have come: treasure and junk tell nothing of the advancement
    FISH = {'cod', 'salmon', 'pufferfish', 'tropical_fish'}; caught = []; casts = 0; bites = 0; xp = 0
    before = G.vit()
    while bites < 4 and casts < 12:
        use(); casts += 1; n = bite(700)
        if n is None:
            if hooks(): use()
            continue
        bites += 1; was = G.count('fishing_rod'); have = {k: G.count(k) for k in {v[0] for v in G.inv().values()}}
        use(); G.wait(40)
        now = {k: G.count(k) for k in {v[0] for v in G.inv().values()}}
        caught += [k for k in now if now[k] > have.get(k, 0)]
    after = G.vit()
    print('      %d casts, %d bites, caught %s' % (casts, bites, caught))
    check('fish bite', bites == 4, (casts, bites)); check('every bite brings something to the player', len(caught) == bites, caught)
    check('a catch gives experience', (after['level'], after['xp']) > (before['level'], before['xp']), after)
    first = [v for v in G.inv().values() if v[0] == 'fishing_rod' and v[2] > 0]
    check('each catch wears the rod by one', any(v[2] == bites for v in first), G.inv())

    # a cow on the hook
    cmd('fill -5 %d 3 16 %d 23 minecraft:stone' % (Y - 3, Y)); cmd('kill @e[type=!player]'); rod(); G.wait(3)
    cmd('summon minecraft:cow 5.5 %d 7.5 {NoAI:0b}' % (Y + 1)); G.wait(2); cow = G.ents('cow')[0]['pos']; G.aim(cow[0], cow[1] + 1, cow[2]); G.wait(1)
    use(); G.wait(6); h, c = hooks(), G.ents('cow')
    check('the hook sits on the cow', bool(h and c) and all(abs(h[0]['pos'][i] - c[0]['pos'][i]) < .4 for i in (0, 2)) and abs(h[0]['pos'][1] - c[0]['pos'][1] - 1.12) < .1, (h, c))
    G.shot('cow')
    z = G.ents('cow')[0]['pos'][2]; use(); G.wait(6); c = G.ents('cow')
    check('the cow is pulled to the player', c[0]['pos'][2] < z - .3, (z, c)); check('a cow wears the rod by five', worn()[:1] == [5], G.inv()); check('and lives', c[0]['health'] == 10, c)
    # Horizon's resting hook is on the ground every other tick (no gravity on the ground, so no contact in the next): two or nothing
    cmd('kill @e[type=minecraft:cow]'); G.look(0, 60); wear = []
    for n in (15, 16):
        rod(); use(); G.wait(n); h = hooks(); use(); G.wait(1); wear += worn()[:1]
        check('on the ground it lies', len(h) == 1 and abs(h[0]['pos'][1] - Y - 1) < .02, h)
    check('from the ground it wears by two, every other tick', sorted(wear) == [0, 2], wear)

    # other hand; put away; a selector finds it
    G.look(0, 0); use(); check('a selector finds the hook', len(hooks()) == 1, hooks()); cmd('kill @e[type=minecraft:fishing_bobber]'); G.wait(2); check('kill takes the hook', not hooks(), hooks())
    use(); G.wait(1); n = len(hooks())
    if n == 0: use(); n = len(hooks())
    cmd('item replace entity @s weapon.mainhand with minecraft:air'); G.wait(3); check('without the rod the hook goes', n == 1 and not hooks(), (n, hooks()))
    cmd('item replace entity @s weapon.offhand with minecraft:fishing_rod'); G.wait(2); use(); check('the other hand casts too', len(hooks()) == 1, hooks())
    # the world is closed with the hook out: it is not in the file
    G.quit()
    st = json.load(open(glob.glob(W + '/**/stats/*.json', recursive=True)[0]))['stats']
    check('statistic: fish caught', st.get('minecraft:custom', {}).get('minecraft:fish_caught') == sum(k in FISH for k in caught), (st.get('minecraft:custom'), caught))
    check('statistic: rod used', st.get('minecraft:used', {}).get('minecraft:fishing_rod', 0) >= casts + 3, st.get('minecraft:used'))
    if any(k in FISH for k in caught):
        adv = json.load(open(glob.glob(W + '/**/advancements/*.json', recursive=True)[0]))
        check('advancement: Fishy Business', adv.get('minecraft:husbandry/fishy_business', {}).get('done') is True, sorted(adv))
    G = Game(OUT, W, '--radius', '3', name='again', size=(640, 360)); G.ready(); G.wait(5)
    check('no hook in the world opened again', not hooks(), hooks()); check('the game runs on', G.vit()['health'] == 20, G.vit())
except Dead as e:
    check('the game runs', False, e)
finally:
    G.kill()
print('e2e_fishing: %d failures' % len(bad))
sys.exit(bool(bad))
