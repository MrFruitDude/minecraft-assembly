//! docs/oracle/features.md (fc_*) and features2.md (f2_cases, f2_names, f2_states).
use crate::{
    feature_world::{Allowed, Biomes, Chunk, Effect, Tables, World, json},
    out::Out,
};
use horizon_core::{
    geometry::trig,
    jmath,
    position::ChunkPos,
    random::{RandomSource, WorldgenRandom, XoroshiroRandom},
};
use horizon_world::{
    fluid::FluidKind,
    heightmap::HeightmapType,
    registry::BlockStateId,
    worldgen::{
        anchor::WorldGenerationContext,
        biome::BiomeId,
        biome_chunk::BiomeChunk,
        decoration::FeatureDecorationPlan,
        end_spike::spikes_for_seed,
        feature_graph::PlacedFeatureDefinition,
        feature_sort::{FeatureIdentity, build_features_per_step},
        generator::{GeneratorWorker, OverworldGenerator, ProtoChunk},
        placement::FeaturePlacer,
        terrain::{PreLightChunkStage, TerrainChunk},
    },
};
use serde_json::Value;
use std::{
    collections::{BTreeMap, BTreeSet, HashMap},
    panic::{AssertUnwindSafe, catch_unwind},
    path::Path,
    sync::{
        Arc, Mutex,
        atomic::{AtomicUsize, Ordering},
    },
};

const DIMENSIONS: [&str; 3] = ["minecraft:overworld", "minecraft:the_nether", "minecraft:the_end"];
const SEEDS: [i64; 3] = [0, 1234, -99];
const THREADS: usize = 6;
/// Lowest Y and height of the level, then of the generator, and the sea level.
const LEVEL: [(i32, i32); 3] = [(-64, 384), (0, 256), (0, 256)];
fn generation(d: usize) -> WorldGenerationContext {
    [
        WorldGenerationContext::new(-64, 384, 63),
        WorldGenerationContext::new(0, 128, 32),
        WorldGenerationContext::new(0, 128, 0),
    ][d]
}

/// `work(0..count)` on several threads, the results in order.
fn parallel<T: Send>(count: usize, work: impl Fn(usize) -> T + Sync) -> Vec<T> {
    let (next, done) = (AtomicUsize::new(0), Mutex::new(BTreeMap::new()));
    std::thread::scope(|scope| {
        for _ in 0..THREADS.min(count) {
            scope.spawn(|| {
                loop {
                    let i = next.fetch_add(1, Ordering::Relaxed);
                    if i >= count {
                        return;
                    }
                    let result = work(i);
                    done.lock().unwrap().insert(i, result);
                }
            });
        }
    });
    done.into_inner().unwrap().into_values().collect()
}

type Block = ([i32; 3], BlockStateId);

/// The states that records name, by first use: more files only add to the end.
#[derive(Default)]
struct States {
    ids: HashMap<u32, u16>,
    out: Out,
}
impl States {
    fn index(&mut self, t: &Tables, id: BlockStateId) -> u16 {
        let next = self.ids.len() as u16;
        *self.ids.entry(id.0).or_insert_with(|| {
            let s = t.registry.state(id).unwrap();
            let list: Vec<_> = s.properties.iter().map(|(k, v)| format!("{k}={v}")).collect();
            let name = if list.is_empty() { s.name.to_string() } else { format!("{}[{}]", s.name, list.join(",")) };
            self.out.fixed(name.as_bytes(), 128);
            next
        })
    }
    fn blocks(&mut self, t: &Tables, blocks: &[Block], out: &mut Out) {
        for (p, state) in blocks {
            out.i32(p[0]);
            out.i16(p[1] as i16);
            out.u16(self.index(t, *state));
            out.i32(p[2]);
        }
    }
}
fn effects(list: &[Effect], out: &mut Out) {
    for [kind, x, y, z, a, b] in list {
        out.u16(*kind as u16);
        out.u16(0);
        [x, y, z].into_iter().for_each(|v| out.i32(*v as i32));
        out.i64(*a);
        out.i64(*b);
    }
}

/// What the world changed, sorted by y, z, x.
fn changed(world: &World) -> Vec<Block> {
    let now = world.old.iter().map(|(p, old)| (*p, *old, world.region.block(*p).unwrap()));
    let mut list: Vec<Block> = now.filter(|(_, old, new)| old != new).map(|(p, _, new)| (p, new)).collect();
    list.sort_by_key(|(p, _)| (p[1], p[2], p[0]));
    list
}

// ---------------------------------------------------------------- placed features and their order

/// Horizon's decoration plan of one dimension, made as `Decoration::new` makes it.
struct Plan {
    names: Vec<String>,
    features: Vec<Option<Arc<PlacedFeatureDefinition>>>,
    /// Per step the sorted features.
    steps: Vec<Vec<FeatureIdentity>>,
    allowed: Allowed,
    plan: FeatureDecorationPlan,
    biomes: Vec<String>,
}
impl Plan {
    fn new(t: &Tables, root: &str, d: usize) -> Self {
        // Biomes in the order in which the dimension's biome source names them first.
        let listed = |file: &str| -> Vec<String> {
            let all = json(&Path::new(root).join("worldgen/biome_parameters").join(file));
            all["biomes"].as_array().unwrap().iter().map(|b| b["biome"].as_str().unwrap().to_owned()).collect()
        };
        let all = match d {
            0 => listed("overworld.json"),
            1 => listed("nether.json"),
            _ => ["the_end", "end_highlands", "end_midlands", "small_end_islands", "end_barrens"]
                .map(|b| format!("minecraft:{b}"))
                .to_vec(),
        };
        let mut seen = BTreeSet::new();
        let biomes: Vec<String> = all.into_iter().filter(|b| seen.insert(b.clone())).collect();
        let mut names: Vec<String> = Vec::new();
        let mut ids = BTreeMap::new();
        let mut allowed = vec![BTreeSet::new(); t.data.biome_names().len()];
        let mut lists = Vec::new();
        for biome in &biomes {
            let id = t.data.biome_id(biome).unwrap();
            let settings: Value = serde_json::from_str(t.data.biome_json(id)).unwrap();
            let mut steps = Vec::new();
            for step in settings["features"].as_array().into_iter().flatten() {
                let mut list = Vec::new();
                let entries = step.as_array().map_or(std::slice::from_ref(step), Vec::as_slice);
                for name in entries {
                    let name = name.as_str().expect("a placed feature's name");
                    assert!(!name.starts_with('#'), "{biome} names a tag of features: {name}");
                    let feature = *ids.entry(name.to_owned()).or_insert_with(|| {
                        names.push(name.to_owned());
                        FeatureIdentity(names.len() as u32 - 1)
                    });
                    allowed[id.0 as usize].insert(feature.0);
                    list.push(feature);
                }
                steps.push(list);
            }
            lists.push((id, steps));
        }
        let only: Vec<_> = lists.iter().map(|(_, steps)| steps.clone()).collect();
        let steps = build_features_per_step(&only).unwrap().iter().map(|s| s.features().to_vec()).collect();
        let features: Vec<_> = names.iter().map(|n| t.live.placed(n)).collect();
        for (name, _) in names.iter().zip(&features).filter(|(_, f)| f.is_none()) {
            println!("Horizon cannot place {name}");
        }
        Self { names, features, steps, allowed: Arc::new(allowed), plan: FeatureDecorationPlan::new(lists).unwrap(), biomes }
    }
    /// Index and step, as in `set_feature_seed`.
    fn seed(&self, id: FeatureIdentity) -> (u32, u16) {
        let mut all = self.steps.iter().enumerate();
        all.find_map(|(step, list)| Some((list.iter().position(|f| *f == id)? as u32, step as u16))).unwrap()
    }
}

