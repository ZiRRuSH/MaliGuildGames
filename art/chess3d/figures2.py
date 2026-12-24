"""The rest of the human and orc figures, and the whole set on one sheet."""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))
from figures import (BLUE, BONE, BRONZE, E, FUR, GOLD, IRON, LEATHER, S, SKIN_H, SKIN_O, STEEL, WHITE, WOOD,  # noqa
                     Figure, charger, footman, labourer, wolf)

STONE, HAIR_H, HAIR_O, RED = (190, 184, 172), (222, 182, 108), (44, 32, 28), (150, 52, 42)
GLOW = (170, 220, 255)


def poly(f, pts, color, finish, **kw):
    return f.add(lambda d, k: d.polygon(S(pts, k), fill=255), color, finish, **kw)


def oval(f, box, color, finish, **kw):
    return f.add(lambda d, k: d.ellipse(E(*box, k), fill=255), color, finish, **kw)


def rect(f, box, color, finish, r=4, **kw):
    return f.add(lambda d, k: d.rounded_rectangle(E(*box, k), radius=r * k, fill=255), color, finish, **kw)


def line(f, pts, width, color, finish, **kw):
    from figures import BUST
    return f.add(lambda d, k: d.line(S(pts, k), fill=255, width=int(width * k * BUST["scale"])), color, finish, **kw)


def human_king():
    f = Figure()
    f.base(STEEL)
    poly(f, [(196, 172), (316, 172), (342, 392), (170, 392)], BLUE, "cloth", texture=0.25, seed=3)
    poly(f, [(216, 188), (296, 188), (310, 392), (202, 392)], WHITE, "cloth", texture=0.15)
    line(f, [(206, 292), (306, 292)], 10, GOLD, "metal", strength=10)
    poly(f, [(250, 262), (262, 262), (260, 388), (256, 396), (252, 388)], STEEL, "metal", strength=30)
    rect(f, (222, 250, 290, 262), GOLD, "metal", r=4)
    rect(f, (250, 222, 262, 252), LEATHER, "wood", r=3)
    oval(f, (246, 206, 266, 226), GOLD, "metal")
    oval(f, (236, 226, 276, 250), SKIN_H, "skin")
    oval(f, (230, 114, 282, 172), SKIN_H, "skin")
    poly(f, [(232, 150), (280, 150), (272, 194), (256, 206), (240, 194)], (214, 206, 190), "cloth", texture=0.3)
    poly(f, [(226, 118), (286, 118), (290, 84), (276, 100), (268, 66), (256, 92), (244, 66), (236, 100), (222, 84)],
         GOLD, "metal", strength=40)
    oval(f, (250, 100, 262, 112), (190, 40, 50), "enamel", strength=10)
    rect(f, (250, 22, 262, 70), GOLD, "metal", r=3, strength=30)
    rect(f, (236, 34, 276, 46), GOLD, "metal", r=3, strength=30)
    return f


def human_queen():
    f = Figure()
    f.base(STEEL)
    poly(f, [(226, 178), (286, 178), (334, 392), (178, 392)], BLUE, "cloth", texture=0.2, seed=5)
    poly(f, [(244, 196), (268, 196), (276, 392), (236, 392)], WHITE, "cloth", texture=0.15)
    poly(f, [(222, 118), (290, 118), (300, 240), (212, 240)], HAIR_H, "cloth", texture=0.4, seed=7)
    oval(f, (226, 170, 286, 220), BLUE, "cloth")
    line(f, [(282, 196), (316, 150), (330, 112)], 14, SKIN_H, "skin", strength=20)
    oval(f, (308, 62, 352, 106), GLOW, "enamel", strength=50)
    oval(f, (236, 124, 276, 170), SKIN_H, "skin")
    poly(f, [(232, 126), (280, 126), (270, 110), (256, 102), (242, 110)], HAIR_H, "cloth", texture=0.3)
    rect(f, (232, 100, 280, 114), GOLD, "metal", r=4)
    for x in (236, 246, 256, 266, 276):
        top = 70 if x == 256 else 80
        poly(f, [(x - 4, 102), (x, top + 6), (x + 4, 102)], GOLD, "metal", strength=15)
        oval(f, (x - 6, top - 4, x + 6, top + 8), GOLD, "metal", strength=20)
    return f


