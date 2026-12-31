"""The same pictures with lists of the quads that face the camera as without: base twice, then the new game, then one with a
fault, each from a copy of one saved world. Build the games first: python3 -B bench/terrain.py --base DIR --variants
    python3 -B test/e2e_facelists.py build/terrain [--size 1920x1080] [--radius 8] [--settle 40] [--places high,ground]"""
import argparse, os, shutil, zlib
from e2e_play import Blocks, Game, FWD, require_game_slot


def scenes(g, blocks, keep, settle, only):
    """-> [(name, checksum)]. Right after a move most sections have no list that fits or an old one; `settle` frames later all have."""
    got = []
    def shot(name):
        _, _, px = g.shot(name)
        got.append((name, zlib.crc32(px)))
        if not keep: os.unlink(os.path.join(g.out, name + '.png'))
    def both(name):
        shot(name + '_first')
        for _ in range(settle): g.ready()           # a frame each, no tick
        shot(name + '_then')
        got.append((name + '_stats', g.ask('stats')))
    def go(x, y, z):
        g.send(f'tp {x} {y} {z}'); g.ready(); g.wait(1); g.ready()
    def ground(x, z):
        y = 140
        while y > 40 and blocks.name(g.state(x, y, z)) in ('air', 'cave_air'): y -= 1
        return y + 1
    for c in ('spawning 0', 'levelrng 77', 'fly 1', 'time 6000'): g.send(c)
    go(-1100, 120, -560)
    low = ground(-1100, -560)
    places = {'high': (-1100.3, 120, -559.6), 'ground': (-1099.5, low, -559.5), 'border': (-1104, low + 2, -560),
              'inside': (-1100.5, 20.4, -559.5), 'deep': (-1100.5, -30, -559.5), 'ocean': (-300.5, 85, -420.5), 'under': (-300.5, 50, -420.5)}
    for place, at in places.items():
        if only and place not in only: continue
        go(*at)
        for yaw, pitch in ((0, 0), (45, 35), (90, 0), (137, -35), (180, 10), (270, 85)):
            g.look(yaw, pitch); both(f'{place}_{yaw}_{pitch}')
    if only: return got
    go(*places['ground'])
    for view in (1, 2):
        g.send(f'view {view}'); g.look(30, 20); both(f'view{view}')
    g.send('view 0'); g.look(0, 0)
    x, z = -1100, -557                           # an edit shows at once, before its section has a list again
    for name in ('stone', 'oak_leaves', 'glass', 'oak_slab', 'air'):
        g.num('setstate %d %d %d %d' % (x, low + 1, z, blocks.named[name]['first'])); g.ready(); both('edit_' + name)
    g.send('fly 0'); g.wait(10)
    for i in range(12):                         # the sway of walking
        g.input(FWD); g.wait(1); shot(f'walk{i}')
    g.input(0)
    return got


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('games'); p.add_argument('--size', default='854x480'); p.add_argument('--radius', default='8')
    p.add_argument('--settle', type=int, default=40, help='frames until all lists are made: 16,384 quads each')
    p.add_argument('--places', default='', help='only these, with commas: high,ground,border,inside,deep,ocean,under')
    a = p.parse_args(); require_game_slot()
    games, size = os.path.abspath(a.games), tuple(map(int, a.size.split('x')))
    out = os.path.join(games, 'pictures'); shutil.rmtree(out, ignore_errors=True); os.makedirs(out)
    blocks = Blocks()
    def play(name, game, world, what):
        g = Game(os.path.join(out, name), world, '--seed', '1234', '--radius', a.radius, '--creative', '--no-audio', name=name, size=size,
                 binary=os.path.join(games, game))
        try:
            g.ready(); r = what(g)
            if g.quit(): raise SystemExit(f'{name} did not end well')
            return r
        finally: g.kill()
    def visit(g):                               # all places are saved, so that every game loads the same
        g.send('spawning 0'); g.send('fly 1')
        for at in ('-1100 120 -560', '-300 85 -420'): g.send('tp ' + at); g.ready(); g.wait(40); g.ready()
    saved = os.path.join(out, 'saved'); play('first', 'game_base', saved, visit)
    got = {}
    for name, game in (('base', 'game_base'), ('again', 'game_base'), ('new', 'game_new'), ('fault', 'game_fault')):
        world = os.path.join(out, 'world'); shutil.rmtree(world, ignore_errors=True); shutil.copytree(saved, world)
        got[name] = play(name, game, world, lambda g: scenes(g, blocks, name in ('base', 'new'), a.settle, a.places.split(',') if a.places else []))
        shutil.rmtree(world)
    base = dict(got['base'])
    differ = {n: [k for k, v in got[n] if base[k] != v] for n in ('again', 'new', 'fault')}
    print(len(base), 'pictures and counts each.', *(f'{n}: {len(d)} differ' for n, d in differ.items()))
    unsure = set(differ['again'])
    if unsure: print('base differs from itself, so these say nothing:', *sorted(unsure))
    bad = [k for k in differ['new'] if k not in unsure]
    fault = [k for k in differ['fault'] if k not in unsure]
    if bad:
        for n in ('base', 'new'):               # only what differs stays, to look at
            for f in os.listdir(os.path.join(out, n)):
                if f.endswith('.png') and f[:-4] not in bad: os.unlink(os.path.join(out, n, f))
        raise SystemExit(f'FAIL: different from base: {bad}\nsee {out}/base and {out}/new')
    shutil.rmtree(out)
    if len(unsure) * 10 > len(base): raise SystemExit('FAIL: too much of base differs from itself to prove anything')
    if not fault: raise SystemExit('FAIL: the planted fault was not noticed')
    print(f'facelists passed: {len(base) - len(unsure)} equal, the fault shows in {len(fault)}')


if __name__ == '__main__':
    main()
