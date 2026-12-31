#!/usr/bin/env python3
"""Lets a real Horizon server generate every structure, for test/sg_saves.py. Uses tools/mpserver (docs/PARITY-mpserver.md).
Run through the queue: python3 test/sg_server.py SEED...
The worlds stay in build/mpserver/sg<number>. The ground is not ticked: `tick freeze` comes before any chunk is asked for."""
import json, re, sys, time
from pathlib import Path
ROOT = Path(__file__).resolve().parent.parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(ROOT / 'tools/mpserver'))
from host import Failed  # noqa: E402
from server import Server  # noqa: E402

NEAR = 3        # chunks around the start


def names():
    """All structures: the file names under worldgen/structure in the player's own game."""
    return json.loads((ROOT / 'build/t_sg/structures.json').read_text())


class Patient(Server):
    """without the watchdog: a search for something far away may take minutes"""
    def tool(self, *words):
        return super().tool(*words, *(['properties.max-tick-time=-1'] if words[:2] == ('config', 'set') else []))


def dims(name):
    if 'nether' in name or name in ('minecraft:fortress', 'minecraft:bastion_remnant'):
        return ['the_nether']
    return ['the_end'] if name == 'minecraft:end_city' else ['overworld']


def run(number, seed):
    s, out = Patient('sg%d' % number), []
    s.start(seed, distance=2)
    try:
        for line in ('gamerule random_tick_speed 0', 'tick freeze'):
            print(line, s.command(line), flush=True)
        for name in names():
            t, m, got = time.time(), None, ''
            for dim in dims(name):
                try:
                    got = str(s.ask(f'console execute in {dim} positioned 0 64 0 run locate structure {name}', 240))
                except Failed as e:
                    print(name, dim, e, flush=True)
                    continue
                m = re.search(r'\[(-?\d+), [^,]+, (-?\d+)\]', got)
                if m:
                    break
            if not m:
                print(name, got[:200], flush=True)
                continue
            x, z = int(m[1]), int(m[2])
            r = NEAR * 16
            s.command(f'execute in {dim} run forceload add {x - r} {z - r} {x + r} {z + r}')
            wait = [(x + a, z + b) for a in (-r, 0, r) for b in (-r, 0, r)]
            end = time.time() + 120
            while wait and time.time() < end:
                a, b = wait[-1]
                if 'passed' in ' '.join(s.command(f'execute in {dim} if loaded {a} 64 {b}')):
                    wait.pop()
                else:
                    time.sleep(0.05)
            out.append([name, dim, x, z, len(wait)])
            print(name, dim, x, z, 'missing %d' % len(wait), '%.1f s' % (time.time() - t), flush=True)
            (ROOT / f'build/t_sg/located_{seed}.json').write_text(json.dumps(out))
            if len(out) % 8 == 0:
                s.ask('console save-all flush', 240)
        print(s.ask('console save-all flush', 240), flush=True)
    finally:
        print('stop:', s.stop(), flush=True)


if __name__ == '__main__':
    for i, seed in enumerate(sys.argv[1:]):
        run(i, int(seed))
