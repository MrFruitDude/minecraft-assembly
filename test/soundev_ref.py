"""Expected values for t_soundev.s, worked out apart from the assembly. Standard library only.

  soundev_ref.py ref DIR OUT    what the sounds.json of the install at DIR means, and the level events
  soundev_ref.py fakes OUT      made-up installs OUT/good, OUT/bad0, OUT/bad1, ... (no Mojang files)

Rules are read from Horizon's source where that is a table (reference/horizon). OUT must be below build/:
the first file holds names from the player's own assets.
"""
import hashlib, json, math, os, re, struct, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CRATES = os.path.join(ROOT, "reference/horizon/crates")
SOURCES = ["master", "music", "record", "weather", "block", "hostile", "neutral", "player", "ambient", "voice", "ui"]


def f32(x):
    return struct.unpack("<f", struct.pack("<f", x))[0]


class Lr:
    """java.util.Random"""

    def __init__(self, seed):
        self.s = (seed ^ 0x5DEECE66D) & ((1 << 48) - 1)

    def next(self, bits):
        self.s = (self.s * 0x5DEECE66D + 11) & ((1 << 48) - 1)
        v = self.s >> (48 - bits)
        return v - (1 << bits) if v >> (bits - 1) else v

    def long(self):
        return ((self.next(32) << 32) + self.next(32)) & ((1 << 64) - 1)

    def bound(self, n):
        if n & (n - 1) == 0:
            return (n * (self.next(32) >> 1 & 0x7FFFFFFF)) >> 31
        while True:
            u = self.next(32) >> 1 & 0x7FFFFFFF
            r = u % n
            if u - r + n - 1 < 1 << 31:
                return r

    def float(self):
        return (self.next(32) >> 8 & 0xFFFFFF) / (1 << 24)

    def double(self):
        a = self.next(32) >> 6 & (1 << 26) - 1
        return ((a << 27) + (self.next(32) >> 5 & (1 << 27) - 1)) / (1 << 53)


def category_rules():
    """The if/else chain of settings.rs sound_source as [(test, source)]."""
    text = open(os.path.join(CRATES, "horizon-client-render/src/settings.rs")).read()
    body = text[text.index("pub fn sound_source"):]
    body = body[:body.index("\n}\n")]
    body = re.sub(r"//[^\n]*", "", body)
    hostile = re.findall(r'"([a-z_]+)"', body[body.index("HOSTILE"):body.index("];")])
    chain = body[body.index("];") + 2:]
    rules = []
    for cond, result in re.findall(r"if (.*?) \{\s*index\(\"(\w+)\"\)\s*\}", chain, re.S):
        if "HOSTILE" in cond or "split" in cond or "let " in cond:
            break
        if cond.startswith("matches!"):
            names = re.findall(r'"([^"]+)"', cond)
            rules.append(([("==", n) for n in names], result))
        else:
            terms = re.findall(r'e == "([^"]+)"', cond), re.findall(r'e\.starts_with\("([^"]+)"\)', cond)
            rules.append(([("==", n) for n in terms[0]] + [("^", n) for n in terms[1]], result))
    return hostile, rules


def category(name, hostile, rules):
    e = name.removeprefix("minecraft:")
    for terms, source in rules:
        if any(e == t if op == "==" else e.startswith(t) for op, t in terms):
            return SOURCES.index(source)
    m = re.match(r"entity\.([^.]*)", e)
    if m:
        return SOURCES.index("hostile" if m[1] in hostile else "neutral")
    return 0


def load(folder):
    index = json.load(open(os.path.join(folder, "assets/indexes/36.json")))["objects"]
    h = index["minecraft/sounds.json"]["hash"]
    return index, json.load(open(os.path.join(folder, "assets/objects", h[:2], h)))


def full(name):
    return name if ":" in name else "minecraft:" + name


def table(folder):
    index, sounds = load(folder)
    events = {}
    for key, value in sounds.items():
        entries = []
        for s in value.get("sounds", []):
            if isinstance(s, str):
                s = {"name": s}
            name, event = full(s["name"]), s.get("type") == "event"
            space, path = name.split(":", 1)
            asset = None if event else index.get(f"{space}/sounds/{path}.ogg")
            entries.append(dict(name=name, event=event, asset=asset, vol=f32(s.get("volume", 1)), pitch=f32(s.get("pitch", 1)),
                                weight=s.get("weight", 1), att=s.get("attenuation_distance", 16),
                                stream=bool(s.get("stream", False)), preload=bool(s.get("preload", False))))
        events[full(key)] = entries

    done = {}

    def total(name, path=()):
        if name in path or name not in events:
            return 0
        if name not in done:
            t = 0
            for e in events[name]:
                e["w"] = total(e["name"], path + (name,)) if e["event"] else e["weight"] if e["asset"] else 0
                t += e["w"]
            done[name] = t
        return done[name]

    for name in events:
        total(name)
    return events, done


