/* Painted miniatures: a figure built from solid parts, each in its own paint, ray marched
 * with the turned sets' camera and light, finished like a painted tabletop miniature
 * (a dark wash in the creases, light on the edges), with glowing magic that lights the
 * figure around it.
 *
 *   mini3d <scene> <out> [zoom]     1024x1024 RGBA, then 1024x1024 RGB of the glow alone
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

#define MAXP 160
#define MAXV 40

enum { SPHERE, ELLIPSOID, CONE, BOX, TORUS, LATHE };
enum { ADD, SUB, PAINT };
enum { CLOTH, SKIN, METAL, GLOW, ENAMEL, WOOD, HAIR, STONE, FUR };

typedef struct {
    int shape, op, mat, nv;
    float k, a[12];
    float vr[MAXV], vy[MAXV];
    v3 bc;
    float br;
} prim_t;

typedef struct {
    int kind;
    v3 color;
    float gloss;
} mat_t;

typedef struct { v3 pos, color; float power, radius; } light_t;

static prim_t prims[MAXP];
static int nprims;
static mat_t mats[32];
static light_t lights[8];
static int nlights;

static float sd_ellipsoid(v3 q, v3 r) {
    float k0 = len(V(q.x / r.x, q.y / r.y, q.z / r.z));
    float k1 = len(V(q.x / (r.x * r.x), q.y / (r.y * r.y), q.z / (r.z * r.z)));
    return k0 * (k0 - 1) / (k1 + 1e-9f);
}

static float sd_round_cone(v3 p, v3 a, v3 b, float r1, float r2) {
    v3 ba = sub(b, a);
    float l2 = dot(ba, ba), rr = r1 - r2, a2 = l2 - rr * rr, il2 = 1.0f / l2;
    v3 pa = sub(p, a);
    float y = dot(pa, ba), z = y - l2;
    v3 w = sub(mul(pa, l2), mul(ba, y));
    float x2 = dot(w, w), y2 = y * y * l2, z2 = z * z * l2;
    float k = (rr > 0 ? 1 : -1) * rr * rr * x2;
    if ((z > 0 ? 1 : -1) * a2 * z2 > k) return sqrtf(x2 + z2) * il2 - r2;
    if ((y > 0 ? 1 : -1) * a2 * y2 < k) return sqrtf(x2 + y2) * il2 - r1;
    return (sqrtf(x2 * a2 * il2) + y * rr) * il2 - r1;
}

static float sd_polygon(const prim_t *s, float px, float py) {
    float d = (px - s->vr[0]) * (px - s->vr[0]) + (py - s->vy[0]) * (py - s->vy[0]), sign = 1;
    for (int i = 0, j = s->nv - 1; i < s->nv; j = i, i++) {
        float ex = s->vr[j] - s->vr[i], ey = s->vy[j] - s->vy[i];
        float wx = px - s->vr[i], wy = py - s->vy[i];
        float t = clampf((wx * ex + wy * ey) / (ex * ex + ey * ey), 0, 1);
        float bx = wx - ex * t, by = wy - ey * t;
        d = fminf(d, bx * bx + by * by);
        int c1 = py >= s->vy[i], c2 = py < s->vy[j], c3 = ex * wy > ey * wx;
        if ((c1 && c2 && c3) || (!c1 && !c2 && !c3)) sign = -sign;
    }
    return sign * sqrtf(d);
}

/* Flames flicker: their surface is pushed about by noise. */
static float wobble(v3 p) {
    return (fbm(p.x * 0.09f, p.y * 0.05f, p.z * 0.09f, 7, 3) - 0.5f) * 3.0f;
}

