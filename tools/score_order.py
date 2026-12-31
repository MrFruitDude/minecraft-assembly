#!/usr/bin/env python3
"""Expected values for test/t_score.s: the orders of Java's hash tables and a packed scoreboard.

A second, independent port of reference/horizon crates/horizon-client-core/src/fastutil_order.rs and of
Scoreboard::pack (scoreboard.rs), checked first against the values in Horizon's own tests.
usage: python3 tools/score_order.py > test/score_order.inc
"""
import math, struct

def jhash(s):
    b = s.encode("utf-16-be"); h = 0
    for i in range(0, len(b), 2):
        h = (h * 31 + (b[i] << 8 | b[i + 1])) & 0xFFFFFFFF
    return h

class Open:
    def __init__(self, load, expected=16):
        self.f = load; self.n = self.minn = self.asize(expected); self.k = [None] * self.n; self.size = 0
    def asize(self, e): 
        w = max(2, math.ceil(e / self.f)); n = 1
        while n < w: n *= 2
        return n
    def fill(self, n): return min(math.ceil(n * self.f), n - 1)
    def mix(self, s):
        h = jhash(s) * 0x9E3779B9 & 0xFFFFFFFF
        return h ^ h >> 16
    def add(self, s):
        p = self.mix(s) & self.n - 1
        while self.k[p] is not None:
            if self.k[p] == s: return
            p = p + 1 & self.n - 1
        self.k[p] = s; old = self.size; self.size += 1
        if old >= self.fill(self.n): self.rehash(self.asize(self.size + 1))
    def rehash(self, n):
        old, self.k, self.n = self.k, [None] * n, n
        for s in reversed(old):
            if s is None: continue
            p = self.mix(s) & n - 1
            while self.k[p] is not None: p = p + 1 & n - 1
            self.k[p] = s
    def remove(self, s):
        m = self.n - 1; p = self.mix(s) & m
        while self.k[p] != s:
            if self.k[p] is None: return
            p = p + 1 & m
        while True:
            last = p; p = last + 1 & m
            while True:
                c = self.k[p]
                if c is None: self.k[last] = None; break
                slot = self.mix(c) & m
                if (last >= slot or slot > p) if last <= p else (last >= slot > p): self.k[last] = c; break
                p = p + 1 & m
            if c is None: break
        self.size -= 1
        if self.n > self.minn and self.size < self.fill(self.n) // 4 and self.n > 16: self.rehash(self.n // 2)
    def stream(self): return [s for s in self.k if s is not None]
    def iter(self): return self.stream()[::-1]

class HashSet:
    def __init__(self): self.t = [[] for _ in range(16)]; self.size = 0
    def i(self, s): h = jhash(s); return (h ^ h >> 16) & len(self.t) - 1
    def add(self, s):
        b = self.t[self.i(s)]
        if s in b: return
        b.append(s); self.size += 1
        if len(b) >= 9 and len(self.t) < 64: self.grow()
        if self.size > len(self.t) * 3 // 4: self.grow()
    def grow(self):
        old = self.t; self.t = [[] for _ in range(2 * len(old))]
        for b in old:
            for s in b: self.t[self.i(s)].append(s)
    def remove(self, s): self.t[self.i(s)].remove(s); self.size -= 1
    def iter(self): return [s for b in self.t for s in b]

# Horizon's own test values
h = HashSet(); [h.add(s) for s in ["q", "a", "Q", "A", "1", "!", "AB", "AR", "Ab"]]
assert h.iter() == ["a", "A", "!", "AB", "Ab", "q", "Q", "1", "AR"]
h = HashSet(); [h.add(s) for s in ["h113_actor", "h113_stationary"]]
assert h.iter() == ["h113_stationary", "h113_actor"]
h = HashSet(); h.add("BB"); h.add("Aa"); assert h.iter() == ["BB", "Aa"]
o = Open(.5); [o.add(s) for s in ["harness", "harness_h"]]; o.remove("harness"); assert o.iter() == ["harness_h"]
[o.add(f"k{i}") for i in range(40)]; assert len(o.iter()) == 41
[o.remove(f"k{i}") for i in range(40)]; assert o.iter() == ["harness_h"]

def out(label, names): print(f'{label}: .asciz "{",".join(names)}"')

# the same steps as the test: k0..k99 in, every third out, 21..99 out
EXTRA = ["\u00e9t\u00e9", "\U0001F600x", "Steve"]
def run(t):
    r = []
    [t.add(s) for s in EXTRA]; [t.add(f"k{i}") for i in range(100)]; r.append(t.iter())
    [t.remove(f"k{i}") for i in range(0, 100, 3)]; r.append(t.iter())
    [t.remove(f"k{i}") for i in range(21, 100) if i % 3]; r.append(t.iter())
    return r
print("; made by tools/score_order.py, do not edit")
print(".section __TEXT,__const")
for name, t in ("half", Open(.5)), ("three", Open(.75)), ("set", HashSet()):
    for i, r in enumerate(run(t)): out(f"order_{name}{i}", r)

# ---- the board of scoreboard.rs pack_round_trip
def s(x): b = x.encode(); return struct.pack(">H", len(b)) + b
def tag(t, n, p): return bytes([t]) + s(n) + p
def st(n, v): return tag(8, n, s(v))
def by(n, v): return tag(1, n, bytes([v]))
def comp(n, *p): return tag(10, n, b"".join(p) + b"\0")
def lst(n, t, items): return tag(9, n, bytes([t if items else 0]) + struct.pack(">i", len(items)) + b"".join(items))
objs = {"kills": st("Name", "kills") + st("DisplayName", "Kills") + st("CriteriaName", "playerKillCount") + b"\0",
        "hp": st("Name", "hp") + st("DisplayName", "HP") + st("CriteriaName", "health") + st("RenderType", "hearts")
              + by("display_auto_update", 1)
              + comp("format", by("bold", 1), st("color", "gold"), st("type", "minecraft:styled")) + b"\0"}
t = Open(.5); t.add("kills"); t.add("hp")
data = lst("Objectives", 10, [objs[k] for k in t.stream()])
data += lst("PlayerScores", 10, [st("Name", "Steve") + st("Objective", "kills") + tag(3, "Score", struct.pack(">i", 3))
        + comp("display", st("text", "S"), st("color", "red"))
        + comp("format", st("value", "many"), st("type", "minecraft:fixed")) + b"\0"])
data += comp("DisplaySlots", st("sidebar.team.red", "kills"))
data += lst("Teams", 10, [st("Name", "red") + st("DisplayName", "red") + st("TeamColor", "red") + by("AllowFriendlyFire", 0)
        + st("MemberNamePrefix", "[R] ") + st("NameTagVisibility", "hideForOtherTeams") + st("CollisionRule", "pushOwnTeam")
        + lst("Players", 8, [s("Steve")]) + b"\0"])
data = tag(10, "", data + b"\0")
print("packed:")
for i in range(0, len(data), 24): print("    .byte " + ",".join(str(b) for b in data[i:i + 24]))
print(f".set PACKED, {len(data)}\n.text\n.p2align 2")
