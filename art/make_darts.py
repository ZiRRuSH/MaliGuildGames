"""Darts art: three board styles, the dart, slider pieces and the Cricket marks.

    python3 make_darts.py <out folder> [--preview]

The board image spans radius 1.3, where 1.0 is the outside of the double ring,
matching RADIUS and the ring sizes in games/Darts.lua.
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy.ndimage import gaussian_filter

ROOT = Path(__file__).resolve().parent.parent
ORDER = [20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5]
SPAN = 1.3
# Fractions of the double ring's outer edge, from a regulation 170 mm board.
BULL, OUTER_BULL = 6.35 / 170, 15.9 / 170
TRIPLE_IN, TRIPLE_OUT = 99 / 170, 107 / 170
DOUBLE_IN = 162 / 170

STYLES = {
    "classic": {
        "singles": ((26, 24, 24), (226, 210, 168)),
        "rings": ((200, 42, 40), (28, 132, 68)),
        "bulls": ((28, 132, 68), (200, 42, 40)),
        "surround": (20, 18, 18), "wire": (196, 198, 204), "numbers": (240, 236, 226), "glow": None,
    },
    "fel": {
        "singles": ((18, 22, 16), (58, 70, 40)),
        "rings": ((96, 196, 54), (86, 46, 118)),
        "bulls": ((86, 46, 118), (128, 232, 70)),
        "surround": (12, 14, 10), "wire": (84, 120, 60), "numbers": (160, 255, 110), "glow": (90, 220, 50),
    },
    "arcane": {
        "singles": ((30, 24, 54), (128, 116, 168)),
        "rings": ((150, 86, 230), (48, 160, 182)),
        "bulls": ((48, 160, 182), (196, 140, 255)),
        "surround": (18, 14, 32), "wire": (190, 176, 230), "numbers": (226, 210, 255), "glow": (160, 110, 255),
    },
}


def board(style, size=512, ss=2):
    n = size * ss
    spec = STYLES[style]
    ys, xs = np.mgrid[0:n, 0:n].astype(float)
    x = (xs + 0.5 - n / 2) / (n / 2) * SPAN
    y = (n / 2 - ys - 0.5) / (n / 2) * SPAN
    r = np.hypot(x, y)
    angle = (np.degrees(np.arctan2(x, y)) + 9) % 360
    segment = (angle // 18).astype(int)
    odd = segment % 2

    rng = np.random.default_rng(5)
    sisal = gaussian_filter(rng.random((n, n)), (0.6 * ss, 0.6 * ss))
    sisal = (sisal - sisal.mean()) / sisal.std()
    fibre = 1 + sisal * 0.035

    def pick(pair):
        a, b = np.array(pair[0], float), np.array(pair[1], float)
        return np.where(odd[..., None] == 0, a, b)

    image = np.zeros((n, n, 3))
    image[:] = spec["surround"]
    single = pick(spec["singles"])
    ring = pick(spec["rings"])
    inside = r <= 1
    image[inside] = single[inside]
    rings = inside & (((r >= TRIPLE_IN) & (r <= TRIPLE_OUT)) | (r >= DOUBLE_IN))
    image[rings] = ring[rings]
    image[r <= OUTER_BULL] = spec["bulls"][0]
    image[r <= BULL] = spec["bulls"][1]
    image[inside] *= fibre[inside][..., None]

    wire = np.zeros((n, n))
    px = 1 / (n / 2) * SPAN
    for radius in (BULL, OUTER_BULL, TRIPLE_IN, TRIPLE_OUT, DOUBLE_IN, 1.0):
        wire = np.maximum(wire, np.clip(1 - np.abs(r - radius) / (1.3 * px), 0, 1))
    edge = np.abs(((angle % 18) - 9) - 9 + 18 * (angle % 18 < 9))
    spoke = np.clip(1 - np.minimum(angle % 18, 18 - angle % 18) * np.pi / 180 * r / (1.1 * px), 0, 1)
    spoke *= (r >= OUTER_BULL) & (r <= 1.0)
    wire = np.maximum(wire, spoke)
    del edge
    image = image * (1 - wire[..., None] * 0.85) + np.array(spec["wire"], float) * wire[..., None] * 0.85

    rim = np.clip(1 - np.abs(r - SPAN + 0.03) / 0.03, 0, 1)
    image = image * (1 - rim[..., None] * 0.5)
    shading = np.clip(1.08 - 0.18 * (r / SPAN) ** 2 + 0.06 * (y - x) / SPAN, 0.7, 1.15)
    image *= shading[..., None]

    alpha = np.clip((SPAN - r) / px * 1.0, 0, 1) * 255
    rgba = np.dstack([np.clip(image, 0, 255), alpha]).astype(np.uint8)
    out = Image.fromarray(rgba, "RGBA")

    font = ImageFont.truetype(str(ROOT / "media" / "Inter-Medium.ttf"), int(n * 0.052))
    text = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    draw = ImageDraw.Draw(text)
    for index, number in enumerate(ORDER):
        a = math.radians(index * 18)
        cx = n / 2 + math.sin(a) * (1.15 / SPAN) * n / 2
        cy = n / 2 - math.cos(a) * (1.15 / SPAN) * n / 2
        draw.text((cx, cy), str(number), font=font, fill=spec["numbers"] + (255,), anchor="mm")
    if spec["glow"]:
        glow = Image.new("RGBA", (n, n), spec["glow"] + (0,))
        glow.putalpha(text.getchannel("A").filter(ImageFilter.GaussianBlur(5 * ss)).point(lambda v: int(v * 0.9)))
        out.alpha_composite(glow)
    out.alpha_composite(text)
    return out.resize((size, size), Image.LANCZOS)


def dart(size=64, ss=4):
    """Tip at the centre, the dart rising up and to the right, as if stuck in the board."""
    n = size * ss
    body = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    flight = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(body)
    c = n / 2
    ux, uy = math.cos(math.radians(-50)), math.sin(math.radians(-50))
    vx, vy = -uy, ux

    def at(t, s=0):
        return (c + ux * t * n + vx * s * n, c + uy * t * n + vy * s * n)

    d.line([at(0), at(0.08)], fill=(200, 204, 210, 255), width=int(0.018 * n))
    d.polygon([at(0.08, -0.022), at(0.24, -0.026), at(0.24, 0.026), at(0.08, 0.022)], fill=(110, 112, 120, 255))
    for t in (0.11, 0.14, 0.17, 0.20):
        d.line([at(t, -0.024), at(t, 0.024)], fill=(60, 60, 66, 255), width=int(0.01 * n))
    d.line([at(0.1, -0.012), at(0.23, -0.012)], fill=(190, 194, 202, 180), width=int(0.008 * n))
    d.line([at(0.24), at(0.36)], fill=(40, 40, 46, 255), width=int(0.024 * n))
    f = ImageDraw.Draw(flight)
    f.polygon([at(0.33), at(0.46, -0.1), at(0.49, -0.1), at(0.45)], fill=255)
    f.polygon([at(0.33), at(0.46, 0.1), at(0.49, 0.1), at(0.45)], fill=255)
    shadow = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    shadow.putalpha(Image.alpha_composite(body, Image.merge("RGBA", [flight] * 4)).getchannel("A")
                    .filter(ImageFilter.GaussianBlur(3 * ss)).point(lambda v: int(v * 0.45)))
    shadow = shadow.transform((n, n), Image.AFFINE, (1, 0, -3 * ss, 0, 1, -6 * ss))
    base = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    base.alpha_composite(shadow)
    base.alpha_composite(body)
    flight_rgba = Image.new("RGBA", (n, n), (255, 255, 255, 0))
    flight_rgba.putalpha(flight)
    small = lambda im: im.resize((size, size), Image.LANCZOS)
    return small(base), small(flight_rgba)


def white(draw_fn, size=32, ss=8):
    n = size * ss
    mask = Image.new("L", (n, n), 0)
    draw_fn(ImageDraw.Draw(mask), n)
    image = Image.new("RGBA", (n, n), (255, 255, 255, 0))
    image.putalpha(mask)
    return image.resize((size, size), Image.LANCZOS)


def mark(count):
    def draw(d, n):
        w = int(n * 0.12)
        d.line([(n * 0.24, n * 0.76), (n * 0.76, n * 0.24)], fill=255, width=w)
        if count >= 2:
            d.line([(n * 0.24, n * 0.24), (n * 0.76, n * 0.76)], fill=255, width=w)
        if count >= 3:
            d.ellipse([n * 0.06, n * 0.06, n * 0.94, n * 0.94], outline=255, width=int(n * 0.09))
    return white(draw)


def marker(pointing):
    """A slider handle: a triangle pointing up (under the board) or left (beside it)."""
    def draw(d, n):
        if pointing == "up":
            d.polygon([(n * 0.5, n * 0.14), (n * 0.14, n * 0.78), (n * 0.86, n * 0.78)], fill=255)
        else:
            d.polygon([(n * 0.14, n * 0.5), (n * 0.78, n * 0.14), (n * 0.78, n * 0.86)], fill=255)
    return white(draw)


def hit_mark(size=32, ss=8):
    """Where a dart landed, for the plain style: a white X (tinted per player) with a dark edge."""
    n = size * ss
    shape = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(shape)
    for a, b in (((0.22, 0.22), (0.78, 0.78)), ((0.22, 0.78), (0.78, 0.22))):
        d.line([(a[0] * n, a[1] * n), (b[0] * n, b[1] * n)], fill=255, width=int(n * 0.13))
    edge = shape.filter(ImageFilter.MaxFilter(int(n * 0.08) | 1))
    image = Image.new("RGBA", (n, n), (20, 18, 22, 0))
    image.putalpha(edge.point(lambda v: int(v * 0.85)))
    core = Image.new("RGBA", (n, n), (255, 255, 255, 0))
    core.putalpha(shape)
    image.alpha_composite(core)
    return image.resize((size, size), Image.LANCZOS)


def export(out):
    out.mkdir(parents=True, exist_ok=True)
    for style in STYLES:
        board(style).save(out / f"board-{style}.tga")
    body, flight = dart()
    body.save(out / "dart.tga")
    flight.save(out / "dart-flight.tga")
    for count in (1, 2, 3):
        mark(count).save(out / f"mark-{count}.tga")
    hit_mark().save(out / "hit-x.tga")
    marker("up").save(out / "marker-up.tga")
    marker("left").save(out / "marker-left.tga")


def preview(out, path):
    wall = Image.open(ROOT / "media" / "surfaces" / "oak.tga").convert("RGBA")
    sheet = Image.new("RGBA", (3 * 340 + 20, 360), (22, 19, 28, 255))
    colors = [(230, 70, 60), (70, 140, 240), (240, 200, 70)]
    body = Image.open(out / "dart.tga")
    flight = Image.open(out / "dart-flight.tga")
    for i, style in enumerate(STYLES):
        x0 = 20 + i * 340
        sheet.alpha_composite(wall.crop((0, 0, 320, 256)).resize((320, 320)), (x0, 20))
        b = Image.open(out / f"board-{style}.tga").resize((290, 290), Image.LANCZOS)
        sheet.alpha_composite(b, (x0 + 15, 35))
        scale = 145 / SPAN
        for (r, a), color in zip(((0.6, 0), (0.6, 18), (0.08, 120)), colors):
            px = x0 + 15 + 145 + math.sin(math.radians(a)) * r * scale
            py = 35 + 145 - math.cos(math.radians(a)) * r * scale
            tinted = Image.new("RGBA", flight.size, color + (0,))
            tinted.putalpha(flight.getchannel("A"))
            sheet.alpha_composite(body, (int(px - 32), int(py - 32)))
            sheet.alpha_composite(tinted, (int(px - 32), int(py - 32)))
    sheet.convert("RGB").save(path)


if __name__ == "__main__":
    folder = Path(sys.argv[1] if len(sys.argv) > 1 else "out")
    export(folder)
    if "--preview" in sys.argv:
        preview(folder, folder / "darts-preview.png")
