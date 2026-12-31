/* Runs recipe.s and blockent.s over build/fixtures2/{rc,recipe,be}_*.bin and lists what differs from
   Horizon. Test tool only; run it with tools/oracle2/compare/recipe.sh. */
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
typedef uint8_t u8; typedef uint16_t u16; typedef uint32_t u32; typedef int32_t i32; typedef uint64_t u64;
typedef struct { u32 item; i32 count, damage; u32 flags; void *comp; u64 aux; } SK;
typedef struct { u16 item, count, damage, flags; } S8;

int pack_open(const char *); void recipe_init(void); void be_init(void);
int reg_find(const char *reg, const char *name);
u8 *item_rec(u32 item);
i32 recipe_match(const SK *, int w, int h, SK *out); int recipe_result(i32, SK *);
void recipe_remainders(const SK *, int cells, i32 recipe, SK *out);
i32 recipe_cook(int type, const SK *); int recipe_fuel(u32); int recipe_stonecut(const SK *, u32 *, int);
i32 recipe_smith(const SK *, const SK *, const SK *, SK *);
int recipe_place(void *iv, SK *grid, int w, int h, i32 recipe, int flags, SK *drops, u32 *ndrops);
u8 *be_new(void *lvl, int x, int y, int z, int state, int type);
int be_furnace_tick(void *be, SK *drop); void be_set_item(void *be, int slot, SK *);

/* The level these modules ask about: nothing around the furnace. */
int lvl_get(void *l, int x, int y, int z) { return 0; }
int lvl_set(void *l, int x, int y, int z, int s) { return 0; }
void *lvl_be(void *l, int x, int y, int z) { return 0; }
int ent_in_box(void) { return 0; }
void ent_remove(void) {}
void *ent_drop(void) { return 0; }

static int IT_REM = REMAINDER;
static u8 *load(const char *name, int size, int *n) {
    char path[200]; snprintf(path, 200, "build/fixtures2/%s.bin", name);
    FILE *f = fopen(path, "rb");
    *n = 0;
    if (!f) { printf("%-16s SKIP, no file\n", name); return 0; }
    fseek(f, 0, SEEK_END); long len = ftell(f); rewind(f);
    u8 *p = malloc(len); if (fread(p, 1, len, f) != (size_t)len || len % size) { printf("%s: bad size\n", name); exit(2); }
    fclose(f); *n = len / size; return p;
}
static int shown, bad;
static const char *cur;
static void begin(const char *n) { cur = n; shown = bad = 0; }
#define DIFF(...) do { bad++; if (shown++ < LIMIT) { printf("  %s ", cur); printf(__VA_ARGS__); puts(""); } } while (0)
static void end(int n) { printf("%-16s %d records, %d differ\n", cur, n, bad); }
static int none(const SK *s) { return !s->item || s->count <= 0; }
static u32 it(const SK *s) { return none(s) ? 0 : s->item; }
static i32 ct(const SK *s) { return none(s) ? 0 : s->count; }
static SK un(const u8 *p) { S8 s; memcpy(&s, p, 8); return (SK){ s.item, s.count, s.damage }; }
static int eq8(const SK *s, const u8 *p) {
    S8 e; memcpy(&e, p, 8);
    return it(s) == e.item && ct(s) == e.count && (!e.item || (s->damage == e.damage && (s->comp != 0) == (e.flags & 1)));
}
static void print8(char *b, const u8 *p) { S8 s; memcpy(&s, p, 8); sprintf(b, "%d x%d damage %d other %d", s.item, s.count, s.damage, s.flags); }
static void printsk(char *b, const SK *s) { sprintf(b, "%d x%d damage %d other %d", it(s), ct(s), s->damage, s->comp != 0); }

static void grid(void) {
    int n; u8 *p = load("rc_grid", 200, &n); if (!p) return;
    begin("rc_grid");
    int matched = 0;
    for (int i = 0; i < n; i++, p += 200) {
        i32 *w = (i32 *)p; SK g[9] = {0}, out = {0}, rest[9];
        memset(rest, 0, sizeof rest);
        for (int c = 0; c < 9; c++) g[c] = (SK){ w[4 + c], w[13 + c], w[22 + c] };
        i32 r = recipe_match(g, 3, 3, &out);
        matched += w[0] >= 0;
        if (r != w[0]) { DIFF("%d: recipe %d, expected %d (item %d x%d)", i, r, w[0], w[1], w[2]); continue; }
        if (r < 0) continue;
        if (it(&out) != (u32)w[1] || ct(&out) != w[2] || out.damage != w[3]) {
            DIFF("%d: recipe %d makes %d x%d damage %d, expected %d x%d damage %d", i, r, it(&out), ct(&out), out.damage, w[1], w[2], w[3]); continue; }
        recipe_remainders(g, 9, r, rest);
        for (int c = 0; c < 9; c++) if (it(rest + c) != (u32)w[31 + c] || ct(rest + c) != w[40 + c]) {
            DIFF("%d: recipe %d leaves %d x%d in cell %d, expected %d x%d", i, r, it(rest + c), ct(rest + c), c, w[31 + c], w[40 + c]); break; }
    }
    end(n); printf("                 %d of them match a recipe\n", matched);
}

