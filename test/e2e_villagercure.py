"""Zombie villagers in the real test build: a husk turns the villager it kills, a golden apple cures it, and trades,
experience and gossip stay.
usage: e2e_villagercure.py OUTDIR [PACK]     exit 0 when every check passed.  E2E_BIN=... picks the test build."""
import glob, os, shutil, struct, sys, zlib
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1])
PACK = [x for a in sys.argv[2:] if a.endswith('.pack') for x in ('--pack', os.path.abspath(a))]
bad, Y = [], 150
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
WORLD = os.path.join(OUT, 'world')
Y1 = Y + 1


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok:
        bad.append(name)


def plain(v):
    if isinstance(v, tuple): v = v[1]
    if isinstance(v, dict): return {n: plain(x) for n, x in v.items()}
    return [plain(x) if isinstance(x, tuple) else x for x in v] if isinstance(v, list) else v


def saved(all=False):
    """the villagers in the save, also those that ride something; all: every entity as it is saved, its riders inside"""
    r = []
    for f in glob.glob(os.path.join(WORLD, '**/entities/*.mca'), recursive=True):
        d = open(f, 'rb').read()
        for i in range(1024 if len(d) >= 8192 else 0):
            at = struct.unpack_from('>I', d, 4 * i)[0] >> 8
            if at:
                n, = struct.unpack_from('>I', d, at * 4096)
                b = d[at * 4096 + 5:at * 4096 + 4 + n]
                b = zlib.decompress(b, 47) if d[at * 4096 + 4] != 3 else b
                r += plain(nbtfile.read(b))['Entities']
    if all: return r
    for e in r: r += e.get('Passengers', [])            # grows while it runs: riders of riders too
    return [e for e in r if e['id'] in ('minecraft:villager', 'minecraft:zombie_villager')]


def start(name, *args):
    g = Game(OUT, WORLD, *PACK, *args, name=name); g.ready(); g.send('spawning 0'); return g


def reopen(name):
    global G
    check('saved and closed (%s)' % name, G.quit() == 0)
    v = saved()
    G = start(name)
    for _ in range(40):
        if len(G.ents('villager') + G.ents('zombie_villager')) == len(v): break
        G.wait(5)
    return v


def cmd(line): G.send('chat /' + line); G.wait(2)
def cmd(line): G.send('chat /' + line); G.wait(2)
def offers(e): return [{k: v for k, v in o.items() if k != 'specialPrice'} for o in e.get('Offers', {}).get('Recipes', [])]
def aim(kind):
    p = G.ents(kind)[0]['pos']; G.send('tp %f %d %f' % (p[0], Y1, p[2] - 2 if p[2] > 4 else p[2] + 2)); G.wait(2)
    p = G.ents(kind)[0]['pos']; G.aim(p[0], p[1] + 1.2, p[2]); G.wait(1)


G = start('first', '--seed', '42', '--creative')
G.send('tp 8.5 %d 8.5' % (Y + 12)); G.ready()
cmd('gamerule advance_time false'); cmd('time set 18000'); cmd('difficulty hard')
cmd('fill 0 %d 0 16 %d 16 minecraft:stone' % (Y - 1, Y + 4)); cmd('fill 1 %d 1 15 %d 15 minecraft:air' % (Y1, Y + 6))
cmd('kill @e[type=!player]'); G.wait(30); cmd('kill @e[type=!player]'); G.wait(5); G.send('tp 14.5 %d 14.5' % Y1)

offer = '{buy:{id:"minecraft:wheat",count:20},sell:{id:"minecraft:emerald",count:1},uses:3,maxUses:16,rewardExp:1b,xp:2,priceMultiplier:0.05f,demand:0,specialPrice:0}'
cmd('summon minecraft:villager 8.5 %d 8.5 {Health:2f,Xp:33,VillagerData:{type:"minecraft:snow",profession:"minecraft:farmer",level:2},Offers:{Recipes:[%s]},Gossips:[{Target:[I;1,2,3,4],Type:"minor_negative",Value:60}]}' % (Y1, offer))
cmd('summon minecraft:husk 9.5 %d 8.5' % Y1)
risen = -1
for i in range(200):
    G.wait(5)
    if G.ents('zombie_villager'): risen = i; break
