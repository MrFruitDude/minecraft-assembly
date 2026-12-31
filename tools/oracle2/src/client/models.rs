//! mdl_quads.bin, mdl_select.bin, mdl_particle.bin and mdl_item.bin (docs/oracle/model.md).
use crate::{data::Data, out::Out, world::Resources};
use horizon_assets::{
    blockstate::Variant,
    item_model::{DisplayContext, ItemEnv, LayerContent, StackView},
    model::Direction,
    resource_source::ResourceRoot,
};
use horizon_client::{
    item_render::{ItemRenderer, LayerGeometry},
    models::StateModels,
    sprites::Sprites,
};
use horizon_core::position::BlockPos;
use horizon_world::registry::BlockStateId;
use std::{collections::BTreeMap, path::Path};

fn fnv(hash: u64, bytes: &[u8]) -> u64 {
    bytes.iter().fold(hash, |h, b| (h ^ u64::from(*b)).wrapping_mul(0x100_0000_01b3))
}
const START: u64 = 0xcbf2_9ce4_8422_2325;

fn bare(name: &str) -> &str {
    name.trim_start_matches("minecraft:")
}
fn turns(v: &Variant) -> u32 {
    let [x, y, z] = v.rotations.map(u32::from);
    x * 16 + y * 4 + z
}
fn variant_hash(hash: u64, v: &Variant) -> u64 {
    let hash = fnv(hash, bare(&v.model).as_bytes());
    fnv(hash, &[turns(v) as u8, u8::from(v.uv_lock)])
}

/// Bakes are kept by the hash of their name until about this many quads.
const QUADS: usize = 12000;

fn blocks(res: &Resources, root: &Path, dir: &str) {
    let resources = ResourceRoot::directory(root.to_path_buf());
    let facts: BTreeMap<String, serde_json::Value> =
        serde_json::from_slice(&std::fs::read(root.join("model-states.json")).unwrap()).unwrap();
    let names: Vec<&str> = facts
        .keys()
        .filter(|n| res.registry.default_state(n).is_some())
        .filter_map(|n| n.strip_prefix("minecraft:"))
        .collect();
    let mut sprites = Sprites::new(resources.source().clone());
    let mut models = StateModels::load(&resources, res.registry, &names, &mut sprites).unwrap();

    let baked: Vec<_> = models.models_mut().map(|(v, m)| (v.clone(), &*m)).collect();
    let total: usize = baked.iter().map(|(_, m)| m.faces.len().max(1)).sum();
    let every = total.div_ceil(QUADS) as u64;
    let mut out = Out::default();
    let mut kept = 0;
    for (variant, model) in &baked {
        // The low bits of FNV-1a are weak; take the high ones.
        if (variant_hash(START, variant) >> 40) % every != 0 {
            continue;
        }
        kept += 1;
        let head = |out: &mut Out, index: usize| {
            out.fixed(bare(&variant.model).as_bytes(), 80);
            out.u32(turns(variant));
            out.u32(u32::from(variant.uv_lock));
            out.u32(index as u32);
            out.u32(model.faces.len() as u32);
        };
        if model.faces.is_empty() {
            head(&mut out, 0);
            out.fixed(&[], 96);
        }
        for (index, face) in model.faces.iter().enumerate() {
            head(&mut out, index);
            let q = &face.quad;
            q.positions.iter().flatten().for_each(|v| out.f32(*v));
            q.uv.iter().flatten().for_each(|v| out.f32(*v));
            out.u8(q.cull.map_or(255, |c| c as u8));
            out.u8(q.facing as u8);
            out.u8(q.tint_index as i8 as u8);
            out.u8(q.shade_direction_override.unwrap_or(q.facing) as u8);
            out.u8(q.light_emission);
            out.u8(if face.translucent { 2 } else { u8::from(!face.opaque) });
            out.u8(u8::from(face.shape.partial));
            out.u8(u8::from(face.shape.cubic(false)) | u8::from(face.shape.cubic(true)) << 1);
            out.u64(0);
        }
    }
    println!("model: {kept} of {} bakes, {total} quads in all", baked.len());
    drop(baked);
    out.save(dir, "mdl_quads.bin", 192);

    let places = [(0, 0, 0), (1, 64, 1), (-1, -60, 5), (123, 70, -456), (-30_000_000, 319, 29_999_999)];
    let mut out = Out::default();
    let mut particles = Out::default();
    let mut by_layer: BTreeMap<u32, Vec<&str>> = BTreeMap::new();
    for (name, layer) in &sprites.layers {
        by_layer.entry(*layer).or_default().push(name);
    }
    let mut shared = 0;
    for id in 0..res.registry.len() as u32 {
        let state = BlockStateId(id);
        let rows: Vec<_> = places
            .iter()
            .map(|(x, y, z)| {
                let list = models.collect(state, BlockPos::new(*x, *y, *z)).unwrap_or_default();
                let offset = res.facts.get(state).offset_at(*x, *z);
                (
                    list.len() as u32,
                    list.iter().map(|(_, m)| m.faces.len() as u32).sum::<u32>(),
                    list.iter().fold(START, |h, (v, _)| variant_hash(h, v)),
                    offset.map(|o| (o * 256.0).round() as i16),
                )
            })
            .collect();
        // A state that looks the same everywhere needs one position, in turn.
        let same = rows.iter().all(|r| *r == rows[0]);
        for (place, (parts, quads, hash, offset)) in rows.into_iter().enumerate() {
            if same && place != id as usize % places.len() {
                continue;
            }
            out.u32(id);
            out.u32(place as u32);
            out.u32(parts);
            out.u32(quads);
            out.u64(hash);
            offset.into_iter().for_each(|o| out.i16(o));
            out.u16(0);
        }
        let sprite = models.particle(state).map_or("", |layer| {
            let names = &by_layer[&layer];
            shared += usize::from(names.len() > 1);
            names[0]
        });
        particles.fixed(bare(sprite).as_bytes(), 80);
    }
    println!("model: {shared} states whose particle sprite has more than one name");
    out.save(dir, "mdl_select.bin", 32);
    particles.save(dir, "mdl_particle.bin", 80);
}

