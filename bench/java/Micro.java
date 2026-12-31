// The Java side of bench/micro.s: same inputs, same calls, same sums, with the game's own classes from the
// player's client jar. Micro NAME ROUNDS WARM_MS, from build/bench/java/run with -Dfixtures=DIR.
// Keep the numbers equal to the table in micro.s. One JVM per benchmark, so nothing pollutes its profile.
import java.io.PrintStream;
import java.lang.invoke.MethodHandle;
import java.lang.invoke.MethodHandles;
import java.lang.invoke.MethodType;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;
import net.minecraft.SharedConstants;
import net.minecraft.core.BlockPos;
import net.minecraft.server.Bootstrap;
import net.minecraft.world.entity.Entity;
import net.minecraft.world.level.BlockGetter;
import net.minecraft.world.level.levelgen.XoroshiroRandomSource;
import net.minecraft.world.level.levelgen.synth.Noise;
import net.minecraft.world.level.levelgen.synth.NormalNoise;
import net.minecraft.world.level.levelgen.synth.PerlinNoise;
import net.minecraft.world.phys.AABB;
import net.minecraft.world.phys.Vec3;
import net.minecraft.world.phys.shapes.Shapes;
import net.minecraft.world.phys.shapes.VoxelShape;

public final class Micro {
    static final long SEED = 42;
    static final PrintStream OUT = System.out; // Bootstrap replaces System.out

    interface Bench {
        int calls();
        int passes();
        int check() throws Throwable;      // mismatches against the fixture
        default void reset() {}
        long pass() throws Throwable;      // calls() calls -> sum of the result bits
    }

    static ByteBuffer load(String name) throws Exception {
        return ByteBuffer.wrap(Files.readAllBytes(Path.of(System.getProperty("fixtures"), name))).order(ByteOrder.LITTLE_ENDIAN);
    }
    static Vec3 v3(ByteBuffer b, int at) { return new Vec3(b.getDouble(at), b.getDouble(at + 8), b.getDouble(at + 16)); }
    static AABB box(ByteBuffer b, int at) {
        return new AABB(b.getDouble(at), b.getDouble(at + 8), b.getDouble(at + 16), b.getDouble(at + 24), b.getDouble(at + 32), b.getDouble(at + 40));
    }
    static long bits(Vec3 v) {
        return Double.doubleToRawLongBits(v.x) + Double.doubleToRawLongBits(v.y) + Double.doubleToRawLongBits(v.z);
    }
    static long bits(float f) { return Float.floatToRawIntBits(f) & 0xffffffffL; }

    static final class XoroLong implements Bench {
        XoroshiroRandomSource r;
        public int calls() { return 100_000; }
        public int passes() { return 1000; }
        public void reset() { r = new XoroshiroRandomSource(SEED); }
        public int check() throws Exception {
            ByteBuffer b = load("rng_xoro.bin");
            int bad = 0;
            reset();
            for (int i = 0; i < 8; i++) if (r.nextLong() != b.getLong(3 * 264 + 8 + i * 8)) bad++;
            return bad;
        }
        public long pass() {
            XoroshiroRandomSource r = this.r;
            long sum = 0;
            for (int i = 0; i < 100_000; i++) sum += r.nextLong();
            return sum;
        }
    }

    static final class XoroGauss implements Bench {
        XoroshiroRandomSource r;
        public int calls() { return 100_000; }
        public int passes() { return 100; }
        public void reset() { r = new XoroshiroRandomSource(SEED); }
        public int check() throws Exception {
            ByteBuffer b = load("rng_xoro.bin");
            int bad = 0;
            reset();
            for (int i = 0; i < 8; i++) if (Double.doubleToRawLongBits(r.nextGaussian()) != b.getLong(3 * 264 + 200 + i * 8)) bad++;
            return bad;
        }
        public long pass() {
            XoroshiroRandomSource r = this.r;
            long sum = 0;
            for (int i = 0; i < 100_000; i++) sum += Double.doubleToRawLongBits(r.nextGaussian());
            return sum;
        }
    }

