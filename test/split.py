"""One player, no guests: do two builds of the game do the same, tick by tick? For patches that only move code.
   python3 -B test/split.py DIR      DIR holds the changed modules; compares them with those in src/
Every random number of the system comes from a fixed row (build/t_split/fix.s), so a run repeats itself exactly: that is checked first."""
import os, pathlib, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / 'test'))
OUT = ROOT / 'build/t_split'
FIX = """
.include "macros.inc"
.zerofill __DATA,__bss,fx,8,3
.text
next: adrp x9, fx@PAGE
    ldr x10, [x9, fx@PAGEOFF]
    movz x11, #0x7f4a, lsl #16
    movk x11, #0x7c15
    movk x11, #0x9e37, lsl #48
    movk x11, #0x79b9, lsl #32
    add x10, x10, x11
    str x10, [x9, fx@PAGEOFF]
    eor x10, x10, x10, lsr #31
    mul x10, x10, x11
    eor x10, x10, x10, lsr #29
    ret
FN _arc4random
    str x30, [sp, #-16]!
    bl next
    lsr x0, x10, #32
    ldr x30, [sp], #16
    ret
FN _arc4random_uniform
    str x30, [sp, #-16]!
    bl next
    lsr x10, x10, #32
    mul x0, x10, x0
    lsr x0, x0, #32
    ldr x30, [sp], #16
    ret
FN _arc4random_buf
    str x30, [sp, #-16]!
1:  cbz x1, 2f
    bl next
    lsr x10, x10, #40
    strb w10, [x0], #1
    sub x1, x1, #1
    b 1b
2:  ldr x30, [sp], #16
    ret
"""
# hunger and fire, a fall, a blast, mobs of the night that hunt, animals, arrows, things to pick up, potions, a death
SCENES = {
    'mobs': ['mode 0', '/time set midnight', '/difficulty hard', '/summon zombie 5 64 0', '/summon skeleton -8 64 3', '/summon spider 0 64 9', '/summon creeper 9 64 9', '/summon cow 2 64 -4', 'run 600'],
    'body': ['mode 0', '/give @s stone 40', '/effect give @s poison 10 1', '/effect give @s hunger 60 40', '/summon item 1 64 1 {Item:{id:"minecraft:diamond",count:3}}', '/summon experience_orb 2 64 1 {Value:30}',
             '/summon arrow 1 66 0 {pickup:1b}', 'put 0.5 80 0.5 10 20', 'run 200', '/summon tnt 3 64 0 {fuse:10}', '/summon wolf 4 64 4', 'put 3.5 64 3.5 0 0', 'run 300'],
    'end': ['mode 0', '/time set noon', '/summon warden 4 64 0', '/summon pufferfish 1 64 1', 'run 400', 'mode 3', 'run 60', 'mode 1', '/summon zombie 3 64 0', 'run 100'],
}


def main():
    import e2e_serve as E
    os.chdir(ROOT)
    OUT.mkdir(parents=True, exist_ok=True)
    E.SRC = None
    E.build()
    text = (E.OUT / 'serve.map').read_text(errors='replace')       # what the test game was linked from
    objs = [p for p in E.OUT.glob('*.o') if f'/{p.name}\n' in text or f' {p.name}\n' in text]
    (OUT / 'fix.s').write_text(FIX)
    new = {}
    for s in sorted(pathlib.Path(sys.argv[1]).glob('*.s')):
        new[s.stem] = OUT / f'{s.stem}.new.o'
        subprocess.run(['clang', '-arch', 'arm64', '-I', 'src/inc', '-I', 'src', '-I', 'build/gen', '-Wa,-defsym,HARNESS=1', '-c', s, '-o', new[s.stem]], check=True)
    subprocess.run(['clang', '-arch', 'arm64', '-I', 'src/inc', '-c', OUT / 'fix.s', '-o', OUT / 'fix.o'], check=True)
    for name, files in (('old', objs), ('new', [new.get(o.stem, o) for o in objs])):
        subprocess.run(['clang', '-arch', 'arm64', *files, OUT / 'fix.o', '-o', OUT / name, *E.LIBS], check=True, stderr=subprocess.DEVNULL)

    def play(job):
        which, scene = job
        r = subprocess.run([OUT / which, '50'], input='\n'.join(SCENES[scene] + ['quit', '']), capture_output=True, text=True)
        return [line for line in r.stdout.splitlines() if not line.startswith('port')]
    jobs = [(w, s) for s in SCENES for w in ('old', 'old', 'new')]
    with ThreadPoolExecutor(5) as pool:
        runs = list(pool.map(play, jobs))
    bad = 0
    for i, scene in enumerate(SCENES):
        a, again, b = runs[3 * i:3 * i + 3]
        sums = [line for line in a if line.startswith('sum')]
        k = next((k for k, (x, y) in enumerate(zip(a + ['-'], b + ['-'])) if x != y), None)
        ok = a == again and a == b and len(sums) > 10
        bad += not ok
        print('ok  ' if ok else 'FAIL', scene, len(sums), 'sums,', 'a run repeats itself' if a == again else 'THE OLD ONE DOES NOT REPEAT ITSELF', '' if a == b else f'first difference: {a[k:k+1]} {b[k:k+1]}')
        print('     ', ' | '.join(line for line in a if not line.startswith('sum'))[:300], '|', sums[-1] if sums else a[-3:])
    sys.exit(1 if bad else 0)


main()
