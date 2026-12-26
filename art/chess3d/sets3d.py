"""The six turned sets: each piece rendered in 3D by render3d, fitted inside its square,
then shrunk to the game's 128 with its finishing touches (a dark edge, a rim light on the
dark marbles, a glow round the crystal). Driven by art/make_chess_3d.py.
"""
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from PIL import Image

from rawimg import edged, read, rimmed, shrink, to_image

SETS = {
    "staunton-wood": ("staunton", "boxwood", "ebony"),
    "staunton-marble": ("staunton", "carrara", "nero"),
    "cafe-wood": ("cafe", "caramel", "rosewood"),
    "slim-marble": ("slim", "alabaster", "lapis"),
    "slim-metal": ("slim", "brass", "pewter"),
    "crystal": ("staunton", "frost", "fel"),
}
PIECES = ("king", "queen", "rook", "bishop", "knight", "pawn")
RAW = Path("raw")
MAPS = Path("maps")
RENDERER = Path("./render3d")


ZOOM = {}
ROOM = 0.965
# Café is turned short and wide: fitted by height alone it stood as tall as Staunton and
# wider than any set, so it stands at 88% of its fit, foot about the size of Staunton's.
SIZE = {"cafe-wood": 0.88}


def job(args):
    key, side, name, style, mat, seed = args
    out = RAW / f"{key}-{side}-{name}.f32"
    zoom = str(ZOOM.get(key, 1.0))
    subprocess.run([str(RENDERER), "piece", style, name, mat, str(seed), str(MAPS), str(out), zoom], check=True)
    return out


def reach(key, side, name):
    """How far past the top of its square a piece stands, in squares, drawn 1.1 squares tall."""
    import numpy as np
    alpha = read(RAW / f"{key}-{side}-{name}.f32", 1024, 4)[..., 3] > 0.15
    top = np.where(alpha.any(1))[0][0] / 8
    return 1.1 * (128 - top) / 128 - 1


def fit(keys):
    """Shrinks each set evenly until its tallest piece stays inside its square."""
    for key in keys:
        tallest = max(reach(key, side, name) for side in ("white", "black") for name in PIECES)
        ZOOM[key] = round(min(1.0, ROOM / (1 + tallest)) * SIZE.get(key, 1), 4)


def jobs(keys):
    for key in keys:
        style, light, dark = SETS[key]
        for i, name in enumerate(PIECES):
            yield key, "white", name, style, light, i + 1
            yield key, "black", name, style, dark, i + 8


GLOW = {"crystal": {"white": (120, 190, 255), "black": (110, 255, 80)}}
RIM = {"slim-marble": ((160, 186, 240), 0.8), "staunton-marble": ((206, 202, 220), 0.75)}


def piece_image(key, side, name, size):
    from PIL import ImageFilter
    a = read(RAW / f"{key}-{side}-{name}.f32", 1024, 4)
    a = edged(a, 8, 0.7)
    if key in RIM and side == "black":
        a = rimmed(a, RIM[key][0], 10, RIM[key][1])
    img = to_image(shrink(a, size))
    if key in GLOW:
        halo = Image.new("RGBA", img.size, GLOW[key][side] + (0,))
        halo.putalpha(img.getchannel("A").filter(ImageFilter.GaussianBlur(size / 52)).point(lambda v: int(v * 0.4)))
        halo.alpha_composite(img)
        img = halo
    return img


def render(keys):
    """Renders each set, measures it, and renders it again at the size that fits its squares."""
    RAW.mkdir(parents=True, exist_ok=True)
    with ThreadPoolExecutor(2) as pool:
        list(pool.map(job, jobs(keys)))
    fit(keys)
    with ThreadPoolExecutor(2) as pool:
        list(pool.map(job, jobs(keys)))
