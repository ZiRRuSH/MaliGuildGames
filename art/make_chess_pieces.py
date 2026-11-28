"""Mali chess pieces: three styles, each piece as a fill layer and an outline layer.

Both layers are white on transparent so the game can tint them from the theme.
Shapes are drawn on a 256 grid at 4x and scaled down to 64x64.
"""
import math
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

GRID = 256
SS = 4
BIG = GRID * SS
PIECES = ["king", "queen", "rook", "bishop", "knight", "pawn"]


def P(points):
    return [(x * SS, y * SS) for x, y in points]


def smooth(points, steps=8):
    """Closed Catmull-Rom curve through the points."""
    out = []
    n = len(points)
    for i in range(n):
        p0, p1, p2, p3 = points[i - 1], points[i], points[(i + 1) % n], points[(i + 2) % n]
        for s in range(steps):
            t = s / steps
            t2, t3 = t * t, t * t * t
            out.append(tuple(
                SS * 0.5 * (2 * p1[k] + (-p0[k] + p2[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t2
                            + (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * t3)
                for k in range(2)))
    return out


def canvas():
    image = Image.new("L", (BIG, BIG), 0)
    return image, ImageDraw.Draw(image)


def ellipse(draw, cx, cy, rx, ry, fill=255):
    draw.ellipse([(cx - rx) * SS, (cy - ry) * SS, (cx + rx) * SS, (cy + ry) * SS], fill=fill)


def base(draw):
    draw.rounded_rectangle([54 * SS, 206 * SS, 202 * SS, 230 * SS], radius=8 * SS, fill=255)
    draw.rounded_rectangle([72 * SS, 190 * SS, 184 * SS, 210 * SS], radius=6 * SS, fill=255)


# Classic: tournament-style silhouettes.

def classic(name):
    mask, d = canvas()
    base(d)
    if name == "pawn":
        d.polygon(P([(98, 192), (158, 192), (142, 134), (114, 134)]), fill=255)
        ellipse(d, 128, 132, 36, 9)
        ellipse(d, 128, 96, 32, 32)
    elif name == "rook":
        d.polygon(P([(80, 192), (176, 192), (168, 100), (88, 100)]), fill=255)
        d.rectangle([70 * SS, 62 * SS, 186 * SS, 104 * SS], fill=255)
        for x0, x1 in ((94, 112), (144, 162)):
            d.rectangle([x0 * SS, 60 * SS, x1 * SS, 82 * SS], fill=0)
        d.rectangle([80 * SS, 104 * SS, 176 * SS, 110 * SS], fill=255)
    elif name == "bishop":
        d.polygon(P([(98, 192), (158, 192), (144, 150), (112, 150)]), fill=255)
        ellipse(d, 128, 148, 40, 9)
        d.polygon(smooth([(128, 40), (160, 82), (166, 112), (150, 138), (106, 138), (90, 112), (96, 82)]), fill=255)
        ellipse(d, 128, 34, 11, 11)
        d.line(P([(112, 104), (150, 70)]), fill=0, width=9 * SS)
    elif name == "queen":
        d.polygon(P([(90, 192), (166, 192), (150, 128), (106, 128)]), fill=255)
        ellipse(d, 128, 128, 46, 10)
        d.polygon(P([(80, 122), (72, 66), (102, 100), (128, 52), (154, 100), (184, 66), (176, 122)]), fill=255)
        for x, y in ((72, 62), (128, 46), (184, 62), (100, 86), (156, 86)):
            ellipse(d, x, y, 10, 10)
    elif name == "king":
        d.polygon(P([(90, 192), (166, 192), (150, 128), (106, 128)]), fill=255)
        ellipse(d, 128, 128, 46, 10)
        d.polygon(smooth([(82, 122), (78, 96), (100, 78), (128, 74), (156, 78), (178, 96), (174, 122)]), fill=255)
        d.rectangle([120 * SS, 22 * SS, 136 * SS, 80 * SS], fill=255)
        d.rectangle([104 * SS, 36 * SS, 152 * SS, 52 * SS], fill=255)
    elif name == "knight":
        head = smooth([
            (178, 192), (174, 150), (182, 112), (176, 76), (158, 52), (146, 30), (134, 50),
            (110, 54), (84, 74), (60, 104), (58, 124), (76, 134), (102, 124), (118, 122),
            (104, 150), (90, 176), (88, 192),
        ], steps=6)
        d.polygon(head, fill=255)
        ellipse(d, 118, 84, 7, 7, fill=0)
        d.line(P([(150, 64), (172, 100)]), fill=0, width=5 * SS)
    return mask


# Mali Shard: faceted, crystal-cut shapes, with facet lines as detail.

def shard(name):
    mask, d = canvas()
    detail, dd = canvas()
    d.polygon(P([(58, 230), (198, 230), (186, 206), (70, 206)]), fill=255)
    d.polygon(P([(76, 208), (180, 208), (170, 190), (86, 190)]), fill=255)
    if name == "pawn":
        d.polygon(P([(100, 192), (156, 192), (140, 136), (116, 136)]), fill=255)
        d.polygon(P([(128, 58), (160, 96), (128, 134), (96, 96)]), fill=255)
        dd.line(P([(128, 58), (128, 134)]), fill=255, width=4 * SS)
    elif name == "rook":
        d.polygon(P([(82, 192), (174, 192), (166, 104), (90, 104)]), fill=255)
        d.polygon(P([(70, 104), (186, 104), (186, 60), (166, 60), (160, 78), (148, 60),
                     (108, 60), (96, 78), (90, 60), (70, 60)]), fill=255)
        dd.line(P([(128, 104), (128, 192)]), fill=255, width=4 * SS)
    elif name == "bishop":
        d.polygon(P([(100, 192), (156, 192), (142, 150), (114, 150)]), fill=255)
        d.polygon(P([(128, 30), (166, 92), (148, 148), (108, 148), (90, 92)]), fill=255)
        d.line(P([(110, 108), (148, 72)]), fill=0, width=9 * SS)
        dd.line(P([(128, 30), (128, 148)]), fill=255, width=4 * SS)
    elif name == "queen":
        d.polygon(P([(90, 192), (166, 192), (150, 130), (106, 130)]), fill=255)
        d.polygon(P([(78, 130), (66, 56), (104, 96), (128, 36), (152, 96), (190, 56), (178, 130)]), fill=255)
        dd.line(P([(104, 96), (110, 130)]), fill=255, width=4 * SS)
        dd.line(P([(152, 96), (146, 130)]), fill=255, width=4 * SS)
    elif name == "king":
        d.polygon(P([(90, 192), (166, 192), (150, 130), (106, 130)]), fill=255)
        d.polygon(P([(78, 130), (84, 92), (128, 70), (172, 92), (178, 130)]), fill=255)
        d.polygon(P([(128, 16), (142, 36), (136, 40), (156, 40), (156, 52), (136, 52), (136, 74),
                     (120, 74), (120, 52), (100, 52), (100, 40), (120, 40), (114, 36)]), fill=255)
        dd.line(P([(128, 70), (128, 130)]), fill=255, width=4 * SS)
    elif name == "knight":
        d.polygon(P([
            (178, 192), (172, 148), (184, 110), (172, 70), (148, 28), (136, 52), (108, 54),
            (62, 100), (58, 126), (82, 136), (116, 120), (100, 152), (88, 192),
        ]), fill=255)
        d.polygon(P([(112, 78), (124, 74), (122, 88)]), fill=0)
        dd.line(P([(148, 28), (156, 90), (172, 148)]), fill=255, width=4 * SS)
    return mask, detail


# Staunton: the carved tournament set, with collar rings and a stepped base.

def staunton_base(d, dd):
    d.rounded_rectangle([50 * SS, 212 * SS, 206 * SS, 232 * SS], radius=6 * SS, fill=255)
    d.rounded_rectangle([64 * SS, 196 * SS, 192 * SS, 216 * SS], radius=8 * SS, fill=255)
    dd.line(P([(66, 213), (190, 213)]), fill=255, width=3 * SS)


def collar(d, dd, y, rx, ry=8):
    ellipse(d, 128, y, rx, ry)
    dd.line(P([(128 - rx + 6, y), (128 + rx - 6, y)]), fill=255, width=3 * SS)


def staunton(name):
    mask, d = canvas()
    detail, dd = canvas()
    staunton_base(d, dd)
    if name == "pawn":
        d.polygon(smooth([(96, 200), (114, 176), (118, 150), (138, 150), (142, 176), (160, 200)], steps=6), fill=255)
        collar(d, dd, 148, 34)
        ellipse(d, 128, 106, 33, 33)
    elif name == "rook":
        d.polygon(P([(82, 200), (174, 200), (164, 106), (92, 106)]), fill=255)
        d.rectangle([72 * SS, 64 * SS, 184 * SS, 106 * SS], fill=255)
        for x0, x1 in ((90, 106), (120, 136), (150, 166)):
            d.rectangle([x0 * SS, 62 * SS, x1 * SS, 82 * SS], fill=0)
        dd.line(P([(82, 106), (174, 106)]), fill=255, width=3 * SS)
        dd.line(P([(86, 184), (170, 184)]), fill=255, width=3 * SS)
    elif name == "bishop":
        d.polygon(smooth([(96, 200), (112, 176), (116, 158), (140, 158), (144, 176), (160, 200)], steps=6), fill=255)
        collar(d, dd, 156, 40)
        ellipse(d, 128, 142, 26, 6)
        d.polygon(smooth([(128, 40), (156, 74), (166, 104), (156, 132), (100, 132), (90, 104), (100, 74)]), fill=255)
        ellipse(d, 128, 30, 11, 11)
        d.line(P([(110, 100), (150, 66)]), fill=0, width=8 * SS)
    elif name == "queen":
        d.polygon(smooth([(90, 200), (108, 172), (112, 134), (144, 134), (148, 172), (166, 200)], steps=6), fill=255)
        collar(d, dd, 134, 44)
        collar(d, dd, 120, 34, 6)
        d.polygon(P([(96, 118), (82, 64), (104, 92), (116, 56), (128, 90), (140, 56), (152, 92), (174, 64), (160, 118)]), fill=255)
        for x, y in ((82, 60), (116, 52), (140, 52), (174, 60)):
            ellipse(d, x, y, 8, 8)
        ellipse(d, 128, 40, 11, 11)
        d.rectangle([124 * SS, 40 * SS, 132 * SS, 92 * SS], fill=255)
    elif name == "king":
        d.polygon(smooth([(90, 200), (108, 172), (112, 134), (144, 134), (148, 172), (166, 200)], steps=6), fill=255)
        collar(d, dd, 134, 44)
        collar(d, dd, 120, 34, 6)
        d.polygon(smooth([(92, 118), (86, 92), (104, 72), (128, 68), (152, 72), (170, 92), (164, 118)]), fill=255)
        dd.line(P([(98, 96), (158, 96)]), fill=255, width=3 * SS)
        # A flared cross.
        d.polygon(P([(120, 70), (122, 44), (106, 48), (106, 30), (122, 34), (118, 14), (138, 14), (134, 34),
                     (150, 30), (150, 48), (134, 44), (136, 70)]), fill=255)
    elif name == "knight":
        d.polygon(smooth([
            (178, 200), (172, 156), (184, 116), (178, 78), (160, 52), (150, 24), (136, 46),
            (110, 52), (82, 72), (58, 102), (54, 122), (70, 134), (98, 126), (116, 124),
            (102, 152), (88, 180), (86, 200),
        ], steps=6), fill=255)
        ellipse(d, 116, 82, 7, 6, fill=0)
        ellipse(d, 66, 114, 4, 4, fill=0)
        for a, b in (((156, 64), (174, 92)), ((166, 98), (178, 124)), ((168, 134), (176, 160))):
            dd.line(P([a, b]), fill=255, width=3 * SS)
        dd.line(P([(84, 196), (176, 196)]), fill=255, width=3 * SS)
    return mask, detail


# Arcane: a fantasy set. Footsoldier, watchtower, hooded mage, wolf,
# circlet queen and horned king.

def arcane_base(d, dd):
    d.polygon(P([(62, 208), (194, 208), (204, 218), (204, 226), (196, 232), (60, 232), (52, 226), (52, 218)]), fill=255)
    d.polygon(P([(78, 194), (178, 194), (186, 210), (70, 210)]), fill=255)
    dd.polygon(P([(128, 212), (136, 220), (128, 228), (120, 220)]), fill=255)


def arcane(name):
    mask, d = canvas()
    detail, dd = canvas()
    arcane_base(d, dd)
    if name == "pawn":
        d.polygon(smooth([(90, 198), (96, 172), (110, 158), (146, 158), (160, 172), (166, 198)], steps=6), fill=255)
        d.polygon(smooth([(102, 158), (98, 126), (108, 102), (128, 94), (148, 102), (158, 126), (154, 158)]), fill=255)
        d.rectangle([124 * SS, 82 * SS, 132 * SS, 98 * SS], fill=255)
        d.rectangle([108 * SS, 122 * SS, 148 * SS, 130 * SS], fill=0)
        d.rectangle([124 * SS, 122 * SS, 132 * SS, 146 * SS], fill=0)
    elif name == "rook":
        d.polygon(P([(86, 198), (170, 198), (162, 96), (94, 96)]), fill=255)
        d.polygon(P([(76, 98), (180, 98), (180, 70), (164, 70), (164, 82), (148, 82), (148, 70),
                     (108, 70), (108, 82), (92, 82), (92, 70), (76, 70)]), fill=255)
        d.rectangle([125 * SS, 30 * SS, 131 * SS, 72 * SS], fill=255)
        d.polygon(P([(131, 30), (162, 40), (131, 50)]), fill=255)
        d.rounded_rectangle([118 * SS, 118 * SS, 138 * SS, 156 * SS], radius=10 * SS, fill=0)
        for y in (172, 186):
            dd.line(P([(92, y), (164, y)]), fill=255, width=3 * SS)
        dd.line(P([(110, 172), (110, 186)]), fill=255, width=3 * SS)
        dd.line(P([(146, 172), (146, 186)]), fill=255, width=3 * SS)
    elif name == "bishop":
        d.polygon(smooth([(84, 198), (94, 168), (108, 146), (148, 146), (162, 168), (172, 198)], steps=6), fill=255)
        d.polygon(smooth([(98, 148), (94, 110), (106, 78), (128, 50), (154, 24), (148, 58),
                          (162, 92), (164, 122), (158, 148)], steps=8), fill=255)
        ellipse(d, 128, 114, 18, 22, fill=0)
        ellipse(d, 121, 110, 4, 4)
        ellipse(d, 135, 110, 4, 4)
    elif name == "knight":
        d.polygon(smooth([
            (180, 198), (174, 152), (184, 112), (178, 80), (170, 56), (164, 18), (150, 52),
            (140, 26), (128, 58), (100, 70), (76, 84), (52, 98), (50, 110), (90, 112),
            (98, 120), (70, 128), (74, 140), (108, 140), (100, 170), (90, 198),
        ], steps=5), fill=255)
        d.polygon(P([(108, 80), (126, 76), (120, 88)]), fill=0)
        for a, b in (((172, 92), (156, 104)), ((178, 118), (160, 128)), ((176, 144), (160, 152))):
            dd.line(P([a, b]), fill=255, width=4 * SS)
    elif name == "queen":
        d.polygon(smooth([(76, 198), (94, 160), (106, 126), (150, 126), (162, 160), (180, 198)], steps=6), fill=255)
        ellipse(d, 128, 126, 50, 10)
        ellipse(d, 128, 96, 30, 30)
        d.polygon(P([(92, 80), (84, 46), (106, 66), (114, 34), (128, 58), (128, 20), (128, 58),
                     (142, 34), (150, 66), (172, 46), (164, 80)]), fill=255)
        d.polygon(P([(128, 20), (136, 60), (120, 60)]), fill=255)
        for x, y in ((84, 42), (114, 30), (142, 30), (172, 42)):
            ellipse(d, x, y, 6, 6)
        d.polygon(P([(128, 50), (136, 62), (128, 74), (120, 62)]), fill=0)
        dd.line(P([(94, 80), (162, 80)]), fill=255, width=3 * SS)
    elif name == "king":
        d.polygon(smooth([(84, 198), (98, 160), (106, 128), (150, 128), (158, 160), (172, 198)], steps=6), fill=255)
        ellipse(d, 128, 128, 48, 10)
        ellipse(d, 128, 100, 30, 30)
        d.rectangle([94 * SS, 64 * SS, 162 * SS, 86 * SS], fill=255)
        d.polygon(smooth([(98, 76), (80, 62), (68, 40), (70, 16), (84, 40), (106, 64)], steps=6), fill=255)
        d.polygon(smooth([(158, 76), (176, 62), (188, 40), (186, 16), (172, 40), (150, 64)], steps=6), fill=255)
        d.polygon(P([(118, 66), (128, 28), (138, 66)]), fill=255)
        d.polygon(P([(128, 70), (134, 76), (128, 82), (122, 76)]), fill=0)
    return mask, detail


def outline_of(mask, width):
    grown = mask.filter(ImageFilter.MaxFilter(width * SS * 2 + 1)) if width else mask
    shrunk = mask.filter(ImageFilter.MinFilter(width * SS * 2 + 1))
    return ImageChops.subtract(grown, shrunk)


def shrink(mask, size):
    # MaxFilter/MinFilter get slow at full size, so outlines are built at 256 and scaled.
    return mask.resize((size, size), Image.LANCZOS)


DETAILED = {"shard": shard, "staunton": staunton, "arcane": arcane}


def layers(style, name):
    """Returns (fill, outline) masks at 256."""
    if style == "classic":
        silhouette = shrink(classic(name), GRID)
        edge = ImageChops.subtract(silhouette.filter(ImageFilter.MaxFilter(7)), silhouette.filter(ImageFilter.MinFilter(5)))
        return silhouette, edge
    if style == "line":
        silhouette = shrink(classic(name), GRID)
        edge = ImageChops.subtract(silhouette.filter(ImageFilter.MaxFilter(9)), silhouette.filter(ImageFilter.MinFilter(9)))
        fill = silhouette.point(lambda v: int(v * 0.35))
        return fill, edge
    silhouette, detail = DETAILED[style](name)
    silhouette, detail = shrink(silhouette, GRID), shrink(detail, GRID)
    edge = ImageChops.subtract(silhouette.filter(ImageFilter.MaxFilter(7)), silhouette.filter(ImageFilter.MinFilter(5)))
    edge = ImageChops.lighter(edge, ImageChops.multiply(detail, silhouette))
    return silhouette, edge


def tint(mask, color, alpha=1.0):
    layer = Image.new("RGBA", mask.size, color + (0,))
    layer.putalpha(mask.point(lambda v: int(v * alpha)))
    return layer


THEMES = {
    "Soulstone": {
        "light_sq": (92, 62, 116), "dark_sq": (42, 22, 58),
        "light_fill": (240, 230, 255), "light_line": (28, 16, 38),
        "dark_fill": (30, 14, 42), "dark_line": (176, 108, 255),
    },
    "Mali": {
        "light_sq": (96, 84, 120), "dark_sq": (44, 38, 60),
        "light_fill": (236, 228, 250), "light_line": (24, 20, 30),
        "dark_fill": (28, 22, 36), "dark_line": (242, 158, 59),
    },
}


def piece_image(style, name, side, theme, size):
    fill, edge = layers(style, name)
    fill, edge = fill.resize((size, size), Image.LANCZOS), edge.resize((size, size), Image.LANCZOS)
    t = THEMES[theme]
    image = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    image.alpha_composite(tint(fill, t[side + "_fill"]))
    # In the line style the outline carries the color, so light pieces get a light outline.
    line = t["light_fill"] if (style == "line" and side == "light") else t[side + "_line"]
    image.alpha_composite(tint(edge, line))
    return image


POSITION = [
    "rnbqkbnr",
    "pppp.ppp",
    "........",
    "....p...",
    "....P...",
    ".....N..",
    "PPPP.PPP",
    "RNBQKB.R",
]
LETTERS = {"k": "king", "q": "queen", "r": "rook", "b": "bishop", "n": "knight", "p": "pawn"}


def board(style, theme, square):
    t = THEMES[theme]
    image = Image.new("RGBA", (square * 8, square * 8))
    draw = ImageDraw.Draw(image)
    for row, line in enumerate(POSITION):
        for col, ch in enumerate(line):
            light = (row + col) % 2 == 0
            draw.rectangle([col * square, row * square, (col + 1) * square - 1, (row + 1) * square - 1],
                           fill=t["light_sq" if light else "dark_sq"] + (255,))
            if ch != ".":
                side = "light" if ch.isupper() else "dark"
                piece = piece_image(style, LETTERS[ch.lower()], side, theme, int(square * 0.92))
                offset = (square - piece.width) // 2
                image.alpha_composite(piece, (col * square + offset, row * square + offset))
    return image


def sheet(out):
    font = ImageFont.truetype("/usr/share/fonts/opentype/inter/Inter-Medium.otf", 20)
    small = ImageFont.truetype("/usr/share/fonts/opentype/inter/Inter-Medium.otf", 14)
    styles = [("classic", "1  Classic"), ("line", "2  Mali Line"), ("shard", "3  Mali Shard")]
    square = 44
    row_h = square * 8 + 150
    width = 24 + square * 8 + 24 + 6 * 70 + 24
    image = Image.new("RGBA", (width, 30 + row_h * len(styles)), (20, 18, 24, 255))
    draw = ImageDraw.Draw(image)
    for i, (style, label) in enumerate(styles):
        y = 20 + i * row_h
        draw.text((24, y), label, fill=(214, 200, 240), font=font)
        image.alpha_composite(board(style, "Soulstone", square), (24, y + 34))
        x0 = 24 + square * 8 + 24
        draw.text((x0, y + 34), "Soulstone, 64 and 32 px", fill=(150, 140, 170), font=small)
        for j, name in enumerate(PIECES):
            for k, side in enumerate(("light", "dark")):
                cell = Image.new("RGBA", (64, 64), THEMES["Soulstone"]["light_sq" if (j + k) % 2 == 0 else "dark_sq"] + (255,))
                cell.alpha_composite(piece_image(style, name, side, "Soulstone", 60), (2, 2))
                image.alpha_composite(cell, (x0 + j * 70, y + 56 + k * 70))
                tiny = Image.new("RGBA", (32, 32), THEMES["Soulstone"]["light_sq" if (j + k) % 2 == 0 else "dark_sq"] + (255,))
                tiny.alpha_composite(piece_image(style, name, side, "Soulstone", 30), (1, 1))
                image.alpha_composite(tiny, (x0 + j * 70 + 16, y + 206 + k * 38))
        draw.text((x0, y + 290), "Mali theme", fill=(150, 140, 170), font=small)
        mini = board(style, "Mali", 22)
        image.alpha_composite(mini.crop((0, 0, 22 * 8, 22 * 2)), (x0, y + 312))
        image.alpha_composite(mini.crop((0, 22 * 6, 22 * 8, 22 * 8)), (x0 + 200, y + 312))
    image.save(out / "chess-pieces-concepts.png")


def export(out):
    for style in ("classic", "line", "shard"):
        for name in PIECES:
            fill, edge = layers(style, name)
            for kind, mask in (("fill", fill), ("line", edge)):
                image = Image.new("RGBA", (64, 64), (255, 255, 255, 0))
                image.putalpha(mask.resize((64, 64), Image.LANCZOS))
                image.save(out / f"chess-{style}-{name}-{kind}.tga")


def export_game(out):
    """In-game layers in the chosen look: a fill, a heavy outline, and a soft glow
    that the game shows around the dark pieces."""
    out.mkdir(parents=True, exist_ok=True)
    for style in ("classic", "shard", "staunton", "arcane"):
        for name in PIECES:
            fill, _ = layers(style, name)
            edge = ImageChops.subtract(fill.filter(ImageFilter.MaxFilter(11)), fill.filter(ImageFilter.MinFilter(5)))
            if style in DETAILED:
                _, detail = DETAILED[style](name)
                edge = ImageChops.lighter(edge, ImageChops.multiply(shrink(detail, GRID), fill))
            halo = fill.filter(ImageFilter.MaxFilter(17)).filter(ImageFilter.GaussianBlur(4))
            glow = ImageChops.subtract(halo, fill).point(lambda v: int(v * 0.6))
            for kind, mask in (("fill", fill), ("line", edge), ("glow", glow)):
                image = Image.new("RGBA", (64, 64), (255, 255, 255, 0))
                image.putalpha(mask.resize((64, 64), Image.LANCZOS))
                image.save(out / f"{style}-{name}-{kind}.tga")


GAME = {
    "light_sq": (87, 105, 150), "dark_sq": (33, 41, 66), "edge": (171, 199, 255),
    "white_fill": (247, 245, 255), "white_line": (20, 13, 28), "black_fill": (14, 6, 20),
}


def game_piece(out, style, name, white, size):
    """A piece as the game draws it, from the exported layers."""
    image = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    def layer(kind):
        return Image.open(out / f"{style}-{name}-{kind}.tga").getchannel("A").resize((size, size), Image.LANCZOS)
    if not white:
        image.alpha_composite(tint(layer("glow"), GAME["edge"], 0.7))
    image.alpha_composite(tint(layer("fill"), GAME["white_fill" if white else "black_fill"]))
    image.alpha_composite(tint(layer("line"), GAME["white_line"] if white else GAME["edge"]))
    return image


def game_sheet(out, styles, path):
    font = ImageFont.truetype("/usr/share/fonts/opentype/inter/Inter-Medium.otf", 20)
    small = ImageFont.truetype("/usr/share/fonts/opentype/inter/Inter-Medium.otf", 14)
    square = 48
    row_h = square * 8 + 70
    x0 = 24 + square * 8 + 30
    width = x0 + 6 * 70 + 24
    image = Image.new("RGBA", (width, 20 + row_h * len(styles)), (20, 18, 24, 255))
    draw = ImageDraw.Draw(image)
    for i, (style, label) in enumerate(styles):
        y = 16 + i * row_h
        draw.text((24, y), label, fill=(214, 200, 240), font=font)
        for row, line in enumerate(POSITION):
            for col, ch in enumerate(line):
                light = (row + col) % 2 == 0
                box = [24 + col * square, y + 34 + row * square, 24 + (col + 1) * square - 1, y + 34 + (row + 1) * square - 1]
                draw.rectangle(box, fill=GAME["light_sq" if light else "dark_sq"] + (255,))
                if ch != ".":
                    piece = game_piece(out, style, LETTERS[ch.lower()], ch.isupper(), square - 4)
                    image.alpha_composite(piece, (box[0] + 2, box[1] + 2))
        draw.text((x0, y + 34), "Each piece, 64 px and at small size (32 px)", fill=(150, 140, 170), font=small)
        for j, name in enumerate(PIECES):
            for k, white in enumerate((True, False)):
                for size, top, step in ((64, 60, 72), (32, 220, 40)):
                    cell = Image.new("RGBA", (size, size), GAME["light_sq" if (j + k) % 2 == 0 else "dark_sq"] + (255,))
                    cell.alpha_composite(game_piece(out, style, name, white, size))
                    offset = 0 if size == 64 else 16
                    image.alpha_composite(cell, (x0 + j * 70 + offset, y + top + k * step))
    image.convert("RGB").save(path)


if __name__ == "__main__":
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "out")
    out.mkdir(parents=True, exist_ok=True)
    sheet(out)
    if "--export" in sys.argv:
        export(out)
    if "--game" in sys.argv:
        export_game(out / "game")
    if "--preview" in sys.argv:
        export_game(out / "game")
        game_sheet(out / "game", [("arcane", "Arcane"), ("staunton", "Staunton"), ("classic", "Classic (for comparison)")],
                   out / "chess-new-sets-preview.png")
