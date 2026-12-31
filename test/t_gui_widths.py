#!/usr/bin/env python3
"""Works out the advance of every bitmap glyph from the player's jar, apart from src/text.s, for t_gui.s.
usage: uv run --no-project --with pillow python3 -I test/t_gui_widths.py <jar> build/t_gui/widths.bin
Output: u32 code point, u32 advance. Nothing of it belongs in the repository."""
import io, json, struct, sys, zipfile
from PIL import Image
z = zipfile.ZipFile(sys.argv[1])
out = {}
def load(name):
    for p in json.loads(z.read(f"assets/minecraft/font/{name}.json"))["providers"]:
        if p["type"] == "reference":
            if p.get("filter", {}).get("uniform") is not True:
                load(p["id"].split(":")[-1])
        elif p["type"] == "space":
            for c, a in p["advances"].items():
                out.setdefault(ord(c), int(a))
        elif p["type"] == "bitmap":
            im = Image.open(io.BytesIO(z.read("assets/minecraft/textures/" + p["file"].split(":")[-1]))).convert("RGBA")
            rows = p["chars"]
            cw, ch = im.width // len(rows[0]), im.height // len(rows)
            mine = {}
            for r, row in enumerate(rows):
                for c, char in enumerate(row):
                    if char == "\0":
                        continue
                    box = im.crop((c * cw, r * ch, (c + 1) * cw, (r + 1) * ch)).getchannel("A").getbbox()
                    used = box[2] if box else 0
                    mine[ord(char)] = int(0.5 + used * p.get("height", 8) / ch) + 1
            for k, v in mine.items():
                out.setdefault(k, v)
load("default")
open(sys.argv[2], "wb").write(b"".join(struct.pack("<II", k, v) for k, v in sorted(out.items())))
print(len(out), "glyphs")
