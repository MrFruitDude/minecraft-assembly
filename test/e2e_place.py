"""/place feature, jigsaw, structure and template in the real test build: typed, from a command block, for another dimension, where nothing is loaded.
usage: e2e_place.py OUTDIR     exit 0 when every check passed. E2E_BIN names another build, MC_JAR the game's own jar, which the
counts of the igloo and its places come from. The last line says how long it took"""
import collections, gzip, os, shutil, sys, time, zipfile
sys.path.insert(0, os.environ.get('E2E_LIB') or os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import structure_file as sf

OUT = os.path.abspath(sys.argv[1])
JAR = os.environ.get('MC_JAR', os.path.expanduser('~/Library/Application Support/minecraft/versions/neoforge-26.4.1.4-beta/neoforge-26.4.1.4-beta.jar'))
BEGIN = time.time()
shutil.rmtree(OUT, ignore_errors=True)
B, Y, bad = Blocks(), 200, []
GOLEM = 'village/common/iron_golem bottom 1'               # a pool of one piece, 1 x 3 x 1 with an iron golem (as in e2e_opblocks.py)


def check(name, ok, seen=''):
    print('%s  %5.1f s  %s%s' % ('ok  ' if ok else 'FAIL', time.time() - BEGIN, name, '' if ok else '   seen %s' % (seen,)), flush=True)
    if not ok: bad.append(name)
def say(text, n=1): G.send('chat /' + text); G.wait(n)
def value(command, what='result'):
    """what /execute store gets from that command: found again by halves, 0 to 127, or -1"""
    say('scoreboard players set v n -1'); say('execute store %s score v n run %s' % (what, command), 2)
    lo, hi = -1, 127
    while lo < hi:
        mid = (lo + hi + 1) // 2
        say('clear'); say('execute if score v n matches %d.. run give @s paper' % mid, 2)
        if any(v[0] == 'paper' for v in G.inv().values()): lo = mid
        else: hi = mid - 1
    return lo
def golems(): return [e for e in G.ents('iron_golem') if e['health'] > 0]
def clean(): say('kill @e[type=!player]', 25)
def blocks(name):
    """how many of that block there are around the origin; they are gone then"""
    return max(value('fill -24 40 -24 39 130 39 air replace ' + name), 0)              # /fill fails when there is none
def read(name):
    """the first palette's blocks by place, without what the game leaves out"""
    r = sf.Reader(gzip.decompress(zipfile.ZipFile(JAR).read('data/minecraft/structure/%s.nbt' % name))); r.i = 3; t = r.get(10)
    palette = t['palette'] if 'palette' in t else t['palettes'][0]
    return {tuple(b['pos']): (palette[b['state']].get('id') or palette[b['state']]['Name']).split(':')[1] for b in t['blocks']}
def template(name): return collections.Counter(read(name).values())


G = Game(OUT, os.path.join(OUT, 'world'), '--seed', '42', '--creative', '--radius', '4', '--no-audio', size=(854, 480), name='place')
G.ready(); s = B.named['stone']['first']
G.send('tp 0.5 %d 0.5' % (Y + 1))
for x in range(-6, 7):
    for z in range(-6, 7): G.send('setstate %d %d %d %d' % (x, Y, z, s))
G.ready(); G.send('tp 0.5 %d 0.5' % (Y + 1)); G.wait(5)
say('gamerule spawn_mobs false'); say('gamerule max_block_modifications 1000000'); say('scoreboard objectives add n dummy'); clean()

check('/place jigsaw gives 1', value('place jigsaw %s 3 %d 3' % (GOLEM, Y + 1)) == 1)
g = golems(); check('the golem of its piece stands there', len(g) == 1, g); G.shot('golem')
check('and no jigsaw block', all(B.name(G.state(x, y, z)) != 'jigsaw' for x in range(1, 6) for y in range(Y - 1, Y + 6) for z in range(1, 6)))
clean(); say('place jigsaw ' + GOLEM, 3); g = golems(); check('without a place it is where the player stands', len(g) == 1, g); clean()
say('setblock -4 %d -4 command_block{auto:1b,Command:"place jigsaw %s 3 %d 3"}' % (Y + 1, GOLEM, Y + 1), 5)
g = golems(); check('from a command block', len(g) == 1, g); clean()
check('no jigsaw of that name: it fails', value('place jigsaw village/common/iron_golem nobody 1 3 %d 3' % (Y + 1), 'success') == 0)
check('the Nether is not loaded', value('execute in the_nether run place jigsaw %s 3 %d 3' % (GOLEM, 60), 'success') == 0)
check('nor is a far place', value('place jigsaw %s 5000 70 5000' % GOLEM, 'success') == 0)
check('nothing came of these', not golems(), golems())

say('setblock 3 %d 3 grass_block' % Y); check('/place feature gives 1', value('place feature oak 3 %d 3' % (Y + 1)) == 1)
at = lambda x, y, z: B.name(G.state(x, y, z))
check('an oak', [at(3, Y + i, 3) for i in (1, 2, 3, 4)] == ['oak_log'] * 4, [at(3, Y + i, 3) for i in range(6)]); G.shot('oak')
# a tree asks for room and not for ground (tree.rs, max_free_tree_height)
say('setblock -4 %d 4 stone' % (Y + 2)); check('none under a stone', value('place feature oak -4 %d 4' % (Y + 1), 'success') == 0 and at(-4, Y + 1, 4) == 'air', at(-4, Y + 1, 4))
check('no such template', value('place template own/nothing 0 %d 0' % (Y + 1), 'success') == 0)
check('no template far away', value('place template igloo/top 5000 70 5000', 'success') == 0)
say('fill -8 %d -8 8 %d 8 air' % (Y + 1, Y + 14))

if os.path.exists(JAR):
    cells = read('igloo/top')
    # StructureTemplate.transform: the mirror first, then the turn around the corner
    for turn, mirror, to in (('none', 'none', lambda x, z: (x, z)), ('clockwise_90', 'none', lambda x, z: (-z, x)), ('180', 'front_back', lambda x, z: (x, -z)),
                             ('counterclockwise_90', 'left_right', lambda x, z: (-z, -x))):
        check('/place template %s %s' % (turn, mirror), value('place template igloo/top 0 %d 0 %s %s' % (Y + 1, turn, mirror)) == 1)
        wrong = []
        for (x, y, z), name in cells.items():
            u, w = to(x, z)
            if name != 'structure_void' and at(u, Y + 1 + y, w) != name: wrong.append(((x, y, z), name, at(u, Y + 1 + y, w)))
        check('each of its %d blocks' % len(cells), not wrong, (len(wrong), wrong[:4])); G.shot('template_' + turn)
        say('fill -9 %d -9 9 %d 9 air' % (Y + 1, Y + 6)); say('kill @e[type=item]')
    check('one with holes', value('place template igloo/top 0 %d 0 none none 0.5 7' % (Y + 1)) == 1)
    left = sum(at(x, Y + 1 + y, z) == name for (x, y, z), name in cells.items() if name != 'air'); full = sum(n != 'air' for n in cells.values())
    check('about half of it', full * .3 < left < full * .7, (left, full)); say('fill -9 %d -9 9 %d 9 air' % (Y + 1, Y + 6))
    top, below = template('igloo/top'), template('igloo/middle') + template('igloo/bottom')
    own = [k for k in top if k not in below and k not in ('air', 'structure_block', 'snow_block', 'oak_trapdoor', 'red_bed')]
    before = {k: blocks(k) for k in own}
    check('/place structure gives 1', value('place structure igloo 3 70 3') == 1)
    G.send('tp -14.5 90 -14.5'); G.look(-45, 30); G.wait(10); G.shot('igloo'); G.send('tp 0.5 %d 0.5' % (Y + 1)); G.wait(3)
    got = {k: blocks(k) for k in own}
    check('an igloo: %s' % ', '.join('%d %s' % (top[k], k) for k in own), own and not any(before.values()) and all(got[k] == top[k] for k in own), (before, got, {k: top[k] for k in own}))
    n = blocks('snow_block') + blocks('oak_trapdoor'); check('its snow, with the trapdoor or a block of snow in its place', n == top['snow_block'] + top['oak_trapdoor'], n)
else: print('SKIP  the jar with the templates is not there')
check('no igloo where nothing is loaded', value('place structure igloo 5000 70 5000', 'success') == 0)
check('nor in another dimension', value('execute in the_nether run place structure igloo 3 70 3', 'success') == 0)
G.quit()
print('%s in %.1f s' % ('%d failed: %s' % (len(bad), bad) if bad else 'all passed', time.time() - BEGIN)); sys.exit(bool(bad))
