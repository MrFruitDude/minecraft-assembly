import com.google.gson.*;
import com.mojang.serialization.JsonOps;
import dev.horizonlab.parity.ParityData;
import java.lang.reflect.*;
import java.nio.file.*;
import java.util.*;
import javax.imageio.ImageIO;
import net.minecraft.core.*;
import net.minecraft.core.component.DataComponents;
import net.minecraft.core.registries.*;
import net.minecraft.resources.*;
import net.minecraft.world.effect.*;
import net.minecraft.world.entity.*;
import net.minecraft.world.entity.ai.attributes.*;
import net.minecraft.world.flag.FeatureFlags;
import net.minecraft.world.item.*;
import net.minecraft.world.item.component.*;
import net.minecraft.world.item.consume_effects.*;
import net.minecraft.world.item.crafting.*;
import net.minecraft.world.item.enchantment.Enchantment;
import net.minecraft.world.level.*;
import net.minecraft.world.level.biome.Biome;
import net.minecraft.world.level.block.*;
import net.minecraft.world.level.block.entity.BlockEntityType;
import net.minecraft.world.level.block.sounds.BlockSoundSet;
import net.minecraft.world.level.block.state.*;
import net.minecraft.world.level.block.state.properties.Property;
import net.minecraft.world.level.material.FlowingFluid;
import net.minecraft.world.level.pathfinder.PathComputationType;
import net.minecraft.world.phys.shapes.*;

/** Reads the facts the data pack needs through the game's own accessors. Output: core.json, states.json. */
public final class PackExport {
    static final Gson GSON = new GsonBuilder().serializeSpecialFloatingPointValues().disableHtmlEscaping().create();
    static final EmptyBlockGetter VOID = EmptyBlockGetter.INSTANCE;

    static Object get(Object o, Class<?> c, String field) throws Exception {
        Field f = c.getDeclaredField(field);
        f.setAccessible(true);
        return f.get(o);
    }

    static Object call(Object o, Class<?> c, String method) throws Exception {
        Method m = c.getDeclaredMethod(method);
        m.setAccessible(true);
        return m.invoke(o);
    }

    static JsonArray arr(double... v) {
        var a = new JsonArray();
        for (double d : v) a.add(d);
        return a;
    }

    static String id(Holder<?> h) { return h.unwrapKey().orElseThrow().identifier().toString(); }

    /** Registry id of a sound event. Data files may write one inline by location, so look it up by name. */
    static int sound(Holder<net.minecraft.sounds.SoundEvent> h) {
        var r = BuiltInRegistries.SOUND_EVENT;
        return r.getOptional(h.value().location()).map(r::getId).orElseThrow();
    }

    static String className(Object o) {
        Class<?> c = o.getClass();
        while (c.getSimpleName().isEmpty()) c = c.getSuperclass();
        return c.getSimpleName();
    }

    /** "#tag", or the list of ids. */
    static <T> JsonElement holders(HolderSet<T> set) {
        var tag = set.unwrapKey();
        if (tag.isPresent()) return new JsonPrimitive("#" + tag.get().location());
        var a = new JsonArray();
        set.stream().forEach(h -> a.add(id(h)));
        return a;
    }

    /** Offsets and boundaries are multiples of 1/64; undo the rounding of subtracting a random offset. */
    static double snap(double v) {
        double r = Math.rint(v * 64) / 64;
        return Math.abs(r - v) < 1e-9 ? r + 0.0 : v;
    }

    static final Map<String, Integer> SHAPES = new LinkedHashMap<>();
    static final JsonArray SHAPE_LIST = new JsonArray();

    static int shape(VoxelShape s, boolean snap, net.minecraft.world.phys.Vec3 off) {
        if (snap) s = s.move(-off.x, -off.y, -off.z);
        var boxes = new JsonArray();
        for (var b : s.toAabbs()) {
            double[] v = {b.minX, b.minY, b.minZ, b.maxX, b.maxY, b.maxZ};
            if (snap) for (int i = 0; i < 6; i++) v[i] = snap(v[i]);
            boxes.add(arr(v));
        }
        String key = boxes.toString();
        return SHAPES.computeIfAbsent(key, k -> { SHAPE_LIST.add(boxes); return SHAPE_LIST.size() - 1; });
    }

