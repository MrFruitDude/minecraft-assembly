"""Checks audio.s, sounds.s and soundev.s as a library. Standard library only. Nothing is played: all mixing is offline.

  sound_run.py audio            the mixer: loops, streams, steering, pause, cost
  sound_run.py sounds DIR       files of the install at DIR: piece by piece = as a whole = afconvert
  sound_run.py soundev DIR      streams, loops, music, ambience, songs with the sounds of DIR

  sound_run.py walk             footsteps, swimming and chimes in a made-up world

t_audio.s, t_sounds.s, t_soundev.s and t_sewalk.s run it. Exit 0 = all well. Files go to build/t_<name>/ and hold no sounds
when it is done.
"""
import ctypes as C, json, math, os, random, struct, subprocess, sys, threading, time
from array import array

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.chdir(ROOT)
fails = 0


def check(ok, what, *info):
    global fails
    if not ok:
        fails += 1
        if fails < 30:
            print("FAIL", what, *info)


def build(name, modules):
    folder = f"build/t_{name}/lib"
    os.makedirs(folder, exist_ok=True)
    objects = []
    for m in modules:
        o = f"{folder}/{os.path.basename(m)[:-2]}.o"
        subprocess.run(["clang", "-arch", "arm64", "-I", "src/inc", "-c", m, "-o", o], check=True)
        objects.append(o)
    lib = f"{folder}/{name}.dylib"
    subprocess.run(["clang", "-arch", "arm64", "-dynamiclib", "-undefined", "dynamic_lookup", *objects, "-o", lib, "-lz",
                    "-framework", "AudioToolbox", "-framework", "Foundation"], check=True)
    return C.CDLL(os.path.abspath(lib))


def constants():
    """The .set lines of sound.inc"""
    names = {}
    for line in open("src/inc/sound.inc"):
        if line.startswith(".set "):
            name, value = line[5:].split(";")[0].split(",")
            names[name.strip()] = eval(value, {}, names)
    return names


K = constants()
f, d, u32, i32, ptr = C.c_float, C.c_double, C.c_uint32, C.c_int32, C.c_void_p
RATE = 44100


class Mixer:
    def __init__(self, lib):
        self.lib = lib
        self.keep = []
        self.silent = None

    def pcm(self, samples, ch=1, rate=RATE, frames=None):
        """A PCM of these samples (interleaved), with the first frame again behind the last"""
        n = len(samples) // ch if frames is None else frames
        size = K["PC_DATA"] + (n + 1) * ch * 2
        b = C.create_string_buffer(size)
        struct.pack_into("<6I", b, 0, 0, 0, n, ch, rate, size)
        if samples:
            data = array("h", samples) + array("h", samples[:ch])
            C.memmove(C.addressof(b) + K["PC_DATA"], data.tobytes(), len(data) * 2)
        self.keep.append(b)
        return b

    def voice(self, pcm, vol=1.0, pitch=1.0, reach=-1.0, pos=(0, 0, 0), cat=4, flags=0, ctl=0):
        av = struct.pack("<Qff f3f IIII", C.addressof(pcm), vol, pitch, reach, *pos, cat, flags, 0, ctl)
        assert len(av) == K["AV_SIZE"]
        return self.lib.audio_voice(av)

    def mix(self, n):
        out = (C.c_int16 * (2 * n + 2))()
        out[2 * n] = out[2 * n + 1] = 12345
        self.silent = self.lib.audio_mix(out, u32(n)) == 0
        check(out[2 * n] == 12345 and out[2 * n + 1] == 12345, "writes past the end")
        return out[:2 * n]

    def ctl(self, i, vol, pitch=1.0, pos=(0, 0, 0)):
        self.lib.audio_ctl_set(u32(i), f(vol), f(pitch), f(pos[0]), f(pos[1]), f(pos[2]))

    def done(self, pcm):
        a, b = struct.unpack_from("<2I", pcm, 0)
        return a == b

    def flush(self):
        self.lib.audio_voices_stop()
        self.mix(8192)
        check(self.lib.audio_voices_used() == 0, "voices left")
        check(self.mix(64) == [0] * 128 and self.silent, "silent at rest")


def close(a, b, most, what):
    worst = max((abs(x - y) for x, y in zip(a, b)), default=0)
    check(len(a) == len(b) and worst <= most, what, "worst", worst, "lengths", len(a), len(b))


def test_audio():
    lib = build("audio", ["src/audio.s"])
    m = Mixer(lib)
    rnd = random.Random(5)
    noise = lambda n: [rnd.randrange(-9000, 9000) for _ in range(n)]
    pcm = m.pcm(noise(100), 2)
    check(m.voice(pcm) == 0, "refused while off")
    lib.audio_init_offline()
    check(m.mix(3000) == [0] * 6000 and m.silent, "silence without voices")

    # Whole sounds: samples as they are, the last frame is only interpolated to
    src = noise(2 * 5000)
    m.voice(m.pcm(src, 2))
    out = m.mix(6000)
    check(out == src[:2 * 4999] + [0] * (2 * 1001), "stereo as in the file")
    check(not m.silent, "not silent")
    # Any block size gives the same, for all ways to mix
    for ch, pitch, loop, rate in [(1, 1, 0, 44100), (1, 1.3, 0, 48000), (2, .7, 1, 44100), (1, 1, 1, 44100), (2, 1, 1, 48000), (1, 1.99, 1, 22050)]:
        src = noise(ch * 3001)
        runs = []
        for step in (0, 1, 7, 333, 1024, 1025):
            p = m.pcm(src, ch, rate)
            m.voice(p, .8, pitch, flags=2 * loop)
            left, got = 9000, []
            while left:
                n = min(left, step or rnd.randrange(1, 900))
                got += m.mix(n)
                left -= n
            runs.append(got)
            m.flush()
            check(m.done(p), "given back")
        for r in runs[1:]:
            close(r, runs[0], 1, f"block size {ch} {pitch} {loop}")
        # Against the formula: linear between samples, over the wrap too
        step, n = int(rate / 44100 * pitch_f(pitch) * 2 ** 32), 3001
        want = []
        for i in range(9000):
            q = step * i
            k, fr = q >> 32, (q & 0xffffffff) / 2 ** 32
            if loop:
                k %= n
            elif k >= n - 1:
                want += [0, 0]
                continue
            for c in (0, ch - 1):
                a, b = src[k * ch + c], src[(k + 1) % n * ch + c]
                want.append((a + (b - a) * fr) * .8)
        if ch == 1:                                 # in the middle, in front: one gain for both sides
            g = sum(x * y for x, y in zip(runs[0], want)) / sum(y * y for y in want)
            check(.45 < g < .6, "gain in the middle", g)
            want = [w * g for w in want]
        close(runs[0], [round(w) for w in want], 2, f"interpolated {ch} {pitch} {loop}")

    # The stop of a loop and what a loop gives back
    p = m.pcm(noise(200), 1)
    m.voice(p, flags=2)
    m.mix(5000)
    check(not m.done(p) and lib.audio_voices_used() == 1, "a loop goes on")
    m.flush()
    check(m.done(p), "a stopped loop gives back")

    stream_tests(m, noise, rnd)
    steer_tests(m, noise, rnd)
    cost(m, noise)


def pitch_f(x):
    return struct.unpack("<f", struct.pack("<f", x))[0]


class Ring:
    """What the loader does, for a made-up source"""

    def __init__(self, m, src, ch, size=1024, rate=RATE):
        self.m, self.src, self.ch, self.size = m, src, ch, size
        self.b = m.pcm([], ch, rate, frames=size)
        self.n = len(src) // ch
        self.wrote = 0
        self.base = C.addressof(self.b)

    def word(self, at):
        return u32.from_address(self.base + K[at])

    def room(self):
        return self.size - ((self.wrote - self.word("PC_READ").value) & 0xffffffff)

    def write(self, most):
        k = min(most, self.room(), self.n - self.wrote)
        for i in range(self.wrote, self.wrote + k):
            fr = array("h", self.src[i * self.ch:(i + 1) * self.ch]).tobytes()
            at = i % self.size
            C.memmove(self.base + K["PC_DATA"] + at * self.ch * 2, fr, len(fr))
            if at == 0:
                C.memmove(self.base + K["PC_DATA"] + self.size * self.ch * 2, fr, len(fr))
        self.wrote += k
        self.word("PC_WROTE").value = self.wrote
        if self.wrote == self.n:
            self.word("PC_EOF").value = 1
        return k


