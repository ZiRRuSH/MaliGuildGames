"""Modern chess art drawn flat: the plaques and trays, the turn glow, the last-move mark
and the piece shadow.

    python3 art/make_chess_modern.py out            # write the textures to out/
    python3 art/make_chess_modern.py out --board starlight  # just one board's parts

Copy out/*.tga into media/chess/modern/, then run art/make_chess_3d.py: it makes the six
turned sets, the Fantasy set, the boards, their frames, the studs (into the parts' empty
slot) and the moves panels.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import gaussian_filter

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from shading import fbm, lit  # noqa: E402

# Each board's plaques and trays.
BOARDS = {
    "inlay": dict(plaque=(92, 58, 34), tray=(88, 56, 32), felt=(40, 72, 46)),
    "marble": dict(plaque=(70, 50, 86), tray=(150, 152, 166), felt=(70, 40, 90)),
    "slate": dict(plaque=(50, 48, 46), tray=(60, 58, 56), felt=(24, 40, 24)),
    "leather": dict(plaque=(104, 44, 30), tray=(112, 46, 32), felt=(40, 82, 58)),
    "ice": dict(plaque=(60, 70, 100), tray=(150, 160, 180), felt=(40, 52, 90)),
    "starlight": dict(plaque=(54, 38, 90), tray=(120, 108, 160), felt=(46, 30, 84)),
}


def wood(size, seed, base, grain):
    """Wood grain for the plaques and trays, tileable across its edges."""
    n = fbm((size, size), seed, scales=(16, 6, 2), weights=(0.6, 0.3, 0.1))
    xx = np.mgrid[0:size, 0:size][1].astype(np.float32)
    t = (np.sin(xx * 2 * np.pi / size * 5 + n * 9) * 0.5 + 0.5) ** 3
    base, grain = np.array(base, np.float32), np.array(grain, np.float32)
    color = base * (1 - t[..., None]) + grain * t[..., None]
    return lit(color, fbm((size, size), seed + 1) * 0.3, 3, (0.84, 0.84, 0.84), (0.24, 0.24, 0.24),
               spec=0.2, power=40)


def shaded_box(size, box, radius, color, inner=None, felt=None, seed=0):
    w, h = size
    img = Image.new("RGBA", size, (0, 0, 0, 0))
    shadow = Image.new("L", size, 0)
    x0, y0, x1, y1 = box
    ImageDraw.Draw(shadow).rounded_rectangle([x0 + 3, y0 + 5, x1 + 3, y1 + 6], radius=radius, fill=150)
    img.putalpha(shadow.filter(ImageFilter.GaussianBlur(4)))
    shape = Image.new("L", size, 0)
    ImageDraw.Draw(shape).rounded_rectangle(box, radius=radius, fill=255)
    m = np.asarray(shape, np.float32) / 255
    h_map = gaussian_filter(np.minimum(gaussian_filter(m, 3) * 2, 1), 1)
    grainy = wood(max(w, h), seed + 2, color, tuple(int(c * 0.7) for c in color))[:h, :w]
    shaded = lit(grainy, h_map, 12, (0.5, 0.5, 0.5), (0.7, 0.68, 0.64), spec=0.25, power=24)
    body = Image.fromarray(np.dstack([shaded, m * 255]).astype(np.uint8), "RGBA")
    img.alpha_composite(body)
    if felt:
        fx0, fy0, fx1, fy1 = inner
        felt_img = Image.new("RGBA", size, felt + (255,))
        noise = fbm((h, w), seed + 9, scales=(2, 1), weights=(0.5, 0.5))
        arr = np.asarray(felt_img).astype(np.float32)
        arr[..., :3] *= (0.85 + noise[..., None] * 0.3)
        mask = Image.new("L", size, 0)
        ImageDraw.Draw(mask).rounded_rectangle(inner, radius=radius - 4, fill=255)
        felt_img = Image.fromarray(arr.astype(np.uint8), "RGBA")
        felt_img.putalpha(mask)
        img.alpha_composite(felt_img)
        lip = Image.new("L", size, 0)
        ImageDraw.Draw(lip).rounded_rectangle(inner, radius=radius - 4, outline=255, width=5)
        dark = Image.new("RGBA", size, (0, 0, 0, 0))
        dark.putalpha(Image.fromarray(np.minimum(np.asarray(lip.filter(ImageFilter.GaussianBlur(3)), np.float32),
                                                 np.asarray(mask, np.float32)).astype(np.uint8)).point(lambda v: int(v * 0.6)))
        img.alpha_composite(dark)
    edge = Image.new("L", size, 0)
    ImageDraw.Draw(edge).rounded_rectangle(box, radius=radius, outline=255, width=2)
    line = Image.new("RGBA", size, (16, 10, 8, 0))
    line.putalpha(edge.point(lambda v: int(v * 0.7)))
    img.alpha_composite(line)
    return img


def glow_dot(size=64):
    img = Image.new("RGBA", (size, size), (255, 214, 120, 0))
    a = Image.new("L", (size, size), 0)
    ImageDraw.Draw(a).ellipse([size * 0.18, size * 0.18, size * 0.82, size * 0.82], fill=150)
    a = a.filter(ImageFilter.GaussianBlur(size * 0.1))
    ImageDraw.Draw(a).ellipse([size * 0.36, size * 0.36, size * 0.64, size * 0.64], fill=255)
    img.putalpha(a)
    return img


def parts(spec, seed):
    """Plaque (0-64), tray (64-192) and the turn glow (64,192); the stud's slot at (0,192) is
    left for art/make_chess_3d.py."""
    atlas = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    atlas.alpha_composite(shaded_box((256, 64), (8, 6, 246, 54), 12, spec["plaque"], seed=seed), (0, 0))
    atlas.alpha_composite(shaded_box((256, 128), (8, 6, 246, 118), 14, spec["tray"], inner=(20, 18, 234, 106),
                                     felt=spec["felt"], seed=seed + 1), (0, 64))
    atlas.alpha_composite(glow_dot(), (64, 192))
    return atlas


def shadow():
    img = Image.new("RGBA", (64, 32), (0, 0, 0, 0))
    a = Image.new("L", (64, 32), 0)
    ImageDraw.Draw(a).ellipse([8, 8, 56, 24], fill=200)
    img.putalpha(a.filter(ImageFilter.GaussianBlur(4)))
    return img


def last_move(size=128, radius=10):
    # The last move's squares: a thin rounded edge over a glow from the edges in,
    # tinted per board in the game.
    y, x = np.mgrid[0:size, 0:size] + 0.5
    e = np.minimum(np.minimum(x, y), np.minimum(size - x, size - y))
    cx, cy = np.clip(x, radius, size - radius), np.clip(y, radius, size - radius)
    corner = radius - np.sqrt((x - cx) ** 2 + (y - cy) ** 2)
    in_corner = ((x < radius) | (x > size - radius)) & ((y < radius) | (y > size - radius))
    edge = np.where(in_corner, corner, e)
    line = np.clip(1 - np.abs(edge - 4) / 2.2, 0, 1) * (edge > 0)
    fill = (0.14 + 0.46 * np.clip(1 - edge / 52, 0, 1) ** 2.2) * (edge > 2)
    a = np.clip(np.maximum(line * 0.95, fill), 0, 1)
    out = np.zeros((size, size, 4), np.uint8)
    out[..., :3] = 255
    out[..., 3] = (a * 255).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def board(key, out):
    parts(BOARDS[key], list(BOARDS).index(key) * 5).save(out / f"parts-{key}.tga")


def export(out):
    out.mkdir(parents=True, exist_ok=True)
    for key in BOARDS:
        board(key, out)
    shadow().save(out / "shadow.tga")
    last_move().save(out / "last-move.tga")


if __name__ == "__main__":
    folder = Path(sys.argv[1] if len(sys.argv) > 1 else "out")
    if "--board" in sys.argv:
        folder.mkdir(parents=True, exist_ok=True)
        board(sys.argv[sys.argv.index("--board") + 1], folder)
        sys.exit()
    export(folder)
