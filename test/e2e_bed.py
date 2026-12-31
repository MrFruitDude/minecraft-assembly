"""Asleep in the game itself: the chat opens with its Leave Bed button, which gets the player up as Escape does; a line goes out and the chat
stays; the morning closes it. src/screens.s bed_tick, bed_up.

    E2E_BIN=... tools/mpserver/start.sh --name game --seed 5 --distance 6 -- python3 -B test/e2e_bed.py [OUTDIR]

Everything stays on 127.0.0.1 and in OUTDIR (build/e2e_bed). A world that passed is deleted. PARTS=own leaves the server out."""
import os, pathlib, shutil, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / 'tools/mpserver'), str(ROOT / 'test')]
from server import Server
from e2e_play import Game, RIGHT

OUT = pathlib.Path(sys.argv[1]).resolve() if sys.argv[1:] else ROOT / 'build/e2e_bed'
assert 'build' in OUT.parts                                 # it is emptied first
CHAT, ESC, ENTER = 21, 53, 36                               # SC_CHAT, macOS key codes
bad = []


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else f'   seen: {more}'), flush=True)
    if not ok: bad.append(what)


def part(where, g, cmd):
    me = 'Player' if where == 'server' else '@s'; late = 10 if where == 'server' else 3
    do = lambda line, n=6: (cmd(line.replace('@s', me)), g.wait(n))
    do('gamemode creative @s'); do('clear @s'); do('fill -4 149 -4 12 149 12 minecraft:stone'); do('fill -4 150 -4 12 155 12 minecraft:air')
    do('setblock 4 150 6 minecraft:red_bed[part=foot,facing=south]'); do('setblock 4 150 7 minecraft:red_bed[part=head,facing=south]')
    do('gamemode survival @s'); do('time set 14000', 20)
    def lie(what):
        do('tp @s 4.5 150 4.5 0 0', 10); g.aim(4.5, 150.5, 6.3); g.wait(2); g.click(RIGHT); g.wait(late)
        p = g.pos(); check(f'{where}: {what}: lies there', abs(p[2] - 7.5) < .01 and p[1] > 150.5, p)
        check(f'{where}: {what}: the chat is open', g.screen() == CHAT, g.screen())
    def up(what):
        g.wait(late); p = g.pos()
        check(f'{where}: {what}: up', abs(p[2] - 7.5) > .01 or abs(p[0] - 4.5) > .01, p)
        check(f'{where}: {what}: the chat is gone', g.screen() == 0, g.screen())
    lie('button'); g.wait(30); g.shot(where + '_asleep')
    g.send('type good_night'); g.wait(1); g.tap(ENTER); g.wait(late); g.shot(where + '_said')
    check(f'{where}: a line leaves it open', g.screen() == CHAT, g.screen())
    k = g.gui_scale(); w, h = g.size[0] // k, g.size[1] // k
    g.send(f'mouse {w // 2 * k} {(h - 30) * k}'); g.wait(1); g.shot(where + '_button'); g.send('press 0 0'); g.wait(1); up('button')
    lie('Escape'); g.tap(ESC); up('Escape')
    lie('typed'); g.send('type half'); g.wait(1); g.tap(ESC); g.wait(late); g.shot(where + '_half')
    check(f'{where}: what was typed stays', g.screen() == CHAT, g.screen())
    g.tap(ESC); g.wait(2); check(f'{where}: then Escape closes', g.screen() == 0, g.screen())
    lie('morning'); g.wait(130); up('morning'); g.shot(where + '_morning')


def main():
    shutil.rmtree(OUT, ignore_errors=True); (OUT / 'home/saves').mkdir(parents=True)
    g = Game(str(OUT), str(OUT / 'home/saves/Own'), '--seed', '7', '--radius', '4', '--creative', size=(854, 480), name='own')
    s = Server(os.environ.get('MP_NAME', 'server')); s.attach()
    try:
        g.ready(); g.send('spawning 0')
        g.send('chat /tp @s 4.5 150 4.5'); g.wait(3); g.ready()    # the land there first: he starts far from it
        part('own', g, lambda c: (g.send('chat /' + c), g.wait(2)))
        if os.environ.get('PARTS') != 'own':
            g.send(f'connect 127.0.0.1:{os.environ["MP_PORT"]}')
            while (a := g.readline(90)) != 'connected':
                if a.startswith('not connected'): raise SystemExit('FAIL ' + a)
            g.wait(20); s.command('gamerule spawn_mobs false'); part('server', g, s.command)
    finally:
        g.kill()
    if not bad: shutil.rmtree(OUT / 'home/saves', ignore_errors=True)
    print('e2e_bed: %d failures' % len(bad)); sys.exit(bool(bad))


if __name__ == '__main__': main()