pub fn order(root: &str, dir: &str) {
    let t = Tables::load(root);
    let mut out = Out::default();
    for d in 0..3 {
        let plan = Plan::new(t, root, d);
        for (step, list) in plan.steps.iter().enumerate() {
            for (index, id) in list.iter().enumerate() {
                out.u16(d as u16);
                out.u16(step as u16);
                out.u32(index as u32);
                out.fixed(plan.names[id.0 as usize].as_bytes(), 72);
                if plan.seed(*id) != (index as u32, step as u16) {
                    println!("{} is in more than one step", plan.names[id.0 as usize]);
                }
            }
        }
    }
    out.save(dir, "fc_order.bin", 80);
}

pub fn math(dir: &str) {
    let mut out = Out::default();
    let mut row = |f: u32, x: f64, y: f64| {
        out.u32(f);
        out.u32(0);
        out.f64(x);
        out.f64(y);
    };
    let spread = |from: f64, to: f64, i: u32| from + (to - from) * f64::from(i) / 2047.0;
    let steps = (1..=64u32).flat_map(|n| (0..n).map(move |i| f64::from(std::f32::consts::PI * (i as f32 / n as f32))));
    let angles: Vec<f64> = (0..2048).map(|i| spread(-7.0, 7.0, i)).collect();
    for (id, f) in [(0, trig::sin as fn(f64) -> f32), (1, trig::cos as fn(f64) -> f32)] {
        angles.iter().copied().chain(steps.clone()).for_each(|x| row(id, x, f(x).into()));
    }
    for (id, f) in [(2, jmath::sin as fn(f64) -> f64), (3, jmath::cos as fn(f64) -> f64)] {
        angles.iter().for_each(|x| row(id, *x, f(*x)));
    }
    // What the fancy trunk placer calls: pow(height / 13, 2) and the square root of a sum of squares.
    let heights = (1..=64).map(|h| f64::from(h) / 13.0);
    heights.chain((0..2048).map(|i| spread(0.0, 5.0, i))).for_each(|x| row(4, x, jmath::pow(x, 2.0)));
    (0..2048).map(|i| spread(0.0, 400.0, i)).for_each(|x| row(5, x, x.sqrt()));
    out.save(dir, "fc_math.bin", 24);
}

// ---------------------------------------------------------------- real terrain

struct Pick {
    seed: i64,
    chunk: ChunkPos,
    biome: String,
}

fn ring(r: i32) -> Vec<(i32, i32)> {
    let all = (-r..=r).flat_map(|z| (-r..=r).map(move |x| (x, z)));
    all.filter(|(x, z)| x.abs().max(z.abs()) == r).collect()
}

/// Chunks by rings around (0, 0), every biome of the dimension once, then a second time; at most 60. The biome is
/// the one at the chunk's middle at y 64, or (overworld) at y -32, so that the cave biomes are there too.
fn pick(t: &Tables, plan: &Plan, d: usize) -> Vec<Pick> {
    let generators = SEEDS.map(|s| generator(t, s, d));
    let mut workers = generators.each_ref().map(|g| g.worker());
    let levels: &[i32] = if d == 0 { &[16, -8] } else { &[16] };
    let mut taken: BTreeMap<String, u32> = BTreeMap::new();
    let mut picks: Vec<Pick> = Vec::new();
    let mut used = BTreeSet::new();
    for limit in 1..=2 {
        for r in 0..=200 {
            if plan.biomes.iter().all(|b| taken.get(b).is_some_and(|n| *n >= limit)) {
                break;
            }
            let chunks = ring(r);
            let quarts: Vec<[i32; 3]> =
                chunks.iter().flat_map(|(x, z)| levels.iter().map(move |y| [x * 4 + 2, *y, z * 4 + 2])).collect();
            for (seed, worker) in SEEDS.iter().zip(&mut workers) {
                let found = worker.noise_biomes(&quarts);
                for (i, (x, z)) in chunks.iter().enumerate() {
                    for biome in found[i * levels.len()..][..levels.len()].iter().flatten() {
                        let count = taken.entry(biome.clone()).or_default();
                        if *count < limit && picks.len() < 60 && used.insert((*seed, *x, *z)) {
                            *count += 1;
                            picks.push(Pick { seed: *seed, chunk: ChunkPos::new(*x, *z), biome: biome.clone() });
                        }
                    }
                }
            }
        }
    }
    let missing: Vec<_> = plan.biomes.iter().filter(|b| !taken.get(*b).is_some_and(|n| *n > 0)).collect();
    println!("{}: {} chunks, biomes not found: {missing:?}", DIMENSIONS[d], picks.len());
    picks
}

fn generator(t: &Tables, seed: i64, d: usize) -> OverworldGenerator {
    OverworldGenerator::for_world(t.data.clone(), seed, "minecraft:normal", DIMENSIONS[d], false).unwrap()
}

