"""The billiards tables with rails of their own: each look draws its rail, pocket
corners and sights in their real colours, piece by piece, where the plain tables
tint one shared wood grain.

A look is drawn straight from table coordinates for each piece the game lays: the
four corners, the two side pockets, one length of rail strip and a sight. Anything
that runs along the rail repeats every STRIP_LEN units, and the light depends only
on how far in from the table's edge a point is, so the strip meets the corners the
same way whichever side the game turns it to.

Run: python3 art/make_pool_looks.py media/pool
"""
import math
import os
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from make_pool import W, H, RAIL, CUSH, POCKETS
from make_pool_table import (STRIP_FROM, STRIP_LEN, CORNER_SPAN, SIDE_HALF, SIDE_DOWN, OW, OH,
                             rounded_sdf, smooth)

K = 6
ACROSS = RAIL - CUSH


def grid(x0, y0, x1, y1):
    n_x, n_y = int(round((x1 - x0) * K)), int(round((y1 - y0) * K))
    yy, xx = np.mgrid[0:n_y, 0:n_x].astype(np.float32)
    return x0 + (xx + 0.5) / K, y0 + (yy + 0.5) / K


def geometry(ux, uy):
    g = {}
    g["outer"] = rounded_sdf(ux, uy, W / 2, H / 2, OW / 2, OH / 2, 22)
    g["d"] = -g["outer"]
    g["band"] = np.maximum.reduce([-ux, ux - W, -uy, uy - H])
    holes = np.zeros_like(ux, dtype=bool)
    for px, py, pr, face in POCKETS:
        holes |= np.hypot(ux - px, uy - py) < pr
    g["holes"] = holes
    sides = np.stack([ux + RAIL, W + RAIL - ux, uy + RAIL, H + RAIL - uy])
    g["along"] = np.where(np.argmin(sides, 0) >= 2, ux, uy)
    g["turn"] = 2 * math.pi * (g["along"] - STRIP_FROM) / STRIP_LEN
    g["inside"] = (g["outer"] < 0) & (g["band"] > CUSH - 0.01) & ~holes
    g["ux"], g["uy"] = ux, uy
    return g


def wrapped(seed, scale_across, scale_along, rows=int(ACROSS * K * 2)):
    """Noise that tiles along the rail every STRIP_LEN units, looked up by (across, along)."""
    rng = np.random.default_rng(seed)
    tile = rng.standard_normal((rows, STRIP_LEN * K)).astype(np.float32)
    tile = gaussian_filter(tile, (scale_across * K, scale_along * K), mode="wrap")
    tile /= tile.std() + 1e-6

    def look(g, d=None, along=None):
        d = g["d"] if d is None else d
        along = g["along"] if along is None else along
        a = ((along - STRIP_FROM) % STRIP_LEN * K).astype(int) % (STRIP_LEN * K)
        b = np.clip((d * K).astype(int), 0, rows - 1)
        return tile[b, a]
    return look


def profile(d):
    """How the rail's top catches the light across it: a rounded outer edge, a flat top,
    a fall to the cushion."""
    return np.where(d < 1.0, 0.42 + 0.2 * d,
           np.where(d < 7.5, 0.7 + 0.42 * np.clip(np.sin(np.clip((d - 1.0) / 6.5, 0, 1) * math.pi), 0, 1) ** 1.5,
           np.where(d < 22, 0.95 - 0.004 * (d - 7.5) + 0.07 * np.exp(-((d - 10.5) / 2.2) ** 2),
                    0.9 - 0.32 * smooth(22, 27, d))))


def coat(d, strength):
    """A lacquer's highlights along the rail: one broad down the top, one on the edge."""
    return strength * (np.exp(-((d - 12.0) / 3.0) ** 2) + 0.55 * np.exp(-((d - 3.6) / 1.1) ** 2))


def groove(d):
    return 1 - 0.45 * np.exp(-((d - 26.2) / 0.7) ** 2)


def mix(a, b, t):
    a, b = np.asarray(a, np.float32), np.asarray(b, np.float32)
    return a + (b - a) * np.asarray(t, np.float32)[..., None]