def pick(events, totals, name, engine):
    r = Lr(engine.long())
    vol = pitch = 1.0
    stream = False
    while totals.get(name, 0):
        n = r.bound(totals[name])
        for e in events[name]:
            n -= e["w"]
            if n < 0:
                break
        vol, pitch, stream = f32(e["vol"] * vol), f32(e["pitch"] * pitch), stream or e["stream"]
        if not e["event"]:
            return e, vol, pitch, stream
        name = e["name"]
    return None


def level_cases(hostile, rules, eye):
    """(event, data, name, source or None, volume, pitch rule, how)"""
    text = open(os.path.join(CRATES, "horizon-client/src/game.rs")).read()
    a = text.index("let sound = match id {")
    names = text[a:text.index("_ => None", a)]
    pitches = text[text.index("let pitch = match id {", a):text.index("_ => 1.0", a)]
    one, two = lambda r: r.float(), lambda r: f32(r.float() - r.float())
    forms = [("* 0.8", lambda r: f32(f32(2.6) + f32(two(r) * f32(.8)))),
             ("* 0.1 + 0.9", lambda r: f32(f32(one(r) * f32(.1)) + f32(.9))),
             ("0.8 +", lambda r: f32(f32(.8) + f32(one(r) * f32(.3)))),
             ("0.2", lambda r: f32(f32(two(r) * f32(.2)) + 1))]
    C, B = forms[3][1], forms[1][1]
    rule = {}
    pitches = re.sub(r"//[^\n]*", "", pitches)
    for arm in re.finditer(r"((?:\d{4}(?:\.\.=\d{4})?[\s|]*)+)=>(.*?)(?=\n\s+\d{4}|\Z)", pitches, re.S):
        form = next(f for key, f in forms if key in arm[2])
        for lo, hi in re.findall(r"(\d{4})(?:\.\.=(\d{4}))?", arm[1]):
            for i in range(int(lo), int(hi or lo) + 1):
                rule[i] = form
    plain = lambda r: 1.0
    cases = []
    for ids, name, volume in re.findall(r"([\d |]+) => Some\(\(\s*\"([^\"]+)\",\s*([\d.]+),?\s*\)\)", names):
        for i in re.findall(r"\d+", ids):
            cases.append((int(i), 7, name, None, float(volume), rule.get(int(i), plain), ""))
    assert len(cases) == 39, len(cases)
    fast = lambda r: f32(1.2)
    wind = lambda r: f32(f32(.4) / f32(f32(one(r) * f32(.4)) + f32(.8)))
    m = lambda n: "minecraft:" + n
    cases += [
        (1000, 0, m("block.dispenser.dispense"), None, 1, plain, ""),
        (1001, 0, m("block.dispenser.fail"), None, 1, fast, ""),
        (1002, 0, m("block.dispenser.launch"), None, 1, fast, ""),
        (1004, 0, m("entity.firework_rocket.shoot"), None, 1, fast, ""),
        (1018, 0, m("entity.blaze.shoot"), None, 2, C, ""),
        (1049, 0, m("block.crafter.craft"), None, 1, plain, ""),
        (1050, 0, m("block.crafter.fail"), None, 1, plain, ""),
        (1051, 0, m("entity.wind_charge.throw"), "block", .5, wind, ""),
        (1032, 0, m("block.portal.travel"), "ambient", .25, lambda r: f32(f32(one(r) * f32(.4)) + f32(.8)), "relative"),
        (1023, 0, m("entity.wither.spawn"), "hostile", 1, plain, "global"),
        (1028, 0, m("entity.ender_dragon.death"), "hostile", 5, plain, "global"),
        (1038, 0, m("block.end_portal.spawn"), "hostile", 1, plain, "global"),
        (1500, 0, m("block.composter.fill"), None, 1, plain, ""),
        (1500, 1, m("block.composter.fill_success"), None, 1, plain, ""),
        (1505, 15, m("item.bone_meal.use"), None, 1, plain, ""),
        (2006, 1, m("entity.dragon_fireball.explode"), "hostile", 1, B, ""),
        (3000, 0, m("block.end_gateway.spawn"), None, 10, lambda r: f32(f32(1 + f32(two(r) * f32(.2))) * f32(.7)), ""),
        (3006, 5, m("block.sculk.charge"), None, 1, plain, ""),
        (3012, 0, m("block.trial_spawner.spawn_mob"), None, 1, C, ""),
        (3013, 1, m("block.trial_spawner.detect_player"), None, 1, C, ""),
        (3014, 0, m("block.trial_spawner.eject_item"), None, 1, C, ""),
        (3016, 0, m("block.vault.deactivate"), None, 1, C, ""),
        (3018, 0, m("block.cobweb.place"), None, 1, C, ""),
        (3019, 1, m("block.trial_spawner.detect_player"), None, 1, C, ""),
        (3020, 0, m("block.trial_spawner.ominous_activate"), None, f32(.3), C, ""),
        (3020, 1, m("block.trial_spawner.ominous_activate"), None, 1, C, ""),
        (3021, 0, m("block.trial_spawner.spawn_item"), None, 1, C, ""),
    ]
    out = b""
    count = 0
    x, y, z = -7, 70, 4

    def add(event, data, name, cat, vol, pitch, pos, flags=0):
        nonlocal out, count
        out += struct.pack("<5iI96sIIff3d", event, x, y, z, data, name is not None, (name or "").encode(), cat, flags,
                           vol, pitch, *pos)
        count += 1

    middle = (x + .5, y + .5, z + .5)
    for event, data, name, source, vol, form, how in cases:
        cat = SOURCES.index(source) if source else category(name, hostile, rules)
        pos = middle
        if how == "relative":
            pos = (0, 0, 0)
        if how == "global":
            d = [a - b for a, b in zip(middle, eye)]
            n = sum(v * v for v in d) ** .5
            pos = tuple(e + v * (2 / n) for e, v in zip(eye, d))
        add(event, data, name, cat, vol, form(Lr(event)), pos, how == "relative")
    # Sculk charge: some draws make a sound, others do not
    for n in range(1, 12):
        r = Lr(3006)
        if r.float() < f32(f32(.3) + f32(n * f32(.1))):
            v = f32(f32(.15) + f32(f32(f32(.02) * (n * n)) * r.float()))
            p = f32(f32(.4) + f32(f32(f32(.3) * n) * r.float()))
            add(3006, n << 6 | 1, m("block.sculk.charge"), 4, v, p, middle)
        else:
            add(3006, n << 6 | 1, None, 0, 0, 0, middle)
    for event, data in [(2006, 0), (1504, 0), (2000, 3), (2002, 1), (2003, 0), (2004, 0), (2007, 1), (2008, 0), (2009, 0),
                        (2010, 1), (2011, 1), (2012, 1), (2013, 1), (2014, 1), (2015, 0), (2016, 0), (2017, 0), (2018, 0),
                        (2019, 1), (3002, 0), (3003, 0), (3004, 0), (3005, 0), (3009, 0), (3011, 0), (3017, 0), (0, 0),
                        (-1, 0), (99999, 0), (1003, 0)]:
        add(event, data, None, 0, 0, 0, middle)
    return count, out