    static boolean moves(VoxelShape a, VoxelShape b) { return Shapes.joinIsNotEmpty(a, b, BooleanOp.NOT_SAME); }

    @SuppressWarnings({"unchecked", "rawtypes"})
    static void blocks(JsonObject out, Path dir) throws Exception {
        Registry<BlockSoundSet> sets = ParityData.access.lookupOrThrow(Registries.BLOCK_SOUND_SET);
        var ignite = (Map<Block, Integer>) get(Blocks.FIRE, FireBlock.class, "igniteOdds");
        var burn = (Map<Block, Integer>) get(Blocks.FIRE, FireBlock.class, "burnOdds");
        var maxH = BlockBehaviour.class.getDeclaredMethod("getMaxHorizontalOffset");
        var maxV = BlockBehaviour.class.getDeclaredMethod("getMaxVerticalOffset");
        maxH.setAccessible(true);
        maxV.setAccessible(true);
        var blocks = new JsonArray();
        for (Block b : BuiltInRegistries.BLOCK) {
            var o = new JsonObject();
            o.addProperty("name", BuiltInRegistries.BLOCK.getKey(b).toString());
            var states = b.getStateDefinition().getPossibleStates();
            int first = Integer.MAX_VALUE;
            for (var s : states) first = Math.min(first, Block.getId(s));
            o.addProperty("first", first);
            o.addProperty("count", states.size());
            o.addProperty("default", Block.getId(b.defaultBlockState()));
            var props = new JsonArray();
            for (Property p : b.getStateDefinition().getProperties()) {
                var values = new JsonArray();
                for (Object v : p.getPossibleValues()) values.add(p.getName((Comparable) v));
                var po = new JsonObject();
                po.addProperty("name", p.getName());
                po.add("values", values);
                props.add(po);
            }
            o.add("props", props);
            o.addProperty("item", BuiltInRegistries.ITEM.getKey(b.asItem()).toString());
            o.addProperty("class", className(b));
            b.getLootTable().ifPresent(k -> o.addProperty("loot", k.identifier().toString()));
            for (BlockEntityType<?> t : BuiltInRegistries.BLOCK_ENTITY_TYPE)
                if (t.isValid(b.defaultBlockState())) { o.addProperty("betype", BuiltInRegistries.BLOCK_ENTITY_TYPE.getId(t)); break; }
            o.addProperty("ignite", ignite.getOrDefault(b, 0));
            o.addProperty("burn", burn.getOrDefault(b, 0));
            if (b.getBounceRestitution() != 0f) o.addProperty("bounce", b.getBounceRestitution());
            if (b.getFallDistanceReduction() != 0f) o.addProperty("fallred", b.getFallDistanceReduction());
            if (b.defaultBlockState().hasOffsetFunction()) {
                boolean y = false;
                for (int i = 0; i < 64; i++) y |= b.defaultBlockState().getOffset(new BlockPos(i * 7, 0, i * 13)).y != 0;
                o.addProperty("offset_h", (Float) maxH.invoke(b));
                o.addProperty("offset_v", y ? (Float) maxV.invoke(b) : 0f);
            }
            blocks.add(o);
        }
        out.add("blocks", blocks);

        try (var w = GSON.newJsonWriter(Files.newBufferedWriter(dir.resolve("states.json.tmp")))) {
            w.beginArray();
            var zero = BlockPos.ZERO;
            var other = new BlockPos(17, 0, 29);
            for (BlockState s : Block.BLOCK_STATE_REGISTRY) {
                Block b = s.getBlock();
                var o = new JsonObject();
                o.addProperty("id", Block.getId(s));
                o.addProperty("block", BuiltInRegistries.BLOCK.getId(b));
                var idx = new JsonArray();
                for (Property p : b.getStateDefinition().getProperties())
                    idx.add(((List) p.getPossibleValues()).indexOf(s.getValue(p)));
                o.add("v", idx);
                int f = 0;
                boolean offs = s.hasOffsetFunction();
                var off = s.getOffset(zero);
                var coll = s.getCollisionShape(VOID, zero);
                var outl = s.getShape(VOID, zero);
                boolean collMoves = offs && moves(coll, s.getCollisionShape(VOID, other));
                boolean outlMoves = offs && moves(outl, s.getShape(VOID, other));
                if (!coll.isEmpty()) f |= 1;
                if (s.isCollisionShapeFullBlock(VOID, zero)) f |= 2;
                if (s.canOcclude()) f |= 4;
                if (s.isSolidRender()) f |= 8;
                if (s.canBeReplaced()) f |= 16;
                if (s.requiresCorrectToolForDrops()) f |= 32;
                if (s.isRandomlyTicking()) f |= 64;
                if (s.hasBlockEntity()) f |= 128;
                if (s.propagatesSkylightDown()) f |= 256;
                if (s.useShapeForLightOcclusion()) f |= 512;
                var wl = b.getStateDefinition().getProperty("waterlogged");
                if (wl != null && s.getValue(wl).equals(Boolean.TRUE)) f |= 1024;
                if (s.isAir()) f |= 2048;
                if (s.isSolid()) f |= 4096;
                if (s.ignitedByLava()) f |= 8192;
                if (offs) f |= 16384;
                if (outlMoves) f |= 32768;
                if (collMoves) f |= 65536;
                o.addProperty("f", f);
                o.addProperty("hard", s.getDestroySpeed(VOID, zero));
                o.addProperty("resist", b.getExplosionResistance());
                o.addProperty("fric", b.getFriction());
                o.addProperty("speed", b.getSpeedFactor());
                o.addProperty("jump", b.getJumpFactor());
                o.addProperty("coll", shape(coll, collMoves, off));
                o.addProperty("outl", shape(outl, outlMoves, off));
                o.addProperty("light", s.getLightEmission());
                o.addProperty("damp", s.getLightDampening());
                var fluid = s.getFluidState();
                o.addProperty("fluid", BuiltInRegistries.FLUID.getKey(fluid.getType()).getPath());
                o.addProperty("famount", fluid.getAmount());
                o.addProperty("ffall", fluid.getType() instanceof FlowingFluid ff && ff.isFalling(fluid));
                int[] sturdy = new int[3];
                var kinds = new SupportType[] {SupportType.FULL, SupportType.CENTER, SupportType.RIGID};
                for (int k = 0; k < 3; k++)
                    for (Direction d : Direction.values())
                        if (s.isFaceSturdy(VOID, zero, d, kinds[k])) sturdy[k] |= 1 << d.ordinal();
                o.addProperty("full", sturdy[0]);
                o.addProperty("center", sturdy[1]);
                o.addProperty("rigid", sturdy[2]);
                o.addProperty("push", s.getPistonPushReaction().ordinal());
                o.addProperty("render", s.getRenderShape().name());
                o.addProperty("map", s.getMapColor(VOID, zero).id);
                int x = 0;
                if (s.isRedstoneConductor(VOID, zero)) x |= 1;
                if (s.isSignalSource()) x |= 2;
                if (s.hasAnalogOutputSignal()) x |= 4;
                if (s.isSuffocating(VOID, zero)) x |= 8;
                if (s.isPathfindable(PathComputationType.LAND)) x |= 16;
                if (s.isPathfindable(PathComputationType.WATER)) x |= 32;
                if (s.isPathfindable(PathComputationType.AIR)) x |= 64;
                o.addProperty("x", x);
                o.addProperty("instrument", s.instrument().ordinal());
                s.getSounds().ifPresent(k -> o.addProperty("sounds", sets.getId(sets.getValueOrThrow(k))));
                GSON.toJson(o, w);
            }
            w.endArray();
        }
        Files.move(dir.resolve("states.json.tmp"), dir.resolve("states.json"), StandardCopyOption.REPLACE_EXISTING);
        out.add("shapes", SHAPE_LIST);
        var ss = new JsonArray();
        for (var set : sets) {
            var o = new JsonObject();
            o.addProperty("name", sets.getKey(set).toString());
            o.addProperty("volume", set.volume());
            o.addProperty("pitch", set.pitch());
            var ev = new JsonArray();
            for (var e : List.of(set.breakSound(), set.stepSound(), set.placeSound(), set.hitSound(), set.fallSound()))
                ev.add(e.map(h -> sound(h)).orElse(-1));
            o.add("events", ev);
            ss.add(o);
        }
        out.add("sound_sets", ss);
    }