static void place(void) {
    int n; u8 *p = load("rc_place", 1024, &n); if (!p) return;
    begin("rc_place");
    int ghosts = 0;
    for (int i = 0; i < n; i++, p += 1024) {
        u32 *w = (u32 *)p; int size = w[1];
        struct { SK s[41]; u32 selected, changed; u8 pad[24]; } iv; memset(&iv, 0, sizeof iv);
        SK g[9] = {0}, drops[10] = {0}; u32 nd = 0;
        u8 *b = p + 32, *a = b + 135; /* u16[36] u8[36] u16[9] u8[9] */
        for (int k = 0; k < 36; k++) { u16 v; memcpy(&v, b + 2 * k, 2); if (v) iv.s[k] = (SK){ v, b[72 + k] }; }
        for (int k = 0; k < size * size; k++) { u16 v; memcpy(&v, b + 108 + 2 * k, 2); if (v) g[k] = (SK){ v, b[126 + k] }; }
        iv.selected = w[5];
        int r = recipe_place(&iv, g, size, size, w[0], w[2] | w[3] << 1, drops, &nd);
        ghosts += w[4];
        if ((r == 2) != w[4]) { DIFF("%d: recipe %d returns %d, expected %s", i, w[0], r, w[4] ? "ghost" : "no ghost"); continue; }
        int done = 0;
        for (int k = 0; k < 36 && !done; k++) { u16 v; memcpy(&v, a + 2 * k, 2);
            if (it(iv.s + k) != v || ct(iv.s + k) != a[72 + k]) { done = 1; DIFF("%d: recipe %d size %d flags %d: inventory %d has %d x%d, expected %d x%d", i, w[0], size, w[2] | w[3] << 1, k, it(iv.s + k), ct(iv.s + k), v, a[72 + k]); } }
        for (int k = 0; k < 9 && !done; k++) { u16 v; memcpy(&v, a + 108 + 2 * k, 2);
            if (it(g + k) != v || ct(g + k) != a[126 + k]) { done = 1; DIFF("%d: recipe %d size %d flags %d: cell %d has %d x%d, expected %d x%d", i, w[0], size, w[2] | w[3] << 1, k, it(g + k), ct(g + k), v, a[126 + k]); } }
    }
    end(n); printf("                 %d of them ghosts\n", ghosts);
}

