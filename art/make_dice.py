"""Mali dice: five sets, faces 1 to 6, as full-color 64x64 TGAs.

    python3 make_dice.py <out folder> [--preview]

Drawn on a 256 grid at 4x, then scaled down.
"""
import random
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

GRID, SS = 256, 4
BIG = GRID * SS
PIPS = {
    1: [(128, 128)],
    2: [(76, 76), (180, 180)],
    3: [(72, 72), (128, 128), (184, 184)],
    4: [(76, 76), (180, 76), (76, 180), (180, 180)],
    5: [(72, 72), (184, 72), (128, 128), (72, 184), (184, 184)],
    6: [(76, 66), (180, 66), (76, 128), (180, 128), (76, 190), (180, 190)],
}

SETS = {
    "classic": {"label": "Classic", "top": (250, 247, 240), "bottom": (214, 206, 192), "edge": (40, 34, 46),
                "pip": (22, 18, 28), "pip_shape": "round"},
    "bone": {"label": "Tavern Bone", "top": (238, 224, 190), "bottom": (186, 160, 118), "edge": (88, 64, 40),
             "pip": (70, 46, 28), "pip_shape": "carved", "speckle": (150, 120, 80)},
    "shard": {"label": "Mali Shard", "top": (98, 70, 140), "bottom": (40, 24, 62), "edge": (184, 152, 238),
              "pip": (242, 158, 59), "pip_shape": "diamond", "glow": (242, 158, 59), "facets": True},
    "arcane": {"label": "Arcane", "top": (52, 60, 82), "bottom": (22, 26, 38), "edge": (127, 196, 255),
               "pip": (175, 230, 255), "pip_shape": "rune", "glow": (90, 170, 255), "speckle": (70, 80, 104)},
    "fel": {"label": "Fel", "top": (36, 44, 38), "bottom": (8, 12, 10), "edge": (110, 220, 80),
            "pip": (150, 255, 100), "pip_shape": "round", "glow": (110, 255, 70), "gloss": True},
}


def P(points):
    return [(x * SS, y * SS) for x, y in points]


def body_mask():
    mask = Image.new("L", (BIG, BIG), 0)
    ImageDraw.Draw(mask).rounded_rectangle([14 * SS, 14 * SS, 242 * SS, 242 * SS], radius=44 * SS, fill=255)
    return mask


def gradient(top, bottom):
    """A diagonal gradient, lighter at the top left."""
    small = Image.new("RGB", (64, 64))
    px = small.load()
    for y in range(64):
        for x in range(64):
            t = (x + y) / 126
            px[x, y] = tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3))
    return small.resize((BIG, BIG), Image.BICUBIC)


def pip_mask(face, shape, seed):
    mask = Image.new("L", (BIG, BIG), 0)
    d = ImageDraw.Draw(mask)
    rng = random.Random(seed)
    for cx, cy in PIPS[face]:
        if shape == "diamond":
            r = 21 if face != 1 else 30
            d.polygon(P([(cx, cy - r), (cx + r * 0.8, cy), (cx, cy + r), (cx - r * 0.8, cy)]), fill=255)
        elif shape == "rune":
            # A small glowing rune: a ring around a bright core.
            r = 20 if face != 1 else 27
            d.ellipse([(cx - r) * SS, (cy - r) * SS, (cx + r) * SS, (cy + r) * SS], outline=255, width=7 * SS)
            core = r * 0.42
            d.ellipse([(cx - core) * SS, (cy - core) * SS, (cx + core) * SS, (cy + core) * SS], fill=255)
        else:
            r = 17 if face != 1 else 22
            if shape == "carved":
                r += rng.uniform(-2, 1.5)
                cx, cy = cx + rng.uniform(-2, 2), cy + rng.uniform(-2, 2)
            d.ellipse([(cx - r) * SS, (cy - r) * SS, (cx + r) * SS, (cy + r) * SS], fill=255)
    return mask


