"""A second implementation of the toasts' timing for test/t_toast.s, after ToastManager, and of what the packs of a server say, after
server_packs.rs: `make` writes random days to
build/t_toast/cases.bin, `check` compares what src/toast.s did with what this does. Frames of 1 us to 3 s."""
import json, math, random, struct, sys, zipfile, zlib
from decimal import Decimal, ROUND_HALF_UP
import numpy as np

F = np.float32
DIR = 'build/t_toast/'


class Server:
    """A batch of packs as srvpack.s does it: ops for the test and the same as events of download::Progress"""
    def __init__(self, r): self.r = r; self.no = 0; self.bytes = self.all = 0; self.left = []; self.state = 0; self.count = self.total = self.failed = 0

    def step(self):
        r = self.r; ev = []
        if not self.left:
            if self.state and r.random() < .1: self.state = 0; ev = ['end']
            else:
                self.no += 2; self.state, self.count, self.total, self.failed = 1, 0, r.randrange(1, 4), 0
                ev = ['batch %d' % self.total]
                for _ in range(self.total):
                    self.left += ['start']
                    if r.random() < .9:
                        size = r.choice([-1, 0, r.randrange(1, 2000), r.randrange(1, 1 << 28)])
                        self.left += ['size %d' % size]
                        top = size if size > 0 else r.choice([1023, 1024, 1075, 1076, 1280, 1048575, 1048576, r.randrange(1 << 28)])
                        self.left += ['bytes %d' % b for b in sorted({top} | {r.randrange(1, top + 1) for _ in range(r.randrange(6))})]
                    self.left += ['ok' if r.random() < .8 else 'bad']
        elif r.random() < .01: self.left = []; self.state = 0; ev = ['end']
        else:
            ev = [self.left.pop(0)]
            while self.left and ev[-1] in ('ok', 'bad'): ev.append(self.left.pop(0))
        for e in ev:
            w = e.split()
            if w[0] == 'start': self.count += 1; self.bytes = self.all = -1
            elif w[0] == 'size': self.all, self.bytes = int(w[1]), 0
            elif w[0] == 'bytes': self.bytes = int(w[1])
            elif w[0] in ('ok', 'bad'):
                self.failed += w[0] == 'bad'
                if self.count == self.total: self.state = 3 if self.failed else 2
        return (8, self.no, self.state, self.count, self.total, self.failed) + struct.unpack('<4I', struct.pack('<2q', self.bytes, self.all)), ev


EVENTS = {}                             # by the op's place: what the numbers are is not what the second implementation reads


def days(seed, n):
    r = random.Random(seed)
    out = []
    srv = Server(r)
    for day in range(n):
        out += [(4,), (6, 0), (5, r.choice([5, 10, 10, 10, 17, 23, 100]))]
        slow = r.choice([4000, 16667, 16667, 120000, 900000])
        busy = r.choice([.01, .05, .3])
        net = r.choice([0, .02, .3, .9])
        for _ in range(r.randrange(20, 700)):
            while r.random() < busy:
                k = r.random()
                if k < .55: out.append((2, r.choice([0, 0, 1, 2])))
                elif k < .97: out.append((3, r.randrange(1, 5)))
                elif k < .98: out.append((7,))
                else: out.append((6, r.randrange(2)))
            if r.random() < net:
                op, ev = srv.step(); EVENTS[len(out)] = ev; out.append(op)
            if r.random() < busy / 4: out.append((9,))
            if r.random() < busy / 2: k = r.randrange(5, 12); out.append((10, k, 10000 if k in (5, 8, 9) else 5000, r.randrange(2)))
            out.append((1, r.choice([slow, slow, slow, r.randrange(1, 3000000) if r.random() < .1 else r.randrange(1, slow * 2)])))
    return out