    static JsonArray effects(Iterable<MobEffectInstance> list) {
        var a = new JsonArray();
        for (var e : list) {
            var o = new JsonArray();
            o.add(BuiltInRegistries.MOB_EFFECT.getId(e.getEffect().value()));
            o.add(e.getDuration());
            o.add(e.getAmplifier());
            o.add((e.isAmbient() ? 1 : 0) | (e.isVisible() ? 2 : 0) | (e.showIcon() ? 4 : 0));
            a.add(o);
        }
        return a;
    }

    static void items(JsonObject out) throws Exception {
        var items = new JsonArray();
        var damage = ParityData.access.lookupOrThrow(Registries.DAMAGE_TYPE);
        for (Item it : BuiltInRegistries.ITEM) {
            var o = new JsonObject();
            var c = it.components();
            o.addProperty("name", BuiltInRegistries.ITEM.getKey(it).toString());
            if (it instanceof BlockItem bi) o.addProperty("block", BuiltInRegistries.BLOCK.getId(bi.getBlock()));
            o.addProperty("max", it.getDefaultMaxStackSize());
            o.addProperty("dmg", c.getOrDefault(DataComponents.MAX_DAMAGE, 0));
            o.addProperty("rarity", c.getOrDefault(DataComponents.RARITY, Rarity.COMMON).ordinal());
            o.addProperty("lang", it.getDescriptionId());
            o.addProperty("glint", c.getOrDefault(DataComponents.ENCHANTMENT_GLINT_OVERRIDE, false));
            var rem = it.getCraftingRemainder();
            if (rem != null) o.addProperty("remainder", id(rem.typeHolder()));
            var ench = c.get(DataComponents.ENCHANTABLE);
            if (ench != null) o.addProperty("ench", ench.value());
            var eq = c.get(DataComponents.EQUIPPABLE);
            if (eq != null) o.addProperty("slot", eq.slot().name());
            var res = c.get(DataComponents.DAMAGE_RESISTANT);
            if (res != null) {
                o.add("resistant", holders(res.types()));
                o.addProperty("fireproof", res.types().contains(damage.wrapAsHolder(damage.getValueOrThrow(net.minecraft.world.damagesource.DamageTypes.LAVA))));
            }
            var fuel = c.get(DataComponents.COOKING_FUEL);
            if (fuel != null) o.add("fuel", CookingFuel.CODEC.encodeStart(RegistryOps.create(JsonOps.INSTANCE, ParityData.lookup), fuel).getOrThrow());
            var brew = c.get(DataComponents.BREWING_FUEL);
            if (brew != null) o.add("brewfuel", BrewingFuel.CODEC.encodeStart(RegistryOps.create(JsonOps.INSTANCE, ParityData.lookup), brew).getOrThrow());
            var comp = c.get(DataComponents.COMPOSTABLE);
            if (comp != null) o.add("compost", Compostable.CODEC.encodeStart(RegistryOps.create(JsonOps.INSTANCE, ParityData.lookup), comp).getOrThrow());
            var weapon = c.get(DataComponents.WEAPON);
            if (weapon != null) o.addProperty("weapon", weapon.itemDamagePerAttack());
            var vfood = c.get(DataComponents.VILLAGER_FOOD);
            if (vfood != null) o.addProperty("vfood", vfood.nutrition());
            var mods = new JsonArray();
            for (var e : c.getOrDefault(DataComponents.ATTRIBUTE_MODIFIERS, ItemAttributeModifiers.EMPTY).modifiers()) {
                var m = new JsonObject();
                m.addProperty("attr", id(e.attribute()));
                m.addProperty("id", e.modifier().id().toString());
                m.addProperty("amount", e.modifier().amount());
                m.addProperty("op", e.modifier().operation().ordinal());
                m.addProperty("slot", e.slot().name());
                mods.add(m);
            }
            if (!mods.isEmpty()) o.add("mods", mods);
            var tool = c.get(DataComponents.TOOL);
            if (tool != null) {
                var t = new JsonObject();
                t.addProperty("speed", tool.defaultMiningSpeed());
                t.addProperty("per", tool.damagePerBlock());
                t.addProperty("creative", tool.canDestroyBlocksInCreative());
                var rules = new JsonArray();
                for (var r : tool.rules()) {
                    var ro = new JsonObject();
                    ro.add("blocks", holders(r.blocks()));
                    r.speed().ifPresent(v -> ro.addProperty("speed", v));
                    r.correctForDrops().ifPresent(v -> ro.addProperty("drops", v));
                    rules.add(ro);
                }
                t.add("rules", rules);
                o.add("tool", t);
            }
            var food = c.get(DataComponents.FOOD);
            if (food != null) {
                var fo = new JsonObject();
                fo.addProperty("nutrition", food.nutrition());
                fo.addProperty("saturation", food.saturation());
                fo.addProperty("always", food.canAlwaysEat());
                o.add("food", fo);
            }
            var cons = c.get(DataComponents.CONSUMABLE);
            if (cons != null) {
                var co = new JsonObject();
                co.addProperty("ticks", cons.consumeTicks());
                co.addProperty("anim", cons.animation().ordinal());
                co.addProperty("particles", cons.hasConsumeParticles());
                cons.sound().ifPresent(h -> co.addProperty("sound", sound(h)));
                var list = new JsonArray();
                for (var e : cons.onConsumeEffects()) {
                    var eo = new JsonObject();
                    switch (e) {
                        case ApplyStatusEffectsConsumeEffect a -> {
                            eo.addProperty("kind", 1);
                            eo.addProperty("probability", a.probability());
                            eo.add("effects", effects(a.effects()));
                        }
                        case RemoveStatusEffectsConsumeEffect r -> {
                            eo.addProperty("kind", 2);
                            var ids = new JsonArray();
                            r.effects().stream().forEach(h -> ids.add(BuiltInRegistries.MOB_EFFECT.getId(h.value())));
                            eo.add("ids", ids);
                        }
                        case TeleportRandomlyConsumeEffect t -> {
                            eo.addProperty("kind", 4);
                            eo.addProperty("diameter", t.diameter());
                            eo.addProperty("directional", t.directionalParticles());
                        }
                        case PlaySoundConsumeEffect p -> {
                            eo.addProperty("kind", 5);
                            eo.addProperty("sound", sound(p.sound()));
                        }
                        default -> eo.addProperty("kind", 3); // clear all
                    }
                    eo.addProperty("class", e.getClass().getSimpleName());
                    list.add(eo);
                }
                co.add("effects", list);
                var use = c.get(DataComponents.USE_REMAINDER);
                if (use != null) co.addProperty("remainder", id(use.convertInto().typeHolder()));
                o.add("consumable", co);
            }
            items.add(o);
        }
        out.add("items", items);

        // The operator tab is empty without operator rights; the others are taken without them.
        CreativeModeTabs.tryRebuildTabContents(FeatureFlags.DEFAULT_FLAGS, true, ParityData.lookup);
        var operator = new ArrayList<>(BuiltInRegistries.CREATIVE_MODE_TAB.getValue(net.minecraft.resources.Identifier.withDefaultNamespace("op_blocks")).getDisplayItems());
        CreativeModeTabs.tryRebuildTabContents(FeatureFlags.DEFAULT_FLAGS, false, ParityData.lookup);
        var tabs = new JsonArray();
        for (CreativeModeTab tab : BuiltInRegistries.CREATIVE_MODE_TAB) {
            var o = new JsonObject();
            o.addProperty("name", BuiltInRegistries.CREATIVE_MODE_TAB.getKey(tab).toString());
            o.addProperty("type", tab.getType().name());
            var list = new JsonArray();
            var shown = BuiltInRegistries.CREATIVE_MODE_TAB.getKey(tab).getPath().equals("op_blocks") ? operator : tab.getDisplayItems();
            for (ItemStack s : shown) list.add(BuiltInRegistries.ITEM.getKey(s.getItem()).toString());
            o.add("items", list);
            tabs.add(o);
        }
        out.add("tabs", tabs);
    }

