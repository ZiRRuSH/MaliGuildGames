"""Draw the billiards table as pieces the game puts together.

The whole table is drawn once at high resolution, as a lit object in the layers the
game tints (rail, cushion, caps; holes and shade keep their own colour). From that:
  - each corner and both side pockets are cut out as their own pieces,
  - one length of rail, cushion and cushion shadow is cut as a strip the game lays
    end to end along every side (the wood grain repeats every STRIP_LEN units, so
    the strips and the cut pieces always meet on the same grain),
  - a diamond sight is cut as a sprite,
and the soft things that don't need resolution (the lamp's pool of light, the
darkening toward the rails, the table's shadow on the floor) are small images the
game stretches.

Run: python3 art/make_pool_table.py media/pool
"""
import math, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import make_pool as mp
from make_pool import W, H, RAIL, CUSH, POCKETS

K = 5                    # drawing scale, px per table unit
STRIP_FROM, STRIP_LEN = 100, 216
CORNER_SPAN = 70         # corner pieces: from the outer corner, this many units each way
SIDE_HALF, SIDE_DOWN = 32, 28
OW, OH = W + 2 * RAIL, H + 2 * RAIL

yy, xx = np.mgrid[0:OH * K, 0:OW * K].astype(np.float32)
ux, uy = xx / K - RAIL + 0.5 / K, yy / K - RAIL + 0.5 / K
rng = np.random.default_rng(3)


def rounded_sdf(px, py, cx, cy, hx, hy, r):
    qx, qy = np.abs(px - cx) - (hx - r), np.abs(py - cy) - (hy - r)
    return np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - r


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


outer = rounded_sdf(ux, uy, W / 2, H / 2, OW / 2, OH / 2, 22)
d_out = -outer
band = np.maximum.reduce([-ux, ux - W, -uy, uy - H])
holes = np.zeros_like(ux, dtype=bool)
for px, py, pr, face in POCKETS:
    holes |= np.hypot(ux - px, uy - py) < pr


def layer(lum, alpha):
    lum = np.clip(lum * 255, 0, 255)
    return np.stack([lum, lum, lum, np.clip(alpha * 255, 0, 255)], -1)


def rail_layer():
    inside = (outer < 0) & (band > CUSH - 0.01) & ~holes
    sides = np.stack([ux + RAIL, W + RAIL - ux, uy + RAIL, H + RAIL - uy])
    along = np.where(np.argmin(sides, 0) >= 2, ux, uy)
    across = d_out
    turn = 2 * math.pi * (along - STRIP_FROM) / STRIP_LEN
    streak = rng.random(4096)
    wave = np.sin(across * 1.9 + 0.9 * np.sin(2 * turn + across * 0.21) + 0.5 * np.sin(7 * turn))
    fine = streak[(across * 7 + np.sin(5 * turn) * 2).astype(int) % 4096]
    grain = 0.86 + 0.09 * wave + 0.12 * (fine - 0.5) + 0.05 * np.sin(across * 9.0 + 3 * turn) + 0.05 * np.sin(turn)
    d = d_out
    prof = np.where(d < 1.0, 0.42 + 0.2 * d,
           np.where(d < 7.5, 0.7 + 0.42 * np.clip(np.sin(np.clip((d - 1.0) / 6.5, 0, 1) * math.pi), 0, 1) ** 1.5,
           np.where(d < 22, 0.95 - 0.004 * (d - 7.5) + 0.07 * np.exp(-((d - 10.5) / 2.2) ** 2),
                    0.9 - 0.32 * smooth(22, 27, d))))
    varnish = 0.22 * np.exp(-((d - 12.0) / 3.0) ** 2) + 0.12 * np.exp(-((d - 3.6) / 1.1) ** 2)
    groove = 1 - 0.45 * np.exp(-((d - 26.2) / 0.7) ** 2)
    lum = (prof * grain * 0.84 + varnish) * groove
    lum = np.where(d < 0.6, 0.24, lum)
    return layer(lum, np.clip(d_out * K / 1.5, 0, 1) * inside)


