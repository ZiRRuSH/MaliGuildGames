"""Card backs, one design per deck, each drawn once in full colour at four times size.

Every back reads the same either way up: its pattern, frame and small marks turn
with the card, and only the picture in the middle stays upright.
"""
import math

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import binary_erosion, distance_transform_edt, gaussian_filter

import make_cards as mc
import shading

s = mc.SS
W, H = mc.CW * s, mc.CH * s
cx, cy = W / 2, H / 2
Y, X = np.mgrid[0:H, 0:W].astype(np.float32)
DX, DY = X - cx, Y - cy
R = np.hypot(DX, DY)
ANG = np.arctan2(DY, DX)
P = s


def mask(fn):
    m = Image.new("L", (W, H), 0)
    fn(ImageDraw.Draw(m))
    return np.array(m, np.float32) / 255


def over(img, col, a):
    a = np.clip(a, 0, 1)[..., None]
    return img * (1 - a) + np.asarray(col, np.float32) * a


def screen(img, col, a):
    c = np.asarray(col, np.float32) / 255
    return 255 - (255 - img) * (1 - c * np.clip(a, 0, 1)[..., None])


def blur(m, px):
    return gaussian_filter(m, px * P)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def lit(img, m, col, strength=6, gloss=0.35, scale=0.05):
    lw = np.array(mc.lit_white(Image.fromarray((np.clip(m, 0, 1) * 255).astype(np.uint8)), strength, gloss, scale),
                  np.float32)
    rgb = lw[..., :3] / 235 * np.asarray(col, np.float32)
    a = (lw[..., 3] / 255)[..., None]
    return np.clip(img * (1 - a) + rgb * a, 0, 255)


def sym(n):
    return 0.5 * (n + n[::-1, ::-1])


def ring(r, w):
    return np.clip(1 - np.abs(R - r * P) / (w * P / 2), 0, 1)


def rrect(inset, radius, width=None):
    return mask(lambda d: d.rounded_rectangle([inset * P, inset * P, W - 1 - inset * P, H - 1 - inset * P],
                                              radius=radius * P, fill=None if width else 255,
                                              outline=255 if width else None,
                                              width=int(width * P) if width else 1))


def cap(img, x, y, size, points, bells, flip=False, strength=1.0):
    px = int(size * P / 0.88)
    layers = mc.jester_layers(px)
    cols = [points[0], points[1], points[2], bells]
    for lay, col in zip(layers, cols):
        a = np.array(lay, np.float32)
        if flip:
            a = a[::-1, ::-1]
        ox, oy = int(x * P - px / 2), int(y * P - px * (0.53 if flip else 0.47))
        sub = img[oy:oy + px, ox:ox + px]
        rgb = a[..., :3] / 235 * np.asarray(col, np.float32)
        al = (a[..., 3] / 255 * strength)[..., None]
        img[oy:oy + px, ox:ox + px] = sub * (1 - al) + rgb * al
    return img


def house(img, points, bells, plate, rim, y):
    # The jester's cap at the top, and upside down at the bottom, each on a small plate.
    for flip in (False, True):
        yy = (mc.CH - y if flip else y) * P
        d = np.hypot(X - cx, Y - yy)
        img = over(img, plate, np.clip(1 - (d - 8.5 * P) / (0.6 * P), 0, 1))
        img = over(img, rim, np.clip(1 - np.abs(d - 8.5 * P) / (0.6 * P), 0, 1))
        img = cap(img, cx / P, yy / P, 11, points, bells, flip)
    return img


def finish(img, edge=None, edge_w=1.0):
    m = np.array(mc.card_mask(s), np.float32) / 255
    if edge is not None:
        inner = binary_erosion(m > 0.5, iterations=int(edge_w * P)).astype(np.float32)
        img = over(img, edge, np.clip(m - gaussian_filter(inner, 1.0), 0, 1))
    out = np.dstack([np.clip(img, 0, 255), m * 255]).astype(np.uint8)
    card = Image.fromarray(out, "RGBA").resize((mc.CW, mc.CH), Image.LANCZOS)
    canvas = mc.card_canvas()
    canvas.alpha_composite(card, mc.CARD_AT)
    return canvas


# Card Room: harlequin diamonds, the jester's cap and bells -------------------------

