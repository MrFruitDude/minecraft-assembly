//! docs/oracle/structure.md: placement, starts, beardifier and placed blocks of structures. Follows Horizon's
//! examples structure_pieces, structure_start_nbt, structure_density_fixture and structure_blocks.
use crate::out::Out;
use horizon_core::{
    density::{DensitySampler, SamplerContext, TerrainAdjustment},
    nbt::Tag,
    noise::DensityVolume,
    position::ChunkPos,
};
use horizon_world::{
    registry::{BlockRegistry, BlockStateId},
    worldgen::{
        biome::BiomeId,
        generator::{GeneratorData, GeneratorWorker, OverworldGenerator, ProtoChunk},
        structure::{
            Rotation,
            jigsaw::{PoolElement, Projection},
            mod_types::mod_structure_types,
            start::{Piece, Rings, StructureRegistry, StructureStart, beardifier},
        },
    },
};
use serde_json::Value;
use std::{
    collections::{BTreeMap, BTreeSet, HashMap},
    fmt::Write,
    path::Path,
    sync::{
        Arc, Mutex,
        atomic::{AtomicUsize, Ordering},
    },
};

const SEEDS: [i64; 3] = [0, 1234, -99];
const DIMENSIONS: [&str; 3] = ["minecraft:overworld", "minecraft:the_nether", "minecraft:the_end"];
/// The noise levels' lowest Y: the height of a column without blocks.
const LEVEL_MIN: [i32; 3] = [-64, 0, 0];
const MAX_RING: i32 = 400;
const THREADS: usize = 4;

type Texts = BTreeMap<String, String>;
type Start = Arc<StructureStart>;

struct World {
    blocks: &'static BlockRegistry,
    data: Arc<GeneratorData>,
    /// Horizon's own registry type on the same files: the ids are the indices of the sorted names.
    structures: StructureRegistry,
    /// Per dimension: the structures that one of its biomes allows, and the sets with such a structure.
    ids: [Vec<usize>; 3],
    sets: [Vec<usize>; 3],
}

/// The biomes a holder set (a name, `#tag` or a list of them) names.
fn biomes(tags: &Texts, names: &[String], value: &Value, out: &mut BTreeSet<BiomeId>) {
    match value {
        Value::Array(list) => list.iter().for_each(|v| biomes(tags, names, v, out)),
        Value::String(s) => match s.strip_prefix('#') {
            Some(tag) => {
                let tag: Value = serde_json::from_str(tags.get(tag).map_or("{}", String::as_str)).unwrap();
                biomes(tags, names, &tag["values"], out);
            }
            None => out.extend(names.iter().position(|n| n == s).map(|i| BiomeId(i as u32))),
        },
        // A tag entry with `required`.
        Value::Object(o) => o.get("id").into_iter().for_each(|v| biomes(tags, names, v, out)),
        _ => {}
    }
}

