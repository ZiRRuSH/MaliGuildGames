"""Table surfaces for the dice games: 256x256 TGA tiles that repeat without seams,
or one 512x256 picture for a surface that shouldn't repeat.

    python3 make_surfaces.py <out folder> [--preview]

Also writes the shared tray shade, a die shadow and the goblin gear.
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


def oak():
    """One solid slab, 512x256 and drawn once: a single board can't repeat."""
    ss, width, height = 2, 512, 256
    w, h = width * ss, height * ss

    def field(seed, blur, stretch=(1, 1)):
        rng = np.random.default_rng(seed)
        f = gaussian_filter(rng.random((h, w)), (blur * ss * stretch[1], blur * ss * stretch[0]), mode="reflect")
        f -= f.min()
        return f / f.max()

    ys, xs = np.mgrid[0:h, 0:w].astype(float) / ss
    warp = (field(31, 26, (4, 1)) - 0.5) * 50 + (field(32, 5, (8, 1)) - 0.5) * 6
    dy = ys - 160 + warp
    rings = np.sqrt(dy * dy + 900) + ((xs - 360) / 90) ** 2 * 5
    knot = np.hypot((xs - 110) / 1.7, ys - 62)
    rings += 26 * np.exp(-(knot / 16) ** 2) + field(35, 12) * 14
    ring = (rings / (8 + field(37, 40) * 5)) % 1
    late = np.exp(-((ring - 0.8) / 0.07) ** 2) * 0.6 + np.exp(-((ring - 0.35) / 0.05) ** 2) * 0.18
    dark = np.clip(0.15 + late * 0.75 + (field(33, 0.5, (40, 1)) - 0.5) * 0.5
                   + (field(36, 1.5, (20, 1)) - 0.5) * 0.25 + (field(34, 50) - 0.5) * 0.3, 0, 1)
    image = np.array((150, 102, 60), float) * (1 - dark[..., None]) + np.array((92, 56, 30), float) * dark[..., None]
    image *= 1 - (np.clip(1 - knot / 6, 0, 1) ** 0.7)[..., None] * 0.55
    image += (np.clip(1 - np.hypot(xs - 140, ys - 30) / 320, 0, 1) ** 2 * 22)[..., None]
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


def goblin_felt(seed):
    image = felt((26, 78, 48), seed)
    ys, xs = np.mgrid[0:SIZE, 0:SIZE]
    diamond = (np.abs(((xs + ys) % 32) - 16) < 1) | (np.abs(((xs - ys) % 32) - 16) < 1)
    return mix(image, (60, 120, 70), diamond * 0.35)


def sand(seed):
    warp = noise(seed, 18) * 40 + noise(seed + 1, 6) * 8
    ys, xs = np.mgrid[0:SIZE, 0:SIZE].astype(float)
    ripple = np.sin((ys + warp + xs * 0.0) / SIZE * math.tau * 9) * 0.5 + 0.5
    ripple = ripple ** 2.2
    grit = noise(seed + 2, 0.5)
    image = tint((160, 128, 84), 0.82 + ripple * 0.22 + grit * 0.14)
    shade = np.clip(noise(seed + 3, 30) - 0.5, 0, 1)
    return mix(image, (118, 88, 52), shade * 0.7)


def ice(seed):
    depth = layers(seed, (6, 1), (24, 2))
    image = tint((58, 92, 122), 0.74 + depth * 0.5)
    streak = noise(seed + 1, 1.5, stretch=(1, 14))
    image = mix(image, (200, 225, 240), np.clip(streak - 0.62, 0, 1) * 1.4)
    crack = voronoi_edges(seed + 2, 10, 1.6)
    image = mix(image, (210, 236, 250), crack * 0.55)
    image = mix(image, (34, 56, 80), np.roll(crack, 2, axis=0) * (1 - crack) * 0.4)
    frost = noise(seed + 3, 0.6)
    return mix(image, (235, 245, 255), np.clip(frost - 0.86, 0, 1) * 3)


SURFACES = {
    "felt-green": {"label": "Tavern felt", "make": lambda: felt((38, 100, 62), 11), "edge": (20, 52, 32)},
    "felt-crimson": {"label": "Crimson felt", "make": lambda: felt((122, 32, 40), 12), "edge": (62, 14, 20)},
    "felt-blue": {"label": "Royal felt", "make": lambda: felt((34, 58, 120), 13), "edge": (16, 28, 66)},
    "felt-violet": {"label": "Arcane felt", "make": lambda: felt((76, 44, 112), 14), "edge": (40, 22, 62)},
    "goblin": {"label": "Goblin casino", "make": lambda: goblin_felt(15), "edge": (212, 170, 70)},
    "oak": {"label": "Oak table", "make": oak, "edge": (48, 28, 16), "whole": True},
    "felstone": {"label": "Fel-scorched stone", "make": lambda: fel_stone(23), "edge": (60, 150, 40)},
    "sand": {"label": "Desert sand", "make": lambda: sand(27), "edge": (102, 76, 44)},
    "ice": {"label": "Frozen lake", "make": lambda: ice(28), "edge": (150, 196, 224)},
}


