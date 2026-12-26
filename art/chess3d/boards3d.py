"""The boards: squares, a frame texture that tiles, and corner studs. The Tavern's wood
comes from render3d; the other five are drawn here. Driven by art/make_chess_3d.py.

Squares are 128 units across, drawn at 2x and shrunk. Each board keeps its colours and
identity; the surfaces are lit from the upper left like the pieces.
"""
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.spatial import cKDTree

from rawimg import read, shrink, to_image

S = 256
U = S / 128
RENDERER = Path("./render3d")
LIGHT = np.array([-0.45, 0.6, 0.65]) / np.linalg.norm([-0.45, 0.6, 0.65])


def c(*rgb):
    return np.array(rgb, np.float32) / 255


def noise(seed, beta, size=S):
    """A smooth random field that wraps at its edges; larger beta is smoother."""
    rng = np.random.RandomState(seed)
    f = np.fft.fftfreq(size)
    k = np.sqrt(f[None, :] ** 2 + f[:, None] ** 2)
    k[0, 0] = 1
    spectrum = (rng.normal(size=(size, size)) + 1j * rng.normal(size=(size, size))) / k ** beta
    spectrum[0, 0] = 0
    n = np.real(np.fft.ifft2(spectrum))
    return (n - n.min()) / (n.max() - n.min())


def grid(size=S):
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    return (x + 0.5) / U, (y + 0.5) / U


