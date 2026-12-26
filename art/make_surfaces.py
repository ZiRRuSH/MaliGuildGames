"""Table surfaces for the card table's felt: 256x256 TGA tiles that repeat without seams,
or one 512x256 picture for a surface that shouldn't repeat.

    python3 make_surfaces.py <out folder> [--preview]
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import gaussian_filter

SIZE = 256


def noise(seed, blur, stretch=(1, 1)):
    """Periodic noise in 0..1; the wrap blur keeps opposite edges matching."""
    rng = np.random.default_rng(seed)
    field = gaussian_filter(rng.random((SIZE, SIZE)), (blur * stretch[1], blur * stretch[0]), mode="wrap")
    field -= field.min()
    return field / max(field.max(), 1e-9)


def layers(seed, *octaves):
    total = sum(weight for _, weight in octaves)
    return sum(noise(seed + i, blur) * weight for i, (blur, weight) in enumerate(octaves)) / total


def tint(base, amount):
    """Base color scaled per pixel by amount (1 = unchanged)."""
    return np.clip(np.array(base, float)[None, None, :] * amount[..., None], 0, 255)


def mix(image, color, alpha):
    alpha = np.clip(alpha, 0, 1)[..., None]
    return image * (1 - alpha) + np.array(color, float)[None, None, :] * alpha


def wrap_blur(mask, radius):
    return gaussian_filter(mask, radius, mode="wrap")


def voronoi_edges(seed, count, width):
    """Distance to the nearest cell border on a wrapping plane."""
    rng = np.random.default_rng(seed)
    points = rng.random((count, 2)) * SIZE
    ys, xs = np.mgrid[0:SIZE, 0:SIZE].astype(float)
    best = np.full((SIZE, SIZE), 1e9)
    second = np.full((SIZE, SIZE), 1e9)
    for px, py in points:
        dx = np.abs(xs - px)
        dy = np.abs(ys - py)
        dx = np.minimum(dx, SIZE - dx)
        dy = np.minimum(dy, SIZE - dy)
        d = np.sqrt(dx * dx + dy * dy)
        second = np.where(d < best, best, np.minimum(second, d))
        best = np.minimum(best, d)
    return np.clip(1 - (second - best) / width, 0, 1)


def felt(color, seed):
    fibers = noise(seed, 0.6) * 0.5 + noise(seed + 1, 1.2) * 0.5
    mottle = noise(seed + 2, 22)
    return tint(color, 0.86 + fibers * 0.22 + mottle * 0.1)


# The newer rooms' felts: one 1024x512 picture each, stretched or cropped to the table.
BIG_W, BIG_H = 1024, 512


def big_noise(seed, scale):
    """Smooth noise over the big picture, features about scale pixels, unit spread."""
    rng = np.random.default_rng(seed)
    f = np.fft.fft2(rng.standard_normal((BIG_H, BIG_W)))
    fy, fx = np.fft.fftfreq(BIG_H)[:, None], np.fft.fftfreq(BIG_W)[None, :]
    f *= np.exp(-((fx ** 2 + fy ** 2) * scale ** 2) * 2)
    n = np.real(np.fft.ifft2(f))
    return (n - n.mean()) / (n.std() + 1e-9)


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def paint(base, layers_):
    image = np.ones((BIG_H, BIG_W, 3)) * np.array(base, float)
    for color, alpha in layers_:
        image = image * (1 - alpha[..., None]) + np.array(color, float) * alpha[..., None]
    return image


def ebony():
    """The Tavern's tabletop, 1024x512 and drawn once: a dark striped wood, its black
    streaks of every width flowing down the table's length and fading into warm browns,
    under a deep lacquer worn a little paler where hands rest."""
    ss, width, height = 2, BIG_W, BIG_H
    w, h = width * ss, height * ss
    rng = np.random.default_rng(71)

    def field(seed, along, across):
        f = gaussian_filter(np.random.default_rng(seed).standard_normal((h, w)), (across * ss, along * ss), mode="reflect")
        return (f - f.mean()) / (f.std() + 1e-9)

    def profile(seed, scale, length):
        p = gaussian_filter(np.random.default_rng(seed).standard_normal(length), scale)
        return (p - p.mean()) / (p.std() + 1e-9)

    ys, xs = np.mgrid[0:h, 0:w].astype(float) / ss
    # The streaks run along the table, bent by slow waves that wander as they go.
    bend = field(72, 70, 40) * 10 + field(73, 26, 14) * 2.2 + field(74, 9, 5) * 0.5
    v = (ys + bend + 200) * 4
    n = int(v.max()) + 8
    # Stretches of fine lines and stretches of bolder streaks, the mix drifting down the
    # table, and the dark kept from piling up anywhere into one long patch.
    wide, narrow = profile(75, 5 * 4, n), profile(83, 1.6 * 4, n)
    mix = np.clip(profile(84, 30 * 4, n) * 0.6 + 0.5, 0, 1)
    broad = (wide * mix + narrow * (1 - mix)) * 0.85 + profile(76, 1.2 * 4, n) * 0.4 + profile(77, 0.45 * 4, n) * 0.22
    broad = broad - 0.55 * gaussian_filter(broad, 30 * 4)
    broad = broad / (broad.std() + 1e-9) * 0.95
    depth = np.clip(profile(85, 40 * 4, n) * 0.3 + 0.85, 0.55, 1.1)
    fine = profile(78, 0.22 * 4, n)
    warmth = profile(79, 6 * 4, n)
    warmth = warmth - 0.5 * gaussian_filter(warmth, 40 * 4)
    vi = v.astype(int)
    dark = np.clip((broad[vi] + 0.15) / 0.9, 0, 1) ** 1.3 * np.clip(depth[vi], 0, 1)
    dark = np.maximum(dark, np.clip((fine[vi] - 1.2) / 0.8, 0, 1) * 0.7)
    warm = np.clip(warmth[vi] * 0.5 + 0.5, 0, 1)
    choc, red, jet = np.array((66, 36, 20), float), np.array((104, 56, 30), float), np.array((14, 9, 7), float)
    image = choc * (1 - warm[..., None]) + red * warm[..., None]
    image = image * (1 - dark[..., None]) + jet * dark[..., None]
    pores = field(80, 3, 0.25) * 0.05 + field(81, 1, 0.25) * 0.03
    image *= (1 + pores)[..., None]
    shimmer = np.clip(field(82, 20, 1) * 0.5, 0, 1) * (1 - dark)
    image += np.array((90, 52, 28), float) * (shimmer * 0.35)[..., None]
    # Lacquer: the lamp's sheen and a paler wear where hands and mugs go.
    wear = np.exp(-(((xs - width / 2) / (width * 0.34)) ** 2 + ((ys - height / 2) / (height * 0.38)) ** 2))
    image = image * (1 + 0.1 * wear)[..., None]
    image += (np.clip(1 - np.hypot(xs - width * 0.33, ys - height * 0.22) / (width * 0.6), 0, 1) ** 2 * 16)[..., None]
    image = Image.fromarray(np.clip(image, 0, 255).astype(np.uint8), "RGB")
    return np.asarray(image.resize((width, height), Image.LANCZOS), float)


def fel_stone(seed):
    grain = layers(seed, (0.8, 1), (4, 1), (14, 1.5))
    image = tint((40, 38, 46), 0.75 + grain * 0.5)
    cells = voronoi_edges(seed, 18, 5)
    image = mix(image, (18, 16, 22), cells * 0.7)
    glow_mask = np.clip(noise(seed + 4, 20) * 1.8 - 0.6, 0, 1)
    crack = voronoi_edges(seed, 18, 2.2) * glow_mask
    halo = wrap_blur(crack, 3.5)
    image = mix(image, (60, 160, 40), np.clip(halo * 2.6, 0, 0.55))
    image = mix(image, (150, 255, 100), crack)
    return image


def lounge_velvet(seed, lace=True):
    """Plum velvet with clouds like poured resin, a faint lace and a little glitter.
    Without lace, and with softer clouds, it's the Lounge's billiards cloth."""
    m = big_noise(seed, 150) + 0.35 * big_noise(seed + 1, 50)
    cloud = smoothstep(-1.4, 2.2, m) * (0.85 if lace else 0.5)
    lace = np.exp(-((m - 0.9) / 0.04) ** 2) * (0.18 if lace else 0)
    nap = 0.94 + 0.06 * big_noise(seed + 2, 0.8)
    rng = np.random.default_rng(seed + 3)
    glitter = (rng.random((BIG_H, BIG_W)) > 0.9975) * rng.random((BIG_H, BIG_W))
    image = paint((34, 14, 64), [((86, 44, 150), cloud * 0.9), ((196, 160, 255), lace)])
    image = image * nap[..., None]
    return paint_over(image, (232, 220, 255), glitter * 0.85)


def paint_over(image, color, alpha):
    return image * (1 - alpha[..., None]) + np.array(color, float) * alpha[..., None]


def starfield(seed):
    """A deep violet night with a drift of nebula and small stars."""
    neb = np.clip(big_noise(seed, 110) * 0.6 + big_noise(seed + 1, 40) * 0.35, 0, None)
    cool = np.clip(big_noise(seed + 2, 160), 0, None)
    image = paint((20, 14, 48), [((122, 80, 210), np.clip(neb * 0.45, 0, 0.8)), ((70, 140, 220), np.clip(cool * 0.12, 0, 0.3))])
    rng = np.random.default_rng(seed + 3)
    stars = (rng.random((BIG_H, BIG_W)) > 0.9968) * (0.4 + 0.6 * rng.random((BIG_H, BIG_W)))
    soft = gaussian_filter(stars, 0.7) * 3.2
    return paint_over(image, (255, 252, 255), np.clip(soft, 0, 1))



# Eldritch's billiards cloth.

def eldritch_base(seed, color=(22, 66, 38)):
    """Deep green baize: a fine nap and a slow mottle."""
    nap = 0.93 + 0.07 * big_noise(seed, 0.8)
    mottle = big_noise(seed + 1, 90)
    return np.ones((BIG_H, BIG_W, 3)) * np.array(color, float) * (nap * (1 + 0.05 * mottle))[..., None]


def warped(seed, scale, push):
    """Noise pushed about by more noise, so its shapes wander."""
    from scipy.ndimage import map_coordinates
    ys, xs = np.mgrid[0:BIG_H, 0:BIG_W].astype(float)
    field = big_noise(seed, scale)
    return map_coordinates(field, [ys + push * big_noise(seed + 1, scale * 1.5),
                                   xs + push * big_noise(seed + 2, scale * 1.5)], order=1, mode="wrap")


def zero_line(field, width):
    """A line of even width in pixels where the field crosses zero, fading where it crosses gently."""
    gy, gx = np.gradient(field)
    slope = np.hypot(gx, gy) + 1e-6
    distance = np.abs(field) / slope
    strength = smoothstep(0.7, 1.8, slope / slope.mean())
    return smoothstep(width, width * 0.25, distance) * strength


def circle_lines(seed, size=0.38):
    """A summoning circle as masks of its parts, with the points where its lines cross:
    a heavy outer ring with a fine one inside it, a band of runes and ticks, and a
    triangle with a small circle on each tip, a ring crossing its sides and three
    circles overlapping in the middle. Widths are in pixels of the 1024x512 picture."""
    S = 3
    parts = ("outer", "fine", "runes", "figure")
    masks = {key: Image.new("L", (BIG_W * S, BIG_H * S), 0) for key in parts}
    draws = {key: ImageDraw.Draw(mask) for key, mask in masks.items()}
    cx, cy = BIG_W / 2, BIG_H / 2
    R = BIG_H * size

    def ring(part, x, y, r, w):
        draws[part].ellipse([(x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S], outline=255, width=max(1, round(w * S)))

    def line(part, ends, w):
        draws[part].line([(x * S, y * S) for x, y in ends], fill=255, width=max(1, round(w * S)), joint="curve")

    ring("outer", cx, cy, R, 2.6)
    ring("fine", cx, cy, R * 0.965, 0.9)
    ring("fine", cx, cy, R * 0.84, 1.3)
    rng = np.random.default_rng(seed + 7)
    grid = [(-1, -1), (0, -1), (1, -1), (-1, 0), (0, 0), (1, 0), (-1, 1), (0, 1), (1, 1)]
    count = 30
    for i in range(count):
        a = i / count * 2 * math.pi
        gx, gy = cx + math.cos(a) * R * 0.905, cy + math.sin(a) * R * 0.905
        size_ = R * 0.045
        ca, sa = math.cos(a + math.pi / 2), math.sin(a + math.pi / 2)
        for _ in range(int(rng.integers(2, 5))):
            p, q = rng.choice(9, 2, replace=False)
            line("runes", [(gx + (x * ca - y * sa) * size_, gy + (x * sa + y * ca) * size_)
                           for x, y in (grid[p], grid[q])], 1.2)
        b = a + math.pi / count
        line("fine", [(cx + math.cos(b) * R * 0.84, cy + math.sin(b) * R * 0.84),
                      (cx + math.cos(b) * R * 0.87, cy + math.sin(b) * R * 0.87)], 0.9)
    angles = [-math.pi / 2 + k * 2 * math.pi / 3 for k in range(3)]
    tips = [(cx + math.cos(a) * R * 0.84, cy + math.sin(a) * R * 0.84) for a in angles]
    line("figure", tips + [tips[0]], 1.6)
    for x, y in tips:
        ring("figure", x, y, R * 0.07, 1.1)
    ring("figure", cx, cy, R * 0.6, 1.1)
    centres = [(cx + math.cos(a) * R * 0.17, cy + math.sin(a) * R * 0.17) for a in angles]
    for x, y in centres:
        ring("figure", x, y, R * 0.25, 1.0)
    ring("figure", cx, cy, R * 0.05, 1.0)
    # Where lines cross: the tips, the middle, the ring over the triangle's sides,
    # and the three inner circles over each other.
    hot = [(x, y, 1.0) for x, y in tips] + [(cx, cy, 0.8)]
    half = math.sqrt(0.6 ** 2 - 0.42 ** 2) * R
    for a in angles:
        mx, my = cx - math.cos(a) * R * 0.42, cy - math.sin(a) * R * 0.42
        tx, ty = -math.sin(a), math.cos(a)
        hot += [(mx + tx * half, my + ty * half, 0.6), (mx - tx * half, my - ty * half, 0.6)]
    for i in range(3):
        (x1, y1), (x2, y2) = centres[i], centres[(i + 1) % 3]
        mx, my, gap = (x1 + x2) / 2, (y1 + y2) / 2, math.hypot(x2 - x1, y2 - y1)
        h = math.sqrt((R * 0.25) ** 2 - (gap / 2) ** 2)
        nx, ny = -(y2 - y1) / gap, (x2 - x1) / gap
        hot += [(mx + nx * h, my + ny * h, 0.5), (mx - nx * h, my - ny * h, 0.5)]
    return {key: np.asarray(mask.resize((BIG_W, BIG_H), Image.LANCZOS), float) / 255 for key, mask in masks.items()}, hot


GREEN_GLOW, GREEN_CORE = (50, 160, 60), (150, 255, 110)
EMBER_GLOW, EMBER_CORE = (210, 90, 25), (255, 170, 80)
SOUL_GLOW, SOUL_CORE = (120, 40, 220), (200, 130, 255)


def eldritch_cloth(seed):
    """Dark green baize cracked through with light: thick by the rails, a little round
    every pocket, clear in the middle, and spreading out from a summoning circle that
    looks burned into the cloth from beneath, worn in places and hottest where its
    lines cross."""
    ys, xs = np.mgrid[0:BIG_H, 0:BIG_W].astype(float)
    u, v = (xs + 0.5) / BIG_W * 2 - 1, (ys + 0.5) / BIG_H * 2 - 1
    reach = smoothstep(0.4, 0.95, (np.abs(u) ** 6 + np.abs(v) ** 6) ** (1 / 6))
    r = np.hypot(xs - BIG_W / 2, ys - BIG_H / 2) / (BIG_H * 0.38)
    reach = np.maximum(reach, smoothstep(1.75, 1.0, r) * smoothstep(0.92, 1.02, r))
    pockets = np.zeros((BIG_H, BIG_W))
    for px, py in ((0, 0), (BIG_W / 2, 0), (BIG_W, 0), (0, BIG_H), (BIG_W / 2, BIG_H), (BIG_W, BIG_H)):
        pockets = np.maximum(pockets, np.exp(-((xs - px) ** 2 + (ys - py) ** 2) / (2 * 110.0 ** 2)))
    reach = reach * np.maximum(smoothstep(-1.6, 0.7, big_noise(seed + 30, 90)), pockets * 0.65)
    wide = warped(seed + 10, 30, 10) + 0.15 * big_noise(seed + 40, 6)
    fine = warped(seed + 20, 13, 5) + 0.15 * big_noise(seed + 41, 5)
    cracks = np.maximum(zero_line(wide, 1.2), zero_line(fine, 0.84) * 0.42) * reach
    image = paint_over(eldritch_base(seed, (11, 36, 22)), GREEN_GLOW, np.clip(gaussian_filter(cracks, 5) * 0.72, 0, 0.55) * 0.72)
    image = paint_over(image, GREEN_CORE, np.clip(cracks, 0, 1) * 0.54)

    parts, hot = circle_lines(seed + 1)
    heat = np.zeros((BIG_H, BIG_W))
    for x, y, k in hot:
        heat += k * np.exp(-((xs - x) ** 2 + (ys - y) ** 2) / (2 * (7 + 5 * k) ** 2))
    heat = np.clip(heat, 0, 1)
    worn = 0.3 + 0.7 * smoothstep(-1.2, 0.4, big_noise(seed + 70, 16))
    lines = np.maximum.reduce([parts["outer"], parts["fine"] * 0.8, parts["figure"]])
    lit = lines * np.clip(worn * 0.45 + heat * 0.65, 0, 1) * 0.9
    runes = parts["runes"] * (0.35 + 0.4 * worn) * 0.9
    every = np.maximum(lines, parts["runes"])
    image = image * (1 - 0.3 * np.clip(gaussian_filter(every, 5) * 2.2, 0, 1))[..., None]
    h = heat[..., None]
    glow = np.array(GREEN_GLOW, float) * (1 - h) + np.array(EMBER_GLOW, float) * h
    core = np.array(GREEN_CORE, float) * (1 - h) + np.array(EMBER_CORE, float) * h
    image = paint_over(image, SOUL_GLOW, np.clip(gaussian_filter(runes, 3) * 1.1, 0, 0.35))
    image = paint_over(image, glow, np.clip(gaussian_filter(lit, 3) * 1.3, 0, 0.5))
    image = paint_over(image, SOUL_CORE, np.clip(runes, 0, 1) * 0.6)
    return paint_over(image, core, np.clip(lit, 0, 1) * 0.7)


SURFACES = {
    "felt-green": {"label": "Tavern felt", "make": lambda: felt((38, 100, 62), 11)},
    "felt-crimson": {"label": "Crimson felt", "make": lambda: felt((122, 32, 40), 12)},
    "felt-blue": {"label": "Royal felt", "make": lambda: felt((34, 58, 120), 13)},
    "felt-violet": {"label": "Arcane felt", "make": lambda: felt((76, 44, 112), 14)},
    "ebony": {"label": "Tavern ebony", "make": ebony, "whole": True},
    "felstone": {"label": "Fel-scorched stone", "make": lambda: fel_stone(23)},
    "lounge-velvet": {"label": "Lounge velvet", "make": lambda: lounge_velvet(41), "whole": True},
    "lounge-cloth": {"label": "Lounge cloth", "make": lambda: lounge_velvet(41, lace=False), "whole": True},
    "eldritch-cloth": {"label": "Eldritch cloth", "make": lambda: eldritch_cloth(61), "whole": True},
    "starfield": {"label": "Celestial stars", "make": lambda: starfield(45), "whole": True},
}


def export(out):
    out.mkdir(parents=True, exist_ok=True)
    for name, spec in SURFACES.items():
        pixels = np.clip(spec["make"](), 0, 255).astype(np.uint8)
        Image.fromarray(pixels, "RGB").save(out / f"{name}.tga")


def swatch(out, name, width=292, height=208):
    """The surface as the felt draws it: tiled, or one picture cropped to fit."""
    tile = Image.open(out / f"{name}.tga").convert("RGBA")
    image = Image.new("RGBA", (width, height))
    if SURFACES[name].get("whole"):
        image.alpha_composite(tile.crop((0, 0, width, height)))
    else:
        for y in range(0, height, SIZE):
            for x in range(0, width, SIZE):
                image.alpha_composite(tile, (x, y))
    return image


def preview(out, path):
    from PIL import ImageFont
    root = Path(__file__).resolve().parent.parent
    font = ImageFont.truetype(str(root / "media" / "Inter-Medium.ttf"), 16)
    small = ImageFont.truetype(str(root / "media" / "Inter-Regular.ttf"), 12)
    names = list(SURFACES)
    cols, w, h = 3, 292, 208
    rows = (len(names) + cols - 1) // cols
    sheet = Image.new("RGBA", (24 + cols * (w + 24), 24 + rows * (h + 44)), (22, 19, 28, 255))
    draw = ImageDraw.Draw(sheet)
    for i, name in enumerate(names):
        x, y = 24 + (i % cols) * (w + 24), 24 + (i // cols) * (h + 44)
        draw.text((x, y), SURFACES[name]["label"], fill=(232, 220, 250), font=font)
        image = swatch(out, name)
        sheet.alpha_composite(image, (x, y + 26))
    sheet.convert("RGB").save(path)


if __name__ == "__main__":
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "out")
    export(out)
    if "--preview" in sys.argv:
        preview(out, out / "surfaces-preview.png")