def inlay(d, at, width=0.55):
    return smooth(width + 0.35, width, np.abs(d - at))


# Rails ----------------------------------------------------------------------------

def mahogany(g):
    d, turn = g["d"], g["turn"]
    pores = wrapped(11, 0.15, 3.0)(g)
    wave = np.sin(d * 1.6 + 1.1 * np.sin(2 * turn + d * 0.25) + 0.6 * np.sin(5 * turn))
    grain = np.clip(0.5 + 0.28 * wave + 0.12 * pores, 0, 1)
    figure = 0.5 + 0.5 * np.sin(6 * turn + d * 0.35 + 0.8 * np.sin(3 * turn))
    col = mix((58, 18, 12), (128, 48, 26), grain)
    col = col * (0.88 + 0.22 * figure)[..., None]
    col = col * (profile(d) * groove(d))[..., None]
    gold = np.maximum(inlay(d, 9.2), inlay(d, 20.2))
    shine = 0.55 + 0.45 * np.exp(-((d - 12) / 4) ** 2)
    col = mix(col, np.array([214, 168, 78], np.float32) * shine[..., None] * 1.1, gold)
    col = col + 255 * coat(d, 0.32)[..., None]
    return col


def oak(g):
    """Old oak gone honey-brown: straight grain, open pores and dark flecks, darker
    where hands have worn the rail's edges, under a heavy coat."""
    d, turn = g["d"], g["turn"]
    pores = wrapped(21, 0.12, 2.0)(g)
    rings = np.abs(np.sin(d * 0.95 + 1.1 * np.sin(2 * turn + d * 0.07) + 0.4 * np.sin(5 * turn) + 0.2 * np.sin(9 * turn)))
    late = smooth(0.3, 0.0, rings)
    flecks = smooth(1.2, 2.4, wrapped(22, 0.25, 1.2)(g))
    col = mix((150, 94, 44), (78, 44, 20), late * 0.8)
    col = mix(col, (60, 34, 16), flecks * 0.35)
    col = col * (0.93 + 0.08 * pores)[..., None] * (1 - 0.18 * smooth(0.8, 2.2, pores))[..., None]
    col = col * (1 - 0.22 * (np.exp(-((d - 2.5) / 2.5) ** 2) + np.exp(-((d - 24) / 2.5) ** 2)))[..., None]
    col = col * (profile(d) * groove(d))[..., None]
    return col + 255 * coat(d, 0.2)[..., None]


PINK, CYAN = (255, 64, 178), (60, 200, 255)
EMBER = (255, 120, 30)


def marble(g):
    """Polished black marble with pink veins that wander, cross and fade, and a chrome
    bead round the outer edge so the table stands clear of the room's glow."""
    d, along = g["d"], g["along"]
    # Veins are where warped noise crosses zero: long, uneven cracks that wander, cross
    # and fade, rather than evenly spaced bands.
    w1, w2 = wrapped(55, 4.0, 14.0)(g), wrapped(56, 4.0, 14.0)(g)
    dd, aa = d + 9 + 3.0 * w1, along + 14.0 * w2
    big = wrapped(51, 4.5, 15.0, rows=int(ACROSS * K * 4))(g, dd, aa)
    thin = wrapped(52, 2.0, 6.0, rows=int(ACROSS * K * 4))(g, dd + 1.5 * w2, aa + 4.0 * w1)
    n3, n4 = wrapped(53, 4.0, 24.0)(g), wrapped(54, 3.0, 12.0)(g)
    fade = smooth(-0.8, 0.5, n3)
    vein = smooth(0.085, 0.0, np.abs(big)) * (0.45 + 0.55 * fade) + smooth(0.045, 0.0, np.abs(thin)) * 0.5 * smooth(-0.3, 0.9, n4)
    halo = smooth(0.4, 0.0, np.abs(big)) * 0.18 * (0.4 + 0.6 * fade)
    cloud = np.clip(0.5 + 0.35 * n4, 0, 1)
    col = (np.array([10, 9, 12], np.float32) + np.array([26, 22, 30], np.float32) * cloud[..., None])
    col = col * (profile(d) * groove(d))[..., None] * 1.3
    col = col + np.array(PINK, np.float32) * halo[..., None]
    col = mix(col, (255, 110, 200), np.clip(vein, 0, 1) * 0.85)
    col = col + np.array([236, 230, 248], np.float32) * coat(d, 0.16)[..., None]
    col = mix(col, (236, 238, 250), np.exp(-((d - 1.0) / 0.55) ** 2) * 0.85)
    return col