def card_room():
    red, dark, deep, cream, gold = (156, 28, 38), (118, 18, 28), (92, 12, 20), (238, 226, 196), (220, 176, 88)
    a = (W - 2 * 7 * P) / 8
    b = a * 1.5
    u = DX / (2 * a) + DY / (2 * b)
    v = DX / (2 * a) - DY / (2 * b)
    check = (np.floor(u) + np.floor(v)) % 2
    img = np.where(check[..., None] > 0, np.asarray(red, np.float32), np.asarray(dark, np.float32))
    img = img * (0.94 + 0.08 * shading.fbm((H, W), 11, scales=(30, 6, 2), weights=(0.5, 0.3, 0.2)))[..., None]
    grad = math.hypot(1 / (2 * a), 1 / (2 * b))
    line = np.minimum(np.abs(u - np.round(u)), np.abs(v - np.round(v))) / grad
    img = over(img, cream, np.clip(1 - line / (0.5 * P), 0, 1) * 0.32)
    img *= (1 - 0.22 * smooth(0.35, 1.0, np.hypot(DX / (W / 2), DY / (H / 2)) / 1.3))[..., None]
    dots = np.zeros((H, W), np.float32)
    for i in range(-6, 7):
        for j in range(-6, 7):
            x, y = cx + a * (i + j), cy + b * (i - j)
            if 7 * P < x < W - 7 * P and 7 * P < y < H - 7 * P:
                dots = np.maximum(dots, np.clip(1 - (np.hypot(X - x, Y - y) - 1.5 * P) / (0.5 * P), 0, 1))
    img = lit(img, dots, gold, strength=5, gloss=0.6, scale=0.004)
    field = rrect(7, 5)
    img = over(img, cream, 1 - field)
    img = over(img, gold, rrect(7, 5, 1.0))
    img = over(img, (170, 140, 90), rrect(3.4, 8, 0.45) * 0.45)
    disk = np.clip(1 - (R - 37 * P) / (0.6 * P), 0, 1)
    img = over(img, deep, disk)
    img = screen(img, (180, 40, 50), np.clip(1 - R / (37 * P), 0, 1) ** 2 * 0.35)
    img = over(img, cream, ring(37, 2.4))
    img = over(img, gold, ring(33.2, 0.9))
    img = cap(img, cx / P, cy / P + 1, 50, (cream, cream, cream), gold)
    for fx in (-1, 1):
        for fy in (-1, 1):
            bx, by = cx + fx * (W / 2 - 17 * P), cy + fy * (H / 2 - 17 * P)
            bell = np.clip(1 - (np.hypot(X - bx, Y - by) - 3.6 * P) / (0.5 * P), 0, 1)
            img = over(img, deep, np.clip(1 - (np.hypot(X - bx, Y - by) - 6.4 * P) / (0.5 * P), 0, 1))
            img = over(img, cream, np.clip(1 - np.abs(np.hypot(X - bx, Y - by) - 6.4 * P) / (0.5 * P), 0, 1))
            img = lit(img, bell, gold, strength=7, gloss=0.6, scale=0.02)
            loop = np.clip(1 - np.abs(np.hypot(X - bx, Y - (by - 4.6 * P)) - 1.1 * P) / (0.35 * P), 0, 1)
            img = over(img, gold, loop * (Y < by - 4.2 * P))
            slit = mask(lambda d: d.line([(bx - 2.6 * P, by + 1.6 * P), (bx + 2.6 * P, by + 1.6 * P)], fill=255,
                                         width=int(0.7 * P)))
            img = over(img, (90, 60, 20), slit * np.clip(bell * 2, 0, 1))
    img = house(img, (cream, cream, cream), gold, deep, cream, 22)
    return finish(img)


# Lounge: an art-deco night club in neon -----------------------------------------------