def stream_tests(m, noise, rnd):
    lib = m.lib
    under = u32.in_dll(lib, "audio_underruns")
    S = K["AVF_STREAM"]
    for ch, pitch, rate in [(2, 1, 44100), (1, 1, 44100), (2, 1.5, 48000), (1, .6, 44100)]:
        src = noise(ch * 7000)
        whole = m.pcm(src, ch, rate)
        m.voice(whole, 1, pitch)
        want = m.mix(12000)
        r = Ring(m, src, ch, 1024, rate)
        r.write(1024)
        m.voice(r.b, 1, pitch, flags=S)
        before, got = under.value, []
        while len(got) < 24000:
            n = min(12000 - len(got) // 2, rnd.randrange(1, 300))
            got += m.mix(n)
            while r.room() > 300 and r.write(rnd.randrange(1, 400)):
                pass
        close(got, want, 1, f"a stream is the whole sound {ch} {pitch}")
        check(under.value == before, "no underrun")
        check(m.done(r.b), "a stream ends")
        m.flush()
    # Dry: silence, no sample lost, counted
    src = [x or 1 for x in noise(2 * 5000)]
    r = Ring(m, src, 2)
    r.write(500)
    m.voice(r.b, flags=S)
    before = under.value
    got = m.mix(900)
    check(got == src[:998] + [0] * 802 and under.value == before + 1, "dry", under.value - before)
    check(not m.done(r.b), "a dry stream waits")
    got = got[:998]
    while r.wrote < r.n:
        r.write(rnd.randrange(1, 700))
        got += [x for x in m.mix(rnd.randrange(1, 900)) if x]
    got += [x for x in m.mix(3000) if x]
    check(got == src[:-2], "goes on where it was", len(got), len(src))
    check(m.done(r.b), "and ends")
    # Two threads
    src = [x or 1 for x in noise(2 * 60000)]
    r = Ring(m, src, 2, 4096)
    r.write(4096)
    m.voice(r.b, flags=S)
    got, stop = [], []

    def mixer():
        while not stop:
            got.extend(m.mix(256))
    t = threading.Thread(target=mixer)
    t.start()
    end = time.time() + 20
    while not m.done(r.b) and time.time() < end:
        r.write(4096)
    stop.append(1)
    t.join()
    check([x for x in got if x] == src[:-2], "two threads: every sample once, in order")
    # 247 and 8 are counted apart
    m.flush()
    silent = m.pcm([0] * 40000)
    taken = sum(m.voice(silent, flags=2) for _ in range(300))
    rings = [Ring(m, [0] * 4000, 1) for _ in range(12)]
    for r in rings:
        r.write(1024)
    streams = sum(m.voice(r.b, flags=S) for r in rings)
    check((taken, streams) == (247, 8), "voices and streams", taken, streams)
    check(lib.audio_voices_used() == 255, "255 in use")
    m.mix(100)
    m.flush()
    check(m.voice(silent) == 1 and m.voice(rings[0].b, flags=S) == 1, "free again")
    m.flush()


def steer_tests(m, noise, rnd):
    lib = m.lib
    flat = m.pcm([10000] * 2 * 400, 2)
    # Volume and stop
    m.ctl(5, .25)
    m.voice(flat, .25, flags=2, ctl=5)
    check(m.mix(100) == [2500] * 200, "starts at its volume")
    check(lib.audio_ctl_done(5) == 0, "plays")
    m.ctl(5, .75)
    out = m.mix(4000)
    check(out == sorted(out) and out[0] < 2520 and out[-1] == 7500, "glides up", out[0], out[-1])
    check(abs(out[2 * 353] - (7500 - 5000 / math.e)) < 40, "8 ms", out[2 * 353])
    m.ctl(5, 0)
    m.mix(6000)
    check(m.mix(500) == [0] * 1000 and m.silent and not lib.audio_ctl_done(5), "silent but there")
    m.ctl(5, 1)
    check(max(m.mix(5000)) == 10000, "and back")
    lib.audio_ctl_stop(5)
    out = m.mix(1600)
    check(lib.audio_ctl_done(5) == 1 and out == sorted(out, reverse=True), "stops within 35 ms", out[-1])
    # Stopped before the mixer ever saw it
    m.ctl(5, 1)
    m.voice(flat, flags=2, ctl=5)
    lib.audio_ctl_stop(5)
    m.mix(1600)
    check(lib.audio_ctl_done(5) == 1 and m.done(flat), "stopped at once")
    # The next one with the same block starts fresh
    m.ctl(5, .5)
    m.voice(flat, .5, flags=2, ctl=5)
    check(lib.audio_ctl_done(5) == 0 and m.mix(50) == [5000] * 100, "used again")
    m.flush()
    check(lib.audio_ctl_done(5) == 1, "done after a stop of all")
    # Some of them: by the tag from bit 8 of the flags on, by category, by both. None that comes after it
    def alone(tag, cat):
        for v, t, c in ((.1, 3, 4), (.2, 3, 5), (.4, 7, 4)):
            m.voice(flat, v, flags=2 | t << 8, cat=c)
        lib.audio_voices_stop_if(u32(tag), u32(cat & 0xffffffff))
        m.voice(flat, .05, flags=2 | 3 << 8, cat=4)
        m.mix(8192)
        out = m.mix(8)
        m.flush()
        return round(out[0] / 500)
    for tag, cat, left in ((3, 4, 13), (3, -1, 9), (0, 4, 5), (0, -1, 1), (7, 5, 15), (9, -1, 15)):
        got = alone(tag, cat)
        check(got == left, "stops only those meant", tag, cat, got, left)
    for i in range(128):
        check(lib.audio_voices_stop_if(u32(1), u32(4)) == 1, "a request", i)
    check(lib.audio_voices_stop_if(u32(1), u32(4)) == 0, "no more at once")
    m.mix(64)
    check(lib.audio_voices_stop_if(u32(1), u32(4)) == 1, "and again")
    m.flush()
    # Pitch: a ramp shows the speed. 25 ms
    ramp = m.pcm([x for i in range(16000) for x in (i, i)], 2)
    m.ctl(6, 1, 1)
    m.voice(ramp, 1, 1, ctl=6)
    m.mix(200)
    m.ctl(6, 1, 2)
    out = m.mix(5000)[::2]
    speed = [b - a for a, b in zip(out, out[1:])]
    check(1 <= speed[0] < 1.2 and speed[-1] == 2 and out == sorted(out), "pitch glides", speed[:3], speed[-3:])
    run = out[1100] - out[0]                        # 2 t - tau (1 - e^(-t / tau)) with t = tau
    check(abs(run - (2200 - 1102.5 * (1 - math.exp(-1100 / 1102.5)))) < 60, "25 ms", run)
    m.flush()
    # Place
    mono = m.pcm([10000] * 400)
    m.ctl(7, 1, 1, (8, 0, 0))
    m.voice(mono, 1, 1, 16, (8, 0, 0), flags=3, ctl=7)
    out = m.mix(100)
    check(out[1] > 3 * abs(out[0]) and out[1] > 3000, "right", out[:2])
    m.ctl(7, 1, 1, (-8, 0, 0))
    m.mix(6000)
    out2 = m.mix(1)
    check(out2 == [out[1], out[0]], "moved to the left", out2)
    m.ctl(7, 1, 1, (-80, 0, 0))
    m.mix(6000)
    check(m.mix(9) == [0] * 18, "out of reach")
    m.flush()

    # Pause: stands still, others go on, new ones wait
    src = [x for i in range(12000) for x in (i + 100, i + 100)]
    a, b, c = m.pcm(src, 2), m.pcm([7] * 60000, 2), m.pcm(src, 2)
    m.voice(a, cat=4)
    m.mix(1000)
    lib.audio_hold(u32(0x3fd))
    m.mix(3000)
    check(m.mix(1000) == [0] * 2000 and m.silent, "held")
    m.voice(b, cat=K["CAT_MUSIC"])
    m.voice(c, cat=4)
    check(m.mix(1000) == [7] * 2000, "music goes on")
    lib.audio_hold(0)
    out = [x - 7 for x in m.mix(2000)[::2]]
    # c starts with 100; a goes on where it faded out, 1000 to 4000 in
    at = out[-1] - 100 - 1999 - 100                 # it fades out for at most two blocks more
    check(out[0] <= 160 and 1000 + 1000 + 1999 <= at <= 1000 + 2048 + 1999, "goes on after the pause", out[0], at)
    m.flush()
    # Stopped during a pause
    lib.audio_hold(u32(0x3fd))
    m.ctl(9, 1)
    m.voice(flat, flags=2, ctl=9)
    m.mix(100)
    lib.audio_ctl_stop(9)
    m.mix(100)
    check(lib.audio_ctl_done(9) == 1, "a stop reaches held voices")
    lib.audio_hold(0)

    # Random use from one thread while another one mixes
    stop, bad = [], []
    pcms = [m.pcm(noise(2 * rnd.randrange(50, 4000)), 2) for _ in range(20)]

    def mixer():
        out = (C.c_int16 * 1024)()
        while not stop:
            lib.audio_mix(out, u32(512))
    t = threading.Thread(target=mixer)
    t.start()
    live = {}
    starts = 0
    for i in range(60000):
        k = rnd.randrange(1, K["NUM_CTLS"])
        if k in live:
            if lib.audio_ctl_done(k):
                del live[k]
            elif rnd.random() < .2:
                lib.audio_ctl_stop(k)
            else:
                m.ctl(k, rnd.random(), rnd.uniform(.5, 2), (rnd.uniform(-20, 20), 0, 1))
        else:
            vol = rnd.random()
            m.ctl(k, vol)
            if m.voice(rnd.choice(pcms), vol, flags=rnd.choice((0, 2)), ctl=k):
                live[k] = 1
                starts += 1
    stop.append(1)
    t.join()
    m.flush()
    check(all(m.done(p) for p in pcms), "all samples given back")
    check(all(lib.audio_ctl_done(k) for k in live), "all blocks done")
    print(f"steered voices under load: {starts} starts")


def cost(m, noise):
    lib = m.lib
    out = (C.c_int16 * 1024)()
    n512 = u32(512)

    def ns(n=3000):
        best = 1e18
        for _ in range(5):
            t = time.perf_counter_ns()
            for _ in range(n):
                lib.audio_mix(out, n512)
            best = min(best, (time.perf_counter_ns() - t) / n)
        return best
    t = time.perf_counter_ns()
    for _ in range(20000):
        lib.audio_enabled(out, n512)
    call = (time.perf_counter_ns() - t) / 20000
    rows = [("nothing plays", ns() - call)]
    a = m.pcm(noise(2 * 44100), 2)
    b = m.pcm(noise(44100), 1)
    c = m.pcm(noise(44100), 1, 48000)
    m.voice(a, flags=2)
    rows.append(("one stereo", ns() - call))
    m.flush()
    m.voice(b, reach=16, pos=(3, 0, 2), flags=2)
    rows.append(("one mono", ns() - call))
    m.flush()
    for _ in range(32):
        m.voice(c, pitch=1.1, reach=16, pos=(3, 0, 2), flags=2)
    rows.append(("32 mono, resampled", ns() - call))
    m.flush()
    for _ in range(32):
        m.voice(c, reach=16, pos=(300, 0, 2), flags=2)
    rows.append(("32 out of hearing", ns() - call))
    m.flush()
    print("per 512 frames (11.6 ms): " + ", ".join(f"{k} {v / 1000:.2f} us" for k, v in rows))


# ---------------------------------------------------------------- files

import hashlib, mmap, shutil


class Files:
    def __init__(self, folder):
        self.folder = folder
        self.objects = json.load(open(os.path.join(folder, "assets/indexes/36.json")))["objects"]

    def sound(self, name):
        o = self.objects[f"minecraft/sounds/{name}.ogg"]
        return bytes.fromhex(o["hash"]), o["size"]

    def path(self, name):
        h = self.objects[f"minecraft/sounds/{name}.ogg"]["hash"]
        return os.path.join(self.folder, "assets/objects", h[:2], h)


class Decoder:
    def __init__(self, lib, folder):
        self.lib, self.folder = lib, folder.encode()
        self.ds = C.create_string_buffer(K["DS_BYTES"])

    def open(self, sha, size, folder=None):
        ok = self.lib.sounds_open(self.ds, (folder or self.folder), sha, u32(size))
        fd, self.ch, self.rate = struct.unpack_from("<i2I", self.ds, 0)
        self.frames = struct.unpack_from("<q", self.ds, K["DS_FRAMES"])[0]
        return ok

    def read(self, n):
        b = (C.c_int16 * (n * self.ch + 1))()
        b[n * self.ch] = 77
        k = C.c_int32(self.lib.sounds_read(self.ds, b, u32(n))).value
        check(b[n * self.ch] == 77 and k <= n, "reads too much")
        return k, array("h", b[:max(k, 0) * self.ch])

    def all(self, steps):
        out = array("h")
        while True:
            k, a = self.read(steps())
            if k <= 0:
                return out, k
            out += a


def pool():
    objc = C.CDLL("/usr/lib/libobjc.dylib")
    objc.objc_autoreleasePoolPush.restype = ptr
    objc.objc_autoreleasePoolPop.argtypes = [ptr]
    return objc


def index_tests(lib):
    """Asset indexes, each at the end of a page with nothing readable behind it"""
    libc = C.CDLL(None)
    libc.mmap.restype = ptr
    libc.mmap.argtypes = [ptr, C.c_size_t, C.c_int, C.c_int, C.c_int, C.c_long]
    page = 16384
    base = libc.mmap(None, 2 * page, 3, 0x1002, -1, 0)
    libc.mprotect(ptr(base + page), C.c_size_t(page), 0)
    H, S = "0123456789abcdef0123456789abcdefdeadbeef", 7434
    lib.sounds_index.argtypes = [ptr, C.c_size_t, ptr, ptr, u32]
    record = C.create_string_buffer(24)
    want = "minecraft/sounds/dig/wood1.ogg"
    FIND = C.CFUNCTYPE(ptr, C.POINTER(C.c_char), C.c_size_t, ptr)

    @FIND
    def find(key, n, context):
        return C.addressof(record) if key[:n] == want.encode() and context == 99 else None

    def found(text):
        data = text.encode() if isinstance(text, str) else text
        at = base + page - len(data)
        C.memmove(at, data, len(data))
        record.raw = bytes(24)
        lib.sounds_index(at, len(data), 99, C.cast(find, ptr), 0x100000)
        size = struct.unpack_from("<I", record, 20)[0]
        return size == S and record.raw[:20].hex() == H if size else 0
    e = '"%s":{"hash":"%s","size":%d}' % (want, H, S)
    one = '{"objects":{%s}}' % e
    good = [one,
            '\n{ "a\\"\\\\" : [ 1, {"objects":{}}, "}", null ] ,\t"objects" : { "b\\\\" : { "hash" : 3 } , "%s" : { "size" : %d , "k" : [[{"hash":1}]], "hash" : "%s" , "z":-1.5e3 } } } ' % (want, S, H),
            '{"objects":7,%s' % one[1:]]
    entry = lambda text: '{"objects":{"%s":%s}}' % (want, text)
    bad = ["[%s]" % one, '{"objects":[{%s}]}' % e, '{"x":%s}' % one, entry('"%s"' % H), entry('["hash","%s","size",%d]' % (H, S)),
           entry("null"), entry('{"hash":1234567890123456789012345678901234567890,"size":%d}' % S), entry('{"hash":["%s"],"size":%d}' % (H, S)),
           entry('{"hash":"%s","size":"%d"}' % (H, S)), entry('{"hash":"%s"}' % H), entry('{"size":%d}' % S), entry("{}"),
           entry('{"hash":"%s","size":%d}' % (H[:39], S)), entry('{"hash":"%s0","size":%d}' % (H, S)), entry('{"hash":"%sg","size":%d}' % (H[:39], S)),
           entry('{"hash":"%s:","size":%d}' % (H[:39], S)), entry('{"hash":"","size":%d}' % S), entry('{"hash":"../../../../../../../../../../../etc/passwd","size":%d}' % S),
           entry('{"hash":"%s","size":-%d}' % (H, S)), entry('{"hash":"%s","size":%d.0}' % (H, S)), entry('{"hash":"%s","size":0}' % H),
           entry('{"hash":"%s","size":9999999}' % H), entry('{"hash":"%s","size":18446744073709551616}' % H),
           H, "{" + one + "}", one.replace('":{"mine', '" {"mine'), '{"a":],' + one[1:], '{"a:1,\\"objects\\":{}', '{"a\\', "", "{", '{"', "[" * 9000]
    for i, t in enumerate(good):
        check(found(t) is True, "index", i)
    for i, t in enumerate(bad):
        check(found(t) == 0, "bad index", i)
    end = one.index("}") + 1
    for n in range(len(one) + 1):
        check(bool(found(one[:n])) == (n >= end), "index cut off", n)
    rnd = random.Random(1)
    for _ in range(3000):                           # must only not crash
        t = bytearray(good[1].encode())
        for _ in range(rnd.randrange(1, 5)):
            t[rnd.randrange(len(t))] = rnd.choice(b'{}[]",:\\ \x00\xff0a')
        found(bytes(t))


def wav(path):
    b = open(path, "rb").read()
    at = 12
    while b[at:at + 4] != b"data":
        if b[at:at + 4] == b"fmt ":
            ch, rate = struct.unpack_from("<HI", b, at + 10)
        at += 8 + struct.unpack_from("<I", b, at + 4)[0]
    n = struct.unpack_from("<I", b, at + 4)[0]
    return ch, rate, array("h", b[at + 8:at + 8 + n])


SAMPLES = ["dig/stone1", "dig/gravel2", "random/glass3", "liquid/splash", "damage/hit3", "mob/pig/say1", "mob/sheep/say2", "random/click_stereo",
           "ambient/cave/cave1", "ambient/underwater/underwater_ambience", "ambient/nether/crimson_forest/mood1"]


def test_sounds(folder):
    lib = build("sounds", ["src/sounds.s"])
    index_tests(lib)
    if not os.path.exists(os.path.join(folder, "assets/indexes/36.json")):
        print("SKIP: no Minecraft install with asset index 36")
        return
    objc = pool()
    p = objc.objc_autoreleasePoolPush()
    files = Files(folder)
    rnd = random.Random(3)
    dec = Decoder(lib, folder)
    rates = set()
    out = f"build/t_sounds/{os.getpid()}.wav"
    for name in SAMPLES:
        sha, size = files.sound(name)
        check(dec.open(sha, size) == 1, "opens", name)
        whole, end = dec.all(lambda: 1 << 20)
        n = len(whole) // dec.ch
        check(end == 0 and 0 < n <= dec.frames and max(whole) > 100, "decodes", name, n, dec.frames)
        check(dec.read(100)[0] == 0, "stays at the end", name)
        for steps in (lambda: 2048, lambda: rnd.randrange(1, 5000)):
            check(lib.sounds_rewind(dec.ds) == 1, "rewinds", name)
            check(dec.all(steps)[0] == whole, "in pieces, from the start again", name)
        rates.add((dec.ch, dec.rate))
        check(subprocess.run(["afconvert", "-f", "WAVE", "-d", "LEI16", files.path(name), out]).returncode == 0, "afconvert")
        ch, rate, theirs = wav(out)
        os.remove(out)
        check((ch, rate) == (dec.ch, dec.rate), "format", name)
        k = min(len(theirs), len(whole))
        check(abs(len(theirs) - len(whole)) <= 4096 * ch, "length", name, len(theirs), len(whole))
        close(theirs[:k], whole[:k], 1, "as from afconvert " + name)
        lib.sounds_close(dec.ds)
        lib.sounds_close(dec.ds)
    check(len(rates) >= 3, "formats", rates)
    # Refused: another hash or size, no folder, folders and pipes in its place
    sha, size = files.sound("dig/wood1")
    check(dec.open(bytes(20), size) == 0 and dec.open(sha, size + 1) == 0 and dec.open(sha, size, b"/nowhere") == 0, "refused")
    check(dec.open(sha, size, b"x" * 1000) == 0, "long folder")
    fake = "build/t_sounds/fake"
    shutil.rmtree(fake, ignore_errors=True)
    data = open(files.path("dig/wood1"), "rb").read()

    def put(sha, data=None):
        h = sha.hex()
        at = f"{fake}/assets/objects/{h[:2]}"
        os.makedirs(at, exist_ok=True)
        if data is not None:
            open(f"{at}/{h}", "wb").write(data)
        return f"{at}/{h}"
    try:
        at = put(sha, data[:-1] + b"?")
        check(dec.open(sha, size, fake.encode()) == 0, "wrong bytes")
        os.remove(at)
        os.mkdir(at)
        check(dec.open(sha, size, fake.encode()) == 0, "a folder")
        os.rmdir(at)
        os.mkfifo(at)
        check(dec.open(sha, size, fake.encode()) == 0, "a pipe")
        os.remove(at)
        opened = 0
        for i in range(400):                        # damaged, with the right hash: anything but a crash
            t = bytearray(data)
            if i < 100:
                t = t[:1 + i * len(t) // 100]
            else:
                for _ in range(rnd.randrange(1, 20)):
                    t[rnd.randrange(4 if i < 300 else 0, len(t) if i % 2 else 200)] = rnd.randrange(256)
            h = hashlib.sha1(t).digest()
            at = put(h, t)
            if dec.open(h, len(t), fake.encode()):
                opened += 1
                got, end = dec.all(lambda: 4000)
                check(len(got) <= 4 * max(dec.frames, 0) * dec.ch + 200000, "damaged: endless", i)
                lib.sounds_close(dec.ds)
            os.remove(at)
        for junk in (b"", b"OggS", b"OggS" + bytes(100), b"RIFF" + bytes(4000), bytes(5000)):
            h = hashlib.sha1(junk).digest()
            at = put(h, junk)
            check(dec.open(h, len(junk), fake.encode()) == 0, "junk", junk[:4])
        fds = len(os.listdir("/dev/fd"))
        for _ in range(20):
            dec.open(sha, size)
            lib.sounds_close(dec.ds)
            dec.open(bytes(20), size)
        check(len(os.listdir("/dev/fd")) == fds, "files left open")
    finally:
        shutil.rmtree(fake, ignore_errors=True)
    objc.objc_autoreleasePoolPop(p)
    print(f"files: {len(SAMPLES)} as from afconvert, {opened} of 400 damaged ones still open")


# ---------------------------------------------------------------- events

import importlib.util


def f32(x):
    return struct.unpack("<f", struct.pack("<f", x))[0]


def sets(path):
    """The .set lines of an assembly file that are numbers"""
    out = dict(K)
    for line in open(path):
        m = line.split(";")[0].strip()
        if m.startswith(".set "):
            name, value = m[5:].split(",", 1)
            try:
                out[name.strip()] = eval(value.replace("/", "//"), {}, out)
            except (NameError, SyntaxError):
                pass
    return out


def build_events():
    stub = "build/t_soundev/lib/nodir.s"
    os.makedirs(os.path.dirname(stub), exist_ok=True)
    open(stub, "w").write('.include "macros.inc"\nFN _assets_dir\n mov x0, #0\n ret\n')
    build("soundev", [stub, "test/stub_level.s", *("src/%s.s" % x for x in "audio sounds soundev pack rng json jobs rt".split())])


class Game:
    """soundev.s with the mixer and the real sounds"""

    def __init__(self, folder):
        lib = self.lib = C.CDLL(os.path.abspath("build/t_soundev/lib/soundev.dylib"))
        self.S = S = sets("src/soundev.s")
        for name in "se_handle se_stream se_file se_music se_ambience se_attributes json_file pack_str pack_sec reg_name".split():
            getattr(lib, name).restype = ptr
        lib.audio_init_offline()
        assert lib.pack_open(b"build/pack/26.4.1.pack") == 0
        self.before = footprint()
        self.events = lib.se_init_dir(folder.encode())
        self.m = Mixer(lib)
        self.under = u32.in_dll(lib, "audio_underruns")
        self.eye = (C.c_double * 3)(0, 0, 0)
        self.LIGHT = C.CFUNCTYPE(C.c_int, ptr, i32, i32, i32)
        self.light = self.LIGHT(lambda lvl, x, y, z: 0xF0)
        self.stats = lambda name: u32.from_address(C.addressof(C.c_char.in_dll(lib, "se_stats")) + S[name]).value
        self.names = {}
        size = C.c_uint64()
        lib.pack_sec.argtypes = [u32, ptr]
        self.biome_base = lib.pack_sec(PARITY["SEC_BIOMES"], C.addressof(size))
        self.nbiomes = size.value // 64

    def event(self, name):
        if name is None:
            return -1
        name = name if ":" in name else "minecraft:" + name
        n = C.c_int32(self.lib.snd_find(name.encode())).value
        self.names[n] = name
        return n

    def last(self):
        b = C.string_at(C.addressof(C.c_char.in_dll(self.lib, "se_last")), 48)
        event, cat, flags, count, vol, pitch, x, y, z = struct.unpack("<4I2f3d", b)
        return dict(event=event, cat=cat, flags=flags, count=count, vol=vol, pitch=pitch, pos=(x, y, z))

    def start(self, name, cat=-1, pos=(0, 0, 0), vol=1.0, pitch=1.0, flags=0):
        return self.lib.se_start(u32(self.event(name)), i32(cat), u32(flags), d(pos[0]), d(pos[1]), d(pos[2]), f(vol), f(pitch))

    def play(self, name, cat=-1, pos=(0, 0, 0), vol=1.0, pitch=1.0):
        return self.lib.se_play(u32(self.event(name)), i32(cat), d(pos[0]), d(pos[1]), d(pos[2]), f(vol), f(pitch))

    def playing(self, h):
        return self.lib.se_playing(u32(h))

    def listen(self):
        self.lib.se_listener(self.eye, f(0), f(0))

    def settle(self, seconds=5):
        end = time.time() + seconds
        while True:
            self.listen()
            if not self.lib.se_busy():
                return
            if time.time() > end:
                check(False, "the loader answers")
                return
            time.sleep(.0005)

    def ent(self, kind, id, flags=0, pos=(0, 0, 0), speed=0.0):
        self.lib.se_ent(u32(K[kind]), i32(id), u32(flags), d(pos[0]), d(pos[1]), d(pos[2]), f(speed))

    def tick(self, flags=1, pos=(0, 0, 0), eye=None, speed2=0.0, dim=0, biome=-1, bubble=0):
        t = struct.pack("<3ddd2Q2IiI", *pos, pos[1] + 1.62 if eye is None else eye, speed2, C.cast(self.light, ptr).value or 0, 0, flags,
                        dim, biome, bubble)
        self.lib.se_tick(t)

    def handles(self):
        """What is steered now: {(event, id): (state, volume, pitch, position, flags, handle)}"""
        S, out = self.S, {}
        for i in range(1, K["NUM_CTLS"]):
            b = C.string_at(self.lib.se_handle(u32(i)), S["HN_SIZE"])
            handle, state, event, id = struct.unpack_from("<2IIi", b, S["HN_HANDLE"])
            if state in (S["HS_WAIT"], S["HS_PLAY"]):
                vol, pitch = struct.unpack_from("<2f", b, S["HN_VOL"])
                key = (event, id)
                check(key not in out or id == 0, "twice", key)
                out[key] = dict(state=state, vol=vol, pitch=pitch, pos=struct.unpack_from("<3f", b, K["AV_POS"]), max=struct.unpack_from("<f", b, K["AV_MAX"])[0],
                                flags=struct.unpack_from("<I", b, K["AV_FLAGS"])[0], cat=struct.unpack_from("<I", b, K["AV_CAT"])[0], handle=handle,
                                av=struct.unpack_from("<2f", b, K["AV_VOL"]))
        return out

    def streams(self):
        out = []
        for i in range(K["STREAM_VOICES"]):
            state, game, file, loop, handle = struct.unpack("<5I", C.string_at(self.lib.se_stream(u32(i)), 20))
            if state or game:
                out.append(dict(state=state, game=game, file=file, loop=loop, handle=handle,
                                pcm=C.c_uint64.from_address(self.lib.se_stream(u32(i)) + self.S["SM_PCM"]).value))
        return out

    def file(self, n):
        b = C.string_at(self.lib.se_file(u32(n)), 24)
        return b[:20], struct.unpack_from("<I", b, 20)[0]

    def json(self, name):
        n = C.c_uint64()
        p = self.lib.json_file(name.encode(), C.byref(n))
        return json.loads(C.string_at(p, n.value)) if p else None

    def biome(self, i):
        return C.string_at(self.lib.pack_str(u32(u32.from_address(self.biome_base + 64 * i + PARITY["BI_NAME"]).value))).decode()

    def stop_all(self):
        self.lib.se_stop_all()
        self.m.mix(8192)
        self.settle()
        self.m.mix(64)
        check(self.lib.audio_voices_used() == 0 and not self.streams() and not self.handles(), "all stopped",
              self.lib.audio_voices_used(), self.streams())


def footprint():
    """What the system counts as this process's memory, in bytes"""
    b = C.create_string_buffer(512)
    C.CDLL(None).proc_pid_rusage(os.getpid(), 4, b)
    return struct.unpack_from("<Q", b, 72)[0]


PARITY = {}


def test_soundev(folder, part=None):
    for line in open("src/inc/parity.inc"):
        if line.startswith((".set SEC_BIOMES", ".set BI_NAME")):
            PARITY[line[5:].split(",")[0]] = int(line.split(",")[1].split(";")[0])
    spec = importlib.util.spec_from_file_location("ref", "test/soundev_ref.py")
    global ref
    ref = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(ref)
    parts = dict(attributes=[attribute_tests, rain_tests, pause_tests, song_tests], steps=[music_steps], files0=[lambda g: stream_files(g, 0)],
                 files1=[lambda g: stream_files(g, 1)], files2=[lambda g: stream_files(g, 2)], life=[stream_life, entity_tests], clock=[real_time], ambience=[ambience_trace],
                 music=[music_tests], memory=[memory_tests])
    if part is None:            # all at once, each in its own process: they mostly wait for the loader
        build_events()
        runs = [(p, subprocess.Popen([sys.executable, "-I", os.path.abspath(__file__), "soundev", folder, p], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True))
                for p in parts]
        for p, run in runs:
            text = run.communicate()[0]
            print("".join(x + "\n" for x in text.splitlines() if not x.endswith(" 0 failures")), end="")
            check(run.returncode == 0, "part", p, run.returncode)
        return
    objc = pool()
    objc.objc_autoreleasePoolPush()
    g = Game(folder)
    check(g.events == 2042, "events", g.events)
    for t in parts[part]:
        t(g)
        g.stop_all()
    check(g.stats("SS_FAILED") == 0, "no file fails", g.stats("SS_FAILED"))
    g.lib.se_shutdown()


def attributes_of(g, dim, biome):
    """What the JSON files say: a biome's attribute replaces its dimension's"""
    out = {}
    for name in ("dimension_type/" + ("overworld", "the_nether", "the_end")[dim], biome is not None and "worldgen/biome/" + biome.split(":")[1]):
        if name:
            out.update({k: v for k, v in g.json(name).get("attributes", {}).items() if ":audio/" in k})
    return out


def attribute_tests(g):
    S, seen = g.S, set()
    for biome in range(-1, g.nbiomes):
        for dim in range(3):
            g.tick(1 | K["TKF_LOADING"], dim=dim, biome=biome)
            b = C.string_at(g.lib.se_attributes(), S["BA_SIZE"])
            want = attributes_of(g, dim, g.biome(biome) if biome >= 0 else None)
            music = want.get("minecraft:audio/background_music", {})
            for i, kind in enumerate(("default", "creative", "underwater")):
                m = music.get(kind)
                got = struct.unpack_from("<iiiI", b, i * 16)
                exp = (g.event(m["sound"]), m["min_delay"], m["max_delay"], int(m.get("replace_current_music", False))) if m else (-1,)
                check(got[:len(exp)] == exp, "music of", biome, dim, kind, got, exp)
                seen.add(exp[0])
            check(struct.unpack_from("<f", b, S["BA_VOLUME"])[0] == want.get("minecraft:audio/music_volume", 1), "music volume", biome)
            a = want.get("minecraft:audio/ambient_sounds", {})
            mood = a.get("mood")
            got = struct.unpack_from("<iiiiI", b, S["BA_LOOP"])
            check(got[0] == g.event(a.get("loop")), "loop", biome)
            check(got[1] == (g.event(mood["sound"]) if mood else -1), "mood", biome)
            if mood:
                check(got[2:4] == (mood["tick_delay"], mood["block_search_extent"]) and struct.unpack_from("<d", b, S["BA_OFFSET"])[0] == mood["offset"], "mood", biome)
            adds = a.get("additions", [])
            adds = adds if isinstance(adds, list) else [adds]
            check(got[4] == len(adds), "additions", biome)
            for i, x in enumerate(adds):
                check(struct.unpack_from("<di", b, S["BA_ADD"] + 16 * i) == (x["tick_chance"], g.event(x["sound"])), "addition", biome)
    check(g.nbiomes >= 60 and len(seen) > 15, "biomes", g.nbiomes, len(seen))
    print(f"attributes: {g.nbiomes} biomes in 3 dimensions, {len(seen) - 1} pieces of music")


def music_steps(g):
    """The manager's state after every tick against music.rs, with made-up music and tracks that end at random"""
    lib, S = g.lib, g.S
    rnd = random.Random(8)
    lib.se_music_step.argtypes = [ptr, ptr, f, u32, u32]
    mm = C.create_string_buffer(S["MM_SIZE"])
    lib.lr_seed(mm, C.c_uint64(77))
    struct.pack_into("<ifiI", mm, 32, 100, 1.0, -1, 0)
    r = ref.Lr(77)
    delay, gain, current, active = 100, 1.0, None, False
    pieces = [(3, 20, 600, 1), (4, 0, 0, 1), (5, 12000, 24000, 0), (6, 6000, 24000, 1), (7, 30000, 90000, 0), (8, 1, 3, 0), (9, 5, 5, 1), None]
    between = lambda a, b: a if a >= b else r.bound(b - a + 1) + a
    song = lambda m: between(min(m[1], 24000), min(m[2], 24000)) if m else 24000
    m, volume, loading, starts, stops = pieces[0], 1.0, 0, 0, 0
    for tick in range(150000):
        if rnd.random() < .004:
            m = rnd.choice(pieces)
        if rnd.random() < .003:
            volume = f32(rnd.choice((1, 1, 0, .5, rnd.random())))
        if rnd.random() < .01:
            loading = rnd.random() < .2
        if current is not None and rnd.random() < .002:
            active = False
        if rnd.random() < .01 and delay > 50:       # do not wait for 20 minutes each time
            delay = 40
            i32.from_buffer(mm, 32).value = 40
        do = lib.se_music_step(mm, C.create_string_buffer(struct.pack("<iiiI", *m)) if m else None, volume, loading, int(active))
        want = 0
        while True:
            if current is not None and gain != volume:
                if gain < volume:
                    gain = min(f32(gain + max(f32(5e-4), min(f32(.005), gain))), volume)
                else:
                    gain = f32(f32(f32(.03) * volume) + f32(f32(.97) * gain))
                    if abs(f32(gain - volume)) < f32(1e-4) or gain < volume:
                        gain = volume
                gain = max(0.0, min(1.0, gain))
                if gain <= f32(1e-4):
                    want, current, active, delay = 1, None, False, song(m) + 100
                    break
                want |= 4
            if m is None:
                delay = max(delay, 100)
                break
            if current is not None:
                if m[3] and current != m[0]:
                    want, active, delay = want | 1, False, between(0, m[1] // 2)
                if not active:
                    current, delay = None, min(delay, song(m))
            delay = min(delay, m[2])
            if current is None and not loading:
                delay -= 1
                if delay <= 0:
                    want, current, active, delay = want | 2, m[0], True, 0x7fffffff
            break
        got = struct.unpack_from("<ifi", mm, 32)
        exp = (delay, gain, -1 if current is None else current)
        if got != exp or do != want:
            check(False, "music manager", tick, got, exp, do, want)
            break
        starts += do >> 1 & 1
        stops += do & 1
    check(starts > 300 and stops > 100, "enough happens", starts, stops)
    print(f"music manager: 150000 ticks as music.rs, {starts} starts, {stops} stops")


def word(p, at):
    return u32.from_address(p + K[at])


def pull(g, pcm, n, limit=90):
    """Mixes n frames, not faster than the loader fills the ring of the stream `pcm`"""
    out, end = [], time.time() + limit
    while len(out) < 2 * n and time.time() < end:
        k = min(1024, n - len(out) // 2)
        if word(pcm, "PC_EOF").value or (word(pcm, "PC_WROTE").value - word(pcm, "PC_READ").value) & 0xffffffff > 2 * k + 8:
            out += g.m.mix(k)
        else:
            time.sleep(.002)
    return out


def open_stream(g, name, **how):
    h = g.start(name, **how)
    check(h != 0, "starts", name)
    g.settle()
    s = [x for x in g.streams() if x["handle"] == h]
    check(len(s) == 1 and s[0]["state"] == 2 and s[0]["game"] == 2, "a stream", name, s)
    return h, s[0]


def stream_files(g, third):
    """What is heard of a stream is the file, all of it, also over its end when it loops"""
    dec = Decoder(g.lib, folder_of(g))
    rates = set()
    for name, loop, cat, seconds in [x for i, x in enumerate([("music.menu", 0, "CAT_MUSIC", 20), ("music_disc.11", 0, "CAT_RECORDS", 0), ("ambient.crimson_forest.loop", 1, "CAT_AMBIENT", 0),
                                     ("ambient.underwater.loop", 1, "CAT_AMBIENT", 0), ("music.game", 0, "CAT_MUSIC", 10), ("item.elytra.flying", 1, "CAT_PLAYERS", 0)]) if i % 3 == third]:
        h = g.start(name, K[cat], flags=K["SEF_RELATIVE"] | loop * K["SEF_LOOP"])
        g.settle()
        s = [x for x in g.streams() if x["handle"] == h]
        if not s:
            check(g.playing(h), "plays", name)
            g.stop_all()
            continue
        s = s[0]
        check(dec.open(*g.file(s["file"])) == 1, "opens")
        whole, _ = dec.all(lambda: 65536)
        n = len(whole) // dec.ch
        want = array("h", whole)
        if loop:
            want += whole[:60000 * dec.ch]
        frames = min(len(want) // dec.ch - 1, int(seconds * dec.rate) or 1 << 40)
        rates.add((dec.ch, dec.rate, loop))
        vol = [x for x in g.handles().values() if x["handle"] == h][0]["av"][0]
        step = int(dec.rate / 44100 * 2 ** 32)
        length = (frames << 32) // step - 2
        before = g.under.value
        got = pull(g, s["pcm"], length)
        check(g.under.value == before and len(got) == 2 * length, "no underrun", name)
        g1 = vol if dec.ch == 2 else None
        exp = []
        for i in range(0, length, 1 if length < 300000 else 7):
            q = step * i
            k, fr = q >> 32, (q & 0xffffffff) / 2 ** 32
            a, b = want[k * dec.ch], want[(k + 1) * dec.ch]
            exp.append(a + (b - a) * fr)
        left = got[::2][::1 if length < 300000 else 7]
        if g1 is None:
            g1 = sum(x * y for x, y in zip(left, exp)) / sum(y * y for y in exp)
            check(.45 * vol < g1 < .6 * vol, "gain", name, g1)
        close(left, [round(x * g1) for x in exp], 2, "stream = file " + name)
        if not loop and not seconds:
            g.m.mix(4096)
            g.settle()
            check(not g.playing(h) and not g.streams(), "ends with the file", name)
        g.lib.sounds_close(dec.ds)
        g.stop_all()
    check(len(rates) >= 1, "formats", rates)
    print("streams equal their files:", sorted(rates))


def folder_of(g):
    return sys.argv[2]


def real_time(g):
    """12 s of mixing by the clock, as the device asks for it, while streams and hundreds of other files load"""
    lib = g.lib
    slow = {}
    for name, pitch in (("ambient.underwater.loop", 2.0), ("ambient.crimson_forest.loop", 2.0), ("music.menu", 1.0), ("music_disc.cat", 1.0), ("music.game", 2.0)):
        h, s = open_stream(g, name, pitch=pitch, flags=3)
        slow[name] = s["pcm"]
    g.m.mix(512)
    before, low, late, blocks = g.under.value, 1 << 30, 0, 0
    loaded, began = g.stats("SS_LOADED"), time.perf_counter()
    rnd = random.Random(3)
    stop = []

    def device():
        nonlocal low, late, blocks
        out = (C.c_int16 * 1024)()
        while not stop:
            due = began + blocks * 512 / 44100
            now = time.perf_counter()
            if now < due:
                time.sleep(due - now)
            late = max(late, now - due)
            lib.audio_mix(out, u32(512))
            blocks += 1
            low = min(low, *((word(p, "PC_WROTE").value - word(p, "PC_READ").value) & 0xffffffff for p in slow.values()))
    t = threading.Thread(target=device)
    t.start()
    extra = 0
    while time.perf_counter() - began < 4:      # nothing else wakes the loader
        g.listen()
        time.sleep(.016)
    quiet, low = low, 1 << 30
    while time.perf_counter() - began < 12:
        for _ in range(20):
            lib.se_play(u32(rnd.randrange(2042)), i32(-1), d(1), d(0), d(0), f(.1), f(1))
        if rnd.random() < .05:
            lib.se_stop(u32(extra))
            extra = g.start("music.creative", flags=1)
        g.listen()
        time.sleep(.016)
    stop.append(1)
    t.join()
    loaded = g.stats("SS_LOADED") - loaded
    check(g.under.value == before, "underruns", g.under.value - before, "lowest ring", low)
    check(loaded > 200 and blocks > 1000, "load", loaded, blocks)
    print(f"real time: 5 loops for 12 s beside {loaded} files and new streams: {g.under.value - before} underruns, never less than {quiet} (alone) and {low} (under load) of 16384 frames ahead, clock late by {late * 1000:.0f} ms at most")


def stream_life(g):
    lib = g.lib
    # Stopped while it is being opened
    for i in range(20):
        h = g.start("music.game", K["CAT_MUSIC"], flags=1)
        check(g.playing(h) == 1, "waits")
        if i % 3:
            time.sleep(i * .001)
        if i % 2:
            g.listen()
        lib.se_stop(u32(h))
        check(g.playing(h) == 0, "stopped while opening")
        g.m.mix(2048)
        g.settle()
        g.m.mix(16)
        check(not g.streams() and lib.audio_voices_used() == 0, "nothing left of it", i, g.streams())
    # 8 at most
    hs = [g.start("music.game", K["CAT_MUSIC"], flags=1) for _ in range(10)]
    check([bool(h) for h in hs] == [True] * 8 + [False] * 2, "8 streams", hs)
    g.settle()
    check(sum(x["game"] == 2 for x in g.streams()) == 8, "all 8 run")
    g.stop_all()
    # Without a handle, as from the server
    check(g.play("music_disc.cat", K["CAT_RECORDS"], vol=4) == 1, "a streamed event by _se_play")
    g.settle()
    check(any(g.m.mix(1024) and max(g.m.mix(2048)) > 0 for _ in range(40)), "is heard")
    g.stop_all()
    # Slots used over and over while another thread mixes
    stop = []

    def mixer():
        out = (C.c_int16 * 1024)()
        while not stop:
            lib.audio_mix(out, u32(512))
            time.sleep(.0002)
    t = threading.Thread(target=mixer)
    t.start()
    rnd = random.Random(4)
    names = ["music.game", "music.menu", "ambient.crimson_forest.loop", "ambient.underwater.loop", "music_disc.13", "entity.pig.ambient", "entity.bee.loop"]
    live, starts, end = [], 0, time.time() + 6
    while time.time() < end:
        name = rnd.choice(names)
        h = g.start(name, pos=(rnd.uniform(-9, 9), 0, 0), vol=rnd.random(), pitch=rnd.uniform(.5, 2), flags=rnd.choice((0, 1, 2, 3)))
        if h:
            live.append(h)
            starts += 1
        for h in list(live):
            x = rnd.random()
            if x < .3:
                lib.se_stop(u32(h))
                live.remove(h)
            elif x < .5:
                lib.se_set(u32(h), f(rnd.random()), f(rnd.uniform(0, 3)))
            elif x < .7:
                lib.se_move(u32(h), d(rnd.uniform(-30, 30)), d(0), d(0))
            elif x < .8:
                lib.se_fade(u32(h), f(rnd.random()), u32(rnd.randrange(30)))
        g.tick(0)
        g.listen()
        if rnd.random() < .02:
            lib.se_stop_all()
            live = []
        time.sleep(.001)
    stop.append(1)
    t.join()
    g.stop_all()
    check(starts > 1000, "many starts", starts)
    print(f"handles and streams under load: {starts} starts")


def entity_tests(g):
    QUIET = 1 | K["TKF_LOADING"]        # or music begins some time
    close_f = lambda a, b: abs(a - b) < 1e-5
    clamp = lambda x, a, b: max(a, min(b, x))
    rnd = random.Random(2)
    ids = iter(range(100, 100000))

    def one(kind, skf, speed, **t):
        """The loops an entity has after two ticks: {event name: (volume, pitch)}"""
        id = next(ids)
        for _ in range(2):
            g.ent(kind, id, skf, (3, 1, 2), speed)
            g.tick(**{"flags": QUIET, **t})
        return {g.names[k[0]]: v for k, v in g.handles().items() if k[1] == id}
    for n in "entity.minecart.riding entity.minecart.inside entity.minecart.inside.underwater entity.bee.loop entity.bee.loop_aggressive entity.guardian.attack entity.sniffer.digging entity.happy_ghast.riding entity.nautilus.riding item.elytra.flying".split():
        check(g.event(n) >= 0, "exists", n)
    for speed in [0, .005, .00999, .01, .2, .5, .7, 1, 3, float("nan")] + [rnd.random() * 1.6 for _ in range(10)]:
        s = f32(speed)
        moves = s >= f32(.01)
        want = {"entity.minecart.riding": (clamp(s, 0, .5) * .7, 1)} if moves else {}
        got = one("SK_CART", 0, speed)
        cases = [(got, want, "cart")]
        for wet in (0, 2):
            w = dict(want)
            if moves:
                w["entity.minecart.inside" + (".underwater" if wet else "")] = (.75 if s > 1 else s * .75, 1)
            cases.append((one("SK_CART", K["SKF_RIDDEN"], speed, flags=QUIET | wet), w, "ridden cart"))
        for baby in (0, K["SKF_BABY"]):
            for angry in (0, K["SKF_ANGRY"]):
                lo, hi = (1.1, 1.5) if baby else (.7, 1.1)
                w = {"entity.bee.loop" + ("_aggressive" if angry else ""): (clamp(s, 0, .5) * 1.2, lo + clamp(s, lo, hi) * (hi - lo))} if moves else {}
                cases.append((one("SK_BEE", baby | angry, speed), w, "bee"))
        for kind, wet in (("SK_GHAST", 0), ("SK_NAUTILUS", 1)):
            for eyes in (0, 1):
                w = {("entity.nautilus.riding" if wet else "entity.happy_ghast.riding"): (5 * clamp(s, 0, 1), 1)} if moves and wet == eyes else {}
                cases.append((one(kind, eyes * K["SKF_UNDERWATER"], speed), w, kind))
        if s == s:
            cases.append((one("SK_GUARDIAN", 0, min(speed, 1)), {"entity.guardian.attack": (min(s, 1) ** 2, .7 + .5 * min(s, 1))} if s else {}, "guardian"))
        for got, want, what in cases:
            got = {k.split(":")[1]: v for k, v in got.items()}
            check(set(got) == set(want) and all(close_f(got[k]["vol"], v[0]) and close_f(got[k]["pitch"], v[1]) for k, v in want.items()), what, speed, got, want)
            for k, v in got.items():
                flat = k.split(".")[1] in ("guardian", "happy_ghast", "nautilus") or "inside" in k
                check((v["max"] < 0) == flat and v["cat"] == (K["CAT_HOSTILE"] if "guardian" in k else K["CAT_NEUTRAL"]) and v["pos"] == (3, 1, 2), "how", k, v)
    g.tick(QUIET)
    check(not g.handles(), "gone with the entity")
    # Moves with it, changes its loop when angry, ends a second after it stops, and is not even begun far away
    g.ent("SK_BEE", 1, 0, (1, 2, 3), .3)
    g.tick(QUIET)
    g.ent("SK_BEE", 1, 0, (2, 2, 3), .3)
    g.tick(QUIET)
    check([v["pos"] for v in g.handles().values()] == [(2, 2, 3)], "follows")
    g.ent("SK_BEE", 1, K["SKF_ANGRY"], (2, 2, 3), .3)
    g.tick(QUIET)
    check([g.names[k[0]] for k in g.handles()] == ["minecraft:entity.bee.loop_aggressive"], "angry")
    for i in range(30):
        g.ent("SK_BEE", 1, K["SKF_ANGRY"], (2, 2, 3), 0)
        g.tick(QUIET)
        check(bool(g.handles()) == (i < 20), "at rest", i)
    for id, (x, there) in enumerate(((23, 1), (25, 0), (1000, 0))):
        g.ent("SK_BEE", 20 + id, 0, (x, 0, 0), .3)
        g.tick(QUIET)
        check(len(g.handles()) == there, "far away", x)
    g.tick(QUIET)
    g.lib.se_volume(K["CAT_NEUTRAL"], f(0))
    g.ent("SK_BEE", 2, 0, (1, 0, 0), .3)
    g.tick(QUIET)
    check(not g.handles(), "muted")
    g.lib.se_volume(K["CAT_NEUTRAL"], f(1))
    # The sniffer's sound plays once for each time it digs
    count = g.last()["count"]
    for i in range(40):
        g.ent("SK_SNIFFER", 3, 0, (1, 0, i / 40), 0)
        g.tick(QUIET)
        g.settle()
        g.m.mix(44100)
    check(g.last()["count"] == count + 1, "sniffer once", g.last()["count"] - count)
    g.tick(QUIET)
    g.m.mix(4096)
    g.ent("SK_SNIFFER", 3, 0, (1, 0, 0), 0)
    g.tick(QUIET)
    check(g.last()["count"] == count + 2, "and again")
    g.tick(QUIET)
    g.m.mix(4096)
    # 200 carts: as many as there are handles, no more, nothing breaks
    for _ in range(3):
        for i in range(200):
            g.ent("SK_CART", 1000 + i, 0, (i % 14, 0, 0), .4)
        g.tick(QUIET)
    check(len(g.handles()) == K["NUM_CTLS"] - 1, "200 carts", len(g.handles()))
    g.stop_all()

    # Elytra: every tick against sound_engine.rs
    time_, glided, bad = None, False, 0
    for i in range(3000):
        if i % 100 == 0:
            glide = rnd.random() < .7
        if rnd.random() < .02:
            glide = not glide
        speed2 = rnd.choice((0, 1e-9, .3, 2, 3.5, 9)) if i % 7 == 0 or i == 0 else speed2
        g.tick(QUIET | glide * K["TKF_GLIDING"], pos=(i, 70, 1), speed2=speed2)
        if glide and not glided and time_ is None:
            time_ = 0
        glided = glide
        want = None
        if time_ is not None:
            time_ += 1
            if time_ > 20 and not glide:
                time_ = None
            else:
                vol = clamp(f32(speed2) / 4, 0, 1) if speed2 >= 1e-7 else 0
                vol = 0 if time_ < 20 else vol * (time_ - 20) / 20 if time_ < 40 else vol
                want = (vol, 1 + (vol - .8) if vol > .8 else 1)
        got = [v for k, v in g.handles().items() if k == (g.event("item.elytra.flying"), -1)]
        if want and want[0] > 0:
            ok = len(got) == 1 and close_f(got[0]["vol"], want[0]) and close_f(got[0]["pitch"], want[1]) and got[0]["pos"] == (i, 70, 1)
        else:
            ok = not got or time_ is not None and got[0]["vol"] == 0
        bad += not ok
        if bad == 1 and not ok:
            print(i, want, got, time_)
        g.lib.se_listener((C.c_double * 3)(i, 70, 1), f(0), f(0))
    check(bad == 0, "elytra", bad)
    g.listen()


def ambience_trace(g):
    """The ambience of 60000 ticks in changing places against the rules of ambience.rs, worked out here"""
    lib, S = g.lib, g.S
    names = {g.biome(i).split(":")[1]: i for i in range(g.nbiomes)}
    places = [(0, names["plains"]), (1, names["crimson_forest"]), (1, names["warped_forest"]), (1, names["soul_sand_valley"]), (0, names["ocean"]),
              (1, names["basalt_deltas"]), (2, names["the_end"]), (1, names["nether_wastes"]), (1, -1)]
    lib.se_seed(C.c_uint64(4242))
    r = ref.Lr(4242)
    rnd = random.Random(6)
    lit = {}

    @g.LIGHT
    def light(lvl, x, y, z):
        lit["at"] = (x, y, z)
        return lit["value"]
    keep, g.light = g.light, light
    amb = lib.se_ambience()
    for k in ("crimson_forest", "warped_forest", "soul_sand_valley", "basalt_deltas", "nether_wastes", "underwater"):
        g.event("ambient.%s.loop" % k)
    old_wet, delay, wet_fade, column, first = False, 0, None, False, True
    loops, previous, mood = {}, None, 0.0
    counts = {}
    AMB, PLA = K["CAT_AMBIENT"], K["CAT_PLAYERS"]
    heard = lambda: g.last()
    wet = spectator = False
    bubble = 0
    level = 0
    for tick in range(60000):
        if tick % 150 == 0:
            g.m.mix(4096)
            g.settle()
            dim, biome = rnd.choice(places)
            a = attributes_of(g, dim, g.biome(biome) if biome >= 0 else None).get("minecraft:audio/ambient_sounds", {})
            level = rnd.choice((0, 0, 0, 1, 7, 0xF0, 0x35))
        if rnd.random() < .01:
            wet = not wet
        if rnd.random() < .003:
            spectator = not spectator
        if rnd.random() < .02:
            bubble = rnd.randrange(3)
        lit.clear()
        lit["value"] = level
        pos, eye = (rnd.uniform(-500, 500), rnd.uniform(-60, 200), rnd.uniform(-500, 500)), None
        eye = pos[1] + 1.62
        # What should be asked for, in order: (event, category, position or None, volume)
        want = []
        if not spectator and wet != old_wet:
            want.append(("ambient.underwater." + ("enter" if wet else "exit"), AMB, pos))
            if wet and wet_fade is None:
                wet_fade = 0
        old_wet = wet
        started = []
        if wet_fade is not None:
            wet_fade = min(wet_fade + (1 if wet else -2), 40)
            if wet_fade < 0:
                wet_fade = None
        delay -= 1
        if delay <= 0 and wet:
            x = f32(r.float())
            sub = "ultra_rare" if x < f32(1e-4) else "rare" if x < f32(.001) else "" if x < f32(.01) else None
            if sub is not None:
                delay = 0
                want.append(("ambient.underwater.loop.additions" + (sub and "." + sub), AMB, None))
        if bubble and not column and not first and not spectator:
            want.append(("block.bubble_column." + ("upwards_inside" if bubble == 1 else "whirlpool_inside"), PLA, pos))
        column, first = bool(bubble), False
        loop = a.get("loop")
        if loop != previous:
            previous = loop
            for k in loops:
                loops[k] = [min(loops[k][0], 40), -1]
            if loop:
                loops[loop] = [max(0, loops.get(loop, [0])[0]), 1]
        for k in list(loops):
            if loops[k][0] < 0:
                del loops[k]
            else:
                loops[k][0] += loops[k][1]
        adds = a.get("additions", [])
        for x in adds if isinstance(adds, list) else [adds]:
            if r.double() < x["tick_chance"]:
                want.append((x["sound"].split(":")[1], AMB, None))
        m = a.get("mood")
        if m:
            e = m["block_search_extent"]
            at = [math.floor(p + r.bound(2 * e + 1) - e) for p in (pos[0], eye, pos[2])]
            sky, block = level >> 4, level & 15
            mood = f32(mood - (f32(f32(sky / 15) * f32(.001)) if sky else f32((block - 1) / m["tick_delay"])))
            if mood >= 1:
                mood = 0.0
                v = [x + .5 - p for x, p in zip(at, (pos[0], eye, pos[2]))]
                n = math.sqrt(sum(x * x for x in v))
                want.append((m["sound"].split(":")[1], AMB, tuple(p + x / n * (n + m["offset"]) for p, x in zip((pos[0], eye, pos[2]), v))))
            else:
                mood = max(0.0, mood)
        lib.se_listener((C.c_double * 3)(pos[0], eye, pos[2]), f(0), f(0))
        before = heard()["count"]
        g.tick(1 | K["TKF_LOADING"] | wet * 2 | spectator * 8, pos=pos, eye=eye, dim=dim, biome=biome, bubble=bubble)
        h = g.handles() if tick % 5 == 0 or want else None
        got = heard()
        new = (got["count"] - before) & 0xffffffff
        ids = {g.names.get(k[0]): v for k, v in h.items()} if h is not None else None
        ok = new >= len(want)
        if want and new >= len(want):
            name, cat, p = want[-1]
            loop_last = got["flags"] & 2 and new > len(want)            # a loop that begins in the same tick comes after it
            ok = loop_last or got["event"] == g.event(name) and got["cat"] == cat and got["vol"] == 1 and (bool(got["flags"] & 1) if p is None else all(abs(x - y) < 1e-6 for x, y in zip(got["pos"], p)))
            for name, _, _ in want:
                counts[name] = counts.get(name, 0) + 1
        elif new > 0 and not want:
            ok = got["flags"] & 2 != 0                  # only loops begin otherwise
        gm = f32(f.from_address(amb + S["AM_MOOD"]).value)
        ok = ok and gm == mood and (m is None or lit["at"] == tuple(at))
        if ids is not None:
            for k in ("ambient.crimson_forest.loop", "ambient.warped_forest.loop", "ambient.soul_sand_valley.loop", "ambient.basalt_deltas.loop", "ambient.nether_wastes.loop", "ambient.underwater.loop"):
                g.event(k)
                fade = (wet_fade or 0) if "underwater" in k else loops.get("minecraft:" + k, [0])[0]
                vol = f32(max(0, min(fade, 40)) / 40)
                have = ids.get("minecraft:" + k)
                ok = ok and (have["vol"] if have else 0) == vol
        if not ok:
            check(False, "ambience", tick, want, got, new, gm, mood, loops, wet_fade, ids and {k: v["vol"] for k, v in ids.items()})
            break
        if want or tick % 150 > 145:        # the loader works in real time, these ticks do not
            g.m.mix(4096)
            g.settle()
        if tick % 20 == 0:
            g.m.mix(4096)
    check(len(counts) >= 12, "kinds", counts)
    g.light = keep
    print(f"ambience: 60000 ticks as ambience.rs, {sum(counts.values())} sounds of {len(counts)} kinds")


def music_tests(g):
    """Which music plays where"""
    S, lib = g.S, g.lib
    mm = lib.se_music()
    names = {g.biome(i).split(":")[1]: i for i in range(g.nbiomes)}
    lib.se_stop_all()

    def run(ticks, **how):
        for _ in range(ticks):
            g.m.mix(2205)
            g.tick(**how)
            if g.lib.se_busy():
                g.settle()
            if i32.from_address(mm + 40).value >= 0:
                return
    now = lambda: (lambda e, h: g.names.get(e, e) if e >= 0 and g.playing(h) else None)(i32.from_address(mm + 40).value, u32.from_address(mm + 44).value)
    quick = lambda: setattr(i32.from_address(mm + 32), "value", 3)
    for e in ("music.menu", "music.credits", "music.dragon", "music.game", "music.creative", "music.under_water", "music.end", "music.nether.crimson_forest", "music.nether.basalt_deltas"):
        g.event(e)
    quick()
    run(700, flags=0)
    check(now() == "minecraft:music.menu", "title screen", now())
    check(g.last()["cat"] == K["CAT_MUSIC"] and g.last()["flags"] & 1, "how")
    # A world: goes on until it is over, since the game's music replaces nothing
    g.tick(1, biome=names["plains"])
    check(now() == "minecraft:music.menu", "goes on in the world")
    lib.se_stop_all()
    check(now() is None, "stopped with the world")
    F = K
    cases = [("plains", 0, 1, "music.game"), ("plains", 0, 1 | F["TKF_CREATIVE"], "music.creative"), ("ocean", 0, 1 | F["TKF_UNDERWATER"], "music.under_water"),
             ("plains", 0, 1 | F["TKF_UNDERWATER"], "music.game"), ("crimson_forest", 1, 1, "music.nether.crimson_forest"),
             ("basalt_deltas", 1, 1 | F["TKF_CREATIVE"], "music.nether.basalt_deltas"), ("the_end", 2, 1, "music.end"),
             ("the_end", 2, 1 | F["TKF_BOSS"], "music.dragon"), ("plains", 0, 1 | F["TKF_BOSS"], "music.game"), ("plains", 0, 1 | F["TKF_CREDITS"], "music.credits")]
    for biome, dim, flags, want in cases:
        lib.se_stop_all()
        g.tick(flags, dim=dim, biome=names[biome])
        delay = i32.from_address(mm + 32).value
        check(now() or delay > 0, "waits first", want)
        quick()
        run(5, flags=flags, dim=dim, biome=names[biome])
        check(now() == "minecraft:" + want, "music", biome, dim, flags, now(), want)
    # The End's dragon music replaces, and leaving it lets the End's come back
    lib.se_stop_all()
    quick()
    run(5, flags=1, dim=2, biome=names["the_end"])
    run(1, flags=1 | F["TKF_BOSS"], dim=2, biome=names["the_end"])
    g.tick(1 | F["TKF_BOSS"], dim=2, biome=names["the_end"])
    check(now() == "minecraft:music.dragon", "the dragon at once", now())
    # Quiet in the pale garden: fades away, then nothing
    lib.se_stop_all()
    quick()
    run(5, flags=1, dim=0, biome=names["plains"])
    check(now() == "minecraft:music.game", "again")
    gain = []
    for i in range(600):
        g.tick(1, biome=names["pale_garden"])
        gain.append(f.from_address(mm + 36).value)
    check(now() is None and gain == sorted(gain, reverse=True) and .9 < gain[2] < 1, "pale garden", now(), gain[:3], gain[-1])
    quick()
    run(5, flags=1, biome=names["plains"])
    check(now() is not None, "comes back")
    for _ in range(1200):
        g.tick(1, biome=names["plains"])
    check(f.from_address(mm + 36).value == 1, "at full volume again")
    # While a world loads nothing starts
    lib.se_stop_all()
    quick()
    for _ in range(10):
        g.tick(F["TKF_LOADING"])
    check(now() is None, "loading")


def song_tests(g):
    lib = g.lib
    lib.se_lvl_event.argtypes = [ptr, u32, i32, i32, i32, u32]
    lib.reg_name.argtypes = [ctypes_p, u32]
    n = 0
    for i in range(100):
        p = lib.reg_name(b"minecraft:jukebox_song", i)
        if not p:
            break
        name = C.string_at(p).decode()
        want = g.json("jukebox_song/" + name.split(":")[1])["sound_event"]
        want = want if isinstance(want, str) else want["sound_id"]
        lib.se_lvl_event(None, 1010, 5, 6, 7, i)
        l = g.last()
        check(l["event"] == g.event(want) and l["cat"] == K["CAT_RECORDS"] and l["vol"] == 4 and l["pitch"] == 1 and l["pos"] == (5.5, 6.5, 7.5), "song", name, l)
        g.settle()
        check([v["max"] for v in g.handles().values()] == [64], "one at a place, heard for 64 blocks", name, g.handles())
        g.m.mix(4096)
        g.tick(1 | K["TKF_LOADING"])
        g.settle()
        # blkgame.s names the sound event instead of the song
        number = g.event(want)
        check(number >= 100, "no song has the number of an event", name, number)
        before = g.last()
        lib.se_lvl_event(None, 1010, 5, 6, 7, number)
        l = g.last()
        check(l != before and l["event"] == number and l["cat"] == K["CAT_RECORDS"] and l["vol"] == 4 and l["pos"] == (5.5, 6.5, 7.5), "song by its event", name, l)
        g.settle()
        check(len(g.handles()) == 1, "it takes the place of the one before", name)
        lib.se_lvl_event(None, 1011, 5, 6, 7, 0)
        check(not g.handles(), "and stops", name)
        g.m.mix(4096)
        n += 1
    check(n >= 20, "songs", n)
    lib.se_lvl_event(None, 1010, 5, 6, 7, 2)
    lib.se_lvl_event(None, 1010, 1, 6, 7, 3)
    g.settle()
    check(len(g.handles()) == 2, "two jukeboxes")
    lib.se_lvl_event(None, 1010, 1, 6, 7, 5000)
    g.settle()
    check(len(g.handles()) == 1, "an unknown song only stops the one before")
    lib.se_lvl_event(None, 1010, 5, 6, 7, g.event("entity.pig.ambient"))
    g.settle()
    check(not g.handles(), "another sound event is no song")
    # As ambient.s has it in the game: the names come from a function, which has none for the number of an event
    none = C.CFUNCTYPE(ptr, u32)(lambda number: None)
    hook = ptr.in_dll(lib, "se_song_fn")
    hook.value = C.cast(none, ptr).value
    lib.se_lvl_event(None, 1010, 5, 6, 7, g.event("music_disc.cat"))
    g.settle()
    check(len(g.handles()) == 1 and g.last()["event"] == g.event("music_disc.cat"), "an event where the names have a function")
    hook.value = None
    lib.se_lvl_event(None, 1010, 5, 6, 7, 3)
    g.settle()
    lib.se_lvl_event(None, 1011, 1, 6, 8, 0)
    check(len(g.handles()) == 1, "another place")
    lib.se_lvl_event(None, 1011, 5, 6, 7, 0)
    check(not g.handles(), "stops")
    # The slider at 0 does not end it
    g.m.mix(4096)
    lib.se_volume(K["CAT_RECORDS"], f(0))
    lib.se_lvl_event(None, 1010, 0, 0, 0, 3)
    g.settle()
    check(len(g.handles()) == 1 and max(g.m.mix(4096)) == 0, "muted song")
    lib.se_volume(K["CAT_RECORDS"], f(1))
    check(any(max(pull(g, g.streams()[0]["pcm"], 8000)) > 0 for _ in range(30)), "and heard when turned up")
    print(f"songs: {n}")


ctypes_p = C.c_char_p


def rain_tests(g):
    lib = g.lib
    lr, mine = C.create_string_buffer(32), None
    waited, hits = 0, [0, 0]
    rnd = random.Random(1)
    for tick in range(4000):
        lib.lr_seed(lr, C.c_uint64(tick * 312987231))
        r = ref.Lr(tick * 312987231)
        x, y, z, cam, roof = rnd.randrange(-9, 9), rnd.randrange(60, 80), 5, rnd.randrange(60, 80), rnd.randrange(55, 90)
        before = g.last()["count"]
        lib.se_rain(lr, i32(x), i32(y), i32(z), i32(cam), i32(roof))
        want = r.bound(3) < waited
        waited = 0 if want else waited + 1
        l = g.last()
        ok = (l["count"] - before == 1) == want
        if want:
            above = y > cam + 1 and roof > cam
            hits[above] += 1
            ok = ok and (l["event"], l["cat"], l["vol"], l["pitch"], l["pos"]) == (
                g.event("weather.rain.above" if above else "weather.rain"), K["CAT_WEATHER"], f32(.1 if above else .2), .5 if above else 1, (x + .5, y + .5, z + .5))
        if not ok:
            check(False, "rain", tick, l, want)
            break
    check(min(hits) > 200, "rain", hits)


def pause_tests(g):
    names = {g.biome(i).split(":")[1]: i for i in range(g.nbiomes)}
    pig = g.start("entity.minecart.riding", vol=.7, flags=K["SEF_LOOP"])
    g.settle()
    for _ in range(3):
        g.tick(1 | K["TKF_LOADING"], biome=names["plains"])
    check(max(g.m.mix(4096)) > 0, "heard before")
    P = 1 | K["TKF_PAUSED"] | K["TKF_LOADING"]
    g.tick(P)
    g.m.mix(4096)
    check(max(g.m.mix(4096)) == 0 and g.m.silent, "quiet while paused")
    g.lib.se_play_ui(u32(g.event("ui.button.click")), f(1), f(1))
    g.settle()
    check(max(g.m.mix(4096)) > 0, "a button in the pause menu")
    h = g.start("music.menu", K["CAT_MUSIC"], flags=1)
    g.settle()
    check(any(max(pull(g, g.streams()[0]["pcm"], 8000)) > 0 for _ in range(40)), "music while paused")
    g.lib.se_stop(u32(h))
    g.tick(1 | K["TKF_LOADING"])
    g.m.mix(4096)
    check(max(g.m.mix(4096)) > 0 and g.playing(pig), "goes on")
    # Fades: evenly to a factor, and out
    g.lib.se_fade(u32(pig), f(.5), u32(10))
    vol = []
    for _ in range(12):
        g.tick(1 | K["TKF_LOADING"])
        vol.append([v for v in g.handles().values() if v["handle"] == pig][0]["av"][0])
    check(all(abs(v - .7 * max(.5, 1 - .05 * (i + 1))) < 1e-5 for i, v in enumerate(vol)), "fade", vol)
    g.lib.se_fade(u32(pig), f(0), u32(5))
    for i in range(6):
        check(g.playing(pig) == (i < 5), "fades out", i)
        g.tick(1 | K["TKF_LOADING"])
    # Made-up numbers do no harm
    h = g.start("entity.minecart.riding", vol=.7, flags=K["SEF_LOOP"])
    for x in (float("nan"), float("inf"), -float("inf"), -5.0, 1e30):
        g.lib.se_set(u32(h), f(x), f(x))
        g.lib.se_move(u32(h), d(x), d(x), d(x))
        g.settle()
        v = [v for v in g.handles().values() if v["handle"] == h][0]
        check(0 <= v["av"][0] <= 1 and .5 <= v["av"][1] <= 2 and v["pos"] in ((0, 0, 0), (-5, -5, -5), (f32(1e30),) * 3), "strange numbers", x, v)
        g.m.mix(3000)


def memory_tests(g):
    MB = 1 << 20
    open_stream(g, "music.menu", cat=K["CAT_MUSIC"], flags=1)     # the system's decoder is there from now on
    g.stop_all()
    base = footprint()
    # The longest track of all
    best = max((g.file(n)[1], n) for n in range(5400))
    dec = Decoder(g.lib, folder_of(g))
    event = None
    for name in ("music.game", "music.creative", "music.under_water", "music.menu", "music.end", "music_disc.creator", "music_disc.11", "music_disc.relic"):
        for _ in range(40):
            h, s = open_stream(g, name, cat=K["CAT_MUSIC"], flags=1)
            if event is None or g.file(s["file"])[1] > event[0]:
                event = (g.file(s["file"])[1], name, s["file"])
            g.stop_all()
    size, name, file = event
    dec.open(*g.file(file))
    seconds = dec.frames / dec.rate
    g.lib.sounds_close(dec.ds)
    while True:
        h, s = open_stream(g, name, cat=K["CAT_MUSIC"], flags=1)
        if s["file"] == file:
            break
        g.stop_all()
    peak = 0
    t = time.time()
    for _ in range(100):
        pull(g, s["pcm"], 44100)
        peak = max(peak, footprint())
    print(f"memory: init +{(base - g.before) / MB:.1f} MB with the first streams, {size / MB:.1f} MB file of {seconds:.0f} s ({seconds * dec.rate * dec.ch * 2 / MB:.0f} MB decoded) plays with +{(peak - base) / MB:.1f} MB")
    check(peak - g.before < 16 * MB, "a long track in little memory", (peak - g.before) / MB)


# ---------------------------------------------------------------- the player's movement

WALK_STUB = """.include "macros.inc"
.globl _stub_block
.globl _stub_play
.globl _stub_step
.globl _stub_on
.globl _se_worlds
.zerofill __DATA,__common,_stub_block,8,3
.zerofill __DATA,__common,_stub_play,8,3
.zerofill __DATA,__common,_stub_step,8,3
.zerofill __DATA,__common,_stub_on,4,2
.globl _play_me
.zerofill __DATA,__common,_play_me,512,4
.zerofill __DATA,__common,_se_worlds,4,2
.macro TO name, var
FN \\name
    ADR x9, \\var
    ldr x9, [x9]
    br x9
.endm
    TO _world_get_block, _stub_block
    TO _se_play, _stub_play
    TO _se_block, _stub_step
FN _audio_enabled
    ADR x9, _stub_on
    ldr w0, [x9]
    ret
"""


def test_walk():
    spec = importlib.util.spec_from_file_location("ref", "test/soundev_ref.py")
    ref = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(ref)
    os.makedirs("build/t_sewalk/lib", exist_ok=True)
    open("build/t_sewalk/lib/stub.s", "w").write(WALK_STUB)
    lib = build("sewalk", ["build/t_sewalk/lib/stub.s", *("src/%s.s" % x for x in "sewalk blocks pack rng json rt".split())])
    S = sets("src/inc/contract.inc")
    if lib.blocks_init(b"build/pack/26.4.1.pack"):
        return check(False, "the pack")
    lib.st_rec.restype = ptr
    lib.st_rec.argtypes = [u32]
    lib.se_walk.argtypes = [ptr, u32, d, d, d]
    block_id = lambda st: C.c_uint16.from_address(lib.st_rec(st)).value
    state = lambda name: C.c_int32(lib.st_find(("minecraft:" + name).encode())).value
    world, heard = {}, []
    keep = [C.CFUNCTYPE(C.c_int, i32, i32, i32)(lambda x, y, z: world.get((x, y, z), 0)),
            C.CFUNCTYPE(C.c_int, i32, i32, d, d, d, f, f)(lambda e, c, x, y, z, v, p: heard.append(("play", e, c, x, y, z, v, p)) or 1),
            C.CFUNCTYPE(C.c_int, i32, i32, d, d, d)(lambda s, k, x, y, z: heard.append(("step", s, k, x, y, z)) or 1)]
    for name, fn in zip(("stub_block", "stub_play", "stub_step"), keep):
        ptr.in_dll(lib, name).value = C.cast(fn, ptr).value
    u32.in_dll(lib, "stub_on").value = 1
    swim, chime = lib.snd_find(b"minecraft:entity.player.swim"), lib.snd_find(b"minecraft:block.amethyst_block.chime")
    check(swim > 0 and chime > 0, "events")
    air = {state(x) for x in ("air", "cave_air", "void_air")}
    tags = {n: lib.tag_find(0, ("minecraft:" + n).encode()) for n in ("climbable", "combination_step_sound_blocks", "inside_step_sound_blocks",
                                                                     "crystal_sound_blocks", "fences", "walls", "fence_gates")}
    check(min(tags.values()) >= 0, "tags", tags)
    has = lambda st, tag: bool(lib.tag_has(tags[tag], block_id(st)))
    powder = block_id(state("powder_snow"))
    room = (d * (6 * S["BOX_MAX"]))()

    def boxes(st, x, y, z):
        n = lib.block_boxes(room, st, x, y, z)
        return [tuple(room[6 * i:6 * i + 6]) for i in range(n)]
    climbs = lambda st: has(st, "climbable") or block_id(st) == powder
    get = lambda p: world.get(p, 0)
    F06, F02, F1E5, HALF = f32(.6), f32(.2), f32(1e-5), f32(.3)
    pl = C.create_string_buffer(S["PL_SIZE"])

    class Model:
        def __init__(self):
            self.moved, self.next, self.chime, self.last, self.ticks, self.noblock = 0.0, 1.0, 0.0, 0, 0, False

        def carrier(self, foot, pos):
            best = None
            for y in range(math.floor(foot[1]) - 2, math.ceil(foot[4]) + 2):
                for z in range(math.floor(foot[2]) - 1, math.ceil(foot[5]) + 1):
                    for x in range(math.floor(foot[0]) - 1, math.ceil(foot[3]) + 1):
                        if get((x, y, z)) and any(all(foot[i] < b[i + 3] and foot[i + 3] > b[i] for i in range(3)) for b in boxes(get((x, y, z)), x, y, z)):
                            far = (x + .5 - pos[0]) ** 2 + (y + .5 - pos[1]) ** 2 + (z + .5 - pos[2]) ** 2
                            if best is None or (far, -y, -z, -x) < best[0]:
                                best = ((far, -y, -z, -x), (x, y, z))
            return best and best[1]

        def swim(self, v, pos):
            vol = min(1.0, f32(f32(math.sqrt(v[0] * v[0] * F02 + v[1] * v[1] + v[2] * v[2] * F02)) * f32(.35)))
            a, b = r.float(), r.float()
            return ("play", swim, K["CAT_PLAYERS"], *pos, vol, f32(1 + f32(f32(a - b) * f32(.4))))

        def tick(self, old, pos, before, now, keys):
            out = []
            self.ticks += 1
            v = [b - a for a, b in zip(old, pos)]
            full, flat = math.sqrt(sum(x * x for x in v)), math.sqrt(v[0] * v[0] + v[2] * v[2])
            if not full < 8:
                return out
            ground, sup = now & 1, None
            if ground:
                foot = [pos[0] - HALF, pos[1] - 1e-6, pos[2] - HALF, pos[0] + HALF, pos[1], pos[2] + HALF]
                sup = self.carrier(foot, pos)
                if sup is None and not self.noblock:
                    sup = self.carrier([a - b for a, b in zip(foot, (v[0], 0, v[2]) * 2)], pos)
            self.noblock = bool(ground and sup is None)
            if now & 2 or ground and (before & 2 or keys & 32):
                return out
            on = legacy = None
            if sup:
                on = sup
                high = any(has(get(sup), t) for t in ("fences", "walls", "fence_gates"))
                legacy = sup if high else (sup[0], math.floor(pos[1] - F02), sup[2])
            else:
                on, legacy = [(math.floor(pos[0]), math.floor(pos[1] - o), math.floor(pos[2])) for o in (F1E5, F02)]
            st, lst = get(on), get(legacy)
            self.moved = f32(self.moved + f32((full if climbs(st) else flat) * F06))
            if self.moved <= self.next or st in air:
                return out
            counts = lambda s: s not in air and bool(ground or climbs(s) or before & 8 and v[1] == 0)
            wet = before & 16
            if counts(lst):
                if wet:
                    out += [self.swim(v, pos), ("step", lst, 5, *pos)]
                else:
                    up = get((legacy[0], legacy[1] + 1, legacy[2]))
                    if has(up, "combination_step_sound_blocks"):
                        out += [("step", up, 1, *pos), ("step", lst, 5, *pos)]
                    elif has(up, "inside_step_sound_blocks"):
                        out.append(("step", up, 1, *pos))
                    else:
                        out.append(("step", lst, 1, *pos))
                if has(lst, "crystal_sound_blocks") and self.ticks >= self.last + 20:
                    self.chime = min(1.0, f32(f32(self.chime * f32(.997 ** (self.ticks - self.last))) + f32(.07)))
                    self.last = self.ticks
                    out.append(("play", chime, K["CAT_PLAYERS"], *pos, f32(f32(.1) + f32(self.chime * f32(1.2))),
                                f32(.5 + f32(f32(self.chime * r.float()) * f32(1.2)))))
                self.next = float(int(self.moved) + 1)
            elif counts(st):
                self.next = float(int(self.moved) + 1)
            elif wet:
                self.next = float(int(self.moved) + 1)
                out.append(self.swim(v, pos))
            return out

    def tick(old, pos, before, now, keys=0):
        struct.pack_into("<3d", pl, S["PL_POS"], *pos)
        struct.pack_into("<2I", pl, S["PL_FLAGS"], now, keys)
        heard.clear()
        lib.se_walk(pl, before, *old)
        return list(heard)

    def same(a, b):
        return len(a) == len(b) and all(x[:3] == y[:3] and all(abs(p - q) < 1e-6 for p, q in zip(x[3:], y[3:])) for x, y in zip(a, b))

    # By hand: 20 blocks along a floor, 0.2 at a time
    def along(floor, on=None, y=1.0, flags=1, keys=0, n=100, dy=0.0):
        u32.in_dll(lib, "se_worlds").value += 1
        world.clear()
        for x in range(-1, 30):
            world[x, 0, 0] = state(floor)
            if on:
                world[x, 1, 0] = state(on)
        out, p = [], (.5, y, .5)
        for _ in range(n):
            q = (p[0] + .2, p[1] + dy, .5)
            out += tick(p, q, flags, flags, keys)
            p = q
        return out
    stone, count = state("stone"), lambda out: {k: sum(x[1:3] == k for x in out) for k in {x[1:3] for x in out}}
    steps = count(along("stone"))
    check(steps == {(stone, 1): 11} or steps == {(stone, 1): 12}, "steps of 20 blocks", steps)
    n = list(steps.values())[0]
    check(count(along("stone", "white_carpet", 1.0625)) == {(state("white_carpet"), 1): n, (stone, 5): n}, "carpet", count(along("stone", "white_carpet", 1.0625)))
    check(count(along("stone", "snow", 1.0)) == {(state("snow"), 1): n, (stone, 5): n}, "snow")
    check(count(along("stone", "leaf_litter")) == {(state("leaf_litter"), 1): n}, "leaves")
    check(count(along("stone", "short_grass")) == {(stone, 1): n}, "grass is not heard")
    check(count(along("oak_fence", None, 1.5)) == {(state("oak_fence"), 1): n}, "on a fence", count(along("oak_fence", None, 1.5)))
    check(not along("stone", keys=32) and not along("stone", flags=3) and not along("stone", flags=2), "sneaking and flying are silent")
    check(not along("air", flags=0), "in the air")
    out = along("stone", "water", 1.0, flags=17)
    check(count(out) == {(swim, 7): n, (stone, 5): n}, "in water", count(out))
    out = along("air", "water", 1.3, flags=16)
    check(count(out) == {(swim, 7): n}, "swimming", count(out))
    out = along("amethyst_block")
    check(count(out)[(chime, 7)] == 3 and out[-1][0] in ("play", "step"), "chimes", count(out))
    u32.in_dll(lib, "se_worlds").value += 1
    world.clear()
    world.update({(0, y, 0): state("ladder") for y in range(30)})
    out, p = [], (.5, 1.0, .5)
    for _ in range(100):
        out += tick(p, (.5, p[1] + .1176, .5), 0, 0)
        p = (.5, p[1] + .1176, .5)
    check(count(out) == {(state("ladder"), 1): 7}, "a ladder", count(out))
    check(tick(p, (900.0, 1.0, 0.0), 1, 1) == [], "put elsewhere")
    u32.in_dll(lib, "stub_on").value = 0
    check(along("stone") == [], "sound is off")
    u32.in_dll(lib, "stub_on").value = 1

    # Anything anywhere, against the rules
    rnd = random.Random(12)
    names = """stone air air air water cave_air grass_block white_carpet snow snow[layers=5] powder_snow amethyst_block budding_amethyst ladder vine scaffolding
        oak_fence cobblestone_wall oak_fence_gate oak_slab leaf_litter lily_pad short_grass moss_carpet soul_sand honey_block oak_trapdoor oak_stairs
        farmland small_amethyst_bud""".split()
    states = [state(x) for x in names]
    check(min(states) >= 0, "blocks", [x for x, y in zip(names, states) if y < 0])
    kinds, total, steps = {}, 0, 0
    for round in range(120):
        world.clear()
        some = rnd.sample(states, 5) + [0, 0]
        world.update({(x, y, z): rnd.choice(some) for x in range(-4, 5) for y in range(-2, 5) for z in range(-4, 5)})
        u32.in_dll(lib, "se_worlds").value += 1
        lib.se_walk_seed(C.c_uint64(round))
        r, m = ref.Lr(round), Model()
        p, flags, keys = (.5, 1.0, .5), 1, 0
        v = [0, 0, 0]
        for i in range(400):
            if rnd.random() < .1:
                v = [rnd.uniform(-.3, .3), rnd.choice((0, 0, 0, rnd.uniform(-.4, .4))), rnd.uniform(-.3, .3)]
            q = [max(-3.5, min(4.5, p[0] + v[0])), max(-1.0, min(4.0, p[1] + v[1])), max(-3.5, min(4.5, p[2] + v[2]))]
            now = flags
            for bit, often in ((1, .15), (2, .02), (8, .05), (16, .05)):
                if rnd.random() < often:
                    now ^= bit
            if now & 1:         # stand on something, mostly
                tops = [b[4] for y in range(-2, 5) for b in boxes(get((math.floor(q[0]), y, math.floor(q[2]))), math.floor(q[0]), y, math.floor(q[2]))]
                if tops and rnd.random() < .9:
                    q[1] = min(tops, key=lambda t: abs(t - q[1]))
            if rnd.random() < .05:
                keys ^= 32
            q = tuple(q)
            want, got = m.tick(p, q, flags, now, keys), tick(p, q, flags, now, keys)
            total += 1
            steps += bool(got)
            for x in got:
                k = x[1:3] if x[0] == "step" else x[1]
                kinds[k] = kinds.get(k, 0) + 1
            if not same(got, want):
                check(False, "movement", round, i, p, q, flags, now, keys, got, want)
                break
            p, flags = q, now
    check(steps > 1500 and len(kinds) > 30, "enough happens", steps, len(kinds))
    print(f"movement: {total} ticks as movement_emission.rs, {steps} with sounds of {len(kinds)} kinds")


if __name__ == "__main__":
    globals()["test_" + sys.argv[1]](*sys.argv[2:])
    print(f"sound_run.py {sys.argv[1]}: {fails} failures")
    sys.exit(fails > 0)
