"""Shape maps for the 3D piece renderer, for every turned style (Staunton, Café, Slim).

Each piece gets its lathe profile as a 2D signed distance grid in (radius, height), and a
feature list for the parts a lathe can't make: crenels, the mitre's cut, coronet beads,
the cross. Each style's knight gets a silhouette distance grid with a thickness and a
groove map.

    python3 art/chess3d/shapes3d.py <out dir>

Grids are float32, 0.5 canvas units per cell, on today's 512 canvas (ground at 472).
"""
import math
import sys
from pathlib import Path

import numpy as np
from matplotlib.path import Path as Outline
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree

ART = Path(__file__).resolve().parent
sys.path.insert(0, str(ART))
sys.path.insert(0, str(ART.parent))
import turned  # noqa: E402

CELL = 0.5
N = 512
PIECES = ("pawn", "rook", "bishop", "queen", "king", "knight")


def ball(points, cy, r, steps=24):
    turned.ball(points, cy, r, steps)


SLIM_BASE = [(472, 0), (472, 118), (464, 122), (452, 112), (438, 88), (420, 70)]
CAFE_BASE = [(472, 0), (472, 168), (458, 174), (446, 162), (436, 150), (424, 156), (414, 148)]


def slim_profile(name):
    p = list(SLIM_BASE)
    if name == "pawn":
        p += [(380, 46), (330, 34), (300, 36)]
        ball(p, 252, 50)
    elif name == "rook":
        p += [(380, 58), (300, 50), (262, 50), (254, 66), (246, 66), (238, 54), (216, 56), (208, 72), (200, 76),
              (150, 76), (146, 0)]
    elif name == "bishop":
        p += [(380, 52), (320, 38), (300, 40)]
        for i in range(21):
            t = i / 20
            p.append((298 - t * 178, 64 * math.sin(math.pi * (0.1 + 0.9 * t)) ** 0.8))
        ball(p, 112, 12, 8)
    elif name == "queen":
        p += [(380, 54), (290, 40), (250, 44), (210, 62), (186, 84), (176, 88), (170, 60)]
        ball(p, 136, 38)
    elif name == "king":
        p += [(380, 56), (290, 42), (240, 46), (206, 64), (182, 84), (172, 86), (166, 40), (128, 30), (122, 0)]
    else:
        p += [(400, 92), (394, 0)]
    return p


def cafe_profile(name):
    p = list(CAFE_BASE)
    if name == "pawn":
        p += [(400, 116), (360, 96), (330, 74), (320, 108), (306, 112), (296, 72)]
        ball(p, 236, 72)
    elif name == "rook":
        p += [(400, 128), (330, 134), (260, 118), (236, 128), (224, 138), (150, 138), (146, 0)]
    elif name == "bishop":
        p += [(400, 120), (350, 96), (320, 80), (310, 116), (296, 120), (286, 84)]
        ball(p, 200, 90)
        ball(p, 100, 20, 8)
    elif name == "queen":
        p += [(400, 126), (330, 92), (270, 76), (256, 128), (244, 132), (232, 86), (200, 98), (170, 124),
              (158, 126), (150, 80), (140, 0)]
    elif name == "king":
        p += [(400, 128), (330, 94), (272, 78), (258, 130), (246, 134), (234, 88), (200, 98), (172, 120),
              (160, 122), (150, 76), (136, 50), (126, 0)]
    else:
        p += [(404, 148), (396, 0)]
    return p


def profile_points(style, name):
    if style == "staunton":
        ys, rs = turned.profile(name)
        return ys, rs
    p = slim_profile(name) if style == "slim" else cafe_profile(name)
    p.sort(key=lambda point: point[0])
    return np.array([a for a, _ in p]), np.array([b for _, b in p])


# The parts a lathe can't make, in canvas units with heights as y down from the top.
FEATURES = {
    ("staunton", "rook"): ["slots 6 12.5 167", "recess 92 168"],
    ("staunton", "bishop"): ["cut 28 178 46 56 4.5 -4"],
    ("staunton", "queen"): ["ring 12 92 140 11.5 3", "ellipsoid 0 126 0 36 30 36 6", "sphere 0 80 0 15 5"],
    ("staunton", "king"): ["ellipsoid 0 132 0 42 22 42 6", "box 0 75 0 12 49 10 4 4", "box 0 65 0 38 12 10 4 4"],
    ("staunton", "knight"): ["knight 5"],
    ("slim", "rook"): ["slots 8 10 171", "recess 54 172"],
    ("slim", "queen"): ["ring 10 78 172 9 3"],
    ("slim", "king"): ["box 0 80 0 12 46 11 4 4", "box 0 66 0 36 12 11 4 4"],
    ("slim", "knight"): ["knight 5"],
    ("cafe", "rook"): ["slots 6 17 167", "recess 112 168"],
    ("cafe", "bishop"): ["cut 42 186 60 76 7 -6"],
    ("cafe", "queen"): ["ring 12 112 146 17 4", "sphere 0 118 0 40 6"],
    ("cafe", "king"): ["box 0 81 0 20 51 14 7 5", "box 0 74 0 52 18 14 7 5"],
    ("cafe", "knight"): ["knight 6"],
}
KNIGHT_FIT = {"staunton": (1.1, 1.1, -40, 0), "slim": (0.86, 1.08, -26, -6), "cafe": (1.3, 1.08, -52, 6)}