def shade(color, height, depth=6.0, spec=0.0, power=40):
    """Light a surface from its height map: flat stays as it is, slopes catch or lose light."""
    gy, gx = np.gradient(height * depth * U)
    n = np.stack([-gx, gy, np.ones_like(gx)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    lit = 0.8 + 0.2 * (n @ LIGHT) / LIGHT[2]
    out = color * lit[..., None]
    if spec:
        h = LIGHT + np.array([0, 0, 1.0])
        h /= np.linalg.norm(h)
        out = out + spec * np.clip(n @ h, 0, 1)[..., None] ** power
    return out


def seam(color, depth=0.45, bevel=0.08):
    """A fine seam where squares meet, with a bevel catching the light on the upper left."""
    x, y = grid()
    e = np.minimum(np.minimum(x, y), np.minimum(128 - x, 128 - y))
    k = np.clip((e - 0.4) / 1.2, 0, 1)
    out = color * (depth + (1 - depth) * k)[..., None]
    near = np.clip(1 - e / 3, 0, 1)
    upper_left = (x < 3) | (y < 3)
    return out * (1 + np.where(upper_left, bevel, -bevel * 1.2) * near)[..., None]


def warped(seed, beta, amount, size=S):
    """A noise field sampled through another, so its shapes swirl and branch."""
    from scipy.ndimage import map_coordinates
    n = noise(seed, beta, size)
    wx, wy = noise(seed + 50, 2.6, size) - 0.5, noise(seed + 51, 2.6, size) - 0.5
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    return map_coordinates(n, [y + wy * amount * U, x + wx * amount * U], order=1, mode="wrap")


def ridges(seed, beta=2.0, sharp=10.0, warp=18.0):
    """Thin branching ridges, thicker in places: how veins run through real stone."""
    n = warped(seed, beta, warp)
    r = 1 - np.abs(2 * n - 1)
    return r ** sharp


# --- squares ---------------------------------------------------------------------------

def marble(base, vein, seed, deep=False):
    cloud = warped(seed, 2.9, 24)
    v = np.clip(ridges(seed + 1, 2.1, 14, 22) * 1.1 + 0.45 * ridges(seed + 2, 1.7, 22, 12)
                + 0.25 * np.clip(cloud - 0.6, 0, 1), 0, 1)
    col = base * (0.93 + 0.12 * cloud)[..., None]
    col = col * (1 - 0.75 * v[..., None]) + vein * (0.75 * v[..., None])
    if deep:
        col = col * (0.85 + 0.3 * noise(seed + 5, 3.2))[..., None]
    return seam(shade(col, cloud * 0.3, spec=0.05, power=60))


def cells(seed, spacing, wrap=False):
    """Distances to the nearest and second-nearest of scattered points: a pebbled hide."""
    rng = np.random.RandomState(seed)
    count = int((128 / spacing) ** 2)
    pts = rng.uniform(0, 128, (count, 2))
    if wrap:
        pts = np.concatenate([pts + [dx, dy] for dx in (-128, 0, 128) for dy in (-128, 0, 128)])
    x, y = grid()
    d, _ = cKDTree(pts).query(np.stack([x.ravel(), y.ravel()], 1), k=2)
    return d[:, 0].reshape(x.shape), d[:, 1].reshape(x.shape)


def leather(base, seed, gold, wrap=False):
    f1, f2 = cells(seed, 3.0, wrap)
    pebble = np.clip(1 - (f1 / 2.2) ** 2, 0, 1)
    crease = np.exp(-((f2 - f1) / 0.35) ** 2)
    tone = noise(seed + 3, 2.6)
    col = base * (0.95 + 0.05 * pebble - 0.06 * crease + 0.1 * (tone - 0.5))[..., None]
    col = shade(col, pebble * 0.08 - crease * 0.05, depth=4, spec=0.03, power=20)
    if gold is not None:
        x, y = grid()
        e = np.minimum(np.minimum(x, y), np.minimum(128 - x, 128 - y))
        line = np.exp(-((e - 8) / 0.75) ** 2)
        groove = np.exp(-((e - 7.1) / 0.6) ** 2) - np.exp(-((e - 8.9) / 0.6) ** 2)
        col = col * (1 - 0.1 * groove[..., None])
        col = col * (1 - line[..., None]) + gold * (0.85 + 0.3 * pebble)[..., None] * line[..., None]
        return seam(col)
    return col


def slate(base, seed):
    from scipy.ndimage import map_coordinates
    angle = 0.2 + (seed % 5) * 0.1
    x, y = grid()
    u = x * np.cos(angle) + y * np.sin(angle)
    from scipy.ndimage import gaussian_filter
    wobble = (noise(seed + 2, 3.0) - 0.5) * 14
    band = noise(seed, 2.4, 512)[0]
    layer = np.interp((u * 2 + wobble * 2) % 512, np.arange(512), band)
    step = gaussian_filter(np.floor(layer * 4) / 4, 1.5 * U)
    tone = warped(seed + 1, 2.6, 10)
    grain = noise(seed + 3, 0.9)
    height = 0.5 * step + 0.2 * tone
    col = base * (0.88 + 0.12 * tone + 0.05 * (grain - 0.5) + 0.18 * (step - 0.5))[..., None]
    return seam(shade(col, height, depth=4), depth=0.4, bevel=0.06)


def glass(base, seed, glow):
    x, y = grid()
    grain = noise(seed, 0.4)
    w = noise(seed + 1, 2.6) - 0.5
    ripple = ridges(seed + 4, 2.2, 6, 20)
    col = base * (0.95 + 0.1 * (grain - 0.5) + 0.08 * noise(seed + 2, 2.8))[..., None]
    col = col + glow * (ripple * 0.06)[..., None]
    e = np.minimum(np.minimum(x, y), np.minimum(128 - x, 128 - y))
    edge = np.clip(1 - e / 5, 0, 1) ** 2
    col = col + glow * (edge * 0.18)[..., None]
    return seam(col, depth=0.55, bevel=0.1)


def starfield(base, clouds, seed, stars, bright):
    x, y = grid()
    n1, n2, n3 = noise(seed, 2.9), noise(seed + 1, 2.3), noise(seed + 2, 3.4)
    col = base * (0.85 + 0.3 * n3)[..., None]
    for i, cloud in enumerate(clouds):
        n = (n1, n2, n3)[i % 3]
        a = np.clip((n - 0.5) * 2.4, 0, 1) ** 1.6 * 0.6
        col = col * (1 - a[..., None]) + cloud * a[..., None]
    rng = np.random.RandomState(seed + 9)
    for _ in range(stars):
        sx, sy = rng.uniform(7, 121, 2)
        size = rng.choice([0.35, 0.5, 0.7, 1.1], p=[0.5, 0.3, 0.15, 0.05])
        b = rng.uniform(0.4, 1.0) * bright
        d2 = (x - sx) ** 2 + (y - sy) ** 2
        core = np.exp(-d2 / (2 * size ** 2))
        halo = np.exp(-d2 / (2 * (size * 3.5) ** 2)) * 0.18 * (size > 0.6)
        col = col + (core + halo)[..., None] * b * c(255, 248, 255)
    return seam(col, depth=0.5, bevel=0.07)


# --- frames (tile every 128 units) ------------------------------------------------------

def polished(base, seed, sheen):
    x, y = grid()
    mottle = noise(seed, 2.6)
    diag = 0.5 + 0.5 * np.sin(2 * np.pi * (x + y) / 128)
    col = base * (0.86 + 0.14 * mottle + sheen * (diag - 0.5))[..., None]
    fine = noise(seed + 1, 0.8)
    return col * (0.97 + 0.06 * fine)[..., None]


def hammered(base, seed):
    f1, f2 = cells(seed, 9, wrap=True)
    dent = (f1 / 6.5) ** 2
    rust = noise(seed + 2, 2.4)
    col = base * (0.85 + 0.2 * np.clip(dent, 0, 1) + 0.05 * (rust - 0.5))[..., None]
    return shade(col, -np.clip(1 - dent, 0, 1) * 0.5, depth=6, spec=0.06, power=30)


def amethyst(base, vein, seed):
    v = np.clip(0.7 * ridges(seed, 2.0, 12, 20) + 0.3 * ridges(seed + 3, 1.6, 20, 10), 0, 1)
    cloud = warped(seed + 1, 2.8, 20)
    col = base * (0.82 + 0.3 * cloud)[..., None]
    return col * (1 - 0.6 * v[..., None]) + vein * (0.6 * v[..., None])


BOARDS = {
    "marble": dict(
        light=[lambda s: marble(c(234, 230, 228), c(150, 140, 162), s)] * 2,
        dark=[lambda s: marble(c(62, 42, 74), c(124, 92, 146), s, deep=True)] * 2,
        rim=lambda: polished(c(188, 190, 200), 41, 0.12),
        stud=("pearl", (236, 150, 222))),
    "leather": dict(
        light=[lambda s: leather(c(228, 214, 184), s, c(206, 168, 84))] * 2,
        dark=[lambda s: leather(c(40, 82, 58), s, c(206, 168, 84))] * 2,
        rim=lambda: leather(c(114, 46, 32), 52, None, wrap=True),
        stud=("metal", (214, 170, 82))),
    "slate": dict(
        light=[lambda s: slate(c(92, 98, 94), s)] * 2,
        dark=[lambda s: slate(c(44, 48, 46), s)] * 2,
        rim=lambda: hammered(c(60, 58, 56), 63),
        stud=("orb", (110, 230, 60))),
    "ice": dict(
        light=[lambda s: glass(c(212, 228, 246), s, c(255, 255, 255))] * 2,
        dark=[lambda s: glass(c(46, 70, 124), s, c(150, 190, 255))] * 2,
        rim=lambda: polished(c(186, 196, 216), 74, 0.16),
        stud=("orb", (176, 214, 255))),
    "starlight": dict(
        light=[lambda s: starfield(c(176, 160, 222), [c(214, 176, 236), c(150, 168, 236), c(228, 196, 240)], s, 10, 0.45)] * 2,
        dark=[lambda s: starfield(c(34, 22, 68), [c(110, 56, 170), c(46, 66, 160), c(150, 66, 140)], s, 26, 1.0)] * 2,
        rim=lambda: amethyst(c(86, 68, 134), c(170, 140, 220), 85),
        stud=("orb", (204, 164, 255))),
}


def image(a):
    return Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8), "RGB")


