"""What somebody picks up flies to them (entmodel.s _entm_take, take.inc) in the real test build: a red block and an orange one
stay in the picture for a moment after they are in the inventory, and are gone soon after.
usage: E2E_BIN=<test build> e2e_pickup.py OUTDIR     exit 0 when every check passed

With a build that writes "TAKE type T id I by B count N of M" to stderr for every call, also who takes what:
mobs of several kinds, an arrow, an orb."""
import os, re, shutil, sys
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1]); Y, W, H = 200, 854, 480
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
bad = []


def check(what, ok, seen=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok:
        bad.append(what)


def coloured(shot, red):
    """How many pixels of the world (not of the hotbar and the hand) are clearly red, or clearly orange"""
    w, h, px = shot
    n = 0
    for y in range(0, h - 60):
        for x in range(0, w * 3 // 5):
            r, g, b = px[(y * w + x) * 4:(y * w + x) * 4 + 3]
            if r > 90 and b * 3 < r and (g * 3 < r if red else r * 0.35 < g < r * 0.75):
                n += 1
    return n


G = Game(OUT, os.path.join(OUT, 'world'), '--seed', '42', '--radius', '4', '--creative', name='pickup', size=(W, H))
def cmd(l): G.send('chat /' + l)
def takes():
    G.err.flush()
    return [tuple(int(v) for v in m) for m in re.findall(r'^TAKE type (\d+) id (\d+) by (\d+) count (\d+) of (-?\d+)', open(G.err.name).read(), re.M)]


try:
    G.ready(); G.send('fly 1'); G.send('tp 0.5 %d 0.5' % (Y + 3)); G.ready()
    for r in ('send_command_feedback', 'show_advancement_messages', 'spawn_mobs'):
        cmd('gamerule %s false' % r)
    cmd('time set noon'); cmd('fill -16 %d -8 20 %d 16 minecraft:white_concrete' % (Y - 1, Y - 1))
    G.send('fly 0'); G.send('tp 0.5 %d 0.5' % Y); G.look(0, 50); cmd('clear'); G.wait(20)

    # ---- the player: a block at the feet, a little ahead
    for item, red in (('red_concrete', True), ('orange_concrete', False)):
        cmd('summon minecraft:item 0.5 %d 1.75 {PickupDelay:12s,Item:{id:"minecraft:%s",count:3}}' % (Y, item))
        G.wait(4)
        before = coloured(G.shot(item + '_lies'), red)
        for _ in range(40):
            G.wait(1)
            if G.count(item) == 3:
                break
        after = []
        for i in range(8):
            after.append(coloured(G.shot('%s_%d' % (item, i)), red)); G.wait(1)
        check('%s lies there' % item, before > 200, before)
        check('it is taken', G.count(item) == 3, G.inv())
        check('it still flies in that moment', after[0] > 60, after)
        check('and is gone after it', after[-1] < 20 and after[5] < 20, after)
        cmd('clear'); G.wait(5)

    # ---- who takes what
    if takes():
        T = {k: n for n, k in enumerate(json.load(open(os.path.join(ROOT, 'build/pack/export/core.json')))['registries']['minecraft:entity_type'])}
        def new(line, kind, limit=200):
            """After that command something is taken"""
            n = len(takes()); cmd(line)
            for _ in range(limit // 5):
                G.wait(5)
                t = [x for x in takes()[n:] if x[0] == T[('minecraft:' if 'minecraft:item' in T else '') + kind]]
                if t:
                    return t[0]
            return None
        a = new('summon minecraft:arrow 0.5 %d 1.0 {pickup:1b}' % (Y + 1), 'arrow')
        check('an arrow, by the player', a and a[2] == 0, a)
        a = new('summon minecraft:trident 0.5 %d 1.0 {pickup:1b,item:{id:"minecraft:trident",count:1}}' % (Y + 1), 'trident')
        check('a trident, by the player', a and a[2] == 0, a)
        a = new('summon minecraft:experience_orb 0.5 %d 1.5 {Value:3s}' % Y, 'experience_orb')
        check('an orb, by the player', a and a[2] == 0, a)
        # mobs, each in its own pen
        PENS = (('fox', 'apple', 1, ',CanPickUpLoot:1b', (0, 1), 1), ('panda', 'bamboo', 2, ',CanPickUpLoot:1b', (0, 2), 2), ('villager', 'bread', 5, '', (5,), 5),
                ('piglin', 'gold_ingot', 3, ',IsImmuneToZombification:1b,CanPickUpLoot:1b', (1,), 3), ('zombie', 'iron_sword', 1, ',CanPickUpLoot:1b', (1,), 1),
                ('sulfur_cube', 'iron_block', 4, ',Size:2', (1,), 4), ('dolphin', 'cod', 3, ',CanPickUpLoot:1b', (0, 3), 3))
        code = open(os.environ['E2E_BIN'], 'rb').read()              # two of them have a module of their own that the game may not have yet
        for k, (mob, item, n, more, count, whole) in enumerate(PENS):
            need = {'piglin': b'_piglin_look', 'sulfur_cube': b'minecraft:sulfur_cube_swallowable'}.get(mob, b'')
            if need not in code:
                print('SKIP a %s: this build has no module for it' % mob); continue
            x = -13 + 5 * k
            cmd('fill %d %d 8 %d %d 12 minecraft:glass' % (x - 2, Y, x + 2, Y + 2)); cmd('fill %d %d 9 %d %d 11 minecraft:air' % (x - 1, Y, x + 1, Y + 2))
            cmd('setblock %d %d 10 minecraft:glass' % (x, Y + 3))
            if mob == 'dolphin':
                cmd('fill %d %d 9 %d %d 11 minecraft:water' % (x - 1, Y, x + 1, Y + 1))
            cmd('summon minecraft:%s %.1f %d 10.5 {PersistenceRequired:1b%s}' % (mob, x + .5, Y, more)); G.wait(10)
            who = [e for e in G.ents(mob)]
            check('a %s is there' % mob, len(who) == 1, who)
            t = new('summon minecraft:item %.1f %d 10.5 {PickupDelay:2s,Item:{id:"minecraft:%s",count:%d}}' % (x + .5, Y, item, n), 'item', 400)
            check('a %s takes %s, %s of %d' % (mob, item, count[-1], whole), t and who and t[2] == who[0]['id'] and t[3] in count and t[4] == whole, (t, who))
except Dead as e:
    check('the game runs to the end', False, e)
finally:
    G.kill()
print('e2e_pickup: %d failures' % len(bad))
sys.exit(1 if bad else 0)
