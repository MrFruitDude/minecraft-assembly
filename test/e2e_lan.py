"""A game of the local network in the list of servers, in the game itself: announced on the loopback interface, shown, joined with
a second press, gone again. src/screens.s lan_poll, src/lanfind.s.

    E2E_BIN=... tools/mpserver/start.sh --name game --seed 5 --distance 6 -- python3 -B test/e2e_lan.py [OUTDIR]

Everything stays on 127.0.0.1 (multicast on lo0 with TTL 0; the test build listens nowhere else) and in OUTDIR (build/e2e_lan)."""
import os, pathlib, shutil, socket, sys, threading, time

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / 'tools/mpserver'), str(ROOT / 'test')]
from server import Server
from e2e_play import Game

OUT = pathlib.Path(sys.argv[1]).resolve() if sys.argv[1:] else ROOT / 'build/e2e_lan'
assert 'build' in OUT.parts                                 # it is emptied first
TITLE, SERVERS = 1, 4                                       # SC_*, src/inc/ui.inc
GROUP = '224.0.2.60', 4445                                  # horizon-client/src/lan/discovery.rs
bad = []


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else f'   seen: {more}'), flush=True)
    if not ok: bad.append(what)


def announce(text, stop):
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.setsockopt(socket.IPPROTO_IP, socket.IP_MULTICAST_IF, socket.inet_aton('127.0.0.1'))
    s.setsockopt(socket.IPPROTO_IP, socket.IP_MULTICAST_TTL, 0)
    while not stop.wait(.3): s.sendto(text.encode(), GROUP)


def main():
    shutil.rmtree(OUT, ignore_errors=True); (OUT / 'home/saves').mkdir(parents=True)
    g = Game(str(OUT), str(OUT / 'home/saves/Own'), '--seed', '7', '--radius', '4', size=(854, 480), name='own')
    s = Server(os.environ.get('MP_NAME', 'server')); s.attach()
    stop = threading.Event()
    k = g.gui_scale(); w, h = g.size[0] // k, g.size[1] // k
    def press(x, y):
        g.send(f'mouse {x * k} {y * k}'); g.wait(1); g.send('press 0 0'); g.wait(2)
    row = lambda n: press(w // 2, 33 + 2 + 36 * n + 18)     # the list has no server: 0 is the line that says it looks
    try:
        g.ready(); g.send('leave'); g.wait(4)
        check('the title', g.screen() == TITLE, g.screen())
        press(w // 2, h // 4 + 48 + 24 + 10)
        check('the list of servers', g.screen() == SERVERS, g.screen())
        g.shot('looking')
        # its text names another host: it has to be joined where it came from
        threading.Thread(target=announce, args=(f'[MOTD]Somebody - \u00a7aTheir world[/MOTD][AD]{os.environ["MP_PORT"]}[/AD]', stop), daemon=True).start()
        time.sleep(1.5); g.wait(4); g.shot('found')
        row(1); g.shot('chosen')
        check('one press only chooses', g.screen() == SERVERS and not s.online(), (g.screen(), s.online()))
        row(1)
        end = time.time() + 60
        while time.time() < end and 'Player' not in s.online(): g.wait(5)
        check('a second press joins', 'Player' in s.online(), (g.screen(), s.online()))
        while time.time() < end and g.screen(): g.wait(5)
        g.wait(100); g.shot('joined')                           # chunks come in with the ticks, so ready would never end
        check('and is in the world', g.screen() == 0, g.screen())
        # recipes a server tells of: a toast, to look at (bookwire.s, toast.s)
        s.command('recipe take Player *'); g.wait(10); s.command('recipe give Player minecraft:stone_bricks'); s.command('recipe give Player minecraft:stone_slab_from_stone_stonecutting')
        g.wait(30); g.shot('recipes')
    finally:
        stop.set(); g.kill()
    print('lan:', len(bad), 'failures'); sys.exit(bool(bad))


main()