    /** One Noise at the points of a fixture. */
    static final class NoiseBench implements Bench {
        final Noise noise;
        final Vec3[] points;
        final int[] want;
        final int passes;
        NoiseBench(Noise noise, String file, int size, int skip, int count, int at, int passes) throws Exception {
            ByteBuffer b = load(file);
            this.noise = noise;
            this.passes = passes;
            points = new Vec3[count];
            want = new int[count];
            for (int i = 0; i < count; i++) {
                points[i] = v3(b, (skip + i) * size + at);
                want[i] = b.getInt((skip + i) * size + at + 24);
            }
        }
        public int calls() { return points.length; }
        public int passes() { return passes; }
        public int check() {
            int bad = 0;
            for (int i = 0; i < points.length; i++)
                if (Float.floatToRawIntBits(noise.get(points[i].x, points[i].y, points[i].z)) != want[i]) bad++;
            return bad;
        }
        public long pass() {
            Noise noise = this.noise;
            long sum = 0;
            for (Vec3 p : points) sum += bits(noise.get(p.x, p.y, p.z));
            return sum;
        }
    }

    static final class Clip implements Bench {
        final AABB[] boxes = new AABB[2048];
        final Vec3[] from = new Vec3[2048], to = new Vec3[2048];
        final ByteBuffer b = load("clip.bin");
        Clip() throws Exception {
            for (int i = 0; i < 2048; i++) {
                boxes[i] = box(b, i * 128);
                from[i] = v3(b, i * 128 + 48);
                to[i] = v3(b, i * 128 + 72);
            }
        }
        public int calls() { return 2048; }
        public int passes() { return 5000; }
        public int check() {
            int bad = 0;
            for (int i = 0; i < 2048; i++) {
                Optional<Vec3> hit = boxes[i].clip(from[i], to[i]);
                boolean want = b.getLong(i * 128 + 96) != 0;
                if (hit.isPresent() != want || want && bits(hit.get()) != bits(v3(b, i * 128 + 104))) bad++;
            }
            return bad;
        }
        public long pass() {
            long sum = 0;
            for (int i = 0; i < boxes.length; i++) {
                Optional<Vec3> hit = boxes[i].clip(from[i], to[i]);
                sum += hit.isPresent() ? bits(hit.get()) : 1;
            }
            return sum;
        }
    }

    static final class Traverse implements Bench {
        final Vec3[] from = new Vec3[1024], to = new Vec3[1024];
        final long[] want = new long[1024];
        Traverse() throws Exception {
            ByteBuffer b = load("traverse.bin");
            for (int i = 0; i < 1024; i++) {
                int at = i * 440;
                from[i] = v3(b, at);
                to[i] = v3(b, at + 24);
                for (int k = 0; k < b.getInt(at + 48); k++)
                    want[i] += cell(b.getInt(at + 56 + k * 12), b.getInt(at + 60 + k * 12), b.getInt(at + 64 + k * 12));
            }
        }
        static long cell(int x, int y, int z) { return x + 3L * y + 5L * z; }
        static void ray(Vec3 from, Vec3 to, long[] sum) {
            BlockGetter.traverseBlocks(from, to, sum, (s, p) -> {
                s[0] += cell(p.getX(), p.getY(), p.getZ());
                return null;
            }, s -> null);
        }
        public int calls() { return 1024; }
        public int passes() { return 1000; }
        public int check() {
            int bad = 0;
            for (int i = 0; i < 1024; i++) {
                long[] sum = new long[1];
                ray(from[i], to[i], sum);
                if (sum[0] != want[i]) bad++;
            }
            return bad;
        }
        public long pass() {
            long[] sum = new long[1];
            for (int i = 0; i < from.length; i++) ray(from[i], to[i], sum);
            return sum[0];
        }
    }

