#!/usr/bin/env python3
"""entity-models.json (+ mob-data.json) -> SEC_ENTMODELS. Layout: docs/PARITY-entmodel.md.

usage: entmodel.py entity-models.json [mob-data.json] -o out.bin
       entmodel.py --made-up -o out.bin       invented boxes for tests without a game install
Only the standard library. The input comes from VanillaEntityModelExporter and
VanillaMobDataExporter on the player's own game, so the output belongs in build/ only.
"""
import json
import struct
import sys

MAGIC, VERSION, HEADER = 0x4D544E45, 1, 128
MAX_PARTS = 47          # entmodel.s keeps slot 47 as the dummy for missing parts
TARGETS = {"position": 0, "rotation": 1, "scale": 2}
INTERP = {"linear": 0, "catmullrom": 1}


class Strings:
    def __init__(self):
        self.data, self.at = bytearray(b"\0"), {"": 0}

    def add(self, s):
        if s not in self.at:
            self.at[s] = len(self.data)
            self.data += s.encode() + b"\0"
        return self.at[s]


def flatten(part, name, parent, out):
    """Preorder, children by name (mobs/mod.rs sorts them the same way)."""
    i = len(out)
    out.append((name, parent, part))
    for child in sorted(part["children"]):
        flatten(part["children"][child], child, i, out)


def build(models, animations):
    strings, names = Strings(), {}
    part_blob, quad_blob, model_rows, seen = bytearray(), bytearray(), [], {}
    nparts = nquads = 0

    def name_index(n):
        return names.setdefault(n, len(names))

    for key in sorted(models, key=lambda k: k.removeprefix("minecraft:").encode()):
        root = models[key]
        parts = []
        # A child called root takes the name from the outer part (mobs/anim.rs Poses).
        flatten(root, None if "root" in root["children"] else "root", -1, parts)
        if len(parts) > MAX_PARTS:
            sys.exit(f"{key}: {len(parts)} parts, limit {MAX_PARTS}")
        shape = json.dumps(root, sort_keys=True)
        if shape not in seen:
            seen[shape] = nparts
            for name, parent, p in parts:
                polys, normals = p["polygons"], p["normals"]
                if len(polys) != len(normals) or len(polys) > 0xFFFF:
                    sys.exit(f"{key}/{name}: {len(polys)} quads, {len(normals)} normals")
                part_blob += struct.pack(
                    "<9fHhIHH", *p["pose"], 0xFFFF if name is None else name_index(name),
                    parent, nquads, len(polys), 0)
                for quad, normal in zip(polys, normals):
                    if len(quad) != 4:
                        sys.exit(f"{key}/{name}: a polygon with {len(quad)} corners")
                    for x, y, z, u, v in quad:
                        quad_blob += struct.pack("<5f", x / 16, y / 16, z / 16, u, v)
                    quad_blob += struct.pack("<4f", *normal, 0)
                nquads += len(polys)
            nparts += len(parts)
        model_rows.append((strings.add(key.removeprefix("minecraft:")), len(parts), seen[shape]))

    anim_rows, chan_blob, key_blob, nchans, nkeys = [], bytearray(), bytearray(), 0, 0
    for key in sorted(animations, key=str.encode):
        a, first = animations[key], nchans
        for bone in a["bones"]:
            for channel in a["bones"][bone]:
                frames = channel["keyframes"]
                chan_blob += struct.pack("<HBBIII", name_index(bone), TARGETS[channel["target"]],
                                         0, nkeys, len(frames), 0)
                for time, pre, post, how in frames:
                    key_blob += struct.pack("<7fI", time, *pre, *post, INTERP[how])
                nkeys += len(frames)
                nchans += 1
        anim_rows.append((strings.add(key), a["length"], int(a["looping"]), first, nchans - first))

    name_blob = b"".join(struct.pack("<I", strings.add(n)) for n in names)
    model_blob = b"".join(struct.pack("<IIII", s, n, first, 0) for s, n, first in model_rows)
    anim_blob = b"".join(struct.pack("<IfIIIIII", *row, 0, 0, 0) for row in anim_rows)
    out, table = bytearray(HEADER), []
    for count, blob in ((len(model_rows), model_blob), (nparts, part_blob), (nquads, quad_blob),
                        (len(names), name_blob), (len(anim_rows), anim_blob),
                        (nchans, chan_blob), (nkeys, key_blob),
                        (len(strings.data), strings.data)):
        out += b"\0" * (-len(out) % 16)
        table += [count, len(out)]
        out += blob
    struct.pack_into("<II16I", out, 0, MAGIC, VERSION, *table)
    return bytes(out + b"\0" * (-len(out) % 16)), table


