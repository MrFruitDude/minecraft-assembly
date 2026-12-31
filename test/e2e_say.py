"""Typed commands that search for a structure (/loot with a treasure map, /locate) while the window goes on drawing.
usage: E2E_BIN=<copy of the test build> e2e_say.py OUTDIR     exit 0 when every check passed.
Twice the same lines: said at once as a script does, and kept for the tick with frames inside it as in the window (`waits`)."""
import glob, gzip, os, shutil, sys
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1]); Y, bad = 200, []
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % str(seen)[:500]), flush=True)
    if not ok: bad.append(name)


def play(name, waits):
    world, r = os.path.join(OUT, name), {}
    G = Game(OUT, world, '--seed', '1234', '--radius', '4', '--creative', name=name, size=(854, 480)); G.ready(); G.send('spawning 0')
    say = lambda l: G.send('chat /' + l)
    def waited(): a = G.ask('waits %d 1 0.25 300' % waits, 'waits:').split(); return int(a[1]), int(a[3])
    say('gamerule random_tick_speed 0'); say('scoreboard objectives add n dummy'); G.send('fly 1'); G.send('tp 0.5 %d 0.5' % Y); G.ready(); say('clear'); G.wait(5)
    waited()
    say('give @s minecraft:stone 3'); r['at once'] = G.count('stone'); say('clear @s minecraft:stone 1'); G.wait(1); r['in order'] = G.count('stone'); r['none'] = waited()
    # The world seed fixes the terrain. /loot uses the level's separately seeded random stream.
    G.send('levelrng 77')
    say('loot give @s loot minecraft:chests/shipwreck_map'); G.wait(1); r['loot'] = waited(); r['inv'] = G.inv()
    for i, s in enumerate(('monument', 'mansion', 'village_plains')):
        say('execute positioned 0 64 0 store result score v%d n run locate structure minecraft:%s' % (i, s)); G.wait(1); r[s] = waited()
    G.shot(name)
    # A queued command must neither mine on its own nor swallow a held button on its next repeat.
    G.send('slot 0'); G.look(0, 90)
    say('setblock 0 %d 0 minecraft:stone' % (Y - 3)); G.wait(1)
    base = G.state(0, Y - 3, 0)
    G.buttons(RIGHT); G.wait(4)
    first = (G.state(0, Y - 2, 0), G.state(0, Y - 1, 0))
    say('seed'); G.wait(1); G.buttons(0)
    second = (G.state(0, Y - 2, 0), G.state(0, Y - 1, 0))
    check(name + ': held use survives a command', base > 0 and first == (base, 0) and second == (base, base), (base, first, second))
    G.wait(3); say('give @s minecraft:dirt 5')       # and the end at once: kept lines are said before the world is saved
    r['end'] = G.quit(); G.kill()
    read = lambda p: nbtfile.read(gzip.open(p).read())
    r['maps'] = [str(read(p)) for p in sorted(glob.glob(os.path.join(world, 'data/minecraft/maps/[0-9]*.dat')))]
    r['scores'] = read(os.path.join(world, 'data/minecraft/scoreboard.dat'))['data'][1]
    r['dirt'] = any(b'minecraft:dirt' in gzip.open(p).read() for p in glob.glob(os.path.join(world, 'players/data/*.dat')) + [os.path.join(world, 'level.dat')])
    return r


try:
    a, b = play('plain', 0), play('kept', 1)
    check('a script says its lines at once, the window keeps them for the tick', (a['at once'], b['at once']) == (3, 0), (a['at once'], b['at once']))
    check('then all in their order', a['in order'] == b['in order'] == 2, (a['in order'], b['in order']))
    check('no frames where nothing is searched for', b['none'][0] == 0, b['none'])
    print('      frames: ' + ', '.join('%s %d' % (k, b[k][0]) for k in ('loot', 'monument', 'mansion', 'village_plains')))
    for k in ('loot', 'monument', 'mansion', 'village_plains'):
        check('%s: frames were drawn and changed nothing' % k, b[k][0] > 5 and b[k][1] == 0, b[k]); check('%s: none without' % k, a[k][0] == 0, a[k])
    for name, result in (('plain', a), ('kept', b)):
        check(name + ': one treasure map', sum(n for item, n, _ in result['inv'].values() if item == 'buried_treasure_map') == 1, result['inv'])
        distances = {s['Name'][1]: s['Score'][1] for _, s in result['scores']['PlayerScores'][1] if s['Objective'][1] == 'n'}
        check(name + ': all three structures found', distances.keys() == {'v0', 'v1', 'v2'} and min(distances.values()) > 0, distances)
    check('the same loot in the same slots and amounts', a['inv'] == b['inv'], (a['inv'], b['inv']))
    check('the same map', len(a['maps']) == 1 and a['maps'] == b['maps'], (len(a['maps']), len(b['maps'])))
    check('the same distances', a['scores'] and a['scores'] == b['scores'], (a['scores'], b['scores']))
    check('a line said just before the end counts', a['dirt'] and b['dirt'] and a['end'] == b['end'] == 0, (a['dirt'], b['dirt']))
except Exception as e:
    check('played to the end', False, repr(e))
print('%d failed' % len(bad)); sys.exit(bool(bad))