def human_bishop():
    f = Figure()
    f.base(STEEL)
    line(f, [(194, 90), (194, 392)], 10, WOOD, "wood", strength=15)
    f.add(lambda d, k: d.ellipse(E(172, 50, 216, 94, k), outline=255, width=int(9 * k)), GOLD, "metal", strength=20)
    for a in range(8):
        x, y = 194 + math.cos(a * math.pi / 4) * 30, 72 + math.sin(a * math.pi / 4) * 30
        oval(f, (x - 5, y - 5, x + 5, y + 5), GOLD, "metal", strength=10)
    poly(f, [(222, 170), (290, 170), (312, 392), (200, 392)], WHITE, "cloth", texture=0.2, seed=8)
    poly(f, [(250, 176), (262, 176), (266, 392), (246, 392)], BLUE, "cloth")
    oval(f, (226, 150, 286, 196), WHITE, "cloth", strength=40, texture=0.15)
    oval(f, (238, 132, 274, 176), SKIN_H, "skin")
    poly(f, [(228, 140), (284, 140), (288, 104), (256, 44), (224, 104)], WHITE, "cloth", strength=45, texture=0.1)
    line(f, [(262, 66), (282, 110)], 7, BLUE, "enamel", strength=6)
    line(f, [(228, 134), (284, 134)], 7, GOLD, "metal", strength=8)
    oval(f, (186, 228, 214, 256), SKIN_H, "skin")
    return f


def human_rook():
    f = Figure()
    f.base(STEEL)
    line(f, [(256, 132), (256, 46)], 5, STEEL, "metal", strength=8)
    poly(f, [(258, 48), (304, 60), (258, 80)], BLUE, "cloth", strength=20)
    rect(f, (196, 150, 316, 392), STONE, "wood", r=6, strength=30, texture=0.5, seed=9)
    for x0 in (196, 242, 288):
        rect(f, (x0, 120, x0 + 28, 156), STONE, "wood", r=3, texture=0.5, seed=10)
    line(f, [(196, 160), (316, 160)], 6, (150, 146, 136), "wood", strength=8)
    f.add(lambda d, k: d.chord(E(236, 314, 276, 354, k), 180, 360, fill=255), (70, 46, 30), "wood", strength=8)
    rect(f, (236, 334, 276, 392), (70, 46, 30), "wood", r=1, strength=8)
    rect(f, (250, 214, 262, 250), (40, 34, 34), "wood", r=4, strength=4)
    return f


def orc_rook():
    f = Figure()
    f.base(BRONZE)
    line(f, [(304, 124), (304, 40)], 6, WOOD, "wood", strength=8)
    poly(f, [(306, 44), (350, 52), (340, 70), (352, 88), (306, 86)], (176, 136, 96), "cloth", texture=0.4, seed=11)
    line(f, [(318, 58), (334, 76)], 5, RED, "cloth", strength=4)
    for i in range(5):
        x0 = 196 + i * 24
        poly(f, [(x0, 392), (x0, 150 + (i % 2) * 14), (x0 + 12, 120 + (i % 2) * 14), (x0 + 24, 150 + (i % 2) * 14),
                 (x0 + 24, 392)], WOOD if i % 2 else (112, 78, 46), "wood", strength=30, texture=0.35, seed=12 + i)
    for y in (204, 324):
        line(f, [(190, y), (322, y)], 14, LEATHER, "cloth", strength=10)
    for x, dx in ((190, -30), (322, 30)):
        poly(f, [(x, 196), (x + dx, 188), (x, 212)], (232, 222, 196), "bone", strength=15)
    return f