def box(x, y, z, w, h, d):
    """Six quads of a made-up box, each with the whole texture on it."""
    c = lambda i, j, k: (x + w * i, y + h * j, z + d * k)
    faces = [((0, -1, 0), [(1, 0, 1), (0, 0, 1), (0, 0, 0), (1, 0, 0)]),
             ((0, 1, 0), [(1, 1, 0), (0, 1, 0), (0, 1, 1), (1, 1, 1)]),
             ((-1, 0, 0), [(0, 0, 0), (0, 0, 1), (0, 1, 1), (0, 1, 0)]),
             ((0, 0, -1), [(1, 0, 0), (0, 0, 0), (0, 1, 0), (1, 1, 0)]),
             ((1, 0, 0), [(1, 0, 1), (1, 0, 0), (1, 1, 0), (1, 1, 1)]),
             ((0, 0, 1), [(0, 0, 1), (1, 0, 1), (1, 1, 1), (0, 1, 1)])]
    uv = [(1, 0), (0, 0), (0, 1), (1, 1)]
    return ([[[*c(*q), *t] for q, t in zip(qs, uv)] for _, qs in faces], [n for n, _ in faces])


def made_up():
    """Invented shapes with the part names the pose code looks for. No vanilla numbers."""
    def part(at=(0, 0, 0), shape=None, scale=1.0, **children):
        polys, normals = box(*shape) if shape else ([], [])
        return {"pose": [*at, 0, 0, 0, scale, scale, scale], "polygons": polys,
                "normals": normals, "children": children}

    def biped():
        return part(head=part((0, 1, 0), (-3, -6, -3, 6, 6, 6), hat=part()),
                    body=part((0, 1, 0), (-3, 0, -1, 6, 10, 2)),
                    right_arm=part((-4, 3, 0), (-2, -1, -1, 2, 10, 2)),
                    left_arm=part((4, 3, 0), (0, -1, -1, 2, 10, 2)),
                    right_leg=part((-1, 11, 0), (-1, 0, -1, 2, 13, 2)),
                    left_leg=part((1, 11, 0), (-1, 0, -1, 2, 13, 2)))

    def beast():
        legs = {f"{s}_{e}_leg": part((x, 14, z), (-1, 0, -1, 2, 10, 2))
                for s, x in (("right", -3), ("left", 3)) for e, z in (("front", -5), ("hind", 5))}
        return part(head=part((0, 9, -7), (-3, -3, -5, 6, 6, 5)),
                    body=part((0, 7, 0), (-4, 0, -7, 8, 7, 14)), **legs)

    models = {"zombie#main": biped(), "player#main": biped(), "pig#main": beast(),
              "pig_baby#main": beast(), "slime#main": part(cube=part((0, 0, 0), (-3, 17, -3, 6, 6, 6)))}
    key = lambda t, v: [t, [0, v, 0], [0, v, 0], "linear"]
    return models, {"Test.BOB": {"length": 1.0, "looping": True, "bones": {
        "head": [{"target": "position", "keyframes": [key(0, 0), key(0.5, 2), key(1, 0)]}]}}}


def main(argv):
    if "-o" not in argv:
        sys.exit(__doc__)
    at = argv.index("-o")
    out, inputs = argv[at + 1], argv[:at] + argv[at + 2:]
    if inputs == ["--made-up"]:
        models, animations = made_up()
    else:
        with open(inputs[0], encoding="utf-8") as f:
            models = json.load(f)
        animations = {}
        if len(inputs) > 1:
            with open(inputs[1], encoding="utf-8") as f:
                animations = json.load(f)["animations"]
    data, t = build(models, animations)
    with open(out, "wb") as f:
        f.write(data)
    print(f"{out}: {t[0]} models, {t[2]} parts, {t[4]} quads, {t[6]} names, {t[8]} animations, "
          f"{t[12]} keyframes, {len(data)} bytes")


if __name__ == "__main__":
    main(sys.argv[1:])