def lounge():
    base, mid, pink, sky, purple = (24, 12, 40), (70, 36, 104), (236, 84, 170), (128, 190, 255), (160, 110, 230)
    t = smooth(0, 1, R / (0.62 * H))
    img = np.asarray(mid, np.float32) * (1 - t[..., None]) + np.asarray(base, np.float32) * t[..., None]
    wedge = np.floor((ANG + math.pi) / (math.tau / 36)) % 2
    fade = smooth(36 * P, 46 * P, R) * (1 - smooth(70 * P, 120 * P, R))
    img *= (1 + 0.16 * wedge * fade)[..., None]
    img *= (1 + 0.05 * (shading.fbm((H, W), 21, scales=(20, 4), weights=(0.6, 0.4)) - 0.5))[..., None]

    def deco(inset, c):
        L, T, Rr, B = inset * P, inset * P, W - 1 - inset * P, H - 1 - inset * P
        k = c * P
        pts = [(L + k, T), (Rr - k, T), (Rr - k, T + k), (Rr, T + k), (Rr, B - k), (Rr - k, B - k), (Rr - k, B),
               (L + k, B), (L + k, B - k), (L, B - k), (L, T + k), (L + k, T + k), (L + k, T)]
        return pts

    gap = (np.abs(DX) < 11 * P) & ((Y < 30 * P) | (Y > H - 30 * P))
    outer = mask(lambda d: d.line(deco(7, 9), fill=255, width=int(1.3 * P), joint="curve"))
    inner = mask(lambda d: d.line(deco(10.5, 9), fill=255, width=int(0.7 * P), joint="curve"))
    outer[gap] = 0
    inner[gap] = 0
    img = screen(img, pink, blur(outer, 3) * 1.4)
    img = over(img, (255, 190, 230), outer)
    img = screen(img, sky, blur(inner, 2.5) * 1.0)
    img = over(img, (200, 230, 255), inner * 0.9)
    disk = np.clip(1 - (R - 38 * P) / (0.6 * P), 0, 1)
    img = over(img, (18, 8, 32), disk)
    img = screen(img, (90, 40, 140), np.clip(1 - R / (38 * P), 0, 1) ** 1.5 * 0.5)
    pr = ring(38, 1.6)
    img = screen(img, pink, blur(pr, 3.5) * 1.5)
    img = over(img, (255, 196, 232), pr)
    off = math.radians(-35)
    ox, oy = math.cos(off) * 4.6 * P, math.sin(off) * 4.6 * P
    moon = np.clip(1 - (R - 33.6 * P) / (0.6 * P), 0, 1) * \
        np.clip((np.hypot(X - (cx + ox), Y - (cy + oy)) - 32.6 * P) / (0.6 * P), 0, 1)
    img = screen(img, sky, blur(moon, 3) * 1.1)
    img = lit(img, moon, sky, strength=5, gloss=0.5, scale=0.02)
    shards = ((cx, cy, 0.27, 5), (cx, 22 * P, 0.075, 2.5), (cx, H - 22 * P, 0.075, 2.5))
    for i, (x, y, kk, glow) in enumerate(shards):
        shard = shard_mask(x, y, P * kk, i == 2)
        img = screen(img, pink, blur(shard, glow) * 1.3)
        img = lit(img, shard, (196, 150, 255), strength=8, gloss=0.6, scale=0.02)
        if i == 0:
            k = P * kk
            facet = mask(lambda d: d.line([(x, y - 95 * k), (x, y + 95 * k)], fill=255, width=int(0.5 * P)))
            img = over(img, (255, 230, 255), facet * shard * 0.35)
    return finish(img)


def shard_mask(x, y, k, flip=False):
    sgn = -1 if flip else 1
    pts = [(0, -100), (46, -20), (28, 90), (-28, 90), (-46, -20)]
    return mask(lambda d: d.polygon([(x + px * k, y + sgn * (py + 5) * k) for px, py in pts], fill=255))


# Tavern: an oak board with iron corners and a tankard burned in -------------------------

