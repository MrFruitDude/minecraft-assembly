"""The words of the enchanting table's runes that test/t_rune.s wrote, against the list in Horizon's stations.rs, which is read here and not
repeated. python3 -I test/rune_ref.py"""
import pathlib, re, sys
R = pathlib.Path(__file__).resolve().parent.parent
f = R / 'build/t_rune/words.txt'
if not f.exists(): print('SKIP: no words'); sys.exit(0)
src = (R / 'reference/horizon/crates/horizon-client/src/game/blocks/stations.rs').read_text()
want = re.findall(r'"([a-z]+)"', src.split('const WORDS: &[&str] = &[', 1)[1].split('];', 1)[0])
got = f.read_text().split()
bad = [i for i in range(max(len(want), len(got))) if want[i:i + 1] != got[i:i + 1]]
# java.util.Random, and stations/draw.rs: next_int_bound(2) + 3 words, each next_int_bound(62)
class Random:
    def __init__(self, seed): self.s = (seed ^ 0x5DEECE66D) & (1 << 48) - 1
    def bound(self, n):
        while True:
            self.s = (self.s * 0x5DEECE66D + 11) & (1 << 48) - 1; b = self.s >> 17
            if n & n - 1 == 0: return n * b >> 31
            if b - b % n + n - 1 < 1 << 31: return b % n
rows = []
for seed in range(-500, 500):
    r = Random(seed)
    rows += [' '.join(want[r.bound(len(want))] for _ in range(r.bound(2) + 3)) for _ in range(3)]
got = (R / 'build/t_rune/rows.txt').read_text().splitlines()
off = [i for i in range(max(len(rows), len(got))) if rows[i:i + 1] != got[i:i + 1]]
print(f'rune_ref: {len(want)} words, {len(bad)} wrong; {len(rows)} rows, {len(off)} wrong', bad[:9], off[:9]); sys.exit(bool(bad or off) or not want)
