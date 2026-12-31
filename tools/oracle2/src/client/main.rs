//! Heavy oracle: menus, recipes, furnaces, path finding and world generation, from Horizon's client
//! library and the prepared resources. usage: oracle2-client RESOURCES OUTDIR [group...]
extern crate horizon_client;
#[path = "../out.rs"]
mod out;
#[path = "../../../../reference/horizon/crates/horizon-client/src/test_resources.rs"]
mod test_resources;
#[allow(dead_code)]
#[path = "../../../../reference/horizon/crates/horizon-client/examples/probe/mob_ai_probe.rs"]
mod mob_ai_probe;
#[allow(dead_code)]
#[path = "../../../../reference/horizon/crates/horizon-client/examples/probe/natural_spawn_fixture.rs"]
mod natural_spawn_fixture;
#[allow(dead_code)]
#[path = "../../../../reference/horizon/crates/horizon-client/examples/probe/spawn_chunk_order_fixture.rs"]
mod spawn_chunk_order_fixture;
#[allow(dead_code)]
#[path = "../../../../reference/horizon/crates/horizon-client/examples/probe/spawn_rules_fixture.rs"]
mod spawn_rules_fixture;
#[allow(dead_code)]
#[path = "../../../../reference/horizon/crates/horizon-client/examples/probe/command_parse_fixture.rs"]
mod command_parse_fixture;
#[cfg(feature = "boat")]
mod boat;
#[cfg(feature = "cart")]
mod cart;
mod data;
mod entity;
#[cfg(feature = "enchfx")]
mod enchfx;
#[cfg(feature = "entmodel")]
mod entmodel;
#[cfg(feature = "horse")]
mod horse;
#[cfg(feature = "mounts")]
mod mounts;
mod host;
mod interp;
#[cfg(feature = "land")]
mod land;
mod loot;
mod menus;
mod models;
mod path;
mod probes;
#[cfg(feature = "projectile")]
mod projectile;
mod recipes;
mod spawn;
#[cfg(feature = "vitals")]
mod vitals;
#[cfg(feature = "water")]
mod water;
mod world;

use probes::args;

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let (root, dir) = (&args[1], &args[2]);
    let want = |g: &str| args.len() == 3 || args[3..].iter().any(|a| a == g);
    let data = ["recipe", "menu", "loot", "model", "entmodel", "enchfx"].iter().any(|g| want(g)).then(|| data::Data::load(root));
    if let Some(data) = &data {
        if want("recipe") {
            recipes::dump(data, dir);
        }
        if want("menu") {
            menus::dump(data, dir);
        }
        #[cfg(feature = "enchfx")]
        if want("enchfx") {
            enchfx::dump(data, dir);
        }
    }
    if want("spawners") {
        probes::spawners(root, dir);
    }
    if want("command") {
        probes::command(dir);
    }
    #[cfg(feature = "land")]
    if want("village") {
        land::village(root, dir);
    }
    #[cfg(feature = "land")]
    if want("trade") {
        land::trade(root, dir);
    }
    if ["path", "loot", "spawn", "entity", "host", "nether", "interp", "probes", "model", "projectile", "vitals", "entmodel", "water", "boat", "cart", "horse", "mounts", "land"].iter().any(|g| want(g)) {
        let res = world::Resources::load(root);
        if want("path") {
            path::dump(&res, dir);
        }
        if want("loot") {
            loot::dump(data.as_ref().unwrap(), &res, root, dir);
        }
        if want("entity") {
            entity::dump(&res, dir);
        }
        if want("interp") {
            interp::dump(&res, dir);
        }
        if want("host") {
            host::dump(&res, root, dir);
        }
        if want("nether") {
            host::nether(&res, root, dir);
        }
        #[cfg(feature = "entmodel")]
        if want("entmodel") {
            entmodel::dump(data.as_ref().unwrap(), &res, root, dir);
        }
        #[cfg(feature = "projectile")]
        if want("projectile") {
            projectile::dump(&res, dir);
        }
        #[cfg(feature = "boat")]
        if want("boat") {
            boat::dump(&res, dir);
        }
        #[cfg(feature = "cart")]
        if want("cart") {
            cart::dump(&res, dir);
        }
        #[cfg(feature = "horse")]
        if want("horse") {
            horse::dump(&res, dir);
        }
        #[cfg(feature = "mounts")]
        if want("mounts") {
            mounts::dump(&res, dir);
        }
        #[cfg(feature = "land")]
        if want("land") {
            land::dump(&res, root, dir);
        }
        #[cfg(feature = "water")]
        if want("water") {
            water::dump(&res, root, dir);
        }
        #[cfg(feature = "vitals")]
        if want("vitals") {
            vitals::dump(&res, dir);
        }
        if want("model") {
            models::dump(data.as_ref().unwrap(), &res, root, dir);
        }
        if want("probes") {
            probes::dump(&res, root, dir);
        }
        if want("spawn") {
            spawn::dump(&res, root, dir);
        }
    }
}
