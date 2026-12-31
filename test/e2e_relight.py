"""Count actual lighting jobs after edits at a chunk corner. No simulation ticks between edits."""
import argparse
import pathlib
import tempfile
import zlib

from e2e_play import Blocks, Game, require_game_slot


def main(out, baseline):
    require_game_slot()
    out.mkdir(parents=True, exist_ok=True)
    blocks = Blocks()
    failures = []
    with tempfile.TemporaryDirectory(dir=out) as world:
        g = Game(str(out), world, '--seed', '1234', '--radius', '3', '--creative',
                 name='relight', size=(854, 480))
        try:
            g.ready()
            # The first tick switches the HUD from the rotating title background to the world.
            g.send('spawning 0')
            g.send('levelrng 77')
            g.send('fly 1')
            g.send('tp 15.5 250 11.5')
            g.send('look 0 -12')
            g.send('time 6000')
            g.ready()
            g.wait(1)
            g.ready()
            cell = (15, 252, 15)
            assert blocks.name(g.state(*cell)) == 'air'
            original = g.ask('hash')
            hashes = {'air': original}
            pictures = {}
            for i, (name, changes_light) in enumerate([
                    ('glass', False), ('air', False), ('stone', True), ('dirt', False),
                    ('stone', False), ('glowstone', True), ('stone', True), ('air', True)]):
                before = g.num('lightjobs')
                state = blocks.named[name]['first']
                g.num('setstate %d %d %d %d' % (*cell, state))
                g.ready()
                if g.state(*cell) != state:
                    raise AssertionError(f'edit failed for {name}')
                hit = g.hit()
                if bool(hit['hit']) != (name != 'air') or (hit['hit'] and hit['at'] != cell):
                    failures.append((name, 'camera missed edited block', hit))
                jobs = g.num('lightjobs') - before
                checksum = g.ask('hash')
                print(i, name, jobs, 'jobs', checksum, flush=True)
                # At (15,15) only the home, east, south and southeast chunks are within 14 steps.
                expected = 9 if baseline else (4 if changes_light else 0)
                if jobs != expected:
                    failures.append((name, 'jobs', jobs, 'expected', expected))
                if hashes.setdefault(name, checksum) != checksum:
                    failures.append((name, 'changed block or light hash', checksum, hashes[name]))
                _, _, pixels = g.shot(f'{i}_{name}')
                pictures[name] = zlib.crc32(pixels)
            if len(set(hashes.values())) != 5 or len(set(pictures.values())) != 5:
                failures.append(('expected five distinct states and pictures', hashes, pictures))
            code = g.quit()
            if code:
                failures.append(('game exit', code))
        finally:
            g.kill()
    if failures:
        raise SystemExit(f'FAIL {failures}')
    print('relight passed')


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('out', type=pathlib.Path)
    parser.add_argument('--baseline', action='store_true', help='expect the original nine lighting jobs on every edit')
    args = parser.parse_args()
    main(args.out.resolve(), args.baseline)
