//! docs/oracle/worldgen.md: density functions, noises, terrain, biomes. No structures.
use crate::out::Out;
use horizon_core::{
    biome::{BiomeZoom, obfuscate_seed},
    density::{DensitySampler, SamplerContext, graph::DensityCompiler},
    noise::{DensityVolume, Noise, NoiseStack},
    position::{BlockPos, ChunkPos},
    random::{LegacyRandom, PositionalRandom, RandomSource, XoroshiroRandom},
};
use horizon_world::{
    heightmap::HeightmapType,
    registry::{BlockRegistry, BlockStateId},
    worldgen::{
        aquifer::{
            AquiferConfig, AquiferField, AquiferSamplers, DisabledAquifer, GlobalFluidPicker,
            NoiseBasedAquifer, RegistryAquiferBlockStates,
        },
        anchor::WorldGenerationContext,
        carver::{CarverCatalog, WorldCarver, generate_carving_mask},
        decode_noise,
        density::DensityRegistry,
        generator::{GeneratorData, OverworldGenerator, ProtoChunk},
        material_surface::{ClayBandBlocks, MaterialSurface},
        router::{NoiseRouter, RouterField, RouterSamplers},
        terrain::{TerrainAquifer, TerrainBlockStates, TerrainChunk, fill_noise},
    },
};
use serde_json::Value;
use std::{collections::BTreeMap, path::Path, sync::Arc};

const SEEDS: [i64; 4] = [0, 1, 1234, -99];
const CHUNKS: [(i32, i32); 20] = [
    (0, 0), (1, 0), (0, 1), (-1, -1), (7, -13), (-40, 25), (100, 100), (-128, 64), (312, -7),
    (-512, -512), (1000, 2000), (-1875, 1250), (62, -310), (625, 625), (-2500, 40), (3, -900),
    (5000, -5000), (-31250, 31250), (-8, 8), (200, -200),
];
const NETHER_CHUNKS: [usize; 7] = [0, 1, 2, 3, 4, 5, 6];
/// Section 14 of the request: dimension, seed, chunk. Rare terrain, appended after everything else.
const RARE: [(usize, i64, (i32, i32)); 12] = [
    (0, -99, (633, 633)), (0, -99, (-2532, 2743)), (0, 1, (1899, 1899)), (0, 1, (-2110, -2954)),
    (0, 1, (-2954, -2110)), (0, 0, (-2321, -1899)), (0, 0, (-2110, -2743)), (0, 1234, (-1899, -633)),
    (0, 0, (-20, -6)), (1, 1234, (-2954, -211)), (1, -99, (-1688, -1266)), (2, 0, (1, 0)),
];
/// A chunk and what it goes into besides biomes and heights: wg_final, wg_blocks, wg_mask and wg_post.
type Wanted = ((i32, i32), [bool; 3]);

fn mix(n: u64) -> u64 {
    let mut n = n.wrapping_mul(0x9E37_79B9_7F4A_7C15);
    n ^= n >> 32;
    n = n.wrapping_mul(0xD6E8_FEB8_6659_FD93);
    n ^ n >> 32
}
fn point(i: u64, min_y: i32, height: i32) -> [i32; 3] {
    let mut p = [
        (mix(3 * i) % 40001) as i32 - 20000,
        min_y + (mix(3 * i + 2) % height as u64) as i32,
        (mix(3 * i + 1) % 40001) as i32 - 20000,
    ];
    if i % 4 == 0 {
        p = [p[0] & !3, p[1] & !7, p[2] & !3];
    }
    p
}

struct Dim {
    settings: &'static str,
    dimension: &'static str,
    default: &'static str,
    /// The noise settings' range.
    min_y: i32,
    height: i32,
}
const DIMS: [Dim; 3] = [
    Dim { settings: "minecraft:overworld", dimension: "minecraft:overworld", default: "minecraft:stone", min_y: -64, height: 384 },
    Dim { settings: "minecraft:nether", dimension: "minecraft:the_nether", default: "minecraft:netherrack", min_y: 0, height: 128 },
    Dim { settings: "minecraft:end", dimension: "minecraft:the_end", default: "minecraft:end_stone", min_y: 0, height: 128 },
];