impl World {
    fn load(root: &str) -> Self {
        let dir = Path::new(root).join("worldgen");
        let read = |name: &str| -> Texts {
            serde_json::from_str(&std::fs::read_to_string(dir.join(name)).unwrap()).unwrap()
        };
        let facts = std::fs::File::open(Path::new(root).join("facts.json")).unwrap();
        let blocks: &'static BlockRegistry = Box::leak(Box::new(BlockRegistry::from_facts_json(facts).unwrap()));
        let (tags, names) = (read("biome_tags.json"), read("biomes.json").into_keys().collect::<Vec<_>>());
        let resolve = |value: &Value| {
            let mut out = BTreeSet::new();
            biomes(&tags, &names, value, &mut out);
            out
        };
        let structures = StructureRegistry::new(
            &read("structures.json"),
            &read("structure_sets.json"),
            read("template_pools.json"),
            &|value| Ok(resolve(value)),
            mod_structure_types(),
        )
        .unwrap();
        let nether = resolve(&"#minecraft:is_nether".into());
        let end = resolve(&"#minecraft:is_end".into());
        let overworld = (0..names.len() as u32).map(BiomeId).filter(|b| !nether.contains(b) && !end.contains(b));
        let ids = [overworld.collect(), nether, end].map(|here: BTreeSet<BiomeId>| {
            let all = 0..structures.structures.len();
            all.filter(|i| !structures.structures[*i].biomes.is_disjoint(&here)).collect::<Vec<_>>()
        });
        let sets = [0, 1, 2].map(|d: usize| {
            let all = 0..structures.sets.len();
            all.filter(|i| structures.sets[*i].structures.iter().any(|(s, _)| ids[d].contains(s))).collect()
        });
        Self { blocks, data: GeneratorData::load(&dir, blocks).unwrap(), structures, ids, sets }
    }
    fn generator(&self, seed: i64, d: usize) -> OverworldGenerator {
        OverworldGenerator::for_dimension(self.data.clone(), seed, "minecraft:normal", DIMENSIONS[d]).unwrap()
    }
    fn rings(&self, worker: &mut GeneratorWorker) -> Rings {
        let sets = self.structures.sets.iter();
        sets.filter_map(|s| Some((s.name.clone(), worker.ring_positions(&s.name)?))).collect()
    }
    fn placed(&self, set: usize, seed: i64, x: i32, z: i32, rings: &Rings) -> bool {
        self.structures.is_structure_chunk(&self.structures.sets[set], seed, x, z, rings)
    }

    /// Batch 1: one start of every structure, by dimension and id. The seeds take turns by id; a structure that its
    /// seed lacks is looked for with the next seed.
    fn chosen(&self, log: bool) -> Vec<(i64, usize, Start)> {
        let mut found: BTreeMap<(usize, usize), (i64, Start)> = BTreeMap::new();
        for turn in 0..SEEDS.len() {
            let jobs: Vec<(i64, usize, Vec<usize>)> = (0..9)
                .map(|n| {
                    let (k, d) = (n % 3, n / 3);
                    let ids = self.ids[d].iter().copied();
                    let ids = ids.filter(|i| (i + turn) % 3 == k && !found.contains_key(&(d, *i))).collect();
                    (SEEDS[k], d, ids)
                })
                .filter(|(_, _, ids): &(i64, usize, Vec<usize>)| !ids.is_empty())
                .collect();
            let lists = parallel(&jobs, |(seed, d, ids)| self.choose(*seed, *d, ids, 1, log));
            for ((seed, d, _), list) in jobs.iter().zip(lists) {
                for start in list {
                    found.insert((*d, start.structure), (*seed, start));
                }
            }
        }
        if log {
            for d in 0..3 {
                let missing: Vec<_> = self.ids[d].iter().filter(|i| !found.contains_key(&(d, **i))).collect();
                println!("dim {d}: {} structures, never found: {missing:?}", self.ids[d].len());
            }
        }
        found.into_iter().map(|((d, _), (seed, start))| (seed, d, start)).collect()
    }

