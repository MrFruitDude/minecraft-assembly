"""Names of mobs in the real test build: a name tag, a named killer from a saved world, a team's color in the death line.
usage: e2e_names.py OUTDIR     exit 0 when every check passed.  E2E_BIN=... picks the test build.
A line in the chat is checked against the same words from /tellraw below it, pixel by pixel. /tellraw shows no colors yet, so
those are checked by where they begin and end."""
import glob, gzip, math, os, shutil, struct, sys, time, zlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1])
bad, S = [], 151
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
T0 = time.time()


def check(name, ok, seen=''):
    print('%5.1f %s  %s%s' % (time.time() - T0, 'ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)
def cmd(line, n=1): G.send('chat /' + line); G.wait(n)
def here(kind): return [e for e in G.ents(kind) if abs(e['pos'][1] - S) < 6 and math.hypot(e['pos'][0] - 8, e['pos'][2] - 12) < 30]
def plain(v):
    if isinstance(v, tuple): v = v[1]
    if isinstance(v, dict): return {n: plain(x) for n, x in v.items()}
    return [plain(x) if isinstance(x, tuple) else x for x in v] if isinstance(v, list) else v
def saved():
    r = []
    for f in glob.glob(os.path.join(OUT, 'world/**/entities/*.mca'), recursive=True):
        d = open(f, 'rb').read()
        for i in range(1024 if len(d) >= 8192 else 0):
            at = struct.unpack_from('>I', d, i * 4)[0] >> 8
            if at:
                n, kind = struct.unpack_from('>IB', d, at * 4096); b = d[at * 4096 + 5:at * 4096 + 4 + n]
                r += plain(nbtfile.read(zlib.decompress(b) if kind == 2 else gzip.decompress(b) if kind == 1 else b))['Entities']
    return r
def gold(name):
    """How many pixels above the middle have the hue of gold, however dark the night makes it"""
    w, h, px = G.shot(name); n = 0
    for y in range(h // 5, h // 2):
        for x in range(w // 3, w * 2 // 3):
            r, g, b = px[(y * w + x) * 4:(y * w + x) * 4 + 3]
            n += r > 90 and b < r // 4 and abs(g * 3 - r * 2) < r // 3
    return n
RED, WHITE, AQUA = (True, False, False), (True, True, True), (False, True, True)
def row(shot, i, s):
    """The bright pixels of the chat's line i from below: {(x, y): color}"""
    w, h, px = shot; r = {}; top = h - (40 + 9 * (i + 1)) * s
    for y in range(top, top + 9 * s):
        for x in range(4 * s, 324 * s):
            p = px[(y * w + x) * 4:(y * w + x) * 4 + 3]
            if max(p) > 150: r[x, y - top] = tuple(c > 150 for c in p)
    return r
def judge(what, got, want, parts, ends):
    """got has the words of want; its colors from left to right are parts, each up to the end of the words in ends"""
    upto = max(x for x, _ in ends[-1]) if ends else 1 << 30      # behind it: italics, another shape
    a, b = ({c for c in r if c[0] <= upto} for r in (got, want))
    check(what + ': the words', len(b) > 200 and a == b, '%d of %d pixels differ' % (len(a ^ b), len(b)))
    seen = []
    for x, _ in sorted(got):
        c = {got[k] for k in got if k[0] == x}
        if not seen or seen[-1][0] != c: seen.append([c, x])
        seen[-1][1] = x
    check(what + ': its colors', [c for c, _ in seen] == [{c} for c in parts]
          and all(end == max(x for x, _ in e) for (_, end), e in zip(seen, ends)), seen)
def die(what, words, parts=(WHITE,), limit=400, how=lambda: G.send('hurt 17')):
    """Waits for the death, then compares the line with the words, a list that grows from color to color"""
    cmd('effect give @s minecraft:instant_health 1 6'); how(); n = 0
    while not G.vit()['dead'] and n < limit: G.wait(4); n += 4
    G.shot(what + '_screen'); check(what + ': dead', G.vit()['dead'] == 1, G.vit())
    cmd('gamemode creative'); G.send('respawn'); G.wait(2); G.look(0, 89)
    for t in words: cmd('tellraw @s "%s"' % t)
    G.wait(2); shot = G.shot(what); n = len(words); s = G.gui_scale()
    told = [row(shot, n - 1 - k, s) for k in range(n)]
    judge(what, row(shot, n + 1, s), told[-1], parts, told[:len(parts) - 1])       # the change of game mode is between them
BAR = 'CustomName:{text:"%s",color:"red"}' % ('\u2588' * 8)
def red(name):
    """How many pixels of such a bar are on the screen"""
    w, h, px = G.shot(name)
    return sum(200 < px[i] < 240 and 65 < px[i + 1] < 85 and 65 < px[i + 2] < 85 for i in range(0, w * h * 3, 4))   # in daylight; the chat's is 255, 85, 85
def plate(kind, dist, nbt, name, up=1):
    """The bar over a new thing that far ahead: its pixels"""
    # The previous mob dies in 20 ticks. Its particles can cover a distant name for
    # another 82 ticks (particle.s, k_poof and c_life). Leave the sightline clear.
    cmd('kill @e[type=!player]', 105); G.send('tp 8.5 %d 5.5' % S); G.look(0, 0)
    cmd('summon minecraft:%s 8.5 %s %s {NoGravity:1b,NoAI:1b,Silent:1b,%s%s}' % (kind, S + up, 5.5 + dist, BAR, nbt), 3)
    return red(name)
def arena():
    cmd('kill @e[type=!player]', 25); cmd('kill @e[type=!player]', 25)
    cmd('fill 0 150 2 16 150 23 minecraft:obsidian'); G.send('tp 8.5 %d 5.5' % S); G.look(0, 10); G.wait(2)


G = Game(OUT, os.path.join(OUT, 'world'), '--seed', '5', '--creative', name='names'); G.ready(); G.send('spawning 0')
cmd('gamerule advance_time false'); cmd('time set midnight'); cmd('difficulty hard'); G.send('tp 8.5 %d 5.5' % (S + 3)); G.ready(); arena()

# ---- a name tag
cmd('summon minecraft:cow 8.5 %d 8 {CustomName:{text:"Rex",color:"aqua"},NoAI:1b,Silent:1b}' % S)
cmd('clear @s'); cmd('give @s minecraft:name_tag[minecraft:custom_name={text:"Max",color:"gold"}]', 5)
check('Rex is not golden', gold('rex') == 0); cmd('gamemode survival'); G.send('use'); G.wait(3)
check('the tag is used up', G.count('name_tag') == 0, G.inv())
check('a golden Max', gold('max') > 40, gold('max')); cmd('gamemode creative')

# ---- a slime that splits, saved in the middle of dying, and a named zombie
cmd('summon minecraft:slime 13.5 %d 16.5 {Size:1,NoAI:1b,Silent:1b,CustomName:{text:"Goo",color:"green"}}' % S, 3)
cmd('kill @e[type=minecraft:slime]', 30); small = len(here('slime')); check('the slime split', 2 <= small <= 4, here('slime'))
cmd('summon minecraft:zombie 8.5 %d 20.5 {CustomName:{text:"Grim",color:"red"},PersistenceRequired:1b}' % S)
cmd('summon minecraft:sheep 3.5 %d 12.5 {CustomName:"Dolly",NoAI:1b}' % S)
cmd('damage @e[type=minecraft:sheep,limit=1] 100 minecraft:lava', 4)
check('the sheep is dying', [e['health'] for e in here('sheep')] == [0], here('sheep'))
check('saved and closed', G.quit() == 0)
file = saved(); names = {e['id'][10:]: e.get('CustomName') for e in file if 'CustomName' in e and e['id'] != 'minecraft:slime'}
goo = [e.get('CustomName') for e in file if e['id'] == 'minecraft:slime']
check('every small slime has the name of the large one', small > 0 and goo == [{'text': 'Goo', 'color': 'green'}] * small, goo)
check('three names in the file', names == {'cow': {'text': 'Max', 'color': 'gold'}, 'zombie': {'text': 'Grim', 'color': 'red'}, 'sheep': 'Dolly'}, names)
G = Game(OUT, os.path.join(OUT, 'world'), '--creative', name='again'); G.ready(); G.send('spawning 0'); G.look(0, 10); G.wait(30)
check('the sheep has finished dying', not here('sheep'), here('sheep'))
check('Max is still golden', gold('max_again') > 40, gold('max_again'))
cmd('kill @e[type=minecraft:cow]', 25); cmd('gamemode survival')
die('grim', ['Player was slain by Grim'])

# ---- only the name has the team's color, only the item its rarity's
arena(); cmd('team add crew'); cmd('team modify crew color red'); cmd('team modify crew prefix "[C] "'); cmd('team join crew @s')
cmd('summon minecraft:zombie 8.5 %d 10.5 {CustomName:{text:"Gus",color:"green"},equipment:{mainhand:{id:"minecraft:diamond_sword",count:1,components:{"minecraft:custom_name":"Fork","minecraft:enchantments":{"minecraft:sharpness":1}}}}}' % S)
cmd('gamemode survival')
die('team', ['[C] Player', '[C] Player was slain by Gus using', '[C] Player was slain by Gus using [Fork]'], (RED, WHITE, AQUA))
cmd('team leave @s')

# ---- plates: who has one, and how far
arena(); cmd('time set noon'); ON = ',CustomNameVisible:1b'
for kind, dist, nbt, want, what in (
        ('cow', 5, ON, True, 'a name that always shows'), ('cow', 63.5, ON, True, 'also 63.5 blocks away'), ('cow', 64.5, ON, False, 'not at 64.5'),
        ('chicken', 50, ON, True, 'a small one at 50'), ('armor_stand', 63.5, ON, True, 'an armor stand at 63.5'), ('armor_stand', 64.5, ON, False, 'none at 64.5'),
        ('armor_stand', 2.5, '', False, 'aimed at, without CustomNameVisible: none'), ('armor_stand', 5, ON + ',Invisible:1b', True, 'an invisible armor stand')):
    n = plate(kind, dist, nbt, 'plate_%s_%s%s' % (kind, dist, '_seen' if 'Inv' in nbt else ''), 0 if dist < 3 else 1); check(what, (n > 0) == want, n)

# ---- Johnny attacks everything, another vindicator does not
for who in ('Jonas', 'Johnny'):
    arena(); cmd('summon minecraft:cow 8.5 %d 13.5 {NoAI:1b,Silent:1b}' % S)
    cmd('summon minecraft:vindicator 8.5 %d 10.5 {CustomName:"%s",Silent:1b,equipment:{mainhand:{id:"minecraft:iron_axe",count:1}}}' % (S, who), 3)
    whole, n = [e['health'] for e in here('cow')], 0
    while n < 80 and [e['health'] for e in here('cow')] == whole: G.wait(4); n += 4
    check(who + (' hits the cow' if who == 'Johnny' else ' leaves the cow alone'), len(whole) == 1 and (n < 80) == (who == 'Johnny'), (whole, n, G.ents()))

# ---- a named spawn egg
arena(); cmd('give @s minecraft:cow_spawn_egg[minecraft:custom_name={text:"%s",color:"red"}]' % ('\u2588' * 8), 5)
G.aim(8.5, S, 8.5); G.click(RIGHT); G.wait(3); c = here('cow'); check('a cow out of the egg', len(c) == 1, G.ents())
if c: p = here('cow')[0]['pos']; G.aim(p[0], p[1] + .9, p[2]); G.wait(1); n = red('egg'); check('it has the name of the egg', n > 100, n)
cmd('clear @s')

# ---- an end crystal, a bed in the Nether
def crystal():
    G.aim(8.5, S + 1, 7.5); G.wait(1); G.click(LEFT)
arena(); cmd('give @s minecraft:end_crystal', 5); G.aim(8.5, S, 7.5); G.click(RIGHT); G.wait(3)
check('a crystal stands', len(here('end_crystal')) == 1, G.ents()); cmd('gamemode survival')
die('crystal', ['Player was blown up by Player'], how=crystal)
def bed():
    G.aim(8.5, 101.4, 8.5); G.wait(1); G.click(RIGHT)
cmd('execute in minecraft:the_nether run tp @s 8.5 120 5.5', 5); G.send('fly 1'); G.ready()
cmd('fill 4 100 1 13 100 12 minecraft:obsidian'); cmd('fill 4 101 1 13 105 12 minecraft:air'); G.send('fly 0'); G.send('tp 8.5 101 5.5')
cmd('setblock 8 101 8 minecraft:red_bed[part=foot,facing=south]'); cmd('setblock 8 101 9 minecraft:red_bed[part=head,facing=south]', 3)
cmd('gamemode survival'); die('bed', ['Player was killed by [Intentional Game Design]'], how=bed)
check('closed', G.quit() == 0)
print('%d failed: %s' % (len(bad), ', '.join(bad)) if bad else 'all ok, %.0f s' % (time.time() - T0))
sys.exit(bool(bad))
