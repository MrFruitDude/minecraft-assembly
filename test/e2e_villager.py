"""Trading with a villager in the real test build, with a player's mouse and keys, on a stone floor in the air.
usage: e2e_villager.py OUTDIR     exit 0 when every check passed.  E2E_BIN=... picks the test build.
What a trade costs and gives is not written down here: it is read from the villager's own saved offers."""
import glob, os, shutil, struct, sys, zlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1])
bad, Y = [], 150
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
WORLD = os.path.join(OUT, 'world')


class Shop(Game):
    def slot_at(self, kind, slot):
        """merchant: vanilla's 276 x 166 window. Slot -1 - n is the n-th trade's button"""
        if kind != 'merchant':
            return super().slot_at(kind, slot)
        n = slot - 3 if slot < 30 else slot - 30
        at = ((40, 20 + 20 * (-1 - slot)) if slot < 0 else ((136, 37), (162, 37), (220, 37))[slot] if slot < 3
              else (108 + n % 9 * 18, (84 + n // 9 * 18) if slot < 30 else 142))
        s = self.gui_scale()
        w, h = -(-self.size[0] // s), -(-self.size[1] // s)
        return ((w - 276) // 2 + at[0] + 8) * s, ((h - 166) // 2 + at[1] + 8) * s


def start(name, *args):
    g = Shop(OUT, WORLD, *args, name=name); g.ready(); g.send('spawning 0'); return g


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok:
        bad.append(name)


def plain(v):
    """nbtfile's (type, value) pairs without the types"""
    if isinstance(v, tuple): v = v[1]
    if isinstance(v, dict): return {n: plain(x) for n, x in v.items()}
    return [plain(x) if isinstance(x, tuple) else x for x in v] if isinstance(v, list) else v


def saved():
    """the villagers in the world's files"""
    r = []
    for f in glob.glob(os.path.join(WORLD, '**/entities/*.mca'), recursive=True):
        d = open(f, 'rb').read()
        for i in range(1024 if len(d) >= 8192 else 0):
            at = struct.unpack_from('>I', d, 4 * i)[0] >> 8
            if at:
                n, = struct.unpack_from('>I', d, at * 4096)
                b = d[at * 4096 + 5:at * 4096 + 4 + n]
                b = zlib.decompress(b, 47) if d[at * 4096 + 4] != 3 else b
                root = plain(nbtfile.read(b))
                r += [e for e in root['Entities'] if e['id'] == 'minecraft:villager']
    return r


def reopen(name):
    global G
    check('saved and closed', G.quit() == 0)
    v = saved()
    G = start(name)
    return v


def cmd(line): G.send('chat /' + line); G.wait(2)
def slot(n): return G.menu()['slots'].get(n, (None, 0, 0))[:2]


def visit():
    """to the villager and a right click on it"""
    for _ in range(40):                     # the entities of a chunk come after its blocks
        if G.ents('villager'): break
        G.wait(5)
    v = G.ents('villager')[0]['pos']
    G.send('tp %f %f %f' % (v[0], Y + 1, v[2] - 2)); G.wait(3)
    v = G.ents('villager')[0]['pos']
    G.aim(v[0], v[1] + 1.2, v[2]); G.wait(1); G.click(RIGHT); G.wait(4)
    return G.menu()


G = start('first', '--seed', '42', '--creative')
G.send('tp 8.5 %d 8.5' % (Y + 12)); G.ready()
cmd('gamerule advance_time false'); cmd('time set noon')
cmd('fill 0 %d 0 16 %d 16 minecraft:stone' % (Y - 1, Y + 3)); cmd('fill 1 %d 1 15 %d 15 minecraft:air' % (Y + 1, Y + 6))   # walls: it walks
cmd('kill @e[type=!player]'); G.send('tp 8.5 %d 5.5' % (Y + 1)); cmd('gamemode survival')

# a villager without a profession
cmd('summon minecraft:villager 8.5 %d 8.5' % (Y + 1)); G.wait(5)
check('a villager stands there', len(G.ents('villager')) == 1, G.ents())
G.shot('jobless')
check('without a profession no menu opens', not visit()['open'], G.menu())
cmd('kill @e[type=minecraft:villager]'); G.wait(30)

# a farmer: its offers are made at the first click. Without experience and a job site it would lose the profession at once
cmd('summon minecraft:villager 8.5 %d 8.5 {Xp:1,VillagerData:{type:"minecraft:plains",profession:"minecraft:farmer",level:1}}' % (Y + 1)); G.wait(5)
G.shot('farmer')
m = visit()
check('the trade menu opens', m['open'] and m['kind'] == 18, m)
G.shot('menu')
G.tap(ESC); G.wait(3)
check('Escape closes it', not G.menu()['open'])
v = reopen('second')
check('one villager in the save', len(v) == 1, v)
offers = v[0]['Offers']['Recipes']
check('a level 1 farmer has two offers', len(offers) == 2, offers)
print('      ' + '; '.join('%s*%s for %s*%s' % (o['buy']['id'][10:], o['buy'].get('count', 1), o['sell']['id'][10:], o['sell'].get('count', 1)) for o in offers))

# a name of its own stands in the title (looked at in named.png)
G.send('tp 8.5 %d 5.5' % (Y + 1))
cmd('summon minecraft:villager 12.5 %d 8.5 {CustomName:"Ada",Xp:1,Tags:["ada"],VillagerData:{type:"minecraft:taiga",profession:"minecraft:librarian",level:2}}' % (Y + 1)); G.wait(5)
a = [e for e in G.ents('villager') if e['pos'][0] > 10.5][0]['pos']
G.send('tp %f %f %f' % (a[0], Y + 1, a[2] - 2)); G.wait(3)
a = [e for e in G.ents('villager') if e['pos'][0] > 10.5][0]['pos']     # it walks
G.aim(a[0], a[1] + 1.2, a[2]); G.wait(1); G.click(RIGHT); G.wait(4)
check('a librarian with a name opens', G.menu()['open'], G.menu()); G.shot('named')
G.tap(ESC); G.wait(2); cmd('kill @e[tag=ada]'); G.wait(30)

# trade until it reaches level 2
i = max(range(len(offers)), key=lambda k: offers[k].get('xp', 1) * min(4, offers[k].get('maxUses', 4)))
o = offers[i]
pay, per, give, many = o['buy']['id'], o['buy'].get('count', 1), o['sell']['id'], o['sell'].get('count', 1)
xp, most = o.get('xp', 1), o.get('maxUses', 4)
need = -(-9 // xp)                      # it has 1 of the 10 already
check('the trade can make a level', need <= most, o)
cmd('clear'); cmd('give @s %s %d' % (pay, per * need + 1)); G.wait(3)
paid0 = sum(n for _, n, _ in G.inv().values())
check('the payment is in the inventory', paid0 == per * need + 1, G.inv())
before = G.vit()
m = visit()
G.press('merchant', -1 - i); G.wait(2)
a, r = slot(0), slot(2)
check('a click on the offer lays the payment out', a[1] == min(64, per * need + 1), G.menu())
check('and shows what it gives', r[1] == many, G.menu())
G.shot('chosen')
G.press('merchant', 2); G.wait(1)
c = G.menu()['carried']
check('taken into the hand', c[0] > 0 and c[1] == many, G.menu())
check('the payment is one trade less', slot(0)[1] == a[1] - per, G.menu())
G.press('merchant', 3); G.wait(1)
for k in range(need - 1):
    if slot(2)[1] == 0:
        G.press('merchant', -1 - i); G.wait(1)
    G.press('merchant', 2, mods=SHIFT); G.wait(1)
G.wait(3); G.shot('level2')
G.tap(ESC); G.wait(40)
inv = G.inv()
got = sum(n for t, n, _ in inv.values() if t == r[0])
check('everything it gave is in the inventory', got >= many * need, inv)
after = G.vit()
check('trading gives experience', (after['level'], after['xp']) > (before['level'], before['xp']), (before, after))
v = reopen('third')[0]
now = v['Offers']['Recipes']
check('uses are saved', now[i].get('uses', 0) >= need, now[i])
check('experience is saved', v['Xp'] == 1 + xp * now[i].get('uses', 0), v['Xp'])
check('level 2', v['VillagerData']['level'] == 2, v['VillagerData'])
check('with two more offers', len(now) == 4, len(now))
check('the old offers are the same', [x['sell'] for x in now[:2]] == [x['sell'] for x in offers], now[:2])
check('it opens again', visit()['open'], G.menu()); G.shot('again')

# the player goes away: the menu closes
G.send('tp 8.5 %d 40.5' % (Y + 5)); G.wait(5)
check('too far away: closed', not G.menu()['open'], G.menu())
v2 = reopen('fourth')[0]
check('loaded and saved again: the same offers', v2['Offers'] == v['Offers'] and v2['Xp'] == v['Xp'], v2['Offers'])
check('it quits cleanly', G.quit() == 0)

# statistics: five times talked to (once without a profession), every trade once, and what came out of it as crafted
import json
st = [json.load(open(f))['stats'] for f in glob.glob(os.path.join(WORLD, 'players/stats/*.json'))]
uses = v['Offers']['Recipes'][i]['uses']
check('statistics are saved', len(st) == 1, st)
c = st[0].get('minecraft:custom', {})
check('talked to a villager five times', c.get('minecraft:talked_to_villager') == 5, c)
check('traded as often as the offer was used', c.get('minecraft:traded_with_villager') == uses, (c, uses))
check('what it gave counts as crafted', st[0].get('minecraft:crafted') == {give: many * uses}, st[0])
adv = [json.load(open(f)) for f in glob.glob(os.path.join(WORLD, 'players/advancements/*.json'))]
check('the advancement for a trade', len(adv) == 1 and adv[0].get('minecraft:adventure/trade', {}).get('done'), adv)
check('not the one for a trade at the world\'s top', adv and not adv[0].get('minecraft:adventure/trade_at_world_height', {}).get('done'), adv)
print('villager: %s' % ('%d failed' % len(bad) if bad else 'all passed'))
if not bad and not os.environ.get('KEEP_WORLD'): shutil.rmtree(os.path.join(OUT, 'world'))      # it is of use only after a failure
sys.exit(1 if bad else 0)
