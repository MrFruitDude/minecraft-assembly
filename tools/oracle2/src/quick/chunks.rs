//! play_chunks.bin: chunk packets with every palette width (docs/oracle/play.md).
use crate::{out::Out, packets::Gen};
use horizon_core::{nbt::Tag, random::{RandomSource, XoroshiroRandom}};
use horizon_protocol::{
    buf::set_bit,
    chunk::{BlockEntityInfo, ChunkData, LightData, Paletted, Section, Strategy},
    packets::play::{Clientbound, LevelChunkWithLight},
};

const SECTIONS: usize = 4;
/// Sizes of the block state and biome registries of 26.4.1.
const STATES: i32 = 37840;
const BIOMES: i32 = 68;
const DISTINCT_STATES: [usize; 14] = [1, 2, 3, 4, 5, 16, 17, 32, 33, 128, 129, 256, 257, 4096];
const DISTINCT_BIOMES: [usize; 8] = [1, 2, 3, 4, 5, 8, 9, 64];

fn bits(n: i32) -> u8 { (32 - (n - 1).leading_zeros()) as u8 }
/// 4096 ids below `size`, exactly `n` of them different.
fn cells(g: &mut Gen, n: usize, size: i32) -> Vec<i32> {
    let mut ids = Vec::new();
    while ids.len() < n {
        let id = g.below(size);
        if !ids.contains(&id) { ids.push(id) }
    }
    let mut all: Vec<i32> = (0..4096).map(|i| if i < n { ids[i] } else { ids[g.below(n as i32) as usize] }).collect();
    for i in (1..4096).rev() { all.swap(i, g.below(i as i32 + 1) as usize) }
    all
}

pub fn dump(dir: &str) {
    let g = &mut Gen(XoroshiroRandom::new(779));
    let mut out = Out::default();
    let mut offsets = Vec::new();
    for i in 0..16usize {
        let (cx, cz) = (g.below(4000) - 2000, g.below(4000) - 2000);
        let (mut states, mut biomes, mut sections) = (Vec::new(), Vec::new(), Vec::new());
        for s in 0..SECTIONS {
            let at = i * SECTIONS + s;
            let state = cells(g, DISTINCT_STATES[at % 14], STATES);
            let biome = cells(g, DISTINCT_BIOMES[(at + at / 8) % 8], BIOMES);
            sections.push(Section {
                non_empty: state.iter().filter(|v| **v != 0).count() as i16,
                fluids: g.below(4097) as i16,
                states: Paletted::from_values(&state, Strategy::Blocks, bits(STATES)),
                biomes: Paletted::from_values(&biome, Strategy::BlockBiomes, bits(BIOMES)),
            });
            states.extend(state);
            biomes.extend(biome);
        }
        // A layer is absent, empty or filled.
        let mut light = LightData { sky_mask: vec![], block_mask: vec![], empty_sky_mask: vec![], empty_block_mask: vec![], sky: vec![], block: vec![] };
        let mut masks = [0u32; 2];
        let mut layers = [Vec::new(), Vec::new()];
        for (which, all) in layers.iter_mut().enumerate() {
            for s in 0..SECTIONS + 2 {
                let kind = if i % 8 == 5 { 0 } else { g.below(4) };
                let layer = if kind > 1 { g.bytes(2048) } else { vec![0; 2048] };
                if kind > 0 { masks[which] |= 1 << s }
                let (filled, empty, sent) = if which == 0 { (&mut light.sky_mask, &mut light.empty_sky_mask, &mut light.sky) } else { (&mut light.block_mask, &mut light.empty_block_mask, &mut light.block) };
                match kind { 0 => {} 1 => set_bit(empty, s), _ => { set_bit(filled, s); sent.push(layer.clone()) } }
                all.extend(layer);
            }
        }
        // Heights (7 bits, 9 to a long): (cell * 7 + type) % 65.
        let heightmaps = [1, 4].map(|kind| (kind, (0..29i64).map(|l| (0..9i64).filter(|k| l * 9 + k < 256).fold(0, |v, k| v | ((l * 9 + k) * 7 + i64::from(kind)) % 65 << (7 * k))).collect())).to_vec();
        let block_entities: Vec<_> = (0..if i % 8 == 2 { 3 } else { 0 })
            .map(|_| BlockEntityInfo { packed_xz: g.byte(), y: g.below(64) as i16, kind: g.below(49), tag: Tag::compound([("n", Tag::Int(g.i()))]) })
            .collect();
        let count = block_entities.len();
        let packet = Clientbound::LevelChunkWithLight(LevelChunkWithLight { x: cx, z: cz, chunk: ChunkData { heightmaps, buffer: ChunkData::from_sections(&sections), block_entities }, light });
        assert!(packet.try_encode().is_ok());
        let body = packet.encode();
        // The id takes one byte. What is published decodes to the same chunk.
        let Clientbound::LevelChunkWithLight(back) = Clientbound::decode(i32::from(body[0]), &body[1..]).unwrap() else { panic!() };
        assert_eq!(back.chunk.sections(SECTIONS, bits(STATES), bits(BIOMES)).unwrap(), sections);
        for (s, section) in sections.iter().enumerate() {
            for c in 0..4096 {
                assert_eq!((section.states.get(c), section.biomes.get(c)), (states[s * 4096 + c], biomes[s * 4096 + c]));
            }
        }
        assert_eq!(Clientbound::LevelChunkWithLight(back), packet);
        offsets.push(out.0.len());
        for v in [body.len(), SECTIONS] { out.u32(v as u32) }
        out.i32(cx);
        out.i32(cz);
        for v in [masks[0], masks[1], count as u32, 0] { out.u32(v) }
        states.iter().chain(&biomes).for_each(|v| out.u16(*v as u16));
        layers.iter().for_each(|l| out.0.extend(l));
        out.0.extend(&body);
        while out.0.len() % 8 != 0 { out.u8(0) }
    }
    println!("play_chunks: {} records", offsets.len());
    out.save(dir, "play_chunks.bin", 8);
}
