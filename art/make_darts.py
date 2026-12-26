"""Darts art: six board styles, the dart, slider pieces, a pub cabinet with chalkboard doors for
each room, and hand-drawn chalk marks.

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
        "cracks": (110, 240, 70),
    },
    "arcane": {
        "singles": ((22, 16, 50), (66, 42, 132)),
        "rings": ((222, 174, 76), (178, 150, 255)),
        "bulls": ((178, 150, 255), (244, 200, 100)),
        "surround": (14, 10, 30), "wire": (206, 200, 228), "numbers": (252, 236, 196), "glow": (240, 190, 90),
        "stars": True, "starry": 0.45,
    },
    "mali": {
        "singles": ((30, 14, 40), (78, 36, 102)),
        "rings": ((255, 72, 186), (70, 206, 255)),
        "bulls": ((70, 206, 255), (255, 72, 186)),
        "surround": (16, 8, 22), "wire": (196, 176, 214), "numbers": (255, 220, 244), "glow": (255, 80, 200),
        "neon": True, "glitter": 0.9,
    },
    "tavern": {
        "singles": ((44, 30, 22), (212, 186, 140)),
        "rings": ((146, 50, 32), (66, 100, 52)),
        "bulls": ((66, 100, 52), (146, 50, 32)),
        "surround": (34, 24, 18), "wire": (186, 150, 96), "numbers": (240, 222, 182), "glow": None,
    },
    "frost": {
        "singles": ((28, 46, 84), (214, 228, 240)),
        "rings": ((176, 34, 76), (104, 164, 216)),
        "bulls": ((104, 164, 216), (176, 34, 76)),
        "surround": (16, 24, 40), "wire": (222, 232, 244), "numbers": (238, 246, 252), "glow": (150, 200, 255),
    },
}

# Each room's cabinet: the wood, a darker edge, the hinges, and an optional trim or iron bands.
CABINETS = {
    "cardroom": {"wood": (112, 46, 32), "edge": (52, 20, 14), "hinge": (206, 168, 92), "trim": None, "bands": False},
    "lounge": {"wood": (40, 26, 48), "edge": (16, 10, 20), "hinge": (206, 200, 220), "trim": (170, 90, 230),
               "bands": False, "back": (20, 9, 26)},
    "tavern": {"wood": (122, 80, 44), "edge": (58, 36, 18), "hinge": (96, 92, 88), "trim": None, "bands": False},
    "felden": {"wood": (58, 50, 42), "edge": (24, 20, 16), "hinge": (120, 126, 128), "trim": None, "bands": True,
               "back": (9, 15, 9)},
    "terrace": {"wood": (60, 46, 120), "edge": (22, 16, 46), "hinge": (220, 182, 100), "trim": (214, 176, 92),
                "bands": False, "back": (13, 9, 30)},
}
# The cabinet as the game draws it: a 344 px square frame with 170 px doors, 14 px of wood around the inside.
CAB, DOOR, LIP = 560, 160, 16
FACE_IN_RECESS = 498 / (CAB - 2 * LIP)


def board(style, size=512, ss=2, lights=False):
    """The board's face. With lights, only the parts that glow (neon, cracks, stars and the
    numbers' glow) on black, for the game to brighten and dim on top of the face."""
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
    emit = np.zeros((n, n, 3))
    light_single = inside & ~rings & (r > OUTER_BULL) & (odd == 1)
    if spec.get("pearl"):
        shimmer = gaussian_filter(rng.standard_normal((n, n)), 14 * ss)
        shimmer = shimmer / shimmer.std()
        tint = np.dstack([shimmer * 4, -shimmer * 3, shimmer * 2])
        image[light_single] += tint[light_single]
    open_area = inside & ~rings & (r > OUTER_BULL)
    if spec.get("glitter"):
        fleck = (rng.random((n, n)) > 0.9955) * (0.35 + 0.65 * rng.random((n, n)))
        fleck = gaussian_filter(fleck, 0.6 * ss) * 5
        hue = rng.random((n, n)) > 0.5
        color = np.where(hue[..., None], np.array((255, 140, 220.0)), np.array((226, 232, 255.0)))
        image += color * np.clip(fleck * open_area, 0, 1)[..., None] * spec["glitter"]
    if spec.get("cracks"):
        from scipy.spatial import cKDTree
        warp = [gaussian_filter(rng.standard_normal((n, n)), 7 * ss) for _ in range(2)]
        warp = [w / w.std() * 3 * ss for w in warp]
        vein = 0
        for count, width, weight in ((90, 0.9, 1.0), (360, 0.6, 0.55)):
            points = rng.random((count, 2)) * n
            near, _ = cKDTree(points).query(points, k=2)
            points = points[near[:, 1] > n / math.sqrt(count) * 0.35]
            q = np.dstack([ys + warp[0], xs + warp[1]]).reshape(-1, 2)
            d, _ = cKDTree(points).query(q, k=2)
            gap = (d[:, 1] - d[:, 0]).reshape(n, n)
            vein = np.maximum(vein, np.clip(1 - gap / (width * ss), 0, 1) * weight)
        rim = np.clip((r - 1.015) / 0.02, 0, 1) * np.clip((SPAN - 0.04 - r) / 0.03, 0, 1)
        for index in range(20):
            a = math.radians(index * 18)
            rim *= np.clip((np.hypot(x - math.sin(a) * 1.15, y - math.cos(a) * 1.15) - 0.06) / 0.05, 0, 1)
        vein = vein * rim
        halo = np.minimum(gaussian_filter(vein, 2.5 * ss), 0.22)
        glow = np.array(spec["cracks"], float)
        image = image * (1 - vein[..., None] * 0.6) + glow * vein[..., None] * 0.8 + glow * halo[..., None] * 0.6
        emit += glow * vein[..., None] * 0.8 + glow * halo[..., None] * 0.6
    if spec.get("stars"):
        speck = (rng.random((n, n)) > 0.9965) * (0.4 + 0.6 * rng.random((n, n)))
        speck = gaussian_filter(speck, 0.7 * ss) * 6
        field = (r > 1.02) + inside * ~rings * (r > OUTER_BULL) * spec.get("starry", 0)
        image += np.array((255, 244, 214), float) * np.clip(speck * field, 0, 1)[..., None]
        emit += np.array((255, 244, 214), float) * np.clip(speck * field, 0, 1)[..., None]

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
    if spec.get("neon"):
        # Everything that scores glows like a neon tube. The bull and the double bull each
        # keep their glow to their own side of a dark gap, so they never run together.
        def glow(mask, sigma):
            return np.dstack([gaussian_filter(image[..., c] * mask, sigma * ss) for c in range(3)])
        outside = np.clip((r - BULL) / px, 0, 1)[..., None]
        twentyfive = ((r > BULL) & (r <= OUTER_BULL)).astype(float)
        fifty = (r <= BULL).astype(float)
        lit = rings.astype(float)
        halo = glow(lit, 5) + glow(twentyfive, 4) * outside + glow(fifty, 2.5) * (1 - outside) * 0.8
        gap = np.clip(1 - np.abs(r - BULL) / (1.4 * px), 0, 1)[..., None]
        emit += (halo * 0.9 + image * (lit + twentyfive + fifty)[..., None] * 0.3) * (1 - gap)
        image = (image + halo * 0.9) * (1 - gap * 0.85)

    rim = np.clip(1 - np.abs(r - SPAN + 0.03) / 0.03, 0, 1)
    image = image * (1 - rim[..., None] * 0.5)
    shading = np.clip(1.08 - 0.18 * (r / SPAN) ** 2 + 0.06 * (y - x) / SPAN, 0.7, 1.15)
    image *= shading[..., None]

    alpha = np.clip((SPAN - r) / px * 1.0, 0, 1) * 255
    if lights:
        image, alpha = emit, np.full((n, n), 255.0)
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
    if lights:
        out.alpha_composite(Image.merge("RGBA", (*Image.new("RGB", (n, n), spec["glow"] or (0, 0, 0)).split(),
                                                 text.getchannel("A").point(lambda v: int(v * 0.5)))))
        out = Image.merge("RGBA", (*out.convert("RGB").split(), Image.new("L", (n, n), 255)))
    else:
        out.alpha_composite(text)
    return out.resize((size, size), Image.LANCZOS)