    /// The first `per` starts of the structures `ids`, walking the rings around (0, 0) outwards; by id, then as found.
    /// The placement only saves asking for the starts of chunks that cannot hold a missing one.
    fn choose(&self, seed: i64, d: usize, ids: &[usize], per: usize, log: bool) -> Vec<Start> {
        let generator = self.generator(seed, d);
        let mut worker = generator.worker();
        let rings = self.rings(&mut worker);
        let mut found: BTreeMap<usize, Vec<Start>> = ids.iter().map(|i| (*i, Vec::new())).collect();
        let mut wrong = 0;
        for r in 0..=MAX_RING {
            let wanted: Vec<usize> = (self.sets[d].iter().copied())
                .filter(|s| {
                    let mut ids = self.structures.sets[*s].structures.iter();
                    ids.any(|(id, _)| found.get(id).is_some_and(|f| f.len() < per))
                })
                .collect();
            if wanted.is_empty() {
                break;
            }
            if r % 32 == 31 {
                worker.forget_structure_starts();
            }
            for x in -r..=r {
                let step = if x.abs() == r { 1 } else { (2 * r).max(1) as usize };
                for z in (-r..=r).step_by(step) {
                    let near = r <= 12;
                    if !near && !wanted.iter().any(|s| self.placed(*s, seed, x, z, &rings)) {
                        continue;
                    }
                    let chunk = ChunkPos::new(x, z);
                    for start in worker.structure_starts(chunk) {
                        if start.chunk != chunk {
                            continue;
                        }
                        if near {
                            // The placement must have allowed this start.
                            let own = |s: &&usize| {
                                self.structures.sets[**s].structures.iter().any(|(id, _)| *id == start.structure)
                            };
                            wrong += usize::from(!self.sets[d].iter().filter(own).any(|s| self.placed(*s, seed, x, z, &rings)));
                        }
                        match found.get_mut(&start.structure) {
                            Some(list) if list.len() < per => list.push(start),
                            _ => {}
                        }
                    }
                }
            }
        }
        if log {
            for (id, list) in found.iter().filter(|(_, l)| l.len() < per) {
                println!("structure {id} seed {seed} dim {d}: {} of {per} starts up to ring {MAX_RING}", list.len());
            }
            if wrong > 0 {
                println!("ERROR seed {seed} dim {d}: {wrong} starts outside their placement");
            }
        }
        found.into_values().flatten().collect()
    }
}

/// `f` for every job on a few threads; the results in the order of the jobs.
fn parallel<J: Sync, T: Send>(jobs: &[J], f: impl Fn(&J) -> T + Sync) -> Vec<T> {
    let next = AtomicUsize::new(0);
    let done: Mutex<Vec<Option<T>>> = Mutex::new(jobs.iter().map(|_| None).collect());
    std::thread::scope(|scope| {
        for _ in 0..THREADS {
            scope.spawn(|| {
                while let Some((i, job)) = Some(next.fetch_add(1, Ordering::Relaxed)).and_then(|i| Some((i, jobs.get(i)?))) {
                    let result = f(job);
                    done.lock().unwrap()[i] = Some(result);
                }
            });
        }
    });
    done.into_inner().unwrap().into_iter().map(|r| r.unwrap()).collect()
}
fn jobs() -> Vec<(i64, usize)> {
    SEEDS.iter().flat_map(|s| (0..3).map(move |d| (*s, d))).collect()
}

fn mix(n: u64) -> u64 {
    let mut n = n.wrapping_mul(0x9E37_79B9_7F4A_7C15);
    n ^= n >> 32;
    n = n.wrapping_mul(0xD6E8_FEB8_6659_FD93);
    n ^ n >> 32
}

/// Files 2, 3, 4, 5 and 1, each saved as soon as it is complete.
pub fn starts(root: &str, dir: &str) {
    let world = World::load(root);
    ring_file(&world, dir);
    height_file(&world, dir);
    let starts = world.chosen(true);
    let (mut out, mut text) = (Out::default(), String::new());
    for (seed, d, s) in &starts {
        start_record(*seed, *d, s, &mut out);
        let (id, x, z) = (s.structure, s.chunk.x, s.chunk.z);
        match s.save() {
            Some(tag) => writeln!(text, "{seed} {d} {id} nbt {x} {z} {}", canonical(&tag)).unwrap(),
            None => writeln!(text, "{seed} {d} {id} unsaved {x} {z} {}", s.name).unwrap(),
        }
    }
    out.save(dir, "sg_starts.bin", 4);
    println!("sg_starts.bin: {} starts", starts.len());
    std::fs::write(format!("{dir}/sg_nbt.txt"), &text).unwrap();
    println!("sg_nbt.txt: {} lines, {} of them unsaved", text.lines().count(), text.matches(" unsaved ").count());
    place_file(&world, dir);
}

