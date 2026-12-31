"""Checks build/t_book/dump.txt (written by test/t_book.s) against the recipes in the player's own jar: which
recipes are in which tab, together in one button, and in which order. Rules: recipe_book.rs and
java_hash_map.rs of reference/horizon.
    python3 -I test/book_ref.py [client.jar]"""
import glob, json, os, sys, zipfile

SPECIAL = ("crafting_special", "crafting_decorated_pot", "brewing")
TABS = {0: (2, 0, 3, 1), 1: (2, 0, 3, 1), 3: (4, 5, 6), 4: (7, 8), 5: (9,)}


def jar():
    if len(sys.argv) > 1:
        return sys.argv[1]
    root = os.path.expanduser("~/Library/Application Support/minecraft/versions")
    found = [p for p in glob.glob(root + "/*26.4.1*/*.jar")
             if any(n.startswith("data/minecraft/recipe/") for n in zipfile.ZipFile(p).namelist())]
    return found[0] if found else None


def category(r):
    kind, cat = r["type"].split(":")[-1], r.get("category", "misc")
    if kind.startswith("crafting_"):
        return {"building": 0, "redstone": 1, "equipment": 2}.get(cat, 3)
    if kind == "smelting":
        return {"food": 4, "blocks": 5}.get(cat, 6)
    if kind == "blasting":
        return 7 if cat == "blocks" else 8
    return 9 if kind == "smoking" else None


def fits(r, extra, side):
    kind = r["type"].split(":")[-1]
    if kind == "crafting_shaped":
        rows = r["pattern"]                                 # empty borders do not count
        wide = [i for row in rows for i, c in enumerate(row) if c != " "]
        high = [i for i, row in enumerate(rows) if row.strip()]
        return high[-1] - high[0] < side and max(wide) - min(wide) < side
    if kind == "crafting_shapeless":
        return len(r["ingredients"]) <= side * side
    if kind == "crafting_transmute":
        return 1 + extra <= side * side
    if kind == "crafting_imbue":
        return side == 3
    return True


def main():
    path = jar()
    if not path or not os.path.exists("build/t_book/dump.txt"):
        print("SKIP: no jar with recipes or no dump")
        return 0
    z = zipfile.ZipFile(path)
    names = sorted(n for n in z.namelist() if n.startswith("data/minecraft/recipe/") and n.endswith(".json"))
    shown, of = [], []              # display -> (recipe, materials); recipe -> its displays
    for n in names:
        r = json.loads(z.read(n))
        kind = r["type"].split(":")[-1]
        first = len(shown)
        if kind == "crafting_transmute":
            c = r.get("material_count", {"min": 1, "max": 1})
            low, high = (c, c) if isinstance(c, int) else (c.get("min", 1), c.get("max", 1))
            shown += [(r, k) for k in range(low, high + 1)]
        elif not kind.startswith(SPECIAL):
            shown.append((r, 0))
        of.append(range(first, len(shown)))
    order = list(range(len(shown)))
    learned, bad, lines = [], 0, 0
    for line in open("build/t_book/dump.txt"):
        if line.startswith("-76 "):                         # one more recipe, one by one
            learned += of[int(line.split()[1])]
            cap = 16
            while len(learned) > cap * 3 // 4:
                cap *= 2
            order = sorted(learned, key=lambda d: d & (cap - 1))    # stable: arrival order in a bucket
            continue
        head, body = line.split(":")
        kind, tab = map(int, head.split())
        got = [list(map(int, b.split())) for b in body.split(";")[:-1]]
        side = 2 if kind == 0 else 3
        want = []
        for c in TABS[kind] if tab == 255 else (tab,):
            groups, found = {}, []
            for d in order:
                r, extra = shown[d]
                if category(r) != c:
                    continue
                g = r.get("group") or None
                if g is not None and g in groups:
                    groups[g].append(d)
                else:
                    found.append([d])
                    if g is not None:
                        groups[g] = found[-1]
            for f in found:
                f = [d for d in f if fits(*shown[d], side)]
                if f:
                    want.append(f)
        lines += 1
        if got != want:
            bad += 1
            at = next((i for i, (a, b) in enumerate(zip(got, want)) if a != b), min(len(got), len(want)))
            print("menu", kind, "tab", tab, "button", at, "of", len(got), len(want), got[at:at + 1], want[at:at + 1])
    print("book_ref:", len(shown), "displays,", lines, "tabs,", len(learned), "learned one by one,", bad, "wrong")
    return bad != 0


sys.exit(main())