def tavern():
    dark, light = (72, 42, 22), (150, 98, 54)
    rng = np.random.default_rng(7)
    pw = W / 3
    idx = np.floor(X / pw)
    streak = gaussian_filter(rng.random((H, W)).astype(np.float32), sigma=(26, 1.0))
    streak = (streak - streak.min()) / (streak.max() - streak.min())
    warp = gaussian_filter(rng.random((H, W)).astype(np.float32), sigma=(70, 26))
    warp = (warp - warp.mean()) / warp.std()
    rings = np.sin(math.tau * (X + warp * 26 + idx * 41) / (13 * P)) * 0.5 + 0.5
    knots = shading.fbm((H, W), 3, scales=(40, 8), weights=(0.6, 0.4))
    grain = np.clip(0.5 * streak + 0.35 * rings ** 2 + 0.25 * knots - 0.08, 0, 1)
    img = np.asarray(dark, np.float32) * (1 - grain[..., None]) + np.asarray(light, np.float32) * grain[..., None]
    tone = np.choose(np.clip(idx, 0, 2).astype(int), [0.94, 1.04, 0.97])
    img *= tone[..., None]
    for k in (1, 2):
        x = k * pw
        img = over(img, (34, 18, 8), np.clip(1 - np.abs(X - x) / (0.7 * P), 0, 1))
        img = over(img, (190, 140, 90), np.clip(1 - np.abs(X - x - 1.1 * P) / (0.35 * P), 0, 1) * 0.25)
    img *= (1 - 0.3 * smooth(0.45, 1.05, np.hypot(DX / (W / 2), DY / (H / 2)) / 1.25))[..., None]
    brand = ring(35, 3.0)
    tank = stein(cx, cy + 2 * P, 1.0)
    mini = stein(cx, 22 * P, 0.32)
    tank = np.maximum.reduce([tank, mini, mini[::-1, ::-1]])
    burn = np.maximum(brand, tank)
    img *= (1 - 0.42 * blur(burn, 6))[..., None]
    img *= (1 - 0.6 * blur(burn, 0.6))[..., None]
    img = over(img, (40, 16, 6), blur(burn, 0.3) * 0.55)

    m = np.array(mc.card_mask(s), np.float32) / 255
    band = np.clip(m - rrect(8.5, 4), 0, 1)
    img *= (1 - 0.55 * np.clip(blur(band, 1.8) - band, 0, 1) * 1.6)[..., None]
    d_in = distance_transform_edt(band > 0.5)
    d_out = distance_transform_edt(m > 0.5)
    pad = np.minimum(np.clip(d_in / (3.0 * P), 0, 1), np.clip(d_out / (1.6 * P), 0, 1)) ** 0.5
    grain = mc.pebbles((H, W), 1.3 * P, 7)
    height = pad * 1.4 + grain * 0.05 * band
    leather = np.asarray((62, 34, 20), np.float32) * (0.86 + 0.2 * shading.fbm((H, W), 13, scales=(16, 4),
                                                                                    weights=(0.6, 0.4)))[..., None]
    hide = shading.lit(leather, height, 10, (0.66, 0.6, 0.56), (0.5, 0.46, 0.4), spec=0.25, power=18)
    img = img * (1 - band[..., None]) + hide * band[..., None]
    stitch = Image.new("L", (W, H), 0)
    sd = ImageDraw.Draw(stitch)
    path = rrect_path(4.3, 5.8, step=1.15)
    for i in range(0, len(path) - 2, 3):
        sd.line([path[i], path[i + 2]], fill=255, width=int(0.6 * P))
    st = np.array(stitch, np.float32) / 255 * band
    img = over(img, (40, 20, 8), np.roll(np.roll(st, int(0.5 * P), 0), int(0.4 * P), 1) * 0.6)
    img = over(img, (236, 214, 170), st * 0.95)

    iron = (88, 84, 80)
    arm = 17
    corner = ((np.minimum(X, W - 1 - X) < arm * P) & (np.minimum(Y, H - 1 - Y) < arm * P)).astype(np.float32)
    cut = mask(lambda d: [d.polygon(poly, fill=255) for poly in corner_cuts(arm)])
    piece = gaussian_filter(np.clip(m * corner * (1 - rrect(8.5, 4)) * cut, 0, 1), 0.8)
    img *= (1 - 0.5 * np.clip(blur(piece, 1.4) - piece, 0, 1) * 1.6)[..., None]
    img = lit(img, piece, iron, strength=6, gloss=0.55, scale=0.012)
    for fx in (0, 1):
        for fy in (0, 1):
            ox, oy = 3.6, 3.6
            rx = ox * P if fx == 0 else W - 1 - ox * P
            ry = oy * P if fy == 0 else H - 1 - oy * P
            rivet = np.clip(1 - (np.hypot(X - rx, Y - ry) - 1.5 * P) / (0.4 * P), 0, 1)
            img = lit(img, rivet, (156, 150, 142), strength=8, gloss=0.8, scale=0.004)
    return finish(img)