    @SuppressWarnings("unchecked")
    static void entities(JsonObject out) {
        var list = new JsonArray();
        for (EntityType<?> t : BuiltInRegistries.ENTITY_TYPE) {
            var o = new JsonObject();
            o.addProperty("name", BuiltInRegistries.ENTITY_TYPE.getKey(t).toString());
            var d = t.getDimensions();
            o.addProperty("w", d.width());
            o.addProperty("h", d.height());
            o.addProperty("eye", d.eyeHeight());
            o.addProperty("cat", t.getCategory().ordinal());
            o.addProperty("flags", (t.fireImmune() ? 1 : 0) | (t.canSummon() ? 2 : 0) | (t.canSerialize() ? 4 : 0));
            o.addProperty("track", t.clientTrackingRange());
            o.addProperty("interval", t.updateInterval());
            t.getDefaultLootTable().ifPresent(k -> o.addProperty("loot", k.identifier().toString()));
            if (DefaultAttributes.hasSupplier(t)) {
                var sup = DefaultAttributes.getSupplier((EntityType<? extends LivingEntity>) t);
                var a = new JsonObject();
                for (var h : BuiltInRegistries.ATTRIBUTE.asHolderIdMap())
                    if (sup.hasAttribute(h)) a.addProperty(id(h), sup.getBaseValue(h));
                o.add("attrs", a);
            }
            list.add(o);
        }
        out.add("entities", list);
    }

