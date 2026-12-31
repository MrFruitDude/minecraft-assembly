"""/tp of mobs and things to another dimension in the real test build (_dim_send, portalent.s): they are there exactly once, at that very
place, with who rides them, also when the game ended in between.
usage: E2E_BIN=<test build> e2e_sendent.py OUTDIR     exit 0 when every check passed"""
import gzip, os, re, shutil, sys
for d in (os.path.dirname(os.path.abspath(__file__)), os.path.join(os.getcwd(), 'test')): sys.path.append(d)
from dimgame import *

OUT = os.path.abspath(sys.argv[1]); W = os.path.join(OUT, 'world')
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
N = 'execute in minecraft:the_nether run tp @e[type=minecraft:%s,limit=1] %s'
def spot(line): return [float(v) for v in re.findall(r'-?\d+\.\d+|-?\d+', line.split('minecraft:')[1])[:3]]
def waiting():
    p = W + '/data/horizon_portal_arrivals.dat'
    if not os.path.exists(p): return []
    return [v for _, v in read(gzip.open(p).read())['arrivals'][1]]


g = Game(OUT, W, seed=42)
g('ready', 'fly 1', 'spawning 0', 'chat /tp @s 100 200 100', 'ready', 'wait 5', 'chat /kill @e[type=!player]', 'wait 25', 'chat /kill @e[type=!player]', 'wait 3')
g('chat /fill 95 198 95 105 198 105 minecraft:stone', 'chat /setblock 103 201 100 minecraft:stone')
g('chat /summon minecraft:cow 101 199 101 {NoAI:1b,PersistenceRequired:1b,NoGravity:1b,PortalCooldown:0,CustomName:"Berta"}',
  'chat /summon minecraft:oak_boat 98 199 98 {NoGravity:1b,Passengers:[{id:"minecraft:pig",NoAI:1b,PersistenceRequired:1b}]}',
  'chat /summon minecraft:item 99 201 102 {Item:{id:"minecraft:diamond",count:5},PickupDelay:32767,NoGravity:1b,Age:-32768,Tags:["mine"]}',
  'chat /summon minecraft:item_frame 102 201 100 {Facing:4b,Item:{id:"minecraft:clock",count:1},Fixed:1b}', 'wait 3')
KINDS = 'cow', 'oak_boat', 'pig', 'item', 'item_frame'
def there(): return {k: [e for e in g.ents(k) if spot(e)[1] > 80] for k in KINDS}     # not what lies in the caves below
t = there(); check(all(len(v) == 1 for v in t.values()), 'one of each at home', t)
g('chat /' + N % ('cow', '20.25 90.5 30.75 45 10'), 'chat /' + N % ('oak_boat', '24.5 91 30.5'), 'chat /' + N % ('item,tag=mine', '22.5 92 33.5'), 'chat /' + N % ('item_frame', '18 95 28'), 'wait 2')
t = there(); check(not any(t.values()), 'they have left, the pig with its boat', t)
g('chat /tp @s 101 200 101', 'wait 5'); check(g.end() == 0, 'closed while they are on the way')
w = waiting(); check(len(w) == 4 and all(v['end'][1] == 1 and v['horizon_asm:exact'][1] == 1 for v in w), 'four wait in the list', w)
check([v['from_chunk_x'][1] for v in w] == [6] * 4 == [v['from_chunk_z'][1] for v in w], 'from where they left', [(v['from_chunk_x'], v['from_chunk_z']) for v in w])
g = Game(OUT, W); g('ready', 'fly 1', 'spawning 0', 'wait 10'); t = there(); check(not any(t.values()), 'opened: not at home', t)
g.go('the_nether', 20, 110, 30); g('fly 1', 'wait 10', 'ready', 'wait 10')
t = there(); check(all(len(v) == 1 for v in t.values()), 'one of each there', t)
def near(k, p, d=.01): return t[k] and all(abs(a - b) <= d for a, b in zip(spot(t[k][0]), p))
check(near('cow', (20.25, 90.5, 30.75)), 'the cow at that very place', t['cow']); check(near('oak_boat', (24.5, 91, 30.5), .6), 'the boat', t['oak_boat'])
check(near('pig', (24.5, 91, 30.5), 1), 'the pig in it', t['pig']); check(near('item', (22.5, 92, 33.5), .6), 'the item', t['item'])
check(near('item_frame', (18.5, 95.5, 28.5), .6), 'the frame, in its block', t['item_frame'])
g('chat /execute in minecraft:overworld run tp @e[type=minecraft:cow,limit=1] 100.5 210 100.5', 'wait 2'); check(not g.ents('cow'), 'the cow home again', g.ents('cow'))
g.go('overworld', 100, 205, 100); g('fly 1', 'wait 10', 'ready', 'wait 5')
t = there(); check(len(t['cow']) == 1 and not t['pig'], 'at home the cow alone', t); check(near('cow', (100.5, 210, 100.5)), 'where it was sent', t['cow'])
check(g.end() == 0 and not waiting(), 'closed, nobody waits', waiting())
done(OUT)