static float sd_prim(const prim_t *s, v3 p) {
    const float *a = s->a;
    float d;
    switch (s->shape) {
    case SPHERE: d = len(sub(p, V(a[0], a[1], a[2]))) - a[3]; break;
    case ELLIPSOID: d = sd_ellipsoid(sub(p, V(a[0], a[1], a[2])), V(a[3], a[4], a[5])); break;
    case CONE: d = sd_round_cone(p, V(a[0], a[1], a[2]), V(a[4], a[5], a[6]), a[3], a[7]); break;
    case BOX: {
        v3 q = sub(p, V(a[0], a[1], a[2]));
        float c = cosf(a[7]), sn = sinf(a[7]);
        q = V(q.x * c + q.y * sn, -q.x * sn + q.y * c, q.z);
        float cy = cosf(a[8]), sy = sinf(a[8]);
        q = V(q.x * cy - q.z * sy, q.y, q.x * sy + q.z * cy);
        float r = a[6];
        v3 e = V(fabsf(q.x) - a[3] + r, fabsf(q.y) - a[4] + r, fabsf(q.z) - a[5] + r);
        d = len(V(fmaxf(e.x, 0), fmaxf(e.y, 0), fmaxf(e.z, 0))) + fminf(fmaxf(e.x, fmaxf(e.y, e.z)), 0) - r;
        break;
    }
    case TORUS: {
        v3 q = sub(p, V(a[0], a[1], a[2]));
        float c = cosf(a[5]), sn = sinf(a[5]);
        q = V(q.x, q.y * c - q.z * sn, q.y * sn + q.z * c);
        float sx = a[6] > 0 ? a[6] : 1;
        d = hypotf(hypotf(q.x, q.z * sx) - a[3], q.y) - a[4];
        break;
    }
    default: {
        v3 q = sub(p, V(a[0], 0, a[1]));
        float r = hypotf(q.x, q.z * (a[6] > 0 ? a[6] : 1));
        if (a[2] > 0) {
            float th = atan2f(q.x, q.z);
            float w = clampf((a[4] - p.y) / (a[4] - a[5]), 0, 1);
            r -= a[2] * w * (0.5f + 0.5f * sinf(a[3] * th + 0.6f * sinf(2 * th)));
        }
        d = sd_polygon(s, r, p.y);
    }
    }
    if (s->mat >= 0 && mats[s->mat].kind == GLOW) d += wobble(p);
    return d;
}

static float scene(v3 p) {
    float d = 1e9f;
    for (int i = 0; i < nprims; i++) {
        const prim_t *s = &prims[i];
        if (s->op == PAINT) continue;
        float b = len(sub(p, s->bc)) - s->br;
        if (s->op == ADD) {
            if (b > d + s->k) continue;
            float di = sd_prim(s, p);
            d = s->k > 0 ? smin(d, di, s->k) : fminf(d, di);
        } else {
            if (b > fabsf(d) + s->k) continue;
            float di = sd_prim(s, p);
            d = s->k > 0 ? -smin(-d, di, s->k) : fmaxf(d, -di);
        }
    }
    return d;
}

/* The paint at a point: the part that made the surface there, in order, then any painted
 * region laid over it (a paint region with a target only covers that paint). */
static int material_at(v3 p) {
    float d = 1e9f;
    int m = 0;
    for (int i = 0; i < nprims; i++) {
        const prim_t *s = &prims[i];
        if (s->op == PAINT) continue;
        float di = sd_prim(s, p);
        if (s->op == ADD) {
            if (di < d) m = s->mat;
            d = s->k > 0 ? smin(d, di, s->k) : fminf(d, di);
        } else {
            d = s->k > 0 ? -smin(-d, di, s->k) : fmaxf(d, -di);
        }
    }
    for (int i = 0; i < nprims; i++) {
        const prim_t *s = &prims[i];
        if (s->op == PAINT && (s->k <= 0 || (int)s->k - 1 == m) && sd_prim(s, p) < 0) m = s->mat;
    }
    return m;
}

/* A rough bounding sphere for each part, so far parts are skipped. */
static void bound(prim_t *s) {
    const float *a = s->a;
    switch (s->shape) {
    case SPHERE: s->bc = V(a[0], a[1], a[2]); s->br = a[3]; break;
    case ELLIPSOID: s->bc = V(a[0], a[1], a[2]); s->br = fmaxf(a[3], fmaxf(a[4], a[5])); break;
    case CONE:
        s->bc = mul(add(V(a[0], a[1], a[2]), V(a[4], a[5], a[6])), 0.5f);
        s->br = len(sub(V(a[0], a[1], a[2]), V(a[4], a[5], a[6]))) * 0.5f + fmaxf(a[3], a[7]);
        break;
    case BOX: s->bc = V(a[0], a[1], a[2]); s->br = len(V(a[3], a[4], a[5])); break;
    case TORUS: s->bc = V(a[0], a[1], a[2]); s->br = a[3] * (a[6] > 0 ? fmaxf(1, 1 / a[6]) : 1) + a[4]; break;
    default: {
        float rmax = 0, y0 = 1e9f, y1 = -1e9f;
        for (int i = 0; i < s->nv; i++) {
            rmax = fmaxf(rmax, s->vr[i]);
            y0 = fminf(y0, s->vy[i]);
            y1 = fmaxf(y1, s->vy[i]);
        }
        if (s->a[6] > 0 && s->a[6] < 1) rmax /= s->a[6];
        s->bc = V(a[0], (y0 + y1) * 0.5f, a[1]);
        s->br = hypotf(rmax, (y1 - y0) * 0.5f) + a[2];
    }
    }
    s->br += 4;
}

