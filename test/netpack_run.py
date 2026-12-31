#!/usr/bin/env python3
"""t_netpack.s against tools/mock_mc_server.py with scripts of its own: resource packs a server offers, over the wire. A web server on
this Mac has the files. Usage: python3 -I test/netpack_run.py"""
import importlib.util, os, subprocess, sys, threading, time
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
def load(name, path):
    s = importlib.util.spec_from_file_location(name, os.path.join(ROOT, path)); m = importlib.util.module_from_spec(s); s.loader.exec_module(m); return m
mock, srv = load('mock', 'tools/mock_mc_server.py'), load('srv', 'test/srvpack_run.py')
OUT = srv.OUT = os.path.join(ROOT, 'build', 't_netpack')
RUN = os.environ.get('NP_RUN') or os.path.join(OUT, 'run')
Bad, string, varint, check = mock.Bad, mock.string, mock.varint, srv.check
BASE = ''


class Conn(mock.Conn):
    def offer(self, c, kind='ok/one', sum='', need=0, text=None):
        url = kind if ':' in kind else BASE + kind
        self.send('resource_pack_push', c.encode() * 16 + string(url) + string(sum) + bytes([need]) + (b'\0' if text is None else b'\1' + mock.nbt_text(text)), False)
    def off(self, c=None): self.send('resource_pack_pop', b'\0' if c is None else b'\1' + c.encode() * 16, False)
    def answers(self, text):
        for want in text.split():
            r = self.want('resource_pack'); got = (r.take(16)[:1].decode(), r.varint()); r.end()
            if '%s%d' % got != want: raise Bad('%s%d instead of %s' % (*got, want))
    def begin(self): self.finished(); self.greeting()

    def on_yes(self):
        self.begin()
        self.offer('a', text='Take it'); self.answers('a3 a4 a0')
        self.offer('b', 'ok/two', srv.sha(srv.Web.files['two'])); self.answers('b3 b4 a0 b0')
        self.offer('c', 'missing/one'); self.answers('c3 c2')
        self.offer('d', 'ftp://x/'); self.answers('d5')
        self.finish()
        self.offer('c', 'ok/three', need=1); self.answers('c3 c4 a0 b0 c0')
        self.off('b'); self.answers('a0 c0')
        self.offer('e', 'slow/long'); self.answers('e3')    # on its way while we go back
        self.send('start_configuration', b'', False); self.want('configuration_acknowledged').end(); self.state = 'configuration'
        self.answers('e4 a0 c0 e0')
        self.finish(); self.off(); self.offer('a'); self.answers('a3 a4 a0'); self.bye('OK')

    def on_no(self):
        self.begin(); self.offer('a'); self.answers('a1'); self.offer('b'); self.answers('b1'); self.finish(); self.offer('c'); self.answers('c1'); self.bye('OK')
    def on_must(self):
        self.begin(); self.offer('a', need=1, text='You must')
        try: self.read(); raise Bad('an answer before leaving')
        except EOFError: raise
    def on_nobody(self):
        self.begin(); self.offer('a', need=1); self.answers('a1'); self.finish(); self.offer('b'); self.answers('b1'); self.bye('OK')

    def on_race(self):
        """answers right when the state changes: each has to have the number of the state it is sent in"""
        self.begin()
        for _ in range(12):
            for _ in range(20): self.offer('x', 'ftp://x/')
            self.send('finish_configuration'); left = 20
            state = 'configuration'
            while left or state != 'play':
                ident, r = self.read()
                if state == 'configuration' and ident == mock.IDS['configuration', 's']['finish_configuration']: state = 'play'; continue
                if ident != mock.IDS[state, 's']['resource_pack']: raise Bad('%s packet %d' % (state, ident))
                left -= 1
            self.state = 'play'
            for _ in range(20): self.offer('x', 'ftp://x/')
            self.send('start_configuration', b'', False); left = 20
            while left or state != 'configuration':
                ident, r = self.read()
                if state == 'play' and ident == mock.IDS['play', 's']['configuration_acknowledged']: state = 'configuration'; continue
                if ident != mock.IDS[state, 's']['resource_pack']: raise Bad('%s packet %d' % (state, ident))
                left -= 1
            self.state = 'configuration'
        self.finish(); self.bye('OK')


def run(name, answer):
    h = srv.Home(name)
    r = subprocess.run([RUN], capture_output=True, text=True, errors='replace', timeout=60, env={**os.environ, 'RP_HOME': h.path, 'NP_PORT': str(PORT), 'NP_NAME': name, 'NP_ANSWER': str(answer)})
    if r.returncode: return [('ended', r.returncode, r.stderr[-300:])]
    return [tuple(l.split(' =', 1)) for l in r.stdout.splitlines() if ' =' in l]


if __name__ == '__main__':
    if not os.environ.get('NP_RUN'):
        subprocess.run(['tools/t.sh', 'netpack', 'net', 'netbuf', 'netcrypt', 'nbt', 'rng', 'json', 'http', 'srvpack', 'respack', 'assets', 'font', 'options', 'pack'], cwd=ROOT, check=True,
                       env={**os.environ, 'TN': 'netpack', 'ASFLAGS': '-Wa,-defsym,TEST_ENDPOINTS=1'})
    os.makedirs(OUT, exist_ok=True)
    for n in 'one two three'.split(): srv.Web.files[n] = srv.pack(n)
    srv.Web.files['long'] = srv.pack('long', extra=bytes(4000))
    web = srv.Server(('127.0.0.1', 0), srv.Web); threading.Thread(target=web.serve_forever, daemon=True).start()
    BASE = 'http://127.0.0.1:%d/' % web.server_address[1]
    mock.Conn = Conn; PORT = mock.listen(mock.play); t = time.time()
    text = lambda s: '%d %s' % (len(mock.nbt_text(s)), mock.nbt_text(s).hex())
    want = {('Yes', 1): [('ask', '0 1 ' + text('Take it')), ('end', 'OK'), ('left', '0')], ('No', 0): [('ask', '0 1 0 '), ('end', 'OK'), ('left', '0')],
            ('Must', 0): [('ask', '1 1 ' + text('You must')), ('leave', '1'), ('end', ''), ('left', '0')], ('Nobody', 2): [('end', 'OK'), ('left', '0')], ('Race', 1): [('end', 'OK'), ('left', '0')]}
    with ThreadPoolExecutor(5) as e: got = list(e.map(lambda k: run(*k), want))
    for k, g in zip(want, got): check(k[0], g, want[k])
    print('netpack_run: %d checks, %d failures, %.1f s' % (srv.checks, srv.failures, time.time() - t)); sys.exit(srv.failures != 0)