fn ring_file(world: &World, dir: &str) {
    let mut out = Out::default();
    for (seed, list) in SEEDS.iter().zip(parallel(&SEEDS, |seed| {
        world.generator(*seed, 0).worker().ring_positions("minecraft:strongholds").unwrap()
    })) {
        for c in list {
            out.i64(*seed);
            out.i32(c.x);
            out.i32(c.z);
        }
    }
    out.save(dir, "sg_rings.bin", 16);
}

/// `base_height` is not public; `surface_column` walks the same noise column and lists its blocks from the top,
/// so the height is the top of the first run that counts.
fn height_file(world: &World, dir: &str) {
    let parts = parallel(&jobs(), |(seed, d)| {
        let generator = world.generator(*seed, *d);
        let mut worker = generator.worker();
        let mut kinds = [Out::default(), Out::default()];
        for i in 0..512 {
            let [x, z] = [2 * i, 2 * i + 1].map(|n| (mix(n) % 40001) as i32 - 20000);
            let runs = worker.surface_column(x, z).1;
            let fluid = |s: BlockStateId| {
                let name = &world.blocks.state(s).unwrap().name;
                name == "minecraft:water" || name == "minecraft:lava"
            };
            let heights = [runs.first(), runs.iter().find(|r| !fluid(r.2))];
            for (kind, run) in heights.iter().enumerate() {
                let out = &mut kinds[kind];
                out.i64(*seed);
                out.u16(*d as u16);
                out.u16(kind as u16);
                out.i32(x);
                out.i32(z);
                out.i32(run.map_or(LEVEL_MIN[*d], |r| r.1));
                out.u64(0);
            }
        }
        kinds
    });
    let mut out = Out::default();
    parts.iter().flatten().for_each(|p| out.0.extend(&p.0));
    out.save(dir, "sg_height.bin", 32);
}

fn place_file(world: &World, dir: &str) {
    let parts = parallel(&jobs(), |(seed, d)| {
        let generator = world.generator(*seed, *d);
        let rings = world.rings(&mut generator.worker());
        let mut out = Out::default();
        for set in &world.sets[*d] {
            for x in -160..160 {
                for z in -160..160 {
                    if world.placed(*set, *seed, x, z, &rings) {
                        out.i64(*seed);
                        out.u16(*d as u16);
                        out.u16(*set as u16);
                        out.i32(x);
                        out.i32(z);
                        out.u32(0);
                    }
                }
            }
        }
        out
    });
    let mut out = Out::default();
    parts.iter().for_each(|p| out.0.extend(&p.0));
    out.save(dir, "sg_place.bin", 24);
}

fn element(e: &PoolElement) -> String {
    match e {
        PoolElement::Empty => "empty".into(),
        PoolElement::Single { template, .. } => template.location.to_string(),
        PoolElement::Feature { feature, .. } => format!("feature:{feature}"),
        PoolElement::List { elements, .. } => {
            format!("list:{}", elements.iter().map(element).collect::<Vec<_>>().join("+"))
        }
    }
}
/// `text` cut to leave at least one zero byte.
fn name(out: &mut Out, text: &str, n: usize) {
    out.fixed(&text.as_bytes()[..text.len().min(n - 1)], n);
}