def die(set_name, face):
    spec = SETS[set_name]
    shape = body_mask()
    image = Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
    body = gradient(spec["top"], spec["bottom"]).convert("RGBA")
    body.putalpha(shape)
    image.alpha_composite(body)
    if spec.get("speckle"):
        speck = Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
        d = ImageDraw.Draw(speck)
        rng = random.Random(face * 7 + len(set_name))
        for _ in range(260):
            x, y = rng.uniform(20, 236), rng.uniform(20, 236)
            r = rng.uniform(0.8, 2.6)
            d.ellipse([(x - r) * SS, (y - r) * SS, (x + r) * SS, (y + r) * SS], fill=spec["speckle"] + (rng.randint(40, 110),))
        speck.putalpha(ImageChops.multiply(speck.getchannel("A"), shape))
        image.alpha_composite(speck)
    if spec.get("facets"):
        facet = Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
        d = ImageDraw.Draw(facet)
        light = spec["edge"] + (55,)
        for line in ([(14, 14), (128, 128)], [(242, 14), (128, 128)], [(14, 242), (128, 128)], [(242, 242), (128, 128)]):
            d.line(P(line), fill=light, width=3 * SS)
        d.polygon(P([(14, 14), (242, 14), (128, 128)]), fill=(255, 255, 255, 22))
        facet.putalpha(ImageChops.multiply(facet.getchannel("A"), shape))
        image.alpha_composite(facet)
    if spec.get("gloss"):
        gloss = Image.new("L", (BIG, BIG), 0)
        ImageDraw.Draw(gloss).ellipse([30 * SS, 18 * SS, 150 * SS, 90 * SS], fill=70)
        gloss = ImageChops.multiply(gloss.filter(ImageFilter.GaussianBlur(14 * SS)), shape)
        layer = Image.new("RGBA", (BIG, BIG), (255, 255, 255, 0))
        layer.putalpha(gloss)
        image.alpha_composite(layer)
    # A soft top-left highlight on every body.
    shine = Image.new("L", (BIG, BIG), 0)
    ImageDraw.Draw(shine).rounded_rectangle([22 * SS, 22 * SS, 150 * SS, 110 * SS], radius=36 * SS, fill=40)
    shine = ImageChops.multiply(shine.filter(ImageFilter.GaussianBlur(20 * SS)), shape)
    layer = Image.new("RGBA", (BIG, BIG), (255, 255, 255, 0))
    layer.putalpha(shine)
    image.alpha_composite(layer)
    pips = pip_mask(face, spec["pip_shape"], face * 13)
    if spec.get("glow"):
        glow = pips.filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.GaussianBlur(7 * SS)).point(lambda v: int(v * 0.9))
        layer = Image.new("RGBA", (BIG, BIG), spec["glow"] + (0,))
        layer.putalpha(ImageChops.multiply(glow, shape))
        image.alpha_composite(layer)
    if spec["pip_shape"] == "carved":
        # Carved pips: a light lip below each hole, so they read as cut in.
        lip = ImageChops.offset(pips, 0, 3 * SS)
        layer = Image.new("RGBA", (BIG, BIG), (255, 248, 230, 0))
        layer.putalpha(ImageChops.subtract(lip, pips).point(lambda v: int(v * 0.5)))
        image.alpha_composite(layer)
    layer = Image.new("RGBA", (BIG, BIG), spec["pip"] + (0,))
    layer.putalpha(pips)
    image.alpha_composite(layer)
    # The outline last, so every set has a crisp edge on any background.
    edge = ImageChops.subtract(shape, shape.filter(ImageFilter.MinFilter(5 * SS + 1)))
    layer = Image.new("RGBA", (BIG, BIG), spec["edge"] + (0,))
    layer.putalpha(edge)
    image.alpha_composite(layer)
    return image.resize((64, 64), Image.LANCZOS)


def export(out):
    out.mkdir(parents=True, exist_ok=True)
    for name in SETS:
        for face in range(1, 7):
            die(name, face).save(out / f"{name}-{face}.tga")


def preview(out, path):
    from PIL import ImageFont
    font = ImageFont.truetype(str(Path(__file__).resolve().parent.parent / "media" / "Inter-Medium.ttf"), 18)
    rows = list(SETS)
    image = Image.new("RGBA", (40 + 6 * 76 + 30 + 6 * 40, 30 + len(rows) * 96), (18, 16, 24, 255))
    draw = ImageDraw.Draw(image)
    for r, name in enumerate(rows):
        y = 20 + r * 96
        draw.text((20, y), SETS[name]["label"], fill=(214, 200, 240), font=font)
        for face in range(1, 7):
            tile = Image.open(out / f"{name}-{face}.tga")
            image.alpha_composite(tile, (20 + (face - 1) * 76, y + 26))
            small = tile.resize((32, 32), Image.LANCZOS)
            image.alpha_composite(small, (20 + 6 * 76 + 30 + (face - 1) * 40, y + 42))
    image.convert("RGB").save(path)


if __name__ == "__main__":
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "out")
    export(out)
    if "--preview" in sys.argv:
        preview(out, out / "dice-preview.png")
