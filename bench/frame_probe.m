// bench/frame_probe.m: what bench/frame.py links into its measuring build: the clocks of every frame, what goes away on
// the GPU without a part of the picture, and every buffer and texture that is alive. The game itself never links this.
#import <Metal/Metal.h>
#import <objc/runtime.h>
#include <dlfcn.h>
#include <execinfo.h>
#include <mach/mach.h>

extern const uint32_t fp_off[];
extern uint64_t fp_spent[8], fp_t[16];
extern int gfx_frame(void *fp);
enum { NDRAWS, NTDRAWS, DRAWS, TDRAWS, QUADS, DRSIZE, SKY, SKDRAW, SKBITS, CLOUD, CDQUADS, ENTQ, FLATQ, TAGQ, HANDQ, HUDQ,
       PARTQ, GLASSQ, NLINES };
#define U32(at) (*(uint32_t *)((char *)fp + fp_off[at]))
#define PTR(at) (*(char **)((char *)fp + fp_off[at]))
#define NOW() ({ uint64_t t; __asm__ volatile("mrs %0, CNTVCT_EL0" : "=r"(t)); t; })

// ---- frames ----
enum { MARKS = 13, PARTS = 8, MAXF = 40000, BLOCK = 24 };   // marks: the lines STAMPS of frame.py, then the end
static const char *const without[] = {"nothing", "opaque", "translucent", "sky", "clouds", "entities", "hud", "everything"};
typedef struct { uint64_t start, end, part[PARTS], mark[MARKS]; double gpu, vertex, fragment; int mask, age; uint32_t n[8]; } Frame;
static Frame *frames;
static int count, flight, running, always = 0;
static uint64_t masked, last;

static id<MTLCounterSampleBuffer> samples;
static int ring, encoders;
static id<MTLCommandBuffer> sent;         // the frame's
static double tick_ms;

static size_t footprint(size_t *peak) {
    task_vm_info_data_t i; mach_msg_type_number_t n = TASK_VM_INFO_COUNT;
    task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&i, &n);
    if (peak) *peak = (size_t)i.ledger_phys_footprint_peak;
    return i.phys_footprint;
}
static id<MTLDevice> device;
static void memory(const char *when) {
    size_t peak, now = footprint(&peak);
    printf("probe memory %s footprint %.1f peak %.1f metal %.1f\n", when, now / 1048576., peak / 1048576., device.currentAllocatedSize / 1048576.);
    fflush(stdout);
}

static void hide(void *fp, int m, uint32_t *sky) {
    int all = m == 7;
    if (all || m == 1) U32(NDRAWS) = 0;
    if (all || m == 2) U32(NTDRAWS) = 0;
    if ((all || m == 3) && PTR(SKY)) { uint32_t *d = (uint32_t *)(PTR(SKY) + fp_off[SKDRAW]); if (*sky == ~0u) *sky = *d; *d &= ~fp_off[SKBITS]; }
    if (all || m == 4) PTR(CLOUD) = 0;
    if (all || m == 5) U32(ENTQ) = U32(FLATQ) = U32(TAGQ) = U32(HANDQ) = 0;
    if (all || m == 6) U32(HUDQ) = 0;
}

