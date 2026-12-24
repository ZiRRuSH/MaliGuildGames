"""Modern chess art: material boards, their frames, plaques and trays, the scoresheet, and the piece sets.

    python3 art/make_chess_modern.py out            # write the textures to out/
    python3 art/make_chess_modern.py out --preview  # and a preview sheet of every set
    python3 art/make_chess_modern.py out --board starlight  # just one board's three files

Copy out/*.tga into media/chess/modern/. The pieces are modelled in art/chess3d: turned
pieces from lathe profiles, and the Fantasy set as characters on short chess feet.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import gaussian_filter

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE / "chess3d"))
from shading import fbm, lit  # noqa: E402
import turned  # noqa: E402
import shapes  # noqa: E402
import cast  # noqa: E402

PIECES = ["king", "queen", "rook", "bishop", "knight", "pawn"]
SIZE = 128

# Each set: how its pieces are made, and the light and dark materials.
SETS = {
    "staunton-wood": ("turned", None, "boxwood", "ebony"),
    "staunton-marble": ("turned", None, "marble", "onyx"),
    "cafe-wood": ("shape", "cafe", "boxwood", "ebony"),
    "slim-marble": ("shape", "slim", "marble", "onyx"),
    "slim-metal": ("shape", "slim", "brass", "pewter"),
    "crystal": ("turned", None, "frost", "fel"),
    "fantasy": ("cast", None, None, None),
}
FANTASY = {
    "white": {"king": cast.human_king, "queen": cast.human_queen, "rook": cast.human_rook,
              "bishop": cast.human_bishop, "knight": cast.charger, "pawn": cast.human_pawn},
    "black": {"king": cast.orc_king, "queen": cast.orc_queen, "rook": cast.orc_rook,
              "bishop": cast.orc_bishop, "knight": cast.wolf, "pawn": cast.orc_pawn},
}

# Boards: light and dark squares, the rim around them, and the plaques' and trays' colors.
BOARDS = {
    "inlay": dict(light=("veneer", (220, 186, 132), (192, 152, 100)), dark=("veneer", (138, 88, 52), (108, 66, 38)),
                  rim=("wood", (74, 44, 26), (44, 24, 14)), stud=(196, 152, 72), plaque=(92, 58, 34),
                  tray=(88, 56, 32), felt=(40, 72, 46)),
    "marble": dict(light=("marble", (232, 228, 226), (176, 168, 178)), dark=("marble", (58, 40, 66), (150, 110, 170)),
                   rim=("metal", (186, 188, 198), (130, 132, 146)), stud=(236, 140, 220), plaque=(70, 50, 86),
                   tray=(150, 152, 166), felt=(70, 40, 90)),
    "slate": dict(light=("metal", (88, 94, 90), (66, 72, 68)), dark=("metal", (40, 44, 42), (26, 30, 28)),
                  rim=("metal", (54, 52, 50), (34, 32, 30)), stud=(110, 220, 60), plaque=(50, 48, 46),
                  tray=(60, 58, 56), felt=(24, 40, 24)),
    "leather": dict(light=("leather", (226, 214, 186), (200, 186, 156)), dark=("leather", (40, 82, 58), (24, 56, 38)),
                    rim=("wood", (112, 46, 32), (70, 26, 18)), stud=(210, 170, 80), plaque=(104, 44, 30),
                    tray=(112, 46, 32), felt=(40, 82, 58)),
    "ice": dict(light=("frost", (214, 228, 244), (180, 200, 226)), dark=("frost", (48, 70, 120), (30, 46, 86)),
                rim=("metal", (186, 196, 214), (120, 130, 150)), stud=(170, 210, 255), plaque=(60, 70, 100),
                tray=(150, 160, 180), felt=(40, 52, 90)),
    "starlight": dict(light=("starlight", (178, 164, 222), (146, 128, 200)),
                      dark=("starlight", (44, 30, 80), (86, 58, 146)),
                      rim=("metal", (150, 136, 196), (84, 70, 130)), stud=(200, 160, 255), plaque=(54, 38, 90),
                      tray=(120, 108, 160), felt=(46, 30, 84)),
}


def surface(kind, size, seed, base, grain):
    """A material, tileable across its edges."""
    n = fbm((size, size), seed, scales=(16, 6, 2), weights=(0.6, 0.3, 0.1))
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    step = 2 * np.pi / size
    if kind == "wood":
        t = (np.sin(xx * step * 5 + n * 9) * 0.5 + 0.5) ** 3
    elif kind == "veneer":
        t = (np.sin(xx * step * 3 + n * 3.5) * 0.5 + 0.5) ** 2 * 0.55 + n * 0.25
    elif kind == "marble":
        v = np.abs(np.sin(xx * step * 2 + yy * step + n * 9))
        t = np.clip(1 - v * 9, 0, 1) * 0.9 + n * 0.15
    elif kind == "leather":
        pebble = fbm((size, size), seed + 3, scales=(1.5, 0.8), weights=(0.6, 0.4))
        t = pebble * 0.6 + n * 0.3
    elif kind == "starlight":
        t = np.clip(fbm((size, size), seed + 5, scales=(24, 10), weights=(0.7, 0.3)) * 1.2 - 0.1, 0, 1) * 0.8
    elif kind == "frost":
        t = (np.sin((xx + yy) * step * 3 + n * 6) * 0.5 + 0.5) ** 4 * 0.5 + n * 0.35
    else:
        t = n * 0.35
    base, grain = np.array(base, np.float32), np.array(grain, np.float32)
    color = base * (1 - t[..., None]) + grain * t[..., None]
    if kind == "starlight":
        color = stars(color, seed)
    return lit(color, fbm((size, size), seed + 1) * 0.3, 3, (0.84, 0.84, 0.84), (0.24, 0.24, 0.24),
               spec=0.2, power=40)


def stars(color, seed, count=14):
    """Faint stars, kept off the tile's edges so the squares still meet cleanly."""
    rng = np.random.RandomState(seed)
    size = color.shape[0]
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    for _ in range(count):
        x, y = rng.uniform(6, size - 6, 2)
        bright = rng.uniform(0.25, 0.6)
        glow = np.exp(-((xx - x) ** 2 + (yy - y) ** 2) / rng.uniform(0.6, 1.6))
        color = color + glow[..., None] * bright * (255 - color)
    return color