def stein(x0, y0, sc):
    # Centred by its weight: the body and foam sit in the middle and the handle hangs off the side.
    def raw(bx, by):
        q = sc * P
        body = mask(lambda d: d.rounded_rectangle([bx - 14 * q, by - 13 * q, bx + 10 * q, by + 20 * q], radius=3 * q,
                                                  fill=255))
        hoops = mask(lambda d: [d.line([(bx - 15 * q, by + yy * q), (bx + 11 * q, by + yy * q)], fill=255,
                                       width=max(2, int(1.4 * q))) for yy in (-5, 13)])
        handle = mask(lambda d: d.ellipse([bx + 4 * q, by - 8 * q, bx + 22 * q, by + 13 * q], fill=255))
        hole = mask(lambda d: d.ellipse([bx + 9 * q, by - 3.5 * q, bx + 17.5 * q, by + 8.5 * q], fill=255))
        foam = mask(lambda d: [d.ellipse([bx + fx * q - r * q, by + fy * q - r * q, bx + fx * q + r * q,
                                          by + fy * q + r * q], fill=255)
                               for fx, fy, r in ((-12, -14, 5), (-5, -17, 6), (3, -16, 5.5), (9, -13, 4.5),
                                                 (-8, -11, 4), (5, -11, 4))])
        drip = mask(lambda d: d.rounded_rectangle([bx + 5 * q, by - 13 * q, bx + 9 * q, by - 4 * q], radius=2 * q,
                                                  fill=255))
        return np.clip(np.maximum.reduce([body, np.clip(handle - hole, 0, 1), foam, drip]) - hoops * body, 0, 1)

    first = raw(x0, y0)
    q = sc * P
    core = mask(lambda d: d.rectangle([x0 - 20 * q, 0, x0 + 11 * q, H], fill=255))
    heavy = first * core
    tot = first.sum()
    mx = (first * X).sum() / tot
    hx = (heavy * X).sum() / heavy.sum()
    target = 0.65 * hx + 0.35 * mx
    return raw(x0 - (target - x0), y0)


def rrect_path(inset, radius, step=1.6):
    L, T, Rr, B = inset * P, inset * P, W - 1 - inset * P, H - 1 - inset * P
    r = radius * P
    pts = []

    def arc(cxx, cyy, a0):
        return [(cxx + math.cos(a0 + t) * r, cyy + math.sin(a0 + t) * r) for t in np.linspace(0, math.pi / 2, 40)]
    raw = [(L + r, T), (Rr - r, T)] + arc(Rr - r, T + r, -math.pi / 2) + [(Rr, B - r)] + arc(Rr - r, B - r, 0) + \
        [(L + r, B)] + arc(L + r, B - r, math.pi / 2) + [(L, T + r)] + arc(L + r, T + r, math.pi) + [(L + r, T)]
    dense = []
    for (x0, y0), (x1, y1) in zip(raw, raw[1:]):
        n = max(1, int(math.hypot(x1 - x0, y1 - y0)))
        dense += [(x0 + (x1 - x0) * t / n, y0 + (y1 - y0) * t / n) for t in range(n)]
    acc, last = 0.0, dense[0]
    pts.append(last)
    for p in dense[1:]:
        acc += math.hypot(p[0] - last[0], p[1] - last[1])
        last = p
        if acc >= step * P:
            pts.append(p)
            acc = 0.0
    return pts


def corner_cuts(arm):
    a = arm * P
    polys = []
    for fx in (0, 1):
        for fy in (0, 1):
            x0 = 0 if fx == 0 else W - 1
            y0 = 0 if fy == 0 else H - 1
            sx = 1 if fx == 0 else -1
            sy = 1 if fy == 0 else -1
            polys.append([(x0, y0), (x0 + sx * a, y0), (x0, y0 + sy * a)])
    return polys


# Fel Den: cracked stone with fel veins and a ring of runes --------------------------------

def rune_strokes(rng):
    cols = [-1, 0, 1]
    rows = [-1.5, -0.5, 0.5, 1.5]
    strokes = [((0, -1.5), (0, 1.5))]
    for _ in range(rng.integers(2, 4)):
        a = (rng.choice(cols), rng.choice(rows))
        b = (rng.choice(cols), rng.choice(rows))
        if a != b and not (a[0] == b[0] == 0):
            strokes.append((a, b))
    return strokes


