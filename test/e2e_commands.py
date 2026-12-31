"""Commands in the real test build: a data pack's function, schedule and predicate, /data, /locate, /advancement, another dimension,
components resolved in the chat and a click on one, attributes of a mob in its chunk's file.
usage: e2e_commands.py OUTDIR [all]     exit 0 when every check passed. E2E_BIN names another build
Without "all" the short form for test/round.sh: a function, its schedule, a predicate, the storage, a biome, an advancement, the click, and
what is there after a new start. "all" adds the pictures, the slow searches, the Nether, the End and /datapack. The last line says how long it took"""
import os, shutil, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1])
ALL = 'all' in sys.argv[2:]
BEGIN = time.time()
shutil.rmtree(OUT, ignore_errors=True)
WORLD = os.path.join(OUT, 'world')
PACK = os.path.join(WORLD, 'datapacks/own')
B = Blocks()
LOWEST = 195                                               # the middle of the chat's lowest line, as in e2e_chatlink.py
bad = []


def check(name, ok, seen=''):
    print('%s  %5.1f s  %s%s' % ('ok  ' if ok else 'FAIL', time.time() - BEGIN, name, '' if ok else '   seen %s' % (seen,)), flush=True)
    if not ok: bad.append(name)
def put(path, text):
    p = os.path.join(PACK, path); os.makedirs(os.path.dirname(p), exist_ok=True); open(p, 'w').write(text)
def say(text, n=1): G.send('chat ' + text); G.wait(n)
def has(item): return any(v[0] == item for v in G.inv().values())
def when(test, name):
    """/execute if|unless TEST gives a paper"""
    say('/clear'); say('/execute %s run give @s paper' % test, 2); check(name, has('paper'), G.inv())
def floor(y=200, x=0):
    G.send('tp %d.5 %d 0.5' % (x, y + 1)); s = B.named['stone']['first']
    for i in range(x - 4, x + 5):
        for z in range(-4, 5): G.send('setstate %d %d %d %d' % (i, y, z, s))
    G.ready(); G.send('tp %d.5 %d 0.5' % (x, y + 1)); G.wait(5)
def life(name, *more):
    g = Game(OUT, WORLD, *more, '--radius', '3', '--no-audio', size=(854, 480), name=name); g.ready(); return g


G = life('life1', '--seed', '42', '--creative')             # the world is made, then its pack is put in
check('a new world closes', G.quit() == 0)
put('pack.mcmeta', '{"pack":{"description":"","min_format":101,"max_format":101}}')
put('data/o/function/one.mcfunction', 'scoreboard players add x n 1\nschedule function o:later 5t\n')
put('data/o/function/later.mcfunction', 'scoreboard players add x n 10\n')
put('data/o/predicate/pig.json', '{"type":"entity_properties","entity":"this","predicate":{"entity_type":"pig"}}')
G = life('life2')
floor()
say('/gamerule spawn_mobs false'); say('/scoreboard objectives add n dummy'); say('/scoreboard players set x n 0')
say('/function o:one'); when('if score x n matches 1', 'a function ran')
G.wait(8); when('if score x n matches 11', 'the one it scheduled ran')
say('/summon pig 2.5 201 2.5 {NoAI:1b,Tags:[own]}', 2)                       # wild ones may be near
when('if entity @e[predicate=o:pig]', 'a predicate of the pack finds the pig')
when('unless entity @s[predicate=o:pig]', 'and not the player')
say('/data merge storage t:t {a:{b:[1,2,3]}}'); when('if data storage t:t a.b[2]', '/data keeps something')
say('/attribute @e[tag=own,limit=1] movement_speed modifier add t:s 1 add_multiplied_base')
say('/attribute @e[tag=own,limit=1] max_health base set 17')
if ALL:
    say('/execute store result score v n run locate structure #minecraft:village')
    when('if score v n matches 1..', '/locate finds a village')
say('/scoreboard players set v n 0'); say('/execute store success score v n run locate biome minecraft:desert')
when('if score v n matches 1', '/locate finds a desert')
if ALL:
    say('/setblock 3 201 0 bell'); say('/execute store result score v n run locate poi minecraft:meeting')
    when('if score v n matches 3', '/locate poi finds the bell three blocks away'); say('/setblock 3 201 0 air')
    say('/scoreboard players set v n 7'); say('/execute store success score v n run locate biome minecraft:the_end')
    when('if score v n matches 0', 'and no End in the Overworld')
say('/execute store success score v n run advancement grant @s only minecraft:story/root')
when('if score v n matches 1', '/advancement grants one')
# components: a score put in, and a click on the text in "extra" runs the command
def point(x, y): G.send('mouse %d %d' % (x * 2, y * 2)); G.wait(2)            # GUI pixels, two of the window's each
def click(x, y): point(x, y); G.send('mdown 0 0'); G.wait(1); G.send('mup 0 0'); G.wait(3)
def differ(a, b, box):
    """how many pixels of the box are not the same in two shots"""
    (w, h, p), (_, _, q) = a, b
    x0, y0, x1, y1 = box                                   # the light of the day moves every pixel by 1 now and then
    return sum(max(abs(p[i + k] - q[i + k]) for k in range(3)) > 40 for y in range(y0, y1) for i in range((y * w + x0) * 4, (y * w + x1) * 4, 4))