def squares(spec):
    atlas = Image.new("RGB", (256, 256))
    for row, side in enumerate(("light", "dark")):
        kind, base, grain = spec[side]
        for col in range(2):
            tile = surface(kind, 128, 11 + row * 7 + col * 3, base, grain)
            atlas.paste(Image.fromarray(tile.astype(np.uint8)), (col * 128, row * 128))
    return atlas.convert("RGBA")


def rim(spec):
    kind, base, grain = spec["rim"]
    return Image.fromarray(surface(kind, 128, 5, base, grain).astype(np.uint8)).convert("RGBA")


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
    grainy = surface("wood", max(w, h), seed + 2, color, tuple(int(c * 0.7) for c in color))[:h, :w]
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


def stud(color, size=64):
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    c = size / 2
    d = np.sqrt((xx - c) ** 2 + (yy - c) ** 2) / (size * 0.42)
    m = np.clip((1 - d) * 8, 0, 1)
    h = np.sqrt(np.clip(1 - d ** 2, 0, 1))
    shaded = lit(np.ones((size, size, 3)) * np.array(color, np.float32), h, 20, (0.4, 0.4, 0.4), (0.8, 0.78, 0.74),
                 spec=1.0, power=20)
    return Image.fromarray(np.dstack([shaded, m * 255]).astype(np.uint8), "RGBA")


