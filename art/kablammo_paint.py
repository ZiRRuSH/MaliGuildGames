"""Painted Kablammo! art: pieces built from shaded parts with real height, lit from the
top-left, plus the grounds, shot marks and the flame flipbook for burning wrecks."""
import math

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import gaussian_filter, distance_transform_edt

P = 128
LIGHT = np.array([-0.55, -0.65, 0.52])
LIGHT = LIGHT / np.linalg.norm(LIGHT)

OAK, OAK_DARK, IRON, IRON_DARK, BRASS = (138, 98, 58), (92, 62, 36), (96, 98, 104), (58, 58, 62), (196, 150, 70)
CLOTH, CANVAS, RIVET, HOLE = (150, 118, 196), (214, 200, 170), (192, 192, 198), (14, 12, 12)


def fbm(shape, seed, scales=(64, 24, 8, 3), weights=(0.5, 0.28, 0.15, 0.07)):
    rng = np.random.default_rng(seed)
    out = np.zeros(shape)
    for s, w in zip(scales, weights):
        f = gaussian_filter(rng.random(shape), s, mode="wrap")
        out += (f - f.mean()) / (f.std() + 1e-9) * w
    return (out - out.min()) / (out.max() - out.min())


def normals(height, strength):
    gy, gx = np.gradient(height * strength)
    n = np.dstack([-gx, -gy, np.ones_like(height)])
    return n / np.linalg.norm(n, axis=2, keepdims=True)


def lit(albedo, height, strength, ambient, sun, spec=0.0, power=24):
    n = normals(height, strength)
    diffuse = np.clip((n * LIGHT).sum(2), 0, 1)
    half = LIGHT + np.array([0, 0, 1.0])
    half /= np.linalg.norm(half)
    s = np.clip((n * half).sum(2), 0, 1) ** power * spec
    light = np.array(ambient)[None, None, :] + diffuse[..., None] * np.array(sun)[None, None, :]
    return np.clip(albedo * light + s[..., None] * 255, 0, 255)


def ramp(t, stops):
    t = np.clip(t, 0, 1)
    out = np.zeros(t.shape + (3,))
    for i in range(3):
        out[..., i] = np.interp(t, [p for p, _ in stops], [c[i] for _, c in stops])
    return out