def orc_bishop():
    f = Figure()
    f.base(BRONZE)
    line(f, [(332, 92), (332, 392)], 10, WOOD, "wood", strength=15)
    poly(f, [(316, 76), (298, 42), (312, 50), (324, 72)], BONE, "bone", strength=15)
    poly(f, [(348, 76), (366, 42), (352, 50), (340, 72)], BONE, "bone", strength=15)
    oval(f, (312, 60, 352, 100), BONE, "bone", strength=40)
    oval(f, (320, 72, 330, 82), (40, 30, 26), "skin", strength=4)
    oval(f, (334, 72, 344, 82), (40, 30, 26), "skin", strength=4)
    poly(f, [(206, 206), (302, 196), (320, 392), (194, 392)], LEATHER, "cloth", texture=0.35, seed=13)
    oval(f, (196, 170, 314, 238), FUR, "fur", texture=0.5, seed=14)
    for i in range(6):
        x = 214 + i * 16
        oval(f, (x - 4, 232, x + 4, 246), BONE, "bone", strength=8)
    oval(f, (226, 124, 286, 186), SKIN_O, "skin", strength=50)
    oval(f, (222, 158, 284, 198), SKIN_O, "skin", strength=40)
    for x in (230, 270):
        poly(f, [(x, 180), (x + 6, 158), (x + 12, 180)], BONE, "bone", strength=12)
    poly(f, [(222, 136), (290, 136), (292, 102), (256, 42), (220, 102)], (176, 136, 96), "cloth", strength=40,
         texture=0.4, seed=19)
    line(f, [(262, 62), (282, 104)], 7, RED, "cloth", strength=6)
    for x, c in ((214, WHITE), (298, WHITE)):
        poly(f, [(x - 6, 130), (x, 96), (x + 6, 130)], c, "cloth", strength=15)
    oval(f, (316, 214, 344, 240), SKIN_O, "skin")
    return f


def orc_queen():
    f = Figure()
    f.base(BRONZE)
    line(f, [(186, 60), (186, 392)], 10, WOOD, "wood", strength=15)
    poly(f, [(186, 66), (136, 74), (148, 100), (132, 128), (186, 124)], RED, "cloth", texture=0.35, seed=15)
    for y in (82, 112):
        oval(f, (154, y - 4, 166, y + 6), BONE, "bone", strength=8)
    poly(f, [(222, 180), (290, 180), (322, 392), (190, 392)], (120, 48, 40), "cloth", texture=0.3, seed=16)
    oval(f, (204, 168, 308, 226), FUR, "fur", texture=0.5, seed=17)
    poly(f, [(230, 130), (240, 130), (236, 250), (226, 250)], HAIR_O, "cloth", texture=0.3)
    poly(f, [(272, 130), (282, 130), (286, 250), (276, 250)], HAIR_O, "cloth", texture=0.3)
    oval(f, (232, 110, 280, 166), SKIN_O, "skin")
    poly(f, [(232, 120), (280, 120), (270, 98), (256, 92), (242, 98)], HAIR_O, "cloth", texture=0.3)
    for x in (242, 262):
        poly(f, [(x, 160), (x + 4, 146), (x + 8, 160)], BONE, "bone", strength=8)
    rect(f, (228, 102, 284, 116), BONE, "bone", r=4)
    for x in (232, 244, 256, 268, 280):
        top = 62 if x == 256 else 74
        poly(f, [(x - 4, 104), (x, top + 6), (x + 4, 104)], BONE, "bone", strength=15)
        oval(f, (x - 6, top - 4, x + 6, top + 8), BONE, "bone", strength=20)
    oval(f, (180, 214, 206, 240), SKIN_O, "skin")
    return f