fn start_record(seed: i64, d: usize, s: &StructureStart, out: &mut Out) {
    out.i64(seed);
    out.u16(d as u16);
    out.u16(s.structure as u16);
    out.i32(s.chunk.x);
    out.i32(s.chunk.z);
    out.u32(s.pieces.len() as u32);
    s.bounding_box.min.iter().chain(&s.bounding_box.max).for_each(|v| out.i32(*v));
    out.fixed(&[], 16);
    for piece in &s.pieces {
        name(out, piece.type_name(), 32);
        let b = piece.bounding_box();
        let (template, rotation, position, delta, junctions) = match piece {
            Piece::Pool(p) => {
                let rotation = match p.rotation {
                    Rotation::None => 0,
                    Rotation::Clockwise90 => 1,
                    Rotation::Clockwise180 => 2,
                    Rotation::Counterclockwise90 => 3,
                };
                (element(&p.element), rotation, p.position, p.ground_level_delta, p.junctions.as_slice())
            }
            Piece::Legacy(p) => {
                // A template piece saves its template and where it stands.
                let saved = p.save().unwrap_or_default();
                let template = match saved.get(&"Template".into()) {
                    Some(Tag::String(t)) => t.to_string_lossy().to_string(),
                    _ => String::new(),
                };
                let at = ["TPX", "TPY", "TPZ"].map(|k| match saved.get(&k.into()) {
                    Some(Tag::Int(v)) => *v,
                    _ => 0,
                });
                (template, -1, at, 0, &[][..])
            }
        };
        name(out, &template, 80);
        b.min.iter().chain(&b.max).for_each(|v| out.i32(*v));
        out.i32(rotation);
        position.iter().for_each(|v| out.i32(*v));
        out.i32(delta);
        out.u32(junctions.len() as u32);
        for j in junctions {
            [j.source_x, j.source_ground_y, j.source_z, j.delta_y].iter().for_each(|v| out.i32(*v));
            out.i32(match j.dest_projection {
                Projection::Rigid => 0,
                Projection::TerrainMatching => 1,
            });
        }
    }
}

/// As Horizon's example structure_start_nbt prints a tag: sorted keys, floats and doubles as their bits.
fn canonical(tag: &Tag) -> String {
    let join = |parts: Vec<String>| parts.join(",");
    match tag {
        Tag::Compound(c) => {
            let mut keys: Vec<_> = c.keys().map(|k| (k.to_string_lossy(), k)).collect();
            keys.sort_by(|a, b| a.0.encode_utf16().cmp(b.0.encode_utf16()));
            let parts = keys.into_iter().map(|(name, key)| format!("{name}:{}", canonical(&c[key]))).collect();
            format!("{{{}}}", join(parts))
        }
        Tag::List(l) => format!("[{}]", join(l.iter().map(canonical).collect())),
        Tag::Byte(v) => format!("{v}b"),
        Tag::Short(v) => format!("{v}s"),
        Tag::Int(v) => v.to_string(),
        Tag::Long(v) => format!("{v}L"),
        Tag::Float(bits) => format!("{}f", *bits as i32),
        Tag::Double(bits) => format!("{}d", *bits as i64),
        Tag::String(s) => {
            format!("\"{}\"", s.to_string_lossy().replace('\\', "\\\\").replace('"', "\\\"").replace('\n', "\\n"))
        }
        Tag::IntArray(a) => format!("[I;{}]", join(a.iter().map(i32::to_string).collect())),
        Tag::LongArray(a) => format!("[L;{}]", join(a.iter().map(i64::to_string).collect())),
        Tag::ByteArray(a) => format!("[B;{}]", join(a.iter().map(|b| (*b as i8).to_string()).collect())),
        Tag::End => "END".into(),
    }
}