def cushion_layer():
    mask = Image.new("L", (OW * K, OH * K), 0)
    md = ImageDraw.Draw(mask)
    for poly in mp.strips(K):
        md.polygon(poly, fill=255)
    m = np.asarray(mask, np.float32) / 255
    e = np.clip(band, 0, CUSH)
    prof = np.where(e < 0.6, 0.95, np.where(e < 2.0, 1.32 - 0.22 * (e - 0.6),
           np.where(e < 4.0, 1.02 - 0.05 * (e - 2.0), 0.92 - 0.36 * smooth(4.0, 9, e))))
    noise = 1 + 0.025 * (rng.random(ux.shape) - 0.5)
    lum = prof * noise * 0.86
    throat = (band > 0) & (band <= CUSH + 0.01) & ~holes
    near = np.zeros_like(throat)
    for px, py, pr, face in POCKETS:
        near |= np.hypot(ux - px, uy - py) < pr + 9
    throat &= near & (m < 0.5)
    alpha = np.maximum(m, throat * 1.0)
    lum = np.where(m > 0.5, lum, 0.72 * noise)
    return layer(lum, alpha * ~holes)


def caps_layer():
    lum = np.zeros_like(ux)
    alpha = np.zeros_like(ux)
    rail = band > CUSH - 0.5
    for px, py, pr, face in POCKETS:
        dx, dy = ux - px, uy - py
        r = np.hypot(dx, dy)
        ring = (r > pr - 0.3) & (r < pr + 7.5) & rail & (outer < -0.5)
        t = np.clip((r - pr) / 7.5, 0, 1)
        bevel = 0.55 + 0.55 * np.clip(np.sin(t * math.pi), 0, 1) ** 0.7 - 0.2 * t
        spec = 0.6 * np.clip(np.cos(np.arctan2(dy, dx) + math.radians(135)), 0, 1) ** 4 * np.exp(-((t - 0.38) / 0.16) ** 2)
        edge = np.where((r - pr) < 0.6, 0.35, 1.0)
        lum = np.where(ring, (bevel + spec) * edge, lum)
        alpha = np.where(ring, np.clip((pr + 7.5 - r) * K / 1.5, 0, 1), alpha)
    return layer(lum * 0.85, alpha)


def shade_layer():
    """Shadow off the cushions onto the cloth and darker pocket mouths; the lamp's
    falloff is its own stretched image."""
    e = -band
    lip = np.exp(-np.clip(e, 0, None) / 2.2) * 0.62
    pocket = np.zeros_like(ux)
    for px, py, pr, face in POCKETS:
        pocket = np.maximum(pocket, np.exp(-np.clip(np.hypot(ux - px, uy - py) - pr, 0, None) / 7) * 0.45)
    return layer(np.zeros_like(ux), np.where(band < 0, np.clip(np.maximum(lip, pocket), 0, 0.8), 0))


def holes_layer():
    return np.asarray(mp.holes(K), np.float32)


def cut(arr, x0, y0, x1, y1, size):
    """A piece of a whole-table layer, from table units, scaled to size (w, h)."""
    box = [int(round((v + RAIL) * K)) for v in (x0, y0, x1, y1)]
    piece = arr[box[1]:box[3], box[0]:box[2]]
    return Image.fromarray(np.uint8(np.clip(piece, 0, 255)), "RGBA").resize(size, Image.LANCZOS)


def diamond():
    """One mother-of-pearl sight, drawn on its own, tinted by the game."""
    n = 32 * 4
    v, u = np.mgrid[0:n, 0:n].astype(np.float32)
    u, v = (u + 0.5) / n * 2 - 1, (v + 0.5) / n * 2 - 1
    dist = np.abs(u) / 0.56 + np.abs(v) / 0.96
    shine = 1.0 + 0.3 * np.exp(-((u + 0.15) ** 2 + (v + 0.25) ** 2) / 0.05)
    lum = np.where(dist > 0.8, 0.55, (0.86 + 0.14 * (1 - dist)) * shine)
    alpha = np.clip((1 - dist) * n * 0.08, 0, 1)
    return Image.fromarray(np.uint8(layer(lum, alpha)), "RGBA").resize((32, 32), Image.LANCZOS)


def falloff():
    """Darker toward the rails: stretched over the cloth."""
    v, u = np.mgrid[0:128, 0:256].astype(np.float32)
    u, v = (u + 0.5) / 256 - 0.5, (v + 0.5) / 128 - 0.5
    pool = 1 - np.exp(-((u / 0.48) ** 2 + (v / 0.62) ** 2))
    return Image.fromarray(np.uint8(layer(np.zeros_like(u), pool * 0.42)), "RGBA")