def obsidian(g):
    """Glassy black stone with slow green waves through it, split by ember seams that
    wander and fade like the cracks in a cooling lava field."""
    d, turn = g["d"], g["turn"]
    flow = (np.sin(d * 0.55 + 1.6 * np.sin(turn * 2 + d * 0.12) + 0.7 * np.sin(turn * 5))
            + 0.5 * np.sin(d * 1.3 - 1.1 * np.sin(turn * 3) + 1.0))
    bands = np.clip(0.5 + 0.5 * flow, 0, 1) ** 5
    vein_b = np.abs(np.sin(d * 0.31 - 1.8 * np.sin(turn * 4 + 2.0) + 0.9 * np.sin(turn * 11)))
    stone = smooth(2, 5, d) * smooth(25, 22, d)
    green = smooth(0.035, 0.0, vein_b) * 0.4 * stone
    w1, w2 = wrapped(65, 4.0, 14.0)(g), wrapped(66, 4.0, 14.0)(g)
    dd, aa = d + 9 + 3.0 * w1, g["along"] + 14.0 * w2
    big = wrapped(61, 4.5, 15.0, rows=int(ACROSS * K * 4))(g, dd, aa)
    thin = wrapped(62, 2.0, 6.0, rows=int(ACROSS * K * 4))(g, dd + 1.5 * w2, aa + 4.0 * w1)
    fade = smooth(-0.6, 0.6, wrapped(63, 4.0, 24.0)(g))
    seam = (smooth(0.07, 0.0, np.abs(big)) * fade + smooth(0.04, 0.0, np.abs(thin)) * 0.45 * fade) * stone
    heat = smooth(0.45, 0.0, np.abs(big)) * 0.22 * fade * stone
    col = np.array([9, 11, 10], np.float32) * (profile(d) * groove(d))[..., None] * 1.4
    col = col + np.array([30, 84, 46], np.float32) * (bands * 0.3)[..., None]
    col = col + np.array([200, 70, 14], np.float32) * heat[..., None]
    col = col + 255 * coat(d, 0.3)[..., None]
    col = mix(col, (120, 255, 80), green * 0.75)
    col = mix(col, (255, 150, 50), np.clip(seam, 0, 1) * 0.9)
    return col


# Pocket corners ---------------------------------------------------------------------