type Texts = BTreeMap<String, String>;
struct Data {
    noises: Texts,
    densities: Texts,
    settings: Vec<Value>,
    registry: &'static BlockRegistry,
    generator: Arc<GeneratorData>,
    /// The carvers of every biome.
    carvers: BTreeMap<String, Vec<Arc<WorldCarver>>>,
}
struct Compiled {
    router: RouterSamplers,
    aquifer: Option<AquiferSamplers>,
}
impl Compiled {
    fn field(&self, i: usize) -> Option<&Arc<dyn DensitySampler>> {
        if i < 8 {
            Some(self.router.get(RouterField::ALL[i]))
        } else {
            self.aquifer.as_ref().map(|a| a.get(AquiferField::ALL[i - 8]))
        }
    }
}

impl Data {
    fn load(root: &str) -> Self {
        let dir = Path::new(root).join("worldgen");
        let read = |name: &str| -> Texts {
            serde_json::from_str(&std::fs::read_to_string(dir.join(name)).unwrap()).unwrap()
        };
        let facts = std::fs::File::open(Path::new(root).join("facts.json")).unwrap();
        let registry: &'static _ = Box::leak(Box::new(BlockRegistry::from_facts_json(facts).unwrap()));
        let settings = read("settings.json");
        let catalog = CarverCatalog::from_json(&read("carvers.json")).unwrap();
        let carvers = read("biomes.json")
            .into_iter()
            .map(|(name, json)| {
                let biome: Value = serde_json::from_str(&json).unwrap();
                (name, catalog.decode_set(&biome["carvers"].to_string()).unwrap())
            })
            .collect();
        Self {
            carvers,
            noises: read("noises.json"),
            densities: read("densities.json"),
            settings: DIMS.iter().map(|d| serde_json::from_str(&settings[d.settings]).unwrap()).collect(),
            registry,
            generator: GeneratorData::load(&dir, registry).unwrap(),
        }
    }
    fn compile(&self, dim: usize, seed: i64) -> Compiled {
        let s = &self.settings[dim];
        let mut registry = DensityRegistry::from_json(&self.noises, &self.densities).unwrap();
        let router = NoiseRouter::from_json(&s["noise_router"].to_string(), &mut registry).unwrap();
        let aquifer = s
            .get("aquifers")
            .filter(|v| !v.is_null())
            .map(|v| AquiferConfig::from_json(&v.to_string(), &mut registry).unwrap());
        let legacy = s["legacy_random_source"].as_bool().unwrap_or(false);
        let mut compiler = DensityCompiler::new_seeded(registry.into_graph(), seed, legacy);
        Compiled {
            router: router.compile(&mut compiler).unwrap(),
            aquifer: aquifer.map(|a| a.compile(&mut compiler).unwrap()),
        }
    }
}

/// An index list of names in the order they first occur.
#[derive(Default)]
struct Names(Vec<String>, BTreeMap<String, usize>);
impl Names {
    fn index(&mut self, name: String) -> usize {
        if let Some(i) = self.1.get(&name) {
            return *i;
        }
        self.0.push(name.clone());
        self.1.insert(name, self.0.len() - 1);
        self.0.len() - 1
    }
    fn save(&self, dir: &str, file: &str, size: usize) {
        let mut out = Out::default();
        self.0.iter().for_each(|n| out.fixed(n.as_bytes(), size));
        out.save(dir, file, size);
    }
}

pub fn dump(root: &str, dir: &str) {
    let data = Data::load(root);
    scalars(&data, dir);
    volumes(&data, dir);
    named(&data, dir);
    noises(&data, dir);
    zoom(dir);
    chunks(&data, dir);
}

fn value(s: &Arc<dyn DensitySampler>, p: [i32; 3]) -> f32 {
    s.sample_value(&mut SamplerContext::cached(), p).unwrap()
}
fn volume(s: &Arc<dyn DensitySampler>, sizes: [i32; 3], min: [i32; 3], steps: [i32; 3]) -> Vec<f32> {
    let mut buffer = vec![0.0; sizes.iter().product::<i32>() as usize];
    let volume = DensityVolume::new(sizes, min, steps).unwrap();
    s.sample_volume(&mut SamplerContext::cached(), &mut buffer, volume).unwrap();
    buffer
}

fn scalars(data: &Data, dir: &str) {
    let mut out = Out::default();
    for seed in SEEDS {
        for (d, dim) in DIMS.iter().enumerate() {
            let c = data.compile(d, seed);
            for field in 0..14 {
                let Some(s) = c.field(field) else { continue };
                for i in 0..64 {
                    let p = point(i, dim.min_y, dim.height);
                    out.i64(seed);
                    out.u16(d as u16);
                    out.u16(field as u16);
                    p.iter().for_each(|v| out.i32(*v));
                    out.f32(value(s, p));
                    out.u32(0);
                }
            }
        }
    }
    out.save(dir, "wg_scalar.bin", 32);
}

