"""The Fantasy set's characters: each one is the piece, rising from a short chess foot.

Humans: holy knight-king, battle mage queen, priest, footsoldier.
Orcs: shaman chieftain, sorceress, bone priest, labourer.
Classic chess tops in character, one big prop each, a touch of glowing magic, and a
height ladder like a standard set: king, queen, bishop, then the rooks and knights,
pawns clearly smallest.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

sys.path.insert(0, str(Path(__file__).resolve().parent))
import turned  # noqa: E402
from figures import (BLUE, BONE, BRONZE, FINISH, FUR, GOLD, IRON, LEATHER, SKIN_H, SKIN_O, STEEL, WHITE, WOOD,  # noqa
                     SHIFT, WOLF, E, Figure, S)
from figures2 import HAIR_H, HAIR_O, RED, STONE, line, oval, poly, rect  # noqa: E402
from shapes import lathe_from  # noqa: E402

CRIMSON = (150, 34, 44)
MAROON = (92, 30, 38)
ROBE_O = (70, 48, 40)
SHADOW = (26, 18, 22)
ARCANE = (176, 128, 255)
FEL = (120, 236, 70)
HOLY = (255, 214, 128)
STORM = (116, 186, 255)
RUNE = (176, 214, 255)
EMBER = (255, 120, 60)


class Piece(Figure):
    """A figure with glowing parts and a cool rim light."""

    def __init__(self):
        super().__init__()
        self.glow = np.zeros((self.mask.shape[0], self.mask.shape[1], 3), np.float32)

    def light(self, draw, color, finish="enamel", strength=20, bright=1.0):
        m = self.add(draw, color, finish, strength=strength)
        sel = m > 0.5
        self.glow = np.where(sel[..., None], np.array(color, np.float32) * bright, self.glow)
        return m

    def foot(self, color, trim):
        # The short chess foot, with a band of the side's trim at its collar.
        self.base(color)
        m, _, _ = lathe_from(list(turned.BASE) + [(396, 92), (392, 0)])
        rows = np.arange(m.shape[0])[:, None]
        band = (m > 0.5) & (rows >= 398) & (rows <= 406)
        self.albedo = np.where(band[..., None], np.array(trim, np.float32), self.albedo)

    def robe(self, profile, color, finish="cloth"):
        # A robe or gown turned like a chess body, so it shades round.
        m, n, _ = lathe_from(list(turned.BASE) + profile)
        rows = np.arange(m.shape[0])[:, None]
        sel = (m > 0.5) & (rows < 396)
        self.n = np.where(sel[..., None], n, self.n)
        self.albedo = np.where(sel[..., None], np.array(color, np.float32), self.albedo)
        s, p = FINISH[finish]
        self.spec = np.where(sel, s, self.spec)
        self.shine = np.where(sel, p, self.shine)
        self.mask = np.maximum(self.mask, np.where(rows < 396, m, 0))

    def render(self, size, rim=None):
        L = turned.L
        H = turned.H
        n = self.n
        diffuse = np.clip((n * L).sum(2), 0, 1)
        spec = np.clip((n * H).sum(2), 0, 1) ** self.shine * self.spec
        cool = np.array([0.82, 0.1, 0.3])
        cool = cool / np.linalg.norm(cool)
        rim_light = np.clip((n * cool).sum(2), 0, 1) ** 3 * (1 - np.clip(n[..., 2], 0, 1)) ** 0.5
        warm = np.array([1.04, 1.0, 0.94])
        col = self.albedo * warm * (0.36 + 0.8 * diffuse[..., None]) + spec[..., None] * 255
        col = col + rim_light[..., None] * np.array([120, 150, 205]) * 0.55
        col = col * (1 - np.clip(self.edges * 1.6, 0, 1)[..., None] * 0.7)
        outer = np.clip(self.mask - gaussian_filter(self.mask, 1.5), 0, 1)
        col = col * (1 - outer[..., None] * 0.6)
        # Glowing parts light themselves and throw a soft halo past the piece.
        lit = self.glow.max(axis=2) > 0
        col = np.where(lit[..., None], col * 0.35 + self.glow * 0.85 + 40, col)
        halo = np.dstack([gaussian_filter(self.glow[..., c], 9) for c in range(3)])
        strength = np.clip(halo.max(axis=2) / 255 * 2.2, 0, 1)
        hue = halo / np.maximum(halo.max(axis=2, keepdims=True), 1e-3) * 255
        alpha = np.maximum(self.mask, strength * 0.85)
        col = np.where((self.mask < 0.5)[..., None], hue, col + hue * strength[..., None] * 0.25)
        out = Image.fromarray(np.dstack([np.clip(col, 0, 255), alpha * 255]).astype(np.uint8), "RGBA")
        return out.resize((size, size), Image.LANCZOS)


def tusks(f, x0, x1, y, h):
    for x in (x0, x1):
        poly(f, [(x, y), (x + 6, y - h), (x + 12, y)], BONE, "bone", strength=12)


# Humans ------------------------------------------------------------------------

def human_king():
    f = Piece()
    f.foot(STEEL, GOLD)
    poly(f, [(150, 392), (362, 392), (348, 236), (164, 236)], CRIMSON, "cloth", texture=0.25, seed=2)
    rect(f, (198, 246, 314, 392), STEEL, "metal", r=34, strength=60)
    poly(f, [(236, 262), (276, 262), (282, 392), (230, 392)], WHITE, "cloth", texture=0.15, strength=15)
    line(f, [(256, 290), (256, 360)], 8, GOLD, "metal", strength=8)
    line(f, [(236, 318), (276, 318)], 8, GOLD, "metal", strength=8)
    for x0, x1 in ((156, 240), (272, 356)):
        oval(f, (x0 - 4, 214, x1 + 4, 274), GOLD, "metal", strength=40)
        oval(f, (x0, 218, x1, 270), STEEL, "metal", strength=55)
    oval(f, (226, 148, 286, 214), SKIN_H, "skin")
    poly(f, [(226, 186), (286, 186), (278, 232), (256, 246), (234, 232)], (222, 214, 200), "cloth", texture=0.3)
    poly(f, [(218, 154), (294, 154), (300, 112), (284, 128), (274, 94), (262, 122), (256, 86), (250, 122), (238, 94),
             (228, 128), (212, 112)], GOLD, "metal", strength=40)
    rect(f, (249, 20, 263, 92), GOLD, "metal", r=3, strength=30)
    rect(f, (234, 36, 278, 50), GOLD, "metal", r=3, strength=30)
    line(f, [(338, 148), (338, 336)], 12, WOOD, "wood", strength=8)
    rect(f, (306, 104, 370, 150), STEEL, "metal", r=8, strength=50)
    rect(f, (312, 112, 364, 142), STEEL, "metal", r=6, strength=30)
    f.light(lambda d, k: d.rectangle([(318 * k, 122 * k), (358 * k, 132 * k)], fill=255), RUNE, strength=8)
    oval(f, (322, 236, 354, 268), STEEL, "metal", strength=40)
    return f


def human_queen():
    f = Piece()
    f.foot(STEEL, GOLD)
    f.robe([(392, 100), (370, 92), (344, 80), (318, 66), (296, 56), (276, 50), (262, 48)], BLUE)
    poly(f, [(246, 262), (266, 262), (282, 392), (230, 392)], WHITE, "cloth", texture=0.15, strength=10)
    line(f, [(220, 330), (292, 330)], 7, GOLD, "metal", strength=8)
    poly(f, [(206, 268), (306, 268), (296, 222), (276, 204), (236, 204), (216, 222)], BLUE, "cloth", texture=0.2)
    poly(f, [(214, 214), (298, 214), (292, 128), (256, 102), (220, 128)], (40, 56, 120), "cloth", texture=0.25,
         seed=11)
    oval(f, (234, 140, 278, 196), SKIN_H, "skin")
    poly(f, [(232, 146), (280, 146), (272, 130), (256, 124), (240, 130)], HAIR_H, "cloth", texture=0.3)
    rect(f, (232, 122, 280, 132), GOLD, "metal", r=4)
    for x, top in ((238, 92), (247, 74), (256, 56), (265, 74), (274, 92)):
        f.light(lambda d, k, x=x, top=top: d.polygon([(x * k - 5 * k, 126 * k), (x * k, top * k),
                                                       (x * k + 5 * k, 126 * k)], fill=255), ARCANE, strength=15)
    line(f, [(176, 112), (176, 392)], 9, (90, 70, 120), "wood", strength=6)
    oval(f, (164, 216, 192, 244), SKIN_H, "skin", strength=20)
    f.light(lambda d, k: d.ellipse([(160 * k, 74 * k), (192 * k, 106 * k)], fill=255), ARCANE, strength=30)
    return f


def human_bishop():
    f = Piece()
    f.foot(STEEL, GOLD)
    f.robe([(392, 84), (366, 74), (336, 64), (304, 56), (276, 52), (258, 50)], WHITE)
    line(f, [(256, 262), (256, 392)], 10, GOLD, "metal", strength=8)
    poly(f, [(214, 264), (298, 264), (290, 218), (270, 204), (242, 204), (222, 218)], WHITE, "cloth", texture=0.2)
    oval(f, (236, 156, 276, 204), SKIN_H, "skin")
    poly(f, [(226, 168), (286, 168), (290, 140), (256, 84), (222, 140)], WHITE, "cloth", strength=45, texture=0.1)
    line(f, [(262, 104), (284, 150)], 7, (60, 60, 80), "cloth", strength=4)
    line(f, [(224, 166), (288, 166)], 8, GOLD, "metal", strength=8)
    oval(f, (226, 262, 286, 286), SKIN_H, "skin", strength=15)
    f.light(lambda d, k: d.ellipse([(240 * k, 214 * k), (272 * k, 246 * k)], fill=255), HOLY, strength=20)
    for a in range(8):
        import math
        x0, y0 = 256 + 22 * math.cos(a * math.pi / 4), 230 + 22 * math.sin(a * math.pi / 4)
        f.light(lambda d, k, x0=x0, y0=y0: d.ellipse([((x0 - 3) * k, (y0 - 3) * k), ((x0 + 3) * k, (y0 + 3) * k)],
                                                     fill=255), HOLY, strength=4)
    return f


def lift(rise):
    from figures import BUST
    BUST["scale"], BUST["from"], BUST["to"] = 1.0, 0, -rise


def settle():
    from figures import BUST
    BUST["scale"], BUST["from"], BUST["to"] = 1.0, 0, 0


PAWN_RISE = 34


def human_pawn():
    f = Piece()
    f.foot(STEEL, GOLD)
    f.robe([(392, 72), (370, 60), (342, 52), (312, 48), (288, 46), (270, 44)], BLUE)
    lift(PAWN_RISE)
    line(f, [(316, 196), (316, 420)], 7, WOOD, "wood", strength=5)
    poly(f, [(308, 200), (316, 168), (324, 200)], STEEL, "metal", strength=14)
    rect(f, (220, 268, 292, 312), STEEL, "metal", r=16, strength=45)
    line(f, [(222, 318), (290, 318)], 7, GOLD, "metal", strength=8)
    oval(f, (240, 236, 272, 274), SKIN_H, "skin")
    oval(f, (230, 220, 282, 250), STEEL, "metal", strength=50)
    oval(f, (216, 240, 296, 254), STEEL, "metal", strength=25)
    oval(f, (172, 280, 230, 338), GOLD, "metal", strength=40)
    oval(f, (178, 286, 224, 332), BLUE, "enamel", strength=35)
    oval(f, (304, 276, 326, 298), SKIN_H, "skin", strength=20)
    settle()
    return f


# Orcs --------------------------------------------------------------------------

def orc_king():
    f = Piece()
    f.foot(BRONZE, IRON)
    poly(f, [(146, 392), (366, 392), (350, 236), (162, 236)], FUR, "fur", texture=0.5, seed=4)
    oval(f, (200, 236, 312, 392), SKIN_O, "skin", strength=50)
    line(f, [(212, 252), (300, 340)], 12, LEATHER, "cloth", strength=8)
    poly(f, [(196, 392), (316, 392), (310, 322), (202, 322)], LEATHER, "cloth", texture=0.35, seed=7, strength=30)
    for x in (214, 238, 262, 286):
        poly(f, [(x, 340), (x + 14, 340), (x + 10, 392), (x + 4, 392)], FUR, "fur", texture=0.5, seed=x)
    rect(f, (198, 314, 314, 332), (60, 40, 30), "cloth", r=6, strength=15)
    oval(f, (240, 308, 272, 338), IRON, "metal", strength=30)
    for i in range(6):
        oval(f, (212 + i * 16, 250 + abs(2.5 - i) * 6, 222 + i * 16, 262 + abs(2.5 - i) * 6), BONE, "bone",
             strength=8)
    for x0, x1 in ((150, 236), (276, 362)):
        oval(f, (x0, 214, x1, 272), FUR, "fur", texture=0.5, seed=8)
        for x in (x0 + 18, x0 + 42, x0 + 66):
            poly(f, [(x - 6, 222), (x, 190), (x + 6, 222)], BONE, "bone", strength=10)
    oval(f, (222, 146, 290, 214), SKIN_O, "skin", strength=50)
    oval(f, (216, 182, 296, 230), SKIN_O, "skin", strength=40)
    tusks(f, 230, 270, 222, 26)
    for x in (238, 266):
        f.light(lambda d, k, x=x: d.ellipse([((x - 5) * k, 176 * k), ((x + 7) * k, 186 * k)], fill=255), STORM,
                strength=4)
    poly(f, [(222, 152), (190, 104), (186, 52), (210, 92), (236, 136)], BONE, "bone", strength=25)
    poly(f, [(290, 152), (322, 104), (326, 52), (302, 92), (276, 136)], BONE, "bone", strength=25)
    oval(f, (218, 128, 294, 166), LEATHER, "cloth", strength=40, texture=0.3)
    for x, c in ((230, RED), (246, (60, 120, 160)), (266, RED), (282, (220, 200, 90))):
        poly(f, [(x - 6, 132), (x, 84), (x + 6, 132)], c, "cloth", strength=12)
    line(f, [(176, 60), (176, 392)], 12, WOOD, "wood", strength=8)
    line(f, [(150, 38), (202, 82)], 10, BONE, "bone", strength=10)
    line(f, [(202, 38), (150, 82)], 10, BONE, "bone", strength=10)
    f.light(lambda d, k: d.ellipse([(162 * k, 46 * k), (190 * k, 74 * k)], fill=255), STORM, strength=25)
    oval(f, (162, 236, 192, 266), SKIN_O, "skin", strength=20)
    return f


def orc_queen():
    f = Piece()
    f.foot(BRONZE, IRON)
    f.robe([(392, 100), (370, 92), (344, 80), (318, 66), (296, 56), (276, 50), (262, 48)], MAROON)
    for i in range(7):
        x = 208 + i * 16
        oval(f, (x - 4, 352, x + 4, 362), BONE, "bone", strength=8)
    poly(f, [(206, 268), (306, 268), (296, 222), (276, 204), (236, 204), (216, 222)], MAROON, "cloth", texture=0.3)
    poly(f, [(212, 216), (300, 216), (294, 130), (256, 104), (218, 130)], (40, 22, 26), "cloth", texture=0.3,
         seed=15)
    poly(f, [(224, 132), (204, 96), (214, 92), (236, 122)], BONE, "bone", strength=15)
    poly(f, [(288, 132), (308, 96), (298, 92), (276, 122)], BONE, "bone", strength=15)
    oval(f, (234, 142, 278, 198), SHADOW, "skin", strength=30)
    oval(f, (238, 156, 274, 198), SKIN_O, "skin", strength=30)
    tusks(f, 244, 258, 194, 10)
    for x in (246, 264):
        f.light(lambda d, k, x=x: d.ellipse([((x - 4) * k, 164 * k), ((x + 4) * k, 172 * k)], fill=255), FEL,
                strength=4)
    for x0 in (226, 278):
        poly(f, [(x0, 150), (x0 + 8, 150), (x0 + 10, 262), (x0 + 2, 262)], HAIR_O, "cloth", texture=0.3)
    for x, top in ((240, 88), (248, 70), (256, 54), (264, 70), (272, 88)):
        f.light(lambda d, k, x=x, top=top: d.polygon([((x - 6) * k, 116 * k), (x * k, top * k),
                                                       ((x + 6) * k, 116 * k)], fill=255), FEL, strength=12)
    oval(f, (316, 212, 346, 244), SKIN_O, "skin", strength=20)
    f.light(lambda d, k: d.polygon([(312 * k, 214 * k), (318 * k, 176 * k), (328 * k, 192 * k), (334 * k, 150 * k),
                                    (342 * k, 186 * k), (350 * k, 170 * k), (352 * k, 214 * k)], fill=255), FEL,
            strength=15)
    return f


def orc_bishop():
    # The bone priest: his hood comes to a bishop's point, with three bones and a thin red slit.
    f = Piece()
    f.foot(BRONZE, IRON)
    robe = (40, 30, 34)
    f.robe([(392, 84), (366, 74), (336, 64), (304, 56), (276, 52), (258, 50)], robe)
    line(f, [(256, 262), (256, 392)], 10, (150, 40, 36), "cloth", strength=8)
    for i in range(5):
        x = 224 + i * 16
        oval(f, (x - 4, 300, x + 4, 312), BONE, "bone", strength=8)
    poly(f, [(214, 264), (298, 264), (290, 218), (270, 204), (242, 204), (222, 218)], robe, "cloth", texture=0.4)
    oval(f, (234, 160, 278, 210), SKIN_O, "skin", strength=45)
    oval(f, (230, 186, 282, 222), SKIN_O, "skin", strength=35)
    for x in (246, 266):
        f.light(lambda d, k, x=x: d.ellipse([((x - 5) * k, 174 * k), ((x + 5) * k, 184 * k)], fill=255), EMBER,
                strength=4)
    tusks(f, 240, 260, 218, 12)
    poly(f, [(222, 176), (290, 176), (292, 136), (256, 70), (220, 136)], (52, 36, 32), "cloth", strength=45,
         texture=0.4, seed=19)
    for x in (234, 256, 278):
        lift = 0 if x == 256 else 14
        poly(f, [(x - 6, 128 + lift // 2), (x, 96 + lift), (x + 6, 128 + lift // 2)], BONE, "bone", strength=12)
    line(f, [(264, 92), (282, 134)], 5, (150, 40, 36), "cloth", strength=4)
    line(f, [(328, 120), (328, 392)], 9, WOOD, "wood", strength=6)
    oval(f, (310, 92, 346, 128), BONE, "bone", strength=30)
    rect(f, (316, 118, 340, 132), BONE, "bone", r=4, strength=15)
    for x in (321, 335):
        f.light(lambda d, k, x=x: d.ellipse([((x - 4) * k, 104 * k), ((x + 4) * k, 112 * k)], fill=255), EMBER,
                strength=4)
    oval(f, (314, 236, 342, 262), SKIN_O, "skin", strength=20)
    return f


def labourer(f):
    lift(PAWN_RISE)
    oval(f, (216, 262, 296, 324), SKIN_O, "skin", strength=45)
    line(f, [(222, 270), (290, 312)], 9, LEATHER, "cloth", strength=6)
    oval(f, (230, 220, 282, 270), SKIN_O, "skin", strength=50)
    tusks(f, 238, 262, 266, 14)
    for x in (246, 266):
        oval(f, (x - 5, 236, x + 5, 244), (40, 20, 10), "skin", strength=4)
    poly(f, [(230, 240), (212, 226), (232, 232)], SKIN_O, "skin", strength=10)
    poly(f, [(282, 240), (300, 226), (280, 232)], SKIN_O, "skin", strength=10)
    oval(f, (246, 196, 266, 224), HAIR_O, "cloth", texture=0.4, seed=13)
    line(f, [(190, 330), (330, 196)], 9, WOOD, "wood", strength=6)
    poly(f, [(300, 196), (330, 180), (364, 196), (336, 204), (330, 216)], IRON, "metal", strength=30)
    oval(f, (296, 214, 320, 238), SKIN_O, "skin", strength=20)
    settle()


def orc_pawn():
    # A ragged dark tunic like the footsoldier's tabard: torn hem, rope belt.
    f = Piece()
    f.foot(BRONZE, IRON)
    tunic = (56, 52, 48)
    f.robe([(392, 72), (370, 60), (342, 52), (312, 48), (288, 46), (270, 44)], tunic)
    for x in range(196, 316, 16):
        poly(f, [(x, 384), (x + 8, 396), (x + 16, 384)], (24, 21, 30), "cloth", strength=2)
    lift(PAWN_RISE)
    rect(f, (220, 318, 292, 330), (150, 126, 84), "cloth", r=5, strength=10, texture=0.4, seed=3)
    line(f, [(270, 330), (276, 356)], 5, (150, 126, 84), "cloth", strength=4)
    settle()
    labourer(f)
    return f




# Rooks and knights: the same towers, steed and wolf, finished like the rest of the cast.


LANTERN = (255, 196, 112)


def human_rook():
    f = Piece()
    f.foot(STEEL, GOLD)
    line(f, [(256, 116), (256, 28)], 5, STEEL, "metal", strength=8)
    poly(f, [(258, 30), (322, 40), (306, 54), (322, 68), (258, 70)], BLUE, "cloth", strength=22, texture=0.2, seed=3)
    line(f, [(262, 34), (262, 66)], 4, GOLD, "metal", strength=6)
    poly(f, [(188, 394), (324, 394), (314, 150), (198, 150)], STONE, "wood", strength=32, texture=0.5, seed=9)
    for y in (196, 246, 296, 346):
        line(f, [(196, y), (316, y)], 3, (150, 146, 138), "wood", strength=3)
    for x0 in (192, 228, 264, 300):
        rect(f, (x0, 110, x0 + 22, 154), STONE, "wood", r=3, texture=0.5, seed=10 + x0)
    rect(f, (190, 150, 322, 166), (164, 158, 148), "wood", r=3, strength=12, texture=0.4, seed=8)
    f.add(lambda d, k: d.chord(E(234, 312, 278, 356, k), 180, 360, fill=255), (78, 52, 32), "wood", strength=8)
    rect(f, (234, 334, 278, 394), (78, 52, 32), "wood", r=1, strength=8)
    for y in (344, 372):
        line(f, [(236, y), (256, y)], 4, IRON, "metal", strength=4)
    rect(f, (244, 200, 268, 250), (40, 34, 34), "wood", r=10, strength=4)
    f.light(lambda d, k: d.rounded_rectangle([248 * k, 206 * k, 264 * k, 246 * k], radius=7 * k, fill=255), LANTERN,
            strength=6)
    return f


def orc_rook():
    f = Piece()
    f.foot(BRONZE, IRON)
    line(f, [(304, 124), (304, 34)], 6, WOOD, "wood", strength=8)
    poly(f, [(306, 38), (354, 46), (342, 66), (356, 86), (306, 82)], (176, 136, 96), "cloth", texture=0.4, seed=11)
    line(f, [(318, 52), (338, 74)], 5, RED, "cloth", strength=4)
    for i in range(5):
        x0 = 196 + i * 24
        poly(f, [(x0, 394), (x0, 150 + (i % 2) * 14), (x0 + 12, 118 + (i % 2) * 14), (x0 + 24, 150 + (i % 2) * 14),
                 (x0 + 24, 394)], WOOD if i % 2 else (112, 78, 46), "wood", strength=30, texture=0.35, seed=12 + i)
    for y in (204, 330):
        line(f, [(190, y), (322, y)], 12, IRON, "metal", strength=12)
        for x in (204, 232, 256, 280, 308):
            oval(f, (x - 3, y - 3, x + 3, y + 3), (170, 170, 176), "metal", strength=4)
    for x, dx in ((190, -32), (322, 32)):
        poly(f, [(x, 194), (x + dx, 184), (x, 214)], BONE, "bone", strength=15)
    oval(f, (236, 240, 276, 284), BONE, "bone", strength=35)
    for x in (248, 264):
        oval(f, (x - 5, 254, x + 5, 266), (30, 22, 20), "skin", strength=4)
    rect(f, (244, 276, 268, 290), BONE, "bone", r=3, strength=10)
    line(f, [(204, 150), (204, 98)], 7, WOOD, "wood", strength=6)
    f.light(lambda d, k: d.polygon([(194 * k, 100 * k), (198 * k, 78 * k), (204 * k, 86 * k), (208 * k, 64 * k),
                                    (214 * k, 82 * k), (216 * k, 100 * k)], fill=255), EMBER, strength=10)
    return f


def charger():
    SHIFT[0] = -40
    f = Piece()
    f.foot(STEEL, GOLD)
    head = f.add(lambda d, k: d.polygon(S(turned.KNIGHT, k), fill=255), (150, 104, 70), "skin", strength=60,
                 texture=0.15)
    f.add(lambda d, k: d.polygon(S([(372, 330), (366, 262), (350, 196), (328, 146), (310, 112), (296, 120),
                                    (316, 156), (336, 204), (350, 262), (354, 330)], k), fill=255), (92, 58, 36),
          "fur", clip=head, texture=0.5, seed=4, strength=20)
    f.add(lambda d, k: d.polygon(S([(372, 250), (380, 330), (376, 392), (262, 392), (248, 300), (262, 250),
                                    (320, 226)], k), fill=255), BLUE, "cloth", clip=head, texture=0.2, strength=30)
    f.add(lambda d, k: d.line(S([(262, 250), (248, 300), (262, 392)], k), fill=255, width=9 * k), GOLD, "metal",
          clip=head, strength=12)
    f.add(lambda d, k: d.polygon(S([(300, 92), (236, 104), (178, 158), (150, 196), (172, 210), (232, 162),
                                    (290, 126)], k), fill=255), STEEL, "metal", clip=head, strength=40)
    f.add(lambda d, k: d.line(S([(180, 214), (240, 196), (300, 236)], k), fill=255, width=6 * k), GOLD, "metal",
          clip=head, strength=8)
    f.add(lambda d, k: d.ellipse(E(224, 144, 250, 166, k), fill=255), (24, 16, 14), "enamel", strength=10)
    f.add(lambda d, k: d.ellipse(E(230, 148, 238, 156, k), fill=255), (240, 236, 230), "enamel", strength=4)
    f.add(lambda d, k: d.ellipse(E(286, 20, 330, 78, k), fill=255), WHITE, "cloth", strength=40, texture=0.3)
    f.add(lambda d, k: d.ellipse(E(298, 8, 344, 62, k), fill=255), BLUE, "cloth", strength=40, texture=0.3)
    SHIFT[0] = 0
    return f


def collar(f, head):
    # An iron collar round the neck just behind the jaw, curved as if it wraps round
    # and higher at the nape: steel studs, short spikes standing up along its top and
    # smaller ones hanging between them underneath.
    band = [(228, 296), (264, 290), (300, 280), (336, 268), (372, 254), (376, 284), (338, 298), (302, 310),
            (266, 320), (232, 326)]
    steel = (170, 170, 178)
    for x, y in ((262, 291), (298, 282), (334, 270), (366, 258)):
        f.add(lambda d, k, x=x, y=y: d.polygon(S([(x - 7, y + 4), (x - 3, y - 17), (x + 7, y + 4)], k), fill=255),
              steel, "metal", strength=15)
    for x, y in ((280, 316), (316, 305), (352, 293)):
        f.add(lambda d, k, x=x, y=y: d.polygon(S([(x - 6, y - 4), (x + 2, y + 14), (x + 6, y - 4)], k), fill=255),
              steel, "metal", strength=15)
    f.add(lambda d, k: d.polygon(S(band, k), fill=255), IRON, "metal", strength=40)
    f.add(lambda d, k: d.line(S([(230, 300), (300, 285), (372, 258)], k), fill=255, width=4 * k), (60, 60, 66),
          "metal", strength=3)
    for x, y in ((250, 306), (282, 299), (314, 289), (346, 277)):
        f.add(lambda d, k, x=x, y=y: d.ellipse(E(x - 7, y - 7, x + 7, y + 7, k), fill=255), (200, 200, 208),
              "metal", strength=25)


def slash(widths):
    (x0, y0), (x1, y1) = (214, 188), (290, 150)
    dx, dy = x1 - x0, y1 - y0
    n = (dx * dx + dy * dy) ** 0.5
    px, py = -dy / n, dx / n
    top, bottom = [], []
    for t, hw in widths:
        x, y = x0 + dx * t, y0 + dy * t
        top.append((x - px * hw, y - py * hw))
        bottom.append((x + px * hw, y + py * hw))
    return top + bottom[::-1]


def wolf_eye(f, head):
    # The eye is a red slash, tapered to a point at each end, with a hotter core.
    shape = [(0, 0), (0.25, 4), (0.6, 6.5), (0.86, 4.5), (1, 0)]
    f.add(lambda d, k: d.polygon(S(slash(shape), k), fill=255), (170, 40, 34), "cloth", clip=head, strength=6)
    core = [(0.18, 0), (0.4, 1.8), (0.62, 2.6), (0.8, 1.6), (0.92, 0)]
    f.add(lambda d, k: d.polygon(S(slash(core), k), fill=255), (255, 150, 80), "enamel", clip=head, strength=3)


def wolf():
    SHIFT[0] = -42
    f = Piece()
    f.foot(BRONZE, IRON)
    head = f.add(lambda d, k: d.polygon(S(WOLF, k), fill=255), FUR, "fur", strength=60, texture=0.4, seed=6)
    f.add(lambda d, k: d.polygon(S([(140, 236), (206, 248), (176, 262), (146, 262)], k), fill=255), (70, 20, 24),
          "skin", strength=10)
    for x in (150, 166, 182):
        f.add(lambda d, k, x=x: d.polygon(S([(x, 234), (x + 10, 234), (x + 5, 250)], k), fill=255), BONE, "bone",
              strength=8)
        f.add(lambda d, k, x=x: d.polygon(S([(x + 2, 266), (x + 12, 266), (x + 7, 252)], k), fill=255), BONE, "bone",
              strength=8)
    f.add(lambda d, k: d.ellipse(E(118, 204, 140, 222, k), fill=255), (30, 26, 26), "enamel", strength=15)
    wolf_eye(f, head)
    collar(f, head)
    SHIFT[0] = 0
    return f
