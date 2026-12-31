"""Ender pearls while who threw them is in another dimension, in the real test build: the pearl keeps its chunk going and fetches the player,
for 5 damage; not after the game was closed. usage: E2E_BIN=<test build> e2e_pearl.py OUTDIR     exit 0 when every check passed"""
import os, shutil, sys
for d in (os.path.dirname(os.path.abspath(__file__)), os.path.join(os.getcwd(), 'test')): sys.path.append(d)
from dimgame import *

OUT = os.path.abspath(sys.argv[1]); W = os.path.join(OUT, 'world')
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
HOME, NETHER = (100.5, 199, 100.5), (20.5, 109, 30.5)


def hp(): g('pos'); return float(g.hp.split()[1])
def near(p, q, d=1.5): return all(abs(a - b) <= d for a, b in zip(p, q))
def pearl():
    """nine blocks above the ground at home, slower and slower: down after some 230 ticks"""
    g('chat /summon minecraft:ender_pearl 103.5 208 103.5 {NoGravity:1b,Motion:[0d,-0.1d,0d],Owner:[I;%s]}' % ','.join(map(str, WHO)))


g = Game(OUT, W, seed=42)
g('ready', 'fly 1', 'spawning 0', 'chat /gamerule natural_health_regeneration false', 'chat /tp @s 100.5 200 100.5', 'ready', 'chat /fill 95 198 95 106 198 106 minecraft:stone')
g.go('the_nether', 20.5, 112, 30.5); g('fly 1', 'chat /fill 16 108 26 25 108 35 minecraft:stone', 'chat /fill 16 109 26 25 114 35 minecraft:air')
g.go('overworld', *HOME); g('save'); WHO = player(W)['UUID'][1]
g('chat /gamemode survival', 'wait 5'); check(near(g.pos(), HOME) and hp() == 20, 'at home, unhurt', g.pos(), g.hp)

pearl(); g('wait 5'); check(len(g.ents('ender_pearl')) == 1, 'it is on its way', g.ents('ender_pearl'))
g.go('the_nether', *NETHER); g('wait 40'); check(near(g.pos(), NETHER) and hp() == 20, 'the player is in the Nether, and it still flies', g.pos(), g.hp)
g('wait 230', 'ready', 'wait 5'); p = g.pos(); check(near(p, (103.5, 199, 103.5)) and hp() == 15, 'it has fetched them home, for 5 damage', p, g.hp)
check(not g.ents('ender_pearl') and g.at(100, 198, 100) != 0, 'and is gone', g.ents('ender_pearl'))

g('chat /gamemode creative', 'chat /gamemode survival', 'chat /tp @s 100.5 199 100.5', 'wait 100'); h = hp(); pearl(); g('wait 5')
g.go('the_nether', *NETHER); g('wait 40'); check(g.end() == 0, 'closed while it flies')
g = Game(OUT, W); g('ready', 'spawning 0', 'wait 300'); check(near(g.pos(), NETHER), 'opened again: nobody fetches them', g.pos())
g.go('overworld', *HOME); g('wait 5'); check(len(g.ents('ender_pearl')) == 1, 'at home it is still in the air', g.ents('ender_pearl'))
g('wait 260'); p = g.pos(); check(near(p, (103.5, 199, 103.5)) and not g.ents('ender_pearl'), 'and comes down', p); check(g.end() == 0, 'closed')
done(OUT)