def lathe_grid(style, name):
    """Exact distance to the smoothed profile curve, so sloping surfaces stay smooth."""
    step = 0.1
    ys, rs = profile_points(style, name)
    y = np.arange(0, N, step)
    r = np.interp(y, ys, rs, left=0, right=0)
    r = np.where(r > 0, gaussian_filter(r, 2.0 / step), 0)
    pts = [np.stack([r, y], 1)[r > 0]]
    for i in range(len(y) - 1):
        a, b = r[i], r[i + 1]
        if abs(a - b) > step:
            k = int(abs(a - b) / step) + 1
            pts.append(np.stack([np.linspace(a, b, k), np.full(k, y[i] + step / 2)], 1))
    tree = cKDTree(np.concatenate(pts))
    gy, gr = np.mgrid[0:N:CELL, 0:N / 2:CELL]
    dist, _ = tree.query(np.stack([gr.ravel(), gy.ravel()], 1))
    inside = gr < np.interp(gy, y, r)
    return np.where(inside, -1, 1).astype(np.float32) * dist.reshape(gr.shape).astype(np.float32)


def smooth_outline(poly, step=0.1, sigma=3.0):
    p = np.array(poly + poly[:1], np.float64)
    seg = np.linalg.norm(np.diff(p, axis=0), axis=1)
    t = np.concatenate([[0], np.cumsum(seg)])
    u = np.arange(0, t[-1], step)
    x, y = np.interp(u, t, p[:, 0]), np.interp(u, t, p[:, 1])
    k = int(sigma / step)
    return np.stack([gaussian_filter(x, k, mode="wrap"), gaussian_filter(y, k, mode="wrap")], 1)


def knight_maps(style):
    sx, sy, ox, oy = KNIGHT_FIT[style]

    def fit(x, y):
        return (x - 260) * sx + 260 + ox, (y - 392) * sy + 392 + oy

    outline = smooth_outline([fit(x, y) for x, y in turned.KNIGHT])
    gy, gx = np.mgrid[0:N:CELL, 0:N:CELL]
    grid = np.stack([gx.ravel(), gy.ravel()], 1)
    dist, _ = cKDTree(outline).query(grid)
    inside = Outline(outline).contains_points(grid)
    d = (np.where(inside, -1, 1) * dist).reshape(gx.shape).astype(np.float32)
    depth = np.maximum(-d, 0)
    xo = (gx - 260 - ox) / sx + 260
    yo = (gy - 392 - oy) / sy + 392
    t_max = np.full_like(d, 50.0)
    t_max = np.where(yo < 250, 40.0, t_max)
    t_max = np.where((yo < 250) & (xo < 215), 32.0, t_max)
    t_max = np.where(yo < 118, 16.0, t_max)
    t_max = gaussian_filter(t_max, 24) * 1.12

    def bump(cx, cy, r, h):
        return h * np.exp(-((xo - cx) ** 2 + (yo - cy) ** 2) / (2 * r * r))

    t_max += bump(232, 214, 34, 10) + bump(246, 146, 14, 5) + bump(196, 192, 22, 4) + bump(300, 300, 50, 6)
    t_max *= (sx + sy) / 2
    k = np.clip(depth / 58.0, 0, 1)
    thick = t_max * np.sqrt(1 - (1 - k) ** 2)

    s = int(1 / CELL)
    groove = Image.new("L", (N * s, N * s), 0)
    g = ImageDraw.Draw(groove)

    def line(points, width, fill=255):
        g.line([tuple(c * s for c in fit(x, y)) for x, y in points], fill=fill, width=int(width * s))

    def dot(cx, cy, r, fill=255):
        cx, cy = fit(cx, cy)
        g.ellipse([(cx - r) * s, (cy - r) * s, (cx + r) * s, (cy + r) * s], fill=fill)

    for i in range(8):
        t = i / 7
        x0, y0 = 332 - t * 12, 120 + t * 180
        line([(x0, y0), (x0 + 30, y0 + 20)], 6)
    line([(292, 100), (254, 150), (230, 200)], 4, 160)
    dot(240, 154, 9)
    dot(160, 220, 6)
    line([(146, 246), (192, 248)], 4)
    line([(234, 238), (268, 296)], 4, 140)
    gm = gaussian_filter(np.asarray(groove, np.float32) / 255, 2.0)
    return d, thick.astype(np.float32), gm.astype(np.float32)


def knights(out):
    out = Path(out)
    for style in ("staunton", "slim", "cafe"):
        d, thick, groove = knight_maps(style)
        d.tofile(out / f"knight-{style}-d.f32")
        thick.tofile(out / f"knight-{style}-t.f32")
        groove.tofile(out / f"knight-{style}-g.f32")


def main(out):
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    for style in ("staunton", "slim", "cafe"):
        for name in PIECES:
            lathe_grid(style, name).tofile(out / f"lathe-{style}-{name}.f32")
            (out / f"{style}-{name}.feat").write_text("\n".join(FEATURES.get((style, name), [])) + "\n")
        d, thick, groove = knight_maps(style)
        d.tofile(out / f"knight-{style}-d.f32")
        thick.tofile(out / f"knight-{style}-t.f32")
        groove.tofile(out / f"knight-{style}-g.f32")
        print(style, "done")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "maps")