/// Files 6 to 9.
pub fn blocks(root: &str, dir: &str) {
    let world = World::load(root);
    let starts = world.chosen(false);
    let parts = parallel(&starts, |(seed, d, start)| {
        let generator = world.generator(*seed, *d);
        let mut worker = generator.worker();
        let mut out = [Out::default(), Out::default(), Out::default()];
        references(&mut worker, *seed, *d, start, &mut out[0]);
        beard(&world, &mut worker, *seed, *d, start, &mut out);
        out
    });
    for (i, (file, record)) in [("sg_refs.bin", 4), ("sg_beard.bin", 16416), ("sg_beardpt.bin", 32)].iter().enumerate() {
        let mut out = Out::default();
        parts.iter().for_each(|p| out.0.extend(&p[i].0));
        out.save(dir, file, *record);
    }
    let chunks = parallel(&starts, |(seed, d, start)| place(&world, *seed, *d, start));
    let (mut out, mut text, mut count, mut changed) = (Out::default(), String::new(), 0, 0);
    let (mut names, mut index) = (Out::default(), HashMap::new());
    for ((seed, d, start), chunks) in starts.iter().zip(chunks) {
        for c in chunks {
            out.i64(*seed);
            out.u16(*d as u16);
            out.u16(start.structure as u16);
            out.i32(c.at.0);
            out.i32(c.at.1);
            out.u32(c.changes.len() as u32);
            out.u64(0);
            count += 1;
            changed += c.changes.len();
            for (xz, y, state) in c.changes {
                let new = index.len();
                let i = *index.entry(state).or_insert_with(|| {
                    names.fixed(state_name(world.blocks, state).as_bytes(), 128);
                    new
                });
                out.u16(xz);
                out.i16(y);
                out.u16(i as u16);
                out.u16(0);
            }
            text.push_str(&c.text);
        }
    }
    out.save(dir, "sg_blocks.bin", 8);
    println!("sg_blocks.bin: {count} chunks of {} starts, {changed} blocks", starts.len());
    names.save(dir, "sg_states.bin", 128);
    std::fs::write(format!("{dir}/sg_be.txt"), &text).unwrap();
    println!("sg_be.txt: {} block entities, {} entities", text.matches(" be ").count(), text.matches(" ent ").count());
}

fn state_name(blocks: &BlockRegistry, id: BlockStateId) -> String {
    let s = blocks.state(id).unwrap();
    let list: Vec<_> = s.properties.iter().map(|(k, v)| format!("{k}={v}")).collect();
    if list.is_empty() { s.name.to_string() } else { format!("{}[{}]", s.name, list.join(",")) }
}

fn references(worker: &mut GeneratorWorker, seed: i64, d: usize, start: &StructureStart, out: &mut Out) {
    for dz in -1..=1 {
        for dx in -1..=1 {
            let chunk = ChunkPos::new(start.chunk.x + dx, start.chunk.z + dz);
            let list = worker.structure_references(chunk);
            out.i64(seed);
            out.u16(d as u16);
            out.u16(0);
            out.i32(chunk.x);
            out.i32(chunk.z);
            out.u32(list.len() as u32);
            out.u64(0);
            for s in list {
                out.u16(s.structure as u16);
                out.u16(0);
                out.i32(s.chunk.x);
                out.i32(s.chunk.z);
            }
        }
    }
}

/// The first two chunks with a beardifier among the start's own and its four neighbours.
fn beard(world: &World, worker: &mut GeneratorWorker, seed: i64, d: usize, start: &StructureStart, out: &mut [Out; 3]) {
    if world.structures.structures[start.structure].terrain == TerrainAdjustment::None {
        return;
    }
    let mut left = 2;
    for (dx, dz) in [(0, 0), (1, 0), (0, 1), (-1, 0), (0, -1)] {
        let chunk = ChunkPos::new(start.chunk.x + dx, start.chunk.z + dz);
        let list = worker.structure_references(chunk);
        let Some(sampler) = beardifier(&world.structures, &list, chunk) else { continue };
        let min = [chunk.x * 16, start.bounding_box.min[1].div_euclid(16) * 16, chunk.z * 16];
        let volume = DensityVolume::new([16; 3], min, [1; 3]).unwrap();
        let mut buffer = vec![0f32; 4096];
        sampler.sample_volume(&mut SamplerContext::default(), &mut buffer, volume).unwrap();
        let o = &mut out[1];
        o.i64(seed);
        [d as i32, chunk.x, chunk.z].iter().chain(&min).for_each(|v| o.i32(*v));
        buffer.iter().for_each(|v| o.f32(*v));
        for i in 0..64u64 {
            let n = mix(i + 64 * u64::from(chunk.x as u32 ^ chunk.z as u32));
            let p: [i32; 3] = std::array::from_fn(|a| min[a] + (n >> (4 * a) & 15) as i32);
            let o = &mut out[2];
            o.i64(seed);
            o.i32(d as i32);
            p.iter().for_each(|v| o.i32(*v));
            o.f32(sampler.sample_value(&mut SamplerContext::default(), p).unwrap());
            o.u32(0);
        }
        left -= 1;
        if left == 0 {
            return;
        }
    }
}