    static void registries(JsonObject out) {
        var regs = new TreeMap<String, JsonArray>();
        var tags = new JsonArray();
        ParityData.access.registries().forEach(e -> {
            Registry<?> r = e.value();
            var names = new JsonArray();
            int n = r.size();
            for (int i = 0; i < n; i++) names.add(name(r, i));
            String key = e.key().identifier().toString();
            regs.put(key, names);
            tags(r, key, tags);
        });
        var o = new JsonObject();
        regs.forEach(o::add);
        out.add("registries", o);
        out.add("tags", tags);
    }

    static <T> String name(Registry<T> r, int i) { return r.getKey(r.byIdOrThrow(i)).toString(); }

    static <T> void tags(Registry<T> r, String key, JsonArray out) {
        r.getTags().forEach(set -> {
            var o = new JsonObject();
            o.addProperty("reg", key);
            o.addProperty("name", set.key().location().toString());
            var ids = new JsonArray();
            set.stream().forEach(h -> ids.add(r.getId(h.value())));
            o.add("ids", ids);
            out.add(o);
        });
    }

    static void effectsAndPotions(JsonObject out) throws Exception {
        var list = new JsonArray();
        for (MobEffect e : BuiltInRegistries.MOB_EFFECT) {
            var o = new JsonObject();
            o.addProperty("name", BuiltInRegistries.MOB_EFFECT.getKey(e).toString());
            o.addProperty("color", e.getColor() & 0xffffff);
            o.addProperty("category", e.getCategory().name());
            o.addProperty("instant", e.isInstantaneous());
            var mods = new JsonArray();
            e.createModifiers(0, (attr, m) -> {
                var a = new JsonArray();
                a.add(BuiltInRegistries.ATTRIBUTE.getId(attr.value()));
                a.add(m.amount());
                a.add(m.operation().ordinal());
                mods.add(a);
            });
            o.add("mods", mods);
            list.add(o);
        }
        out.add("effects", list);
        var potions = new JsonArray();
        for (var p : BuiltInRegistries.POTION) potions.add(effects(p.getEffects()));
        out.add("potions", potions);
    }

