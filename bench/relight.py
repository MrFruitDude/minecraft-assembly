"""Compare two instrumented game builds at a fixed spawn, excluding startup and shutdown.

    python3 -B bench/relight.py BEFORE AFTER --size 1920 1080 --no-random-ticks
    python3 -B bench/relight.py --report RUNS.jsonl

Both harnesses must support levelrng and lightjobs. The output is one JSON record per run.
The scripted wait draws once per simulation tick, with no frame pacing. It measures
offscreen throughput. The separate ready command drains outstanding worker jobs.
"""
import argparse
import ctypes
import json
from pathlib import Path
from statistics import median
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'test'))
from e2e_play import Game, require_game_slot


def cpu_ms(pid):
    # Darwin ps reports cumulative CPU time across all threads to hundredths of a second.
    fields = subprocess.check_output(['ps', '-p', str(pid), '-o', 'time='], text=True).strip().split(':')
    seconds = 0
    for field in fields:
        seconds = seconds * 60 + float(field)
    return round(seconds * 1000)


def footprint_mib(pid):
    # macOS rusage_info_v4 starts with a 16-byte UUID, followed by 64-bit counters.
    # Match test/sg_cost.py: physical footprint now and its high water mark since launch.
    info = (ctypes.c_uint64 * 64)()
    if ctypes.CDLL(None).proc_pid_rusage(pid, 4, info) != 0:
        raise RuntimeError('Game memory sample unavailable')
    return round(info[9] / 2**20, 1), round(info[30] / 2**20, 1)


def measure(binary, label, trial, size, no_random_ticks=False):
    with tempfile.TemporaryDirectory(dir=ROOT / 'build', prefix='light-') as out:
        game = Game(out, str(Path(out) / 'world'), '--seed', '1234', '--radius', '12',
                    '--creative', '--no-audio', name='stand', size=size, binary=binary)
        try:
            game.ready()
            game.send('spawning 0')
            if no_random_ticks:
                # _lvl_random_pos seeds its block selection separately from LVL_RNG.
                game.send('chat /gamerule random_tick_speed 0')
            game.send('levelrng 77')
            game.send('time 6000')
            start_pos = game.pos()
            start_hash = game.ask('hash')
            before_jobs = game.num('lightjobs')
            before_cpu = cpu_ms(game.p.pid)
            start = time.monotonic()
            game.wait(140)
            frames_s = time.monotonic() - start
            game.ready()  # Account for worker jobs still outstanding at the end of the last tick.
            elapsed_ms = round(1000 * (time.monotonic() - start))
            used_ms = cpu_ms(game.p.pid) - before_cpu
            settled_mib, peak_mib = footprint_mib(game.p.pid)
            jobs = game.num('lightjobs') - before_jobs
            end_hash = game.ask('hash')
            if game.pos() != start_pos or jobs <= 0:
                raise RuntimeError('Expected a stationary player and lighting work')
            if game.quit() != 0:
                raise RuntimeError('Game failed to exit cleanly')
            return dict(build=label, trial=trial, size=size, random_ticks=not no_random_ticks,
                        jobs=jobs, cpu_ms=used_ms, elapsed_ms=elapsed_ms,
                        offscreen_fps=round(140 / frames_s, 1), settled_mib=settled_mib, peak_mib=peak_mib,
                        position=start_pos, start_hash=start_hash, end_hash=end_hash)
        finally:
            game.kill()


def validate(rows):
    """Reject incomplete pairs, mixed settings, or runs comparing different worlds."""
    pairs = {}
    settings = None
    reference = None
    for r in rows:
        config = (r['size'], r['random_ticks'])
        if settings is None:
            settings = config
        if settings != config:
            raise ValueError('Resolution or random tick setting changed')
        trial, build = r['trial'], r['build']
        pair = pairs.setdefault(trial, {})
        if build not in ('before', 'after') or build in pair:
            raise ValueError(f'Unexpected or duplicate build {build} in trial {trial}')
        state = (r['position'], r['start_hash'], r['end_hash'])
        if pair and state != next(iter(pair.values())):
            raise ValueError(f'Position or block and light hashes differ in trial {trial}')
        if reference is None:
            reference = state
        if not r['random_ticks'] and state != reference:
            raise ValueError(f'Controlled world differs from the first run in trial {trial}')
        pair[build] = state
    if not pairs or any(len(p) != 2 for p in pairs.values()):
        raise ValueError('Expected complete before and after pairs')


def report(rows):
    validate(rows)
    print(f"{len(rows) // 2} pairs at {'x'.join(map(str, rows[0]['size']))}, "
          f"random ticks {'on' if rows[0]['random_ticks'] else 'off'}")
    print('Metric | Before, median (range) | After, median (range)')
    for metric in ('jobs', 'cpu_ms', 'elapsed_ms', 'offscreen_fps', 'settled_mib', 'peak_mib'):
        cells = [metric]
        for build in ('before', 'after'):
            values = [r[metric] for r in rows if r['build'] == build]
            cells.append(f'{median(values)} ({min(values)} to {max(values)})')
        print(' | '.join(cells))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('before', type=Path, nargs='?')
    parser.add_argument('after', type=Path, nargs='?')
    parser.add_argument('--report', type=Path, help='Check existing JSON lines and show medians and ranges')
    parser.add_argument('--trials', type=int, default=3)
    parser.add_argument('--size', type=int, nargs=2, metavar=('WIDTH', 'HEIGHT'), default=(320, 180))
    parser.add_argument('--no-random-ticks', action='store_true',
                        help='Disable random block ticks while scheduled ticks and fluid updates continue')
    args = parser.parse_args()
    if args.report:
        if args.before or args.after:
            parser.error('Supply either two builds or --report')
        try:
            with args.report.open() as stream:
                report([json.loads(line) for line in stream if line.strip()])
        except (ValueError, KeyError, OSError, TypeError) as error:
            parser.error(str(error))
        return
    if not args.before or not args.after:
        parser.error('Supply two builds for measurement')
    if args.trials < 1:
        parser.error('At least one trial is required')
    if min(args.size) < 1:
        parser.error('Width and height must be positive')
    require_game_slot()
    builds = [('before', args.before.resolve(strict=True)), ('after', args.after.resolve(strict=True))]
    rows = []
    for trial in range(1, args.trials + 1):
        for name, binary in builds:
            row = measure(binary, name, trial, tuple(args.size), args.no_random_ticks)
            print(json.dumps(row), flush=True)
            rows.append(row)
        try:
            validate(rows)
        except ValueError as error:
            raise SystemExit(str(error)) from error
        builds.reverse()


if __name__ == '__main__':
    main()