fn volumes(data: &Data, dir: &str) {
    let mut out = Out::default();
    // Every fourth of the combinations keeps the file small; every field and shape is there.
    let runs = [(0, 0, CHUNKS[0]), (0, 1234, CHUNKS[4]), (1, -99, CHUNKS[4]), (2, 1, CHUNKS[11])];
    for (run, (d, seed, (cx, cz))) in runs.into_iter().enumerate() {
        let (dim, c) = (&DIMS[d], data.compile(d, seed));
        let (bx, bz) = (cx * 16, cz * 16);
        let shapes = [
            ([5, dim.height / 8 + 1, 5], [bx, dim.min_y, bz], [4, 8, 4]),
            ([4, dim.height / 4, 4], [bx, dim.min_y, bz], [4, 4, 4]),
            ([16, 16, 16], [bx, 48, bz], [1, 1, 1]),
            ([3, 5, 2], [bx + 1, 3, bz - 2], [7, 3, 5]),
            ([9, 7, 6], [bx - 3, 5, bz + 1], [1, 1, 1]),
            ([1, 24, 1], [bx + 5, 0, bz + 9], [1, 1, 1]),
        ];
        for field in 0..14 {
            let Some(s) = c.field(field) else { continue };
            for (shape, (sizes, min, steps)) in shapes.iter().enumerate() {
                if (run + field + shape) % 4 != 0 {
                    continue;
                }
                let start = out.0.len();
                let values = volume(s, *sizes, *min, *steps);
                out.i64(seed);
                out.u16(d as u16);
                out.u16(field as u16);
                out.u32(shape as u32);
                [sizes, min, steps].into_iter().flatten().for_each(|v| out.i32(*v));
                out.i32(values.len() as i32);
                out.u64(0);
                values.iter().for_each(|v| out.f32(*v));
                out.0.resize(start + 16448, 0);
            }
        }
    }
    out.save(dir, "wg_volume.bin", 16448);
}

fn named(data: &Data, dir: &str) {
    let mut out = Out::default();
    for seed in [0, -99] {
        for name in data.densities.keys() {
            let legacy = name.starts_with("minecraft:nether/") || name.starts_with("minecraft:end/");
            let registry = DensityRegistry::from_json(&data.noises, &data.densities).unwrap();
            let id = registry.reference(name).unwrap();
            let mut compiler = DensityCompiler::new_seeded(registry.into_graph(), seed, legacy);
            let s = compiler.get_sampler(id).unwrap();
            out.fixed(name.as_bytes(), 80);
            out.i64(seed);
            let shape = [[3, 6, 3], [16, 40, -32], [4, 8, 4]];
            shape.iter().flatten().for_each(|v| out.i32(*v));
            out.i32(i32::from(legacy));
            volume(&s, shape[0], shape[1], shape[2]).iter().for_each(|v| out.f32(*v));
            volume(&s, [7; 3], [13, 61, -5], [1; 3]).iter().for_each(|v| out.f32(*v));
            out.i32(0);
            for i in 0..32 {
                let p = point(i, -64, 384);
                p.iter().for_each(|v| out.i32(*v));
                out.f32(value(&s, p));
            }
        }
    }
    out.save(dir, "wg_named.bin", 80 + 8 + 36 + 4 + 54 * 4 + 343 * 4 + 4 + 32 * 16);
}

