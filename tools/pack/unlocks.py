"""What unlocks each recipe of the recipe book, from the jar's advancements under advancement/recipes/, as the
row mcasm/recipe_unlocks of the JSON section: u32 triples {recipe, kind, value} for _book_tick in src/book.s.
Kinds: 0 the inventory holds item `value`, 1 an item of tag `value`, 2 the player is in water, 3 at once,
4 at least `value` slots are in use. A recipe has a row for each way (the advancements' only OR group)."""
import json
import struct


def compile(x):
    at = {r['name']: i for i, r in enumerate(x.core['recipes'])}
    rows = []
    for name in x.names('data/minecraft/advancement/recipes/'):
        a = json.loads(x.read(name))
        if not a.get('rewards', {}).get('recipes'):
            continue        # the root of the tree
        ways = []
        for key, c in a.get('criteria', {}).items():
            trigger, cond = c['trigger'].split(':')[-1], c.get('conditions', {})
            if trigger == 'recipe_unlocked':
                continue
            if trigger == 'tick':
                ways.append((key, 3, 0))
            elif trigger == 'enter_block':
                assert cond == {'blocks': 'minecraft:water'}, name
                ways.append((key, 2, 0))
            else:
                assert trigger == 'inventory_changed', (name, trigger)
                if 'slots' in cond:
                    assert set(cond) == {'slots'} and set(cond['slots']) == {'occupied'}, name
                    ways.append((key, 4, cond['slots']['occupied']['min']))
                    continue
                assert set(cond) == {'items'} and len(cond['items']) == 1 and set(cond['items'][0]) == {'items'}, name
                v = cond['items'][0]['items']
                for one in [v] if isinstance(v, str) else v:
                    ways.append((key, 1, x.tag(1, one[1:])) if one.startswith('#') else (key, 0, x.item(one)))
        groups = a.get('requirements') or [[k] for k in a['criteria']]
        assert len(groups) == 1 and {w[0] for w in ways} <= set(groups[0]), name
        for recipe in a['rewards']['recipes']:
            rows += [(at[recipe], kind, value) for _, kind, value in ways]
    return b''.join(struct.pack('<3I', *r) for r in sorted(rows))