    static void enchantments(JsonObject out) {
        var r = ParityData.access.lookupOrThrow(Registries.ENCHANTMENT);
        var list = new JsonArray();
        for (Enchantment e : r) {
            var d = e.definition();
            var o = new JsonObject();
            o.addProperty("name", r.getKey(e).toString());
            o.addProperty("weight", d.weight());
            o.addProperty("max", d.maxLevel());
            o.add("cost", arr(d.minCost().base(), d.minCost().perLevelAboveFirst(), d.maxCost().base(), d.maxCost().perLevelAboveFirst()));
            o.addProperty("anvil", d.anvilCost());
            int slots = 0;
            for (var g : d.slots()) for (var s : g.slots()) slots |= 1 << s.ordinal();
            o.addProperty("slots", slots);
            o.add("supported", holders(d.supportedItems()));
            d.primaryItems().ifPresent(p -> o.add("primary", holders(p)));
            o.add("exclusive", holders(e.exclusiveSet()));
            list.add(o);
        }
        out.add("enchantments", list);
    }

    static int[] colormap(String name) throws Exception {
        try (var in = Biome.class.getResourceAsStream("/assets/minecraft/textures/colormap/" + name + ".png")) {
            var img = ImageIO.read(in);
            return img.getRGB(0, 0, 256, 256, null, 0, 256);
        }
    }