static void stations(void) {
    char x[80], y[80]; int n; u8 *p;
    if ((p = load("recipe_cook", 32, &n))) {
        begin("recipe_cook");
        for (int i = 0; i < n; i++, p += 32) {
            u32 *w = (u32 *)p; SK in = { w[1], 1 }, out = {0};
            i32 r = recipe_cook(w[0], &in);
            if (r != (i32)w[5]) { DIFF("%d: type %d item %d: recipe %d, expected %d", i, w[0], w[1], r, w[5]); continue; }
            if (r < 0) continue;
            recipe_result(r, &out);
            if (!eq8(&out, p + 24)) { printsk(x, &out); print8(y, p + 24); DIFF("%d: recipe %d makes %s, expected %s", i, r, x, y); }
        }
        end(n);
    }
    if ((p = load("recipe_stonecut", 24, &n))) {
        begin("recipe_stonecut");
        for (int i = 0; i < n; i++, p += 24) {
            u32 *w = (u32 *)p, list[256]; SK in = { w[0], 1 }, out = {0};
            int c = recipe_stonecut(&in, list, 256);
            if (c != (int)w[2] || (int)w[1] >= c || list[w[1]] != w[3]) { DIFF("%d: item %d entry %d: recipe %d of %d, expected %d of %d", i, w[0], w[1], (int)w[1] < c ? (int)list[w[1]] : -1, c, w[3], w[2]); continue; }
            recipe_result(w[3], &out);
            if (!eq8(&out, p + 16)) { printsk(x, &out); print8(y, p + 16); DIFF("%d: recipe %d makes %s, expected %s", i, w[3], x, y); }
        }
        end(n);
    }
    if ((p = load("recipe_smith", 40, &n))) {
        begin("recipe_smith");
        for (int i = 0; i < n; i++, p += 40) {
            SK a = un(p), b = un(p + 8), c = un(p + 16), out = {0}; i32 want = *(i32 *)(p + 32);
            i32 r = recipe_smith(&a, &b, &c, &out);
            printsk(x, &out); print8(y, p + 24);
            if (r != want) DIFF("%d: items %d %d %d: recipe %d, expected %d", i, a.item, b.item, c.item, r, want);
            else if (r >= 0 && !eq8(&out, p + 24)) DIFF("%d: recipe %d makes %s, expected %s", i, r, x, y);
        }
        end(n);
    }
    if ((p = load("recipe_fuel", 32, &n))) {
        begin("recipe_fuel");
        for (int i = 0; i < n; i++, p += 32) {
            i32 *w = (i32 *)p; float *f = (float *)p; int t = recipe_fuel(w[0]);
            u32 rem = *(u16 *)(item_rec(w[0]) + IT_REM); S8 e; memcpy(&e, p + 24, 8);
            if (t != w[1]) DIFF("%d: item %d burns %d, expected %d", i, w[0], t, w[1]);
            else if (t && (t / 2 != w[2] || f[3] != 1 || f[4] != 2)) DIFF("%d: item %d: fixture has %d ticks in a fast furnace, speeds %g %g", i, w[0], w[2], f[3], f[4]);
            else if (rem != e.item) DIFF("%d: item %d leaves %d, expected %d", i, w[0], rem, e.item);
        }
        end(n);
    }
}

static void furnace(void) {
    int n; u8 *p = load("be_furnace", 64, &n); if (!p) return;
    begin("be_furnace");
    const char *types[] = { "minecraft:furnace", "minecraft:blast_furnace", "minecraft:smoker" };
    static u8 level[256];
    u8 *be = 0; int run = -1, lit = 0, stop = 0, runs = 0; i32 used = 0; SK drop = {0};
    for (int i = 0; i < n; i++, p += 64) {
        u16 *h = (u16 *)p; i32 *w = (i32 *)p; i32 want[13];
        memcpy(want, w + 2, 48); /* items, counts, lit, total, cook, total, speed, used */
        if (h[0] != run) {
            run = h[0]; stop = lit = 0; used = 0;
            be = be_new(level, 0, 64, 0, 0, reg_find("minecraft:block_entity_type", types[h[2]]));
            for (int s = 2; s >= 0; s--) { SK k = { w[2 + s], w[5 + s] }; if (k.item) be_set_item(be, s, &k); }
        } else {
            if (stop) continue;
            if (h[1] == 130 && run % 2) { /* a new input; one of it may already be used at the end of this tick */
                SK k = { w[2], w[5] + (w[13] - used) }; be_set_item(be, 0, &k); }
            memset(&drop, 0, sizeof drop);
            int r = be_furnace_tick(be, &drop); if (r >= 0) lit = r;
        }
        used = w[13];
        i32 have[12]; SK *s = (SK *)(be + 128);
        for (int k = 0; k < 3; k++) { have[k] = it(s + k); have[3 + k] = ct(s + k); }
        memcpy(have + 6, be + 64, 16); memcpy(have + 10, be + 84, 4);
        u32 *ur = *(u32 **)(be + 88); have[11] = 0;
        if (ur) { u8 *e = (u8 *)(ur + 2); for (u32 k = 0; k < ur[0]; k++) have[11] += *(i32 *)(e + 16 * k + 8); }
        int k = 0; while (k < 12 && have[k] == want[k]) k++;
        const char *f[] = { "input", "fuel", "output", "input count", "fuel count", "output count", "lit left", "lit total", "cook", "cook total", "speed", "recipes used" };
        if (k < 12) { stop = 1; runs++; DIFF("run %d tick %d type %d: %s %d (%#x), expected %d (%#x)", run, h[1], h[2], f[k], have[k], have[k], want[k], want[k]); }
        else if (lit != h[3]) { stop = 1; runs++; DIFF("run %d tick %d: lit %d, expected %d", run, h[1], lit, h[3]); }
    }
    printf("%-16s %d records in %d runs, %d runs differ\n", cur, n, run + 1, runs);
}

int main(void) {
    setbuf(stdout, 0);
    if (pack_open("build/pack/26.4.1.pack")) { puts("SKIP, no pack"); return 0; }
    recipe_init(); be_init();
    grid(); place(); stations(); furnace();
    return 0;
}