def planks(shape, seed, jitter=0.12, pitch=10, vertical=False):
    h, w = shape
    rng = np.random.default_rng(seed)
    ys, xs = np.mgrid[0:h, 0:w].astype(float)
    along, across = (ys, xs) if vertical else (xs, ys)
    board = (across // pitch).astype(int)
    tone = 1 + (rng.random(board.max() + 2)[board] - 0.5) * jitter * 2
    swirl = fbm(shape, seed, scales=(6, 2), weights=(0.7, 0.3))
    grain = 1 + np.sin(along / 3.0 + rng.random(board.max() + 2)[board] * 20 + swirl * 6) * 0.05
    seam = np.where((across % pitch) < 1.2, 0.6, 1)
    return tone * grain * seam


class Piece:
    def __init__(self, length, seed=1):
        self.length = length
        self.w, self.h = length * P, P
        self.albedo = np.zeros((self.h, self.w, 3))
        self.height = np.zeros((self.h, self.w))
        self.alpha = np.zeros((self.h, self.w))
        self.spec = np.zeros((self.h, self.w))
        self.rng = np.random.default_rng(seed)

    def mask(self, draw):
        m = Image.new("L", (self.w, self.h), 0)
        draw(ImageDraw.Draw(m))
        return np.array(m, float) / 255

    def add(self, m, color, base, rise, bevel=6, profile="bevel", spec=0.15, texture=None):
        inside = distance_transform_edt(m > 0.5)
        if profile in ("dome", "cyl"):
            r = max(inside.max(), 1)
            shape = np.sqrt(np.clip(1 - (1 - inside / r) ** 2, 0, 1))
        else:
            shape = np.clip(inside / bevel, 0, 1) ** 0.7
        col = np.broadcast_to(np.array(color, float), self.albedo.shape).copy()
        if texture is not None:
            col = col * texture[..., None]
        sel = m > 0.5
        self.albedo[sel] = col[sel]
        self.height[sel] = (base + rise * shape)[sel]
        self.spec[sel] = spec
        self.alpha = np.maximum(self.alpha, m)

    def poly(self, points, color, base, rise, **kw):
        self.add(self.mask(lambda d: d.polygon(points, fill=255)), color, base, rise, **kw)

    def rect(self, box, color, base, rise, radius=0, **kw):
        self.add(self.mask(lambda d: d.rounded_rectangle(box, radius=radius, fill=255)), color, base, rise, **kw)

    def ellipse(self, box, color, base, rise, **kw):
        kw.setdefault("profile", "dome")
        self.add(self.mask(lambda d: d.ellipse(box, fill=255)), color, base, rise, **kw)

    def disc(self, cx, cy, r, color, base, rise, **kw):
        self.ellipse([cx - r, cy - r, cx + r, cy + r], color, base, rise, **kw)

    def barrel(self, x0, x1, y, width, color, base, rise, spec=0.5):
        self.rect([x0, y - width / 2, x1, y + width / 2], color, base, rise, radius=width / 2, profile="cyl",
                  spec=spec)

    def line(self, points, width, darken=0.55, dip=0.02):
        m = self.mask(lambda d: d.line(points, fill=255, width=int(width)))
        sel = (m > 0.3) & (self.alpha > 0.5)
        self.albedo[sel] *= darken
        self.height[sel] -= dip

    def rivets(self, points, r, base, color=RIVET):
        for x, y in points:
            m = self.mask(lambda d: d.ellipse([x - r, y - r, x + r, y + r], fill=255))
            sel = m > 0.5
            self.albedo[sel] = color
            self.height[sel] = base + 0.03
            self.spec[sel] = 0.6

    def grime(self, amount=0.2, scale=6):
        n = fbm((self.h, self.w), int(self.rng.integers(1, 9999)), scales=(scale * 4, scale, 2),
                weights=(0.5, 0.35, 0.15))
        self.albedo *= (1 - amount / 2 + n * amount)[..., None]

    def wear(self, amount=0.3):
        inside = distance_transform_edt(self.alpha > 0.5)
        edge = np.clip(1 - inside / 3, 0, 1) * (self.alpha > 0.5)
        gy, gx = np.gradient(gaussian_filter(self.height, 1.5))
        catch = np.clip((gx * 0.6 + gy * 0.7) * 40, 0, 1)
        self.albedo += (catch * amount * 255)[..., None] * 0.6
        self.albedo *= (1 - edge * 0.5)[..., None]

    def render(self):
        h = gaussian_filter(self.height, 1.0)
        n = normals(h, 260)
        diffuse = np.clip((n * LIGHT).sum(2), 0, 1)
        half = LIGHT + np.array([0, 0, 1.0])
        half /= np.linalg.norm(half)
        s = np.clip((n * half).sum(2), 0, 1) ** 30 * self.spec * 1.4
        ao = np.clip(1 - (gaussian_filter(h, 8) - h) * 6, 0.55, 1)
        light = np.array((0.42, 0.43, 0.52))[None, None, :] + diffuse[..., None] * np.array((0.78, 0.7, 0.56))
        out = np.clip(self.albedo * light * ao[..., None] + s[..., None] * 255, 0, 255)
        alpha = np.clip(gaussian_filter(self.alpha, 0.6), 0, 1) * 255
        return Image.fromarray(np.dstack([out, alpha]).astype(np.uint8), "RGBA")


# Shared parts -------------------------------------------------------------------

def iron_band(p, x, y0, y1, width, base, count=3):
    p.rect([x - width / 2, y0, x + width / 2, y1], IRON, base, 0.03, radius=2, bevel=2, spec=0.45)
    p.rivets([(x, y0 + (y1 - y0) * (k + 0.5) / count) for k in range(count)], 2.6, base + 0.02)


def spike(p, x, y, dx, dy, size, base):
    nx, ny = -dy, dx
    p.poly([(x + nx * size * 0.45, y + ny * size * 0.45), (x + dx * size * 1.4, y + dy * size * 1.4),
            (x - nx * size * 0.45, y - ny * size * 0.45)], (170, 172, 178), base, 0.06, bevel=2, spec=0.7)


def wheel(p, cx, cy, r, base):
    """A round wagon wheel: thick iron tyre, a few studs, oak spokes and a brass hub."""
    p.disc(cx, cy, r, (46, 44, 46), base, 0.16, profile="bevel", bevel=r * 0.3, spec=0.5)
    p.disc(cx, cy, r * 0.72, (110, 76, 44), base + 0.08, 0.02, profile="bevel", bevel=3, spec=0.1)
    p.disc(cx, cy, r * 0.5, OAK_DARK, base + 0.06, 0.01, profile="bevel", bevel=2)
    for k in range(5):
        a = k / 5 * math.tau + 0.3
        p.add(p.mask(lambda d: d.line([(cx, cy), (cx + math.cos(a) * r * 0.7, cy + math.sin(a) * r * 0.7)],
                                      fill=255, width=int(max(4, r * 0.2)))),
              (150, 110, 66), base + 0.1, 0.03, bevel=2, spec=0.1)
    p.rivets([(cx + math.cos(a) * r * 0.86, cy + math.sin(a) * r * 0.86)
              for a in np.linspace(0, math.tau, 6, endpoint=False)], max(2.0, r * 0.08), base + 0.14)
    p.disc(cx, cy, r * 0.22, BRASS, base + 0.12, 0.06, spec=0.85)


def bombard(p, x, y, length, girth, base, facing=1):
    """A stubby flared cannon, with brass hoops, pointing along x."""
    x0, x1 = (x, x + length) if facing > 0 else (x - length, x)
    p.rect([x0, y - girth / 2, x1, y + girth / 2], (82, 84, 90), base, 0.14, radius=girth / 2, profile="cyl",
           spec=0.55)
    mouth = x1 if facing > 0 else x0
    p.rect([mouth - girth * 0.3, y - girth * 0.66, mouth + girth * 0.3, y + girth * 0.66], (68, 70, 76), base + 0.02,
           0.14, radius=girth * 0.3, profile="cyl", spec=0.6)
    p.ellipse([mouth - girth * 0.22 + facing * 3, y - girth * 0.42, mouth + girth * 0.22 + facing * 3,
               y + girth * 0.42], HOLE, base + 0.15, -0.05, spec=0.0)
    for f in (0.3, 0.62):
        hx = x0 + (x1 - x0) * f
        p.rect([hx - girth * 0.12, y - girth * 0.53, hx + girth * 0.12, y + girth * 0.53], BRASS, base + 0.12, 0.05,
               radius=3, profile="cyl", spec=0.85)


def turntable(p, x, y, r, base):
    p.disc(x, y, r, IRON_DARK, base, 0.06, profile="bevel", bevel=5, spec=0.4)
    p.disc(x, y, r * 0.86, BRASS, base + 0.06, 0.02, profile="bevel", bevel=3, spec=0.75)
    p.rivets([(x + math.cos(a) * r * 0.93, y + math.sin(a) * r * 0.93)
              for a in np.linspace(0, math.tau, 14, endpoint=False)], 2.4, base + 0.07)


def pennant(p, x, y, size, base, flip=1):
    p.disc(x, y, size * 0.12, IRON_DARK, base, 0.05)
    noise = fbm((p.h, p.w), 3, scales=(3,), weights=(1,)) * 0.25 + 0.85
    p.poly([(x, y), (x + size * flip, y - size * 0.15), (x + size * 0.75 * flip, y + size * 0.05),
            (x + size * 1.05 * flip, y + size * 0.2)], CLOTH, base + 0.2, 0.03, bevel=3, spec=0.1, texture=noise)


def stack(p, cx, cy, r, base):
    p.disc(cx, cy, r, (60, 58, 58), base, 0.14, spec=0.3)
    p.disc(cx, cy, r * 0.62, HOLE, base + 0.14, -0.05, spec=0.0)


def finish_piece(p, grime=0.22, wear=0.3):
    p.grime(grime)
    p.wear(wear)
    return p


# Harbor -------------------------------------------------------------------------

def juggernaut():
    p = Piece(5, seed=9)
    w, h, mid = p.w, p.h, P / 2
    for y0, y1 in ((h * 0.02, h * 0.18), (h * 0.82, h * 0.98)):
        cx = h * 2.2
        p.rect([cx - h * 0.4, y0, cx + h * 0.4, y1], OAK_DARK, 0.06, 0.14, radius=6, bevel=4, profile="cyl",
               texture=planks((h, w), 40, pitch=6, vertical=True))
        for x in np.linspace(cx - h * 0.32, cx + h * 0.32, 5):
            p.line([(x, y0 + 2), (x, y1 - 2)], 3)
    hull = [(h * 0.15, h * 0.22), (h * 0.5, h * 0.14), (w - h * 1.4, h * 0.14), (w - h * 0.55, h * 0.3),
            (w - h * 0.38, mid), (w - h * 0.55, h * 0.7), (w - h * 1.4, h * 0.86), (h * 0.5, h * 0.86),
            (h * 0.15, h * 0.78), (h * 0.06, mid)]
    p.poly(hull, OAK_DARK, 0.0, 0.16, bevel=10, spec=0.15, texture=planks((h, w), 41, pitch=8))
    deck = [(x + (8 if x < w / 2 else -8), y + (8 if y < mid else -8)) for x, y in hull]
    p.poly(deck, OAK, 0.16, 0.01, bevel=3, spec=0.06, texture=planks((h, w), 42, pitch=9))
    p.poly([(w - h * 0.62, h * 0.28), (w - h * 0.02, mid), (w - h * 0.62, h * 0.72), (w - h * 0.5, mid)],
           (110, 112, 120), 0.08, 0.14, bevel=6, spec=0.7)
    p.rivets([(w - h * 0.5 + k * h * 0.09, mid + s * (h * 0.16 - k * h * 0.035)) for k in range(4) for s in (-1, 1)],
             2.6, 0.2)
    for x in (h * 0.9, h * 1.7, h * 2.75, h * 3.55):
        iron_band(p, x, h * 0.15, h * 0.85, h * 0.06, 0.17, count=4)
    p.rect([h * 1.2, h * 0.17, h * 1.36, h * 0.83], CLOTH, 0.2, 0.1, radius=10, profile="cyl", spec=0.08,
           texture=0.85 + np.sin(np.mgrid[0:h, 0:w][0] / 5.0) * 0.08)
    for y in (h * 0.3, mid, h * 0.7):
        p.rect([h * 1.17, y - 3, h * 1.39, y + 3], (120, 96, 60), 0.31, 0.02, radius=2)
    p.disc(h * 1.28, mid, h * 0.08, OAK_DARK, 0.32, 0.08)
    p.rect([h * 1.85, h * 0.3, h * 2.6, h * 0.7], (78, 80, 86), 0.17, 0.12, radius=10, bevel=6, spec=0.4)
    for cx in (h * 2.05, h * 2.4):
        stack(p, cx, mid, h * 0.13, 0.29)
    for tx, facing in ((h * 3.2, 1), (h * 0.62, -1)):
        p.disc(tx, mid, h * 0.24, BRASS, 0.17, 0.05, profile="bevel", bevel=4, spec=0.8)
        bombard(p, tx - facing * h * 0.18, mid, h * 0.66, h * 0.26, 0.24, facing)
    p.rivets([(h * (0.55 + i * 0.3), h * 0.155) for i in range(12)] +
             [(h * (0.55 + i * 0.3), h * 0.845) for i in range(12)], 2.3, 0.17)
    return finish_piece(p, 0.2)


def frigate():
    p = Piece(4, seed=21)
    w, h, mid = p.w, p.h, P / 2
    hull = [(h * 0.12, h * 0.26), (h * 0.4, h * 0.16), (w - h * 1.1, h * 0.16), (w - h * 0.3, h * 0.36),
            (w - h * 0.14, mid), (w - h * 0.3, h * 0.64), (w - h * 1.1, h * 0.84), (h * 0.4, h * 0.84),
            (h * 0.12, h * 0.74)]
    for x in np.linspace(h * 0.7, w - h * 1.0, 5):
        for y, d in ((h * 0.17, -1), (h * 0.83, 1)):
            p.barrel(x - h * 0.06, x + h * 0.06, y + d * h * 0.06, h * 0.07, (52, 52, 56), 0.02, 0.06)
    p.poly(hull, (120, 74, 40), 0.0, 0.15, bevel=10, spec=0.12, texture=planks((h, w), 51, pitch=7))
    deck = [(x + (7 if x < w / 2 else -7), y + (7 if y < mid else -7)) for x, y in hull]
    p.poly(deck, (176, 140, 96), 0.15, 0.01, bevel=3, spec=0.05, texture=planks((h, w), 52, pitch=8))
    p.rect([h * 0.14, h * 0.24, h * 0.78, h * 0.76], (130, 86, 50), 0.16, 0.08, radius=8, bevel=5,
           texture=planks((h, w), 53, pitch=6))
    for k in range(3):
        p.rect([h * 0.2, h * (0.34 + k * 0.12), h * 0.26, h * (0.4 + k * 0.12)], (240, 210, 120), 0.24, 0.0, spec=0.6)
    p.barrel(w - h * 0.3, w + h * 0.1, mid, h * 0.07, OAK_DARK, 0.18, 0.04)
    for mx, span in ((h * 1.4, 0.9), (h * 2.45, 0.94)):
        top, bottom = mid - h * span / 2, mid + h * span / 2
        sail = [(mx - h * 0.1, top)] + [(mx + h * 0.42 * math.sin(math.pi * k / 12) ** 0.8,
                                          top + (bottom - top) * k / 12) for k in range(1, 12)] + [(mx - h * 0.1, bottom)]
        folds = 1.02 + np.sin(np.mgrid[0:h, 0:w][0] / 9.0) * 0.05
        p.poly(sail, (232, 220, 192), 0.24, 0.22, bevel=30, spec=0.1, texture=folds)
        p.rect([mx - h * 0.12, top, mx - h * 0.02, bottom], OAK_DARK, 0.42, 0.04, radius=4, profile="cyl")
        p.rect([mx + h * 0.06, top + h * 0.08, mx + h * 0.12, bottom - h * 0.08], CLOTH, 0.4, 0.01, radius=2,
               texture=folds)
        p.disc(mx - h * 0.07, mid, h * 0.07, OAK_DARK, 0.46, 0.06)
    pennant(p, h * 2.38, mid, h * 0.36, 0.52)
    p.rivets([(h * (0.5 + i * 0.32), h * 0.19) for i in range(8)] +
             [(h * (0.5 + i * 0.32), h * 0.81) for i in range(8)], 2.0, 0.16, color=(170, 150, 110))
    return finish_piece(p, 0.18)


def submarine():
    p = Piece(3, seed=31)
    w, h, mid = p.w, p.h, P / 2
    for y0, y1 in ((h * 0.16, h * 0.32), (h * 0.68, h * 0.84)):
        p.poly([(h * 0.25, (y0 + y1) / 2), (h * 0.45, y0), (h * 0.55, (y0 + y1) / 2)], IRON_DARK, 0.04, 0.05)
    for a in range(3):
        ang = a / 3 * math.tau + 0.3
        p.ellipse([h * 0.08 + math.cos(ang) * 10 - 7, mid + math.sin(ang) * 22 - 14, h * 0.08 + math.cos(ang) * 10 + 7,
                   mid + math.sin(ang) * 22 + 14], BRASS, 0.04, 0.05, spec=0.85)
    p.disc(h * 0.12, mid, h * 0.08, BRASS, 0.08, 0.06, spec=0.85)
    p.rect([h * 0.18, h * 0.24, w - h * 0.08, h * 0.76], (64, 96, 100), 0.04, 0.26, radius=h * 0.26, profile="cyl",
           spec=0.5)
    for x in np.linspace(h * 0.45, w - h * 0.45, 5):
        p.line([(x, h * 0.26), (x, h * 0.74)], 3, darken=0.7)
        p.rivets([(x + 5, y) for y in np.linspace(h * 0.33, h * 0.67, 4)], 2.0, 0.3)
    p.rect([w - h * 0.42, h * 0.3, w - h * 0.08, h * 0.7], BRASS, 0.06, 0.24, radius=h * 0.2, profile="cyl",
           spec=0.85)
    p.disc(w - h * 0.22, mid, h * 0.1, (110, 180, 200), 0.26, 0.04, spec=0.9)
    p.rect([h * 1.2, h * 0.32, h * 1.8, h * 0.68], (80, 120, 122), 0.28, 0.12, radius=h * 0.18, profile="cyl",
           spec=0.55)
    for x in (h * 1.35, h * 1.65):
        p.disc(x, mid, h * 0.07, BRASS, 0.4, 0.04, spec=0.85)
        p.disc(x, mid, h * 0.045, (120, 200, 220), 0.44, 0.01, spec=0.95)
    p.disc(h * 1.5, h * 0.42, h * 0.035, IRON_DARK, 0.42, 0.06)
    return finish_piece(p, 0.2)


def zeppelin():
    p = Piece(3, seed=41)
    w, h, mid = p.w, p.h, P / 2
    for y, d in ((h * 0.16, -1), (h * 0.84, 1)):
        p.poly([(h * 0.1, y), (h * 0.5, mid + d * h * 0.18), (h * 0.62, mid + d * h * 0.18), (h * 0.3, y)],
               (120, 90, 150), 0.1, 0.05, bevel=4)
    for y in (h * 0.2, h * 0.8):
        p.barrel(h * 0.62, h * 0.9, y, h * 0.06, IRON_DARK, 0.14, 0.04)
        p.ellipse([h * 0.55, y - h * 0.16, h * 0.62, y + h * 0.16], (200, 200, 200), 0.18, 0.02, spec=0.4)
    stripes = 0.92 + 0.08 * np.sign(np.sin(np.mgrid[0:h, 0:w][1] / 22.0))
    p.ellipse([h * 0.3, h * 0.12, w - h * 0.05, h * 0.88], CANVAS, 0.12, 0.34, spec=0.2, texture=stripes)
    for x in np.linspace(h * 0.6, w - h * 0.4, 6):
        p.line([(x, h * 0.16), (x + 4, h * 0.84)], 2, darken=0.8)
    p.line([(h * 0.35, mid), (w - h * 0.1, mid)], 3, darken=0.75)
    p.rect([h * 0.9, h * 0.42, w - h * 0.7, h * 0.58], CLOTH, 0.44, 0.02, radius=6, spec=0.1)
    for x in np.linspace(h * 0.5, w - h * 0.25, 7):
        for y in (h * 0.22, h * 0.78):
            p.rivets([(x, y)], 2.0, 0.36, color=(150, 120, 90))
    return finish_piece(p, 0.16)


def gyrocopter():
    p = Piece(2, seed=51)
    w, h, mid = p.w, p.h, P / 2
    p.rect([h * 0.08, mid - h * 0.04, h * 0.7, mid + h * 0.04], IRON_DARK, 0.06, 0.04, radius=4)
    p.poly([(h * 0.06, mid - h * 0.16), (h * 0.2, mid), (h * 0.06, mid + h * 0.16)], BRASS, 0.08, 0.04, spec=0.8)
    p.rect([h * 0.55, h * 0.3, w - h * 0.25, h * 0.7], BRASS, 0.06, 0.22, radius=h * 0.2, profile="cyl", spec=0.8)
    p.ellipse([w - h * 0.62, h * 0.36, w - h * 0.32, h * 0.64], (120, 190, 215), 0.2, 0.08, spec=0.95)
    p.disc(h * 0.95, mid, h * 0.1, OAK_DARK, 0.28, 0.04)
    p.disc(w - h * 0.2, mid, h * 0.08, IRON_DARK, 0.1, 0.06)
    for k in range(3):
        a = k / 3 * math.tau + 0.4
        p.poly([(w - h * 0.2, mid), (w - h * 0.2 + math.cos(a - 0.25) * h * 0.18, mid + math.sin(a - 0.25) * h * 0.18),
                (w - h * 0.2 + math.cos(a + 0.25) * h * 0.18, mid + math.sin(a + 0.25) * h * 0.18)], (150, 150, 156),
               0.12, 0.02)
    rc = (h * 1.05, mid)
    blur = Image.new("L", (w, h), 0)
    ImageDraw.Draw(blur).ellipse([rc[0] - h * 0.48, mid - h * 0.48, rc[0] + h * 0.48, mid + h * 0.48],
                                 outline=110, width=10)
    ring = np.array(blur.filter(ImageFilter.GaussianBlur(3)), float) / 255
    sel = ring > 0.05
    p.albedo[sel] = p.albedo[sel] * (1 - ring[sel, None]) + np.array((210, 210, 215)) * ring[sel, None]
    p.alpha = np.maximum(p.alpha, ring * 0.7)
    for a in (0.35, 0.35 + math.pi / 2):
        dx, dy = math.cos(a) * h * 0.47, math.sin(a) * h * 0.47
        p.add(p.mask(lambda d: d.line([(rc[0] - dx, rc[1] - dy), (rc[0] + dx, rc[1] + dy)], fill=255, width=9)),
              (70, 66, 62), 0.36, 0.03, bevel=2, spec=0.4)
    p.disc(rc[0], rc[1], h * 0.07, BRASS, 0.4, 0.05, spec=0.9)
    return finish_piece(p, 0.14, 0.25)


# Siege --------------------------------------------------------------------------

def demolisher():
    p = Piece(5, seed=61)
    w, h, mid = p.w, p.h, P / 2
    for cx in (h * 0.6, h * 1.6, h * 3.0, h * 4.1):
        for cy in (h * 0.2, h * 0.8):
            wheel(p, cx, cy, h * 0.2, 0.0)
    p.rect([h * 0.25, h * 0.26, w - h * 0.55, h * 0.74], OAK, 0.1, 0.1, radius=8, bevel=7, spec=0.1,
           texture=planks((h, w), 62, pitch=11))
    for x in (h * 0.5, h * 1.3, h * 2.3, h * 3.4, w - h * 0.75):
        iron_band(p, x, h * 0.26, h * 0.74, h * 0.07, 0.2)
    p.poly([(w - h * 0.6, h * 0.16), (w - h * 0.25, h * 0.3), (w - h * 0.25, h * 0.7), (w - h * 0.6, h * 0.84)],
           (90, 92, 98), 0.1, 0.14, bevel=6, spec=0.6)
    for k in range(4):
        spike(p, w - h * 0.27, h * (0.34 + k * 0.11), 1, 0, h * 0.07, 0.24)
    p.rect([h * 0.35, h * 0.28, h * 1.1, h * 0.72], (86, 86, 92), 0.2, 0.16, radius=6, bevel=6, spec=0.35)
    p.rivets([(x, y) for x in (h * 0.45, h * 1.0) for y in (h * 0.34, h * 0.66)], 3, 0.36)
    for y in (h * 0.3, h * 0.7):
        p.barrel(h * 1.25, h * 1.75, y, h * 0.16, OAK_DARK, 0.2, 0.12, spec=0.1)
        p.line([(h * 1.35, y - h * 0.08), (h * 1.35, y + h * 0.08)], 3, darken=0.6)
        p.line([(h * 1.65, y - h * 0.08), (h * 1.65, y + h * 0.08)], 3, darken=0.6)
    p.rect([h * 1.4, mid - h * 0.07, w - h * 1.15, mid + h * 0.07], (150, 110, 64), 0.3, 0.1, radius=8,
           profile="cyl", spec=0.15, texture=planks((h, w), 63, pitch=40))
    for x in (h * 2.2, h * 3.0):
        p.rect([x - 4, mid - h * 0.08, x + 4, mid + h * 0.08], IRON, 0.4, 0.03, radius=2, spec=0.5)
    cup = w - h * 1.0
    p.disc(cup, mid, h * 0.24, OAK_DARK, 0.3, 0.12, spec=0.1)
    p.disc(cup, mid, h * 0.18, (150, 140, 128), 0.42, 0.14, spec=0.15,
           texture=fbm((h, w), 64, scales=(4, 2), weights=(0.6, 0.4)) * 0.35 + 0.75)
    pennant(p, h * 0.3, h * 0.24, h * 0.42, 0.2)
    return finish_piece(p, 0.24)


def siegewagon():
    p = Piece(4, seed=12)
    w, h, mid = p.w, p.h, P / 2
    for cx in (h * 0.7, h * 1.75, h * 2.65):
        for cy in (h * 0.2, h * 0.8):
            wheel(p, cx, cy, h * 0.2, 0.0)
    roller = w - h * 0.42
    p.rect([roller - h * 0.17, h * 0.1, roller + h * 0.17, h * 0.9], (74, 74, 80), 0.04, 0.2, radius=14,
           profile="cyl", spec=0.5)
    for k in range(6):
        y = h * (0.16 + k * 0.136)
        spike(p, roller + h * 0.14, y, 1, 0, h * 0.09, 0.2)
        p.line([(roller - h * 0.15, y), (roller + h * 0.15, y)], 3, darken=0.6)
    body = [(h * 0.2, h * 0.25), (w - h * 0.68, h * 0.25), (w - h * 0.56, h * 0.32), (w - h * 0.56, h * 0.68),
            (w - h * 0.68, h * 0.75), (h * 0.2, h * 0.75), (h * 0.1, h * 0.68), (h * 0.1, h * 0.32)]
    p.poly(body, OAK, 0.1, 0.1, bevel=7, spec=0.1, texture=planks((h, w), 14, pitch=11))
    for x in (h * 0.45, h * 1.25, h * 2.1, w - h * 0.75):
        iron_band(p, x, h * 0.25, h * 0.75, h * 0.08, 0.2)
    p.disc(h * 0.55, mid, h * 0.3, (120, 84, 54), 0.2, 0.18, spec=0.35)
    p.disc(h * 0.55, mid, h * 0.23, (150, 110, 66), 0.36, 0.03, spec=0.5)
    stack(p, h * 0.55, mid, h * 0.11, 0.4)
    for y in (h * 0.33, h * 0.67):
        p.barrel(h * 0.8, h * 1.5, y, h * 0.06, BRASS, 0.24, 0.04, spec=0.8)
    turntable(p, h * 1.75, mid, h * 0.3, 0.22)
    bombard(p, h * 1.47, mid, h * 1.0, h * 0.34, 0.32)
    pennant(p, h * 0.17, h * 0.17, h * 0.45, 0.3)
    return finish_piece(p, 0.24, 0.32)


def catapult():
    p = Piece(3, seed=71)
    w, h, mid = p.w, p.h, P / 2
    for cx in (h * 0.55, w - h * 0.55):
        for cy in (h * 0.2, h * 0.8):
            wheel(p, cx, cy, h * 0.2, 0.0)
    for y in (h * 0.3, h * 0.7):
        p.rect([h * 0.15, y - h * 0.07, w - h * 0.15, y + h * 0.07], OAK, 0.1, 0.1, radius=5, bevel=5,
               texture=planks((h, w), 72, pitch=50))
    for x in (h * 0.3, w - h * 0.3):
        p.rect([x - h * 0.07, h * 0.24, x + h * 0.07, h * 0.76], OAK, 0.12, 0.1, radius=5, bevel=5,
               texture=planks((h, w), 73, pitch=50, vertical=True))
    p.barrel(h * 0.95, h * 1.25, mid, h * 0.5, OAK_DARK, 0.16, 0.1, spec=0.1)
    for y in (h * 0.32, mid, h * 0.68):
        p.line([(h * 0.95, y), (h * 1.25, y)], 3, darken=1.4, dip=-0.01)
    p.rect([h * 1.05, mid - h * 0.06, w - h * 0.62, mid + h * 0.06], (156, 116, 68), 0.28, 0.1, radius=7,
           profile="cyl", texture=planks((h, w), 74, pitch=40))
    for x in (h * 1.5, h * 1.95):
        p.rect([x - 3, mid - h * 0.07, x + 3, mid + h * 0.07], IRON, 0.38, 0.03, radius=2, spec=0.5)
    cup = w - h * 0.55
    p.disc(cup, mid, h * 0.2, OAK_DARK, 0.28, 0.1)
    p.disc(cup, mid, h * 0.14, (146, 136, 124), 0.38, 0.14, spec=0.15,
           texture=fbm((h, w), 75, scales=(4, 2), weights=(0.6, 0.4)) * 0.35 + 0.75)
    p.rivets([(x, y) for x in (h * 0.3, w - h * 0.3) for y in (h * 0.3, h * 0.7)], 3, 0.24)
    return finish_piece(p, 0.22)


def shredder():
    p = Piece(3, seed=81)
    w, h, mid = p.w, p.h, P / 2
    for y in (h * 0.22, h * 0.78):
        p.rect([h * 0.2, y - h * 0.1, h * 1.2, y + h * 0.1], (66, 64, 62), 0.0, 0.12, radius=10, profile="cyl",
               spec=0.4)
        for x in np.linspace(h * 0.3, h * 1.1, 6):
            p.line([(x, y - h * 0.09), (x, y + h * 0.09)], 3, darken=0.55)
    for y in (h * 0.2, h * 0.8):
        p.barrel(h * 1.6, w - h * 0.6, y, h * 0.09, IRON, 0.18, 0.06)
        cx, r = w - h * 0.38, h * 0.2
        teeth = [(cx + math.cos(a + (0.2 if k % 2 else 0)) * r * (1.25 if k % 2 else 1),
                  y + math.sin(a + (0.2 if k % 2 else 0)) * r * (1.25 if k % 2 else 1))
                 for k, a in enumerate(np.linspace(0, math.tau, 24, endpoint=False))]
        p.poly(teeth, (188, 188, 194), 0.22, 0.04, bevel=3, spec=0.85)
        p.disc(cx, y, r * 0.35, BRASS, 0.26, 0.06, spec=0.85)
        p.line([(cx - r * 0.8, y), (cx + r * 0.8, y)], 2, darken=0.8)
    p.rect([h * 0.45, h * 0.24, h * 1.85, h * 0.76], BRASS, 0.12, 0.2, radius=16, bevel=10, spec=0.6,
           texture=fbm((h, w), 82, scales=(10, 3), weights=(0.7, 0.3)) * 0.3 + 0.82)
    p.rect([h * 0.6, h * 0.34, h * 1.05, h * 0.66], OAK_DARK, 0.32, 0.03, radius=6, bevel=4)
    p.disc(h * 0.82, mid, h * 0.1, (90, 60, 40), 0.36, 0.06)
    p.rect([h * 1.2, h * 0.36, h * 1.75, h * 0.64], (110, 180, 200), 0.3, 0.06, radius=10, profile="cyl", spec=0.95)
    stack(p, h * 0.5, h * 0.3, h * 0.08, 0.32)
    p.rivets([(x, y) for x in np.linspace(h * 0.55, h * 1.75, 6) for y in (h * 0.28, h * 0.72)], 2.2, 0.32)
    return finish_piece(p, 0.22)


def rocketcart():
    p = Piece(2, seed=91)
    w, h, mid = p.w, p.h, P / 2
    for cx in (h * 0.45, w - h * 0.5):
        for cy in (h * 0.2, h * 0.8):
            wheel(p, cx, cy, h * 0.19, 0.0)
    p.rect([h * 0.12, h * 0.27, w - h * 0.2, h * 0.73], OAK, 0.08, 0.1, radius=6, bevel=6,
           texture=planks((h, w), 92, pitch=10))
    for x in (h * 0.35, w - h * 0.5):
        iron_band(p, x, h * 0.27, h * 0.73, h * 0.07, 0.18)
    for y, d in ((mid - h * 0.2, -1), (mid + h * 0.2, 1)):
        p.poly([(h * 0.25, mid + d * h * 0.06), (h * 0.08, y + d * h * 0.06), (h * 0.45, mid + d * h * 0.06)],
               CLOTH, 0.3, 0.04, bevel=3)
    p.rect([h * 0.25, mid - h * 0.15, w - h * 0.35, mid + h * 0.15], (200, 196, 186), 0.26, 0.18, radius=16,
           profile="cyl", spec=0.55)
    for x in (h * 0.6, h * 1.1):
        p.rect([x - 4, mid - h * 0.155, x + 4, mid + h * 0.155], BRASS, 0.42, 0.03, radius=3, profile="cyl",
               spec=0.85)
    p.poly([(w - h * 0.36, mid - h * 0.15), (w - h * 0.05, mid), (w - h * 0.36, mid + h * 0.15)], CLOTH, 0.3, 0.14,
           bevel=10, spec=0.3)
    p.line([(w - h * 0.3, mid), (w - h * 0.12, mid)], 2, darken=1.3, dip=-0.01)
    return finish_piece(p, 0.18)


PIECES = {"juggernaut": juggernaut, "frigate": frigate, "submarine": submarine, "zeppelin": zeppelin,
          "gyrocopter": gyrocopter, "demolisher": demolisher, "siegewagon": siegewagon, "catapult": catapult,
          "shredder": shredder, "rocketcart": rocketcart}


def burnt_and_broken(image, seed):
    """The rendered piece charred grey, cracked across the middle, the halves twisted apart, with debris."""
    w, h = image.size
    rng = np.random.default_rng(seed)
    a = np.array(image).astype(float)
    lum = a[..., 0] * 0.3 + a[..., 1] * 0.59 + a[..., 2] * 0.11
    grey = lum * 0.55 + 14
    blobs = fbm((h, w), seed, scales=(h // 5, h // 14), weights=(0.7, 0.3))
    grey = grey * (1 - np.clip(blobs - 0.45, 0, 1) * 0.9)
    for i, tint in enumerate((1.0, 0.94, 0.86)):
        a[..., i] = grey * tint
    burnt = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA")
    cut = w * (0.5 + rng.uniform(-0.08, 0.08))
    gap = h * 0.06
    crack = [(cut - gap, 0)] + [(cut + rng.uniform(-1, 1) * h * 0.18, h * i / 6) for i in range(1, 6)] + \
            [(cut + gap, h)]
    left = Image.new("L", (w, h), 0)
    ImageDraw.Draw(left).polygon([(0, 0)] + [(x - gap, y) for x, y in crack] + [(0, h)], fill=255)
    right = Image.new("L", (w, h), 0)
    ImageDraw.Draw(right).polygon([(x + gap, y) for x, y in crack] + [(w, h), (w, 0)], fill=255)
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    for mask, angle, drop in ((left, rng.uniform(1.5, 3), -h * 0.02), (right, -rng.uniform(3, 5), h * 0.04)):
        half = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        half.paste(burnt, (0, 0), mask)
        out.alpha_composite(half.rotate(angle, resample=Image.BICUBIC, center=(cut, h / 2), translate=(0, drop)))
    d = ImageDraw.Draw(out)
    for _ in range(9):
        x, y = cut + rng.normal(0, 0.45) * h, h / 2 + rng.normal(0, 0.25) * h
        r = h * rng.uniform(0.025, 0.06)
        d.polygon([(x + math.cos(t) * r * rng.uniform(0.6, 1.3), y + math.sin(t) * r * rng.uniform(0.6, 1.3))
                   for t in np.linspace(0, math.tau, 6, endpoint=False)], fill=(48, 44, 40, 255))
    return out


def outlined(image, dark=0.75, rim=0.35):
    """A thin dark outline all round, and a faint light rim on the edges facing the light."""
    a = np.array(image).astype(float)
    alpha = a[..., 3] / 255
    solid = alpha > 0.5
    inside = distance_transform_edt(solid)
    outside = distance_transform_edt(~solid)
    ring = np.clip(1 - np.abs(outside - 2.5) / 2.5, 0, 1) * (outside > 0)
    gy, gx = np.gradient(gaussian_filter(alpha, 2))
    facing = np.clip((gx * 0.6 + gy * 0.7) * 12, 0, 1)
    edge = np.clip(1 - inside / 4, 0, 1) * solid
    a[..., :3] += (edge * facing * rim * 255)[..., None]
    out_alpha = np.maximum(alpha, ring * dark)
    rgb = a[..., :3] * alpha[..., None] + np.array((16, 10, 6)) * ((out_alpha - alpha)[..., None])
    rgb = rgb / np.maximum(out_alpha, 1e-3)[..., None]
    return Image.fromarray(np.dstack([np.clip(rgb, 0, 255), out_alpha * 255]).astype(np.uint8), "RGBA")


def board_piece(image, length, cell, outline=True, shadow=0.7):
    """Scale a drawn piece to the board, with a soft shadow down and right, on a power-of-two canvas."""
    if outline:
        image = outlined(image)
    small = image.resize((int(length * cell * 0.94), int(cell * 0.94)), Image.LANCZOS)
    canvas = Image.new("RGBA", (cell * 8, cell), (0, 0, 0, 0))
    strength = shadow
    shadow = Image.new("RGBA", small.size, (6, 3, 2, 0))
    shadow.putalpha(small.getchannel("A").filter(ImageFilter.GaussianBlur(cell * 0.04)).point(
        lambda v: int(v * strength)))
    ox, oy = int(length * cell * 0.03), int(cell * 0.03)
    canvas.alpha_composite(shadow, (ox + int(cell * 0.03), oy + int(cell * 0.045)))
    canvas.alpha_composite(small, (ox, oy))
    return canvas


# Grounds ------------------------------------------------------------------------

def vignette(arr, amount):
    h, w = arr.shape[:2]
    ys, xs = np.mgrid[0:h, 0:w].astype(float)
    r = np.sqrt(((xs - w / 2) / (w / 2)) ** 2 + ((ys - h / 2) / (h / 2)) ** 2)
    return arr * (1 - np.clip(r - 0.75, 0, 1) * amount)[..., None]


MEADOW = [(0, (98, 98, 62)), (0.4, (122, 120, 76)), (0.7, (142, 138, 88)), (1, (160, 154, 102))]
MEADOW_GRASS = ((176, 168, 96), (150, 150, 80), (196, 184, 112))


def siege_ground(size=512, seed=11, palette=MEADOW, logs=2, pines=3, scorch_amount=0.45, grass=700, stumps=14,
                 grass_colors=MEADOW_GRASS, relief=6):
    """A dry meadow over dirt, kept calm so the pieces stand out: stumps, a couple of fallen logs,
    burnt pines at the edges, cart ruts and faint scorch."""
    rng = np.random.default_rng(seed)
    big = fbm((size, size), seed, scales=(80, 30, 10, 3))
    fine = fbm((size, size), seed + 1, scales=(6, 2, 1), weights=(0.5, 0.3, 0.2))
    albedo = ramp(big * 0.75 + fine * 0.25, palette)
    height = big * 0.6 + fine * 0.4
    image = Image.fromarray(albedo.astype(np.uint8))
    hmap = Image.fromarray((height * 255).astype(np.uint8), "L")
    dh = ImageDraw.Draw(hmap)
    scorch = Image.new("L", (size, size), 0)
    ds = ImageDraw.Draw(scorch)
    for _ in range(6):
        x, y, r = rng.uniform(0, size), rng.uniform(0, size), rng.uniform(40, 90)
        ds.ellipse([x - r, y - r * 0.8, x + r, y + r * 0.8], fill=150)
    scorch = np.array(scorch.filter(ImageFilter.GaussianBlur(30)), float) / 255 * (0.6 + fine * 0.6)
    arr = np.array(image, float)
    arr = arr * (1 - scorch[..., None] * scorch_amount) + np.array((60, 56, 52)) * scorch[..., None] * 0.3
    image = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(image)
    for k in range(3):
        y0 = rng.uniform(size * 0.15, size * 0.85)
        pts = [(x, y0 + math.sin(x / 80 + k) * 18) for x in range(-10, size + 10, 6)]
        for off in (-10, 10):
            dh.line([(x, y + off) for x, y in pts], fill=40, width=6)
            d.line([(x, y + off) for x, y in pts], fill=(84, 48, 32), width=5)
    for _ in range(stumps):
        x, y, r = rng.uniform(10, size - 10), rng.uniform(10, size - 10), rng.uniform(6, 12)
        dh.ellipse([x - r, y - r, x + r, y + r], fill=255)
        d.ellipse([x - r, y - r, x + r, y + r], fill=(70, 46, 30))
        d.ellipse([x - r * 0.78, y - r * 0.78, x + r * 0.78, y + r * 0.78], fill=(196, 156, 104))
        for ring in (0.55, 0.35):
            d.ellipse([x - r * ring, y - r * ring, x + r * ring, y + r * ring], outline=(160, 120, 78), width=1)
    for _ in range(logs):
        x, y = rng.uniform(30, size - 30), rng.uniform(30, size - 30)
        a, length = rng.uniform(0, math.pi), rng.uniform(70, 130)
        dx, dy = math.cos(a) * length / 2, math.sin(a) * length / 2
        dh.line([(x - dx, y - dy), (x + dx, y + dy)], fill=230, width=13)
        d.line([(x - dx, y - dy), (x + dx, y + dy)], fill=(54, 40, 32), width=12)
        d.line([(x - dx, y - dy - 2), (x + dx, y + dy - 2)], fill=(80, 60, 44), width=4)
    for _ in range(70):
        x, y, r = rng.uniform(0, size), rng.uniform(0, size), rng.uniform(2, 5)
        dh.ellipse([x - r, y - r, x + r, y + r], fill=200)
        d.ellipse([x - r, y - r, x + r, y + r], fill=(128, 120, 112))
    for _ in range(grass):
        cx, cy = rng.uniform(0, size), rng.uniform(0, size)
        if scorch[int(cy) % size, int(cx) % size] > 0.25:
            continue
        for _ in range(rng.integers(4, 9)):
            a, length = rng.uniform(-2.4, -0.7), rng.uniform(5, 11)
            col = grass_colors[rng.integers(0, len(grass_colors))]
            d.line([(cx, cy), (cx + math.cos(a) * length, cy + math.sin(a) * length)], fill=col, width=1)
    # Burnt pine trunks lying in from the edges.
    for _ in range(pines):
        side = rng.integers(0, 4)
        t = rng.uniform(0.1, 0.9) * size
        x, y = [(t, -10), (size + 10, t), (t, size + 10), (-10, t)][side]
        a = [math.pi / 2, math.pi, -math.pi / 2, 0][side] + rng.uniform(-0.5, 0.5)
        length = rng.uniform(90, 150) * (0.5 if pines < 5 else 1)
        ex, ey = x + math.cos(a) * length, y + math.sin(a) * length
        dh.line([(x, y), (ex, ey)], fill=255, width=18)
        d.line([(x, y), (ex, ey)], fill=(30, 24, 22), width=17)
        d.line([(x, y - 3), (ex, ey - 3)], fill=(58, 46, 40), width=5)
        for k in range(5):
            f = (k + 1) / 6
            bx, by = x + (ex - x) * f, y + (ey - y) * f
            for s in (-1, 1):
                ba = a + s * rng.uniform(0.6, 1.1)
                d.line([(bx, by), (bx + math.cos(ba) * 22, by + math.sin(ba) * 22)], fill=(36, 28, 24), width=3)
    albedo = np.array(image, float)
    height = np.array(hmap.filter(ImageFilter.GaussianBlur(1.2)), float) / 255
    out = lit(albedo, height, relief, (0.55, 0.52, 0.6), (0.62, 0.55, 0.42))
    return Image.fromarray(np.clip(vignette(out, 0.5), 0, 255).astype(np.uint8), "RGB")


def harbor_ground(size=512, seed=21):
    big = fbm((size, size), seed, scales=(80, 30, 10, 3))
    wave = fbm((size, size), seed + 1, scales=(10, 4, 2), weights=(0.5, 0.3, 0.2))
    ys, xs = np.mgrid[0:size, 0:size].astype(float)
    warp = fbm((size, size), seed + 2, scales=(30,), weights=(1,))
    caustic = np.abs(np.sin((xs + warp * 90) / 11) * np.sin((ys + warp * 70) / 13))
    caustic = np.clip(1 - caustic * 6, 0, 1)
    albedo = ramp(big, [(0, (12, 40, 70)), (0.5, (22, 72, 108)), (1, (40, 112, 146))])
    out = lit(albedo, wave, 5, (0.7, 0.75, 0.8), (0.35, 0.38, 0.4), spec=0.45, power=60)
    out += caustic[..., None] * np.array((90, 140, 140)) * 0.22
    return Image.fromarray(np.clip(vignette(out, 0.45), 0, 255).astype(np.uint8), "RGB")


# Marks --------------------------------------------------------------------------

def disc_coords(n, squash=1.0):
    ys, xs = np.mgrid[0:n, 0:n].astype(float)
    return np.sqrt((xs - n / 2) ** 2 + ((ys - n / 2) * squash) ** 2) / (n / 2)


def crater(size=64):
    n = size * 2
    r = disc_coords(n, 1.08)
    height = np.where(r < 0.55, -(1 - (r / 0.55) ** 2), np.exp(-((r - 0.62) / 0.1) ** 2) * 0.5)
    height = height + fbm((n, n), 9, scales=(3, 1), weights=(0.6, 0.4)) * 0.15
    albedo = ramp(np.clip(1 - r, 0, 1), [(0, (110, 64, 40)), (0.4, (70, 40, 26)), (1, (36, 20, 14))])
    out = lit(albedo, height, 30, (0.5, 0.48, 0.5), (0.7, 0.62, 0.5))
    alpha = np.clip((0.82 - r) * 5, 0, 1) * 255
    img = Image.fromarray(np.dstack([out, alpha]).astype(np.uint8), "RGBA")
    d = ImageDraw.Draw(img)
    rng = np.random.default_rng(4)
    for _ in range(14):
        a, rr = rng.uniform(0, math.tau), rng.uniform(0.62, 0.9) * n / 2
        x, y, s = n / 2 + math.cos(a) * rr, n / 2 + math.sin(a) * rr, rng.uniform(1.5, 3.5)
        d.ellipse([x - s, y - s, x + s, y + s], fill=(96, 58, 38, 230))
    return img.resize((size, size), Image.LANCZOS)


def splash(size=64):
    n = size * 2
    img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    c = n / 2
    for rad, alpha, w in ((0.78, 70, 3), (0.6, 140, 4), (0.4, 200, 5)):
        d.ellipse([c - rad * c, c - rad * c * 0.9, c + rad * c, c + rad * c * 0.9], outline=(220, 240, 250, alpha),
                  width=w)
    rng = np.random.default_rng(3)
    for _ in range(16):
        a, rr = rng.uniform(0, math.tau), rng.uniform(0.05, 0.3) * c
        x, y, s = c + math.cos(a) * rr, c + math.sin(a) * rr, rng.uniform(1.5, 4)
        d.ellipse([x - s, y - s, x + s, y + s], fill=(240, 250, 255, 230))
    return img.filter(ImageFilter.GaussianBlur(0.8)).resize((size, size), Image.LANCZOS)


def fire(size=64):
    n = size * 2
    ys, xs = np.mgrid[0:n, 0:n].astype(float)
    r = disc_coords(n)
    flick = fbm((n, n), 5, scales=(4, 2), weights=(0.6, 0.4))
    t = np.clip(1 - r * (1.1 + flick * 0.6), 0, 1)
    col = ramp(t, [(0, (120, 20, 8)), (0.3, (220, 70, 16)), (0.6, (255, 150, 40)), (0.9, (255, 238, 170)),
                   (1, (255, 255, 230))])
    alpha = np.maximum(np.clip(t * 2.2, 0, 1) * 255, np.clip(1 - r, 0, 1) ** 2 * 120)
    return Image.fromarray(np.dstack([col, alpha]).astype(np.uint8), "RGBA").resize((size, size), Image.LANCZOS)


FLAME_FRAMES = 16


def loop_noise(seed, n, blur):
    f = gaussian_filter(np.random.default_rng(seed).random((n, n)), blur, mode="wrap")
    return (f - f.min()) / (f.max() - f.min())


def flame_frames(size=64, seed=1):
    """Ragged flames that loop: noise scrolled up through a tapering column, with embers and a little smoke."""
    n = size * 2
    a, b, c = loop_noise(seed, n, 6), loop_noise(seed + 1, n, 3), loop_noise(seed + 2, n, 1.5)
    ys, xs = np.mgrid[0:n, 0:n].astype(float)
    rng = np.random.default_rng(seed + 9)
    embers = [(rng.uniform(0.25, 0.75) * n, rng.uniform(0, 1), rng.uniform(1.2, 2.2)) for _ in range(7)]
    frames = []
    for f in range(FLAME_FRAMES):
        t = f / FLAME_FRAMES
        na, nb, nc = (np.roll(a, int(t * n), axis=0), np.roll(b, int(t * n * 2), axis=0),
                      np.roll(c, int(t * n * 3), axis=0))
        side = np.roll(a, int(t * n), axis=1)
        height = (n - ys) / n
        across = np.abs(xs + (side - 0.5) * 26 * height - n / 2) / n
        base = np.clip(1 - across / (0.42 - height * 0.18), 0, 1)
        fuel = na * 0.55 + nb * 0.3 + nc * 0.15
        heat = base * (fuel * 1.5 - height * 0.95) + np.clip(0.25 - height, 0, 1) * base * 0.8
        heat = np.clip(heat * 1.9, 0, 1)
        color = ramp(heat, [(0, (80, 10, 4)), (0.2, (180, 38, 8)), (0.45, (238, 100, 18)), (0.7, (255, 176, 52)),
                            (0.9, (255, 232, 150)), (1, (255, 250, 220))])
        alpha = np.clip(heat * 3 - 0.2, 0, 1)
        smoke = np.clip((nb - 0.45) * 2.2, 0, 1) * np.clip(height - 0.45, 0, 0.5) * base * 0.9
        out_a = np.clip(alpha + smoke * 0.8, 0, 1)
        rgb = (color * alpha[..., None] + np.array((50, 46, 44)) * (smoke * (1 - alpha))[..., None]) / \
            np.maximum(out_a, 1e-3)[..., None]
        img = Image.fromarray(np.dstack([np.clip(rgb, 0, 255), out_a * 255]).astype(np.uint8), "RGBA")
        d = ImageDraw.Draw(img)
        for x, phase, r in embers:
            y = n * (1 - ((t + phase) % 1))
            ex = x + (side[int(y) % n, int(x)] - 0.5) * 20
            d.ellipse([ex - r, y - r, ex + r, y + r], fill=(255, 200, 90, int(255 * y / n)))
        frames.append(img.resize((size, size), Image.LANCZOS))
    return frames


def flame_sheet(size=64):
    frames = flame_frames(size)
    sheet = Image.new("RGBA", (size * 4, size * 4), (0, 0, 0, 0))
    for i, frame in enumerate(frames):
        sheet.alpha_composite(frame, ((i % 4) * size, (i // 4) * size))
    return sheet
