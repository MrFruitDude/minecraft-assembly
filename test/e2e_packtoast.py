"""Two pictures of the resource packs in the game itself: the toast while a server's pack is really being fetched, and the list of players
with its heads before and after other packs are chosen: the list is the same on a server without account checks, where the game shows no
heads, and in a world of one's own, which shows it for an objective. src/toast.s, src/srvpack.s, src/tablist.s, src/skinui.s, src/rpload.s.

    E2E_BIN=... python3 -B test/e2e_packtoast.py [OUTDIR]

A server of its own and a slow web server, all on 127.0.0.1. The pictures stay in OUTDIR (build/e2e_packtoast)."""
import hashlib, http.server, io, json, os, pathlib, shutil, sys, threading, time, zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / 'tools/mpserver'), str(ROOT / 'test')]
from server import Server
from e2e_play import Game, write_png, ESC, ENTER

OUT = pathlib.Path(sys.argv[1]).resolve() if sys.argv[1:] else ROOT / 'build/e2e_packtoast'
assert 'build' in OUT.parts                                 # it is emptied first
ME, ASK, SECONDS = 'Player', 31, 5                          # SC_ASK of ui.inc; how long the pack takes
bad, sent = [], []


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else f'   seen: {more}'), flush=True)
    if not ok: bad.append(what)


def pack(name, color, padding=0):
    write_png(str(OUT / 'c.png'), 16, 16, bytes(color + (255,)) * 256)
    b = io.BytesIO()
    with zipfile.ZipFile(b, 'w') as z:
        z.writestr('pack.mcmeta', json.dumps({'pack': {'description': name, 'min_format': 104, 'max_format': 104}}))
        z.write(OUT / 'c.png', 'assets/minecraft/textures/block/stone.png')
        if padding: z.writestr('assets/minecraft/padding.bin', os.urandom(padding))
    return b.getvalue()


class Web(http.server.BaseHTTPRequestHandler):
    body = b''
    def log_message(self, *a): pass
    def do_GET(self):
        self.send_response(200); self.send_header('Content-Length', str(len(self.body))); self.end_headers()
        n = 50
        for i in range(n):
            self.wfile.write(self.body[len(self.body) * i // n:len(self.body) * (i + 1) // n]); self.wfile.flush()
            sent.append(i); time.sleep(SECONDS / n)


class PackServer(Server):
    more = ()
    def tool(self, *words):
        return super().tool(*words, *(self.more if words[:2] == ('config', 'set') else ()))


def main():
    shutil.rmtree(OUT, ignore_errors=True); (OUT / 'home/saves').mkdir(parents=True); (OUT / 'home/resourcepacks').mkdir()
    Web.body = pack('Slow', (255, 60, 200), 4 << 20)
    (OUT / 'home/resourcepacks/blue.zip').write_bytes(pack('Blue', (40, 60, 255)))
    web = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Web); threading.Thread(target=web.serve_forever, daemon=True).start()
    g = Game(str(OUT), str(OUT / 'home/saves/Own'), '--seed', '7', '--radius', '4', '--creative', size=(854, 480), name='own')
    s = PackServer('packtoast')
    def click(x, y): g.send(f'mouse {x * 2} {y * 2}'); g.wait(1); g.send('mdown 0 0'); g.wait(1); g.send('mup 0 0'); g.wait(2)
    def until(what, ok, limit=60):
        t = time.time()
        while time.time() - t < limit:
            if ok(): return True
            g.wait(1); time.sleep(.03)
        check(what, False, g.screen()); return False
    def players(name):
        """The list after three choices of packs: the places of its white pixels and the 16x16 pixels before the name. The rest shines through"""
        seen = []
        for i, p in enumerate(('', 'file/blue.zip', 'vanilla')):
            if p: g.send('packs ' + p); g.wait(20)
            g.send('hold 48 1'); g.wait(3); w, h, px = g.shot(name + str(i)); g.send('hold 48 0'); g.wait(3)
            at = lambda x, y: px[(y * w + x) * 4:(y * w + x) * 4 + 4]
            white = [(x, y) for y in range(18, 44) for x in range(w // 2 - 110, w // 2 + 110) if min(at(x, y)[:3]) > 250]
            if not white: return None, None
            left, top = min(x for x, _ in white), min(y for _, y in white)
            seen.append((white, [at(x, y) for y in range(top, top + 14) for x in range(left - 18, left - 4)]))
        return all(a[0] == seen[0][0] for a in seen), all(a[1] == seen[0][1] for a in seen) and len(set(seen[0][1])) > 4
    def part(px, w, x0, y0, x1, y1): return b''.join(px[(y * w + x0) * 4:(y * w + x1) * 4] for y in range(y0, y1))
    try:
        g.ready(); g.wait(5)
        for c in ('scoreboard objectives add points dummy', 'scoreboard objectives setdisplay list points'): g.send('chat /' + c); g.wait(5)
        names, heads = players('own')
        check('own world: the names of the list after other packs', names, names); check('own world: its heads after other packs', heads, heads)
        g.tap(ESC); g.wait(2)
        click((427 - 212) // 2 + 100, (240 - 166) // 4 + 156); g.wait(5); time.sleep(1); g.wait(3); g.shot('title')
        PackServer.more = (f'properties.resource-pack=http://127.0.0.1:{web.server_address[1]}/slow.zip',
                           f'properties.resource-pack-sha1={hashlib.sha1(Web.body).hexdigest()}',
                           'properties.require-resource-pack=false', 'properties.resource-pack-prompt=')
        s.start(seed=5, distance=4)
        for c in ('fill 0 149 0 16 149 16 minecraft:stone', 'fill 0 150 0 16 160 16 minecraft:air', 'time set noon'): s.command(c)
        click(213, 142); click((427 - 308) // 2 + 154, 240 - 42)
        g.send('tap 0 2'); g.wait(1); g.send(f'type 127.0.0.1:{s.info["port"]}'); g.wait(1); g.tap(ENTER)
        if not until('the question', lambda: g.screen() == ASK): return
        before = g.shot('before')
        click(136, 145)
        if g.screen() == ASK: click(136, 160)
        check('the question is gone', g.screen() != ASK, g.screen())
        seen, t = [], time.time()
        while time.time() - t < SECONDS + 1 and len(seen) < 6:
            g.wait(1); time.sleep(.6); seen.append((len(sent), g.shot('fetch%d' % len(seen))))
        check('it was fetched slowly', len(sent) > 10, len(sent))
        w = seen[1][1][0]
        corner = [part(p[2], w, w - 330, 0, w, 70) for _, p in seen if 0 < _ < 50]
        check('the corner of the toasts changes while it is fetched', len(set(corner)) > 1, len(set(corner)))
        until('the world', lambda: g.screen() == 0, 90)
        s.command(f'gamemode creative {ME}'); s.command(f'tp {ME} 8.5 152 8.5 0 60'); g.wait(150)       # until the toasts are away
        names, _ = players('tab')
        check('on a server: the names of the list after other packs', names, names)
    finally:
        g.kill(); s.stop(); web.shutdown(); shutil.rmtree(OUT / 'home', ignore_errors=True)
    print('e2e_packtoast: %d failures' % len(bad)); sys.exit(bool(bad))


if __name__ == '__main__': main()