def backlight(size=256):
    """Light behind a dark board, for the cabinet's recess: brightest at the board's edge,
    gone before the recess's own edge, so it never spills onto the wood."""
    ys, xs = np.mgrid[0:size, 0:size].astype(float) + 0.5
    x, y = xs / size * 2 - 1, ys / size * 2 - 1
    d = np.hypot(x, y)
    edge = FACE_IN_RECESS
    glow = np.exp(-np.clip(d - edge, 0, None) / 0.13) * (d > edge - 0.05)
    fade = np.clip((1 - np.maximum(np.abs(x), np.abs(y))) / 0.07, 0, 1)
    alpha = np.clip(glow * fade, 0, 1) * 255
    return Image.fromarray(np.dstack([np.full((size, size, 3), 255.0), alpha]).astype(np.uint8), "RGBA")


def grain(w, h, seed, along=0):
    """Wood: long streaks one way, fine noise the other, between about 0.8 and 1.1."""
    rng = np.random.default_rng(seed)
    if along == 0:
        streak = gaussian_filter(rng.random((h, w)), (max(1, h / 90), w / 6), mode="wrap")
    else:
        streak = gaussian_filter(rng.random((h, w)), (h / 6, max(1, w / 90)), mode="wrap")
    streak = (streak - streak.min()) / (streak.max() - streak.min() + 1e-9)
    fine = gaussian_filter(rng.random((h, w)), 0.7)
    return 0.8 + 0.24 * streak + 0.06 * (fine - 0.5)