int fp_gfx_frame(void *fp) {
    static int calls;
    int m = running && (masked >> flight & 1) ? count / BLOCK % 8 : 0;
    Frame *f = running && count < MAXF ? &frames[count] : 0;
    if (f) {
        uint32_t o = 0, t = 0;
        for (uint32_t i = 0; i < U32(NDRAWS); i++) o += *(uint32_t *)(PTR(DRAWS) + i * fp_off[DRSIZE] + fp_off[QUADS]);
        for (uint32_t i = 0; i < U32(NTDRAWS); i++) t += *(uint32_t *)(PTR(TDRAWS) + i * fp_off[DRSIZE] + fp_off[QUADS]);
        uint32_t n[8] = {U32(NDRAWS), o, U32(NTDRAWS), t, U32(ENTQ) + U32(FLATQ) + U32(TAGQ) + U32(HANDQ), U32(HUDQ),
                         PTR(CLOUD) ? *(uint32_t *)(PTR(CLOUD) + fp_off[CDQUADS]) : 0, U32(PARTQ) + U32(GLASSQ)};
        memcpy(f->n, n, sizeof n);
    }
    uint32_t sky = ~0u; char *sk = PTR(SKY);
    if (always) hide(fp, always, &sky);
    if (m) hide(fp, m, &sky);
    encoders = 0;
    uint64_t t0 = NOW();
    int r = gfx_frame(fp);
    uint64_t t1 = NOW();
    if (sky != ~0u) *(uint32_t *)(sk + fp_off[SKDRAW]) = sky;
    if (f) {
        f->start = last; f->end = t1; f->mask = m; f->age = count % BLOCK;
        memcpy(f->part, fp_spent, sizeof f->part);
        f->mark[0] = t0; memcpy(f->mark + 1, fp_t, (MARKS - 1) * 8);
        // In the flights that leave parts out every frame runs alone on the GPU: with three on their way the times overlap
        if (masked >> flight & 1 && sent) {
            [sent waitUntilCompleted];
            f->gpu = (sent.GPUEndTime - sent.GPUStartTime) * 1000;
            NSData *d = samples ? [samples resolveCounterRange:NSMakeRange((ring + 7) % 8 * 4, 4)] : nil;     // ring already moved on
            const MTLCounterResultTimestamp *c = d.bytes;
            if (d.length >= 32 && c[0].timestamp && c[0].timestamp != MTLCounterErrorValue && c[3].timestamp != MTLCounterErrorValue) {
                f->vertex = (c[1].timestamp - c[0].timestamp) * tick_ms; f->fragment = (c[3].timestamp - c[2].timestamp) * tick_ms;
            }
        }
        sent = nil;
        count++;
    }
    memset(fp_spent, 0, sizeof fp_spent);
    last = NOW();
    calls++;
    if (calls == 1 || calls == 3 || calls == 10) { char s[32]; snprintf(s, 32, "frame_%d", calls); memory(s); }
    return r;
}

// ---- what is alive ----
@interface Born : NSObject { @public void *from[8]; int depth; size_t asked; int kind; } @end
@implementation Born @end
static NSHashTable *alive; static NSLock *lock; static char key;

static id born(id x, int kind, size_t asked) {
    if (!x) return x;
    Born *b = [Born new]; b->kind = kind; b->asked = asked;
    b->depth = backtrace(b->from, 8);       // names only when asked: looking them up takes longer than an upload
    objc_setAssociatedObject(x, &key, b, OBJC_ASSOCIATION_RETAIN);
    [lock lock]; [alive addObject:x]; [lock unlock];
    return x;
}
static NSString *names(Born *b) {
    char s[96] = ""; 
    for (int i = 0, k = 0; i < b->depth && k < 2; i++) {        // the game's functions, nearest first; local labels count as the one before
        Dl_info d;
        if (!dladdr(b->from[i], &d) || !d.dli_sname || strstr(d.dli_sname, "born") || strstr(d.dli_sname, "start_block") || strstr(d.dli_sname, "objc_")) continue;
        size_t l = strlen(s); snprintf(s + l, sizeof s - l, "%s%s", k++ ? "<" : "", d.dli_sname);
    }
    return @(s);
}
#define SWAP(cls, sel, ret, args, call, block) do { Method m = class_getInstanceMethod(cls, sel_registerName(sel)); \
    if (!m) { fprintf(stderr, "probe: no %s\n", sel); exit(3); } \
    __block ret (*old) args = (void *)method_getImplementation(m); SEL s = sel_registerName(sel); (void)s; \
    IMP n = imp_implementationWithBlock(block); method_setImplementation(m, n); } while (0)

static void resources(void) {
    NSMutableDictionary *sum = [NSMutableDictionary new];
    [lock lock]; NSArray *all = alive.allObjects; [lock unlock];
    for (id<MTLResource> x in all) {
        Born *b = objc_getAssociatedObject(x, &key); NSString *what;
        if (b->kind) { id<MTLTexture> t = (id)x; what = [NSString stringWithFormat:@"texture_%lux%lux%lu_mips%lu_format%lu_storage%lu", t.width, t.height,
                         t.arrayLength * (t.textureType == MTLTextureTypeCube ? 6 : 1), t.mipmapLevelCount, t.pixelFormat, t.storageMode]; }
        else what = @"buffer";
        NSString *k = [NSString stringWithFormat:@"%@ %@", what, names(b)];
        NSMutableArray *a = sum[k] ?: (sum[k] = [@[@0, @0, @0] mutableCopy]);
        a[0] = @([a[0] longValue] + 1); a[1] = @([a[1] unsignedLongValue] + b->asked); a[2] = @([a[2] unsignedLongValue] + x.allocatedSize);
    }
    for (NSString *k in sum) printf("probe alive %s count %ld asked %lu held %lu\n", k.UTF8String, [sum[k][0] longValue], [sum[k][1] unsignedLongValue], [sum[k][2] unsignedLongValue]);
}

