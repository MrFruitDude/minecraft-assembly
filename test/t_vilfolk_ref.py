#!/usr/bin/env python3
"""A second reading of crates/horizon-client/src/gossip.rs for test/t_vilfolk.s: random deeds, days and retellings on two
villagers, with what each knows afterwards.
  python3 -I test/t_vilfolk_ref.py OUT
Record: i32 op (0 add, 1 day, 2 hear), villager, kind, amount, u32 uuid[4] as ints, i64 random state before and after,
i32 result (reputation of that uuid, or how much was heard), i32 entries; then per entry two u64 uuid halves and i32[5]
values, 4 bytes 0."""
import random
import struct
import sys

WEIGHT, MOST = [-5, -1, 1, 5, 1], [100, 200, 25, 20, 25]
DAY, TOLD = [10, 20, 1, 0, 2], [10, 20, 5, 20, 20]
M48 = (1 << 48) - 1


class LR:
    def __init__(self, s): self.s = s
    def bits(self, n):
        self.s = (self.s * 0x5DEECE66D + 11) & M48
        return self.s >> (48 - n)
    def below(self, n):
        if n & (n - 1) == 0: return (n * self.bits(31)) >> 31
        while True:
            u = self.bits(31); v = u % n
            if u - v + n - 1 < 1 << 31: return v


def add(g, who, k, n):
    e = g.setdefault(who, [0] * 5)
    e[k] = n if e[k] == 0 else (e[k] + n if e[k] + n <= MOST[k] else max(MOST[k], e[k]))
    v = e[k]
    if v > MOST[k]: e[k] = MOST[k]
    if v < 2: e[k] = 0
    if not any(e): del g[who]


def day(g):
    for who in list(g):
        g[who] = [0 if v - d < 2 else v - d for v, d in zip(g[who], DAY)]
        if not any(g[who]): del g[who]


def hear(g, told, r):
    all_ = [(w, k, told[w][k]) for w in sorted(told) for k in range(5) if told[w][k]]
    if not all_: return 0
    wheel = [i for i, (_, k, v) in enumerate(all_) for _ in range(abs(v * WEIGHT[k]))]
    picked = []
    for _ in range(10):
        i = wheel[r.below(len(wheel))]
        if i not in picked: picked.append(i)
    for i in picked:
        w, k, v = all_[i]
        if v - TOLD[k] >= 2:
            e = g.setdefault(w, [0] * 5); e[k] = max(e[k], v - TOLD[k])
    return len(picked)


rnd = random.Random(7)
people = [tuple(rnd.randrange(-2**31, 2**31) for _ in range(4)) for _ in range(7)]
people += [people[0][:3] + (5,), people[0][:3] + (-5,), people[1][:2] + (-9, 1), people[1][:2] + (9, 1)]
g, r, out, n = [{}, {}], LR(12345), b'', 6000
for i in range(n):
    op = rnd.choices([0, 1, 2], [10, 1, 3])[0]; a = rnd.randrange(2); who = rnd.choice(people)
    k = rnd.randrange(5); amount = rnd.choice([1, 2, 2, 5, 20, 25, 25, 60]); before = r.s; res = 0
    if op == 0: add(g[a], who, k, amount)
    elif op == 1: day(g[a])
    else: res = hear(g[a], g[1 - a], r)
    if op != 2: res = sum(v * w for v, w in zip(g[a].get(who, [0] * 5), WEIGHT))
    out += struct.pack('<4i4i2q2i', op, a, k, amount, *who, before, r.s, res, len(g[a]))
    for w in sorted(g[a]):
        u = [x & 0xFFFFFFFF for x in w]
        out += struct.pack('<2Q5ii', u[0] << 32 | u[1], u[2] << 32 | u[3], *g[a][w], 0)
open(sys.argv[1], 'wb').write(struct.pack('<q', n) + out)