def caps(g, metal, studs=None, pocket=None):
    """The plate round each pocket: its colour, and how much of it there is."""
    ux, uy = g["ux"], g["uy"]
    lum = np.zeros_like(ux)
    polish = np.zeros_like(ux)
    alpha = np.zeros_like(ux)
    rivets = np.zeros_like(ux)
    halo = np.zeros_like(ux)
    rail = g["band"] > CUSH - 0.5
    neon = np.zeros(ux.shape + (3,), np.float32)
    depth = np.full_like(ux, -1.0)
    for index, (px, py, pr, face) in enumerate(POCKETS):
        dx, dy = ux - px, uy - py
        r = np.hypot(dx, dy)
        ring = (r > pr - 0.3) & (r < pr + 7.5) & rail & (g["outer"] < -0.5)
        t = np.clip((r - pr) / 7.5, 0, 1)
        bevel = 0.55 + 0.55 * np.clip(np.sin(t * math.pi), 0, 1) ** 0.7 - 0.2 * t
        edge = np.where((r - pr) < 0.6, 0.35, 1.0)
        lum = np.where(ring, bevel * edge, lum)
        # Polished metal: a dark lip at the pocket, a bright crown, a dip, a second
        # highlight, darker toward the rail; a touch brighter toward the lamp.
        m = (0.16 + 0.78 * np.exp(-((t - 0.32) / 0.12) ** 2) + 0.38 * np.exp(-((t - 0.78) / 0.08) ** 2)
             - 0.1 * smooth(0.85, 1.0, t)) * edge
        m = m * (0.85 + 0.15 * np.cos(np.arctan2(dy, dx) + math.radians(135)))
        polish = np.where(ring, m, polish)
        alpha = np.where(ring, np.clip((pr + 7.5 - r) * K / 1.5, 0, 1), alpha)
        depth = np.where(r < pr, (pr - r) / pr, depth)
        if metal == "glass":
            hue = np.array(CYAN, np.float32)
            light = (np.exp(-t / 0.2) * 0.95 + 0.12) * ring
            neon = np.where(ring[..., None], hue * light[..., None], neon)
        if metal == "iron":
            ang = np.arctan2(dy, dx)
            k = np.round(ang / (math.pi / 6)) * (math.pi / 6)
            rx, ry = px + np.cos(k) * (pr + 4.2), py + np.sin(k) * (pr + 4.2)
            near = np.hypot(ux - rx, uy - ry)
            rivets = np.maximum(rivets, smooth(1.05, 0.7, near) * ring)
            halo = np.maximum(halo, smooth(2.6, 0.9, near) * ring)
    def ramp(dark, mid, bright):
        p = np.clip(polish, 0, 1.2)
        low = mix(dark, mid, np.clip(p / 0.5, 0, 1))
        return mix(low, bright, np.clip((p - 0.5) / 0.6, 0, 1))
    if metal == "glass":
        # Smoked glass lit cyan from inside at the pocket's edge, with one crisp reflection.
        col = np.array([18, 14, 24], np.float32) + neon
        col = col + np.array([220, 214, 236], np.float32) * (np.exp(-((polish - 0.94) / 0.08) ** 2) * 0.45)[..., None]
    elif metal == "brass":
        col = ramp((70, 44, 14), (168, 120, 44), (255, 228, 156))
    elif metal == "chrome":
        col = ramp((30, 32, 40), (122, 126, 140), (246, 248, 255))
    else:
        hammered = wrapped(41, 0.4, 0.4)(g)
        col = mix((34, 34, 38), (104, 104, 110), np.clip(lum * (0.92 + 0.06 * hammered), 0, 1))
        if studs:
            # Studs lit from within, each with a faint halo on the iron round it.
            hot = np.array(studs, np.float32)
            col = mix(col, hot * 0.45, halo * 0.55)
            col = mix(col, mix(hot, (255, 255, 255), 0.35), rivets)
        else:
            col = mix(col, (150, 148, 146), rivets)
            col = col + 255 * (rivets * 0.4)[..., None] * np.clip(lum, 0, 1)[..., None]
    if pocket:
        # The pocket itself as an abyss: black, with a green light rising from somewhere
        # far below.
        inner = depth >= 0
        t = np.clip(depth, 0, 1)
        fill = (np.array([70, 220, 90], np.float32) * (np.exp(-t / 0.1) * 0.6)[..., None]
                + np.array([20, 70, 30], np.float32) * (smooth(0.35, 1.0, t) * 0.5)[..., None] + 2)
        col = np.where(inner[..., None], fill, col)
        alpha = np.where(inner, 1.0, alpha)
    return col, alpha


# Sights -----------------------------------------------------------------------------

