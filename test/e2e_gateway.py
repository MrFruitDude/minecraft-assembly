"""End gateways in the real test build: exits that are searched and built, the way back, told exits, things that wait for theirs, ender pearls, and a game
killed on the way.   usage: E2E_BIN=<copy of the test build> e2e_gateway.py OUTDIR     exit 0 when every check passed. About a minute
HORIZON is where Horizon's server led a player from the same gateways in the same world on 29 December 2026."""
from dimgame import *
import math

OUT = os.path.abspath(sys.argv[1]); shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT + '/home')
HORIZON = {(60, 90, 0): (1121.5, 59.0, .5), (0, 90, -70): (-16.5, 67.0, -1089.5), (-50, 90, 50): (-725.5, 60.0, 734.5), (33, 90, -61): (506.5, 68.0, -929.5)}
FIRST = (60, 90, 0)


def near(p, q, d=.02): return all(abs(a - b) <= d for a, b in zip(p, q))
def play(world, *args, **env): g = Game(OUT, world, *args, **env); g('ready', 'spawning 0', 'fly 1'); return g
def stand(g, x, y, z, n=3): g('chat /tp @s %s %s %s' % (x, y, z)); g('wait %d' % n, 'ready', 'fly 1', 'wait 3', 'ready', 'fly 1')      # the last three: he may just have come into a gateway
def into(g, p): stand(g, p[0] + .5, p[1] + .1, p[2] + .5)
def away(g): stand(g, .5, 110, .5, 45)                       # a gateway rests for 40 ticks


def saved(world, name='minecraft:end_gateway'):
    """{place: fields} of the block entities"""
    return {tuple(e[k][1] for k in 'xyz'): {k: v[1] for k, v in e.items()} for _, _, c in records(world, 'the_end').values()
            for _, e in c.get('block_entities', (0, []))[1] if e['id'][1] == name}


def dat(path): return read(gzip.open(path).read()) if os.path.exists(path) else {}
def tickets(world):
    """the chunks with a portal's ticket in the End"""
    l = [f for f in glob.glob(world + '/dimensions/minecraft/the_end/**/chunk_tickets.dat', recursive=True)]
    return [tuple(e['chunk_pos'][1]) for f in l for _, e in dat(f)['data'][1]['tickets'][1] if e['type'][1] == 'minecraft:portal']
def arrivals(world):
    """who waits for the exit of a portal"""
    return [v for _, v in dat(world + '/data/horizon_portal_arrivals.dat').get('arrivals', (0, []))[1]]


def leads(fields): return tuple(fields['exit_portal']) if fields and 'exit_portal' in fields else None


M = OUT + '/m'; g = Game(OUT, M, 7); g('ready', 'fly 1', 'spawning 0', 'chat /gamerule spawn_mobs false', 'chat /gamerule mob_griefing false')
g.go('the_end', .5, 110, .5); g('fly 1', 'wait 10')
for p in HORIZON: g.put(*p, 'end_gateway')
check(g.end() == 0, 'ends well'); b = saved(M); check(all(p in b and not leads(b[p]) for p in HORIZON), 'four gateways without an exit', b)

W = OUT + '/w'; shutil.copytree(M, W); g = play(W); there = {}
for p, q in HORIZON.items():
    away(g); into(g, p); there[p] = g.pos(); check(near(there[p][::2], q[::2]) and abs(there[p][1] - q[1]) < 2.1, "the same place as Horizon's", there[p], q)
check(g.end() == 0, 'ends well'); b = saved(W); exits = {p: leads(b.get(p)) for p in HORIZON}; check(all(exits.values()), 'they have an exit in the file', exits)
check(all(leads(b.get(e)) == p and not b[e].get('ExactTeleport') for p, e in exits.items()), 'and the gateway there leads back', b)
check(all('Age' in b[p] for p in HORIZON), 'their age too', b); e = exits[FIRST]
g = play(W); g('wait 45'); into(g, e); q = g.pos(); check(max(abs(q[0] - 60.5), abs(q[2] - .5)) <= 5 and q[1] < 110, 'the way back', q); g('wait 50')
into(g, FIRST); check(near(g.pos(), there[FIRST]), 'and there again', g.pos()); check(g.end() == 0, 'ends well')

