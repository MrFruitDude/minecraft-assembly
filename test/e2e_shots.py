"""In the real test build: /summon of fireballs, skulls, spit, bullets, rockets, eyes and clouds, and what of them a saved world brings back;
/kill on the crystal that heals the dragon hurts it by 10 (kill_crystal).     usage: E2E_BIN=<copy of the test build> e2e_shots.py OUTDIR
Pictures of the dying dragon and of the four crystals stay in OUTDIR. Exit 0 when every check passed; the world is deleted then."""
import gzip, os, shutil, sys
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

require_game_slot()
OUT = os.path.abspath(sys.argv[1]); W = os.path.join(OUT, 'world'); bad = []; os.environ['DIM_OPEN'] = '1'
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
FIGHT = W + '/dimensions/minecraft/the_end/data/minecraft/ender_dragon_fight.dat'
KINDS = 'fireball small_fireball dragon_fireball wither_skull wind_charge llama_spit shulker_bullet firework_rocket eye_of_ender area_effect_cloud'.split()


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)


def play(name, *args):
    g = Game(OUT, W, '--radius', '5', '--no-audio', *args, size=(480, 270), name=name); g.ready(); g.send('fly 1'); g.send('spawning 0'); return g


def cmd(line): G.send('chat /' + line)
def dragons(): return [e['health'] for e in G.ents('ender_dragon')]
def until(what, n=60, t=10):
    for _ in range(n):
        if what(): return True
        G.wait(t)
    return False


G = play('one', '--seed', '7', '--creative'); cmd('gamerule spawn_mobs false'); cmd('tp @s 8.5 200 8.5'); G.wait(5); G.ready(); G.send('fly 1')
for i, k in enumerate(KINDS):
    more = {'firework_rocket': ' {LifeTime:400}', 'area_effect_cloud': ' {Radius:2f,potion_contents:{potion:"minecraft:swiftness"}}'}.get(k, '')
    cmd('summon minecraft:%s %.1f 210 12.5%s' % (k, 1.5 + i, more)); G.wait(1)
    check('/summon ' + k, len(G.ents(k)) == 1, G.ents(k))
STAY = ['fireball', 'small_fireball', 'dragon_fireball', 'wither_skull', 'wind_charge', 'firework_rocket', 'area_effect_cloud']
was = {k: len(G.ents(k)) for k in STAY}; G.send('save'); G.wait(2); check('closed', G.quit() == 0)
G = play('two'); G.wait(5); now = {k: len(G.ents(k)) for k in STAY}; check('all that hung in the air are there again', was == now and sum(now.values()) >= 6, (was, now))

cmd('execute in minecraft:the_end run tp @s 0.5 90 -20.5'); G.wait(20); G.ready(); G.send('fly 1')
check('a dragon and ten crystals', until(lambda: len(dragons()) == 1 and len(G.ents('end_crystal')) == 10), (dragons(), len(G.ents('end_crystal'))))
cmd('damage @e[type=minecraft:ender_dragon,limit=1] 60 minecraft:player_attack by @s'); G.wait(1); low = dragons()[0]
check('a crystal heals it', until(lambda: dragons()[0] >= low + 2, 400, 5), (low, dragons())); h = dragons()[0]
cmd('kill @e[type=minecraft:end_crystal]'); G.wait(1); d = dragons()[0]; check('/kill on it hurts the dragon by 10', h - 10 <= d <= h - 9, (h, d)); print('      %s -> %s' % (h, d))
check('no crystal is left', G.ents('end_crystal') == [], G.ents('end_crystal'))

cmd('damage @e[type=minecraft:ender_dragon,limit=1] 1000 minecraft:player_attack by @s')
if until(lambda: dragons() and dragons()[0] == 0, 400, 5):          # 1 is its last flight, to the portal; the rays come with 0
    G.wait(110)
    for e in G.ents('ender_dragon'): cmd('tp @s %.1f %.1f %.1f' % (e['pos'][0], e['pos'][1] + 2, e['pos'][2] - 22)); G.wait(2); G.send('fly 1'); G.look(0, 0); G.wait(2); G.shot('dying')
check('it dies', until(lambda: not dragons(), 100, 10), dragons())
G.wait(20); G.send('save'); G.wait(3); x, y, z = {k: v[1] for k, v in nbtfile.read(gzip.open(FIGHT).read())['data'][1].items()}['exit_portal_location']
cmd('clear @s'); cmd('give @s minecraft:end_crystal 4'); G.send('slot 0'); cmd('kill @e[type=minecraft:experience_orb]')
cmd('fill %d %d %d %d %d %d minecraft:air replace minecraft:fire' % (x - 6, y, z - 6, x + 6, y + 4, z + 6)); G.wait(2)
for dx, dz in ((0, -3), (0, 3), (-3, 0), (3, 0)):
    cmd('tp @s %s %s %s' % (x + dx + .5, y + 4.2, z + dz + .5)); G.wait(3); G.send('fly 1'); G.look(0, 90); G.wait(2); G.click(RIGHT); G.wait(2)
check('four crystals', len(G.ents('end_crystal')) == 4, G.ents('end_crystal'))
cmd('tp @s %s %s %s' % (x + .5, y + 6, z - 13)); G.wait(3); G.send('fly 1'); G.look(0, 15); G.wait(30); G.shot('four')
check('closed again', G.quit() == 0)
if not bad: shutil.rmtree(W, ignore_errors=True)
print('%d failed' % len(bad) if bad else 'all ok'); sys.exit(bool(bad))
