/* A small renderer for turned chess pieces and wood surfaces: signed distance fields,
 * ray marched from a slightly raised camera, lit by a soft key light, a rim light and
 * the room, with solid wood grain under a polished coat.
 *
 *   render3d piece <style> <name> <material> <seed> <maps dir> <out> [zoom]   1024x1024 RGBA
 *   render3d tile <species> <seed> <out>                       256x256 RGB
 *   render3d burl <seed> <out>                                 256x256 RGB, tiles
 *   render3d stud <metal|pearl|orb> <r> <g> <b> <out>           256x256 RGBA
 *
 * Output is float32 sRGB (alpha straight), row by row from the top.
 */
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct { float x, y, z; } v3;

static v3 V(float x, float y, float z) { v3 r = { x, y, z }; return r; }
static v3 add(v3 a, v3 b) { return V(a.x + b.x, a.y + b.y, a.z + b.z); }
static v3 sub(v3 a, v3 b) { return V(a.x - b.x, a.y - b.y, a.z - b.z); }
static v3 mul(v3 a, float s) { return V(a.x * s, a.y * s, a.z * s); }
static v3 hadd(v3 a, v3 b) { return V(a.x * b.x, a.y * b.y, a.z * b.z); }
static float dot(v3 a, v3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static float len(v3 a) { return sqrtf(dot(a, a)); }
static v3 norm(v3 a) { return mul(a, 1.0f / (len(a) + 1e-9f)); }
static v3 mix3(v3 a, v3 b, float t) { return add(mul(a, 1 - t), mul(b, t)); }
static float clampf(float x, float a, float b) { return x < a ? a : (x > b ? b : x); }
static float mixf(float a, float b, float t) { return a + (b - a) * t; }
static float smooth(float a, float b, float x) {
    float t = clampf((x - a) / (b - a), 0, 1);
    return t * t * (3 - 2 * t);
}
static float fractf(float x) { return x - floorf(x); }
static float smin(float a, float b, float k) {
    float h = clampf(0.5f + 0.5f * (b - a) / k, 0, 1);
    return mixf(b, a, h) - k * h * (1 - h);
}

static v3 srgb2lin(float r, float g, float b) {
    return V(powf(r / 255.0f, 2.2f), powf(g / 255.0f, 2.2f), powf(b / 255.0f, 2.2f));
}

/* Noise: value noise on a hashed lattice, optionally wrapping every `period` cells. */
static unsigned hash3(int x, int y, int z, unsigned seed) {
    unsigned h = (unsigned)x * 374761393u + (unsigned)y * 668265263u + (unsigned)z * 2147483647u + seed * 144665u;
    h = (h ^ (h >> 13)) * 1274126177u;
    return h ^ (h >> 16);
}
static float lattice(int x, int y, int z, unsigned seed, int period) {
    if (period > 0) {
        x = ((x % period) + period) % period;
        y = ((y % period) + period) % period;
        z = ((z % period) + period) % period;
    }
    return (hash3(x, y, z, seed) & 0xffffff) / (float)0xffffff;
}
static float vnoise(float x, float y, float z, unsigned seed, int period) {
    int ix = (int)floorf(x), iy = (int)floorf(y), iz = (int)floorf(z);
    float fx = x - ix, fy = y - iy, fz = z - iz;
    fx = fx * fx * (3 - 2 * fx);
    fy = fy * fy * (3 - 2 * fy);
    fz = fz * fz * (3 - 2 * fz);
    float c[2][2][2];
    for (int a = 0; a < 2; a++)
        for (int b = 0; b < 2; b++)
            for (int c2 = 0; c2 < 2; c2++) c[a][b][c2] = lattice(ix + a, iy + b, iz + c2, seed, period);
    float x00 = mixf(c[0][0][0], c[1][0][0], fx), x10 = mixf(c[0][1][0], c[1][1][0], fx);
    float x01 = mixf(c[0][0][1], c[1][0][1], fx), x11 = mixf(c[0][1][1], c[1][1][1], fx);
    return mixf(mixf(x00, x10, fy), mixf(x01, x11, fy), fz);
}
static float fbm(float x, float y, float z, unsigned seed, int octaves) {
    float s = 0, a = 0.5f, n = 0;
    for (int i = 0; i < octaves; i++) {
        s += a * vnoise(x, y, z, seed + i * 17, 0);
        n += a;
        x *= 2.03f; y *= 2.03f; z *= 2.03f;
        a *= 0.5f;
    }
    return s / n;
}
static float fbm_p(float x, float y, unsigned seed, int octaves, int period) {
    float s = 0, a = 0.5f, n = 0;
    for (int i = 0; i < octaves; i++) {
        s += a * vnoise(x, y, 0.5f, seed + i * 17, period);
        n += a;
        x *= 2; y *= 2; period *= 2;
        a *= 0.5f;
    }
    return s / n;
}

/* Shapes */
enum { PAWN, ROOK, BISHOP, QUEEN, KING, KNIGHT };
static int piece;
static float *lathe, *kd, *kt, *kg;
#define LW 512
#define LH 1024
#define KW 1024
#define KH 1024
#define GROUND 472.0f

static float *load(const char *dir, const char *name, size_t count) {
    char path[512];
    snprintf(path, sizeof path, "%s/%s", dir, name);
    FILE *f = fopen(path, "rb");
    if (!f) { fprintf(stderr, "missing %s\n", path); exit(1); }
    float *g = malloc(count * sizeof(float));
    if (fread(g, sizeof(float), count, f) != count) { fprintf(stderr, "short %s\n", path); exit(1); }
    fclose(f);
    return g;
}

static float sample(const float *g, int w, int h, float gx, float gy, float *outside) {
    float cx = clampf(gx, 0, w - 1.001f), cy = clampf(gy, 0, h - 1.001f);
    *outside = hypotf(gx - cx, gy - cy) * 0.5f;
    int ix = (int)cx, iy = (int)cy;
    float fx = cx - ix, fy = cy - iy;
    const float *r0 = g + (size_t)iy * w + ix, *r1 = r0 + w;
    return mixf(mixf(r0[0], r0[1], fx), mixf(r1[0], r1[1], fx), fy);
}

/* Cut glass: the round sections become flat faces, an edge toward the viewer. */
static int facets;

static float sd_lathe(v3 p) {
    float r = hypotf(p.x, p.z), yp = GROUND - p.y, out;
    if (facets > 0) {
        float sector = 6.2831853f / facets;
        float a = atan2f(p.x, p.z);
        a = fmodf(a + 64 * sector, sector) - sector * 0.5f;
        r *= cosf(a);
    }
    float d = sample(lathe, LW, LH, r * 2, yp * 2, &out);
    return d + out;
}

static float sd_box(v3 p, v3 c, v3 h, float round) {
    v3 q = V(fabsf(p.x - c.x) - h.x + round, fabsf(p.y - c.y) - h.y + round, fabsf(p.z - c.z) - h.z + round);
    v3 m = V(fmaxf(q.x, 0), fmaxf(q.y, 0), fmaxf(q.z, 0));
    return len(m) + fminf(fmaxf(q.x, fmaxf(q.y, q.z)), 0) - round;
}
static float sd_sphere(v3 p, v3 c, float r) { return len(sub(p, c)) - r; }
static float sd_ellipsoid(v3 p, v3 c, v3 r) {
    v3 q = sub(p, c);
    float k0 = len(V(q.x / r.x, q.y / r.y, q.z / r.z));
    float k1 = len(V(q.x / (r.x * r.x), q.y / (r.y * r.y), q.z / (r.z * r.z)));
    return k0 * (k0 - 1) / (k1 + 1e-9f);
}

/* The head turns a little toward the viewer, so its face and side read as separate planes. */
#define KNIGHT_YAW 0.44f

static v3 knight_space(v3 p) {
    float c = cosf(KNIGHT_YAW), s = sinf(KNIGHT_YAW);
    return V(p.x * c - p.z * s, p.y, p.x * s + p.z * c);
}

static float knight_groove(v3 p) {
    float out;
    if (!kg) return 0;
    p = knight_space(p);
    return sample(kg, KW, KH, (p.x + 256) * 2, (GROUND - p.y) * 2, &out);
}

static float sd_knight_head(v3 p) {
    p = knight_space(p);
    float gx = (p.x + 256) * 2, gy = (GROUND - p.y) * 2, out, o2;
    float d2 = sample(kd, KW, KH, gx, gy, &out) + out;
    float t = sample(kt, KW, KH, gx, gy, &o2);
    t -= sample(kg, KW, KH, gx, gy, &o2) * 11.0f;
    return fmaxf(d2, fabsf(p.z) - fmaxf(t, 0));
}

/* The parts a lathe can't make, read from the piece's feature list. */
enum { SLOTS, RECESS, CUT, SPHERE, RING, ELLIPSOID, BOX, KNIGHTHEAD };
typedef struct { int op; float a[10]; } feature_t;
static feature_t feats[16];
static int nfeats;

static void load_features(const char *path) {
    FILE *f = fopen(path, "r");
    char line[256], op[32];
    nfeats = 0;
    if (!f) return;
    while (fgets(line, sizeof line, f) && nfeats < 16) {
        feature_t *x = &feats[nfeats];
        memset(x, 0, sizeof *x);
        if (sscanf(line, "%31s", op) != 1) continue;
        float *a = x->a;
        int n = sscanf(line, "%*s %f %f %f %f %f %f %f %f %f %f", a, a + 1, a + 2, a + 3, a + 4, a + 5, a + 6, a + 7, a + 8, a + 9);
        if (n <= 0) continue;
        if (!strcmp(op, "slots")) x->op = SLOTS;
        else if (!strcmp(op, "recess")) x->op = RECESS;
        else if (!strcmp(op, "cut")) x->op = CUT;
        else if (!strcmp(op, "sphere")) x->op = SPHERE;
        else if (!strcmp(op, "ring")) x->op = RING;
        else if (!strcmp(op, "ellipsoid")) x->op = ELLIPSOID;
        else if (!strcmp(op, "box")) x->op = BOX;
        else if (!strcmp(op, "knight")) x->op = KNIGHTHEAD;
        else continue;
        nfeats++;
    }
    fclose(f);
}

static float scene(v3 p) {
    float d = sd_lathe(p);
    for (int i = 0; i < nfeats; i++) {
        const float *a = feats[i].a;
        switch (feats[i].op) {
        case SLOTS:
            for (int k = 0; k < (int)a[0] / 2; k++) {
                float ang = k * 3.14159265f / (a[0] / 2);
                float slab = fmaxf(fabsf(p.x * cosf(ang) + p.z * sinf(ang)) - a[1], (GROUND - a[2]) - p.y);
                d = fmaxf(d, -slab);
            }
            break;
        case RECESS:
            d = fmaxf(d, -fmaxf(hypotf(p.x, p.z) - a[0], (GROUND - a[1]) - p.y));
            break;
        case CUT: {
            v3 c = V(a[0], GROUND - a[1], 0);
            v3 n = norm(V(a[2], a[3], 0));
            float slab = fmaxf(fabsf(dot(sub(p, c), n)) - a[4], -(p.x - a[5]));
            d = fmaxf(d, -slab);
            break;
        }
        case SPHERE:
            d = smin(d, sd_sphere(p, V(a[0], GROUND - a[1], a[2]), a[3]), a[4]);
            break;
        case RING: {
            float ring = 1e9f;
            for (int k = 0; k < (int)a[0]; k++) {
                float ang = k * 6.2831853f / a[0];
                ring = fminf(ring, sd_sphere(p, V(cosf(ang) * a[1], GROUND - a[2], sinf(ang) * a[1]), a[3]));
            }
            d = smin(d, ring, a[4]);
            break;
        }
        case ELLIPSOID:
            d = smin(d, sd_ellipsoid(p, V(a[0], GROUND - a[1], a[2]), V(a[3], a[4], a[5])), a[6]);
            break;
        case BOX:
            d = smin(d, sd_box(p, V(a[0], GROUND - a[1], a[2]), V(a[3], a[4], a[5]), a[6]), a[7]);
            break;
        case KNIGHTHEAD:
            d = smin(d, sd_knight_head(p), a[0]);
            break;
        }
    }
    return d;
}

static v3 normal_at(v3 p) {
    const float e = 0.4f;
    return norm(V(scene(add(p, V(e, 0, 0))) - scene(sub(p, V(e, 0, 0))),
                  scene(add(p, V(0, e, 0))) - scene(sub(p, V(0, e, 0))),
                  scene(add(p, V(0, 0, e))) - scene(sub(p, V(0, 0, e)))));
}

static float world(v3 p) { return fminf(scene(p), p.y); }

static float soft_shadow(v3 o, v3 d, float k) {
    float res = 1, t = 1.5f;
    for (int i = 0; i < 80 && t < 600; i++) {
        float h = world(add(o, mul(d, t)));
        if (h < 0.02f) return 0;
        res = fminf(res, k * h / t);
        t += clampf(h * 0.8f, 0.8f, 30);
    }
    return clampf(res, 0, 1);
}

static float occlusion(v3 p, v3 n) {
    float occ = 0, w = 1;
    for (int i = 1; i <= 6; i++) {
        float h = 3.0f * i;
        occ += (h - world(add(p, mul(n, h)))) * w;
        w *= 0.7f;
    }
    return clampf(1 - occ * 0.035f, 0, 1);
}

/* Materials */
typedef struct {
    v3 early, late, streak;
    float spacing, contrast, fiber, coat, gloss, warp, streaks;
} wood_t;

static wood_t wood_of(const char *name) {
    wood_t w;
    memset(&w, 0, sizeof w);
    w.warp = 26;
    w.streaks = 0.35f;
    if (!strcmp(name, "boxwood")) {
        w.early = srgb2lin(226, 190, 140); w.late = srgb2lin(170, 126, 78); w.streak = srgb2lin(154, 106, 60);
        w.spacing = 12; w.contrast = 0.7f; w.fiber = 0.12f; w.coat = 0.55f; w.gloss = 0.75f; w.streaks = 0.5f;
    } else if (!strcmp(name, "ebony")) {
        w.early = srgb2lin(50, 35, 28); w.late = srgb2lin(20, 14, 11); w.streak = srgb2lin(82, 56, 40);
        w.spacing = 10; w.contrast = 0.8f; w.fiber = 0.16f; w.coat = 0.85f; w.gloss = 0.9f; w.streaks = 0.45f;
    } else if (!strcmp(name, "caramel")) {
        w.early = srgb2lin(222, 170, 118); w.late = srgb2lin(150, 98, 56); w.streak = srgb2lin(172, 112, 62);
        w.spacing = 14; w.contrast = 0.7f; w.fiber = 0.12f; w.coat = 0.55f; w.gloss = 0.75f; w.streaks = 0.55f;
    } else if (!strcmp(name, "rosewood")) {
        w.early = srgb2lin(74, 38, 27); w.late = srgb2lin(30, 15, 11); w.streak = srgb2lin(104, 54, 36);
        w.spacing = 11; w.contrast = 0.85f; w.fiber = 0.16f; w.coat = 0.75f; w.gloss = 0.85f; w.streaks = 0.5f;
    } else if (!strcmp(name, "maple")) {
        w.early = srgb2lin(214, 176, 122); w.late = srgb2lin(190, 148, 96); w.streak = srgb2lin(202, 160, 106);
        w.spacing = 11; w.contrast = 0.45f; w.fiber = 0.06f; w.warp = 7;
    } else if (!strcmp(name, "walnut")) {
        w.early = srgb2lin(116, 76, 50); w.late = srgb2lin(80, 50, 33); w.streak = srgb2lin(98, 62, 40);
        w.spacing = 13; w.contrast = 0.5f; w.fiber = 0.1f; w.warp = 7;
    } else {
        fprintf(stderr, "unknown wood %s\n", name);
        exit(1);
    }
    return w;
}

/* Rings around a tree axis; `axis` and `centre` place the log the piece was cut from. */
static v3 wood_color(const wood_t *w, v3 p, v3 centre, v3 axis, unsigned seed) {
    v3 q = add(p, mul(V(fbm(p.x * 0.012f, p.y * 0.012f, p.z * 0.012f, seed, 3) - 0.5f,
                        fbm(p.x * 0.012f, p.y * 0.012f, p.z * 0.012f, seed + 5, 3) - 0.5f,
                        fbm(p.x * 0.012f, p.y * 0.012f, p.z * 0.012f, seed + 9, 3) - 0.5f), w->warp));
    v3 rel = sub(q, centre);
    v3 radial = sub(rel, mul(axis, dot(rel, axis)));
    float ring = len(radial) / w->spacing;
    float f = fractf(ring);
    float late = smooth(0.55f, 0.78f, f) * (1 - smooth(0.88f, 1.0f, f));
    v3 along = axis;
    float u = dot(rel, along);
    float fiber = fbm(radial.x * 0.35f, u * 0.018f, radial.z * 0.35f + radial.y * 0.35f, seed + 21, 4);
    float streak = smooth(0.45f, 0.75f, fbm(radial.x * 0.03f, u * 0.004f, radial.z * 0.03f + radial.y * 0.03f, seed + 33, 3));
    v3 c = mix3(w->early, w->late, late * w->contrast);
    c = mix3(c, w->streak, streak * w->streaks);
    return mul(c, 1 - w->fiber + 2 * w->fiber * fiber);
}

static v3 env(v3 r, float gloss) {
    v3 key = norm(V(-0.45f, 0.78f, 0.45f));
    v3 back = norm(V(0.75f, 0.3f, -0.6f));
    float w = 0.06f / gloss;
    float box = smooth(1 - w * 1.6f, 1 - w * 0.4f, dot(r, key));
    float strip = smooth(1 - w * 1.2f, 1 - w * 0.2f, dot(r, back));
    float sky = clampf(r.y * 0.5f + 0.5f, 0, 1);
    v3 c = mul(V(1.0f, 0.96f, 0.9f), box * 7.0f);
    c = add(c, mul(V(0.9f, 0.85f, 0.8f), strip * 2.2f));
    c = add(c, mul(V(0.5f, 0.48f, 0.46f), sky * sky * 0.5f));
    c = add(c, mul(V(0.16f, 0.1f, 0.06f), clampf(-r.y, 0, 1) * 0.4f));
    return c;
}

static v3 aces(v3 x) {
    v3 r;
    float *in = &x.x, *o = &r.x;
    for (int i = 0; i < 3; i++) {
        float v = in[i];
        o[i] = clampf((v * (2.51f * v + 0.03f)) / (v * (2.43f * v + 0.59f) + 0.14f), 0, 1);
    }
    return r;
}
static float encode(float v) { return powf(clampf(v, 0, 1), 1 / 2.2f); }

static int piece_of(const char *name) {
    const char *names[] = { "pawn", "rook", "bishop", "queen", "king", "knight" };
    for (int i = 0; i < 6; i++) if (!strcmp(name, names[i])) return i;
    fprintf(stderr, "unknown piece %s\n", name);
    exit(1);
}

/* Piece materials: wood, polished stone, metal and glass. */
enum { WOOD, STONE, METAL, GLASS };
typedef struct {
    int kind;
    wood_t wood;
    v3 base, vein, tint;
    float veins, coat, gloss, glow, cloud;
} mat_t;

static mat_t material_of(const char *name) {
    mat_t m;
    memset(&m, 0, sizeof m);
    m.coat = 1; m.gloss = 1;
    if (!strcmp(name, "boxwood") || !strcmp(name, "ebony") || !strcmp(name, "caramel") || !strcmp(name, "rosewood")) {
        m.kind = WOOD;
        m.wood = wood_of(name);
        m.coat = m.wood.coat; m.gloss = m.wood.gloss;
    } else if (!strcmp(name, "carrara")) {
        m.kind = STONE; m.base = srgb2lin(238, 238, 242); m.vein = srgb2lin(124, 128, 142);
        m.veins = 0.8f; m.coat = 1.1f; m.gloss = 1.1f;
    } else if (!strcmp(name, "nero")) {
        m.kind = STONE; m.base = srgb2lin(34, 34, 40); m.vein = srgb2lin(160, 160, 172);
        m.veins = 0.45f; m.coat = 1.35f; m.gloss = 1.2f;
    } else if (!strcmp(name, "alabaster")) {
        m.kind = STONE; m.base = srgb2lin(242, 228, 202); m.vein = srgb2lin(200, 178, 142);
        m.veins = 0.45f; m.coat = 0.9f; m.gloss = 0.9f; m.glow = 0.3f;
    } else if (!strcmp(name, "lapis")) {
        m.kind = STONE; m.base = srgb2lin(16, 22, 54); m.vein = srgb2lin(44, 60, 112);
        m.veins = 0.7f; m.coat = 1.0f; m.gloss = 0.95f; m.tint = srgb2lin(196, 164, 92); m.cloud = 1;
    } else if (!strcmp(name, "brass")) {
        m.kind = METAL; m.base = srgb2lin(222, 162, 66); m.gloss = 0.55f;
    } else if (!strcmp(name, "pewter")) {
        m.kind = METAL; m.base = srgb2lin(132, 138, 152); m.gloss = 0.45f;
    } else if (!strcmp(name, "frost")) {
        m.kind = GLASS; m.tint = srgb2lin(104, 176, 255); m.glow = 1; m.gloss = 1.3f; m.coat = 1.2f;
    } else if (!strcmp(name, "fel")) {
        m.kind = GLASS; m.tint = srgb2lin(84, 236, 64); m.glow = 1; m.gloss = 1.3f; m.coat = 1.2f;
    } else {
        fprintf(stderr, "unknown material %s\n", name);
        exit(1);
    }
    return m;
}

static v3 stone_color(const mat_t *m, v3 p, unsigned seed) {
    float w = fbm(p.x * 0.01f, p.y * 0.01f, p.z * 0.01f, seed, 4);
    float v = fabsf(sinf((p.x * 0.6f + p.y * 0.8f + p.z * 0.3f) * 0.035f + w * 9));
    float vein = (1 - smooth(0.0f, 0.12f, v)) * m->veins;
    if (m->cloud > 0) {
        float mottle = fbm(p.x * 0.022f + w * 2, p.y * 0.022f, p.z * 0.022f, seed + 12, 5);
        vein = smooth(0.42f, 0.78f, mottle) * m->veins;
    }
    float soft = fbm(p.x * 0.03f, p.y * 0.03f, p.z * 0.03f, seed + 4, 3);
    v3 c = mix3(m->base, m->vein, vein * (0.6f + 0.4f * soft));
    if (m->tint.x > 0) {
        float n = vnoise(p.x * 0.45f, p.y * 0.45f, p.z * 0.45f, seed + 9, 0);
        c = mix3(c, m->tint, smooth(0.9f, 0.95f, n) * 0.75f);
    }
    return mul(c, 0.94f + 0.12f * soft);
}

/* How far a ray travels inside the piece before it leaves, for glass. */
static float thickness(v3 p, v3 d) {
    float t = 1.0f;
    for (int i = 0; i < 120 && t < 260; i++) {
        float h = scene(add(p, mul(d, t)));
        if (h > 0.05f) break;
        t += fmaxf(-h, 0.6f);
    }
    return t;
}

static void render_piece(const char *style, const char *name, const char *matname, unsigned seed,
                         const char *dir, const char *path, float zoom) {
    const int S = 1024;
    char file[96];
    piece = piece_of(name);
    snprintf(file, sizeof file, "lathe-%s-%s.f32", style, name);
    lathe = load(dir, file, (size_t)LW * LH);
    snprintf(file, sizeof file, "%s/%s-%s.feat", dir, style, name);
    load_features(file);
    if (piece == KNIGHT) {
        snprintf(file, sizeof file, "knight-%s-d.f32", style); kd = load(dir, file, (size_t)KW * KH);
        snprintf(file, sizeof file, "knight-%s-t.f32", style); kt = load(dir, file, (size_t)KW * KH);
        snprintf(file, sizeof file, "knight-%s-g.f32", style); kg = load(dir, file, (size_t)KW * KH);
    }
    mat_t m = material_of(matname);
    facets = m.kind == GLASS ? 12 : 0;
    float pitch = 12 * 3.14159265f / 180;
    v3 fwd = V(0, -sinf(pitch), -cosf(pitch));
    v3 up = V(0, cosf(pitch), -sinf(pitch));
    float yc = 468;
    v3 keyd = norm(V(-0.45f, 0.78f, 0.45f));
    v3 rimd = norm(V(0.75f, 0.3f, -0.6f));
    v3 centre = V(-360.0f + (seed % 7) * 23, 0, -230.0f - (seed % 5) * 31);
    v3 axis = norm(V(0.05f, 1, 0.03f));
    float *img = calloc((size_t)S * S * 4, sizeof(float));
    for (int j = 0; j < S; j++) {
        for (int i = 0; i < S; i++) {
            float sx = (i + 0.5f) * 512.0f / S, sy = (j + 0.5f) * 512.0f / S;
            v3 o = add(mul(V(1, 0, 0), (sx - 256) / zoom), mul(up, (yc - sy) / zoom));
            o = sub(o, mul(fwd, 700));
            float t = 0;
            int hit = 0;
            v3 p = o;
            for (int k = 0; k < 400 && t < 1500; k++) {
                p = add(o, mul(fwd, t));
                float d = scene(p);
                if (d < 0.04f) { hit = 1; break; }
                t += d * (piece == KNIGHT ? 0.5f : 0.85f);
            }
            if (!hit || p.y < -1) continue;
            v3 n = normal_at(p);
            v3 view = mul(fwd, -1);
            float ndv = fmaxf(dot(n, view), 0);
            v3 r = sub(fwd, mul(n, 2 * dot(fwd, n)));
            float sh = soft_shadow(add(p, mul(n, 0.6f)), keyd, 10);
            float ao = occlusion(p, n);
            float dif = fmaxf(dot(n, keyd), 0) * sh;
            float rim = fmaxf(dot(n, rimd), 0);
            float sky = 0.5f + 0.5f * n.y;
            v3 amb = mix3(V(0.16f, 0.11f, 0.08f), V(0.34f, 0.35f, 0.38f), sky);
            v3 light = add(mul(V(1.95f, 1.82f, 1.62f), dif), mul(V(0.9f, 0.85f, 0.8f), rim * 0.42f));
            light = add(light, mul(amb, ao));
            float groove = piece == KNIGHT ? clampf(knight_groove(p), 0, 1) : 0;
            float occl = mixf(0.35f, 1, sh) * ao;
            v3 col;
            float alpha = 1;
            if (m.kind == METAL) {
                float fres = powf(1 - ndv, 5);
                v3 f0 = mul(m.base, 1 - groove * 0.3f);
                v3 fr = add(f0, mul(sub(V(1, 1, 1), f0), fres));
                float brushed = 0.92f + 0.16f * fbm(p.x * 0.3f, p.y * 0.02f, p.z * 0.3f, seed + 50, 3);
                v3 e = env(r, m.gloss);
                float dome = clampf(r.y * 0.5f + 0.5f, 0, 1);
                e = add(e, mul(V(0.95f, 0.92f, 0.88f), (0.25f + 0.75f * dome * dome) * 1.1f));
                e = add(e, mul(V(0.50f, 0.36f, 0.22f), clampf(-r.y * 1.5f + 0.2f, 0, 1)));
                col = add(hadd(fr, mul(e, occl * brushed)), hadd(m.base, mul(light, 0.08f)));
            } else if (m.kind == GLASS) {
                float th = thickness(add(p, mul(fwd, 1.0f)), fwd);
                v3 absorb = V(-logf(fmaxf(m.tint.x, 0.02f)), -logf(fmaxf(m.tint.y, 0.02f)), -logf(fmaxf(m.tint.z, 0.02f)));
                v3 tr = V(expf(-absorb.x * th * 0.012f), expf(-absorb.y * th * 0.012f), expf(-absorb.z * th * 0.012f));
                float fres = 0.04f + 0.96f * powf(1 - ndv, 5);
                float depth = 1 - (tr.x + tr.y + tr.z) / 3;
                float cosi = -dot(fwd, n), eta = 1 / 1.5f;
                float k2 = 1 - eta * eta * (1 - cosi * cosi);
                v3 inside = norm(add(mul(fwd, eta), mul(n, eta * cosi - sqrtf(fmaxf(k2, 0)))));
                v3 bounce = sub(inside, mul(n, 2 * dot(inside, n)));
                v3 internal = hadd(env(V(bounce.x, fabsf(bounce.y), bounce.z), 1.4f), m.tint);
                v3 body = mul(m.tint, 0.22f + 0.3f * dif + 0.45f * depth);
                v3 edge = mul(m.tint, powf(1 - ndv, 3) * 1.4f * m.glow);
                col = add(add(body, edge), mul(internal, 0.55f));
                col = add(col, mul(env(r, 1.6f), fres * 1.6f * occl));
                alpha = clampf(0.5f + 0.35f * depth + fres * 0.9f + 0.2f * (1 - ndv), 0, 1);
            } else {
                v3 albedo = m.kind == WOOD ? wood_color(&m.wood, p, centre, axis, seed) : stone_color(&m, p, seed);
                albedo = mul(albedo, 1 - 0.4f * groove);
                if (m.kind == STONE) light = add(light, mul(amb, 0.25f + m.glow));
                col = hadd(albedo, light);
                float fres = 0.04f + 0.96f * powf(1 - ndv, 5);
                v3 spec = mul(env(r, m.gloss), fres * m.coat * occl);
                col = add(mul(col, 1 - fres), spec);
            }
            col = aces(mul(col, 0.95f));
            float *px = img + ((size_t)j * S + i) * 4;
            px[0] = encode(col.x); px[1] = encode(col.y); px[2] = encode(col.z); px[3] = alpha;
        }
    }
    FILE *f = fopen(path, "wb");
    fwrite(img, sizeof(float), (size_t)S * S * 4, f);
    fclose(f);
}

/* A board square: a plain-sliced veneer, lit flat, with a fine seam at its edges. */
static void render_tile(const char *species, unsigned seed, const char *path) {
    const int S = 256;
    wood_t w = wood_of(species);
    srand(seed);
    float cx = (seed % 2 ? -260.0f : 390.0f) + (seed * 53 % 80), depth = 40 + (seed * 37 % 60);
    v3 centre = V(cx, -depth, 0);
    v3 axis = norm(V(0.012f * ((int)(seed % 3) - 1), 0.004f, 1));
    float *img = calloc((size_t)S * S * 3, sizeof(float));
    for (int j = 0; j < S; j++) {
        for (int i = 0; i < S; i++) {
            float u = (i + 0.5f) * 128.0f / S, v = (j + 0.5f) * 128.0f / S;
            v3 p = V(u, 0, v);
            v3 c = wood_color(&w, p, centre, axis, seed);
            float pore = 0;
            if (!strcmp(species, "walnut")) {
                float n = vnoise(u * 1.6f, v * 0.12f, 3.3f, seed + 77, 0);
                pore = smooth(0.78f, 0.9f, n) * 0.35f;
            }
            c = mul(c, 1 - pore);
            float e = fminf(fminf(u, v), fminf(128 - u, 128 - v));
            float seam = smooth(0.4f, 1.6f, e);
            float bevel = 1;
            if (e < 3.0f) {
                float k = 1 - e / 3.0f;
                if (u < 3.0f || v < 3.0f) bevel += 0.07f * k;
                else bevel -= 0.09f * k;
            }
            float sheen = 1.0f + 0.04f * (fbm(u * 0.02f, v * 0.02f, 1.7f, seed + 3, 2) - 0.5f);
            c = mul(c, mixf(0.45f, 1, seam) * bevel * sheen);
            float *px = img + ((size_t)j * S + i) * 3;
            px[0] = encode(c.x); px[1] = encode(c.y); px[2] = encode(c.z);
        }
    }
    FILE *f = fopen(path, "wb");
    fwrite(img, sizeof(float), (size_t)S * S * 3, f);
    fclose(f);
}

/* Walnut burl for the frame: swirls around small eyes, wrapping every 128 units. */
static void render_burl(unsigned seed, const char *path) {
    const int S = 256, P = 128, CELLS = 4;
    float ex[CELLS][CELLS], ey[CELLS][CELLS];
    for (int a = 0; a < CELLS; a++)
        for (int b = 0; b < CELLS; b++) {
            ex[a][b] = (a + 0.15f + 0.7f * lattice(a, b, 1, seed, 0)) * P / CELLS;
            ey[a][b] = (b + 0.15f + 0.7f * lattice(a, b, 2, seed, 0)) * P / CELLS;
        }
    v3 base = srgb2lin(104, 62, 36), dark = srgb2lin(50, 28, 16), light = srgb2lin(158, 102, 58);
    float *img = calloc((size_t)S * S * 3, sizeof(float));
    for (int j = 0; j < S; j++) {
        for (int i = 0; i < S; i++) {
            float u = (i + 0.5f) * P / S, v = (j + 0.5f) * P / S;
            float wx = fbm_p(u / 64, v / 64, seed + 1, 3, 2) - 0.5f;
            float wy = fbm_p(u / 64, v / 64, seed + 2, 3, 2) - 0.5f;
            float g = fbm_p((u + wx * 70) / 64, (v + wy * 70) / 64, seed + 3, 4, 2);
            float bands = powf(0.5f + 0.5f * sinf(g * 30), 2.0f);
            float best = 1e9f;
            for (int a = 0; a < CELLS; a++)
                for (int b = 0; b < CELLS; b++) {
                    float dx = fabsf(u - ex[a][b]), dy = fabsf(v - ey[a][b]);
                    dx = fminf(dx, P - dx); dy = fminf(dy, P - dy);
                    best = fminf(best, hypotf(dx, dy));
                }
            float eye = 1 - smooth(1.0f, 2.6f, best);
            float halo = (0.5f + 0.5f * cosf(best * 0.9f + g * 6)) * (1 - smooth(3, 14, best));
            v3 c = mix3(base, light, bands * 0.6f);
            c = mix3(c, dark, halo * 0.35f);
            c = mix3(c, dark, eye * 0.45f);
            float fine = fbm_p(u / 4, v / 4, seed + 7, 2, 32);
            c = mul(c, 0.9f + 0.2f * fine);
            float *px = img + ((size_t)j * S + i) * 3;
            px[0] = encode(c.x); px[1] = encode(c.y); px[2] = encode(c.z);
        }
    }
    FILE *f = fopen(path, "wb");
    fwrite(img, sizeof(float), (size_t)S * S * 3, f);
    fclose(f);
}

/* A corner stud: polished metal, a pearl, or a glowing glass orb. */
static void render_stud(const char *kind, v3 color, const char *path) {
    const int S = 256;
    v3 view = V(0, 0, 1);
    v3 keyd = norm(V(-0.45f, 0.6f, 0.65f));
    int metal = !strcmp(kind, "metal"), pearl = !strcmp(kind, "pearl");
    float *img = calloc((size_t)S * S * 4, sizeof(float));
    for (int j = 0; j < S; j++) {
        for (int i = 0; i < S; i++) {
            float x = ((i + 0.5f) / S - 0.5f) / 0.42f, y = (0.5f - (j + 0.5f) / S) / 0.42f;
            float rr = x * x + y * y;
            float *px = img + ((size_t)j * S + i) * 4;
            if (rr > 1) {
                if (!metal && !pearl) {
                    float halo = expf(-(sqrtf(rr) - 1) * 6) * 0.55f;
                    v3 g = aces(mul(color, 1.6f));
                    px[0] = encode(g.x); px[1] = encode(g.y); px[2] = encode(g.z); px[3] = halo;
                }
                continue;
            }
            v3 n = V(x, y, sqrtf(1 - rr));
            v3 r = sub(mul(n, 2 * dot(view, n)), view);
            v3 e = env(V(r.x, r.y * 0.8f + r.z * 0.6f, r.z * 0.8f - r.y * 0.6f), metal ? 0.7f : 1.1f);
            float dif = fmaxf(dot(n, keyd), 0);
            float ndv = n.z;
            v3 col;
            if (metal) {
                col = add(hadd(color, mul(e, 0.55f)), mul(color, 0.25f + 0.5f * dif));
            } else if (pearl) {
                float fres = 0.06f + 0.94f * powf(1 - ndv, 5);
                v3 sheen = mix3(V(1, 1, 1), color, 0.4f);
                col = add(mul(color, 0.35f + 0.75f * (0.5f + 0.5f * dif)), mul(e, fres * 0.9f));
                col = add(col, mul(sheen, powf(1 - ndv, 2) * 0.35f));
            } else {
                float core = powf(fmaxf(1 - rr, 0), 0.6f);
                float fres = 0.04f + 0.96f * powf(1 - ndv, 5);
                col = add(mul(color, 0.35f + 1.3f * core), mul(e, fres * 1.4f));
                col = add(col, mul(color, powf(1 - ndv, 3) * 1.2f));
            }
            col = aces(col);
            float edge = clampf((1 - sqrtf(rr)) * 60, 0, 1);
            px[0] = encode(col.x); px[1] = encode(col.y); px[2] = encode(col.z); px[3] = edge;
        }
    }
    FILE *f = fopen(path, "wb");
    fwrite(img, sizeof(float), (size_t)S * S * 4, f);
    fclose(f);
}

int main(int argc, char **argv) {
    if (argc >= 8 && !strcmp(argv[1], "piece"))
        render_piece(argv[2], argv[3], argv[4], (unsigned)atoi(argv[5]), argv[6], argv[7], argc >= 9 ? (float)atof(argv[8]) : 1.0f);
    else if (argc >= 5 && !strcmp(argv[1], "tile")) render_tile(argv[2], (unsigned)atoi(argv[3]), argv[4]);
    else if (argc >= 4 && !strcmp(argv[1], "burl")) render_burl((unsigned)atoi(argv[2]), argv[3]);
    else if (argc >= 7 && !strcmp(argv[1], "stud"))
        render_stud(argv[2], srgb2lin((float)atof(argv[3]), (float)atof(argv[4]), (float)atof(argv[5])), argv[6]);
    else { fprintf(stderr, "usage: see the top of render3d.c\n"); return 1; }
    return 0;
}
