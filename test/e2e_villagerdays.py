"""One offer over several days in the real test build: bought out twice a day, a little, or not at all; what a restock and a
new day make of its demand, and what the player then pays.   usage: e2e_villagerdays.py OUTDIR     exit 0 when all passed.
The expected demand is reckoned here from the rules of Horizon's merchant.rs (Trader, MerchantOffer.update_demand)."""
import glob, math, os, shutil, struct, sys, zlib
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
    v = G.ents('villager')[0]['pos']            # two blocks from it, on the side where the room is
    a = math.atan2(8.5 - v[2], 8.5 - v[0]) if math.dist((v[0], v[2]), (8.5, 8.5)) > 0.5 else 0
    G.send('tp %f %f %f' % (v[0] + 1.8 * math.cos(a), Y + 1, v[2] + 1.8 * math.sin(a))); G.wait(3)
    v = G.ents('villager')[0]['pos']
    G.aim(v[0], v[1] + 1.2, v[2]); G.wait(1); G.click(RIGHT); G.wait(4)
    return G.menu()


MOST, BASE, MULT = 3, 4, struct.unpack('f', struct.pack('f', 0.2))[0]
f32 = lambda v: struct.unpack('f', struct.pack('f', v))[0]


class Rule:
    """merchant.rs Trader with one offer"""
    uses = demand = today = 0
    def new_day(self):
        missed = 2 - self.today
        if missed > 0: self.uses = 0
        for _ in range(missed): self.demand += self.uses - (MOST - self.uses)
        self.today = 0
    def work(self):
        """a stay at the job site long after the last restock"""
        if self.today < 2 and self.uses:
            self.demand += self.uses - (MOST - self.uses); self.uses = 0; self.today += 1


def price(demand, reputation):
    special = 0 if reputation == 0 else -math.floor(f32(reputation * MULT))
    return min(64, max(1, BASE + max(0, math.floor(f32(BASE * demand * MULT))) + special))


def look(what):
    """saves, reads the villager and opens the world again; compares it with the rule"""
    v = reopen('s%d' % len(glob.glob(os.path.join(OUT, '*.log'))))[0]
    o = v['Offers']['Recipes'][0]
    seen = o.get('uses', 0), o.get('demand', 0), v.get('RestocksToday', 0)
    check('%s: uses %d, demand %d, %d restocks today' % (what, rule.uses, rule.demand, rule.today), seen == (rule.uses, rule.demand, rule.today), seen)
    return o, sum(g['Value'] for g in v.get('Gossips', []) if g['Type'] == 'trading')


def buy(n, o, reputation):
    """n trades in one visit; checks what each of them costs"""
    want = price(o.get('demand', 0), reputation)
    cmd('clear'); cmd('give @s minecraft:paper %d' % (want * n))
    m = visit()
    if not m['open']: check('the menu opens', False, m); return
    G.press('merchant', -1); G.wait(1); G.press('merchant', 2, mods=SHIFT); G.wait(1)
    left = slot(0)[1]; G.tap(ESC); G.wait(3)
    inv = G.inv()
    check('demand %d, reputation %d: %d paper a piece' % (o.get('demand', 0), reputation, want), sorted(c for _, c, _ in inv.values()) == [n], (left, inv))
    rule.uses += n


rule = Rule()
G = start('first', '--seed', '42', '--creative')
G.send('tp 8.5 %d 8.5' % (Y + 12)); G.ready()
cmd('gamerule advance_time false'); cmd('time set 3000')
cmd('fill 0 %d 0 16 %d 16 minecraft:stone' % (Y - 1, Y + 4)); cmd('fill 5 %d 5 11 %d 11 minecraft:air' % (Y + 1, Y + 6))
cmd('kill @e[type=!player]'); cmd('gamemode survival')
cmd('setblock 5 %d 5 minecraft:lectern' % (Y + 1)); G.send('tp 10.5 %d 10.5' % (Y + 1))
cmd('summon minecraft:villager 8.5 %d 8.5 {Xp:1,VillagerData:{type:"minecraft:plains",profession:"minecraft:librarian",level:1},Offers:{Recipes:['
    '{buy:{id:"minecraft:paper",count:%d},sell:{id:"minecraft:emerald",count:1},uses:0,maxUses:%d,rewardExp:0b,xp:0,priceMultiplier:0.2f,demand:0,specialPrice:0}]}}' % (Y + 1, BASE, MOST))
G.wait(600)
o, r = look('found its lectern')


def stay():
    """a second restock is allowed 2,400 ticks after the first"""
    near = 0
    for _ in range(64):
        G.wait(50); p = G.ents('villager')[0]['pos']; near += math.dist(p, (5.5, Y + 1, 5.5)) < 1.73
    print('      near its lectern in %d of 64 looks, now at %.1f %.1f' % (near, p[0], p[2]))


for day, plan in enumerate(((3, 3, 1), (3, 3, 0), (3, 3, 0), (2, 0, 0), (0, 0, 0), (3, 0, 0))):
    if day:
        stay(); rule.work()             # the day of the last look at the stock is not saved, so it has to look once more
        cmd('time add 24000'); rule.new_day()
        stay(); rule.work()
        o, r = look('day %d begins' % (day + 1))
    for n in plan:
        if n == 0: continue
        buy(n, o, r); stay(); rule.work()
        o, r = look('day %d, %d bought' % (day + 1, n))
check('it quits cleanly', G.quit() == 0)
print('villagerdays: %s' % ('%d failed' % len(bad) if bad else 'all passed'))
if not bad and not os.environ.get('KEEP_WORLD'): shutil.rmtree(WORLD)
sys.exit(1 if bad else 0)
