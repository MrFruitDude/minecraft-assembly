#!/usr/bin/env python3
"""Writes docs/oracle/villager.scn: Horizon's own villager and golem scenes (tools/test_mob_ai_parity.py, read, not run) and
scenes over a village's day.     usage: python3 test/vil_scn.py"""
import ast, os, sys
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
src = open(os.path.join(R, 'reference/horizon/tools/test_mob_ai_parity.py')).read()
fn = next(n for n in ast.parse(src).body if isinstance(n, ast.FunctionDef) and n.name == 'scenarios')
env = {}; exec(compile(ast.Module([fn], []), 'scenarios', 'exec'), env)
own = [s for s in env['scenarios']() if s[0].startswith(('villager_', 'iron_golem_village', 'iron_golem_outside')) and s[0] != 'villager_golem_blocked']


def bed(x, z): return ['block %d -60 %d minecraft:red_bed[facing=north,part=foot]' % (x, z), 'block %d -60 %d minecraft:red_bed[facing=north,part=head]' % (x, z - 1)]
def man(x, z, seed, more=''): return 'mob minecraft:villager %s -60 %s 0 %d persistent%s' % (x, z, seed, more)


# three beds, one of them in a house with a door, three places of work and a bell
VILLAGE = (bed(-6, 4) + bed(-8, 4) + ['fill 6 -60 3 12 -57 9 minecraft:oak_planks', 'fill 7 -60 4 11 -58 8 minecraft:air',
           'block 9 -60 3 minecraft:oak_door[facing=south,half=lower]', 'block 9 -59 3 minecraft:oak_door[facing=south,half=upper]'] + bed(10, 7)
           + ['block -5 -60 -5 minecraft:lectern', 'block 5 -60 -6 minecraft:smithing_table', 'block 0 -60 -9 minecraft:loom', 'block 0 -60 0 minecraft:bell'])
FAR = 'player 14.5 -60 -12.5'
THREE = [man(0.5, 2.5, 301), man(2.5, 3.5, 302), man(-2.5, 2.5, 303)]
mine = [('vday_%s' % n, 2500, 'time=%d daycycle' % t, VILLAGE + [FAR] + THREE)
        for n, t in (('morning', 1000), ('noon', 8000), ('evening', 10800), ('dawn', 22800))]
mine += [('vnight_%d' % s, 1500, 'time=12000 daycycle', VILLAGE + [man(0.5, 2.5, s)]) for s in (311, 312)]
mine += [('vwhole_day', 24000, 'time=0 daycycle', VILLAGE + [man(0.5, 2.5, 321)])]
mine += [('vjob_%s' % b, 600, 'time=2000', ['block 5 -60 3 minecraft:' + b, FAR, man(0.5, 0.5, 330 + i)]) for i, b in enumerate(
    ('barrel', 'blast_furnace', 'brewing_stand', 'cartography_table', 'cauldron', 'fletching_table', 'grindstone', 'smoker', 'stonecutter'))]
mine += [('vone_job_two_men', 800, 'time=2000', ['block 5 -60 3 minecraft:lectern', FAR, man(0.5, 0.5, 341), man(1.5, 4.5, 342)]),
         ('vone_bed_two_men', 800, 'time=12000', bed(4, 3) + [FAR, man(0.5, 0.5, 343), man(1.5, 5.5, 344)]),
         ('vjob_taken_away', 500, 'time=2000', ['block 5 -60 3 minecraft:lectern', 'at 250 block 5 -60 3 minecraft:air', FAR, man(0.5, 0.5, 345)]),
         ('vbed_taken_away', 900, 'time=12100', bed(4, 3) + ['at 500 block 4 -60 3 minecraft:air', 'at 500 block 4 -60 2 minecraft:air', FAR, man(0.5, 0.5, 346)]),
         ('vhurt', 400, 'time=3000', VILLAGE + ['player 3.5 -60 2.5', 'hurt 40 0', 'hurt 100 0', man(0.5, 2.5, 347), man(5.5, 1.5, 348)]),
         ('vzombie', 500, 'time=3000', VILLAGE + [FAR, man(0.5, 2.5, 349), man(2.5, 3.5, 350), 'mob minecraft:zombie 6.5 -60 0.5 90 351 persistent noai']),
         ('vplayer_near', 800, 'time=3000', VILLAGE + ['player 3.5 -60 4.5 hand=minecraft:emerald', man(0.5, 2.5, 352, ' profession=librarian level=2 xp=12')]),
         ('vnitwit', 600, 'time=3000', VILLAGE + [FAR, man(0.5, 2.5, 353, ' profession=nitwit')]),
         ('vchild', 2000, 'time=2500 daycycle', VILLAGE + [FAR, man(0.5, 2.5, 354, ' age=-24000'), man(2.5, 3.5, 355)]),
         ('vgolem_day', 2000, 'time=3000', VILLAGE + [FAR] + THREE + ['mob minecraft:iron_golem 4.5 -60 2.5 0 356 persistent']),
         ('vgolem_far', 1200, 'time=3000', VILLAGE + [FAR, man(0.5, 2.5, 357), 'mob minecraft:iron_golem 40.5 -60 2.5 0 358 persistent']),
         ('vgolem_alone', 1500, 'time=3000', VILLAGE + ['mob minecraft:iron_golem 4.5 -60 2.5 0 359 persistent'])]
all_ = [(n, t, o, l) for n, t, l, o in ((s[0], s[1], s[3], s[2]) for s in own)] + mine
assert len({s[0] for s in all_}) == len(all_)
with open(os.path.join(R, 'docs/oracle/villager.scn'), 'w') as f:
    f.write('# Scenes for the villagers in the language of Horizon\'s mob_ai_probe, written by test/vil_scn.py. See villager.md.\n')
    for i, (name, ticks, opts, lines) in enumerate(all_):
        f.write('# %d\nscenario %s ticks=%d %s\norigin 0 0\n%s\nend\n' % (i, name, ticks, opts, '\n'.join(lines)))
lines = sum(t * sum(l.startswith('mob ') for l in b) for _, t, _, b in all_)
print(len(own), 'of Horizon,', len(mine), 'own;', lines, 'mob lines')
