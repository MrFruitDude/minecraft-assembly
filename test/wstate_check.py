# Reads what t_wstate.s has saved with an NBT reader of its own. Expected names and types: Horizon's save.rs
# (build_level_files), gamerules.rs and random_sequences.rs.
import gzip, sys
from nbtfile import read
root = sys.argv[1]
f = lambda n: read(gzip.open(f'{root}/{n}.dat').read())
def data(n):
    d = f('data/minecraft/' + n); assert d['DataVersion'] == ('i', 5141) and set(d) == {'data', 'DataVersion'}; return d['data'][1]
L = f('level')['Data'][1]
assert L['difficulty_settings'][1] == {'difficulty': ('s', 'hard'), 'hardcore': ('b', 1), 'locked': ('b', 1)}
assert L['spawn'][1] == {'pos': ('I', [-100, 71, 2000]), 'dimension': ('s', 'minecraft:overworld'), 'yaw': ('f', 90.0), 'pitch': ('f', -12.5)}
assert L['initialized'] == ('b', 1) and L['allowCommands'] == ('b', 1) and L['Version'][1]['Id'] == ('i', 5141)
assert L['LastPlayed'][0] == 'l' and L['Time'] == ('l', 999)
w = data('weather'); assert w == {'clear_weather_time': ('i', 0), 'rain_time': ('i', 4999), 'thunder_time': ('i', 77777), 'raining': ('b', 1), 'thundering': ('b', 0)}, w
c = data('world_clocks'); assert c['minecraft:overworld'][1] == {'total_ticks': ('l', 123456789012), 'paused': ('b', 1)}, c
g = data('game_rules'); assert g['minecraft:random_tick_speed'] == ('i', 17) and g['minecraft:keep_inventory'] == ('b', 1) and g['minecraft:advance_time'] == ('b', 0) and g['somemod:rule'] == ('i', 5)
r = data('random_sequences'); assert (r['salt'], r['include_world_seed'], r['include_sequence_id']) == (('i', 0), ('b', 1), ('b', 1))
s = r['sequences'][1]; assert set(s) == {'minecraft:blocks/gravel', 'minecraft:entities/zombie'} and all(v[1]['source'][0] == 'J' and len(v[1]['source'][1]) == 2 for v in s.values())
print(f'wstate files: {len(g)} rules, fine')