struct Env<'a>(&'a ItemRenderer);
impl ItemEnv for Env<'_> {
    fn grass_color(&self, temperature: f64, downfall: f64) -> i32 {
        self.0.grass_color(temperature, downfall)
    }
}

fn items(data: &Data, root: &Path, dir: &str) {
    let defaults = horizon_world::item_defaults::ItemData::load(root, crate::test_resources::server_load()).unwrap();
    let renderer = ItemRenderer::load(&ResourceRoot::directory(root.to_path_buf()), &defaults).unwrap();
    let env = Env(&renderer);
    let others = [
        (DisplayContext::Ground, 6),
        (DisplayContext::FirstPersonRightHand, 3),
        (DisplayContext::ThirdPersonLeftHand, 0),
    ];
    let mut out = Out::default();
    for (n, item) in data.all_items().iter().enumerate() {
        // The GUI for every item, one of the other three displays in turn.
        for (display, index) in [(DisplayContext::Gui, 5), others[n % 3]] {
            let stack = StackView::new(item, 1);
            let ctx = horizon_assets::item_model::Context { display, owner: None, level: None, seed: 0 };
            let contents = renderer.models.resolve(&stack, &ctx, &env).layers;
            let layers = renderer.resolve(&stack, display, None, None, 0, &env).layers;
            assert_eq!(contents.len(), layers.len());
            let head = |out: &mut Out, layer: usize| {
                out.u32(u32::from(data.id(item)));
                out.u32(index);
                out.u32(layer as u32);
                out.u32(layers.len() as u32);
            };
            if layers.is_empty() {
                head(&mut out, 0);
                out.fixed(&[], 160);
            }
            for (at, (content, layer)) in contents.iter().zip(&layers).enumerate() {
                head(&mut out, at);
                out.u32(match content.content {
                    LayerContent::Model { .. } | LayerContent::Sprite { .. } => 0,
                    LayerContent::Special { .. } => 2,
                    _ => 1,
                });
                let (mut quads, mut hash) = (0, 0);
                if let LayerGeometry::Quads(model) = &layer.geometry {
                    quads = model.quads.len();
                    hash = START;
                    // A sprite's extrusion: everything in the middle sixteenth.
                    let flat = model
                        .quads
                        .iter()
                        .flat_map(|q| q.positions)
                        .all(|p| (7.5 / 16.0..=8.5 / 16.0).contains(&p[2]));
                    for q in &model.quads {
                        if flat && !matches!(q.facing, Direction::North | Direction::South) {
                            continue;
                        }
                        for v in q.positions.iter().flatten().chain(q.uv.iter().flatten()) {
                            hash = fnv(hash, &v.to_le_bytes());
                        }
                    }
                }
                out.u32(quads as u32);
                layer.matrix.to_cols_array().iter().for_each(|v| out.f32(*v));
                for i in 0..8 {
                    out.i32(layer.tints.get(i).copied().unwrap_or(-1));
                }
                out.u32(u32::from(layer.uses_block_light));
                out.u64(hash);
                out.fixed(&[], 44);
            }
        }
    }
    out.save(dir, "mdl_item.bin", 176);
}

pub fn dump(data: &Data, res: &Resources, root: &str, dir: &str) {
    let root = Path::new(root);
    blocks(res, root, dir);
    items(data, root, dir);
}