def wood_panel(w, h, spec, seed, along=0):
    tone = np.array(spec["wood"], float)[None, None, :] * grain(w, h, seed, along)[..., None]
    return tone


def bevel(arr, x0, y0, x1, y1, width, light=1.18, dark=0.7):
    arr[y0:y0 + width, x0:x1] *= light
    arr[y0:y1, x0:x0 + width] *= light
    arr[y1 - width:y1, x0:x1] *= dark
    arr[y0:y1, x1 - width:x1] *= dark


def to_image(arr, alpha=None):
    rgba = np.dstack([np.clip(arr, 0, 255), np.full(arr.shape[:2], 255.0) if alpha is None else alpha])
    return Image.fromarray(rgba.astype(np.uint8), "RGBA")


def cabinet(room, size=512):
    """The cabinet's middle: a frame around a dark recess the board hangs in."""
    spec = CABINETS[room]
    arr = wood_panel(size, size, spec, 11 + len(room))
    lip = round(LIP / CAB * size)
    edge = np.array(spec["edge"], float)
    arr[:4, :], arr[-4:, :], arr[:, :4], arr[:, -4:] = edge, edge, edge, edge
    bevel(arr, 4, 4, size - 4, size - 4, 3)
    inner = arr[lip:size - lip, lip:size - lip]
    n = size - 2 * lip
    ys, xs = np.mgrid[0:n, 0:n].astype(float)
    depth = np.minimum(np.minimum(xs, n - 1 - xs), np.minimum(ys, n - 1 - ys))
    shade = 0.55 + 0.45 * np.clip(depth / (n * 0.12), 0, 1)
    rng = np.random.default_rng(3)
    cork = gaussian_filter(rng.random((n, n)), 1.2)
    back = np.array(spec.get("back", (30, 22, 17)), float)[None, None, :] * (0.85 + 0.3 * cork[..., None]) * shade[..., None]
    inner[:] = back
    arr[lip - 2:lip, lip - 2:size - lip + 2] *= 0.6
    arr[lip - 2:size - lip + 2, lip - 2:lip] *= 0.6
    if spec["trim"]:
        trim = np.array(spec["trim"], float)
        arr[lip - 5:lip - 3, lip - 5:size - lip + 5] = trim
        arr[size - lip + 3:size - lip + 5, lip - 5:size - lip + 5] = trim
        arr[lip - 5:size - lip + 5, lip - 5:lip - 3] = trim
        arr[lip - 5:size - lip + 5, size - lip + 3:size - lip + 5] = trim
    if spec["bands"]:
        band = np.array(spec["hinge"], float) * 0.55
        for y in (round(size * 0.18), round(size * 0.78)):
            arr[y:y + 10, :lip] = band
            arr[y:y + 10, size - lip:] = band
    return to_image(arr)