def light():
    """The lamp's light, added over the middle of the cloth: stretched."""
    v, u = np.mgrid[0:128, 0:256].astype(np.float32)
    u, v = (u + 0.5) / 256 - 0.5, (v + 0.5) / 128 - 0.5
    pool = np.exp(-((u / 0.36) ** 2 + (v / 0.46) ** 2))
    return Image.fromarray(np.uint8(layer(np.ones_like(u), pool * 0.16)), "RGBA")


def floor():
    """The table's shadow on the floor, 40 units bigger than the table all round."""
    pad = 40
    w, h = (OW + 2 * pad) * 2, (OH + 2 * pad) * 2
    img = Image.new("L", (w, h), 0)
    ImageDraw.Draw(img).rounded_rectangle([(pad + 6) * 2, (pad + 10) * 2, (pad + OW + 6) * 2, (pad + OH + 12) * 2],
                                         radius=26 * 2, fill=255)
    img = img.filter(ImageFilter.GaussianBlur(9 * 2)).resize((512, 256), Image.LANCZOS)
    out = Image.new("RGBA", (512, 256), (0, 0, 0, 0))
    out.putalpha(img)
    return out


def dash():
    """The head string: a short dash the game repeats down the table."""
    img = Image.new("RGBA", (8, 32), (0, 0, 0, 0))
    ImageDraw.Draw(img).rectangle([2, 4, 5, 19], fill=(255, 255, 255, 255))
    return img


def main(out):
    out = os.path.join(out, "table")
    os.makedirs(out, exist_ok=True)
    layers = {"rail": rail_layer(), "cushion": cushion_layer(), "caps": caps_layer(), "holes": holes_layer(),
              "shade": shade_layer()}
    corners = {"tl": (-RAIL, -RAIL), "tr": (W + RAIL - CORNER_SPAN, -RAIL),
               "bl": (-RAIL, H + RAIL - CORNER_SPAN), "br": (W + RAIL - CORNER_SPAN, H + RAIL - CORNER_SPAN)}
    for key, (x0, y0) in corners.items():
        for name, arr in layers.items():
            cut(arr, x0, y0, x0 + CORNER_SPAN, y0 + CORNER_SPAN, (256, 256)).save(f"{out}/corner-{key}-{name}.png")
    sides = {"top": -RAIL, "bottom": H - SIDE_DOWN}
    for key, y0 in sides.items():
        for name, arr in layers.items():
            cut(arr, W / 2 - SIDE_HALF, y0, W / 2 + SIDE_HALF, y0 + RAIL + SIDE_DOWN, (256, 256)).save(
                f"{out}/side-{key}-{name}.png")
    x0, x1 = STRIP_FROM, STRIP_FROM + STRIP_LEN
    cut(layers["rail"], x0, -RAIL, x1, -CUSH, (512, 64)).save(f"{out}/strip-rail.png")
    cut(layers["cushion"], x0, -CUSH, x1, 0, (512, 32)).save(f"{out}/strip-cushion.png")
    cut(layers["shade"], x0, 0, x1, 10, (512, 32)).save(f"{out}/strip-shade.png")
    diamond().save(f"{out}/diamond.png")
    falloff().save(f"{out}/falloff.png")
    light().save(f"{out}/light.png")
    floor().save(f"{out}/floor.png")
    dash().save(f"{out}/dash.png")
    glow = np.asarray(mp.glow(K), np.float32)
    cut(glow, x0, -6, x1, 4, (512, 32)).save(f"{out}/strip-glow.png")
    # The glow is soft, so its corner and side pieces can be half the size.
    for key, (gx, gy) in corners.items():
        cut(glow, gx, gy, gx + CORNER_SPAN, gy + CORNER_SPAN, (128, 128)).save(f"{out}/corner-{key}-glow.png")
    for key, gy in sides.items():
        cut(glow, W / 2 - SIDE_HALF, gy, W / 2 + SIDE_HALF, gy + RAIL + SIDE_DOWN, (128, 128)).save(
            f"{out}/side-{key}-glow.png")
    print("table pieces ->", out)


if __name__ == "__main__":
    main(sys.argv[1])