class Toast:
    def __init__(self, kind, frame=0):
        self.kind, self.frame, self.slot = kind, frame, None
        self.t0 = None; self.began = False; self.start = self.full = self.last = 0
        self.show = False; self.portion = F(0); self.fully = 0; self.n = 0; self.changed = kind == 1
        self.hide = False; self.ms = 5000; self.text = ('', None)

    def step(self, clock, stay):
        """ToastInstance.update: whether it turned, whether it has gone"""
        if self.t0 is None: self.t0 = clock
        now = (clock - self.t0) // 1000000
        was = self.show
        if not self.began: self.began, self.start, self.show = True, now, True
        if self.show and now - self.start <= 600: self.full = now
        self.fully = now - self.full
        p = min(max(F(now - self.start) / F(600), F(0)), F(1)); p = F(p * p)
        self.portion = p if self.show else F(1) - p
        if self.changed: self.last, self.changed = self.fully, False
        want = not self.hide and float(self.fully - (self.last if self.kind else 0)) < stay
        if want != self.show:
            self.start = now - int(F(F(1) - self.portion) * F(600)); self.show = want
        return self.show != was, not self.show and now - self.start > 600


LANG = {}


def tr(key, *args):
    t = LANG[key]
    for a in args: t = t.replace('%s', str(a), 1)
    return t.replace('%%', '%')


def readable(n):
    if n < 1024: return '%d B' % n
    e = int(math.log(n) / math.log(1024))
    return '%s %sB' % ((Decimal(n) / Decimal(1024) ** e).quantize(Decimal('.1'), ROUND_HALF_UP), 'KMGTPE'[e - 1])