def slate(w, h, seed):
    rng = np.random.default_rng(seed)
    smudge = gaussian_filter(rng.random((h, w)), w / 14)
    smudge = (smudge - smudge.min()) / (smudge.max() - smudge.min() + 1e-9)
    fine = rng.random((h, w))
    arr = np.array((34, 42, 38), float)[None, None, :] * (0.82 + 0.36 * smudge[..., None] + 0.05 * fine[..., None])
    return arr


def door(room, w=None, h=512):
    """One door, hinge on the right: a wooden frame around a chalkboard. The game mirrors it for the other side.
    It's drawn at the door's own shape, then stretched to a 256-wide texture that the game squeezes back."""
    if w is None:
        return door(room, round(DOOR / CAB * h), h).resize((256, h), Image.LANCZOS)
    spec = CABINETS[room]
    arr = wood_panel(w, h, spec, 23 + len(room), along=1)
    lip = round(LIP / DOOR * w)
    lip_y = round(LIP / CAB * h)
    edge = np.array(spec["edge"], float)
    arr[:4, :], arr[-4:, :], arr[:, :4], arr[:, -4:] = edge, edge, edge, edge
    bevel(arr, 4, 4, w - 4, h - 4, 3)
    arr[lip_y:h - lip_y, lip:w - lip] = slate(w - 2 * lip, h - 2 * lip_y, 5 + len(room))
    arr[lip_y - 3:lip_y, lip - 3:w - lip + 3] *= 0.55
    arr[lip_y:h - lip_y, lip - 3:lip] *= 0.55
    arr[h - lip_y:h - lip_y + 3, lip - 3:w - lip + 3] *= 1.15
    arr[lip_y:h - lip_y, w - lip:w - lip + 3] *= 1.15
    if spec["trim"]:
        trim = np.array(spec["trim"], float)
        arr[lip_y - 6:lip_y - 4, lip - 6:w - lip + 6] = trim
        arr[h - lip_y + 4:h - lip_y + 6, lip - 6:w - lip + 6] = trim
    if spec["bands"]:
        band = np.array(spec["hinge"], float) * 0.55
        for y in (round(h * 0.18), round(h * 0.78)):
            arr[y:y + 10, :lip] = band
    hinge = np.array(spec["hinge"], float)
    for y in (round(h * 0.12), round(h * 0.82)):
        arr[y:y + 26, w - 10:w - 2] = hinge
        arr[y:y + 2, w - 10:w - 2] *= 1.25
        arr[y + 24:y + 26, w - 10:w - 2] *= 0.6
        arr[y + 12:y + 14, w - 10:w - 2] *= 0.75
    return to_image(arr)