def orc_king():
    f = Figure()
    f.base(BRONZE)
    line(f, [(344, 100), (344, 392)], 11, WOOD, "wood", strength=15)
    poly(f, [(344, 92), (304, 72), (296, 112), (304, 152), (344, 132)], IRON, "metal", strength=40)
    poly(f, [(344, 92), (384, 72), (392, 112), (384, 152), (344, 132)], IRON, "metal", strength=40)
    poly(f, [(196, 200), (316, 200), (330, 392), (182, 392)], IRON, "metal", strength=35, texture=0.2, seed=18)
    for y in (260, 330):
        line(f, [(188, y), (324, y)], 12, LEATHER, "cloth", strength=10)
    oval(f, (226, 122, 286, 188), SKIN_O, "skin", strength=50)
    oval(f, (220, 160, 292, 206), SKIN_O, "skin", strength=40)
    for x in (228, 270):
        poly(f, [(x, 196), (x + 8, 166), (x + 16, 196)], BONE, "bone", strength=12)
    poly(f, [(226, 124), (196, 82), (192, 36), (214, 72), (238, 108)], BONE, "bone", strength=25)
    poly(f, [(286, 124), (316, 82), (320, 36), (298, 72), (274, 108)], BONE, "bone", strength=25)
    oval(f, (220, 100, 292, 154), IRON, "metal", strength=45)
    rect(f, (250, 26, 262, 104), IRON, "metal", r=3, strength=30)
    rect(f, (234, 42, 278, 54), IRON, "metal", r=3, strength=30)
    oval(f, (170, 178, 244, 238), IRON, "metal", strength=50)
    oval(f, (268, 178, 342, 238), IRON, "metal", strength=50)
    for x in (190, 214, 290, 314):
        poly(f, [(x - 6, 186), (x, 160), (x + 6, 186)], BONE, "bone", strength=10)
    oval(f, (330, 214, 358, 242), SKIN_O, "skin")
    return f


if __name__ == "__main__":
    font = ImageFont.truetype(str(Path(__file__).resolve().parents[2] / "media/fonts/Poppins-Bold.ttf"), 22)
    small = ImageFont.truetype(str(Path(__file__).resolve().parents[2] / "media/fonts/Poppins-Bold.ttf"), 14)
    human = [("King", human_king()), ("Queen", human_queen()), ("Rook", human_rook()), ("Bishop", human_bishop()),
             ("Knight", charger()), ("Pawn", footman())]
    orc = [("Chieftain", orc_king()), ("Matriarch", orc_queen()), ("War tower", orc_rook()),
           ("Shaman", orc_bishop()), ("War wolf", wolf()), ("Labourer", labourer())]
    cell = 190
    W = 40 + 6 * (cell + 10)
    sheet = Image.new("RGBA", (W, 2 * (cell + 60) + 260), (24, 21, 30, 255))
    d = ImageDraw.Draw(sheet)
    for row, (title, figs) in enumerate((("Humans", human), ("Orcs", orc))):
        y = 20 + row * (cell + 60)
        for i, (label, fig) in enumerate(figs):
            x = 20 + i * (cell + 10)
            d.rectangle([x, y, x + cell, y + cell], fill=(70, 62, 78) if (i + row) % 2 else (54, 48, 62))
            sheet.alpha_composite(fig.render(cell - 6), (x + 3, y + 3))
            d.text((x + cell / 2, y + cell + 18), label, font=small, fill=(220, 210, 200), anchor="mm")
    y = 2 * (cell + 60) + 30
    d.text((20, y), "At about in-game size, on a board:", font=small, fill=(150, 146, 160), anchor="lm")
    sq = 64
    order = [0, 1, 2, 3, 4, 5]
    for row, figs in enumerate((orc, human)):
        for i in order:
            x, yy = 20 + i * sq, y + 20 + row * sq
            d.rectangle([x, yy, x + sq, yy + sq], fill=(214, 186, 140) if (i + row) % 2 == 0 else (110, 72, 44))
            sheet.alpha_composite(figs[i][1].render(sq + 6), (x - 3, yy - 6))
    sheet.convert("RGB").save(sys.argv[1] if len(sys.argv) > 1 else "out/figures-all.png")