// ---- called from the script command flight ----
void fp_begin(void) { flight++; count = 0; running = 1; last = NOW(); memset(fp_spent, 0, sizeof fp_spent); printf("probe begin %d\n", flight); fflush(stdout); }
void fp_end(void) {
    running = 0;
    char s[32]; snprintf(s, 32, "flight_%d", flight); memory(s);
    @autoreleasepool { resources(); }
    const char *dir = getenv("FP_OUT"); char path[1024]; snprintf(path, sizeof path, "%s/flight%d.bin", dir ?: ".", flight);
    FILE *o = fopen(path, "wb"); fwrite(frames, sizeof *frames, count, o); fclose(o);
    printf("probe end %d frames %d size %zu\n", flight, count, sizeof *frames); fflush(stdout);
}

__attribute__((constructor)) static void start(void) {
    frames = calloc(MAXF, sizeof *frames);
    masked = getenv("FP_MASKED") ? strtoull(getenv("FP_MASKED"), 0, 0) : 0;
    always = getenv("FP_ALWAYS") ? atoi(getenv("FP_ALWAYS")) : 0;
    device = MTLCreateSystemDefaultDevice();
    alive = [NSHashTable hashTableWithOptions:NSPointerFunctionsWeakMemory | NSPointerFunctionsObjectPointerPersonality]; lock = [NSLock new];
    memory("start");
    Class D = object_getClass(device);
    if (getenv("FP_TRACK")) {       // never in a start whose times count
    SWAP(D, "newBufferWithBytes:length:options:", id, (id, SEL, const void *, NSUInteger, NSUInteger), 0,
         (^id(id me, const void *p, NSUInteger n, NSUInteger o) { return born(old(me, s, p, n, o), 0, n); }));
    SWAP(D, "newBufferWithLength:options:", id, (id, SEL, NSUInteger, NSUInteger), 0,
         (^id(id me, NSUInteger n, NSUInteger o) { return born(old(me, s, n, o), 0, n); }));
    SWAP(D, "newTextureWithDescriptor:", id, (id, SEL, id), 0, (^id(id me, id d) { return born(old(me, s, d), 1, 0); }));
    }
    SWAP(D, "newLibraryWithSource:options:error:", id, (id, SEL, id, id, void *), 0,
         (^id(id me, id t, id o, void *e) { memory("before_library"); id r = old(me, s, t, o, e); memory("after_library"); return r; }));
    __block int pipes = 0;
    SWAP(D, "newRenderPipelineStateWithDescriptor:error:", id, (id, SEL, id, void *), 0,
         (^id(id me, id d, void *e) { id r = old(me, s, d, e); char b[32]; snprintf(b, 32, "pipeline_%d", ++pipes); memory(b); return r; }));
    // the times of the vertex and the fragment stage: the only places this GPU gives them
    if ([device supportsCounterSampling:MTLCounterSamplingPointAtStageBoundary])
        for (id<MTLCounterSet> c in device.counterSets) if ([c.name isEqualToString:MTLCommonCounterSetTimestamp]) {
            MTLCounterSampleBufferDescriptor *d = [MTLCounterSampleBufferDescriptor new];
            d.counterSet = c; d.storageMode = MTLStorageModeShared; d.sampleCount = 32;
            samples = [device newCounterSampleBufferWithDescriptor:d error:0];
        }
    uint64_t hz; __asm__("mrs %0, CNTFRQ_EL0" : "=r"(hz));
    printf("probe clock %llu\n", hz);
    printf("probe stages %d block %d without", samples != nil, BLOCK); for (int i = 0; i < 8; i++) printf(" %s", without[i]); printf("\n");
    tick_ms = 1e-6;             // Apple GPUs count nanoseconds; frame.py compares the sum with GPUStartTime and GPUEndTime
    @autoreleasepool {
        id<MTLCommandBuffer> c = [[device newCommandQueue] commandBuffer];
        SWAP(object_getClass(c), "renderCommandEncoderWithDescriptor:", id, (id, SEL, MTLRenderPassDescriptor *), 0,
             (^id(id me, MTLRenderPassDescriptor *p) {
                 if (p.depthAttachment.texture && !encoders++) {
                     sent = me;
                     if (samples) {
                     MTLRenderPassSampleBufferAttachmentDescriptor *a = p.sampleBufferAttachments[0];
                     a.sampleBuffer = samples; a.startOfVertexSampleIndex = ring * 4; a.endOfVertexSampleIndex = ring * 4 + 1;
                     a.startOfFragmentSampleIndex = ring * 4 + 2; a.endOfFragmentSampleIndex = ring * 4 + 3;
                     ring = (ring + 1) % 8; }
                 }
                 return old(me, s, p); }));
    }
}