def pans():
    """Where a mono voice is heard: (position, eye, yaw, pitch, max distance, left, right). OpenAL Soft's stereo panning
    with the values Horizon documents: 0.596 per side in front, 0.404 behind, all on one side from 60 degrees on."""
    r = Lr(99)
    span = lambda a: (r.float() * 2 - 1) * a
    fixed = [((0, 0, 8), 0, 0), ((0, 0, -8), 0, 0), ((8, 0, 0), 0, 0), ((-8, 0, 0), 0, 0), ((0, 8, 0), 0, 0), ((0, 0, 0), 0, 0),
             ((0, 0, 8), 90, 0), ((0, 0, 8), -90, 0), ((0, 0, 8), 180, 0), ((0, -8, 0), 0, 90), ((0, -8, 8), 0, 45),
             ((0, 0, 15.9), 0, 0), ((0, 0, 16), 0, 0), ((0, 0, 400), 0, 0)]
    rows = [(p, (0, 0, 0), yaw, pitch, 16) for p, yaw, pitch in fixed]
    for _ in range(200):
        eye = (span(3e4), 64 + span(60), span(3e4))
        rows.append((tuple(e + span(14) for e in eye), eye, span(400), span(90), 16 * (1 + r.bound(3))))
    out = b""
    for pos, eye, yaw, pitch, most in rows:
        y, p = math.radians(yaw), math.radians(pitch)
        ahead = (-math.sin(y) * math.cos(p), -math.sin(p), math.cos(y) * math.cos(p))
        right = (-math.cos(y), 0, -math.sin(y))
        up = (-math.sin(y) * math.sin(p), math.cos(p), math.cos(y) * math.sin(p))
        d = [f32(a) - b for a, b in zip(pos, eye)]
        n = math.sqrt(sum(v * v for v in d))
        dot = lambda v: sum(a * b for a, b in zip(d, v))
        if n:
            level = math.asin(max(-1, min(1, dot(up) / n)))
            turn = math.atan2(dot(right), dot(ahead))
        else:
            level = turn = 0
        if abs(turn) < math.pi / 2:
            turn = math.copysign(min(abs(turn) * 1.5, math.pi / 2), turn)
        side, front = math.sin(turn) * math.cos(level), math.cos(turn) * math.cos(level)
        gain = max(0, 1 - n / most)
        sides = [gain * (.5 + s * .5 * side + .0956608 * front) for s in (-1, 1)]
        out += struct.pack("<6d5f4x", *pos, *eye, yaw, pitch, most, *sides)
    return len(rows), out


