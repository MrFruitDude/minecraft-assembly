#!/usr/bin/env python3
"""Store read-only build data compressed on disk: tools/squeeze.py DIR...
macOS decompresses it on reading, so programs see the same bytes. Skips files that
changed in the last hour, programs, archives, links and small files. Checks every
copy byte for byte before it takes the original's place.
Usage: python3 tools/squeeze.py DIR...
--young DIR...: only pictures, objects, source copies and logs, from ten minutes on.
Undo before timing anything:  tools/squeeze.py --undo DIR..."""
import filecmp, os, stat, subprocess, sys, time
SKIP = ('.jar', '.zip', '.gz', '.png', '.ogg', '.o', '.dylib', '.wasm', '.xz', '.zst')
UF_COMPRESSED = 0x20
def main(a):
    age, skip = 3600, SKIP
    if a[:1] == ['--young']:    # pictures, objects and copies of source are written once: ten minutes are enough
        age, skip, a = 600, None, a[1:]
    undo = a[:1] == ['--undo']; progs = a[:1] == ['--programs']    # programs too: they run the same, but start slower the first time
    before = after = n = 0; now = time.time()
    for d in a[undo or progs:]:
        for root, dirs, files in os.walk(d):
            dirs[:] = [x for x in dirs if x not in ('.git', 'obj', 'lobj', 'tobj', 'good')]
            for f in files:
                p = os.path.join(root, f); s = os.lstat(p)
                if not stat.S_ISREG(s.st_mode) or s.st_nlink > 1 or f.endswith('.squeeze'): continue
                packed = bool(s.st_flags & UF_COMPRESSED)
                if undo != packed: continue
                if not undo and (s.st_size < 32768 or (s.st_mode & 0o111 and not progs) or (not f.endswith(('.bmp', '.o', '.s', '.log', '.json')) if skip is None else f.endswith(skip)) or now - s.st_mtime < age): continue
                t = p + '.squeeze'
                subprocess.run(['ditto', '--noclone', '--nohfsCompression' if undo else '--hfsCompression', p, t], check=True)
                u, s2 = os.lstat(t), os.lstat(p)
                if (s2.st_mtime, s2.st_size, s2.st_ino) != (s.st_mtime, s.st_size, s.st_ino) or not filecmp.cmp(p, t, shallow=False) \
                   or (not undo and u.st_blocks >= s.st_blocks * .9):
                    os.unlink(t); continue
                os.replace(t, p); n += 1; before += s.st_blocks * 512; after += u.st_blocks * 512
    print(f'{n} files, {before/1e6:.0f} -> {after/1e6:.0f} MB')
main(sys.argv[1:])
