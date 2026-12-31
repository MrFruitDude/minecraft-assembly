#!/usr/bin/env python3
"""Writes the inputs of Horizon's own spawn probes to build/oracle2-in/, from the case generators of
its harnesses in reference/horizon/tools (imported, never changed). run.sh calls it; the answers are
made by oracle2-client's group `probes`. usage: harness.py RESOURCES OUTDIR"""
import json
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'reference/horizon/tools'))
import test_natural_spawn_parity as natural  # noqa: E402
import test_spawn_chunk_order_parity as order  # noqa: E402
import test_spawn_rules_parity as rules  # noqa: E402

resources, out = Path(sys.argv[1]), Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)

entity_types = json.loads((resources / 'entity-types.json').read_text())
types = sorted(t for t, v in entity_types.items() if 'attributes' in v and t.split(':')[1] not in rules.SKIPPED)
cases = []
for i, line in enumerate(rules.corpus(types)):
    kind, k = line.split(' ', 1)[0].split('/')[1:3]
    if kind == 'border' or kind == 'slime-chunk' and int(k) >= 120:
        continue
    # One of a scenario's three draws of reason and seed, in turn.
    if kind in rules.SCENARIOS and int(k) != (i // 3) % 3:
        continue
    cases.append(line)
cases += rules.empty_spawn_cases() + rules.obstruction_cases(types)
(out / 'rules.txt').write_text(''.join(c + '\n' for c in cases), encoding='utf-8')

scripted = len(list(order.scripted()))
walks = order.CASES[:scripted] + [(sim, ops[:60]) for sim, ops in (order.CASES[scripted + 4], order.CASES[-2])]
(out / 'order.jsonl').write_text(''.join(json.dumps({'sim': s, 'ops': o}) + '\n' for s, o in walks), encoding='utf-8')

picked = {'chunk': (100, 30), 'pos': (75, 90), 'target': (75, 50), 'gen': (50, 30)}
worlds = []
for line in natural.corpus():
    kind, k = line.split(' ', 1)[0].split('/')[:2]
    count, step = picked.get(kind, (0, 1))
    if count and int(k) % step == 0 and int(k) // step < count:
        worlds.append(line)
(out / 'natural.txt').write_text(''.join(w + '\n' for w in worlds), encoding='utf-8')
print(f'harness: {len(cases)} rule cases, {len(walks)} walks with '
      f'{sum(o[0] == "pass" for _, ops in walks for o in ops)} passes, {len(worlds)} worlds')

# ProjWorld, what the game answers a flying projectile, is private to the game: src/client/projectile.rs
# includes these lines of it.
source = (Path(__file__).resolve().parents[2] / 'reference/horizon/crates/horizon-client/src/game/mobs/creatures/projectile_world.rs').read_text()
start, end = source.index('pub(crate) struct ProjWorld'), source.index('impl Game<')
(out / 'proj_world.rs').write_text(source[start:end])

# Boat ticks are private to the game too: src/client/boat.rs includes these functions of it, unchanged.
import re  # noqa: E402

game = Path(__file__).resolve().parents[2] / 'reference/horizon/crates/horizon-client/src/game/entities'


def cut(text, name, indent=''):
    """The function `name` with its body, up to the closing brace on its own indentation."""
    found = re.search(rf'^{indent}(pub\([a-z: ]+\) )?fn {name}\b', text, re.M)
    end = text.index(f'\n{indent}}}\n', found.start())
    return text[found.start():end] + f'\n{indent}}}\n'


boats = (game / 'boats/mod.rs').read_text()
free = ['paddle_push', 'powder_snow_stuck', 'cell_ranges', 'outside_cells', 'reached_cells']
methods = ['fluid_height', 'fluid_height_of', 'fluid_height_in', 'water_level_above', 'boat_status',
           'boat_ground_friction', 'vehicle_fall_reset', 'boat_fall', 'tick_boat', 'tick_boat_paddles',
           'boat_stuck_in_blocks']
text = ''.join(cut(boats, f) for f in free)
text += 'impl Game<'"'"'_> {\n' + ''.join(cut(boats, f, '    ') for f in methods) + '}\n'
pushed = 'trait Pushed: EntityRules {\n    fn bounds(&self) -> Aabb;\n    fn position(&self) -> Vec3;\n'
pushed += '    fn fluid_eye_y(&self) -> f64;\n    fn velocity_mut(&mut self) -> &mut Vec3;\n'
pushed += cut((game / 'entity.rs').read_text(), 'push_by_fluid', '    ') + '}\n'
text += pushed
text = text.replace('crate::motion::', 'horizon_client::motion::').replace('super::Audio', 'Audio')
(out / 'boat_cut.rs').write_text(text)

# Minecarts likewise, for src/client/cart.rs.
carts, moves = (game / 'minecarts.rs').read_text(), (game / 'minecart_moves.rs').read_text()
methods = ['rail_block', 'rail_pos', 'max_speed', 'cart_max_speed', 'natural_slowdown', 'move_along_track',
           'come_off_track', 'push_from_ticked_cart', 'tick_cart', 'push_from_cart']
text = 'impl Game<'"'"'_> {\n' + ''.join(cut(carts, f, '    ') for f in methods)
text += ''.join(cut(moves, f, '    ') for f in ['move_cart', 'move_cart_once']) + '}\n'
text += pushed
(out / 'cart_cut.rs').write_text(text.replace('crate::motion::', 'horizon_client::motion::'))

# The rider of a horse, for src/client/horse.rs.
mounts = (game.parent / 'mobs/mounts.rs').read_text()
text = ''.join(cut(mounts, f) for f in ['steering_item', 'dismounts_underwater', 'turned', 'seat_of'])
text += 'impl Game {\n' + ''.join(cut(mounts, f, '    ') for f in ['jumps', 'charge_mount_jump', 'tick_mount_riding']) + '}\n'
(out / 'horse_cut.rs').write_text(text)

# The other mounts, the seat and where a rider gets off, for src/client/mounts.rs.
text = ''.join(cut(mounts, f) for f in ['steering_item', 'dismounts_underwater', 'turned', 'seat_of'])
text += mounts[mounts.index('struct Mount {'):mounts.index('/// `AbstractBoat.getDismountLocationForPassenger`: out of')]
text += ''.join(cut(mounts, f) for f in ['escape_vector', 'strider_dismount_location'])
text += "impl Game<'_> {\n" + ''.join(cut(mounts, f, '    ') for f in [
    'jumps', 'charge_mount_jump', 'rider_eyes_in_water', 'tick_mount_riding', 'position_rider', 'dismount_mount',
    'mount_player_dismount'])
text += ''.join(cut(boats, f, '    ') for f in ['fluid_height_of', 'fluid_height_in'])
anchor = (game.parent / 'blocks/respawn_anchor.rs').read_text()
text += ''.join(cut(anchor, f, '    ') for f in ['block_collision_shape', 'block_collision_shape_in', 'can_dismount_to']) + '}\n'
(out / 'mount_cut.rs').write_text(text.replace('log::warn!', 'eprintln!'))

# The mace's smash, for src/client/enchfx.rs.
mace = (game.parent / 'items/mace.rs').read_text()
text = ''.join(re.findall(r'^const KNOCKBACK_(?:RADIUS|POWER): .*\n', mace, re.M))
text += ''.join(cut(mace, f) for f in ['stack_smash_damage', 'smash_push'])
(out / 'mace_cut.rs').write_text(re.sub(r'^(?:pub\([a-z: ]+\) )?fn ', 'pub fn ', text, flags=re.M))
