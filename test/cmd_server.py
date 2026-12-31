#!/usr/bin/env python3
"""Asks a real Horizon server console commands and keeps its answers, as expected values for test/t_gamecmd.s and its
neighbours. Uses tools/mpserver (docs/PARITY-mpserver.md). Run through the queue:
  python3 test/cmd_server.py build/t_gamecmd/ask build/t_gamecmd/answers
Every ASK/<name>.txt gives ANSWERS/<name>.json: [[command, [lines it printed], seconds], ...]. In a question file:
  !seed N        a new server with this seed (the first line; files with the same seed share one)
  !pack FOLDER   copies the folder into the world's datapacks/ and reloads
  !wait N        N game ticks
  # ...          a remark. {Y} is the height above the stone floor around 8, 8"""
import json, shutil, sys, time
from pathlib import Path
ROOT = Path(__file__).resolve().parent.parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(ROOT / 'tools/mpserver'))
from host import Failed  # noqa: E402
from server import Server  # noqa: E402


class Patient(Server):
    """without the watchdog: a search for something far away may take minutes"""
    def tool(self, *words):
        return super().tool(*words, *(['properties.max-tick-time=-1'] if words[:2] == ('config', 'set') else []))


def answer(s, line):
    t = time.time()
    try:
        got = s.ask('console ' + line, 240)
        got = got['output'] if isinstance(got.get('output'), list) else [json.dumps(got)]
    except Failed as e:
        got = ['!! %s' % e]
    return [line, got, round(time.time() - t, 3)]


def main(ask, out):
    by_seed = {}
    for f in sorted(Path(ask).glob('*.txt')):
        lines = [l for l in f.read_text().split('\n') if l.strip() and not l.startswith('#')]
        assert lines[0].startswith('!seed '), f
        by_seed.setdefault(int(lines[0].split()[1]), []).append((f.stem, lines[1:]))
    for seed, files in by_seed.items():
        s = Patient('cmd')
        s.start(seed, distance=2)
        try:
            for name, lines in files:
                rows = []
                for line in lines:
                    line = line.replace('{Y}', str(s.floor[1]))
                    if line.startswith('!pack '):
                        src = Path(line.split()[1])
                        shutil.copytree(src, s.folder / 'world/datapacks' / src.name, dirs_exist_ok=True)
                        line = 'reload'
                    if line.startswith('!wait '):
                        s.wait(line.split()[1])
                        continue
                    rows.append(answer(s, line))
                    if line == 'reload' and 'failed' in ' '.join(rows[-1][1]):
                        print(name, 'REFUSED', rows[-1][1][-1][:600], flush=True)  # everything after it is worth nothing
                    (Path(out) / (name + '.json')).write_text(json.dumps(rows, indent=0))
                print(name, len(rows), 'answers, slowest', max(r[2] for r in rows), flush=True)
        finally:
            print('stop:', s.stop(), flush=True)


main(*sys.argv[1:3])