w = OUT + '/chest'; shutil.copytree(M, w); g = play(w); c = e[0] + 3, e[1], e[2]; stand(g, c[0], c[1] + 8, c[2], 10); g.put(*c, 'chest{Items:[{Slot:4b,id:"minecraft:diamond",count:9}]}')
away(g); into(g, FIRST); g('wait 5'); check(g.end() == 0, 'ends well'); b = saved(w, 'minecraft:chest'); check('diamond' in str(b.get(c)), 'a chest beside a new gateway keeps what is in it', b)

g = play(w); away(g); g.put(20, 100, 0, 'end_gateway{exit_portal:[I;40,120,7],ExactTeleport:1b}'); g.put(20, 100, 10, 'end_gateway{exit_portal:[I;3000,120,7],ExactTeleport:1b}')
g('chat /tp @s 20.5 100.1 0.5', 'wait 2'); q = g.pos(); check(near(q[::2], (40.5, 7.5)) and 118 < q[1] <= 120.01, 'a told exit nearby: at once', q)


def summon(kind, z, more): g('wait 45', 'chat /summon minecraft:%s 20.5 100.3 %s {%s}' % (kind, z, more), 'wait 4'); return g.ents(kind)


stand(g, 3000.5, 121, 7.5, 30); g('chat /fill 2997 118 4 3003 118 10 minecraft:end_stone', 'wait 3'); away(g); stand(g, 20.5, 104, 5.5)


def at(line, x, z): p = [float(v) for v in line.split()[3:6]]; return near(p[::2], (x, z), .6)
def comes(kind, x, z, n=60):
    """it waits in the gateway, alive, until the exit's chunks are there -> how often there was not exactly one of it"""
    odd = 0
    for _ in range(n):
        l = g.ents(kind); odd += len(l) != 1
        if any(at(o, x, z) for o in l): return odd == 0
        g('wait 5')
    return False


s = summon('pig', .5, 'NoAI:1b,PersistenceRequired:1b'); check(any(at(l, 40.5, 7.5) for l in s), 'a pig goes there', s); q = g.pos()
s = summon('item', 10.5, 'Item:{id:"minecraft:emerald",count:5}'); check(comes('item', 3000.5, 7.5), 'an item goes to the far one when that is loaded', g.ents('item'))
g.put(20, 120, 5, 'stone'); g('chat /scoreboard objectives add c dummy', 'chat /execute store result score b c run data get entity @e[type=item,limit=1] PortalCooldown', 'chat /execute if score b c matches 1..300 run setblock 20 120 5 minecraft:air')
check(g.at(20, 120, 5) == 0, 'no portal takes it back for a while')
s = summon('cow', 10.5, 'NoAI:1b,PersistenceRequired:1b'); check(comes('cow', 3000.5, 7.5), 'a cow too', g.ents('cow'))
s = summon('experience_orb', 10.5, 'Value:3'); check(any(at(l, 20.5, 10.5) for l in s), 'an experience orb does not', s)
check(near(g.pos(), q, 3), 'and the player is where he was', g.pos(), q)
g('save'); t = tickets(w); check((187, 0) in t, 'they left a ticket there', t)
stand(g, 3000.5, 121, 7.5, 30); check(len(g.ents('item')) == 1 and len(g.ents('cow')) == 1, 'item and cow are there', g('ents'))
check(g.end() == 0, 'ends well'); g = play(w); g('wait 30'); check(len(g.ents('item')) == 1 and len(g.ents('cow')) == 1, 'and after opening it again', g('ents'))