fn noises(data: &Data, dir: &str) {
    let mut out = Out::default();
    let mut row = |name: &str, seed: i64, mode: i32, noise: NoiseStack| {
        out.fixed(name.as_bytes(), 64);
        out.i64(seed);
        out.i32(mode);
        out.i32(0);
        for i in 0..8 {
            let p = point(i, -64, 384).map(|v| f64::from(v) * 0.37);
            out.f32(Noise::get3(&noise, p[0], p[1], p[2]));
        }
        Noise::range(&noise).unwrap().iter().for_each(|v| out.f32(*v));
        out.u64(0);
        let mut buffer = [0.0; 108];
        let volume = DensityVolume::new([3, 12, 3], [-7, -20, 9], [1; 3]).unwrap();
        Noise::add_to_volume(&noise, &mut buffer, volume, 0.7, 1.3, 1.0).unwrap();
        buffer.iter().for_each(|v| out.f32(*v));
    };
    for seed in [0, -99] {
        for (name, json) in &data.noises {
            let noise = decode_noise(json).unwrap();
            let mut random = XoroshiroRandom::new(seed).fork_positional().from_hash_of(name);
            row(name, seed, 0, noise.create(&mut random).unwrap());
            let mut random = LegacyRandom::new(seed).fork_positional().from_hash_of(name);
            row(name, seed, 1, noise.create(&mut random).unwrap());
            if name == "minecraft:nether/temperature" || name == "minecraft:nether/vegetation" {
                row(name, seed, 2, noise.create_for_legacy_nether_biome(&mut LegacyRandom::new(seed)).unwrap());
            }
        }
    }
    out.save(dir, "wg_noise.bin", 560);
}

fn zoom(dir: &str) {
    let mut out = Out::default();
    for seed in SEEDS {
        let hashed = obfuscate_seed(seed);
        let zoom = BiomeZoom::new(hashed);
        for i in 0..512 {
            let p = point(i, -64, 384);
            out.i64(seed);
            out.i64(hashed);
            p.iter().for_each(|v| out.i32(*v));
            zoom.quart_at_block(BlockPos::new(p[0], p[1], p[2])).iter().for_each(|v| out.i32(*v));
            out.u64(0);
        }
    }
    out.save(dir, "wg_zoom.bin", 48);
}

/// A chunk's states in the order of files 6, 10 and 13.
fn states<B: TerrainBlockStates>(chunk: &TerrainChunk<'_, B>, height: i32) -> Vec<BlockStateId> {
    let mut all = Vec::with_capacity(height as usize * 256);
    for section in 0..height as usize / 16 {
        let section = chunk.section(section).unwrap();
        all.extend((0..4096).map(|i| section.get(i).unwrap()));
    }
    all
}

