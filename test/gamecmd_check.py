# Reads what t_gamecmd.s has saved with an NBT reader of its own. Names and types: Horizon's chat.rs save_world_state
# (world_clocks.dat); game.rs sync_level (GameType is the player's own mode).
import gzip, sys
from nbtfile import read
root = sys.argv[1]
f = lambda n: read(gzip.open(f'{root}/{n}.dat').read())
c = f('data/minecraft/world_clocks')['data'][1]
if sys.argv[2] == 'set':
    assert c['minecraft:overworld'][1] == {'total_ticks': ('l', 6000), 'rate': ('f', 2.5), 'partial_tick': ('f', 0.5), 'paused': ('b', 1)}, c
    assert c['minecraft:the_end'][1] == {'total_ticks': ('l', 400), 'paused': ('b', 1)}, c
else:                                   # what a new clock has is left out again
    assert c['minecraft:overworld'][1] == {'total_ticks': ('l', 6000)}, c
    assert c['minecraft:the_end'][1] == {'total_ticks': ('l', 401)}, c
L = f('level')['Data'][1]
assert L['GameType'] == ('i', 0), L['GameType']
