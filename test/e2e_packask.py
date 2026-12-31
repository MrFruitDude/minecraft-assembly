"""The question for a server's resource packs in the game itself, answered with the mouse and keys of a player who joins through the menus. A
real local server offers a pack that paints stone pink: once it insists on it, once it only recommends it. src/screens.s, src/srvpack.s, src/remote.s.

    E2E_BIN=... python3 -B test/e2e_packask.py [OUTDIR]

It starts its own server. Everything stays on 127.0.0.1 and in OUTDIR (build/e2e_packask). A world that passed is deleted."""
import hashlib, http.server, io, json, os, pathlib, shutil, sys, threading, time, zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / 'tools/mpserver'), str(ROOT / 'test')]
from server import Server
from e2e_play import Game, write_png, ESC, ENTER

OUT = pathlib.Path(sys.argv[1]).resolve() if sys.argv[1:] else ROOT / 'build/e2e_packask'
assert 'build' in OUT.parts                                 # it is emptied first
ME = 'Player'
TITLE, SERVERS, DIRECT, LOST, PAUSE, ASK = 1, 4, 6, 8, 19, 31           # SC_* of ui.inc
PINK = (255, 60, 200)
bad, asked = [], []


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else f'   seen: {more}'), flush=True)
    if not ok: bad.append(what)


def pack():
    write_png(str(OUT / 'pink.png'), 16, 16, bytes(PINK + (255,)) * 256)
    b = io.BytesIO()
    with zipfile.ZipFile(b, 'w') as z:
        z.writestr('pack.mcmeta', json.dumps({'pack': {'description': 'Pink stone', 'min_format': 104, 'max_format': 104}}))
        z.write(OUT / 'pink.png', 'assets/minecraft/textures/block/stone.png')
    return b.getvalue()


class Web(http.server.BaseHTTPRequestHandler):
    body = b''
    def log_message(self, *a): pass
    def do_GET(self):
        asked.append(self.path)
        self.send_response(200); self.send_header('Content-Length', str(len(self.body))); self.end_headers(); self.wfile.write(self.body)


class PackServer(Server):
    """A server whose settings also name a pack"""
    more = ()
    def tool(self, *words):
        return super().tool(*words, *(self.more if words[:2] == ('config', 'set') else ()))


def main():
    shutil.rmtree(OUT, ignore_errors=True); (OUT / 'home/saves').mkdir(parents=True)
    Web.body = pack()
    web = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Web); threading.Thread(target=web.serve_forever, daemon=True).start()
    url = f'http://127.0.0.1:{web.server_address[1]}/pink.zip'
    g = Game(str(OUT), str(OUT / 'home/saves/Own'), '--seed', '7', '--radius', '4', size=(854, 480), name='own')
    s = PackServer('packask')

    def click(x, y): g.send(f'mouse {x * 2} {y * 2}'); g.wait(1); g.send('mdown 0 0'); g.wait(1); g.send('mup 0 0'); g.wait(2)
    def until(what, ok, limit=60):
        t = time.time()
        while time.time() - t < limit:
            if ok(): return True
            g.wait(1); time.sleep(.03)
        check(what, False, g.screen()); return False
    def pink():
        """How much of the picture is as pink as the pack's stone"""
        w, h, px = g.shot('now')
        return sum(1 for i in range(0, len(px), 4 * 37) if px[i] > 120 and px[i + 1] < px[i] * .5 and px[i + 2] > px[i] * .5) / (len(px) / 4 / 37)
    def join(name, asks=True):
        if g.screen() == LOST: g.tap(ESC); g.wait(2)
        if g.screen() == TITLE: click(213, 142)
        check(f'{name}: the list of servers', g.screen() == SERVERS, g.screen())
        click((427 - 308) // 2 + 154, 240 - 42); check(f'{name}: the address', g.screen() == DIRECT, g.screen())
        g.send('tap 0 2'); g.wait(1)                                        # all of it, should one be there already
        g.send(f'type 127.0.0.1:{s.info["port"]}'); g.wait(1); g.tap(ENTER)
        if g.screen() == DIRECT: click(213, 178)
        until(f'{name}: something comes', lambda: g.screen() in (ASK, LOST, 0))
        now = g.screen()
        if not asks:
            check(f'{name}: no question, and the connection holds', now == 0, now)
            if now: g.shot(f'{name}_wrong')
            return now == 0
        check(f'{name}: it asks', now == ASK, now)
        if now != ASK: g.shot(f'{name}_wrong'); return False
        g.wait(10); check(f'{name}: and waits for the answer', g.screen() == ASK, g.screen()); g.shot(name); return True
    def start(required, prompt, url=url):
        """The values go into server.properties as they are, without quotes"""
        PackServer.more = (f'properties.resource-pack={url}', f'properties.resource-pack-sha1={hashlib.sha1(Web.body).hexdigest()}',
                           f'properties.require-resource-pack={required}', f'properties.resource-pack-prompt={prompt}')
        s.start(seed=5, distance=4)
        for c in ('fill 0 149 0 16 149 16 minecraft:stone', 'fill 0 150 0 16 160 16 minecraft:air', 'time set noon'): s.command(c)
    def inside(name):
        until(f'{name}: the world', lambda: g.screen() == 0, 90)
        s.command(f'gamemode creative {ME}'); s.command(f'tp {ME} 8.5 152 8.5 0 60'); g.wait(40)
    try:
        g.ready(); g.wait(5); g.tap(ESC); g.wait(2)
        click((427 - 212) // 2 + 100, (240 - 166) // 4 + 156); g.wait(5)
        check('the title', g.screen() == TITLE, g.screen())
        start('true', json.dumps([{'text': 'Stone is ', 'color': 'gray'}, {'text': 'pink', 'color': 'light_purple', 'bold': True}, ' here.']))
        if join('required'):
            g.tap(ESC); until('no to that ends it', lambda: g.screen() == LOST, 10); g.shot('refused')
            check('nothing was fetched', not asked, asked)
        if join('again'):
            click(136, 160); g.wait(1)
            check('the question is gone', g.screen() != ASK, g.screen()); inside('proceed')
            check('the pack was fetched once', asked == ['/pink.zip'], asked)
            p = pink(); check('stone is pink', p > .3, p); g.shot('pink')
            g.send('leave'); g.wait(40)
        s.stop(); asked.clear()
        start('false', '')
        if join('recommended'):
            click(290, 145); g.wait(1); check('no: the question is gone', g.screen() != ASK, g.screen()); inside('no')
            check('nobody fetched it', not asked, asked)
            p = pink(); check('stone is grey', p < .01, p); g.shot('grey')
            g.send('leave'); g.wait(40)
        s.stop(); start('false', '', url='"' + url + '"')                   # no address at all: refused without a question
        if join('invalid', asks=False): inside('invalid'); check('nor that', not asked, asked)
    finally:
        g.kill(); s.stop(); web.shutdown(); (OUT / 'now.png').unlink(missing_ok=True)
    if not bad: shutil.rmtree(OUT / 'home/saves', ignore_errors=True)
    print('e2e_packask: %d failures' % len(bad)); sys.exit(bool(bad))


main()
