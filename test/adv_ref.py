"""Checks what src/advown.s makes of the pack's advancements against a second implementation, written from
crates/horizon-client/src/advancements.rs (Tree::visible) and advancements_screen.rs of reference/horizon: which ones may be seen, places
in pixels, frames, icons, in the states test/t_advui.s left in build/t_advui/states.bin.   usage: python3 test/adv_ref.py [file]"""
import math, pathlib, struct, sys

d = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else pathlib.Path(__file__).resolve().parent.parent / 'build/t_advui/states.bin').read_bytes()
size, = struct.unpack_from('<Q', d); row = d[8:8 + size]; at = 8 + size
word = lambda i: struct.unpack_from('<I', row, i * 4)[0]
n, first = word(1), word(2)
advs = [[word(first + 16 * i + k) for k in range(16)] for i in range(n)]    # AD_* of advance.inc
real = lambda bits: struct.unpack('<f', struct.pack('<I', bits))[0]
parent = [a[1] - 1 for a in advs]
kids = [[] for _ in advs]
for i, p in enumerate(parent):
    if p >= 0: kids[p].append(i)
shown = [bool(a[7] & 1) for a in advs]; hidden = [bool(a[7] & 2) for a in advs]
total = [word(a[4]) for a in advs]


def root(i):
    while parent[i] >= 0: i = parent[i]
    return i


def visible(done):
    below = {}
    def any_done(i):
        if i not in below: below[i] = done[i] or any([any_done(k) for k in kids[i]])
        return below[i]
    def says(i):
        if not shown[i]: return False
        if done[i]: return True
        return False if hidden[i] else None
    out = []
    for i in range(n):
        see, j = any_done(i), i
        for _ in range(3):                          # itself, its parent, the parent's
            if j < 0: break
            if says(j) is not None:
                see = see or says(j); break
            j = parent[j]
        out.append(see)
    return out


bad = checked = states = seen = 0
while at < len(d):
    got = struct.unpack_from(f'<{n}I', d, at); at += 4 * n
    done = [t > 0 and min(g, t) == t for g, t in zip(got, total)]
    want = visible(done)
    for i, a in enumerate(advs):
        x, y, flags, icon = struct.unpack_from('<iiII', d, at); at += 16
        if not shown[root(i)] or not shown[i]: continue
        checked += 1; seen += want[i]
        w = (a[13] * 28, math.floor(real(a[14]) * 27), a[7] >> 4 & 3, done[i], want[i], hidden[i], a[8])
        g = (x, y, flags >> 8 & 255, bool(flags & 4), bool(flags & 8), bool(flags & 2), icon)
        if w != g:
            bad += 1
            if bad < 10: print('FAIL state', states, 'advancement', i, 'want', w, 'got', g)
    states += 1
print(f'adv_ref: {states} states, {checked} advancements compared, {seen} of them visible: {bad} wrong')
sys.exit(bool(bad) or not states)