type Area = BTreeMap<(i32, i32), ProtoChunk>;
fn area(worker: &mut GeneratorWorker, center: ChunkPos, radius: i32) -> Area {
    let all = (-radius..=radius).flat_map(|z| (-radius..=radius).map(move |x| (center.x + x, center.z + z)));
    all.map(|(x, z)| ((x, z), worker.generate_proto(ChunkPos::new(x, z)).unwrap())).collect()
}
fn copy(area: &Area) -> Area {
    area.iter().map(|(p, chunk)| (*p, chunk.copy_without_starts())).collect()
}
fn around(center: ChunkPos) -> impl Iterator<Item = (i32, i32)> {
    (-1..=1).flat_map(move |z| (-1..=1).map(move |x| (center.x + x, center.z + z)))
}

/// Everything that differs between two states of the same chunk, for the comparison and `fc_chunks`.
#[derive(Default, PartialEq)]
struct Change {
    blocks: Vec<Block>,
    effects: Vec<Effect>,
}
impl Change {
    fn add(&mut self, before: &Chunk, after: &Chunk) {
        let (p, min) = (before.position(), before.min_y());
        for y in min..min + before.height() {
            for z in p.z * 16..p.z * 16 + 16 {
                for x in p.x * 16..p.x * 16 + 16 {
                    let new = after.block(x, y, z);
                    if new != before.block(x, y, z) {
                        self.blocks.push(([x, y, z], new));
                    }
                }
            }
        }
        let pos = |tick: &horizon_core::ticks::SavedTick| [tick.pos.x, tick.pos.y, tick.pos.z].map(i64::from);
        let old = before.block_ticks().count();
        for tick in after.block_ticks().scheduled_ticks().iter().skip(old) {
            let [x, y, z] = pos(tick);
            self.effects.push([1, x, y, z, tick.delay.into(), 0]);
        }
        let old = before.fluid_ticks().count();
        for tick in after.fluid_ticks().scheduled_ticks().iter().skip(old) {
            let [x, y, z] = pos(tick);
            let lava = matches!(FluidKind::from_tick_id(tick.kind.0), Some(FluidKind::Lava | FluidKind::FlowingLava));
            self.effects.push([2, x, y, z, tick.delay.into(), lava.into()]);
        }
        for (i, (old, new)) in before.postprocessing().iter().zip(after.postprocessing()).enumerate() {
            for packed in new.iter().skip(old.len()) {
                let packed = i64::from(*packed);
                let (x, z) = (i64::from(p.x) * 16 + (packed & 15), i64::from(p.z) * 16 + (packed >> 8 & 15));
                self.effects.push([3, x, i64::from(min) + i as i64 * 16 + (packed >> 4 & 15), z, 0, 0]);
            }
        }
    }
    fn sorted(mut self) -> Self {
        self.blocks.sort_by_key(|(p, _)| (p[1], p[2], p[0]));
        self.effects.sort_by_key(|e| (e[0], e[2], e[3], e[1], e[4], e[5]));
        self
    }
}

/// Horizon's own decoration of `centers`, one after the other. Returns the features stopped by an error.
fn horizon(worker: &mut GeneratorWorker, area: &mut Area, centers: &[ChunkPos]) -> u32 {
    let mut failed = 0;
    for center in centers {
        let chunks: Vec<ProtoChunk> = around(*center).map(|p| area.remove(&p).unwrap()).collect();
        let mut region: [ProtoChunk; 9] = chunks.try_into().ok().unwrap();
        failed += worker.decorate(&mut region).unwrap().failed as u32;
        area.extend(region.into_iter().map(|c| ((c.position().x, c.position().z), c)));
    }
    failed
}

struct Case {
    seed: i64,
    next: i64,
    step: u16,
    index: u32,
    result: u32,
    blocks: Vec<Block>,
    effects: Vec<Effect>,
}