def shade():
    """Dark toward the tray's rim, clear in the middle; stretched over the whole tray."""
    n = 128
    ys, xs = np.mgrid[0:n, 0:n].astype(float)
    edge = np.minimum(np.minimum(xs, n - 1 - xs), np.minimum(ys, n - 1 - ys)) / (n / 2)
    alpha = np.clip(1 - edge / 0.38, 0, 1) ** 1.8 * 200
    image = np.zeros((n, n, 4), np.uint8)
    image[..., 3] = alpha.astype(np.uint8)
    return Image.fromarray(image, "RGBA")


def die_shadow():
    n = 64
    mask = Image.new("L", (n * 4, n * 4), 0)
    ImageDraw.Draw(mask).rounded_rectangle([40, 40, n * 4 - 40, n * 4 - 40], radius=50, fill=150)
    mask = mask.filter(ImageFilter.GaussianBlur(18)).resize((n, n), Image.LANCZOS)
    image = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    image.putalpha(mask)
    return image


def gear():
    n, ss = 64, 4
    big = n * ss
    mask = Image.new("L", (big, big), 0)
    d = ImageDraw.Draw(mask)
    c = big / 2
    teeth = 10
    points = []
    for k in range(teeth * 4):
        a = k / (teeth * 4) * math.tau
        r = 0.44 if (k % 4) in (1, 2) else 0.34
        points.append((c + math.cos(a) * r * big, c + math.sin(a) * r * big))
    d.polygon(points, fill=255)
    d.ellipse([c - 0.14 * big, c - 0.14 * big, c + 0.14 * big, c + 0.14 * big], fill=0)
    mask = mask.resize((n, n), Image.LANCZOS)
    light = Image.new("RGBA", (n, n), (236, 196, 90, 0))
    light.putalpha(mask.point(lambda v: int(v * 0.85)))
    return light


def export(out):
    out.mkdir(parents=True, exist_ok=True)
    for name, spec in SURFACES.items():
        pixels = np.clip(spec["make"](), 0, 255).astype(np.uint8)
        Image.fromarray(pixels, "RGB").save(out / f"{name}.tga")
    shade().save(out / "shade.tga")
    die_shadow().save(out / "die-shadow.tga")
    gear().save(out / "gear.tga")


def tray(out, name, dice_folder, width=292, height=208):
    """The tray as the game draws it: tiled surface, shade, trim, dice with shadows."""
    tile = Image.open(out / f"{name}.tga").convert("RGBA")
    image = Image.new("RGBA", (width, height))
    if SURFACES[name].get("whole"):
        image.alpha_composite(tile.crop((0, 0, width, height)))
    else:
        for y in range(0, height, SIZE):
            for x in range(0, width, SIZE):
                image.alpha_composite(tile, (x, y))
    image.alpha_composite(Image.open(out / "shade.tga").resize((width, height), Image.BICUBIC))
    if name == "goblin":
        g = Image.open(out / "gear.tga").resize((26, 26), Image.LANCZOS)
        for x, y in ((6, 6), (width - 32, 6), (6, height - 32), (width - 32, height - 32)):
            image.alpha_composite(g, (x, y))
    edge = SURFACES[name]["edge"]
    ImageDraw.Draw(image).rectangle([0, 0, width - 1, height - 1], outline=edge + (255,), width=2)
    shadow = Image.open(out / "die-shadow.tga")
    sets = ["bone", "bone", "bone", "fel", "fel", "fel"]
    faces = [1, 5, 5, 3, 1, 6]
    for i in range(6):
        col, row = i % 3, i // 3
        x, y = 44 + col * 72, 12 + row * 66
        image.alpha_composite(shadow.resize((60, 60)), (x - 2, y + 2))
        image.alpha_composite(Image.open(dice_folder / f"{sets[i]}-{faces[i]}.tga").resize((50, 50), Image.LANCZOS), (x, y))
    for i, (s, f) in enumerate((("classic", 1), ("classic", 1), ("shard", 5))):
        x, y = 47 + i * 34, 170
        image.alpha_composite(shadow.resize((34, 34)), (x - 2, y + 1))
        image.alpha_composite(Image.open(dice_folder / f"{s}-{f}.tga").resize((28, 28), Image.LANCZOS), (x, y))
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
        image = tray(out, name, root / "media" / "dice")
        sheet.alpha_composite(image, (x, y + 26))
        ImageDraw.Draw(sheet).text((x + 47, y + 26 + 154), "Set aside this turn", fill=(255, 210, 0), font=small,
                                   stroke_width=1, stroke_fill=(0, 0, 0))
    sheet.convert("RGB").save(path)


if __name__ == "__main__":
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "out")
    export(out)
    if "--preview" in sys.argv:
        preview(out, out / "surfaces-preview.png")
