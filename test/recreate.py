# test/recreate.py PROGRAM FOLDER: worlds for Re-Create, and what must come out of them. Expected values follow Horizon's
# create_world.rs of_world, save.rs read_root and of_generator, preset_generation.rs, gamerules.rs from_nbt_with_registry
import os, shutil, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from nbtsmall import *
prog, D = sys.argv[1], sys.argv[2]
shutil.rmtree(D, True); os.makedirs(D)
def ws(seed=L(5), dims=None, **k): r = {'dimensions': gen() if dims is None else dims, **k}; return r if seed is None else {'seed': seed, **r}
cases = []
def world(name, want, data=None, settings=None, rules=None, wrules={}, file='level.dat', extra={}):
    p = '%s/%s' % (D, name); os.makedirs(p)
    base = {'version': I(19133), 'LevelName': name, 'GameType': I(0), 'allowCommands': B(0), 'difficulty_settings': {'difficulty': 'normal', 'hardcore': B(0), 'locked': B(0)}}
    base.update(data or {}); base = {k: v for k, v in base.items() if v is not None}
    dat(p + '/' + file, {'Data': base})
    if settings is not None: dat(p + '/data/minecraft/world_gen_settings.dat', settings if type(settings) is bytes else {'data': settings, 'DataVersion': I(5141)})
    if rules is not None: dat(p + '/data/minecraft/game_rules.dat', rules if type(rules) is bytes else {'data': rules, 'DataVersion': I(5141)})
    for f, c in extra.items(): dat(p + '/' + f, c)
    w = dict(ok=1, mode=0, diff=2, cheats=0, type=0, struct=1, bonus=0, seed='5', name=name); w.update(want)
    cases.append((p, w, wrules))
ds = lambda d, h=0: {'difficulty_settings': {'difficulty': d, 'hardcore': B(h), 'locked': B(0)}}
world('plain', {}, settings=ws())
world('negative', dict(seed='-9223372036854775808'), settings=ws(L(-2**63)))
world('big', dict(seed='9223372036854775807'), settings=ws(L(2**63 - 1)))
world('creative, cheats off', dict(mode=2), {'GameType': I(1)}, ws())
world('survival, cheats on', dict(cheats=1), {'allowCommands': B(1)}, ws())
world('cheats no byte', dict(cheats=0), {'allowCommands': I(1)}, ws())
world('adventure', dict(mode=0), {'GameType': I(2)}, ws())
world('spectator', dict(mode=0), {'GameType': I(3)}, ws())
world('hardcore', dict(mode=1, diff=3), ds('hard', 1), ws())
world('hardcore creative', dict(mode=1, diff=1, cheats=1), {'GameType': I(1), 'allowCommands': B(1), **ds('easy', 1)}, ws())
for i, d in enumerate(('peaceful', 'easy', 'normal', 'hard')): world(d, dict(diff=i), ds(d), ws())
world('odd difficulty', dict(diff=2), ds('brutal'), ws())
world('old difficulty', dict(diff=3, mode=1), {'difficulty_settings': None, 'Difficulty': B(3), 'hardcore': B(1)}, ws())
world('no name', dict(name='World'), {'LevelName': None}, ws())
world('empty name', dict(name=''), {'LevelName': ''}, ws())
world('umlaut', dict(name='Grüße 世界'), {'LevelName': 'Grüße 世界'}, ws())
# the generator
world('flat', dict(type=1), settings=ws(dims=FLAT))
world('large', dict(type=2), settings=ws(dims=gen('minecraft:large_biomes')))
world('amplified', dict(type=3), settings=ws(dims=gen('minecraft:amplified')))
world('single', dict(type=4), settings=ws(dims=gen(source='minecraft:fixed')))
world('other noise', dict(type=0), settings=ws(dims=gen('minecraft:caves', 'minecraft:fixed')))
world('debug', dict(type=0), settings=ws(dims=gen(kind='minecraft:debug')))
world('named', dict(type=3), settings=ws(**{'horizon:world_preset': 'minecraft:amplified'}))
world('named by a pack', dict(type=2), settings=ws(dims=gen('minecraft:large_biomes'), **{'horizon:world_preset': 'example:odd'}))
world('switches', dict(struct=0, bonus=1), settings=ws(generate_structures=B(0), bonus_chest=B(1)))
# settings that are not whole: the seed counts all the same, the rest does not
world('no dimensions', dict(seed='5'), settings={'seed': L(5), 'bonus_chest': B(1), 'generate_structures': B(0)})
world('no overworld', {}, settings=ws(dims={'minecraft:the_nether': gen()['minecraft:the_nether']}, bonus_chest=B(1)))
world('stem without generator', {}, settings=ws(dims={**FLAT, 'a:b': {'type': 'minecraft:overworld'}}))
world('stem without type', {}, settings=ws(dims={**FLAT, 'a:b': {'generator': {'type': 'minecraft:noise'}}}))
world('own type', dict(type=1), settings=ws(dims={**FLAT, 'a:b': {'type': {'height': I(384)}, 'generator': {'type': 'minecraft:noise'}}}))
world('no settings', dict(seed='0'))
world('broken settings', dict(seed='0'), settings=b'nothing')
world('old seed', dict(seed='-77', type=2, struct=0, bonus=1), {'WorldGenSettings': ws(L(-77), gen('minecraft:large_biomes'), generate_structures=B(0), bonus_chest=B(1))})
world('file before old', dict(seed='5', type=1), {'WorldGenSettings': ws(L(-77), gen('minecraft:large_biomes'))}, ws(dims=FLAT))
world('old when the file is not whole', dict(seed='5', type=2), {'WorldGenSettings': ws(L(-77), gen('minecraft:large_biomes'))}, {'seed': L(5)})
world('file without seed', dict(seed='-77', type=2), {'WorldGenSettings': ws(L(-77), gen('minecraft:large_biomes'))}, ws(None, FLAT))
# level.dat
world('only old', {}, settings=ws(), file='level.dat_old')
world('broken with old', dict(mode=2), {'GameType': I(1)}, ws(), file='level.dat_old', extra={'level.dat': b'nothing'})
for n in ('nothing', 'broken', 'no Data', 'folder'):
    p = '%s/%s' % (D, n); os.makedirs(p + '/level.dat' if n == 'folder' else p); cases.append((p, dict(ok=0), {}))