check('the villager rises as a zombie villager', risen >= 0, G.ents()); print('      after %d ticks' % (5 * risen + 5))
check('and is gone itself', not G.ents('villager'), G.ents('villager')); G.shot('risen')
cmd('kill @e[type=minecraft:husk]')
z = reopen('second')[0]
check('job, type and level are kept', z['VillagerData'] == {'type': 'minecraft:snow', 'profession': 'minecraft:farmer', 'level': 2}, z.get('VillagerData'))
check('experience and gossip are kept', z.get('Xp') == 33 and [(g['Type'], g['Value']) for g in z.get('Gossips', [])] == [('minor_negative', 60)], (z.get('Xp'), z.get('Gossips')))
check('the trades are kept', [(o['buy']['id'], o.get('uses')) for o in offers(z)] == [('minecraft:wheat', 3)], z.get('Offers'))

cmd('clear @s'); G.send('give minecraft:golden_apple 2'); G.wait(2); aim('zombie_villager'); G.click(RIGHT); G.wait(3)
check('without weakness nothing begins', reopen('third')[0].get('ConversionTime') == -1, z.get('ConversionTime'))
cmd('effect give @e[type=minecraft:zombie_villager] minecraft:weakness 600 0'); aim('zombie_villager'); G.click(RIGHT); G.wait(20); G.shot('curing')
z = reopen('fourth')[0]
check('the cure began and is saved', 3000 < z.get('ConversionTime', -1) <= 6000 and len(z.get('ConversionPlayer', [])) == 4, (z.get('ConversionTime'), z.get('ConversionPlayer')))
print('      ticks left:', z.get('ConversionTime'))
well = -1
for i in range(320):
    G.wait(20)
    if G.ents('villager'): well = i; break
check('it is cured', well >= 0 and not G.ents('zombie_villager'), G.ents()); print('      after %d ticks' % (20 * well + 20)); aim('villager'); G.shot('cured')
cmd('time set 3000'); G.wait(20); aim('villager'); G.click(RIGHT); G.wait(4)
check('it trades', G.menu()['open'], G.menu()); G.shot('trade'); G.tap(ESC); G.wait(2)
v = reopen('fifth')[0]
check('job, type and level are back', v['VillagerData'] == {'type': 'minecraft:snow', 'profession': 'minecraft:farmer', 'level': 2}, v.get('VillagerData'))
check('so are experience and trades', v.get('Xp') == 33 and offers(v)[:1] == offers(z)[:1], (v.get('Xp'), v.get('Offers')))
gos = sorted((g['Type'], g['Value']) for g in v.get('Gossips', []))
check('it is grateful and forgets nothing', gos == [('major_positive', 20), ('minor_negative', 60), ('minor_positive', 25)], v.get('Gossips'))
# a child in armour, nearly cured by nobody: what it picked up falls, what it came with is gone
cmd('kill @e[type=!player]'); G.wait(30); cmd('kill @e[type=!player]'); G.wait(5); cmd('time set 18000'); G.send('tp 14.5 %d 14.5' % Y1)
cmd('summon minecraft:zombie_villager 5.5 %d 5.5 {IsBaby:1b,ConversionTime:20,equipment:{head:{id:"minecraft:iron_helmet",count:1},chest:{id:"minecraft:iron_chestplate",count:1}},drop_chances:{head:2f}}' % Y1); G.wait(40)
check('the child is cured', len(G.ents('villager')) == 1 and not G.ents('zombie_villager'), G.ents())
check('one piece falls', len([e for e in G.ents('item') if e['pos'][1] > Y]) == 1, G.ents('item'))
v = reopen('sixth')[0]
check('it is a child still, without armour or gossip', -24000 <= v.get('Age', 0) < -23000 and not v.get('equipment') and not v.get('Gossips'), (v.get('Age'), v.get('equipment'), v.get('Gossips')))
# who rides a pig stays on it, dead or cured (a boat would take it in again by itself), and who rides a villager rides what it becomes
def clear():
    cmd('kill @e[type=!player]'); G.wait(30); cmd('kill @e[type=!player]'); G.wait(5); G.send('tp 14.5 %d 14.5' % Y1)
def rides(e): return [p['id'][10:] for p in e.get('Passengers', [])]
def turned():
    for i in range(200):
        G.wait(5)
        if G.ents('zombie_villager'): break
    cmd('kill @e[type=minecraft:husk]'); G.wait(25)