    static final class Collide implements Bench {
        // Entity.collideWithShapes is private. A constant method handle is compiled like a direct call.
        static final MethodHandle COLLIDE;
        static {
            try {
                COLLIDE = MethodHandles.privateLookupIn(Entity.class, MethodHandles.lookup()).findStatic(Entity.class,
                    "collideWithShapes", MethodType.methodType(Vec3.class, Vec3.class, AABB.class, List.class));
            } catch (ReflectiveOperationException e) {
                throw new ExceptionInInitializerError(e);
            }
        }
        final AABB[] boxes = new AABB[512];
        final Vec3[] moves = new Vec3[512];
        final List<List<VoxelShape>> shapes = new ArrayList<>();
        final long[] want = new long[512];
        Collide() throws Exception {
            ByteBuffer b = load("collide.bin");
            // Shapes as the game makes them: the shared full cube or a half slab, moved to its block.
            VoxelShape slab = Shapes.box(0, 0, 0, 1, 0.5, 1);
            for (int i = 0; i < 512; i++) {
                int at = i * 1280;
                boxes[i] = box(b, at);
                moves[i] = v3(b, at + 48);
                List<VoxelShape> list = new ArrayList<>();
                for (int k = 0; k < b.getInt(at + 76); k++) {
                    AABB c = box(b, at + 80 + k * 48);
                    list.add((c.maxY - c.minY == 1.0 ? Shapes.block() : slab).move(c.minX, c.minY, c.minZ));
                }
                shapes.add(list);
                want[i] = bits(v3(b, at + 1232));
            }
        }
        public int calls() { return 512; }
        public int passes() { return 200; }
        public int check() throws Throwable {
            int bad = 0;
            for (int i = 0; i < 512; i++)
                if (bits((Vec3) COLLIDE.invokeExact(moves[i], boxes[i], shapes.get(i))) != want[i]) bad++;
            return bad;
        }
        public long pass() throws Throwable {
            long sum = 0;
            for (int i = 0; i < 512; i++) sum += bits((Vec3) COLLIDE.invokeExact(moves[i], boxes[i], shapes.get(i)));
            return sum;
        }
    }

    static Bench make(String name) throws Exception {
        XoroshiroRandomSource r = new XoroshiroRandomSource(SEED);
        return switch (name) {
            case "xoro_long" -> new XoroLong();
            case "xoro_gauss" -> new XoroGauss();
            case "perlin_get3" -> new NoiseBench(new PerlinNoise(r), "perlin.bin", 40, 2048, 2048, 8, 5000);
            case "normal_get3" -> new NoiseBench(NormalNoise.createParity(-9, 1, 1, 2, 2, 2, 1, 1, 1, 1).create(r),
                "normal.bin", 48, 512, 512, 16, 1000);
            case "aabb_clip" -> new Clip();
            case "traverse" -> new Traverse();
            case "collide" -> {
                SharedConstants.tryDetectVersion();
                Bootstrap.bootStrap(); // Entity needs the registries
                yield new Collide();
            }
            default -> throw new IllegalArgumentException(name);
        };
    }

    static long sum;
    static long round(Bench b) throws Throwable {
        b.reset();
        long s = 0;
        int passes = b.passes();
        long t = System.nanoTime();
        for (int i = 0; i < passes; i++) s += b.pass();
        t = System.nanoTime() - t;
        sum = s;
        return t;
    }

    public static void main(String[] a) throws Throwable {
        Bench b = make(a[0]);
        OUT.printf("check %s %d%n", a[0], b.check());
        long end = System.nanoTime() + Long.parseLong(a[2]) * 1_000_000;
        do round(b); while (System.nanoTime() < end);
        for (int i = Integer.parseInt(a[1]); i > 0; i--) {
            long ns = round(b);
            OUT.printf("round %s %d %d %016x%n", a[0], ns, (long) b.calls() * b.passes(), sum);
        }
        OUT.flush();
        Runtime.getRuntime().halt(0); // Bootstrap leaves threads behind
    }
}