def half(img):
    return img.resize((img.width // 2, img.height // 2), Image.LANCZOS)


def renderer(*args):
    subprocess.run([str(RENDERER), *map(str, args)], check=True)


def inlay(work):
    """The Tavern: maple and walnut veneers, a walnut burl frame and brass studs, from render3d."""
    tiles = []
    for species, seed in (("maple", 3), ("maple", 8), ("walnut", 5), ("walnut", 10)):
        raw = work / f"inlay-{species}-{seed}.f32"
        renderer("tile", species, seed, raw)
        tiles.append(to_image(shrink(read(raw, 256, 3), 128)))
    atlas = Image.new("RGBA", (256, 256))
    for i, tile in enumerate(tiles):
        atlas.paste(tile, ((i % 2) * 128, (i // 2) * 128))
    renderer("burl", 4, work / "inlay-burl.f32")
    rim = to_image(shrink(read(work / "inlay-burl.f32", 256, 3), 128))
    renderer("stud", "metal", 226, 176, 86, work / "inlay-stud.f32")
    return atlas, rim, to_image(shrink(read(work / "inlay-stud.f32", 256, 4), 64))


def build(key, work):
    """One board's squares, frame and stud."""
    if key == "inlay":
        return inlay(work)
    spec = BOARDS[key]
    atlas = Image.new("RGBA", (256, 256))
    for row, side in enumerate(("light", "dark")):
        for col, make in enumerate(spec[side]):
            seed = 100 * (list(BOARDS).index(key) + 1) + row * 10 + col * 3 + 1
            atlas.paste(half(image(make(seed))), (col * 128, row * 128))
    rim = half(image(spec["rim"]()))
    kind, rgb = spec["stud"]
    raw = work / f"{key}-stud.f32"
    renderer("stud", kind, *rgb, raw)
    return atlas, rim, to_image(shrink(read(raw, 256, 4), 64))