def ref(folder, out):
    hostile, rules = category_rules()
    assert len(hostile) == 43 and len(rules) == 14, (len(hostile), len(rules))
    events, totals = table(folder)
    body = b""
    for i, (name, entries) in enumerate(events.items()):
        body += struct.pack("<96s3I", name.encode(), len(entries), totals[name], category(name, hostile, rules))
        for e in entries:
            a = e["asset"] or {"hash": "00" * 20, "size": 0}
            body += struct.pack("<I20sIffiiI", e["event"], bytes.fromhex(a["hash"]), a["size"], e["vol"], e["pitch"], e["w"],
                                e["att"], e["event"] | e["stream"] << 1 | e["preload"] << 2)
        engine = Lr(i)
        for _ in range(4):
            p = pick(events, totals, name, engine)
            if p:
                e, vol, pitch, stream = p
                body += struct.pack("<I20sffiI", 1, bytes.fromhex(e["asset"]["hash"]), vol, pitch, e["att"], stream)
            else:
                body += bytes(40)
    count, level = level_cases(hostile, rules, (10.5, 65.62, -3.25))
    with open(out, "wb") as f:
        npans, pan = pans()
        f.write(struct.pack("<4I", len(events), count, npans, 0) + body + level + pan)


def fake(folder, text, files):
    os.makedirs(os.path.join(folder, "assets/indexes"), exist_ok=True)
    data = text.encode()
    h = hashlib.sha1(data).hexdigest()
    os.makedirs(os.path.join(folder, "assets/objects", h[:2]), exist_ok=True)
    open(os.path.join(folder, "assets/objects", h[:2], h), "wb").write(data)
    objects = {"minecraft/sounds.json": {"hash": h, "size": len(data)}}
    for name in files:
        objects[f"minecraft/sounds/{name}.ogg"] = {"hash": hashlib.sha1(name.encode()).hexdigest(), "size": 100}
    json.dump({"objects": objects}, open(os.path.join(folder, "assets/indexes/36.json"), "w"))


def fakes(out):
    a, b, c, d, e = "block.stone.break", "block.stone.step", "block.stone.hit", "block.stone.fall", "block.stone.place"
    good = {
        a: {"sounds": ["one", {"name": "two", "weight": 3, "volume": .5}, {"name": "gone", "weight": 50}], "subtitle": "x", "extra": [1, {"a": []}]},
        b: {"sounds": [{"name": a, "type": "event", "weight": 9, "volume": .5, "pitch": 1.5, "stream": True}, "minecraft:three"], "subtitle": None},
        c: {"sounds": [{"name": c, "type": "event"}, {"name": "one", "attenuation_distance": 48, "type": "file", "stream": False}]},
        d: {"sounds": [{"name": b, "type": "event"}, {"name": "two", "preload": True, "volume": 2.5e-1}]},
        e: {"replace": True, "sounds": []},
        "ui.button.click": {"sounds": [{"name": "not.an.event", "type": "event"}, "other:one", {"name": "minecraft:deep/er", "weight": 7}]},
        "no.such.event": {"sounds": ["one"]},
    }
    fake(os.path.join(out, "good"), json.dumps(good, indent=1), ["one", "two", "three", "deep/er"])
    ok = '"%s":{"sounds":["one"]},' % a
    bad = ['"%s":{"sounds":[{"volume":1}]}', '"%s":{"sounds":[{"name":7}]}', '"%s":{"sounds":[{"name":"one","type":"music"}]}',
           '"%s":{"sounds":[{"name":"one","type":3}]}', '"%s":{"sounds":[{"name":"one","volume":0}]}',
           '"%s":{"sounds":[{"name":"one","pitch":-1}]}', '"%s":{"sounds":[{"name":"one","weight":0}]}', '"%s":{"sounds":{}}',
           '"%s":{"sounds":[7]}', '"%s":{"subtitle":7}', '"%s":7', '"%s":{"sounds":["one"', '"%s":{"sounds":["one', '"%s"']
    for i, text in enumerate(bad):
        fake(os.path.join(out, f"bad{i}"), "{" + ok + text % b + ("}" if text[-1] in "}7" else ""), ["one"])
    fake(os.path.join(out, f"bad{len(bad)}"), "[]", ["one"])
    print(len(bad) + 1)


if __name__ == "__main__":
    if sys.argv[1] == "ref":
        ref(*sys.argv[2:])
    else:
        fakes(sys.argv[2])
