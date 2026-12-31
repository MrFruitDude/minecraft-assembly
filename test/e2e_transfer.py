"""A server sends the player on to another one (/transfer): here to itself, so that one server is enough. src/net.s follows it, src/remote.s
and play.s forget the old world and build the new one. Starts its own server: accepts-transfers is off in the one of start.sh.

    E2E_BIN=... python3 -B test/e2e_transfer.py

Everything stays on 127.0.0.1 and in build/e2e_transfer."""
import os, pathlib, shutil, sys, time

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / 'tools/mpserver'), str(ROOT / 'test')]
from server import Server
from e2e_play import Game

OUT = pathlib.Path(sys.argv[1]).resolve() if sys.argv[1:] else ROOT / 'build/e2e_transfer'
assert 'build' in OUT.parts                                 # it is emptied
ME = 'Player'
bad = []


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else f'   seen: {more}'), flush=True)
    if not ok: bad.append(what)


class Open(Server):
    def tool(self, *a, **k):
        if a[:2] == ('config', 'set'): a += ('properties.accepts-transfers=true',)
        return super().tool(*a, **k)


def main():
    shutil.rmtree(OUT, ignore_errors=True); (OUT / 'home/saves').mkdir(parents=True)
    s, g = Open('transfer'), None
    try:
        port = s.start(5, 'survival', 0, 4, detach=False)['port']
        g = Game(str(OUT), str(OUT / 'home/saves/Own'), '--seed', '7', '--radius', '4', size=(854, 480))
        g.ready(); g.send(f'connect 127.0.0.1:{port}')
        while (a := g.readline(90)) != 'connected':
            if a.startswith('not connected'): raise SystemExit('FAIL ' + a)
        g.wait(20)
        for c in ('fill 0 149 0 8 149 8 minecraft:gold_block', 'fill 0 150 0 8 154 8 minecraft:air', f'tp {ME} 4.5 150 4.5', f'give {ME} minecraft:diamond 3'):
            s.command(c)
        g.wait(30); joins = s.log().count(f'{ME} joined the game'); gold = g.state(4, 149, 4); at = g.pos()
        check('in the world', gold != 0 and abs(at[1] - 150) < .01, (gold, at)); g.shot('before')
        s.command(f'transfer 127.0.0.1 {port} {ME}')
        end = time.time() + 40
        while time.time() < end and s.log().count(f'{ME} joined the game') == joins: g.wait(5)
        check('the server sees them join again', s.log().count(f'{ME} joined the game') == joins + 1, s.log()[-600:])
        end = time.time() + 20
        while time.time() < end and (g.screen() or g.state(4, 149, 4) != gold): g.wait(5)
        g.wait(20); g.shot('after')
        check('no screen is left open', g.screen() == 0, g.screen())
        check('the world is there again, and the player in it', g.state(4, 149, 4) == gold and max(abs(x - y) for x, y in zip(at, g.pos())) < .01, (g.pos(), at))
        check('with what they had', g.count('diamond') == 3, g.inv())
        s.command('setblock 4 149 5 minecraft:stone'); g.wait(10)
        check('and hears what changes', g.state(4, 149, 5) not in (0, gold), g.state(4, 149, 5))
        g.input(1); g.wait(6); g.input(0); g.wait(10)
        there = s.numbers(f'entity {ME}', 'Pos')
        check('it walks where the server has it', max(abs(x - y) for x, y in zip(there, g.pos())) < .01 and g.pos() != at, (there, g.pos()))
        err = (OUT / 'Own.err').read_text(); check('nothing on stderr', not err.strip(), err[-300:])
    finally:
        if g: g.kill()
        s.stop()
    if not bad: shutil.rmtree(OUT / 'home', ignore_errors=True)
    print('e2e_transfer: %d failures' % len(bad)); sys.exit(bool(bad))


main()