struct Placed {
    at: (i32, i32),
    /// x and z in the chunk, y, new state; by y, z, x.
    changes: Vec<(u16, i16, BlockStateId)>,
    text: String,
}
type Region = [ProtoChunk; 9];
fn region(mut chunk: impl FnMut(i32, i32) -> ProtoChunk, (cx, cz): (i32, i32)) -> Region {
    std::array::from_fn(|i| chunk(cx + i as i32 % 3 - 1, cz + i as i32 / 3 - 1))
}
fn states(c: &ProtoChunk) -> Vec<BlockStateId> {
    let (p, min) = (c.position(), c.terrain.min_y());
    let rows = (min..min + c.terrain.height()).flat_map(|y| (0..256).map(move |i| (i & 15, y, i >> 4)));
    rows.map(|(x, y, z)| c.block(p.x * 16 + x, y, p.z * 16 + z)).collect()
}

/// Every chunk the pieces' boxes touch, decorated alone with fresh starts. The terrain of a chunk is made once and
/// copied, as Horizon's `copy_without_starts` is meant for; the first chunk is also done with a new generator.
fn place(world: &World, seed: i64, d: usize, start: &StructureStart) -> Vec<Placed> {
    let generator = world.generator(seed, d);
    let mut worker = generator.worker();
    worker.set_structures_only(true);
    let b = start.pieces_bounding_box;
    let mut terrain: HashMap<(i32, i32), ProtoChunk> = HashMap::new();
    let mut out = Vec::new();
    for cz in b.min[2] >> 4..=b.max[2] >> 4 {
        for cx in b.min[0] >> 4..=b.max[0] >> 4 {
            let mut chunks = region(
                |x, z| {
                    let made = terrain.entry((x, z));
                    made.or_insert_with(|| worker.generate_proto(ChunkPos::new(x, z)).unwrap()).copy_without_starts()
                },
                (cx, cz),
            );
            worker.forget_structure_starts();
            chunks.iter_mut().for_each(|c| worker.renew_structure_starts(c));
            let before = states(&chunks[4]);
            let stats = worker.decorate(&mut chunks).unwrap();
            if stats.failed > 0 {
                println!("structure {} seed {seed} dim {d} chunk {cx} {cz}: {} placements failed", start.structure, stats.failed);
            }
            let chunk = &chunks[4];
            let after = states(chunk);
            if out.is_empty() {
                let generator = world.generator(seed, d);
                let mut worker = generator.worker();
                worker.set_structures_only(true);
                let mut fresh = region(|x, z| worker.generate_proto(ChunkPos::new(x, z)).unwrap(), (cx, cz));
                worker.decorate(&mut fresh).unwrap();
                if states(&fresh[4]) != after {
                    println!("ERROR structure {} seed {seed} dim {d} chunk {cx} {cz}: a new generator differs", start.structure);
                }
            }
            let min = chunk.terrain.min_y();
            let changes = (before.iter().zip(&after).enumerate())
                .filter(|(_, (a, b))| a != b)
                .map(|(i, (_, b))| ((i & 255) as u16, (min + (i >> 8) as i32) as i16, *b))
                .collect();
            let mut text = String::new();
            let mut entities: Vec<_> = chunk.block_entities.iter().collect();
            entities.sort_by_key(|(p, _)| *p);
            for ([x, y, z], nbt) in entities {
                writeln!(text, "{seed} {d} {cx} {cz} be {x} {y} {z} {}", canonical(&Tag::Compound(nbt.clone()))).unwrap();
            }
            for nbt in &chunk.entities {
                writeln!(text, "{seed} {d} {cx} {cz} ent {}", canonical(&Tag::Compound(nbt.clone()))).unwrap();
            }
            out.push(Placed { at: (cx, cz), changes, text });
        }
    }
    out
}