def chalk_grain(mask, rng, base=0.6):
    """Chalk on slate: most of the stroke, with gaps where the board's grain skips it."""
    a = np.asarray(mask, float) / 255
    g = rng.random(a.shape)
    keep = np.clip(base + g * 0.4 - 0.1, 0, 1)
    keep[g < 0.08] = 0.18
    return Image.fromarray((np.clip(a * keep, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.6))


def chalk_stroke(draw, p0, p1, width, bend, rng):
    (x0, y0), (x1, y1) = p0, p1
    nx, ny = -(y1 - y0), x1 - x0
    length = math.hypot(nx, ny)
    nx, ny = nx / length, ny / length
    for i in range(41):
        t = i / 40
        x = x0 + (x1 - x0) * t + nx * bend * math.sin(t * math.pi)
        y = y0 + (y1 - y0) * t + ny * bend * math.sin(t * math.pi)
        r = width * (0.55 + 0.45 * math.sin(t * math.pi)) * (0.9 + 0.2 * rng.random()) / 2
        draw.ellipse((x - r, y - r, x + r, y + r), fill=255)


def chalk_loop(draw, cx, cy, radius, width, rng):
    start, span = rng.uniform(-0.6, 0.2), math.tau * rng.uniform(0.9, 1.04)
    rx, ry = radius * rng.uniform(0.95, 1.06), radius * rng.uniform(0.9, 1.0)
    for i in range(81):
        a = start + span * i / 80
        wobble = 1 + 0.04 * math.sin(a * 3 + rng.random())
        x, y = cx + math.cos(a) * rx * wobble, cy + math.sin(a) * ry * wobble
        r = width * (0.6 + 0.4 * min(1, i / 8, (80 - i) / 8)) / 2
        draw.ellipse((x - r, y - r, x + r, y + r), fill=255)


def chalk_mark(kind, seed, size=64, ss=4):
    """kind 1, 2 or 3 for a Cricket mark, or 0 for a line that crosses out a total."""
    rng = np.random.default_rng(seed)
    n = size * ss
    mask = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(mask)
    jitter = lambda: rng.uniform(-0.05, 0.05) * n
    w = n * 0.1
    if kind == 0:
        chalk_stroke(d, (n * 0.04, n * 0.52 + jitter() * 0.4), (n * 0.96, n * 0.48 + jitter() * 0.4), w * 0.8,
                     rng.uniform(-2, 2) * ss, rng)
    else:
        chalk_stroke(d, (n * 0.26 + jitter(), n * 0.77 + jitter()), (n * 0.74 + jitter(), n * 0.23 + jitter()), w,
                     rng.uniform(-3, 3) * ss, rng)
        if kind >= 2:
            chalk_stroke(d, (n * 0.27 + jitter(), n * 0.25 + jitter()), (n * 0.73 + jitter(), n * 0.75 + jitter()), w,
                         rng.uniform(-3, 3) * ss, rng)
        if kind >= 3:
            chalk_loop(d, n / 2, n / 2, n * 0.39, w * 0.85, rng)
    mask = chalk_grain(mask.resize((size, size), Image.LANCZOS), rng)
    image = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    image.putalpha(mask)
    return image


def chalk_arrow(seed=7, size=64, ss=4):
    """A little chalked arrow pointing down at whoever is throwing."""
    rng = np.random.default_rng(seed)
    n = size * ss
    mask = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(mask)
    w = n * 0.11
    chalk_stroke(d, (n * 0.5, n * 0.12), (n * 0.5, n * 0.82), w, rng.uniform(-2, 2) * ss, rng)
    chalk_stroke(d, (n * 0.22, n * 0.52), (n * 0.52, n * 0.86), w, rng.uniform(-2, 2) * ss, rng)
    chalk_stroke(d, (n * 0.78, n * 0.5), (n * 0.48, n * 0.86), w, rng.uniform(-2, 2) * ss, rng)
    mask = chalk_grain(mask.resize((size, size), Image.LANCZOS), rng)
    image = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    image.putalpha(mask)
    return image


def chalk_marks(hands=6, cell=64):
    """Rows of one, two and three marks and a crossing-out line, each in several hands."""
    sheet = Image.new("RGBA", (512, 256), (255, 255, 255, 0))
    for row, kind in enumerate((1, 2, 3, 0)):
        for hand in range(hands):
            sheet.alpha_composite(chalk_mark(kind, 100 + row * 17 + hand * 3), (hand * cell, row * cell))
    return sheet


def dart(size=128, ss=4):
    """A dart stuck in the board, seen from where it was thrown: the point at the centre, a short
    foreshortened barrel and shaft leading up and to the right, and the flights nearly end-on as
    a four-fin cross. In the game the picture is 64 px on a 404 px board, so a 38 mm flight
    spans about 35 px, as it would on a real board."""
    n = size * ss
    c = n / 2
    ux, uy = math.cos(math.radians(-55)), math.sin(math.radians(-55))

    def at(t, s=0.0):
        return (c + ux * t * n - uy * s * n, c + uy * t * n + ux * s * n)

    body = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    shade = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shade)
    sd.line([at(0.02), at(0.22)], fill=(0, 0, 0, 160), width=int(0.06 * n))
    sd.ellipse([at(0.22)[0] - 0.2 * n, at(0.22)[1] - 0.2 * n, at(0.22)[0] + 0.2 * n, at(0.22)[1] + 0.2 * n],
               fill=(0, 0, 0, 60))
    shade = shade.filter(ImageFilter.GaussianBlur(2.5 * ss)).transform(
        (n, n), Image.AFFINE, (1, 0, -3 * ss, 0, 1, -5 * ss))
    body.alpha_composite(shade)
    d = ImageDraw.Draw(body)
    d.line([at(0), at(0.05)], fill=(206, 210, 216, 255), width=int(0.018 * n))
    d.line([at(0.05), at(0.13)], fill=(72, 74, 82, 255), width=int(0.07 * n))
    for t in (0.065, 0.085, 0.105):
        d.line([at(t, -0.034), at(t, 0.034)], fill=(38, 38, 44, 255), width=int(0.01 * n))
    d.line([at(0.055, -0.017), at(0.125, -0.017)], fill=(204, 208, 216, 170), width=int(0.009 * n))
    d.line([at(0.13), at(0.2)], fill=(30, 30, 36, 255), width=int(0.024 * n))
    hub = at(0.22)
    fins = Image.new("L", (n, n), 0)
    edges = Image.new("L", (n, n), 0)
    fd, ed = ImageDraw.Draw(fins), ImageDraw.Draw(edges)
    for k in range(4):
        a = math.radians(45 + 90 * k)
        side = a + math.pi / 2
        reach, root, width = 0.27 * n, 0.07 * n, 0.045 * n
        poly = [hub,
                (hub[0] + math.cos(a) * root + math.cos(side) * width, hub[1] + math.sin(a) * root + math.sin(side) * width),
                (hub[0] + math.cos(a) * reach, hub[1] + math.sin(a) * reach),
                (hub[0] + math.cos(a) * root - math.cos(side) * width * 0.35,
                 hub[1] + math.sin(a) * root - math.sin(side) * width * 0.35)]
        fd.polygon(poly, fill=235)
        ed.polygon(poly, outline=255, width=max(1, int(0.008 * n)))
    rim = Image.new("RGBA", (n, n), (255, 255, 255, 0))
    rim.putalpha(edges.point(lambda v: int(v * 0.75)))
    body.alpha_composite(rim)
    d = ImageDraw.Draw(body)
    d.ellipse([hub[0] - 0.02 * n, hub[1] - 0.02 * n, hub[0] + 0.02 * n, hub[1] + 0.02 * n], fill=(30, 30, 36, 255))
    flight = Image.new("RGBA", (n, n), (255, 255, 255, 0))
    flight.putalpha(fins)
    small = lambda im: im.resize((size, size), Image.LANCZOS)
    return small(body), small(flight)