clear(); cmd('summon minecraft:pig 8.5 %d 8.5 {Passengers:[{id:"minecraft:villager",Health:2f}]}' % Y1); cmd('summon minecraft:husk 10.5 %d 8.5' % Y1); turned(); G.shot('pig')
reopen('seventh'); b = [rides(e) for e in saved(True) if e['id'] == 'minecraft:pig']
check('a villager killed on a pig rises on the pig', b == [['zombie_villager']], b)
clear(); cmd('summon minecraft:villager 8.5 %d 8.5 {Health:2f,Passengers:[{id:"minecraft:chicken"}]}' % Y1); G.wait(5); cmd('summon minecraft:husk 10.5 %d 8.5' % Y1); turned()
reopen('eighth'); b = [rides(e) for e in saved(True) if e['id'] == 'minecraft:zombie_villager']
check('its chicken rides the zombie villager', b == [['chicken']], b)
clear(); boots = '{id:"minecraft:iron_boots",count:1,components:{"minecraft:enchantments":{"minecraft:binding_curse":1}}}'
cmd('summon minecraft:pig 8.5 %d 8.5 {Passengers:[{id:"minecraft:zombie_villager",ConversionTime:20,equipment:{feet:%s,head:{id:"minecraft:iron_helmet",count:1}},drop_chances:{feet:2f,head:2f}}]}' % (Y1, boots)); G.wait(40)
fell = len([e for e in G.ents('item') if e['pos'][1] > Y]); reopen('ninth')
b = [e['Passengers'] for e in saved(True) if e['id'] == 'minecraft:pig' and 'Passengers' in e]
check('cured on a pig it stays on the pig', [[p['id'] for p in x] for x in b] == [['minecraft:villager']], b)
bag = b[0][0].get('Inventory', []) if b else []
check('cursed boots go into its pocket, the helmet falls', fell == 1 and [i['id'] for i in bag] == ['minecraft:iron_boots'] and 'binding_curse' in str(bag), (fell, bag)); clear()
# who is on a lead stays on it, killed or cured: the fence holds it, one knot, and no lead lies about
def led(kind): return [e.get('leash') for e in saved(True) if e['id'] == 'minecraft:' + kind], len(G.ents('leash_knot')), [e for e in G.ents('item') if e['pos'][1] > Y]
post = [8, Y1, 11]; tie = 'leash:[I;%d,%d,%d]' % tuple(post); cmd('setblock %d %d %d minecraft:oak_fence' % tuple(post))
cmd('summon minecraft:villager 8.5 %d 8.5 {Health:2f,%s}' % (Y1, tie)); G.wait(5)
check('a villager tied to a fence', len(G.ents('leash_knot')) == 1, G.ents('leash_knot')); cmd('summon minecraft:husk 9.5 %d 8.5' % Y1); turned(); G.shot('led')
reopen('tenth'); G.wait(5); b = led('zombie_villager'); check('it rises on the lead', b == ([post], 1, []), b)
clear(); cmd('summon minecraft:zombie_villager 8.5 %d 8.5 {ConversionTime:40,%s}' % (Y1, tie)); G.wait(10)
check('a zombie villager tied to it', len(G.ents('leash_knot')) == 1 and len(G.ents('zombie_villager')) == 1, G.ents()); G.wait(60)
reopen('eleventh'); G.wait(5); b = led('villager'); check('cured it is still on the lead', b == ([post], 1, []), b)
clear(); cmd('setblock %d %d %d minecraft:air' % tuple(post))
# on Easy nobody rises
cmd('kill @e[type=!player]'); G.wait(30); cmd('kill @e[type=!player]'); G.wait(5); cmd('difficulty easy'); G.send('tp 14.5 %d 14.5' % Y1)
cmd('summon minecraft:villager 8.5 %d 8.5 {Health:1f}' % Y1); cmd('summon minecraft:husk 9.5 %d 8.5' % Y1)
for _ in range(240):
    G.wait(5)
    if not G.ents('villager') or G.ents('zombie_villager'): break
check('on Easy a killed villager stays dead', not G.ents('villager') and not G.ents('zombie_villager'), G.ents())
check('it quits cleanly', G.quit() == 0)
import json
adv = [json.load(open(f)) for f in glob.glob(os.path.join(WORLD, 'players/advancements/*.json'))]
if adv: check('the advancement for the cure', adv[0].get('minecraft:story/cure_zombie_villager', {}).get('done'), list(adv[0]))
else: print('      this build keeps no advancements yet')
if not bad and not os.environ.get('KEEP_WORLD'): shutil.rmtree(os.path.join(OUT, 'world'))      # it is of use only after a failure
print('villager cure:', 'all passed' if not bad else '%d failed' % len(bad)); sys.exit(bool(bad))
