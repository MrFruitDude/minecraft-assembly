"""Check --radius without starting a world. Print the cost of the requested 1k view."""
from math import isqrt
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile


ROOT = Path(__file__).resolve().parents[1]


def count(radius, ring):
    """stream.s ring_in, counting a column at a time without loading any chunks."""
    return sum(2 * (ring + isqrt(radius**2 - max(abs(x) - ring, 0)**2)) + 1
               for x in range(-radius - ring, radius + ring + 1))


def check(binary):
    with tempfile.TemporaryDirectory() as tmp:
        world = Path(tmp, 'world')
        # The missing pack stops a valid radius before the renderer or world starts.
        for value in ['2', '24', '1', '25', '1000', '24k', '4294967320']:
            p = subprocess.run([binary, '--radius', value, '--world', world,
                                '--offscreen', '64x64', '--script', os.devnull,
                                '--pack', Path(tmp, 'absent.pack')],
                               env=dict(os.environ, MCASM_HOME=tmp),
                               capture_output=True, text=True, timeout=5)
            output = p.stdout + p.stderr
            if value in ('2', '24'):
                assert p.returncode == 1 and 'pack' in output, (value, p.returncode, output)
            else:
                assert p.returncode == 2 and '--radius 2..24' in output, (value, p.returncode, output)
            assert not world.exists(), value
        print(f'{Path(binary).name} accepted 2 and 24, rejected 1, 25, 1000, 24k and integer wraparound')


if __name__ == '__main__':
    for binary in sys.argv[1:] or [os.environ.get('E2E_BIN', ROOT / 'build/minecraft-asm-harness')]:
        check(binary)
    contract = (ROOT / 'src/inc/contract.inc').read_text()
    size = int(re.search(r'^\.set CH_SIZE, (\d+)', contract, re.M)[1])
    assert count(24, 0) == 1793 and count(24, 2) == 2201
    for r in (24, 1000):
        chunks = count(r, 2)
        print(f'Radius {r} would draw up to {count(r, 0):,} chunks, '
              f'generate {chunks:,}, reserve {chunks * size:,} bytes before meshes')