static void load_scene(const char *path) {
    FILE *f = fopen(path, "r");
    if (!f) { fprintf(stderr, "missing %s\n", path); exit(1); }
    char line[1024];
    while (fgets(line, sizeof line, f)) {
        char word[32], shape[32], kind[32];
        if (sscanf(line, "%31s", word) != 1 || word[0] == '#') continue;
        if (!strcmp(word, "mat")) {
            int id;
            float r, g, b, gloss;
            sscanf(line, "%*s %d %31s %f %f %f %f", &id, kind, &r, &g, &b, &gloss);
            const char *kinds[] = { "cloth", "skin", "metal", "glow", "enamel", "wood", "hair", "stone", "fur" };
            for (int i = 0; i < 9; i++) if (!strcmp(kind, kinds[i])) mats[id].kind = i;
            mats[id].color = srgb2lin(r, g, b);
            mats[id].gloss = gloss;
            continue;
        }
        if (!strcmp(word, "light")) {
            light_t *l = &lights[nlights++];
            float r, g, b;
            sscanf(line, "%*s %f %f %f %f %f %f %f %f", &l->pos.x, &l->pos.y, &l->pos.z, &r, &g, &b, &l->power, &l->radius);
            l->color = srgb2lin(r, g, b);
            continue;
        }
        prim_t *s = &prims[nprims];
        memset(s, 0, sizeof *s);
        s->op = !strcmp(word, "sub") ? SUB : !strcmp(word, "paint") ? PAINT : ADD;
        sscanf(line, "%*s %31s %d %f", shape, &s->mat, &s->k);
        const char *shapes[] = { "sphere", "ellipsoid", "cone", "box", "torus", "lathe" };
        s->shape = -1;
        for (int i = 0; i < 6; i++) if (!strcmp(shape, shapes[i])) s->shape = i;
        if (s->shape < 0) { fprintf(stderr, "unknown shape %s\n", shape); exit(1); }
        char *rest = line;
        int skip = 0;
        sscanf(rest, "%*s %*s %*s %*s%n", &skip);
        rest += skip;
        float vals[12 + 2 * MAXV];
        int n = 0, adv;
        while (n < 12 + 2 * MAXV && sscanf(rest, "%f%n", &vals[n], &adv) == 1) { rest += adv; n++; }
        if (s->shape == LATHE) {
            for (int i = 0; i < 7; i++) s->a[i] = vals[i];
            int pts = (n - 7) / 2;
            s->vr[0] = 0; s->vy[0] = vals[8];
            for (int i = 0; i < pts; i++) { s->vr[i + 1] = vals[7 + 2 * i]; s->vy[i + 1] = vals[8 + 2 * i]; }
            s->vr[pts + 1] = 0; s->vy[pts + 1] = vals[8 + 2 * (pts - 1)];
            s->nv = pts + 2;
        } else {
            for (int i = 0; i < n && i < 12; i++) s->a[i] = vals[i];
        }
        bound(s);
        nprims++;
    }
    fclose(f);
}

static float world(v3 p) { return fminf(scene(p), p.y); }

static float soft_shadow(v3 o, v3 d, float k) {
    float res = 1, t = 1.5f;
    for (int i = 0; i < 90 && t < 600; i++) {
        float h = world(add(o, mul(d, t)));
        if (h < 0.02f) return 0;
        res = fminf(res, k * h / t);
        t += clampf(h * 0.8f, 0.6f, 30);
    }
    return clampf(res, 0, 1);
}

