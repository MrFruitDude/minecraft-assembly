//! The prepared resources, loaded as Horizon's own menu_fixture and recipe_fixture probes load them.
use crate::{out::Out, test_resources};
use horizon_client::{
    banner::Banners,
    brewing::Brewing,
    crafting::Recipes,
    creative::Names,
    enchant::Enchantments,
    items::{ItemStack, Items},
    menu::Env,
    providers::Providers,
    stations::StationRecipes,
};
use horizon_protocol::registry::{Builtin, Ids};
use horizon_world::{
    loot::PackOverlay,
    native_load_context::{LoopContext, LoopSide},
};
use std::{path::Path, sync::Arc};

pub struct Data {
    pub items: Items,
    pub recipes: Recipes,
    pub stations: StationRecipes,
    pub enchantments: Enchantments,
    pub brewing: Brewing,
    pub banners: Banners,
    pub names: Names,
    pub providers: Providers,
    pub ids: Ids,
    pub context: Arc<LoopContext>,
    /// Recipe index in the pack by name.
    pub order: std::collections::HashMap<String, i32>,
}

impl Data {
    pub fn load(root: &str) -> Self {
        let root = Path::new(root);
        let defaults = horizon_world::item_defaults::read(root).unwrap();
        let items = Items::catalog(root, &PackOverlay::NONE, &defaults).unwrap();
        let load = test_resources::server_load();
        let recipes = Recipes::load(root, &items, &PackOverlay::NONE, &load).unwrap();
        let stations = StationRecipes::load(root, &items, &PackOverlay::NONE, &load);
        let builtin = Builtin::load(&Builtin::find(root).expect("registries.json")).unwrap();
        Self {
            brewing: Brewing::load(root, &items, &PackOverlay::NONE),
            banners: Banners::load(root, &defaults),
            enchantments: Enchantments::load(root, &defaults).unwrap(),
            names: Names::load(&horizon_assets::resource_source::ResourceSource::directory(
                root.to_path_buf(),
            ))
            .with_item_defaults(defaults.entries(), std::iter::empty()),
            providers: Providers::load(root),
            ids: builtin.get("minecraft:item").expect("item registry").clone(),
            context: test_resources::loop_context(LoopSide::Server),
            order: pack_recipes(&std::fs::read(std::env::var("ORACLE2_PACK").expect("ORACLE2_PACK")).unwrap())
                .into_iter()
                .zip(0..)
                .collect(),
            items,
            recipes,
            stations,
        }
    }

    pub fn env(&self) -> Env<'_> {
        Env {
            crafting_remainder: None,
            player: None,
            player_entity_id: None,
            loop_context: &self.context,
            items: &self.items,
            recipes: &self.recipes,
            brewing: &self.brewing,
            banners: &self.banners,
            station_recipes: &self.stations,
            stonecutting: None,
            enchantments: &self.enchantments,
            names: &self.names,
            trade: None,
            maps: None,
            limited_crafting: false,
            can_equip: None,
            known_recipes: None,
            slot_rules: None,
            item_names: None,
        }
    }

    pub fn id(&self, item: &str) -> u16 {
        self.ids.id(item).unwrap_or_else(|| panic!("no registry id for an item")) as u16
    }

    pub fn recipe(&self, name: &str) -> i32 {
        self.order[name.trim_start_matches("minecraft:")]
    }

    /// The items in registry order, without air.
    pub fn all_items(&self) -> Vec<Arc<str>> {
        (1..self.ids.names.len() as i32)
            .map(|i| Arc::from(self.ids.name(i).unwrap()))
            .collect()
    }

    /// Stack8: u16 item id, u16 count, u16 damage, u16 flags (1: has other components too).
    pub fn stack(&self, out: &mut Out, stack: Option<&ItemStack>) {
        match stack.filter(|s| s.count > 0) {
            None => out.u64(0),
            Some(s) => {
                out.u16(self.id(&s.item));
                out.u16(s.count as u16);
                out.u16(s.damage as u16);
                out.u16(u16::from(s.extra.is_some()));
            }
        }
    }
}

/// `nextInt(n)`.
pub trait Below {
    fn below(&mut self, n: i32) -> i32;
}
impl<R: horizon_core::random::RandomSource> Below for R {
    fn below(&mut self, n: i32) -> i32 {
        self.next_int_bound(n).unwrap()
    }
}

/// Recipe names (without namespace) in the order of the pack's SEC_RECIPES.
pub fn pack_recipes(pack: &[u8]) -> Vec<String> {
    let word = |at: usize| u32::from_le_bytes(pack[at..at + 4].try_into().unwrap()) as usize;
    let section = |n: usize| (word(16 + n * 16), word(24 + n * 16));
    let (strings, (at, len)) = (section(0).0, section(11));
    (0..len / 48)
        .map(|i| {
            let s = &pack[strings + word(at + i * 48)..];
            let end = s.iter().position(|b| *b == 0).unwrap();
            let name = std::str::from_utf8(&s[..end]).unwrap();
            name.trim_start_matches("minecraft:").to_owned()
        })
        .collect()
}

pub fn stack(item: &str, count: u32, damage: u32) -> ItemStack {
    ItemStack {
        item: Arc::from(item),
        count,
        damage,
        extra: None,
        stack_id: Default::default(),
    }
}
