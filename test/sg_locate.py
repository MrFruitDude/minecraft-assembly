#!/usr/bin/env python3
"""Turns the answers of a real server to /locate, recorded by test/sg_server.py, into build/t_sg/located.bin for
test/t_structloc.s. Run: python3 -I test/sg_locate.py"""
import json, re, struct
from pathlib import Path
out = b''
for f in sorted(Path('build/t_sg').glob('located_*.json')):
    rows = json.loads(f.read_text())
    for dim in ('overworld', 'the_nether', 'the_end'):
        for name, d, x, z, _ in rows:
            if d == dim:
                out += struct.pack('<q4i64s', int(re.search(r'-?\d+', f.name)[0]), ('overworld', 'the_nether', 'the_end').index(d), x, z, 0, name.encode())
Path('build/t_sg/located.bin').write_bytes(out)
print(len(out) // 88, 'answers')
