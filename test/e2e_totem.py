"""A totem of undying saves the player in the game itself, in a world of our own and on a real local server: the large totem in the middle of
the screen for 40 ticks, particles around, then nothing. src/overlay.s _ov_totem, src/entmodel.s _entm_build_shown (its exact place: test/shown_ref.py).

    E2E_BIN=... tools/mpserver/start.sh --name game --seed 5 --distance 6 -- python3 -B test/e2e_totem.py [OUTDIR]

Everything stays on 127.0.0.1 and in OUTDIR (build/e2e_totem). A world that passed is deleted."""
import os, pathlib, shutil, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / 'tools/mpserver'), str(ROOT / 'test')]
from server import Server
from e2e_play import Game

OUT = pathlib.Path(sys.argv[1]).resolve() if sys.argv[1:] else ROOT / 'build/e2e_totem'
assert 'build' in OUT.parts                                 # it is emptied first
bad = []


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else f'   seen: {more}'), flush=True)
    if not ok: bad.append(what)


def differs(a, b):
    """the share of the pixels in the middle fifth that are not what they were"""
    w, h, p = a; q = b[2]; r = h // 10; n = d = 0
    for y in range(h // 2 - r, h // 2 + r, 2):
        for x in range(w // 2 - r, w // 2 + r, 2):
            i = (y * w + x) * 4; n += 1
            d += sum(abs(p[i + c] - q[i + c]) for c in range(3)) > 40
    return d / n


def part(where, g, cmd):
    me = 'Player' if where == 'server' else '@s'
    do = lambda line, n=6: (cmd(line.replace('@s', me)), g.wait(n))
    do('gamerule advance_time false'); do('time set 6000'); do('gamemode creative @s'); do('clear @s'); do('effect clear @s')
    do('fill -4 149 -4 12 149 12 minecraft:stone'); do('fill -4 150 -4 12 155 12 minecraft:air'); do('fill -4 150 12 12 156 12 minecraft:white_concrete')
    do('tp @s 4.5 150 4.5 0 -5', 20)
    for hand in ('weapon.mainhand', 'weapon.offhand'):
        n = f'{where}_{hand[7:]}_'
        do('gamemode survival @s'); do(f'item replace entity @s {hand} with minecraft:totem_of_undying', 15)
        # Let the setup messages fade. A full chat history overlaps the center of the frame.
        if where == 'own': g.wait(210)
        check(n + 'equipped', g.count('totem_of_undying') == 1, g.inv())
        before = g.shot(n + 'before')
        do('damage @s 1000 minecraft:generic', 1)
        for _ in range(20):                                 # a server's answer takes its time
            if g.count('totem_of_undying') == 0: break
            g.wait(1)
        v = g.vit(); check(n + 'saved', not v['dead'] and v['health'] > 0, v)
        check(n + 'used up', g.count('totem_of_undying') == 0, g.inv())
        g.wait(4); g.shot(n + 'early'); g.wait(13)
        x = differs(before, g.shot(n + 'middle')); check(n + 'large in the middle', x > .8, x)
        g.wait(12); g.shot(n + 'late'); g.wait(90)
        x = differs(before, g.shot(n + 'after')); check(n + 'gone again', x < .15, x)
        do('effect clear @s'); do('gamemode creative @s', 20)


def main():
    shutil.rmtree(OUT, ignore_errors=True); (OUT / 'home/saves').mkdir(parents=True)
    g = Game(str(OUT), str(OUT / 'home/saves/Own'), '--seed', '7', '--radius', '4', '--creative', size=(854, 480), name='own')
    s = Server(os.environ.get('MP_NAME', 'server')); s.attach()
    try:
        g.ready(); g.send('spawning 0')
        g.send('chat /tp @s 4.5 150 4.5'); g.wait(3); g.ready()    # the land there first: he starts far from it
        part('own', g, lambda c: (g.send('chat /' + c), g.wait(2)))
        g.send(f'connect 127.0.0.1:{os.environ["MP_PORT"]}')
        while (a := g.readline(90)) != 'connected':
            if a.startswith('not connected'): raise SystemExit('FAIL ' + a)
        g.wait(20); part('server', g, s.command)
    finally:
        g.kill()
    if not bad: shutil.rmtree(OUT / 'home/saves', ignore_errors=True)
    print('e2e_totem: %d failures' % len(bad)); sys.exit(bool(bad))


if __name__ == '__main__': main()