struct Real<'a> {
    t: &'static Tables,
    plan: &'a Plan,
    seed: i64,
    d: usize,
}
impl Real<'_> {
    fn world(&self, chunks: Vec<Chunk>, biomes: Vec<BiomeChunk<BiomeId>>, center: ChunkPos) -> World {
        let biomes = Biomes::region(biomes, self.seed);
        let allowed = self.plan.allowed.clone();
        World::new(self.t, chunks, generation(self.d), biomes, allowed, self.seed, DIMENSIONS[self.d], center)
    }
    fn fresh(&self, area: &Area, center: ChunkPos) -> World {
        let copies = || around(center).map(|p| area[&p].copy_without_starts());
        self.world(copies().map(|c| c.terrain).collect(), copies().map(|c| c.biomes().clone()).collect(), center)
    }
    /// The same decoration in the oracle's own world: the terrain, the block entities and the errors.
    fn mine(&self, area: Area, centers: &[ChunkPos]) -> (BTreeMap<(i32, i32), Chunk>, BTreeSet<[i32; 3]>, u32) {
        let (mut terrain, mut biomes) = (BTreeMap::new(), BTreeMap::new());
        for (p, chunk) in area {
            biomes.insert(p, chunk.biomes().clone());
            terrain.insert(p, chunk.terrain);
        }
        let (mut entities, mut failed) = (BTreeSet::new(), 0);
        for center in centers {
            let chunks = around(*center).map(|p| terrain.remove(&p).unwrap()).collect();
            let near = around(*center).map(|p| biomes[&p].clone()).collect();
            let mut world = self.world(chunks, near, *center);
            world.block_entities = std::mem::take(&mut entities);
            let blocks = self.t.blocks;
            let run = self.plan.plan.decorate_features(&mut world, *center, self.seed, |w, placer, random, id, origin| {
                if let Some(f) = &self.plan.features[id.0 as usize] {
                    let place = |w: &mut World, r: &mut WorldgenRandom<XoroshiroRandom>, p: [i32; 3]| {
                        f.feature.place(w, r, p, blocks)
                    };
                    let placed = placer.place_with_biome_check(&f.placement, w, random, origin, id, place);
                    failed += u32::from(placed.is_err());
                }
                Ok(true)
            });
            run.ok().expect("decoration");
            entities = std::mem::take(&mut world.block_entities);
            for mut chunk in world.region.into_chunks() {
                let p = chunk.position();
                if p == *center {
                    chunk.set_generation_stage(PreLightChunkStage::Features);
                }
                terrain.insert((p.x, p.z), chunk);
            }
        }
        (terrain, entities, failed)
    }
    /// Every placed feature that the decoration of `center` selects, each on fresh terrain. Horizon's plan
    /// chooses the features and seeds the random.
    fn solo(&self, area: &Area, center: ChunkPos) -> Vec<Case> {
        let mut cases = Vec::new();
        let mut world = self.fresh(area, center);
        let blocks = self.t.blocks;
        let run = self.plan.plan.decorate_features(&mut world, center, self.seed, |w, _, random, id, origin| {
            let Some(f) = &self.plan.features[id.0 as usize] else { return Ok(false) };
            *w = self.fresh(area, center);
            let result = catch_unwind(AssertUnwindSafe(|| {
                let place = |w: &mut World, r: &mut WorldgenRandom<XoroshiroRandom>, p: [i32; 3]| {
                    f.feature.place(w, r, p, blocks)
                };
                FeaturePlacer::new().place_with_biome_check(&f.placement, w, random, origin, id, place).ok()
            }));
            let (index, step) = self.plan.seed(id);
            cases.push(Case {
                seed: self.seed,
                next: random.next_long(),
                step,
                index,
                result: result.ok().flatten().map_or(2, u32::from),
                blocks: changed(w),
                effects: std::mem::take(&mut w.effects),
            });
            Ok(true)
        });
        run.ok().expect("decoration");
        cases
    }
    /// Decorates `centers` with Horizon and with the oracle's world and compares.
    fn chunks(&self, worker: &mut GeneratorWorker, area: &Area, centers: &[ChunkPos]) -> Whole {
        let mut real = copy(area);
        let failed = horizon(worker, &mut real, centers);
        let (mine, entities, mine_failed) = self.mine(copy(area), centers);
        let (mut a, mut b) = (Change::default(), Change::default());
        for (p, before) in area {
            a.add(&before.terrain, &real[p].terrain);
            b.add(&before.terrain, &mine[p]);
        }
        let (a, b) = (a.sorted(), b.sorted());
        let real_entities: BTreeSet<[i32; 3]> =
            real.values().flat_map(|c| c.block_entities.iter().map(|(p, _)| *p)).collect();
        let mut problem = String::new();
        if a != b || entities != real_entities || failed != mine_failed {
            let place = |x: &Vec<Block>, y: &Vec<Block>| -> Vec<Block> {
                let known: HashMap<[i32; 3], u32> = y.iter().map(|(p, s)| (*p, s.0)).collect();
                x.iter().filter(|(p, s)| known.get(p) != Some(&s.0)).copied().collect()
            };
            let show = |list: Vec<Block>| -> String {
                let few = list.iter().take(4).map(|(p, s)| format!(" {p:?} {}", self.t.name(*s)));
                format!("{}:{}", list.len(), few.collect::<String>())
            };
            problem = format!(
                "blocks only Horizon {}; only oracle {}; effects {} and {}, block entities {} and {}, errors {failed} and {mine_failed}",
                show(place(&a.blocks, &b.blocks)),
                show(place(&b.blocks, &a.blocks)),
                a.effects.len(),
                b.effects.len(),
                real_entities.len(),
                entities.len(),
            );
        }
        let last = centers.last().unwrap();
        let last = if centers.len() == 1 { *last } else { centers[centers.len() / 2] };
        let kinds = [
            HeightmapType::WorldSurface,
            HeightmapType::OceanFloor,
            HeightmapType::MotionBlocking,
            HeightmapType::MotionBlockingNoLeaves,
        ];
        let terrain = &real[&(last.x, last.z)].terrain;
        let maps = kinds.map(|kind| {
            let map = terrain.heightmap(kind).unwrap();
            (0..256).map(|i| map.first_available(i & 15, i >> 4).unwrap()).collect()
        });
        Whole { center: last, change: a, failed, maps, problem }
    }
}

/// One record of `fc_chunks` and 256 of `fc_maps`.
struct Whole {
    center: ChunkPos,
    change: Change,
    failed: u32,
    maps: [Vec<i32>; 4],
    problem: String,
}

struct Files {
    states: States,
    chunks: Out,
    maps: Out,
}
impl Files {
    fn whole(&mut self, t: &Tables, seed: i64, d: usize, case: u16, w: &Whole) {
        let out = &mut self.chunks;
        out.i64(seed);
        out.u16(d as u16);
        out.u16(case);
        out.i32(w.center.x);
        out.i32(w.center.z);
        out.u32(w.change.blocks.len() as u32);
        out.u32(w.change.effects.len() as u32);
        out.u32(w.failed);
        (0..4).for_each(|_| out.u32(0));
        self.states.blocks(t, &w.change.blocks, out);
        effects(&w.change.effects, out);
        for i in 0..256 {
            self.maps.i64(seed);
            self.maps.u16(d as u16);
            self.maps.u16(case);
            self.maps.i32(w.center.x * 16 + (i & 15));
            self.maps.i32(w.center.z * 16 + (i >> 4));
            w.maps.iter().for_each(|m| self.maps.i32(m[i as usize]));
            self.maps.u32(0);
        }
    }
}