    static void biomes(JsonObject out) throws Exception {
        GrassColor.init(colormap("grass"));
        FoliageColor.init(colormap("foliage"));
        DryFoliageColor.init(colormap("dry_foliage"));
        var r = ParityData.access.lookupOrThrow(Registries.BIOME);
        var list = new JsonArray();
        for (Biome b : r) {
            var o = new JsonObject();
            o.addProperty("name", r.getKey(b).toString());
            o.addProperty("temp", b.getBaseTemperature());
            o.addProperty("precip", b.hasPrecipitation());
            // The swamp modifier picks one of two colours by noise; everything else is constant.
            var grass = new TreeMap<Integer, Integer>();
            for (int x = -40; x < 40; x++) for (int z = -40; z < 40; z++) grass.merge(b.getGrassColor(x * 37, z * 37) & 0xffffff, 1, Integer::sum);
            var g = new JsonArray();
            grass.entrySet().stream().sorted((p, q) -> q.getValue() - p.getValue()).forEach(p -> g.add(p.getKey()));
            o.add("grass", g);
            o.addProperty("grassmod", b.getSpecialEffects().grassColorModifier().name());
            o.addProperty("foliage", b.getFoliageColor() & 0xffffff);
            o.addProperty("dry", b.getDryFoliageColor() & 0xffffff);
            o.addProperty("water", b.getWaterColor() & 0xffffff);
            list.add(o);
        }
        out.add("biomes", list);
        var d = new JsonObject();
        d.addProperty("sky", String.valueOf(net.minecraft.world.attribute.EnvironmentAttributes.SKY_COLOR.defaultValue()));
        d.addProperty("fog", String.valueOf(net.minecraft.world.attribute.EnvironmentAttributes.FOG_COLOR.defaultValue()));
        d.addProperty("water_fog", String.valueOf(net.minecraft.world.attribute.EnvironmentAttributes.WATER_FOG_COLOR.defaultValue()));
        for (var a : List.of(net.minecraft.world.attribute.EnvironmentAttributes.SKY_COLOR, net.minecraft.world.attribute.EnvironmentAttributes.FOG_COLOR, net.minecraft.world.attribute.EnvironmentAttributes.WATER_FOG_COLOR)) {
            var v = a.defaultValue();
            d.add(BuiltInRegistries.ENVIRONMENT_ATTRIBUTE.getKey(a).toString(), arr(v.x(), v.y(), v.z()));
        }
        out.add("attribute_defaults", d);
    }