static float occlusion(v3 p, v3 n) {
    float occ = 0, w = 1;
    for (int i = 1; i <= 6; i++) {
        float h = 2.5f * i;
        occ += (h - world(add(p, mul(n, h)))) * w;
        w *= 0.72f;
    }
    return clampf(1 - occ * 0.04f, 0, 1);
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

int main(int argc, char **argv) {
    if (argc < 3) { fprintf(stderr, "usage: mini3d <scene> <out> [zoom]\n"); return 1; }
    load_scene(argv[1]);
    float zoom = argc > 3 ? (float)atof(argv[3]) : 1.0f;
    const int S = 1024;
    float pitch = 12 * 3.14159265f / 180;
    v3 fwd = V(0, -sinf(pitch), -cosf(pitch));
    v3 up = V(0, cosf(pitch), -sinf(pitch));
    v3 keyd = norm(V(-0.45f, 0.78f, 0.45f));
    v3 rimd = norm(V(0.75f, 0.3f, -0.6f));
    float yc = 468;
    float *img = calloc((size_t)S * S * 4, sizeof(float));
    float *glow = calloc((size_t)S * S * 3, sizeof(float));
    #pragma omp parallel for schedule(dynamic, 4)
    for (int j = 0; j < S; j++) {
        for (int i = 0; i < S; i++) {
            float sx = (i + 0.5f) * 512.0f / S, sy = (j + 0.5f) * 512.0f / S;
            v3 o = add(mul(V(1, 0, 0), (sx - 256) / zoom), mul(up, (yc - sy) / zoom));
            o = sub(o, mul(fwd, 700));
            float t = 0;
            int hit = 0;
            v3 p = o;
            for (int k = 0; k < 500 && t < 1500; k++) {
                p = add(o, mul(fwd, t));
                float d = scene(p);
                if (d < 0.03f) { hit = 1; break; }
                t += d * 0.6f;
            }
            if (!hit || p.y < -1) continue;
            const float e = 0.3f;
            float dx0 = scene(add(p, V(e, 0, 0))), dx1 = scene(sub(p, V(e, 0, 0)));
            float dy0 = scene(add(p, V(0, e, 0))), dy1 = scene(sub(p, V(0, e, 0)));
            float dz0 = scene(add(p, V(0, 0, e))), dz1 = scene(sub(p, V(0, 0, e)));
            v3 n = norm(V(dx0 - dx1, dy0 - dy1, dz0 - dz1));
            /* Curvature from the field's spread around the point: edges stand out, creases sink. */
            const float c = 1.6f;
            float lap = scene(add(p, V(c, 0, 0))) + scene(sub(p, V(c, 0, 0))) + scene(add(p, V(0, c, 0))) +
                        scene(sub(p, V(0, c, 0))) + scene(add(p, V(0, 0, c))) + scene(sub(p, V(0, 0, c))) - 6 * scene(p);
            float curve = lap / (c * c) * 0.5f;
            int mi = material_at(p);
            mat_t m = mats[mi];
            v3 view = mul(fwd, -1);
            float ndv = fmaxf(dot(n, view), 0);
            v3 r = sub(fwd, mul(n, 2 * dot(fwd, n)));
            float px[4] = { 0, 0, 0, 1 };
            v3 col;
            if (m.kind == GLOW) {
                float core = powf(ndv, 1.5f);
                col = mul(m.color, 1.2f + 1.8f * core);
                col = mix3(col, V(1.8f, 1.8f, 1.8f), powf(ndv, 6) * 0.3f);
                float *g = glow + ((size_t)j * S + i) * 3;
                g[0] = m.color.x; g[1] = m.color.y; g[2] = m.color.z;
            } else {
                float sh = soft_shadow(add(p, mul(n, 0.6f)), keyd, 7);
                float ao = occlusion(p, n);
                float wrap = m.kind == SKIN ? 0.35f : (m.kind == CLOTH ? 0.15f : 0);
                float dif = clampf((dot(n, keyd) + wrap) / (1 + wrap), 0, 1) * sh;
                float rim = fmaxf(dot(n, rimd), 0);
                float sky = 0.5f + 0.5f * n.y;
                v3 amb = mix3(V(0.15f, 0.11f, 0.09f), V(0.34f, 0.35f, 0.39f), sky);
                v3 light = add(mul(V(1.95f, 1.82f, 1.62f), dif), mul(V(0.85f, 0.88f, 1.0f), rim * 0.5f));
                light = add(light, mul(amb, ao));
                v3 spill = V(0, 0, 0), spec_spill = V(0, 0, 0);
                for (int l = 0; l < nlights; l++) {
                    v3 to = sub(lights[l].pos, p);
                    float dist = len(to);
                    v3 ld = mul(to, 1 / dist);
                    float att = lights[l].power / (1 + (dist / lights[l].radius) * (dist / lights[l].radius));
                    float lit = clampf((dot(n, ld) + 0.25f) / 1.25f, 0, 1) * att;
                    spill = add(spill, mul(lights[l].color, lit));
                    spec_spill = add(spec_spill, mul(lights[l].color, powf(fmaxf(dot(r, ld), 0), 24) * att));
                }
                light = add(light, spill);
                float occl = mixf(0.4f, 1, sh) * ao;
                float wash = clampf(-curve * 9, 0, 1) * 0.55f + (1 - ao) * 0.5f;
                float edge = smooth(0.03f, 0.14f, curve);
                v3 base = m.color;
                if (m.kind == CLOTH) {
                    float weave = fbm(p.x * 0.16f, p.y * 0.16f, p.z * 0.16f, 31, 3);
                    base = mul(base, 0.88f + 0.24f * weave);
                } else if (m.kind == WOOD) {
                    float grain = fbm(p.x * 0.5f, p.y * 0.03f, p.z * 0.5f, 41, 4);
                    base = mul(base, 0.75f + 0.5f * grain);
                } else if (m.kind == HAIR) {
                    float strands = fbm(p.x * 0.6f, p.y * 0.06f, p.z * 0.6f, 51, 3);
                    base = mul(base, 0.7f + 0.6f * strands);
                } else if (m.kind == FUR) {
                    /* Fur: soft clumps with fine strands running down them, and no shine. */
                    float clumps = fbm(p.x * 0.2f, p.y * 0.14f, p.z * 0.2f, 91, 3);
                    float strands = fbm(p.x * 0.9f, p.y * 0.18f, p.z * 0.9f, 93, 2);
                    base = mul(base, (0.72f + 0.5f * clumps) * (0.86f + 0.28f * strands));
                } else if (m.kind == STONE) {
                    float course = p.y / 22.0f, row = floorf(course);
                    float around = atan2f(p.x, p.z) * 9.5f / 3.14159265f + (fmodf(row, 2) ? 0.5f : 0);
                    float fy = fractf(course), fx = fractf(around);
                    float mortar = fminf(fminf(fy, 1 - fy) * 22, fminf(fx, 1 - fx) * 22 * 1.05f);
                    float block = lattice((int)row, (int)floorf(around), 0, 77, 0);
                    float grit = fbm(p.x * 0.25f, p.y * 0.25f, p.z * 0.25f, 81, 3);
                    base = mul(base, (0.82f + 0.3f * block) * (0.85f + 0.3f * grit));
                    base = mul(base, mixf(0.45f, 1, smooth(0.6f, 1.8f, mortar)));
                } else if (m.kind == SKIN) {
                    base = mul(base, 0.96f + 0.08f * fbm(p.x * 0.2f, p.y * 0.2f, p.z * 0.2f, 61, 2));
                }
                /* Edge highlight: the painter's lighter tone of the same colour. */
                v3 hi = add(mul(base, 1.55f), V(0.05f, 0.05f, 0.05f));
                base = mix3(base, hi, edge * 0.7f);
                base = mul(base, 1 - wash * 0.75f);
                if (m.kind == METAL) {
                    float fres = powf(1 - ndv, 5);
                    v3 f0 = base;
                    v3 fr = add(f0, mul(sub(V(1, 1, 1), f0), fres));
                    v3 en = env(r, m.gloss);
                    float dome = clampf(r.y * 0.5f + 0.5f, 0, 1);
                    en = add(en, mul(V(0.95f, 0.92f, 0.88f), (0.25f + 0.75f * dome * dome) * 1.1f));
                    en = add(en, mul(V(0.5f, 0.36f, 0.22f), clampf(-r.y * 1.5f + 0.2f, 0, 1)));
                    col = add(hadd(fr, mul(en, occl)), hadd(base, mul(light, 0.12f)));
                    col = add(col, hadd(f0, mul(spec_spill, 3.0f)));
                    col = add(col, hadd(base, mul(spill, 0.6f)));
                } else {
                    col = hadd(base, light);
                    float coat = m.kind == ENAMEL ? 0.9f : m.kind == SKIN ? 0.35f : m.kind == HAIR ? 0.25f : m.kind == FUR ? 0.03f : 0.12f;
                    float fres = 0.04f + 0.96f * powf(1 - ndv, 5);
                    v3 spec = mul(env(r, m.gloss), fres * coat * occl);
                    col = add(mul(col, 1 - fres * coat), spec);
                    col = add(col, mul(spec_spill, coat * 0.8f));
                }
                col = mul(col, 0.95f);
            }
            col = aces(col);
            px[0] = encode(col.x); px[1] = encode(col.y); px[2] = encode(col.z);
            memcpy(img + ((size_t)j * S + i) * 4, px, sizeof px);
        }
    }
    FILE *f = fopen(argv[2], "wb");
    fwrite(img, sizeof(float), (size_t)S * S * 4, f);
    fwrite(glow, sizeof(float), (size_t)S * S * 3, f);
    fclose(f);
    return 0;
}
