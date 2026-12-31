"""Run a disposable, unfocused Survival window until the full view is meshed."""
import os
from pathlib import Path
import re
from statistics import median
import subprocess
import sys
import tempfile
import time

from e2e_play import require_game_slot

ROOT = Path(__file__).resolve().parents[1]
ROW = re.compile(
    r'Window FPS (\d+)  CPU (\d+) us  GPU (\d+) us  VSync 0  period 0  '
    r'(\d+x\d+)  radius 24  presents/s (\d+)  chunks (\d+)  jobs (\d+)  '
    r'sections (\d+)  tick (\d+)  ready (\d+)  footprint (\d+) KiB'
)


def run(binary, home):
    (home / 'options.txt').write_text(
        'enableVsync:false\nmaxFps:260\nguiScale:0\nrenderDistance:24\n')
    env = dict(os.environ, MCASM_NO_ACTIVATE='1', MCASM_LOG_FPS='1', MCASM_HOME=str(home))
    log = home / 'fps.log'
    world = home / 'survival'
    cmd = [binary, '--no-audio', '--pack', ROOT / 'build/pack/26.4.1.pack',
           '--seed', '1234', '--world', world]
    with log.open('wb') as out:
        p = subprocess.Popen(cmd, env=env, stdout=out, stderr=out)
        try:
            end = time.monotonic() + 65
            shown = 0
            while time.monotonic() < end and p.poll() is None:
                rows = list(ROW.finditer(log.read_text(errors='replace')))
                for row in rows[shown:]:
                    print(row[0], flush=True)
                shown = len(rows)
                # Discard the interval in which terrain first finished loading.
                ready = [r for r in rows if r[10] == '1' and int(r[8]) > 0]
                if len(ready) >= 6:
                    break
                time.sleep(0.2)
            else:
                raise RuntimeError(log.read_text(errors='replace')[-1600:])
        finally:
            if p.poll() is None:
                p.terminate()
                try:
                    p.wait(timeout=25)
                except subprocess.TimeoutExpired:
                    p.kill()
                    p.wait()
    assert p.returncode == 0 and (world / 'level.dat').is_file(), p.returncode
    sample = ready[-5:]
    assert int(sample[-1][9]) > int(sample[0][9]), 'the world stopped ticking'
    assert all(0 < int(r[5]) <= int(r[1]) for r in sample), 'presentation stalled'
    assert all(int(r[6]) >= 1793 for r in sample), 'incomplete terrain'
    for col, unit in [(1, 'render FPS'), (5, 'presents/s'), (2, 'CPU us/frame'),
                      (3, 'GPU us/frame'), (11, 'physical KiB')]:
        data = [int(r[col]) for r in sample]
        print(f'{unit} median {median(data)}, range {min(data)} to {max(data)}')


if __name__ == '__main__':
    require_game_slot()
    player = sys.argv[1] if len(sys.argv) > 1 else ROOT / 'build/minecraft-asm-local'
    with tempfile.TemporaryDirectory() as tmp:
        run(player, Path(tmp))