/// fc_chunks, fc_maps, fc_solo, then fc_case.
pub fn real(root: &str, dir: &str) {
    let t = Tables::load(root);
    let mut files = Files { states: States::default(), chunks: Out::default(), maps: Out::default() };
    let mut solo = Out::default();
    let (mut wrong, mut solos, mut errors) = (0, 0, 0);
    for d in 0..3 {
        let plan = Plan::new(t, root, d);
        let picks = pick(t, &plan, d);
        // Case A for the first chunks; every chunk is compared.
        let done = parallel(picks.len(), |i| {
            let p = &picks[i];
            let real = Real { t, plan: &plan, seed: p.seed, d };
            let mut worker = generator(t, p.seed, d).worker();
            let area = area(&mut worker, p.chunk, 1);
            (real.chunks(&mut worker, &area, &[p.chunk]), real.solo(&area, p.chunk))
        });
        // Case B: five by five chunks, the inner nine decorated.
        let kinds: &[&[&str]] = match d {
            0 => &[&["forest"], &["peaks", "slopes", "windswept_hills"], &["ocean"], &["jungle", "swamp"]],
            1 => &[&[""]],
            _ => &[&["end_highlands"]],
        };
        let areas: Vec<&Pick> =
            kinds.iter().filter_map(|k| picks.iter().find(|p| k.iter().any(|part| p.biome.contains(part)))).collect();
        let wide = parallel(areas.len(), |i| {
            let p = areas[i];
            let real = Real { t, plan: &plan, seed: p.seed, d };
            let mut worker = generator(t, p.seed, d).worker();
            let area = area(&mut worker, p.chunk, 2);
            let centers: Vec<ChunkPos> = around(p.chunk).map(|(x, z)| ChunkPos::new(x, z)).collect();
            real.chunks(&mut worker, &area, &centers)
        });
        let whole = picks.iter().zip(done.iter().map(|(w, _)| w)).map(|(p, w)| (p, w, 0u16));
        for (i, (p, w, case)) in whole.chain(areas.iter().zip(&wide).map(|(p, w)| (*p, w, 1))).enumerate() {
            if !w.problem.is_empty() {
                wrong += 1;
                println!(
                    "ERROR the oracle's world differs from Horizon's: {} seed {} chunk {} {} ({}) case {case}: {}",
                    DIMENSIONS[d], p.seed, p.chunk.x, p.chunk.z, p.biome, w.problem
                );
            }
            if case == 1 || i < [40, 15, 10][d] {
                files.whole(t, p.seed, d, case, w);
            }
        }
        for (p, (_, cases)) in picks.iter().zip(&done) {
            for c in cases {
                solo.i64(c.seed);
                solo.i64(c.next);
                solo.u16(d as u16);
                solo.u16(c.step);
                solo.u32(c.index);
                solo.i32(p.chunk.x);
                solo.i32(p.chunk.z);
                solo.u32(c.result);
                solo.u32(c.blocks.len() as u32);
                solo.u32(c.effects.len() as u32);
                solo.u32(0);
                files.states.blocks(t, &c.blocks, &mut solo);
                effects(&c.effects, &mut solo);
                solos += 1;
                errors += u32::from(c.result == 2);
            }
        }
    }
    files.chunks.save(dir, "fc_chunks.bin", 4);
    files.maps.save(dir, "fc_maps.bin", 40);
    files.states.out.save(dir, "fc_states.bin", 128);
    println!("fc_solo: {solos} features placed alone, {errors} stopped by an error");
    if wrong > 0 {
        println!("ERROR {wrong} chunks differ: fc_solo and fc_case are not written");
        return;
    }
    solo.save(dir, "fc_solo.bin", 4);
    files.states.out.save(dir, "fc_states.bin", 128);
    cases(t, dir, "fc", &core_rows(t, root), &mut files.states);
}

/// docs/oracle/dims.md: decorated chunks, finished terrain and biomes of the nether and the end. OUTDIR is a
/// directory under build/; the chunk list is the requester's.
pub fn dims(root: &str, dir: &str) {
    let t = Tables::load(root);
    let list = json(Path::new(&format!("{dir}/../../test/dim_chunks.json")));
    let mut all: Vec<(usize, i64, ChunkPos)> = (list.as_array().unwrap().iter())
        .map(|e| {
            let n = |i: usize| e[i].as_i64().unwrap();
            (n(0) as usize, n(1), ChunkPos::new(n(2) as i32, n(3) as i32))
        })
        .collect();
    let listed = all.len();
    let plans = [1, 2].map(|d| Plan::new(t, root, d));
    let done = parallel(listed, |i| {
        let (d, seed, chunk) = all[i];
        let mut worker = generator(t, seed, d).worker();
        let area = area(&mut worker, chunk, 1);
        Real { t, plan: &plans[d - 1], seed, d }.chunks(&mut worker, &area, &[chunk])
    });
    let mut files = Files { states: States::default(), chunks: Out::default(), maps: Out::default() };
    let (mut failed, mut wrong) = (0, 0);
    for ((d, seed, chunk), w) in all.iter().zip(&done) {
        files.whole(t, *seed, *d, 0, w);
        failed += w.failed;
        if !w.problem.is_empty() {
            wrong += 1;
            println!("ERROR the oracle's world differs from Horizon's: dim {d} seed {seed} chunk {} {}: {}", chunk.x, chunk.z, w.problem);
        }
    }
    println!("dm_chunks: {listed} chunks, {failed} features stopped by an error, {wrong} chunks differ in the oracle's world");
    for (d, places) in [(1, &[-27, -18, -9, 0, 9, 18, 27][..]), (2, &[-130, -65, 0, 65, 130][..])] {
        for seed in [42, 1234] {
            all.extend(places.iter().flat_map(|z| places.iter().map(move |x| (d, seed, ChunkPos::new(*x, *z)))));
        }
    }
    let ground = parallel(all.len(), |i| {
        let (d, seed, chunk) = all[i];
        let p = generator(t, seed, d).worker().generate_proto(chunk).unwrap();
        assert_eq!((p.terrain.min_y(), p.terrain.height()), LEVEL[d]);
        let rows = (0..p.terrain.height()).flat_map(|y| (0..256).map(move |i| (i & 15, y, i >> 4)));
        let states: Vec<BlockStateId> =
            rows.map(|(x, y, z)| p.terrain.block(chunk.x * 16 + x, LEVEL[d].0 + y, chunk.z * 16 + z)).collect();
        (states, p.noise_biome_sections().flatten().copied().collect::<Vec<BiomeId>>())
    });
    let (mut blocks, mut biomes, mut names) = (Out::default(), Out::default(), Vec::<BiomeId>::new());
    for ((d, seed, chunk), (states, quarts)) in all.iter().zip(&ground) {
        for out in [&mut blocks, &mut biomes] {
            out.i64(*seed);
            [*d as i32, chunk.x, chunk.z, LEVEL[*d].0, LEVEL[*d].1, 0].iter().for_each(|v| out.i32(*v));
        }
        states.iter().for_each(|s| blocks.u16(files.states.index(t, *s)));
        let start = biomes.0.len();
        for id in quarts {
            let i = names.iter().position(|n| n == id).unwrap_or_else(|| {
                names.push(*id);
                names.len() - 1
            });
            biomes.u16(i as u16);
        }
        biomes.0.resize(start - 32 + 3104, 0);
    }
    files.chunks.save(dir, "dm_chunks.bin", 4);
    blocks.save(dir, "dm_ground.bin", 131_104);
    files.states.out.save(dir, "dm_states.bin", 128);
    biomes.save(dir, "dm_biomes.bin", 3104);
    let mut out = Out::default();
    names.iter().for_each(|n| out.fixed(t.data.biome_name(*n).as_bytes(), 64));
    out.save(dir, "dm_biome_names.bin", 64);
}

// ---------------------------------------------------------------- configured features in formula worlds