def glow_dot(size=64):
    img = Image.new("RGBA", (size, size), (255, 214, 120, 0))
    a = Image.new("L", (size, size), 0)
    ImageDraw.Draw(a).ellipse([size * 0.18, size * 0.18, size * 0.82, size * 0.82], fill=150)
    a = a.filter(ImageFilter.GaussianBlur(size * 0.1))
    ImageDraw.Draw(a).ellipse([size * 0.36, size * 0.36, size * 0.64, size * 0.64], fill=255)
    img.putalpha(a)
    return img


def parts(spec, seed):
    """Plaque (0-64), tray (64-192), stud (0,192) and the turn glow (64,192)."""
    atlas = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    atlas.alpha_composite(shaded_box((256, 64), (8, 6, 246, 54), 12, spec["plaque"], seed=seed), (0, 0))
    atlas.alpha_composite(shaded_box((256, 128), (8, 6, 246, 118), 14, spec["tray"], inner=(20, 18, 234, 106),
                                     felt=spec["felt"], seed=seed + 1), (0, 64))
    atlas.alpha_composite(stud(spec["stud"]), (0, 192))
    atlas.alpha_composite(glow_dot(), (64, 192))
    return atlas


def paper():
    noise = fbm((256, 128), 4) * 16
    base = np.ones((256, 128, 3)) * np.array([242, 236, 218], np.float32) - noise[..., None]
    return Image.fromarray(np.clip(base, 0, 255).astype(np.uint8)).convert("RGBA")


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


def shrink(img, scale, foot):
    # Smaller about the middle of its base, so it still stands on the same spot.
    size = round(SIZE * scale)
    out = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    out.paste(img.resize((size, size), Image.LANCZOS), (round(SIZE / 2 * (1 - scale)), round(foot * (1 - scale))))
    return out


def piece(set_key, side, name):
    how, shape, light, dark = SETS[set_key]
    if how == "cast":
        img = FANTASY[side][name]().render(SIZE)
        # The cast's pawns are drawn as tall as the rest; they stand 85% as high.
        return shrink(img, 0.85, 119) if name == "pawn" else img
    material = light if side == "white" else dark
    seed = PIECES.index(name) + (7 if side == "black" else 0)
    if how == "turned":
        return turned.render(name, material, SIZE, seed=seed)
    return shapes.render(shape, name, material, SIZE, seed=seed)


def board(key, out):
    spec = BOARDS[key]
    squares(spec).save(out / f"board-{key}.tga")
    rim(spec).save(out / f"rim-{key}.tga")
    parts(spec, list(BOARDS).index(key) * 5).save(out / f"parts-{key}.tga")


def export(out):
    out.mkdir(parents=True, exist_ok=True)
    for key in BOARDS:
        board(key, out)
    paper().save(out / "paper.tga")
    shadow().save(out / "shadow.tga")
    last_move().save(out / "last-move.tga")
    for key in SETS:
        for side in ("white", "black"):
            for name in PIECES:
                piece(key, side, name).save(out / f"{key}-{side}-{name}.tga")


def preview(out, path):
    cell = 72
    sheet = Image.new("RGBA", (cell * 12 + 20, len(SETS) * (cell + 10) + 10), (24, 21, 30, 255))
    for row, key in enumerate(SETS):
        for i, (side, name) in enumerate([(s, n) for s in ("white", "black") for n in PIECES]):
            x, y = 10 + i * cell, 10 + row * (cell + 10)
            ImageDraw.Draw(sheet).rectangle([x, y, x + cell, y + cell],
                                            fill=(96, 88, 104) if (i + row) % 2 else (60, 54, 66))
            img = Image.open(out / f"{key}-{side}-{name}.tga").resize((cell, cell), Image.LANCZOS)
            sheet.alpha_composite(img, (x, y))
    sheet.convert("RGB").save(path)


if __name__ == "__main__":
    folder = Path(sys.argv[1] if len(sys.argv) > 1 else "out")
    if "--board" in sys.argv:
        folder.mkdir(parents=True, exist_ok=True)
        board(sys.argv[sys.argv.index("--board") + 1], folder)
        sys.exit()
    export(folder)
    if "--preview" in sys.argv:
        preview(folder, folder / "chess-modern-preview.png")
