"""Kablammo! art: the two grounds, ten pieces seen from above and their wrecks, shot marks,
the flame flipbook for burning wrecks, and the Mega Bomb and Salvo icons.

    python3 make_kablammo.py <out folder> [--preview]

Pieces are drawn lying across (L cells by 1) on a 512x64 canvas, plus an upright 64x512
copy, one cell being 64 pixels. The painted look comes from kablammo_paint.py.
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

import kablammo_paint as kp

CELL = 64
SS = 4
HARBOR = [("juggernaut", 5), ("frigate", 4), ("submarine", 3), ("zeppelin", 3), ("gyrocopter", 2)]
SIEGE = [("demolisher", 5), ("siegewagon", 4), ("catapult", 3), ("shredder", 3), ("rocketcart", 2)]


def mega_icon(size=64):
    """A round goblin bomb with a lit fuse and a plus of sparks around it."""
    n = size * SS
    image = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(image)
    c = n * 0.52
    r = n * 0.3
    d.ellipse([c - r, c - r + n * 0.04, c + r, c + r + n * 0.04], fill=(0, 0, 0, 90))
    d.ellipse([c - r, c - r, c + r, c + r], fill=(46, 44, 52, 255))
    d.ellipse([c - r * 0.78, c - r * 0.82, c + r * 0.3, c + r * 0.2], fill=(84, 82, 96, 255))
    d.ellipse([c - r * 0.55, c - r * 0.6, c - r * 0.2, c - r * 0.25], fill=(170, 168, 184, 255))
    d.rectangle([c + r * 0.35, c - r * 1.05, c + r * 0.75, c - r * 0.7], fill=(150, 120, 60, 255))
    d.line([(c + r * 0.55, c - r * 1.05), (c + r * 0.9, c - r * 1.45)], fill=(200, 180, 150, 255), width=SS * 3)
    sx, sy = c + r * 0.95, c - r * 1.5
    for a in range(0, 360, 45):
        rad = math.radians(a)
        length = n * (0.09 if a % 90 == 0 else 0.055)
        d.line([(sx, sy), (sx + math.cos(rad) * length, sy + math.sin(rad) * length)], fill=(255, 210, 80, 255),
               width=SS * 2)
    d.ellipse([sx - SS * 3, sy - SS * 3, sx + SS * 3, sy + SS * 3], fill=(255, 245, 200, 255))
    return image.resize((size, size), Image.LANCZOS)


def shot_pip(size=32):
    n = size * SS
    image = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(image)
    c = n / 2
    d.ellipse([c - n * 0.3, c - n * 0.3, c + n * 0.3, c + n * 0.3], fill=(255, 255, 255, 255))
    d.ellipse([c - n * 0.18, c - n * 0.22, c - n * 0.02, c - n * 0.06], fill=(255, 255, 255, 120))
    return image.resize((size, size), Image.LANCZOS)


def upright(image):
    up = Image.new("RGBA", (CELL, CELL * 8), (0, 0, 0, 0))
    up.alpha_composite(image.rotate(-90, expand=True).crop((0, 0, CELL, CELL * 8)))
    return up


def export(out):
    out.mkdir(parents=True, exist_ok=True)
    for seed, (name, length) in enumerate(HARBOR + SIEGE, 1):
        drawn = kp.PIECES[name]().render()
        for suffix, image in (("", drawn), ("-wreck", kp.burnt_and_broken(drawn, seed))):
            piece = kp.board_piece(image, length, CELL)
            piece.save(out / f"{name}{suffix}.tga")
            upright(piece).save(out / f"{name}{suffix}-up.tga")
    kp.harbor_ground().save(out / "ground-harbor.tga")
    kp.siege_ground().save(out / "ground-siege.tga")
    kp.splash().save(out / "splash.tga")
    kp.crater().save(out / "crater.tga")
    kp.fire().save(out / "fire.tga")
    kp.flame_sheet().save(out / "flames.tga")
    mega_icon().save(out / "mega-bomb.tga")
    shot_pip().save(out / "shot.tga")


def preview(out, path):
    """Both themes on a 6x5 corner of the board: pieces, a burning wreck, hits, misses and the trackers."""
    cell, cols, rows, track = 52, 7, 6, 20
    sheet = Image.new("RGBA", (2 * cols * cell + 60, rows * cell + 80), (22, 19, 28, 255))
    flame = Image.open(out / "flames.tga").crop((CELL * 2, 0, CELL * 3, CELL)).resize((cell, cell), Image.LANCZOS)
    layouts = {
        "harbor": [(0, 0, "h"), (6, 1, "v"), (0, 2, "h"), (1, 4, "h"), (4, 4, "h")],
        "siege": [(0, 0, "h"), (6, 1, "v"), (0, 2, "h"), (1, 4, "h"), (4, 4, "h")],
    }
    sunk = {"harbor": 2, "siege": 2}
    for k, (kind, fleet) in enumerate((("harbor", HARBOR), ("siege", SIEGE))):
        x0, y0 = 20 + k * (cols * cell + 20), 20
        ground = Image.open(out / f"ground-{kind}.tga").convert("RGBA").resize((cols * cell, rows * cell))
        sheet.alpha_composite(ground, (x0, y0))
        d = ImageDraw.Draw(sheet)
        for i in range(1, cols):
            d.line([(x0 + i * cell, y0), (x0 + i * cell, y0 + rows * cell)], fill=(20, 12, 8, 90))
        for j in range(1, rows):
            d.line([(x0, y0 + j * cell), (x0 + cols * cell, y0 + j * cell)], fill=(20, 12, 8, 90))
        tx = x0
        for i, ((name, length), (cx, cy, way)) in enumerate(zip(fleet, layouts[kind])):
            suffix = "-wreck" if i == sunk[kind] else ""
            if way == "h":
                img = Image.open(out / f"{name}{suffix}.tga").crop((0, 0, length * CELL, CELL))
                img = img.resize((length * cell, cell), Image.LANCZOS)
            else:
                img = Image.open(out / f"{name}{suffix}-up.tga").crop((0, 0, CELL, length * CELL))
                img = img.resize((cell, length * cell), Image.LANCZOS)
            if cy + (length if way == "v" else 1) <= rows and cx + (length if way == "h" else 1) <= cols:
                sheet.alpha_composite(img, (x0 + cx * cell, y0 + cy * cell))
                if suffix:
                    for j in range(length):
                        sx, sy = (cx + j, cy) if way == "h" else (cx, cy + j)
                        sheet.alpha_composite(flame, (x0 + sx * cell, y0 + sy * cell - 6))
            strip = Image.open(out / f"{name}{suffix}.tga").crop((0, 0, length * CELL, CELL))
            sheet.alpha_composite(strip.resize((length * track, track), Image.LANCZOS), (tx, y0 + rows * cell + 10))
            tx += length * track + 8
        miss = Image.open(out / ("splash.tga" if kind == "harbor" else "crater.tga")).resize((cell, cell))
        hit = Image.open(out / "fire.tga").resize((cell, cell))
        for (mx, my), mark in (((5, 0), miss), ((3, 3), miss), ((2, 0), hit), ((4, 5), miss)):
            sheet.alpha_composite(mark, (x0 + mx * cell, y0 + my * cell))
    sheet.convert("RGB").save(path)


if __name__ == "__main__":
    folder = Path(sys.argv[1] if len(sys.argv) > 1 else "out")
    export(folder)
    if "--preview" in sys.argv:
        preview(folder, folder / "kablammo-preview.png")