    static void recipes(JsonObject out) throws Exception {
        var manager = new RecipeManager(ParityData.lookup);
        var map = (RecipeMap) get(manager, RecipeManager.class, "recipes");
        var list = new JsonArray();
        for (var h : map.values()) {
            var o = new JsonObject();
            var r = h.value();
            o.addProperty("name", h.id().identifier().toString());
            o.addProperty("group", r.group());
            o.addProperty("special", r.isSpecial());
            if (r instanceof CraftingRecipe c) o.addProperty("category", c.category().ordinal());
            if (r instanceof ShapedRecipe s) { o.addProperty("w", s.getWidth()); o.addProperty("h", s.getHeight()); }
            if (r instanceof AbstractCookingRecipe c) {
                o.addProperty("category", c.category().ordinal());
                o.addProperty("xp", c.experience());
                o.addProperty("time", c.cookingTime());
            }
            if (r instanceof TransmuteRecipe t) {
                o.addProperty("min", (Integer) call(t, TransmuteRecipe.class, "minMaterialCount"));
                o.addProperty("max", (Integer) call(t, TransmuteRecipe.class, "maxMaterialCount"));
                o.addProperty("add", (Boolean) get(t, TransmuteRecipe.class, "addMaterialCountToResult"));
            }
            list.add(o);
        }
        out.add("recipes", list);
        // getRecipeFor walks one type at a time; the pack's order must agree with this within each type.
        var byType = new JsonObject();
        for (RecipeType<?> t : BuiltInRegistries.RECIPE_TYPE) {
            var a = new JsonArray();
            of(map, t).forEach(h -> a.add(h.id().identifier().toString()));
            byType.add(BuiltInRegistries.RECIPE_TYPE.getKey(t).toString(), a);
        }
        out.add("recipes_by_type", byType);
    }

    @SuppressWarnings({"unchecked", "rawtypes"})
    static Collection<RecipeHolder<?>> of(RecipeMap map, RecipeType t) { return (Collection) map.byType(t); }

    static void loot(JsonObject out) {
        var a = new JsonArray();
        ParityData.loot.lookup().lookupOrThrow(Registries.LOOT_TABLE).listElementIds().forEach(k -> a.add(k.identifier().toString()));
        out.add("loot", a);
    }

    interface Step { void run() throws Exception; }

    /** A part that fails is reported and left out, so the others can still be published. */
    static void step(JsonObject errors, String name, Step s) {
        long t = System.nanoTime();
        try {
            s.run();
            System.out.println(name + " ok " + (System.nanoTime() - t) / 1000000 + " ms");
        } catch (Throwable e) {
            System.out.println(name + " FAILED");
            e.printStackTrace(System.out);
            errors.addProperty(name, e.toString());
        }
    }

    public static void main(String[] args) throws Exception {
        Path dir = Path.of(args[0]);
        ParityData.init();
        var out = new JsonObject();
        var errors = new JsonObject();
        out.add("errors", errors);
        step(errors, "registries", () -> registries(out));
        step(errors, "blocks", () -> blocks(out, dir));
        step(errors, "items", () -> items(out));
        step(errors, "entities", () -> entities(out));
        step(errors, "effects", () -> effectsAndPotions(out));
        step(errors, "enchantments", () -> enchantments(out));
        step(errors, "biomes", () -> biomes(out));
        step(errors, "recipes", () -> recipes(out));
        step(errors, "loot", () -> loot(out));
        try (var w = Files.newBufferedWriter(dir.resolve("core.json.tmp"))) { GSON.toJson(out, w); }
        Files.move(dir.resolve("core.json.tmp"), dir.resolve("core.json"), StandardCopyOption.REPLACE_EXISTING);
        System.exit(0);
    }
}