#[derive(Clone, Copy)]
enum Y {
    At(i32),
    Top,
    Floor,
    Roof,
}
struct Row {
    features: Vec<String>,
    /// Cases that change something, per feature and setup.
    keep: usize,
    /// The last seed.
    limit: i64,
    runs: Vec<(usize, Y)>,
    edits: Vec<([i32; 3], &'static str)>,
    /// The world seed takes turns.
    turns: bool,
}
const TURNS: [i64; 4] = [0, 1, 1234, -99];

type Span = (i32, i32, &'static str);
/// The blocks of a column of a setup, later spans over earlier ones, and its top, floor and roof.
fn column(setup: usize, x: i32, z: i32) -> (Vec<Span>, [i32; 3]) {
    let (b, c) = (((x >> 2) + (z >> 3)) & 3, ((x >> 3) + (z >> 2)) & 3);
    let mut spans: Vec<Span> = Vec::new();
    match setup {
        0 | 1 | 14 => {
            spans.extend([(-64, -64, "bedrock"), (-63, -1, "deepslate"), (0, 65 + b, "stone")]);
            spans.extend([(66 + b, 68 + b, "dirt"), (69 + b, 69 + b, "grass_block")]);
            match setup {
                1 => spans.extend([(50, 68 + b, "packed_ice"), (69 + b, 69 + b, "snow_block")]),
                14 => spans.push((50, 69 + b, "packed_ice")),
                _ => {}
            }
        }
        2 | 3 => {
            let floor = if setup == 2 { "gravel" } else { "sand" };
            spans.extend([(-64, -64, "bedrock"), (-63, 38 + b, "stone"), (39 + b, 39 + b, floor), (40 + b, 62, "water")]);
        }
        4..=7 | 15 | 16 => {
            let rock = match setup {
                15 => "sulfur",
                16 => "packed_ice",
                _ => "stone",
            };
            spans.extend([(-64, -64, "bedrock"), (-63, -1, "deepslate"), (0, 100, rock)]);
            match setup {
                4 | 15 | 16 => spans.push((20 + b, 34 + c, "air")),
                5 => spans.extend([(20 + b, 34 + c, "air"), (20 + b, 24, "water")]),
                6 => spans.push((-40 + b, -26 + c, "air")),
                _ => {}
            }
        }
        8..=11 => {
            let ground = if setup == 11 { "blackstone" } else { "netherrack" };
            spans.extend([(0, 0, "bedrock"), (127, 127, "bedrock"), (1, 30, "lava"), (31, 39 + b, ground)]);
            spans.push((71 + c, 126, "netherrack"));
            match setup {
                9 => spans.push((39 + b, 39 + b, "crimson_nylium")),
                10 => spans.push((39 + b, 39 + b, "warped_nylium")),
                11 if b == 0 => spans.push((39, 39, "lava")),
                _ => {}
            }
        }
        12 => spans.push((40, 59 + b, "end_stone")),
        _ => {}
    }
    let top = match setup {
        0 | 1 | 14 => 70 + b,
        2 | 3 => 40 + b,
        _ => 60 + b,
    };
    let (floor, roof) = match setup {
        6 => (-40 + b, -26 + c),
        8..=11 => (40 + b, 70 + c),
        _ => (20 + b, 34 + c),
    };
    (spans, [top, floor, roof])
}
/// Dimension and biome of a setup.
fn place_of(setup: usize) -> (usize, &'static str) {
    match setup {
        0 | 7 => (0, "plains"),
        1 | 14 | 16 => (0, "ice_spikes"),
        2 => (0, "frozen_ocean"),
        3 => (0, "warm_ocean"),
        4 | 15 => (0, "dripstone_caves"),
        5 => (0, "lush_caves"),
        6 => (0, "deep_dark"),
        8 | 9 => (1, "crimson_forest"),
        10 => (1, "warped_forest"),
        11 => (1, "basalt_deltas"),
        12 => (2, "end_highlands"),
        _ => (2, "small_end_islands"),
    }
}
fn default_state(t: &Tables, name: &str) -> BlockStateId {
    t.registry.default_state(&format!("minecraft:{name}")).unwrap_or_else(|| panic!("no block {name}"))
}
fn formula(t: &'static Tables, setup: usize, center: ChunkPos, seed: i64) -> World {
    let (d, biome) = place_of(setup);
    let mut chunks = Vec::new();
    for (cz, cx) in (-2..=2).flat_map(|z| (-2..=2).map(move |x| (center.z + z, center.x + x))) {
        let (min, height) = LEVEL[d];
        let pos = ChunkPos::new(cx, cz);
        let mut chunk = TerrainChunk::new(pos, min, height, t.registry, t.data.block_states().clone()).ok().unwrap();
        for (z, x) in (0..16).flat_map(|z| (0..16).map(move |x| (cz * 16 + z, cx * 16 + x))) {
            for (from, to, name) in column(setup, x, z).0 {
                let state = default_state(t, name);
                for y in from..=to {
                    chunk.set_block_raw(x, y, z, state).ok().unwrap();
                }
            }
        }
        chunk.set_generation_stage(PreLightChunkStage::Terrain);
        chunk.prime_heightmaps(&HeightmapType::ALL).ok().unwrap();
        chunks.push(chunk);
    }
    let biome = Biomes::One(t.data.biome_id(&format!("minecraft:{biome}")).unwrap());
    World::new(t, chunks, generation(d), biome, Allowed::default(), seed, DIMENSIONS[d], center)
}
/// Raw writes, then the heightmaps of the touched chunks counted again.
fn write(world: &mut World, blocks: impl IntoIterator<Item = Block>) {
    let mut touched = BTreeSet::new();
    for (p, state) in blocks {
        let chunk = world.region.chunk_mut(p[0] >> 4, p[2] >> 4).ok().unwrap();
        chunk.set_block_raw(p[0], p[1], p[2], state).ok().unwrap();
        touched.insert((p[0] >> 4, p[2] >> 4));
    }
    for (x, z) in touched {
        world.region.chunk_mut(x, z).ok().unwrap().prime_heightmaps(&HeightmapType::ALL).ok().unwrap();
    }
}

struct Called {
    case: Case,
    world_seed: i64,
    setup: usize,
    origin: [i32; 3],
    edits: Vec<([i32; 3], BlockStateId)>,
}

/// The kept cases of one feature of a row, and what is worth reporting about it.
fn row(t: &'static Tables, row: &Row, name: &str) -> (Vec<Called>, String) {
    let Some(feature) = t.live.configured(&format!("minecraft:{name}")) else {
        return (Vec::new(), format!("ERROR Horizon has no feature {name}"));
    };
    let mut worlds: HashMap<(i32, i32, i64), World> = HashMap::new();
    let (mut kept, mut report) = (Vec::new(), String::new());
    let mut runs: Vec<(usize, Y, Vec<([i32; 3], &str)>)> =
        row.runs.iter().map(|(setup, y)| (*setup, *y, row.edits.clone())).collect();
    let mut i = 0;
    while i < runs.len() {
        let (setup, y, edits) = runs[i].clone();
        i += 1;
        worlds.clear();
        // Seed, world seed, x, z.
        let mut calls: Vec<(i64, i64, i32, i32)> = Vec::new();
        if name == "end_spike" {
            for world_seed in TURNS {
                let mut chunks = BTreeSet::new();
                for spike in spikes_for_seed(world_seed) {
                    if chunks.insert((spike.center_x >> 4, spike.center_z >> 4)) {
                        calls.push((calls.len() as i64 + 1, world_seed, spike.center_x, spike.center_z));
                    }
                }
            }
        } else {
            for seed in 1..=row.limit {
                let world_seed = if row.turns { TURNS[(seed - 1) as usize % 4] } else { 1234 };
                let s = seed as i32;
                calls.push((seed, world_seed, 8 + 16 * (s % 5) - 32 + s % 7, 3 + 16 * (s % 3) - 16 + s % 11));
            }
        }
        let keep = if name == "end_spike" { calls.len() } else { row.keep };
        let (mut placed, mut unplaced, mut errors, mut last) = (0, 0, 0, 0);
        for (seed, world_seed, x, z) in calls {
            if placed == keep {
                break;
            }
            last = seed;
            let [top, floor, roof] = column(setup, x, z).1;
            let height = match y {
                Y::At(y) => y,
                Y::Top => top,
                Y::Floor => floor,
                Y::Roof => roof,
            };
            let origin = [x, height, z];
            let key = (x >> 4, z >> 4, world_seed);
            let mut world =
                worlds.remove(&key).unwrap_or_else(|| formula(t, setup, ChunkPos::new(key.0, key.1), world_seed));
            let edits: Vec<Block> = edits
                .iter()
                .map(|(by, name)| ([x + by[0], height + by[1], z + by[2]], default_state(t, name)))
                .collect();
            let before: Vec<Block> = edits.iter().map(|(p, _)| (*p, world.region.block(*p).ok().unwrap())).collect();
            write(&mut world, edits.iter().copied());
            world.restart_level_random();
            let mut random = WorldgenRandom::new(XoroshiroRandom::new(seed));
            let result = catch_unwind(AssertUnwindSafe(|| {
                feature.place(&mut world, &mut random, origin, t.blocks).map_err(|e| e.to_string())
            }));
            let next = random.next_long();
            let whole = result.is_ok();
            let result = match result {
                Ok(Ok(placed)) => u32::from(placed),
                other => {
                    if errors == 0 {
                        let why = other.map_or("panic".to_owned(), |e| e.unwrap_err());
                        report += &format!("{name} setup {setup} seed {seed}: {why}\n");
                    }
                    errors += 1;
                    2
                }
            };
            let blocks = changed(&world);
            let effects = std::mem::take(&mut world.effects);
            let count = if blocks.is_empty() { &mut unplaced } else { &mut placed };
            *count += 1;
            if !blocks.is_empty() || *count <= 3 {
                let edits = edits.iter().map(|(p, s)| ([p[0] - x, p[1] - height, p[2] - z], *s)).collect();
                let case = Case { seed, next, step: 0, index: 0, result, blocks, effects };
                kept.push(Called { case, world_seed, setup, origin, edits });
            }
            // The world as it was, for the next seed. After a panic it is thrown away.
            if whole {
                let old = std::mem::take(&mut world.old);
                write(&mut world, old);
                write(&mut world, before);
                world.block_entities.clear();
                worlds.insert(key, world);
            }
        }
        if placed < keep || errors > 0 {
            report += &format!("{name} setup {setup}: {placed} of {keep} cases place something, {errors} errors, last seed {last}\n");
        }
        // Without enough rooms in the cave: a tunnel in solid rock.
        if name == "monster_room" && placed < 12 && setup == 4 {
            let tunnel = (0..8).flat_map(|z| (0..3).flat_map(move |y| (-1..=1).map(move |x| ([x, y, z], "air"))));
            runs.push((7, Y::Floor, tunnel.collect()));
        }
    }
    (kept, report)
}

/// `<prefix>_cases.bin` (`fc_case.bin`), `<prefix>_names.bin` and the states.
fn cases(t: &'static Tables, dir: &str, prefix: &str, rows: &[Row], states: &mut States) {
    let all: Vec<(&Row, &String)> = rows.iter().flat_map(|r| r.features.iter().map(move |f| (r, f))).collect();
    let mut names: Vec<&String> = Vec::new();
    let done = parallel(all.len(), |i| row(t, all[i].0, all[i].1));
    let (mut out, mut count) = (Out::default(), 0);
    for ((_, name), (called, report)) in all.iter().zip(&done) {
        print!("{report}");
        let feature = names.iter().position(|n| n == name).unwrap_or_else(|| {
            names.push(name);
            names.len() - 1
        });
        for c in called {
            count += 1;
            out.i64(c.case.seed);
            out.i64(c.world_seed);
            out.i64(c.case.next);
            out.u16(feature as u16);
            out.u16(c.setup as u16);
            c.origin.iter().for_each(|v| out.i32(*v));
            out.u32(c.case.result);
            out.u32(c.case.blocks.len() as u32);
            out.u32(c.case.effects.len() as u32);
            out.u32(c.edits.len() as u32);
            (0..6).for_each(|_| out.u32(0));
            for (p, state) in &c.edits {
                out.u8(p[0] as i8 as u8);
                out.u8(p[2] as i8 as u8);
                out.i16(p[1] as i16);
                out.u16(states.index(t, *state));
                out.u16(0);
            }
            states.blocks(t, &c.case.blocks, &mut out);
            effects(&c.case.effects, &mut out);
        }
    }
    let mut list = Out::default();
    names.iter().for_each(|n| list.fixed(format!("minecraft:{n}").as_bytes(), 64));
    println!("{prefix}: {count} cases of {} features", names.len());
    out.save(dir, if prefix == "fc" { "fc_case.bin" } else { "f2_cases.bin" }, 4);
    list.save(dir, &format!("{prefix}_names.bin"), 64);
    states.out.save(dir, &format!("{prefix}_states.bin"), 128);
}

/// The rows of features.md, section 4.
fn core_rows(t: &Tables, root: &str) -> Vec<Row> {
    let all = json(&Path::new(root).join("worldgen/features.json"));
    let mut rows = Vec::new();
    for full in all.as_object().unwrap().keys() {
        let name = full.strip_prefix("minecraft:").unwrap();
        let text = t.data.configured_feature_json(full).unwrap();
        let config: Value = serde_json::from_str(text).unwrap();
        let hanging = config["direction"] == "down" || text.replace(' ', "").contains("\"direction\":\"down\"");
        let nether = name.contains("crimson") || name.contains("warped");
        let (number, keep, runs) = match config["type"].as_str().unwrap().strip_prefix("minecraft:").unwrap() {
            "tree" if nether => continue,
            "tree" if name.contains("mangrove") => (1, 24, vec![(0, Y::Top), (2, Y::Top)]),
            "tree" => (1, 24, vec![(0, Y::Top)]),
            "fallen_tree" => (2, 12, vec![(0, Y::Top)]),
            "ore" | "scattered_ore" => (3, 6, vec![(if text.contains("nether") { 8 } else { 7 }, Y::At(40))]),
            "disk" | "spring_feature" => (4, 6, vec![(0, Y::Top), (2, Y::Top), (4, Y::Floor)]),
            "simple_block" | "block_column" | "sequence" | "overlay" => {
                let inside = if hanging { Y::Roof } else { Y::Floor };
                (5, 6, vec![(0, Y::Top), (2, Y::Top), (4, inside), (8, inside)])
            }
            "freeze_top_layer" => (6, 12, vec![(1, Y::At(0)), (2, Y::At(0))]),
            _ => continue,
        };
        let one = Row { features: vec![name.to_owned()], keep, limit: 300, runs, edits: Vec::new(), turns: false };
        rows.push((number, one));
    }
    rows.sort_by_key(|(number, _)| *number);
    rows.into_iter().map(|(_, row)| row).collect()
}

/// features2.md: f2_cases, f2_names, f2_states.
pub fn second(root: &str, dir: &str) {
    use Y::*;
    let t = Tables::load(root);
    let mut rows = Vec::new();
    let mut add = |names: &str, keep: usize, runs: &[(usize, Y)], edits: &[([i32; 3], &'static str)]| {
        rows.push(Row {
            features: names.split_whitespace().map(str::to_owned).collect(),
            keep,
            limit: 2000,
            runs: runs.to_vec(),
            edits: edits.to_vec(),
            turns: names == "amethyst_geode",
        });
    };
    add("blue_ice", 12, &[(2, At(58))], &[([0, -1, 0], "packed_ice"), ([1, 0, 0], "packed_ice")]);
    add("forest_rock", 24, &[(0, Top)], &[]);
    add("pile_hay pile_ice pile_melon pile_pumpkin pile_snow", 12, &[(0, Top)], &[]);
    add("bamboo_no_podzol bamboo_some_podzol", 24, &[(0, Top)], &[]);
    add("huge_brown_mushroom huge_red_mushroom", 12, &[(0, Top)], &[([0, -1, 0], "mycelium")]);
    add("ice_spike", 24, &[(1, Top)], &[]);
    add("ice_crevasse", 24, &[(14, Top)], &[]);
    add("iceberg_packed iceberg_blue", 24, &[(2, At(63))], &[]);
    add("lake_lava", 24, &[(0, Top), (4, Floor)], &[]);
    add("sulfur_pool", 12, &[(0, Top), (4, Floor)], &[]);
    add("warm_ocean_vegetation", 24, &[(3, Top)], &[]);
    add("vines", 12, &[(7, At(60))], &[([0, 0, 0], "air"), ([0, 1, 0], "air")]);
    add("bonus_chest void_start_platform desert_well sulfur_spring", 12, &[(0, Top)], &[]);
    add("pointed_dripstone dripstone_cluster", 24, &[(4, At(27))], &[]);
    add("sulfur_spike sulfur_spike_cluster", 12, &[(15, At(27))], &[]);
    add("icicle_cluster", 12, &[(16, At(27))], &[]);
    add("large_dripstone", 24, &[(4, At(27))], &[]);
    add("large_icicle", 12, &[(4, At(27))], &[]);
    add("glow_lichen sculk_vein", 12, &[(4, Floor), (4, Roof)], &[]);
    add("sculk_patch_deep_dark", 24, &[(6, Floor)], &[]);
    add("sculk_patch_ancient_city", 12, &[(6, Floor)], &[]);
    add("moss_patch moss_patch_bonemeal pale_moss_patch pale_moss_patch_bonemeal", 24, &[(4, Floor)], &[]);
    add("clay_with_dripleaves clay_pool_with_dripleaves", 24, &[(4, Floor)], &[]);
    add("moss_patch_ceiling", 24, &[(4, Roof)], &[]);
    add("underwater_magma", 12, &[(5, At(24))], &[]);
    add("rooted_azalea_tree rooted_sulfur_spring", 12, &[(4, Roof)], &[]);
    add("amethyst_geode", 24, &[(7, At(30))], &[]);
    add("monster_room", 24, &[(4, Floor)], &[]);
    add("fossil_coal fossil_diamonds", 12, &[(7, At(40))], &[]);
    add("crimson_fungus crimson_fungus_planted", 24, &[(9, Floor)], &[]);
    add("warped_fungus warped_fungus_planted", 12, &[(10, Floor)], &[]);
    add("delta small_basalt_columns large_basalt_columns", 24, &[(11, Floor)], &[]);
    add("basalt_blobs blackstone_blobs", 12, &[(8, At(60))], &[]);
    add("basalt_pillar", 12, &[(8, Roof)], &[]);
    add("glowstone_extra", 12, &[(8, Roof)], &[([0, 0, 0], "glowstone")]);
    add("weeping_vines", 12, &[(8, Roof)], &[]);
    add("chorus_plant", 24, &[(12, Top)], &[]);
    add("end_island", 12, &[(13, At(75))], &[]);
    add("end_gateway_delayed end_gateway_return end_platform", 3, &[(12, Top)], &[]);
    add("end_podium_active end_podium_inactive", 3, &[(12, Top)], &[]);
    add("end_spike", 12, &[(12, Top)], &[]);
    let pocket = (-2..=2).flat_map(|z| (-2..=0).flat_map(move |y| (-2..=2).map(move |x| ([x, y, z], "air"))));
    add("rooted_azalea_tree", 24, &[(0, At(50))], &pocket.collect::<Vec<_>>());
    cases(t, dir, "f2", &rows, &mut States::default());
}