fn chunks(data: &Data, dir: &str) {
    let (mut names, mut biome_names) = (Names::default(), Names::default());
    let (mut fin, mut blocks, mut biomes, mut heights, mut post, mut climate) =
        (Out::default(), Out::default(), Out::default(), Out::default(), Out::default(), Out::default());
    let (mut masks, mut surface) = (Out::default(), Out::default());
    let mut passes: Vec<(usize, i64, Vec<Wanted>, bool)> = Vec::new();
    for d in 0..DIMS.len() {
        for (n, seed) in SEEDS.into_iter().enumerate() {
            let list: Vec<usize> = if d == 0 { (0..20).collect() } else { NETHER_CHUNKS.to_vec() };
            // The big files take four chunks: two overworld ones, one of the nether, one of the end.
            let big = |i: usize| [(0, 0, 0), (0, 2, 5), (1, 1, 3), (2, 3, 4)].contains(&(d, n, i));
            let list = list.into_iter().map(|i| (CHUNKS[i], [big(i), big(i), i % 4 == 0])).collect();
            passes.push((d, seed, list, true));
        }
    }
    passes.extend(RARE.map(|(d, seed, at)| (d, seed, vec![(at, [false, true, true])], false)));
    for (d, seed, list, first) in passes {
        let dim = &DIMS[d];
        let compiled = data.compile(d, seed);
        let generator = OverworldGenerator::for_world(
            data.generator.clone(), seed, "minecraft:normal", dim.dimension, false,
        )
        .unwrap();
        for ((cx, cz), [whole, stages, sampled]) in list {
            let mut proto = generator.worker().generate_proto(ChunkPos::new(cx, cz)).unwrap();
            let (min_y, height) = (proto.terrain.min_y(), proto.terrain.height());
            let head = |out: &mut Out, rest: [i32; 3]| {
                out.i64(seed);
                [d as i32, cx, cz].iter().chain(&rest).for_each(|v| out.i32(*v));
            };
            if whole {
                let density = volume(
                    compiled.router.get(RouterField::FinalDensity),
                    [16, dim.height, 16], [cx * 16, dim.min_y, cz * 16], [1; 3],
                );
                let start = fin.0.len();
                head(&mut fin, [dim.height, dim.min_y, 0]);
                density.iter().for_each(|v| fin.f32(*v));
                fin.0.resize(start + 393_248, 0);
            }
            if stages {
                let raw = terrain(data, d, seed, &compiled, (cx, cz));
                let full = states(&proto.terrain, height);
                for (stage, min_y, height, all) in [(0, dim.min_y, dim.height, raw), (3, min_y, height, full)] {
                    let start = blocks.0.len();
                    head(&mut blocks, [stage, min_y, height]);
                    all.iter().for_each(|s| blocks.u16(names.index(state_name(data, *s)) as u16));
                    blocks.0.resize(start + 196_640, 0);
                }
            }
            biome_record(&proto, data, &mut biome_names, &mut biomes, |out| {
                head(out, [min_y, height, 0]);
            });
            height_record(&mut proto, &mut heights, |out| {
                head(out, [0; 3]);
            });
            if sampled && d < 2 {
                mask_record(data, d, seed, &generator, (cx, cz), &mut masks);
            }
            if sampled {
                let start = post.0.len();
                // The offsets of a section are packed as vanilla packs them: x | y << 4 | z << 8.
                let mut marks: Vec<u32> = proto.terrain.postprocessing().iter().enumerate()
                    .flat_map(|(s, list)| list.iter().map(move |o| {
                        let o = u32::from(*o);
                        (s as u32 * 16 + (o >> 4 & 15)) << 8 | (o >> 8 & 15) << 4 | o & 15
                    }))
                    .collect();
                marks.sort_unstable();
                marks.dedup();
                head(&mut post, [marks.len() as i32, 0, 0]);
                marks.iter().take(4096).for_each(|m| post.u32(*m));
                post.0.resize(start + 16416, 0);
            }
        }
        if first && d == 0 {
            surface_records(data, seed, &compiled, &mut names, &mut surface);
        }
        if first && d < 2 {
            let sampler = compiled.router.climate_sampler();
            for i in 0..256 {
                let quart = point(i, dim.min_y, dim.height).map(|v| v >> 2);
                let t = sampler.sample(&mut SamplerContext::cached(), quart).unwrap();
                let biome = generator.worker().noise_biomes(&[quart])[0].clone().unwrap();
                climate.i64(seed);
                climate.i32(d as i32);
                climate.i32(biome_names.index(biome) as i32);
                quart.iter().for_each(|v| climate.i32(*v));
                climate.i32(0);
                [t.temperature, t.humidity, t.continentalness, t.erosion, t.depth, t.weirdness]
                    .iter()
                    .for_each(|v| climate.i64(*v));
            }
        }
    }
    fin.save(dir, "wg_final.bin", 393_248);
    blocks.save(dir, "wg_blocks.bin", 196_640);
    names.save(dir, "wg_states.bin", 128);
    biomes.save(dir, "wg_biomes.bin", 3104);
    biome_names.save(dir, "wg_biome_names.bin", 64);
    climate.save(dir, "wg_climate.bin", 80);
    heights.save(dir, "wg_heights.bin", 2080);
    post.save(dir, "wg_post.bin", 16416);
    masks.save(dir, "wg_mask.bin", 12_320);
    surface.save(dir, "wg_surface.bin", 40);
}

/// The caves and canyons of the 17 x 17 chunks around, before any block is replaced.
fn mask_record(data: &Data, d: usize, seed: i64, generator: &OverworldGenerator, (cx, cz): (i32, i32), out: &mut Out) {
    let dim = &DIMS[d];
    let sea = data.settings[d]["sea_level"].as_i64().unwrap() as i32;
    let generation = WorldGenerationContext::new(dim.min_y, dim.height, sea);
    let mut worker = generator.worker();
    let mask = generate_carving_mask(seed, ChunkPos::new(cx, cz), generation, false, |origin| {
        let quart = [origin.x.wrapping_shl(4) >> 2, 0, origin.z.wrapping_shl(4) >> 2];
        let biome = worker.noise_biomes(&[quart])[0].clone().unwrap();
        Ok::<_, std::convert::Infallible>(data.carvers[&biome].as_slice())
    })
    .unwrap();
    let mut bits = vec![0u8; 12_288];
    let mut count = 0;
    for c in mask.columns() {
        for y in c.min_y..=c.max_y {
            let i = ((y - dim.min_y) * 256 + (c.z & 15) * 16 + (c.x & 15)) as usize;
            count += i32::from(bits[i >> 3] >> (i & 7) & 1 == 0);
            bits[i >> 3] |= 1 << (i & 7);
        }
    }
    out.i64(seed);
    [d as i32, cx, cz, dim.min_y, dim.height, count].iter().for_each(|v| out.i32(*v));
    out.fixed(&bits, 12_288);
}

