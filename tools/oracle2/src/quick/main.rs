//! Quick oracle: everything that needs only horizon-core, -world and -protocol: packets, damage and
//! food, world generation. usage: oracle2 RESOURCES OUTDIR [group...]
#[path = "../out.rs"]
mod out;
#[cfg(feature = "blockuse")]
mod block_use;
mod chunks;
#[cfg(feature = "features")]
mod feature_world;
#[cfg(feature = "features")]
mod features;
#[cfg(feature = "features2")]
mod features2;
mod packets;
mod packets2;
#[cfg(feature = "structure")]
mod structure;
mod vitals;
mod worldgen;

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let dir = &args[2];
    let want = |g: &str| args.len() == 3 || args[3..].iter().any(|a| a == g);
    if want("play") {
        packets::dump(dir);
        packets2::dump(dir);
        chunks::dump(dir);
    }
    #[cfg(feature = "blockuse")]
    if want("blockuse") {
        // OUTDIR is a directory under build/; the cases are the blocks agent's.
        block_use::run(&args[1], &format!("{dir}/../fixtures2/blocks/use.jsonl"), &format!("{dir}/blocks_use.txt")).unwrap();
    }
    #[cfg(feature = "features2")]
    if want("f2math") {
        features2::math(dir);
    }
    #[cfg(feature = "features")]
    {
        if want("fcorder") {
            features::math(dir);
            features::order(&args[1], dir);
        }
        if want("f2cases") {
            features::second(&args[1], dir);
        }
        if want("fcreal") {
            features::real(&args[1], dir);
        }
        if want("dims") {
            features::dims(&args[1], dir);
        }
    }
    #[cfg(feature = "structure")]
    {
        if want("sgstarts") {
            structure::starts(&args[1], dir);
        }
        if want("sgblocks") {
            structure::blocks(&args[1], dir);
        }
    }
    if want("vitals") {
        vitals::dump(dir);
    }
    if want("worldgen") {
        worldgen::dump(&args[1], dir);
    }
}