dat(D + '/broken/level.dat', b'\x1f\x8bjunk'); dat(D + '/no Data/level.dat', {'data': {}})
# the rules: by either name, only with the right tag and in range
world('rules', {}, settings=ws(), wrules={'keep_inventory': 1, 'random_tick_speed': 40, 'fall_damage': 0, 'max_entity_cramming': 7},
      rules={'minecraft:keep_inventory': B(1), 'minecraft:random_tick_speed': I(40), 'fall_damage': B(0), 'max_entity_cramming': I(7),
             'minecraft:mob_drops': I(0), 'minecraft:respawn_radius': B(3), 'minecraft:max_command_sequence_length': I(-5), 'other:rule': B(1)})
world('full name first', {}, settings=ws(), wrules={'keep_inventory': 0}, rules={'keep_inventory': B(1), 'minecraft:keep_inventory': B(0)})
world('wrong full name', {}, settings=ws(), rules={'keep_inventory': B(1), 'minecraft:keep_inventory': I(1)})
world('broken rules', {}, settings=ws(), rules=b'nothing')
r = subprocess.run([prog] + [c[0] for c in cases], capture_output=True)
if r.returncode: sys.exit('the program ended with %d' % r.returncode)
bad = 0; got = []
for line in r.stdout.decode().split('\n')[:-1]:
    f = line.split('\t')
    if f[0] == 'W': got.append((f[1:], {}))
    else: got[-1][1][f[1]] = tuple(map(int, f[2:]))
def no(*a):
    global bad; bad += 1; print('FAIL', *a)
if len(got) != len(cases): no('worlds', len(got), len(cases))
known = set(got[0][1])
for (p, w, wr), (f, rules) in zip(cases, got):
    n = os.path.basename(p); have = dict(zip(('ok', 'mode', 'diff', 'cheats', 'type', 'struct', 'bonus'), map(int, f[1:8])), seed=f[8], name=f[9])
    for k, v in w.items():
        if have[k] != v: no(n, k, 'is', repr(have[k]), 'not', repr(v))
    if not w['ok']: continue
    for k in wr:
        if k not in known: no('no such rule', k)
    for k, (typ, val, default, _) in rules.items():
        if val != wr.get(k, default): no(n, 'rule', k, 'is', val, 'not', wr.get(k, default))
print('recreate: %d worlds, %d rules, %d failures' % (len(cases), len(known), bad)); sys.exit(bad > 0)