def fel():
    ember, violet, green = (255, 152, 56), (220, 146, 255), (124, 186, 94)
    h = shading.fbm((H, W), 31, scales=(18, 6, 2), weights=(0.5, 0.3, 0.2))
    img = shading.lit(np.full((H, W, 3), 40.0) * (0.8 + 0.4 * h)[..., None], h, 6, (0.62, 0.66, 0.62),
                      (0.3, 0.3, 0.3))
    rng = np.random.default_rng(5)
    seeds = []
    while len(seeds) < 13:
        x, y = rng.uniform(0, W), rng.uniform(0, H / 2)
        if math.hypot(x - cx, y - cy) > 30 * P:
            seeds.append((x, y))
    seeds += [(W - x, H - y) for x, y in seeds]
    wx = sym_vec(norm(gaussian_filter(rng.random((H, W)).astype(np.float32), 9 * P))) * 9 * P
    wy = sym_vec(norm(gaussian_filter(rng.random((H, W)).astype(np.float32), 9 * P))) * 9 * P
    XX, YY = X + wx, Y + wy
    d = np.stack([np.hypot(XX - x, YY - y) for x, y in seeds])
    d.sort(axis=0)
    crack = np.clip(1 - (d[1] - d[0]) / (1.1 * P), 0, 1)
    crack *= smooth(38 * P, 42 * P, R)
    heat = smooth(40 * P, 95 * P, R)
    col = np.asarray(ember, np.float32) * (1 - heat[..., None]) + np.asarray(green, np.float32) * heat[..., None]
    power = 0.45 + 0.55 * np.exp(-np.clip(R - 40 * P, 0, None) / (55 * P))
    for a, px in ((0.5, 9), (0.9, 2.5)):
        g = blur(crack, px) * a * power * 1.6
        img = 255 - (255 - img) * (1 - col / 255 * np.clip(g, 0, 1)[..., None])
    core = col * 0.72 + 255 * 0.28
    img = img * (1 - (crack * power)[..., None]) + core * (crack * power)[..., None]
    img *= (1 - 0.35 * smooth(0.4, 1.05, np.hypot(DX / (W / 2), DY / (H / 2)) / 1.25))[..., None]

    disk = np.clip(1 - (R - 38.5 * P) / (0.6 * P), 0, 1)
    img = over(img, (16, 14, 20), disk)
    img = screen(img, (120, 50, 20), np.clip(1 - R / (26 * P), 0, 1) ** 1.5 * 0.8)
    rings = np.maximum(ring(38.5, 1.2), ring(28.5, 0.9))
    rng_runes = np.random.default_rng(12)
    shapes = [rune_strokes(rng_runes) for _ in range(6)]
    im = Image.new("L", (W, H), 0)
    dd = ImageDraw.Draw(im)
    for i in range(12):
        a = i / 12 * math.tau + math.tau / 24
        ux, uy = math.cos(a), math.sin(a)
        tx, ty = -uy, ux
        px0, py0 = cx + ux * 33.5 * P, cy + uy * 33.5 * P
        sc = 1.35 * P
        for (ax, ay), (bx, by) in shapes[i % 6]:
            p1 = (px0 + (ax * tx - ay * ux) * sc, py0 + (ax * ty - ay * uy) * sc)
            p2 = (px0 + (bx * tx - by * ux) * sc, py0 + (bx * ty - by * uy) * sc)
            dd.line([p1, p2], fill=255, width=int(0.75 * P))
    runes = np.array(im, np.float32) / 255
    marks = np.maximum(rings, runes)
    img = screen(img, violet, blur(marks, 2.5) * 1.3)
    img = over(img, (240, 210, 255), marks)
    k = P * 0.17
    fl = Image.new("L", (W, H), 0)
    fd = ImageDraw.Draw(fl)
    for sx, sy, sh in ((0, 0, 1), (-40, 20, 0.7), (40, 20, 0.7)):
        pts = [(cx + sx * k + math.sin(t) * 40 * k * sh * (1 - (t / math.pi) ** 2) ** 0.5,
                cy + 6 * P + sy * k + 70 * k - (t + math.pi) / math.tau * 180 * k * sh)
               for t in np.linspace(-math.pi, math.pi, 60)]
        fd.polygon(pts, fill=255)
    flame = np.array(fl, np.float32) / 255
    img = screen(img, ember, blur(flame, 5) * 1.5)
    hot = np.clip((Y - (cy - 20 * P)) / (34 * P), 0, 1)
    fc = np.asarray((255, 236, 170), np.float32) * (1 - hot[..., None]) \
        + np.asarray(ember, np.float32) * hot[..., None]
    fl_lit = lit(np.zeros_like(img), flame, (255, 255, 255), strength=6, gloss=0.4, scale=0.02)
    img = img * (1 - flame[..., None]) + fl_lit / 255 * fc * flame[..., None]
    frame = rrect(7.5, 6, 0.9)
    img = screen(img, green, blur(frame, 2) * 0.9)
    img = over(img, (170, 220, 140), frame * 0.85)
    for flip in (False, True):
        y = H - 22 * P if flip else 22 * P
        d = np.hypot(X - cx, Y - y)
        img = over(img, (16, 14, 20), np.clip(1 - (d - 8.5 * P) / (0.6 * P), 0, 1))
        rim = np.clip(1 - np.abs(d - 8.5 * P) / (0.45 * P), 0, 1)
        img = screen(img, violet, blur(rim, 1.6) * 1.2)
        img = over(img, (240, 210, 255), rim)
        fm = Image.new("L", (W, H), 0)
        fdd = ImageDraw.Draw(fm)
        kk = P * 0.045
        for sx, sy, sh in ((0, 0, 1), (-40, 20, 0.7), (40, 20, 0.7)):
            pts = [(cx + sx * kk + math.sin(t) * 40 * kk * sh * (1 - (t / math.pi) ** 2) ** 0.5,
                    y + 1.6 * P + sy * kk + 70 * kk - (t + math.pi) / math.tau * 180 * kk * sh)
                   for t in np.linspace(-math.pi, math.pi, 40)]
            fdd.polygon(pts, fill=255)
        small = np.array(fm, np.float32) / 255
        if flip:
            small = np.array(Image.fromarray((small * 255).astype(np.uint8)).rotate(180, center=(cx, y)),
                             np.float32) / 255
        img = screen(img, ember, blur(small, 2) * 1.4)
        img = over(img, (255, 200, 120), small)
    return finish(img, edge=(70, 74, 66), edge_w=0.8)