fn surface_records(data: &Data, seed: i64, compiled: &Compiled, names: &mut Names, out: &mut Out) {
    let root = XoroshiroRandom::new(seed).fork_positional();
    let noise = |name: &str| -> Arc<dyn Noise> {
        let id = format!("minecraft:{name}");
        Arc::new(decode_noise(&data.noises[&id]).unwrap().create(&mut root.from_hash_of(&id)).unwrap())
    };
    let surface = MaterialSurface::new(
        root.clone(),
        ClayBandBlocks::from_registry(data.registry).unwrap(),
        noise("clay_bands_offset"),
        noise("surface"),
        noise("surface_secondary"),
    );
    let level = compiled.router.get(RouterField::ChunkSurfaceLevel);
    for i in 0..256 {
        let [x, _, z] = point(i, -64, 384);
        out.i64(seed);
        out.i32(x);
        out.i32(z);
        out.i32(surface.surface_depth(x, z));
        out.f32(value(level, [x, 0, z]));
        out.f64(surface.surface_secondary(x, z));
        out.u32(names.index(state_name(data, surface.band([x, 80, z]).unwrap())) as u32);
        out.u32(0);
    }
}

fn state_name(data: &Data, id: BlockStateId) -> String {
    let s = data.registry.state(id).unwrap();
    let list: Vec<_> = s.properties.iter().map(|(k, v)| format!("{k}={v}")).collect();
    if list.is_empty() { s.name.to_string() } else { format!("{}[{}]", s.name, list.join(",")) }
}

/// Stage 0: `fill_noise` alone.
fn terrain(data: &Data, d: usize, seed: i64, c: &Compiled, (cx, cz): (i32, i32)) -> Vec<BlockStateId> {
    let (dim, r) = (&DIMS[d], data.registry);
    let state = |name: &str| r.default_state(name).unwrap();
    let mut chunk = TerrainChunk::new(
        ChunkPos::new(cx, cz), dim.min_y, dim.height, r, data.generator.block_states().clone(),
    )
    .unwrap();
    let mut context = SamplerContext::cached();
    let volume = DensityVolume::new([16, dim.height, 16], [cx * 16, dim.min_y, cz * 16], [1; 3]).unwrap();
    let s = &data.settings[d];
    let picker = GlobalFluidPicker::new(
        s["sea_level"].as_i64().unwrap() as i32,
        state(s["default_fluid"].as_str().unwrap()),
        state("minecraft:lava"),
        state("minecraft:air"),
    );
    let mut aquifer: Box<dyn TerrainAquifer> = match &c.aquifer {
        Some(a) => Box::new(
            NoiseBasedAquifer::new(
                AquiferSamplers::new(AquiferField::ALL.map(|f| a.get(f).clone())),
                picker,
                XoroshiroRandom::new(seed).fork_positional().from_hash_of("minecraft:aquifer").fork_positional(),
                RegistryAquiferBlockStates::new(r).unwrap(),
                volume,
                &mut context,
            )
            .unwrap(),
        ),
        None => Box::new(DisabledAquifer::new(picker, state("minecraft:air"))),
    };
    let density = c.router.get(RouterField::FinalDensity);
    fill_noise(&mut chunk, volume, density.as_ref(), &mut context, aquifer.as_mut(), state(dim.default)).unwrap();
    states(&chunk, dim.height)
}

fn biome_record(p: &ProtoChunk, data: &Data, names: &mut Names, out: &mut Out, head: impl Fn(&mut Out)) {
    let start = out.0.len();
    head(out);
    for id in p.noise_biome_sections().flatten() {
        out.u16(names.index(data.generator.biome_name(*id).to_owned()) as u16);
    }
    assert!(out.0.len() - start <= 3104);
    out.0.resize(start + 3104, 0);
}

fn height_record(p: &mut ProtoChunk, out: &mut Out, head: impl Fn(&mut Out)) {
    use HeightmapType::{MotionBlocking, MotionBlockingNoLeaves, OceanFloor, WorldSurface};
    let kinds = [WorldSurface, OceanFloor, MotionBlocking, MotionBlockingNoLeaves];
    p.terrain.prime_heightmaps(&kinds).unwrap();
    head(out);
    for kind in kinds {
        let map = p.terrain.heightmap(kind).unwrap();
        for i in 0..256 {
            out.i16(map.first_available(i & 15, i >> 4).unwrap() as i16);
        }
    }
}