def dot(size=32, ss=8):
    """A pin where the dart landed: a dark rim, a fill the game tints, and a little shine."""
    n = size * ss
    base = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    halo = Image.new("L", (n, n), 0)
    ImageDraw.Draw(halo).ellipse([n * 0.08, n * 0.1, n * 0.92, n * 0.94], fill=170)
    base.putalpha(halo.filter(ImageFilter.GaussianBlur(ss * 1.5)))
    ImageDraw.Draw(base).ellipse([n * 0.2, n * 0.2, n * 0.8, n * 0.8], fill=(18, 16, 20, 255))
    fill = Image.new("RGBA", (n, n), (255, 255, 255, 0))
    mask = Image.new("L", (n, n), 0)
    ImageDraw.Draw(mask).ellipse([n * 0.27, n * 0.27, n * 0.73, n * 0.73], fill=255)
    fill.putalpha(mask)
    shine = Image.new("RGBA", (n, n), (255, 255, 255, 0))
    glint = Image.new("L", (n, n), 0)
    ImageDraw.Draw(glint).ellipse([n * 0.36, n * 0.32, n * 0.52, n * 0.46], fill=160)
    shine.putalpha(glint.filter(ImageFilter.GaussianBlur(ss)))
    small = lambda im: im.resize((size, size), Image.LANCZOS)
    return small(base), small(fill), small(shine)