def norm(n):
    return (n - n.mean()) / n.std()


def sym_vec(n):
    return 0.5 * (n - n[::-1, ::-1])


# Arcane: a night sky and an arcane circle -----------------------------------------------------

def celestial():
    """Celestial: a violet night with a drift of nebula, small stars and their lines,
    and a gold star in a gold ring."""
    centre, edge, pale = (74, 44, 140), (16, 10, 38), (246, 236, 214)
    t = smooth(0, 1, R / (0.6 * H))
    img = np.asarray(centre, np.float32) * (1 - t[..., None]) + np.asarray(edge, np.float32) * t[..., None]
    neb = sym(shading.fbm((H, W), 41, scales=(40, 14, 4), weights=(0.5, 0.35, 0.15)))
    neb = np.clip((neb - 0.5) * 3.2, 0, 1)
    img = screen(img, (190, 120, 240), neb * 0.34)
    rng = np.random.default_rng(9)
    stars = []
    while len(stars) < 46:
        x, y = rng.uniform(11 * P, W - 11 * P), rng.uniform(11 * P, H / 2)
        if math.hypot(x - cx, y - cy) > 46 * P and not (abs(x - cx) < 13 * P and y < 34 * P):
            stars.append((x, y, rng.uniform(0.35, 1.0), rng.uniform(0.35, 0.9)))
    stars += [(W - x, H - y, b, r) for x, y, b, r in stars]
    field = np.zeros((H, W), np.float32)
    for x, y, b, r in stars:
        field = np.maximum(field, b * np.clip(1 - (np.hypot(X - x, Y - y) - r * P) / (0.5 * P), 0, 1))
    groups = [[0, 3, 7, 12], [5, 9, 14], [2, 11, 17, 20]]
    lines = Image.new("L", (W, H), 0)
    ld = ImageDraw.Draw(lines)
    half = len(stars) // 2
    for g in groups:
        for off in (0, half):
            pts = [(stars[i + off][0], stars[i + off][1]) for i in g]
            ld.line(pts, fill=255, width=int(0.35 * P))
    img = over(img, pale, np.array(lines, np.float32) / 255 * 0.22)
    img = screen(img, pale, blur(field, 1.2) * 1.2)
    img = over(img, (255, 250, 236), field)
    sparkle = Image.new("L", (W, H), 0)
    sd = ImageDraw.Draw(sparkle)
    for x, y, b, r in stars:
        if b > 0.85:
            ln = 4.5 * P
            sd.line([(x - ln, y), (x + ln, y)], fill=200, width=int(0.35 * P))
            sd.line([(x, y - ln), (x, y + ln)], fill=200, width=int(0.35 * P))
    sp = gaussian_filter(np.array(sparkle, np.float32) / 255, 0.6 * P)
    img = screen(img, pale, sp * 1.6)

    disk = np.clip(1 - (R - 40 * P) / (0.6 * P), 0, 1)
    img = over(img, (26, 14, 56), disk)
    img = screen(img, (150, 90, 220), np.clip(1 - R / (40 * P), 0, 1) ** 2 * 0.5)
    marks = np.maximum.reduce([ring(40, 1.3), ring(35.6, 0.6), ring(23.5, 0.8)])
    tk = Image.new("L", (W, H), 0)
    td = ImageDraw.Draw(tk)
    for i in range(48):
        a = i / 48 * math.tau
        r0 = 36.4 if i % 4 else 35.0
        td.line([(cx + math.cos(a) * r0 * P, cy + math.sin(a) * r0 * P),
                 (cx + math.cos(a) * 39.2 * P, cy + math.sin(a) * 39.2 * P)], fill=255, width=int(0.45 * P))
    for i in range(4):
        a = i / 4 * math.tau + math.tau / 8
        x, y = cx + math.cos(a) * 29.5 * P, cy + math.sin(a) * 29.5 * P
        e = 2.2 * P
        td.polygon([(x, y - e), (x + e, y), (x, y + e), (x - e, y)], fill=255)
    marks = np.maximum(marks, np.array(tk, np.float32) / 255)
    img = screen(img, (250, 200, 110), blur(marks, 2) * 0.9)
    img = over(img, (236, 200, 120), marks)

    def star4(x, y, long, waist):
        pts = []
        for q in range(4):
            a = q / 4 * math.tau - math.pi / 2
            tip = (x + math.cos(a) * long, y + math.sin(a) * long)
            nxt = a + math.pi / 2
            ctrl = (x + math.cos(a + math.pi / 4) * waist, y + math.sin(a + math.pi / 4) * waist)
            end = (x + math.cos(nxt) * long, y + math.sin(nxt) * long)
            for j in range(16):
                tt = j / 16
                pts.append(((1 - tt) ** 2 * tip[0] + 2 * (1 - tt) * tt * ctrl[0] + tt * tt * end[0],
                            (1 - tt) ** 2 * tip[1] + 2 * (1 - tt) * tt * ctrl[1] + tt * tt * end[1]))
        return pts

    st = mask(lambda d: d.polygon(star4(cx, cy, 32 * P, 3.5 * P), fill=255))
    small = mask(lambda d: d.polygon([(px, py) for px, py in star4(cx, cy, 17 * P, 2.5 * P)], fill=255))
    rot = np.array(Image.fromarray((small * 255).astype(np.uint8)).rotate(45, center=(cx, cy)), np.float32) / 255
    img = screen(img, (255, 200, 110), blur(np.maximum(st, rot), 4) * 1.3)
    img = lit(img, rot, (230, 170, 80), strength=7, gloss=0.5, scale=0.02)
    img = lit(img, st, (255, 236, 180), strength=8, gloss=0.6, scale=0.02)
    frame = np.maximum(rrect(7, 6, 0.8), rrect(9.6, 5, 0.45) * 0.6)
    img = over(img, pale, frame * 0.85)
    cs = Image.new("L", (W, H), 0)
    cd = ImageDraw.Draw(cs)
    for fx in (-1, 1):
        for fy in (-1, 1):
            cd.polygon(star4(cx + fx * (W / 2 - 15 * P), cy + fy * (H / 2 - 15 * P), 4 * P, 0.7 * P), fill=255)
    corner = np.array(cs, np.float32) / 255
    img = screen(img, pale, blur(corner, 1.5))
    img = over(img, (255, 236, 180), corner)
    for flip in (False, True):
        y = H - 22 * P if flip else 22 * P
        d = np.hypot(X - cx, Y - y)
        img = over(img, (26, 14, 56), np.clip(1 - (d - 8.5 * P) / (0.6 * P), 0, 1))
        img = over(img, pale, np.clip(1 - np.abs(d - 8.5 * P) / (0.45 * P), 0, 1))
        small = mask(lambda dd: dd.polygon(star4(cx, y, 6.6 * P, 1.0 * P), fill=255))
        img = screen(img, (255, 200, 110), blur(small, 1.8) * 1.3)
        img = lit(img, small, (255, 236, 180), strength=8, gloss=0.6, scale=0.02)
    return finish(img)


BACKS = {"classic": card_room, "mali": lounge, "tavern": tavern, "fel": fel, "frost": celestial}