if ALL:
    G.look(0, 60); say('/clear'); none = G.shot('bar_without')
    say('/title @s actionbar {selector:"@e[type=pig]",color:aqua}'); bar = G.shot('bar')
    check('the names of a selector stand over the hotbar', differ(none, bar, (380, 330, 474, 410)) > 40, differ(none, bar, (380, 330, 474, 410)))
    say('/tellraw @s {text:"over",hover_event:{action:show_text,value:{score:{name:x,objective:n}}}}', 3)
    G.tap(17); G.wait(3); point(400, 20); G.wait(20); none = G.shot('hover_not'); G.wait(5); still = G.shot('hover_not2')
    point(12, LOWEST); G.shot('hover'); BOX = (24, 340, 120, 400); on = G.shot('hover')
    noise, seen = differ(none, still, BOX), differ(none, on, BOX)
    check('the mouse over a text shows its hover', noise < 100 and seen > 400, (noise, seen))
    G.tap(ESC); G.wait(3)
say('/tellraw @s {text:"take ",extra:[{score:{name:x,objective:n},color:gold}],click_event:{action:run_command,command:"/give @s emerald"}}', 3)
G.tap(17); G.wait(3); click(8, LOWEST); G.shot('chat_asked')
if has('emerald'): print('      it ran at once, as in Horizon')
else: print('      it asked first'); click(80, 154); G.wait(5)
G.shot('chat_clicked')
check('the command of a resolved component runs', G.count('emerald') == 1, G.inv())
for _ in range(3):
    if G.screen(): G.tap(ESC); G.wait(3)
if ALL:
    # another dimension and back
    def there(dim, x, y): say('/execute in minecraft:%s run tp @s %.1f %d 0.5' % (dim, x, y), 40); G.ready()
    there('the_nether', 0.5, 100)
    say('/clear'); say('/execute if dimension minecraft:the_nether run give @s paper', 2)
    check('tp into the Nether', has('paper'), (G.pos(), G.inv()))
    # a typed /locate looks beside the game: it goes on meanwhile, and the answer comes later. "execute store" waits for its own.
    # The biome the_end is only in the middle of the End, so from far out the search goes everywhere and finds nothing
    there('the_end', 20000.5, 201); floor(x=20000); G.look(0, 60)
    say('/scoreboard players set v n 7')
    t = time.time(); say('/execute store success score v n run locate biome minecraft:the_end'); G.pos(); long = time.time() - t
    when('if score v n matches 0', 'far out in the End there is no middle of it')
    def slowest(seconds):
        """the longest tick with its frame in that time. In the script ticks do not wait for the clock"""
        m, end = 0, time.time() + seconds
        while time.time() < end: t = time.time(); G.wait(1); m = max(m, time.time() - t)
        return m
    def red():
        """pixels of the chat's lowest line in the color of a command that failed"""
        w, h, p = G.shot('locate')
        return sum(sorted(p[i:i + 3])[2] > 200 and sorted(p[i:i + 3])[1] < 120 for y in range(380, 398) for i in range((y * w + 4) * 4, (y * w + 500) * 4, 4))
    usual = slowest(0.5); G.wait(240); before = red()      # the chat's older lines have faded
    t = time.time(); G.send('chat /locate biome minecraft:the_end'); worst = slowest(max(long * 0.8, 0.05))
    print('      a search for nothing: %.2f s; longest tick beside it %.1f ms, without one %.1f ms' % (long, worst * 1000, usual * 1000))
    check('no tick takes 50 ms while a typed /locate looks', worst < 0.05, (worst, usual, long))
    while time.time() - t < 20 and red() < 100: G.wait(2)
    seen = red(); check('and its answer comes', before == 0 and seen >= 100, (before, seen))
    print('      after %.2f s' % (time.time() - t))
    G.send('chat /locate biome minecraft:the_end'); G.wait(1)                    # leaving the End ends this one
    there('overworld', 0.5, 201)
    when('if dimension minecraft:overworld', 'and back')
    G.send('chat /locate biome minecraft:pale_garden')                           # and the end of the world this one
check('the game ends well', G.quit() == 0)

G = life('life3'); G.wait(20)
when('if score x n matches 11', 'scores are there again')
when('if data storage t:t a.b[2]', 'the storage too')
say('/execute store result score v n run attribute @e[tag=own,limit=1] movement_speed modifier value get t:s')
when('if score v n matches 1', 'the modifier of the pig')
say('/execute store result score v n run attribute @e[tag=own,limit=1] max_health base get')
when('if score v n matches 17', 'and the base of its health')
if ALL:
    say('/datapack disable "file/own"')
check('the game ends well again', G.quit() == 0)

if ALL:
    G = life('life4'); G.wait(20)
    say('/scoreboard players set x n 0'); say('/function o:one'); G.wait(8)
    when('if score x n matches 0', 'a pack that was turned off stays off')
    say('/datapack enable "file/own"', 2); say('/function o:one'); when('if score x n matches 1..', 'and comes on again')
    check('the game ends well at last', G.quit() == 0)
print('commands e2e: %d failed, %.1f s' % (len(bad), time.time() - BEGIN))
if not bad: shutil.rmtree(WORLD, ignore_errors=True)          # pictures and logs stay
sys.exit(1 if bad else 0)