def sight(kind):
    n = 32 * 4
    v, u = np.mgrid[0:n, 0:n].astype(np.float32)
    u, v = (u + 0.5) / n * 2 - 1, (v + 0.5) / n * 2 - 1
    if kind == "gem":
        # A cut gem in greys for the game to colour, with a soft halo round it.
        dist = np.abs(u) / 0.34 + np.abs(v) / 0.62
        facet = np.where(u < 0, np.where(v < 0, 0.95, 0.62), np.where(v < 0, 0.78, 0.48))
        table = np.abs(u) / 0.13 + np.abs(v) / 0.24 < 1
        lum = np.where(table, 1.0, facet) * smooth(1.0, 0.94, dist) + 0.9 * smooth(0.08, 0.0, np.abs(dist - 0.97))
        halo = np.exp(-(np.hypot(u, v * 0.7) / 0.42) ** 2) * 0.55
        a = np.clip(np.maximum(smooth(1.02, 0.96, dist), halo), 0, 1)
        light = np.where(dist < 1.02, lum, 1.0)
        img = np.concatenate([np.repeat((light * 255)[..., None], 3, -1), (a * 255)[..., None]], -1)
    elif kind == "neon":
        dist = np.abs(u) / 0.5 + np.abs(v) / 0.9
        glow = np.clip(1 - dist / 1.6, 0, 1) ** 2
        core = smooth(0.75, 0.55, dist)
        lum = np.clip(glow * 0.6 + core, 0, 1)
        img = np.concatenate([np.full(u.shape + (3,), 255.0), (lum * 255)[..., None]], -1)
    else:
        dist = np.abs(u) / 0.56 + np.abs(v) / 0.96
        alpha = np.clip((1 - dist) * n * 0.08, 0, 1)
        face = np.clip(1 - dist, 0, 1)
        if kind == "pearl":
            hue = np.sin(u * 7 + v * 5) * 0.5 + 0.5
            col = mix((236, 226, 236), (214, 240, 232), hue)
            col = col + np.array([40, 24, 48], np.float32) * np.exp(-((u + 0.15) ** 2 + (v + 0.25) ** 2) / 0.05)[..., None]
            col = mix(col, (150, 130, 120), smooth(0.25, 0.0, face))
        else:
            col = mix((150, 108, 40), (246, 212, 130), np.clip(face * 1.6 - 0.1 * v, 0, 1))
        img = np.concatenate([col, alpha[..., None] * 255], -1)
    img = Image.fromarray(np.uint8(np.clip(img, 0, 255)), "RGBA")
    return img.resize((32, 32), Image.LANCZOS)


LOOKS = {
    "mahogany": dict(rail=mahogany, metal="brass", sight="pearl"),
    "oak": dict(rail=oak, metal="iron", sight="brass"),
    "marble": dict(rail=marble, metal="glass", sight="neon"),
    "obsidian": dict(rail=obsidian, metal="iron", sight="gem", studs=EMBER, pocket="abyss"),
}


def piece(look, x0, y0, x1, y1, size):
    spec = LOOKS[look]
    ux, uy = grid(x0, y0, x1, y1)
    g = geometry(ux, uy)
    col = spec["rail"](g)
    alpha = np.clip(g["d"] * K / 1.5, 0, 1) * g["inside"]
    col = np.where((g["d"] < 0.6)[..., None], col * 0.3, col)
    cap, cap_a = caps(g, spec["metal"], spec.get("studs"), spec.get("pocket"))
    col = mix(col, cap, cap_a)
    alpha = np.maximum(alpha, cap_a)
    img = np.concatenate([np.clip(col, 0, 255), (alpha * 255)[..., None]], -1)
    return Image.fromarray(np.uint8(img), "RGBA").resize(size, Image.LANCZOS)


def export(out, looks=None):
    for look in looks or LOOKS:
        folder = os.path.join(out, "table", look)
        os.makedirs(folder, exist_ok=True)
        corners = {"tl": (-RAIL, -RAIL), "tr": (W + RAIL - CORNER_SPAN, -RAIL),
                   "bl": (-RAIL, H + RAIL - CORNER_SPAN), "br": (W + RAIL - CORNER_SPAN, H + RAIL - CORNER_SPAN)}
        for key, (x0, y0) in corners.items():
            piece(look, x0, y0, x0 + CORNER_SPAN, y0 + CORNER_SPAN, (256, 256)).save(f"{folder}/corner-{key}-rail.png")
        for key, y0 in {"top": -RAIL, "bottom": H - SIDE_DOWN}.items():
            piece(look, W / 2 - SIDE_HALF, y0, W / 2 + SIDE_HALF, y0 + RAIL + SIDE_DOWN, (256, 256)).save(
                f"{folder}/side-{key}-rail.png")
        piece(look, STRIP_FROM, -RAIL, STRIP_FROM + STRIP_LEN, -CUSH, (512, 64)).save(f"{folder}/strip-rail.png")
        sight(LOOKS[look]["sight"]).save(f"{folder}/diamond.png")
        print("look", look)


if __name__ == "__main__":
    export(sys.argv[1], sys.argv[2:] or None)
