#!/usr/bin/env python3
"""Mobs that structures bring. The lists _spawn_structure reads against spawn_overrides of the player's own jar, and t_sgspawn
(sh test/sg_build.sh t_sgspawn) at two places of every kind, 24 s:  python3 test/sg_spawns.py [PROGRAM]"""
import json, os, shutil, subprocess, sys, zipfile
sys.dont_write_bytecode = True
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if not os.path.exists(ROOT + '/tools/pack'):
    ROOT = os.getcwd()
sys.path.insert(0, ROOT + '/tools/pack')
import export
PROG = sys.argv[1] if len(sys.argv) > 1 else 'build/t_sg/t_sgspawn'
CATS = 'monster creature ambient axolotls underground_water_creature water_creature water_ambient misc'.split()
# overworld: hut, outpost, monument, city, chambers; nether: fortress (sg_server.py's /locate answers, in chunks)
PLACES = [(1234, 0, '-31,119 -108,75 13,13 13,60 13,21'), (1234, 1, '14,8'),
          (-9077, 0, '104,-33 10,34 67,-55 267,86 15,4'), (-9077, 1, '-25,18')]


def entry(e, types):
    c = e['count'] if 'count' in e else {'min_inclusive': e['minCount'], 'max_inclusive': e['maxCount']}
    const = isinstance(c, int) or 'value' in c
    lo, hi = (c, c) if isinstance(c, int) else (c['value'], c['value']) if 'value' in c else (c['min_inclusive'], c['max_inclusive'])
    return types[e['type']], int(const), e['weight'], lo, hi


def main():
    z = zipfile.ZipFile(export.client_jar())
    at = 'data/minecraft/worldgen/structure/'
    want = {n[len(at):-5]: json.loads(z.read(n)) for n in z.namelist() if n.startswith(at) and n.endswith('.json')}
    reg = json.load(open('build/pack/export/report_registries.json'))['minecraft:entity_type']['entries']
    types = {k: v['protocol_id'] for k, v in reg.items()}
    out = subprocess.run([PROG], env=dict(os.environ, SG_LISTS=' '.join('minecraft:' + n for n in want)),
                         capture_output=True, text=True, check=True).stdout
    got, cur, cat = {}, None, None
    for line in out.splitlines():
        k, *v = line.split()
        if k == 'S':
            cur = got[v[0].replace('minecraft:', '')] = {}
        elif k == 'C':
            cat = cur[CATS[int(v[0])]] = (int(v[1]), [])
        elif k == 'E':
            cat[1].append(tuple(map(int, v)))
    bricks = got.pop('bricks')
    bad = 0
    for n, s in want.items():
        w = {c: (int(o['bounding_box'] == 'piece'), [entry(e, types) for e in o['spawns']])
             for c, o in s.get('spawn_overrides', {}).items()}
        if got.get(n) != w:
            bad += 1
            print('differs', n, got.get(n), w)
        elif w:
            print(' ', n, {c: ('piece' if p else 'box', len(l)) for c, (p, l) in w.items()})
    if bricks['monster'][1] != got['fortress']['monster'][1]:
        bad += 1
        print('differs: over bricks', bricks)
    print(len(want), 'structures,', bad, 'with other lists')
    for seed, dim, places in PLACES:
        d = 'build/t_sg/spawnworld'
        shutil.rmtree(d, ignore_errors=True)
        os.mkdir(d)
        r = subprocess.run([PROG], env=dict(os.environ, SG_DIR=d, SG_SEED=str(seed), SG_DIM=str(dim), SG_PLACES=places),
                           capture_output=True, text=True, timeout=120)
        print(r.stdout, end='')
        bad += r.returncode != 0 or ' 0 failures' not in r.stdout
        shutil.rmtree(d)
    sys.exit(bad != 0)


main()