class Notifier:
    def __init__(self, total): self.total = total; self.count = self.failed = 0; self.size = self.bytes = self.toast = None; self.done = False

    def text(self):
        if self.done and self.failed: return tr('download.pack.failed', self.failed, self.total), None
        title = tr('download.pack.title', self.count, self.total)
        if self.bytes is None: return title, None
        if self.size: return title, tr('download.pack.progress.percent', self.bytes * 100 // self.size)
        return title, tr('download.pack.progress.bytes', readable(self.bytes))

    def poll(self, events):
        changed = hide = False
        for e in events:
            w = e.split()
            if w[0] == 'start': self.count += 1; changed = True
            elif w[0] == 'size': self.size = None if int(w[1]) < 0 else int(w[1]); self.bytes = 0; changed = True
            elif w[0] == 'bytes': self.bytes = int(w[1]); changed = True
            else:
                self.failed += w[0] == 'bad'; self.done = self.count == self.total
                hide |= self.done and not self.failed; changed |= self.done and self.failed > 0
        if changed and (self.toast or not hide):        # one that would be hidden before anybody sees it is not made
            if self.toast: self.toast.changed = True
            else: self.toast = Toast(2)
            self.toast.text = self.text()
        if hide and self.toast: self.toast.hide = True


class Manager:
    def __init__(self): self.toasts = []; self.packs = []; self.sys = {}; self.now = 0; self.stay = 5000.0; self.hidden = False

    def system(self, k, title, message, ms):
        t = self.sys.get(k)
        if t: t.changed = True
        else: t = self.sys[k] = Toast(2); t.ms = ms
        t.text = title, message

    def net(self, events):
        if events[0] == 'end': self.packs = []
        elif events[0].startswith('batch'): self.packs = self.packs[-3:] + [Notifier(int(events[0].split()[1]))]
        else: self.packs[-1].poll(events)

    def frame(self, us):
        self.now += us * 1000
        heard = []
        left = []
        for t in self.toasts:
            if t.slot is None: left.append(t); continue
            turned, gone = t.step(self.now, self.stay)
            if gone: continue
            if turned and not heard: heard.append(0 if t.show else 1)
            left.append(t)
        self.toasts = left
        system = lambda: [(4 - len(self.packs) + i, n.toast) for i, n in enumerate(self.packs) if n.toast] + sorted(self.sys.items())
        used = {t.slot for t in left + [t for _, t in system()] if t.slot is not None}
        loud = False
        for t in left:
            if t.slot is not None: continue
            free = [s for s in range(5) if s not in used]
            if not free: break
            t.slot = free[0]; used.add(t.slot)
            loud |= t.kind == 0 and t.frame == 1
        if loud: heard.append(2)
        for k, t in system():
            if t.slot is None:
                free = [s for s in range(5) if s not in used]
                if not free: continue
                t.slot = free[0]; used.add(t.slot)
            turned, gone = t.step(self.now, t.ms * (self.stay / 5000))
            if turned: heard.append(0 if t.show else 1)
            if gone:
                if k < 4: self.packs[k - 4].toast = None
                else: del self.sys[k]
        drawn = not self.hidden and any(t.slot is not None and t.portion != 0 for t in left + [t for _, t in system()])
        heard = heard[:8]               # the test's ear
        out = [int(drawn), len(heard)] + heard + [len(left)]
        for t in left:
            turn = 0
            if t.kind: turn = int(float(t.fully) / max(self.stay / t.n, 1.0) % t.n)
            out += [t.kind, 0xffffffff if t.slot is None else t.slot, int(np.array(t.portion, F).view(np.uint32)), t.fully & 0xffffffff, turn]
        crc = lambda x: 0 if x is None else zlib.crc32(x.encode())
        out += [len(system())]
        for k, t in system():
            out += [k, 0xffffffff if t.slot is None else t.slot, int(np.array(t.portion, F).view(np.uint32)), t.fully & 0xffffffff, crc(t.text[0]), crc(t.text[1])]
        return out


def main():
    seed = int(sys.argv[2]) if len(sys.argv) > 2 else 1
    ops = days(seed, 60)
    if sys.argv[1] == 'make':
        w = []
        for o in ops:
            w += o
        open(DIR + 'cases.bin', 'wb').write(struct.pack('<%dI' % (len(w) + 1), *w, 0)); return
    sys.path.insert(0, 'tools/pack'); import export
    LANG.update(json.loads(zipfile.ZipFile(export.client_jar()).read('assets/minecraft/lang/en_us.json')))
    said = set()
    got = np.fromfile(DIR + 'got.bin', np.uint32); at = 0; m = Manager(); bad = frames = most = 0; sounds = [0] * 3
    for at_op, o in enumerate(ops):
        if o[0] == 1:
            want = m.frame(o[1]); have = got[at:at + len(want)].tolist(); at += len(want); frames += 1
            most = max(most, want[2 + want[1]])
            for s in want[2:2 + want[1]]: sounds[s] += 1
            if want != have:
                bad += 1
                if bad < 4: print('frame', frames, '\n want', want, '\n have', have)
                if bad > 20: break
        elif o[0] == 2:
            if len(m.toasts) < 160: m.toasts.append(Toast(0, o[1]))
        elif o[0] == 3:
            t = next((t for t in m.toasts if t.kind), None)
            if t is None:
                if len(m.toasts) >= 160: continue
                t = Toast(1); m.toasts.append(t)
            t.n += o[1]; t.changed = True
        elif o[0] in (4, 7): m.toasts = []
        elif o[0] == 5: m.stay = 5000.0 * (o[1] / 10)
        elif o[0] == 6: m.hidden = bool(o[1])
        elif o[0] == 8: m.net(EVENTS[at_op]); said |= {n.toast.text for n in m.packs if n.toast}
        elif o[0] == 9: m.system(4, tr('resourcePack.load_fail'), None, 5000)
        elif o[0] == 10: m.system(o[1], 'a title', 'a message' if o[3] else None, o[2])
    if at != len(got): bad += 1; print('length', at, len(got))
    print('%d different texts of downloads, such as %s' % (len(said), sorted(said, key=str)[len(said) // 2] if said else '-'))
    print('%d frames, up to %d toasts, sounds in/out/challenge %s, %d unequal' % (frames, most, sounds, bad)); sys.exit(bad > 0)


main()
