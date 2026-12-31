#!/usr/bin/env python3
"""_sg_place_jigsaw and _sg_place_structure (src/sgplace.s) in the running game against /place of a real Horizon server, block by block.
  python3 test/sg_place.py patch SRC OUT       a copy of main.s with the line `sgplace` for test/t_sghook.s
  python3 test/sg_place.py server              both places the same on seed 1234; the server's world stays in build/mpserver/sgplace
  python3 test/sg_place.py game OUTDIR         E2E_BIN=the test build with the hook; needs the server's world only for `compare`
  python3 test/sg_place.py more OUTDIR         twice at one place, jigsaw blocks kept, the Nether, closed and opened again; world OUTDIR/more
  uv run --no-project --with numpy python3 test/sg_place.py compare OUTDIR [WORLD SITE...]
Where the layouts are the same and the terrain is, only the chances of random processors may differ: `compare` names every pair of blocks."""
import json, os, re, sys, time
from collections import Counter
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.dont_write_bytecode = True
sys.path[:0] = [os.path.join(ROOT, 'test'), os.path.join(ROOT, 'tools/mpserver')]
THEIRS = os.path.join(ROOT, 'build/mpserver/sgplace')
R = 6           # chunks around the place that are made and compared
# name, pool or 'structure', target or structure, levels, y. Each stands 20 chunks from the next one
SITES = [('village', 'minecraft:village/plains/town_centers', 'minecraft:bottom', 6, 90),
         ('outpost', 'minecraft:pillager_outpost/base_plates', 'minecraft:bottom', 7, 100),
         ('city', 'minecraft:ancient_city/city_center', 'minecraft:city_anchor', 3, -20),
         ('igloo', 'structure', 'minecraft:igloo', 0, 0),
         ('pyramid', 'structure', 'minecraft:desert_pyramid', 0, 0),
         ('hut', 'structure', 'minecraft:swamp_hut', 0, 0),
         ('taiga', 'structure', 'minecraft:village_taiga', 0, 0),
         ('monument', 'structure', 'minecraft:monument', 0, 0),
         ('mansion', 'structure', 'minecraft:mansion', 0, 0)]


# what features make: differs with the order in which chunks are decorated, in Horizon from run to run too
WILD = re.compile(r'^(air|cave_air|water|lava|stone|deepslate|dirt|grass_block|gravel|clay|sand|sandstone|granite|andesite|diorite|tuff|.*_ore|raw_.*_block|.*dripstone.*|kelp.*|.*seagrass|.*_leaves|(oak|birch|cherry|spruce|'
                  r'dark_oak)_log|.*_petals|leaf_litter|vine|glow_lichen|.*grass|.*fern|bush|firefly_bush|.*_mushroom|sculk.*|.*moss.*|.*azalea.*|cave_vines.*|.*dripleaf.*|spore_blossom|hanging_roots|rooted_dirt|bee_nest|beehive|'
                  r'poppy|dandelion|.*tulip|azure_bluet|oxeye_daisy|cornflower|allium|lilac|rose_bush|peony|lily_.*|sugar_cane|pumpkin|magma_block|.*amethyst.*|calcite|smooth_basalt|infested_.*|snow|podzol|coarse_dirt|sweet_berry_bush|bubble_column|sea_pickle|bone_block|mud)$')