# ender pearls. Each falls 41 blocks at its exit. The player stands on a floor beside the gateways
g('chat /gamerule natural_health_regeneration false'); ME = ','.join(str(v) for v in player(w)['UUID'][1]); FLOOR = (20.5, 104, 5.5)
for x, z in (5000, 30), (7000, 40): stand(g, x + .5, 121, 7.5, 30); g('chat /fill %d 118 4 %d 118 10 minecraft:end_stone' % (x - 3, x + 3), 'wait 3')
away(g); stand(g, 20.5, 105, 5.5, 10); g('chat /fill 17 103 2 23 103 8 minecraft:end_stone')
for x, z in (3000, 20), (5000, 30), (7000, 40): g.put(20, 100, z, 'end_gateway{exit_portal:[I;%d,160,7],ExactTeleport:1b}' % x)


def hp(): g('pos'); return float(g.hp.split()[1])
def home(): g('chat /gamemode creative', 'chat /tp @s %s %s %s' % FLOOR, 'ready', 'wait 45', 'chat /gamemode survival', 'wait 10'); return hp()
def throw(z): g('chat /summon minecraft:ender_pearl 20.5 100.3 %s {Motion:[.2d,0d,0d],Owner:[I;%s]}' % (z, ME))      # which it loses there
def fetched(x, n=80):
    for _ in range(n):
        p = g.pos()
        if near(p, (x + .5, 119, 7.5), 1.5): return True
        g('wait 5')
    return False


h = home(); throw(20.5); g('wait 12'); check(near(g.pos(), FLOOR, .6) and hp() == h, 'his pearl goes alone', g.pos(), g.hp)
check(fetched(3000) and hp() == h - 5, 'and fetches him where it lands, for 5 health', g.pos(), g.hp, h); check(not g.ents('ender_pearl'), 'it is gone', g.ents('ender_pearl'))
h = home(); throw(40.5); g('wait 1'); g.go('overworld', .5, 200, .5); g('fly 1'); g('wait 5'); check(g.pos()[0] < 100, 'he leaves the End behind it', g.pos())
check(fetched(7000), 'it fetches him back', g.pos()); check(not g.ents('ender_pearl'), 'it is gone', g.ents('ender_pearl'))
h = home(); throw(30.5); g('wait 1'); check(g.end() == 0, 'ends well while one waits'); a = arrivals(w)
check(len(a) == 1 and a[0].get('horizon_asm:gate', (0, 0))[1] == 2, 'it is in the file', a)
g = play(w); g('wait 5'); check(fetched(5000), 'and lands when the world is open again', g.pos()); check(g.end() == 0, 'ends well'); check(not arrivals(w), 'nobody waits any more', arrivals(w))

w = OUT + '/fresh'; shutil.copytree(M, w); g = play(w); P = (0, 90, -70); g('chat /gamerule natural_health_regeneration false'); away(g)
g('chat /fill -2 109 -2 2 109 2 minecraft:end_stone', 'chat /gamemode survival', 'wait 20'); h = hp()
g('chat /summon minecraft:ender_pearl .5 90.3 -69.5 {Owner:[I;%s]}' % ME, 'wait 3', 'ready', 'wait 60', 'ready'); q = g.pos()
check(near(q[::2], HORIZON[P][::2], 6) and hp() == h - 5, 'his pearl finds the exit of a new gateway', q, g.hp, h)
check(g.end() == 0, 'ends well'); f = glob.glob(w + '/players/advancements/*.json'); check(f and '"minecraft:end/enter_end_gateway"' in open(f[0]).read(), 'and counts for his advancements', f)
b = saved(w); x = leads(b.get(P)); check(x and leads(b.get(x)) == P, 'which leads back', b)

for n in '1235':                                             # DIM_DIE: at which step of the switch the game is killed (dimension.s)
    k = OUT + '/k' + n; shutil.copytree(M, k); g = play(k, DIM_DIE=n); into(g, FIRST); g('wait 5'); code = g.end(); b = saved(k); x = leads(b.get(FIRST))
    check(code and (x is None or leads(b.get(x)) == FIRST), 'killed at step %s: no gateway leads to nothing' % n, code, b)
    g = play(k); away(g); into(g, FIRST); check(near(g.pos(), there[FIRST]), 'then it works', g.pos()); g.end()
done(OUT)
