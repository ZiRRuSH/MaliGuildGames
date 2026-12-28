"""Draws the rooms behind the card table, the oval felt mask and the felt print.

    python3 art/make_rooms.py media/cards

Walls are small tiles that repeat, so they stay sharp at any window size and
cost little to ship. Lamps, the light on the table and the dark edges are soft
white layers, tinted and placed in game.
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ART = Path(__file__).resolve().parent
ADDON = ART.parent
POPPINS = str(ADDON / "media/fonts/Poppins-Bold.ttf")
rng = np.random.default_rng(1984)


def noise(size, scale, seed):
    """Smooth noise that wraps at the edges, 0 to 1."""
    h, w = size
    r = np.random.default_rng(seed).standard_normal((h, w))
    fy = np.fft.fftfreq(h)[:, None]
    fx = np.fft.fftfreq(w)[None, :]
    falloff = np.exp(-(fx ** 2 + fy ** 2) * (scale ** 2) * 40)
    out = np.real(np.fft.ifft2(np.fft.fft2(r) * falloff))
    return (out - out.min()) / (out.max() - out.min() + 1e-9)


def rgb(arr):
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGB").convert("RGBA")


def damask(size=256):
    base = np.array([30, 54, 38], float)
    n = noise((size, size), 6, 1)
    arr = np.ones((size, size, 3)) * base * (0.92 + 0.16 * n)[..., None]
    img = rgb(arr)
    motif = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(motif)
    def Motif(cx, cy, s):
        d.polygon([(cx, cy - 46 * s), (cx + 16 * s, cy), (cx, cy + 46 * s), (cx - 16 * s, cy)], fill=255)
        for side in (-1, 1):
            d.ellipse([cx + side * 30 * s - 13 * s, cy - 30 * s, cx + side * 30 * s + 13 * s, cy - 4 * s], fill=255)
            d.ellipse([cx + side * 30 * s - 13 * s, cy + 4 * s, cx + side * 30 * s + 13 * s, cy + 30 * s], fill=255)
            d.arc([cx + side * 20 * s - 22 * s, cy - 58 * s, cx + side * 20 * s + 22 * s, cy - 14 * s],
                  200 if side < 0 else -20, 340 if side < 0 else 160, fill=255, width=max(2, int(4 * s)))
            d.arc([cx + side * 20 * s - 22 * s, cy + 14 * s, cx + side * 20 * s + 22 * s, cy + 58 * s],
                  20 if side < 0 else 200, 160 if side < 0 else 340, fill=255, width=max(2, int(4 * s)))
        d.ellipse([cx - 6 * s, cy - 6 * s, cx + 6 * s, cy + 6 * s], fill=0)
    for x, y in ((0, 0), (size, 0), (0, size), (size, size), (size / 2, size / 2)):
        Motif(x, y, 1.0)
    for x, y in ((size / 2, 0), (size / 2, size), (0, size / 2), (size, size / 2)):
        d.ellipse([x - 5, y - 5, x + 5, y + 5], fill=255)
    m = np.array(motif.filter(ImageFilter.GaussianBlur(0.8)), float)[..., None] / 255
    lit = np.array(img, float)[..., :3]
    lit = lit * (1 - m * 0.55) + np.array([62, 98, 68]) * m * 0.55
    return rgb(lit)


def panel(size=256):
    n = noise((size, size), 2, 2)
    grain = noise((size, size // 8), 1, 3)
    grain = np.array(Image.fromarray((grain * 255).astype(np.uint8)).resize((size, size), Image.BICUBIC), float) / 255
    x = np.arange(size)[None, :]
    tone = 0.8 + 0.12 * np.sin(x / size * math.pi * 14 + grain * 5) + 0.1 * (n - 0.5)
    arr = np.array([64, 38, 24], float) * tone[..., None]
    img = rgb(arr)
    d = ImageDraw.Draw(img, "RGBA")
    for px in (0, size // 2):
        x0, x1, y0, y1 = px + 16, px + size // 2 - 16, 22, size - 22
        d.rectangle([x0, y0, x1, y1], outline=(20, 10, 6, 200), width=3)
        d.line([(x0 + 3, y0 + 3), (x1 - 3, y0 + 3)], fill=(140, 96, 60, 120), width=2)
        d.line([(x0 + 3, y0 + 3), (x0 + 3, y1 - 3)], fill=(140, 96, 60, 90), width=2)
        d.line([(x0 + 3, y1 - 3), (x1 - 3, y1 - 3)], fill=(10, 4, 2, 140), width=2)
        d.line([(x1 - 3, y0 + 3), (x1 - 3, y1 - 3)], fill=(10, 4, 2, 140), width=2)
        d.line([(px, 0), (px, size)], fill=(14, 7, 4, 230), width=3)
    return img


def tufted(size=256):
    cell = size / 2
    y, x = np.mgrid[0:size, 0:size].astype(float)
    u, v = (x + y) / cell, (x - y) / cell
    fu, fv = u - np.floor(u) - 0.5, v - np.floor(v) - 0.5
    dist = np.maximum(np.abs(fu), np.abs(fv))
    puff = 1 - (dist * 2) ** 2.2
    shade = 0.55 + 0.45 * puff + 0.16 * (fu - fv)
    arr = np.array([66, 28, 92], float) * shade[..., None]
    seam = np.clip(1 - (0.5 - dist) * 18, 0, 1)
    arr *= (1 - 0.5 * seam)[..., None]
    corner = np.sqrt((np.abs(fu) - 0.5) ** 2 + (np.abs(fv) - 0.5) ** 2)
    button = np.clip(1 - corner * cell / 7, 0, 1)
    shine = np.clip(1 - np.sqrt((np.abs(fu) - 0.5 + 0.02) ** 2 + (np.abs(fv) - 0.5 + 0.02) ** 2) * cell / 3, 0, 1)
    arr = arr * (1 - button[..., None] * 0.7) + button[..., None] * np.array([90, 60, 120]) * 0.4
    arr += shine[..., None] * np.array([120, 100, 150]) * 0.5
    arr *= (0.9 + 0.2 * noise((size, size), 3, 4))[..., None]
    return rgb(arr)


def planks(size=256):
    arr = np.zeros((size, size, 3))
    edges = [0, 60, 128, 196, size]
    for i in range(4):
        x0, x1 = edges[i], edges[i + 1]
        w = x1 - x0
        grain = noise((size, w * 4), 1.5, 10 + i)
        grain = np.array(Image.fromarray((grain * 255).astype(np.uint8)).resize((w, size), Image.BICUBIC), float) / 255
        stripes = 0.5 + 0.5 * np.sin(np.linspace(0, 9 + i * 2, w)[None, :] * math.pi + grain * 7)
        tone = (0.74 + 0.2 * stripes) * (0.85 + 0.25 * (i % 2))
        plank = np.array([96, 60, 34], float) * tone[..., None]
        plank[:, :2] *= 0.35
        plank[:, -2:] *= 0.55
        arr[:, x0:x1] = plank
    for knot in range(3):
        kx, ky = rng.uniform(10, size - 10), rng.uniform(10, size - 10)
        y, x = np.mgrid[0:size, 0:size]
        d = np.sqrt(((x - kx) / 5) ** 2 + ((y - ky) / 9) ** 2)
        arr *= (1 - 0.35 * np.exp(-d ** 2))[..., None]
    return rgb(arr)


def stone(size=256):
    arr = np.zeros((size, size)) + 0.2
    rows = 4
    rh = size // rows
    mortar = np.zeros((size, size))
    r = np.random.default_rng(7)
    for row in range(rows):
        y0 = row * rh
        x = int(r.integers(0, 64)) if row % 2 else 0
        cuts = []
        pos = x
        while pos < x + size:
            cuts.append(pos % size)
            pos += int(r.integers(80, 140))
        cuts.sort()
        for i, c in enumerate(cuts):
            nxt = cuts[(i + 1) % len(cuts)] + (size if i + 1 == len(cuts) else 0)
            face = 0.62 + r.uniform(-0.1, 0.1)
            for xx in range(c, nxt):
                arr[y0:y0 + rh, xx % size] = face
            for xx in (c, c + 1, c + 2):
                mortar[y0:y0 + rh, xx % size] = 1
        mortar[y0:y0 + 3, :] = 1
    n = noise((size, size), 1.2, 21)
    fine = noise((size, size), 0.4, 22)
    arr = arr * (0.75 + 0.35 * n) * (0.85 + 0.3 * fine)
    blurred = np.array(Image.fromarray((mortar * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(2)), float) / 255
    arr = arr * (1 - 0.75 * mortar) * (1 - 0.35 * blurred)
    grey = np.stack([arr, arr, arr], -1) * 150
    return rgb(grey)


def stars(size=512):
    img = Image.new("RGB", (size, size), (0, 0, 0))
    d = ImageDraw.Draw(img)
    r = np.random.default_rng(31)
    for _ in range(420):
        sx, sy = r.uniform(0, size), r.uniform(0, size)
        b = r.uniform(0.15, 1) ** 2.6
        rad = 0.5 + b * 1.6
        c = tuple(int(v) for v in np.array([225, 230, 255]) * (0.35 + 0.65 * b))
        for ox in (-size, 0, size):
            for oy in (-size, 0, size):
                d.ellipse([sx + ox - rad, sy + oy - rad, sx + ox + rad, sy + oy + rad], fill=c)
    glow = img.filter(ImageFilter.GaussianBlur(2.5))
    arr = np.array(img, float) + np.array(glow, float) * 0.8
    return rgb(arr)


def sky(height=256):
    y = np.linspace(0, 1, height)[:, None, None]
    top, low = np.array([6, 8, 26], float), np.array([40, 30, 72], float)
    arr = np.broadcast_to(top + (low - top) * y ** 1.3, (height, 16, 3))
    return rgb(arr)


def glow(size=128):
    y, x = np.mgrid[0:size, 0:size]
    d = np.sqrt((x - size / 2 + 0.5) ** 2 + (y - size / 2 + 0.5) ** 2) / (size / 2)
    a = np.clip(1 - d, 0, 1) ** 2
    out = np.zeros((size, size, 4), np.uint8)
    out[..., :3] = 255
    out[..., 3] = (a * 255).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def wash(size=256):
    # Flat across the middle and gentle at the rim, so a lamp lights the wall
    # without a bright point where the bulb would be.
    y, x = np.mgrid[0:size, 0:size]
    d = np.sqrt((x - size / 2 + 0.5) ** 2 + (y - size / 2 + 0.5) ** 2) / (size / 2)
    a = np.clip(1 - d * d, 0, 1) ** 3
    out = np.zeros((size, size, 4), np.uint8)
    out[..., :3] = 255
    out[..., 3] = (a * 255).astype(np.uint8)
    return Image.fromarray(out, "RGBA")



def oval_glow(width, height, reach=150, inner=24, scale=0.5):
    # Light around an oval table, fading out over `reach` px and in over `inner`
    # px under the rail, so the felt (a little see-through) isn't washed out.
    # The box is the table plus its reach on every side; the game stretches it there.
    w, h = int((width + 2 * reach) * scale), int((height + 2 * reach) * scale)
    y, x = np.mgrid[0:h, 0:w] + 0.5
    px, py = (x - w / 2) / scale, (y - h / 2) / scale
    a, b = 0.975 * width / 2, 0.92 * height / 2
    f = (px / a) ** 2 + (py / b) ** 2 - 1
    gx, gy = 2 * px / a ** 2, 2 * py / b ** 2
    d = f / np.maximum(np.sqrt(gx ** 2 + gy ** 2), 1e-6)
    outside = np.clip(1 - np.maximum(d, 0) / reach, 0, 1) ** 1.7
    inside = np.clip(1 + d / inner, 0, 1) ** 2
    return alpha_image(np.where(d > 0, outside, inside)).resize((256, 128), Image.LANCZOS)


def oval_edge(width, height, reach=150, shadow=25, line=4):
    # A dark outline just outside the rail and a soft shadow falling away from it,
    # in the same box as the oval glow, so the light reads as coming from under the table.
    w, h = width + 2 * reach, height + 2 * reach
    y, x = np.mgrid[0:h, 0:w] + 0.5
    px, py = x - w / 2, y - h / 2
    a, b = 0.975 * width / 2, 0.92 * height / 2
    f = (px / a) ** 2 + (py / b) ** 2 - 1
    gx, gy = 2 * px / a ** 2, 2 * py / b ** 2
    d = f / np.maximum(np.sqrt(gx ** 2 + gy ** 2), 1e-6)
    soft = 0.89 * np.clip(1 - (d + 2) / shadow, 0, 1) ** 1.6
    rim = np.clip(np.minimum(d + 1.25, line + 1.25 - d) / 1.5, 0, 1)
    under = np.clip(1 + (d + 3) / 2.5, 0, 1)
    return alpha_image(np.maximum(soft, rim) * under).resize((512, 256), Image.LANCZOS)


def alpha_image(a):
    out = np.zeros(a.shape + (4,), np.uint8)
    out[..., :3] = 255
    out[..., 3] = (np.clip(a, 0, 1) * 255).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def under(size=128, edge=40):
    # A box of light with soft sides: cut into nine pieces, the middle stretches
    # under a table and the edges keep the same fade at any size.
    y, x = np.mgrid[0:size, 0:size] + 0.5
    dx = np.maximum(np.maximum(edge - x, x - (size - edge)), 0) / edge
    dy = np.maximum(np.maximum(edge - y, y - (size - edge)), 0) / edge
    a = np.clip(1 - np.sqrt(dx ** 2 + dy ** 2), 0, 1) ** 2.2
    out = np.zeros((size, size, 4), np.uint8)
    out[..., :3] = 255
    out[..., 3] = (a * 255).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def vignette(size=256):
    y, x = np.mgrid[0:size, 0:size]
    d = np.sqrt(((x - size / 2 + 0.5) / (size / 2)) ** 2 + ((y - size / 2 + 0.5) / (size / 2)) ** 2)
    a = np.clip((d - 0.35) / 1.0, 0, 1) ** 1.4
    out = np.zeros((size, size, 4), np.uint8)
    out[..., 3] = (np.clip(a, 0, 1) * 255).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def oval_mask():
    """The felt's oval, from the table's own surround quarter turned inside out."""
    quarter = Image.open(ADDON / "media/cards/surround.png").convert("RGBA")
    w, h = quarter.size
    full = Image.new("RGBA", (w * 2, h * 2))
    full.paste(quarter, (0, 0))
    full.paste(quarter.transpose(Image.FLIP_LEFT_RIGHT), (w, 0))
    full.paste(quarter.transpose(Image.FLIP_TOP_BOTTOM), (0, h))
    full.paste(quarter.transpose(Image.ROTATE_180), (w, h))
    a = 255 - np.array(full, float)[..., 3]
    a = np.array(Image.fromarray(a.astype(np.uint8)).resize((512, 256), Image.LANCZOS), float)
    out = np.zeros((256, 512, 4), np.uint8)
    out[..., 0] = out[..., 1] = out[..., 2] = out[..., 3] = a.astype(np.uint8)
    return Image.fromarray(out, "RGBA")


# Where the print sits on the felt, in table units (the felt is 732 by 430).
PRINT_RECT = (70, 34, 592, 148)


def felt_print(text="MALI\u2019S  TAVERN"):
    s = 4
    fw, fh = 732 * s, 430 * s
    layer = Image.new("L", (fw, fh), 0)
    font = ImageFont.truetype(POPPINS, 30 * s)
    cx, cy, rx, ry = 366 * s, 242 * s, 300 * s, 160 * s
    mean = (rx + ry) / 2
    tight = [ch == "\u2019" or nxt == "\u2019" for ch, nxt in zip(text, text[1:] + " ")]
    widths = [font.getlength(ch) + (3 if close else 9) * s for ch, close in zip(text, tight)]
    span = sum(widths) / mean
    angle = -math.pi / 2 - span / 2
    for ch, w in zip(text, widths):
        mid = angle + (w / 2) / mean
        px, py = cx + rx * math.cos(mid), cy + ry * math.sin(mid)
        tangent = math.atan2(ry * math.cos(mid), -rx * math.sin(mid))
        g = Image.new("L", (80 * s, 80 * s), 0)
        ImageDraw.Draw(g).text((40 * s, 40 * s), ch, font=font, fill=255, anchor="mm")
        g = g.rotate(-math.degrees(tangent), resample=Image.BICUBIC)
        layer.paste(255, (int(px - 40 * s), int(py - 40 * s)), g)
        angle += w / mean
    d = ImageDraw.Draw(layer)
    for side in (-1, 1):
        mid = -math.pi / 2 + side * (span / 2 + 0.07)
        px, py = cx + rx * math.cos(mid), cy + ry * math.sin(mid)
        r = 6 * s
        d.polygon([(px, py - r), (px + r, py), (px, py + r), (px - r, py)], fill=255)
    x, y, w, h = PRINT_RECT
    crop = layer.crop((x * s, y * s, (x + w) * s, (y + h) * s)).resize((1024, 256), Image.LANCZOS)
    out = np.zeros((256, 1024, 4), np.uint8)
    out[..., :3] = 255
    out[..., 3] = np.array(crop)
    return Image.fromarray(out, "RGBA")


def gold_print():
    """The felt print laid in gold leaf: overlapping squares of leaf, each a shade apart,
    a soft metal sheen, fine crackle and a little wear."""
    from scipy.ndimage import gaussian_filter
    from scipy.spatial import cKDTree
    mask = np.array(felt_print())[..., 3].astype(float) / 255
    h, w = mask.shape
    rng = np.random.default_rng(12)
    ys, xs = np.mgrid[0:h, 0:w].astype(float)
    leaf = np.zeros((h, w))
    size = 26
    for oy, ox in ((0, 0), (size * 0.45, size * 0.6)):
        cells = rng.normal(0, 1, (h // size + 3, w // size + 3))
        iy = ((ys + oy) // size).astype(int)
        ix = ((xs + ox) // size).astype(int)
        leaf += cells[iy, ix] * 0.5
    sheen = (np.sin(xs / w * math.tau * 2.3 + 0.8) * 0.5 + 0.5) ** 2
    sheen = sheen * 0.7 + gaussian_filter(rng.standard_normal((h, w)), 18) * 4
    bevel = gaussian_filter(mask, 1.6)
    gy, gx = np.gradient(bevel)
    lit = np.clip(-gx * 1.2 - gy * 1.6, -1, 1)
    points = rng.random((900, 2)) * [h, w]
    d, _ = cKDTree(points).query(np.dstack([ys, xs]).reshape(-1, 2), k=2)
    edge = (d[:, 1] - d[:, 0]).reshape(h, w)
    crack = np.clip(1 - edge / 0.9, 0, 1) * 0.35
    deep, mid, high = np.array([140, 96, 34.0]), np.array([214, 168, 74.0]), np.array([255, 236, 168.0])
    k = np.clip(0.45 + leaf * 0.12 + sheen * 0.35 + lit * 0.9, 0, 1)[..., None]
    rgb = np.where(k < 0.5, deep + (mid - deep) * (k / 0.5), mid + (high - mid) * ((k - 0.5) / 0.5))
    rgb *= (1 - crack)[..., None]
    wear = gaussian_filter(rng.standard_normal((h, w)), 2.5)
    wear = np.clip((wear - 0.55) * 4, 0, 1) * 0.6
    under = np.clip(gaussian_filter(mask, 2.2) * 1.4, 0, 1) * 0.45
    alpha = np.maximum(mask * (1 - wear), under * (1 - mask))
    rgb = rgb * mask[..., None] + np.array([12, 8, 4.0]) * (1 - mask)[..., None]
    return Image.fromarray(np.dstack([np.clip(rgb, 0, 255), alpha * 255]).astype(np.uint8), "RGBA")


def export(out):
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    for name, fn in (("room-damask", damask), ("room-panel", panel), ("room-tufted", tufted),
                     ("room-planks", planks), ("room-stone", stone), ("room-stars", stars),
                     ("room-sky", sky), ("room-glow", glow), ("room-wash", wash), ("room-under", under),
                     ("room-oval-holdem", lambda: oval_glow(732, 430)),
                     ("room-oval-cards", lambda: oval_glow(600, 400)),
                     ("room-edge-holdem", lambda: oval_edge(732, 430)),
                     ("room-edge-cards", lambda: oval_edge(600, 400)), ("room-vignette", vignette),
                     ("room-mask", oval_mask), ("room-print", felt_print),
                     ("room-print-gold", gold_print)):
        path = out / (name + ".png")
        if not name.startswith("room-"):
            raise SystemExit(f"{name}: room art must be named room-*, so it never replaces other art")
        fn().save(path)


if __name__ == "__main__":
    export(sys.argv[1] if len(sys.argv) > 1 else ADDON / "media/cards")