def at(i): return 1608 + 320 * (i % 3), 1608 + 320 * (i // 3)


def patch(src, out):
    s = open(src).read()
    a, b = '    CMD "place", Ls_place\n', 'Ls_place:\n'
    assert s.count(a) == 1 and s.count('\n' + b) == 1
    s = s.replace(a, a + '    CMD "sgplace", Ls_sgplace\n')
    s = s.replace('\n' + b, '\nLs_sgplace:\n    ldr x0, [x19, #G_LINEBUF]\n    bl _sg_hook\n    b Ls_number\n' + b)
    open(out, 'w').write(s)


def server():
    from sg_server import Patient
    s = Patient('sgplace')
    s.start(1234, distance=2)
    try:
        for line in ('gamerule random_tick_speed 0', 'gamerule spawn_mobs false', 'tick freeze'): print(line, s.command(line), flush=True)
        for i, (name, pool, target, levels, y) in enumerate(SITES):
            x, z = at(i); r = R * 16; t = time.time()
            s.command('forceload add %d %d %d %d' % (x - r, z - r, x + r, z + r))
            wait = [(x + a, z + b) for a in range(-r, r + 1, 16) for b in range(-r, r + 1, 16)]
            while wait and time.time() - t < 120:
                a, b = wait[-1]
                if 'passed' in ' '.join(s.command('execute if loaded %d 64 %d' % (a, b))): wait.pop()
                else: time.sleep(0.05)
            line = 'place structure %s %d %d %d' % (target, x, y, z) if pool == 'structure' else 'place jigsaw %s %s %d %d %d %d' % (pool, target, levels, x, y, z)
            print(name, 'not loaded: %d' % len(wait), s.command(line), '%.1f s' % (time.time() - t), flush=True)
        print(s.ask('console save-all flush', 240), flush=True)
    finally:
        print('stop:', s.stop(), flush=True)


def game(out):
    os.environ['DIM_OPEN'] = '1'
    from e2e_play import Game
    import shutil
    out = os.path.abspath(out); W = os.path.join(out, 'world'); bad = 0; shutil.rmtree(W, ignore_errors=True)
    refused = 'outpost', 'pyramid'          # by the Horizon server too
    for i, (name, pool, target, levels, y) in enumerate(SITES):     # a session each: little time for water and sand to move
        x, z = at(i)
        g = Game(out, W, '--seed', '1234', '--creative', '--radius', str(R + 2), name=name)
        g.send('spawning 0'); g.ready(); g.send('fly 1'); g.send('tp %d 200 %d' % (x, z)); g.wait(2); g.ready()
        before = Counter(e['type'] for e in g.ents()); t = time.time()
        n = g.num('sgplace %s %s %d %d %d %d 0' % (pool, target, levels, x, y, z)); ms = (time.time() - t) * 1000
        new = Counter(e['type'] for e in g.ents()) - before
        g.look(0, 60); g.wait(1); g.shot(name)
        code = g.quit(); bad += n != (name not in refused) or code != 0
        print('%-9s said %d in %.0f ms, exit %d, new: %s' % (name, n, ms, code, dict(new)), flush=True)
    sys.exit(bad != 0)


def more(out):
    os.environ['DIM_OPEN'] = '1'
    import glob, shutil
    from e2e_play import Game
    import sg_saves as S
    out = os.path.abspath(out); W = os.path.join(out, 'more'); bad = []; shutil.rmtree(W, ignore_errors=True)
    def check(what, ok, seen=''):
        print('%s  %s%s' % ('ok  ' if ok else 'FAIL', what, '' if ok else '   seen: %s' % (seen,)), flush=True); bad.extend([] if ok else [what])
    def start(name):
        g = Game(out, W, '--seed', '1234', '--creative', '--radius', str(R + 2), name=name); g.send('spawning 0'); g.ready(); g.send('fly 1'); return g
    def go(g, x, y, z, dim='overworld'): g.send('chat /execute in minecraft:%s run tp @s %d %d %d' % (dim, x, y, z)); g.wait(3); g.ready(); g.wait(2)
    def saved(dim, x, z, r):
        for f in glob.glob(os.path.join(W, '**', dim, 'region', '*.mca'), recursive=True):
            for q in S.places(f):
                c = S.chunk_at(f, q)
                if abs(c['xPos'] - (x >> 4)) <= r and abs(c['zPos'] - (z >> 4)) <= r: yield c
    def name_of(e):                  # as sg_compare.state: a list of several types wraps its text in ''
        e = e.get('', e) if isinstance(e, dict) else e
        return e.split('[')[0] if isinstance(e, str) else next(v for k, v in e.items() if k.lower() in ('name', 'id'))
    def names(dim, x, z, r): return Counter(name_of(e) for c in saved(dim, x, z, r) for p in c['sections'] if 'block_states' in p for e in p['block_states']['palette'])
    hx, hz = at(5); vx, vz = at(0); g = start('m1'); go(g, hx, 100, hz)
    put = lambda *a: g.num('sgplace %s %s %d %d %d %d %d' % a)
    count = lambda: (g.count_of('witch'), g.count_of('cat'))
    g.count_of = lambda t: len(g.ents(t))
    a = put('structure', 'minecraft:swamp_hut', 0, hx, 0, hz, 0); one = count(); b = put('structure', 'minecraft:swamp_hut', 0, hx, 0, hz, 0); two = count()
    check('a hut twice at one place: its two inhabitants each time', (a, b) == (1, 1) and one == (1, 1) and two == (2, 2), (a, b, one, two))
    check('an unknown pool, target and structure', (put('minecraft:nothing', 'minecraft:bottom', 3, hx, 90, hz, 0), put('minecraft:village/plains/town_centers', 'minecraft:nothing', 3, hx, 90, hz, 0),
          put('structure', 'minecraft:nothing', 0, hx, 0, hz, 0)) == (0, 0, -8))
    check('not loaded', put('structure', 'minecraft:mansion', 0, hx + 2000, 0, hz, 0) in (0, -1))
    x, z = at(1); go(g, x, 200, z)      # chunks made after placing, with the same worker: compare OUTDIR more outpost
    go(g, vx, 160, vz); check('a village that keeps its jigsaw blocks', put('minecraft:village/plains/town_centers', 'minecraft:bottom', 3, vx, 120, vz, 1) == 1)
    go(g, 8, 100, 3208, 'the_nether'); n = put('structure', 'minecraft:fortress', 0, 8, 0, 3208, 0); check('a fortress in the Nether', n == 1, n)
    n = put('minecraft:bastion/starts', 'minecraft:empty', 4, 8, 60, 3208, 0); check('the start of a bastion has no jigsaw "empty" or stands', n in (0, 1), n)
    check('it ends', g.quit() == 0)
    n = names('overworld', vx, vz, 5); check('jigsaw blocks in the save', n['minecraft:jigsaw'] > 0, n['minecraft:jigsaw'])
    n = names('the_nether', 8, 3208, 6); check('nether bricks in the save', n['minecraft:nether_brick_fence'] > 0, n.most_common(5))
    g = start('m2'); go(g, hx, 100, hz); c = (len(g.ents('witch')), len(g.ents('cat'))); check('the two witches and cats after opening again', c == (2, 2), c); check('it ends', g.quit() == 0)
    print('%d failures' % len(bad)); sys.exit(bool(bad))


def compare(out, name='world', *only):
    os.chdir(ROOT)
    keep, sys.argv = sys.argv, sys.argv[:1]
    import numpy as np, glob
    import sg_compare as C, sg_saves as S
    sys.argv = keep
    class Records(dict):            # where every chunk's record is; read one at a time, or it would be a gigabyte
        def get(self, k, other=None): return S.chunk_at(*self[k]) if k in self else other
    def read(top):
        found = Records()
        for kind in ('region', 'entities'):
            for f in glob.glob(os.path.join(top, '**', 'overworld', kind, '*.mca'), recursive=True):
                rx, rz = map(int, os.path.basename(f).split('.')[1:3])
                with open(f, 'rb') as h: head = h.read(4096)
                for n in range(len(head) // 4):
                    sector = int.from_bytes(head[n * 4:n * 4 + 3], 'big')
                    if sector: found[kind, (rx * 32 + n % 32, rz * 32 + n // 32)] = f, sector
        return found
    ours, theirs = read(os.path.join(os.path.abspath(out), name)), read(THEIRS)
    print(len(ours), 'and', len(theirs), 'records')
    for i, (name, *_) in enumerate(SITES):
        if only and name not in only: continue
        cx, cz = at(i)[0] >> 4, at(i)[1] >> 4; pairs, same, missing, be, ent = Counter(), 0, 0, [Counter(), Counter()], [Counter(), Counter()]
        for x in range(cx - R, cx + R + 1):
            for z in range(cz - R, cz + R + 1):
                a, b = ours.get(('region', (x, z))), theirs.get(('region', (x, z)))
                if not a or not b: missing += 1; continue
                p, q = C.saved_blocks(a, -64, 384), C.saved_blocks(b, -64, 384); d = np.nonzero(p != q)[0]; same += len(p) - len(d)
                pairs.update((C.NAMES[int(p[k])].split('[')[0], C.NAMES[int(q[k])].split('[')[0]) if C.NAMES[int(p[k])].split('[')[0] != C.NAMES[int(q[k])].split('[')[0]
                             else (C.NAMES[int(p[k])], C.NAMES[int(q[k])]) for k in d)
                for side, c in enumerate((a, b)):
                    be[side].update((e['id'], e['x'], e['y'], e['z'], 'LootTable' in e, len(e)) for e in c.get('block_entities', []))
                    c = (ours, theirs)[side].get(('entities', (x, z)), {'Entities': []})
                    ent[side].update((e['id'],) + tuple(round(v, 1) for v in e['Pos'][::2]) for e in c['Entities'] if e['id'] not in ('minecraft:item', 'minecraft:falling_block'))
        wild = sum(n for p, n in pairs.items() if all(WILD.search(q.split('[')[0]) for q in p)); pairs = Counter({p: n for p, n in pairs.items() if not all(WILD.search(q.split('[')[0]) for q in p)})
        print('%-9s %d blocks of ores, plants and trees (order of decoration)' % (name, wild))
        print('%-9s %d blocks differ, %d are the same, %d chunks missing; block entities only ours %d, only theirs %d of %d; entities only ours %d, only theirs %d of %d' % (
            name, sum(pairs.values()), same, missing, len(be[0] - be[1]), len(be[1] - be[0]), len(be[1]), len(ent[0] - ent[1]), len(ent[1] - ent[0]), len(ent[1])), flush=True)
        for (a, b), n in pairs.most_common(14): print('      %6d  ours %s, theirs %s' % (n, a, b))
        for t, d in (('block entity', be), ('entity', ent)):
            for side in 0, 1:
                for v in list(d[side] - d[1 - side])[:5]: print('      %s only %s: %s' % (t, ('ours', 'theirs')[side], v))


{'patch': patch, 'server': server, 'game': game, 'more': more, 'compare': compare}[sys.argv[1]](*sys.argv[2:])