def aim_ring(size=64, ss=8):
    """Where the dart can land: a thin bright ring with a soft glow, white for the game to tint."""
    n = size * ss
    ring = Image.new("L", (n, n), 0)
    ImageDraw.Draw(ring).ellipse([n * 0.18, n * 0.18, n * 0.82, n * 0.82], outline=255, width=int(n * 0.035))
    glow = ring.filter(ImageFilter.GaussianBlur(n * 0.05)).point(lambda v: min(255, int(v * 2.2)))
    alpha = Image.fromarray(np.maximum(np.asarray(ring), np.asarray(glow)).astype(np.uint8))
    image = Image.new("RGBA", (n, n), (255, 255, 255, 0))
    image.putalpha(alpha)
    return image.resize((size, size), Image.LANCZOS)


def white(draw_fn, size=32, ss=8):
    n = size * ss
    mask = Image.new("L", (n, n), 0)
    draw_fn(ImageDraw.Draw(mask), n)
    image = Image.new("RGBA", (n, n), (255, 255, 255, 0))
    image.putalpha(mask)
    return image.resize((size, size), Image.LANCZOS)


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
    base, fill, shine = dot()
    base.save(out / "dot.tga")
    fill.save(out / "dot-fill.tga")
    shine.save(out / "dot-shine.tga")
    aim_ring().save(out / "aim-ring.tga")
    for style in ("mali", "fel", "arcane"):
        board(style, lights=True).save(out / f"lights-{style}.tga")
    backlight().save(out / "backlight.tga")
    for room in CABINETS:
        cabinet(room).save(out / f"cabinet-{room}.tga")
        door(room).save(out / f"door-{room}.tga")
    chalk_marks().save(out / "chalk-marks.tga")
    chalk_arrow().save(out / "chalk-arrow.tga")
    hit_mark().save(out / "hit-x.tga")
    marker("up").save(out / "marker-up.tga")
    marker("left").save(out / "marker-left.tga")


def preview(out, path):
    wall = Image.open(ROOT / "media" / "surfaces" / "oak.tga").convert("RGBA")
    sheet = Image.new("RGBA", (len(STYLES) * 340 + 20, 360), (22, 19, 28, 255))
    colors = [(230, 70, 60), (70, 140, 240), (240, 200, 70)]
    size = round(64 * 290 / 404)
    body = Image.open(out / "dart.tga").resize((size, size), Image.LANCZOS)
    flight = Image.open(out / "dart-flight.tga").resize((size, size), Image.LANCZOS)
    pin = round(14 * 290 / 404)
    base, fill = (Image.open(out / f"dot{part}.tga").resize((pin, pin), Image.LANCZOS) for part in ("", "-fill"))
    ring = Image.open(out / "aim-ring.tga")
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
            sheet.alpha_composite(body, (int(px - size / 2), int(py - size / 2)))
            sheet.alpha_composite(tinted, (int(px - size / 2), int(py - size / 2)))
        for (r, a), color in zip(((0.45, 250), (0.3, 200)), colors):
            px = x0 + 15 + 145 + math.sin(math.radians(a)) * r * scale
            py = 35 + 145 - math.cos(math.radians(a)) * r * scale
            tinted = Image.new("RGBA", fill.size, color + (0,))
            tinted.putalpha(fill.getchannel("A"))
            sheet.alpha_composite(base, (int(px - pin / 2), int(py - pin / 2)))
            sheet.alpha_composite(tinted, (int(px - pin / 2), int(py - pin / 2)))
        glow = Image.new("RGBA", ring.size, (255, 200, 90, 0))
        glow.putalpha(ring.getchannel("A"))
        gsize = round(2 * 0.085 * scale / 0.64)
        glow = glow.resize((gsize, gsize), Image.LANCZOS)
        sheet.alpha_composite(glow, (int(x0 + 160 - gsize / 2), int(35 + 145 - gsize / 2)))
    sheet.convert("RGB").save(path)


if __name__ == "__main__":
    folder = Path(sys.argv[1] if len(sys.argv) > 1 else "out")
    export(folder)
    if "--preview" in sys.argv:
        preview(folder, folder / "darts-preview.png")
