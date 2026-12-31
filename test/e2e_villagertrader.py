"""The wandering trader's trades in the real test build: what it offers, a purchase, the save, no experience and no levels.
usage: e2e_villagertrader.py OUTDIR     exit 0 when every check passed.  E2E_BIN=... picks the test build.
How many offers come from each table is Horizon's (mobs/trader.rs); what they are comes from the player's own pack."""
import glob, os, shutil, struct, sys, zlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1])
bad, Y = [], 150
Y1 = Y + 1
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
WORLD = os.path.join(OUT, 'world')


class Shop(Game):
    def slot_at(self, kind, slot):
        """merchant: slot -1 - n is the n-th trade's button"""
        if kind != 'merchant': return super().slot_at(kind, slot)
        n = slot - 3 if slot < 30 else slot - 30
        at = ((40, 20 + 20 * (-1 - slot)) if slot < 0 else ((136, 37), (162, 37), (220, 37))[slot] if slot < 3
              else (108 + n % 9 * 18, (84 + n // 9 * 18) if slot < 30 else 142))
        s = self.gui_scale(); w, h = -(-self.size[0] // s), -(-self.size[1] // s)
        return ((w - 276) // 2 + at[0] + 8) * s, ((h - 166) // 2 + at[1] + 8) * s


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)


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
                r += [e for e in plain(nbtfile.read(b))['Entities'] if e['id'] == 'minecraft:wandering_trader']
    return r


def start(name, *args):
    g = Shop(OUT, WORLD, *args, name=name); g.ready(); g.send('spawning 0'); return g


def reopen(name):
    global G
    check('saved and closed (%s)' % name, G.quit() == 0)
    v = saved(); G = start(name)
    for _ in range(40):
        if G.ents('wandering_trader'): break
        G.wait(5)
    return v


def cmd(line): G.send('chat /' + line); G.wait(2)
def xp(): v = G.vit(); return v['level'], v['xp']
def text(o): return '%s*%s for %s*%s' % (o['buy']['id'][10:], o['buy'].get('count', 1), o['sell']['id'][10:], o['sell'].get('count', 1))
def visit(k=0):
    for _ in range(3):
        v = G.ents('wandering_trader')[k]['pos']; G.send('tp %f %d %f' % (v[0], Y1, v[2] - 2 if v[2] > 4 else v[2] + 2)); G.wait(2)
        v = G.ents('wandering_trader')[k]['pos']; G.aim(v[0], v[1] + 1.2, v[2]); G.wait(1); G.click(RIGHT); G.wait(4)
        if G.menu()['open']: break
    return G.menu()


G = start('first', '--seed', '42', '--creative')
G.send('tp 8.5 %d 8.5' % (Y + 12)); G.ready()
cmd('gamerule advance_time false'); cmd('time set noon')
cmd('fill 0 %d 0 16 %d 16 minecraft:stone' % (Y - 8, Y + 3)); cmd('fill 1 %d 1 15 %d 15 minecraft:air' % (Y1, Y + 6))
cmd('kill @e[type=!player]'); G.wait(30); G.send('tp 8.5 %d 5.5' % Y1); cmd('gamemode survival')
for x in (4.5, 8.5, 12.5): cmd('summon minecraft:wandering_trader %s %d 9.5' % (x, Y1))
G.wait(5); check('three stand there', len(G.ents('wandering_trader')) == 3, G.ents())
for k in range(3):
    m = visit(k); check('trader %d opens' % (k + 1), m['open'] and m['kind'] == 18, m)
    if k == 0: G.shot('menu')
    G.tap(ESC); G.wait(3)
v = reopen('second')
all_ = [t['Offers']['Recipes'] for t in v]
for o in all_: print('      ' + '; '.join(map(text, o)))
check('each has nine offers: 2 it buys, 2 rare, 5 common', [len(o) for o in all_] == [9] * 3, [len(o) for o in all_])
check('the first two pay in emeralds, the rest cost them', all(all(x['sell']['id'] == 'minecraft:emerald' for x in o[:2]) and all(x['buy']['id'] == 'minecraft:emerald' for x in o[2:]) for o in all_), all_)
check('no offer comes twice', all(len({text(x) for x in o}) == 9 for o in all_), all_)
check('they differ from one another', len({str(o) for o in all_}) == 3)

for k in (0, 0): cmd('kill @e[type=minecraft:wandering_trader,limit=1,sort=furthest]'); G.wait(25)
check('one is left', len(G.ents('wandering_trader')) == 1, G.ents())
v = reopen('third'); offers = v[0]['Offers']['Recipes']
i = next(k for k in range(2, 7) if offers[k].get('maxUses', 4) >= 2 and 'buyB' not in offers[k]) if len(offers) == 9 else 0
o = offers[i]; price, many, most = o['buy'].get('count', 1), o['sell'].get('count', 1), o.get('maxUses', 4)
print('      buying', text(o), 'at most', most)
cmd('clear'); G.send('give minecraft:emerald 64'); G.wait(2); visit()
before = xp(); done = 0
for _ in range(min(most, 64 // price)):
    G.press('merchant', -1 - i); G.wait(1)
    if not G.menu()['slots'].get(2, (None, 0))[1]: break
    G.press('merchant', 2, mods=SHIFT); G.wait(1); done += 1
    if done == 1: G.shot('bought')
    if sum(n for t, n, _ in G.inv().values()) >= 64 - price + 0 and done >= most: break
G.wait(2); G.shot('out'); G.tap(ESC); G.wait(5)
check('trading with it gives experience as with a villager', xp() > before, (before, xp()))
w = reopen('fourth'); now = w[0]['Offers']['Recipes'][i]
check('uses are saved', now.get('uses', 0) >= 1, now); print('      used', now.get('uses'), 'of', most)
check('still nine offers and no level', len(w[0]['Offers']['Recipes']) == 9 and 'VillagerData' not in w[0] and 'Xp' not in w[0], w[0].keys())
check('the others are untouched', [x for k, x in enumerate(w[0]['Offers']['Recipes']) if k != i] == [x for k, x in enumerate(offers) if k != i])
G.wait(1200); w2 = reopen('fifth')
check('it does not restock', w2[0]['Offers']['Recipes'][i].get('uses') == now.get('uses'), w2[0]['Offers']['Recipes'][i])
check('it quits cleanly', G.quit() == 0)
import json
adv = [json.load(open(f)) for f in glob.glob(os.path.join(WORLD, 'players/advancements/*.json'))]
if adv: check('the advancement for trading', adv[0].get('minecraft:adventure/trade', {}).get('done'), list(adv[0]))
else: print('      this build keeps no advancements yet')
if not bad and not os.environ.get('KEEP_WORLD'): shutil.rmtree(os.path.join(OUT, 'world'))      # it is of use only after a failure
print('villager trader:', 'all passed' if not bad else '%d failed' % len(bad)); sys.exit(bool(bad))
