"""The Fantasy set as painted miniatures: humans against orcs, each figure built from solid
parts in its own paint by mini3d.c, on a chess foot of its own. The knights stay today's
drawings (cast.py), seated on the same foot.

World units match the 512 drawing canvas: x across (0 in the middle), y up from the ground,
z toward the viewer.
"""
import math
import subprocess
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

import cast
from rawimg import edged, shrink, to_image

S = 1024
ROOM = 0.965
RENDERER = None
RAW = None

FOOT = [(150, 0), (152, 10), (146, 20), (134, 26), (138, 32), (132, 40), (116, 48), (104, 56), (108, 64), (96, 72),
        (92, 76), (86, 80)]
FOOT_W, FOOT_H = 0.8, 0.75
TOP = 76 * FOOT_H

STEEL, GOLD = (178, 186, 198), (226, 178, 72)
BRONZE, IRON = (158, 96, 50), (98, 98, 104)
SKIN_H, SKIN_O = (232, 192, 160), (116, 150, 72)
BONE, WOOD, LEATHER = (232, 222, 196), (128, 90, 54), (112, 76, 46)
BLUE, WHITE, CRIMSON = (58, 92, 176), (236, 232, 224), (150, 34, 44)
ARCANE, FEL, HOLY = (178, 104, 255), (120, 236, 70), (255, 214, 128)
STORM, RUNE, EMBER, LANTERN = (116, 186, 255), (176, 214, 255), (255, 120, 60), (255, 196, 112)


class Scene:
    def __init__(self):
        self.lines, self.ids = [], {}
        self.scale = 1.0

    def grow(self, shape, args):
        """Everything above the foot drawn bigger by the scene's scale, standing on the foot."""
        k = self.scale
        if k == 1:
            return args
        a = list(args)
        y = lambda v: TOP + (v - TOP) * k
        if shape in ("sphere", "ellipsoid", "cone", "box", "torus"):
            n = {"sphere": 4, "ellipsoid": 6, "cone": 8, "box": 7, "torus": 5}[shape]
            for i in range(n):
                a[i] *= k
            ys = {"sphere": [1], "ellipsoid": [1], "cone": [1, 5], "box": [1], "torus": [1]}[shape]
            for i in ys:
                a[i] = y(args[i])
        else:
            a[0], a[1], a[2] = a[0] * k, a[1] * k, a[2] * k
            a[4], a[5] = y(a[4]), y(a[5])
            for i in range(7, len(a), 2):
                a[i], a[i + 1] = a[i] * k, y(a[i + 1])
        return a

    def mat(self, name, kind, rgb, gloss=1.0):
        self.ids[name] = len(self.ids)
        self.lines.append(f"mat {self.ids[name]} {kind} {rgb[0]} {rgb[1]} {rgb[2]} {gloss}")

    def part(self, op, shape, mat, k, *args):
        args = self.grow(shape, args)
        self.lines.append(f"{op} {shape} {self.ids[mat] if mat else 0} {k} " + " ".join(f"{v:.2f}" for v in args))

    def add(self, shape, mat, k, *args):
        self.part("add", shape, mat, k, *args)

    def sub(self, shape, k, *args):
        self.part("sub", shape, None, k, *args)

    def paint(self, shape, mat, over, *args):
        self.part("paint", shape, mat, self.ids[over] + 1, *args)

    def light(self, pos, rgb, power, radius):
        k = self.scale
        pos = (pos[0] * k, TOP + (pos[1] - TOP) * k, pos[2] * k)
        self.lines.append("light " + " ".join(f"{v:.2f}" for v in (*pos, *rgb, power, radius * k)))

    def lathe(self, mat, k, points, folds=(0, 0, 0, 0), x=0, z=0, zscale=1):
        flat = [v for pt in points for v in pt]
        self.add("lathe", mat, k, x, z, *folds, zscale, *flat)

    def write(self, path):
        Path(path).write_text("\n".join(self.lines) + "\n")


# Shared parts -----------------------------------------------------------------

def foot(s, people):
    human = people == "human"
    scale, s.scale = s.scale, 1.0
    s.mat("foot", "metal", STEEL if human else BRONZE, 0.6 if human else 0.5)
    s.mat("band", "metal", GOLD if human else IRON, 0.55 if human else 0.45)
    s.lathe("foot", 0, [(r * FOOT_W, y * FOOT_H) for r, y in FOOT])
    s.add("torus", "band", 0, 0, 72 * FOOT_H, 0, 99 * FOOT_W, 3.6 * FOOT_H, 0, 1)
    s.scale = scale


def rest(x, z):
    """How high a staff stands when its foot is at (x, z): on the chess foot's step there."""
    reach = math.hypot(x, z)
    for r, y in reversed(FOOT):
        if r * FOOT_W >= reach:
            return y * FOOT_H
    return 0


def radius_at(profile, y):
    for (r0, y0), (r1, y1) in zip(profile, profile[1:]):
        if y0 <= y <= y1:
            return r0 + (r1 - r0) * (y - y0) / (y1 - y0)
    return profile[0][0]


GOWN = [(82, TOP), (78, 100), (71, 126), (63, 152), (57, 176), (51, 196), (48, 212), (47, 226), (44, 240),
        (34, 252), (18, 260)]
NARROW = [(80, TOP), (76, 90), (68, 130), (58, 170), (52, 200), (48, 214), (46, 228), (42, 240), (32, 250),
          (16, 258)]


def hood(s, mat, skin, hair, peak=356, open_y=294):
    s.add("ellipsoid", mat, 7, 0, 300, -4, 30, 45, 30)
    s.add("cone", mat, 10, 0, 326, -8, 19, 0, peak, -15, 2.5)
    s.add("cone", mat, 9, 0, 284, -6, 32, 0, 256, -3, 44)
    s.sub("ellipsoid", 3, 0, open_y, 28, 21, 36, 28)
    s.add("ellipsoid", hair, 3, 0, 302, 3, 22, 26, 16)
    s.add("cone", skin, 2, 0, 268, 2, 8, 0, 290, 6, 9)


def sleeve(s, mat, skin, shoulder, wrist, hand, r=(12, 16)):
    s.add("cone", mat, 6, *shoulder, r[0], *wrist, r[1])
    s.add("ellipsoid", skin, 3, *hand, 7.5, 8.5, 7.5)


def flames(s, mat, base_y, z0, heights, spread=8, lean=1.45, r=(4.6, 0.8)):
    n = len(heights)
    for i, h in enumerate(heights):
        x = (i - (n - 1) / 2) * spread
        z = z0 + math.sqrt(max(21 ** 2 - x * x, 0)) * 0.9
        bend = 3.5 if i % 2 else -3.5
        mid = (x * (1 + (lean - 1) * 0.5) + bend, base_y + h * 0.55, z + 1)
        s.add("cone", mat, 2.5, x, base_y, z, r[0], *mid, r[0] * 0.55)
        s.add("cone", mat, 2.0, *mid, r[0] * 0.55, x * lean - bend * 0.6, base_y + h, z + 2, r[1])


def flame(s, mat, x, y, z, h, r):
    s.add("cone", mat, 3, x, y, z, r, x + h * 0.05, y + h, z - 2, r * 0.1)
    s.add("cone", mat, 2, x - r * 0.7, y + 2, z + 1, r * 0.58, x - r * 1.2, y + h * 0.6, z + 3, r * 0.07)
    s.add("cone", mat, 2, x + r * 0.7, y + 2, z - 1, r * 0.58, x + r * 1.4, y + h * 0.52, z - 3, r * 0.07)


def human_face(s, skin, eye, y=300, z=11, size=1.0):
    s.add("ellipsoid", skin, 0, 0, y, z, 19 * size, 25 * size, 17 * size)
    s.add("ellipsoid", skin, 2, 0, y - 3 * size, z + 16 * size, 3 * size, 5 * size, 4 * size)
    for x in (-7, 7):
        s.add("sphere", eye, 0, x * size, y + 5 * size, z + 14.2 * size, 2.6 * size)


def orc_face(s, skin, eye, bone, y=299, z=11, size=1.0, tusk=12):
    s.add("ellipsoid", skin, 0, 0, y, z, 19 * size, 23 * size, 17 * size)
    s.add("ellipsoid", skin, 6, 0, y - 13 * size, z + 4 * size, 17 * size, 11 * size, 15 * size)
    s.add("ellipsoid", skin, 3, 0, y + 8 * size, z + 12 * size, 15 * size, 4 * size, 6 * size)
    s.add("ellipsoid", skin, 2, 0, y - 3 * size, z + 17 * size, 5 * size, 4 * size, 4 * size)
    for x in (-7, 7):
        s.add("sphere", eye, 0, x * size, y + 3 * size, z + 14.4 * size, 2.5 * size)
        s.add("cone", bone, 1, x * size, y - 16 * size, z + 18 * size, 2.3 * size, x * 1.2 * size,
              y - 16 * size + tusk * size, z + 20 * size, 0.6 * size)


# Humans -------------------------------------------------------------------------

def human_king():
    s = Scene()
    s.mat("steel", "metal", STEEL, 0.6)
    s.mat("gold", "metal", GOLD, 0.55)
    s.mat("crimson", "cloth", CRIMSON)
    s.mat("white", "cloth", WHITE)
    s.mat("skin", "skin", SKIN_H)
    s.mat("beard", "hair", (226, 220, 206))
    s.mat("eye", "enamel", (34, 40, 70), 1.4)
    s.mat("velvet", "cloth", (120, 24, 40))
    s.mat("wood", "wood", WOOD)
    s.mat("ruby", "enamel", (190, 30, 40), 1.4)
    s.mat("sapphire", "enamel", (40, 70, 190), 1.4)
    s.mat("rune", "glow", RUNE)
    s.mat("head", "metal", (132, 138, 150), 0.5)
    s.scale = 1.08
    # The cape behind him, open at the front.
    s.lathe("crimson", 0, [(92, TOP), (86, 100), (76, 150), (68, 200), (64, 232), (58, 248), (36, 258)],
            folds=(4, 10, 240, TOP))
    s.sub("box", 0, 0, 150, 120, 140, 160, 100, 0, 0, 0)
    foot(s, "human")
    # Armour from the knees up, a white tabard with a gold cross over it.
    s.lathe("steel", 3, [(72, TOP), (66, 80), (60, 110), (56, 140), (54, 170), (56, 200), (56, 220), (50, 236),
                         (36, 250), (16, 258)], folds=(3, 12, 150, TOP), zscale=1.15)
    s.paint("cone", "white", "steel", 0, 50, 75, 26, 0, 236, 52, 15)
    s.paint("box", "gold", "white", 0, 146, 60, 3.6, 36, 40, 0, 0, 0)
    s.paint("box", "gold", "white", 0, 160, 60, 16, 3.6, 40, 0, 0, 0)
    s.add("torus", "gold", 0, 0, 104, 0, 59, 2.4, 0, 1.15)
    for x in (-50, 50):
        s.add("ellipsoid", "steel", 4, x, 236, 0, 28, 20, 28)
        s.add("torus", "gold", 0, x, 226, 0, 26, 2.4, 0, 1)
    s.add("cone", "steel", 6, 50, 226, 6, 13, 78, 214, 24, 10)
    s.add("ellipsoid", "steel", 3, 82, 220, 30, 10, 11, 10)
    s.add("cone", "steel", 6, -50, 226, 6, 13, -60, 176, 18, 10)
    s.add("ellipsoid", "steel", 3, -61, 166, 20, 9.5, 10.5, 9.5)
    s.add("cone", "steel", 4, 0, 248, 0, 22, 0, 262, 4, 16)
    # Head: white hair and a full beard.
    s.add("ellipsoid", "beard", 2, 0, 290, 2, 23, 26, 20)
    human_face(s, "skin", "eye", y=288, z=12, size=0.95)
    s.add("ellipsoid", "beard", 3, 0, 268, 18, 21, 18, 14)
    s.add("cone", "beard", 4, 0, 262, 22, 14, 0, 238, 26, 2.5)
    s.add("ellipsoid", "beard", 2, 0, 278, 28, 10, 3, 3.5)
    # Crown: a gold band with points over a velvet cap, an orb and a cross.
    s.lathe("gold", 0, [(23, 304), (25, 316), (24, 322)], z=2)
    s.add("ellipsoid", "velvet", 2, 0, 324, 2, 20, 14, 20)
    for i in range(8):
        a = i * math.pi / 4 + math.pi / 8
        x, z = 23 * math.sin(a), 2 + 23 * math.cos(a)
        s.add("cone", "gold", 1, x, 318, z, 4, x * 1.1, 334 if i % 2 else 342, z * 1.05, 1)
    s.add("sphere", "ruby", 0, 0, 312, 26.5, 3.2)
    for x in (-15, 15):
        s.add("sphere", "sapphire", 0, x, 312, 20, 2.6)
    s.add("sphere", "gold", 0, 0, 341, 2, 6)
    s.add("box", "gold", 1, 0, 360, 2, 3.4, 15, 3.4, 1.2, 0, 0)
    s.add("box", "gold", 1, 0, 364, 2, 10, 3.4, 3.4, 1.2, 0, 0)
    # The warhammer, its head cut with a glowing rune.
    s.add("cone", "wood", 0, 82, 140, 34, 3.8, 82, 330, 34, 3.8)
    s.add("sphere", "steel", 0, 82, 138, 34, 5)
    s.add("box", "head", 2, 82, 346, 34, 28, 19, 13, 4, 0, 0.45)
    s.add("box", "rune", 0, 82 + 13 * math.sin(0.45), 346, 34 + 13 * math.cos(0.45) - 0.6, 14, 3.5, 1.2, 1, 0, 0.45)
    s.light((88, 346, 56), RUNE, 0.5, 24)
    return s


def human_queen():
    s = Scene()
    s.mat("gold", "metal", GOLD, 0.55)
    s.mat("blue", "cloth", BLUE)
    s.mat("hood", "cloth", (40, 56, 120))
    s.mat("white", "cloth", WHITE)
    s.mat("skin", "skin", SKIN_H)
    s.mat("hair", "hair", (222, 182, 108))
    s.mat("eye", "enamel", (34, 40, 70), 1.4)
    s.mat("lip", "skin", (176, 92, 92))
    s.mat("staff", "wood", (96, 74, 128))
    s.mat("arcane", "glow", ARCANE)
    foot(s, "human")
    s.lathe("blue", 4, GOWN, folds=(5, 9, 232, TOP), zscale=1.12)
    s.add("torus", "gold", 0, 0, TOP + 4, 0, radius_at(GOWN, TOP + 4) - 1, 3.2, 0, 1.12)
    s.add("ellipsoid", "blue", 10, 0, 246, -2, 52, 20, 40)
    hood(s, "hood", "skin", "hair")
    s.paint("cone", "white", "blue", 0, TOP - 6, GOWN[0][0] / 1.12 + 10, 30, 0, 216, 48, 10)
    s.add("torus", "gold", 0, 0, 220, 0, 47.5, 3.0, 0, 1.12)
    s.add("ellipsoid", "gold", 1.5, 0, 220, 45, 5, 4.5, 3)
    human_face(s, "skin", "eye")
    s.paint("ellipsoid", "lip", "skin", 0, 287, 26, 5, 1.6, 4)
    for side in (-1, 1):
        s.add("cone", "hair", 2, side * 16, 312, 20, 5, side * 20, 268, 26, 3.5)
    s.add("torus", "gold", 0, 0, 323, -3, 20, 2.3, -0.22, 1.05)
    s.add("sphere", "arcane", 0, 0, 323, 17.5, 3.4)
    flames(s, "arcane", 327, 2, (24, 36, 46, 36, 24))
    sx, sz = -82 * (0.55 + 0.45 * FOOT_W), 60 * (0.55 + 0.45 * FOOT_W)
    s.add("cone", "staff", 0, sx, rest(sx, sz), sz, 4.4, sx, 346, sz, 3.4)
    s.add("torus", "gold", 0, sx, 346, sz, 8, 2.2, 0, 1)
    for a in (0, 2.1, 4.2):
        s.add("cone", "gold", 1, sx, 346, sz, 2, sx + 11 * math.cos(a), 360, sz + 11 * math.sin(a), 1.2)
    s.add("sphere", "arcane", 0, sx, 360, sz, 11.5)
    sleeve(s, "blue", "skin", (-42, 252, 4), (sx + 12, 238, sz - 16), (sx + 2, 240, sz - 3))
    s.add("torus", "gold", 0, sx + 12, 238, sz - 16, 14, 2, 1.0, 1)
    sleeve(s, "blue", "skin", (42, 252, 4), (58, 200, 20), (60, 190, 24))
    s.light((sx, 360, sz), ARCANE, 1.5, 46)
    s.light((0, 352, 30), ARCANE, 0.9, 34)
    return s


def human_bishop():
    s = Scene()
    s.mat("gold", "metal", GOLD, 0.55)
    s.mat("white", "cloth", WHITE)
    s.mat("skin", "skin", SKIN_H)
    s.mat("hair", "hair", (130, 96, 64))
    s.mat("eye", "enamel", (34, 40, 70), 1.4)
    s.mat("slit", "cloth", (60, 60, 80))
    s.mat("holy", "glow", HOLY)
    foot(s, "human")
    s.lathe("white", 4, NARROW, folds=(4, 9, 220, TOP), zscale=1.12)
    s.add("torus", "gold", 0, 0, TOP + 4, 0, radius_at(NARROW, TOP + 4) - 1, 3.0, 0, 1.12)
    s.paint("box", "gold", "white", 0, 140, 60, 4.2, 84, 40, 0, 0, 0)
    s.add("ellipsoid", "white", 10, 0, 240, -2, 48, 18, 36)
    s.add("cone", "skin", 2, 0, 252, 2, 8, 0, 274, 6, 9)
    s.add("ellipsoid", "hair", 2, 0, 288, 1, 20, 23, 17)
    human_face(s, "skin", "eye", y=282, z=10, size=0.92)
    # The mitre: tall, flat front to back, a gold band at its foot and the bishop's cut.
    s.lathe("white", 0, [(21, 298), (24, 316), (23, 334), (18, 350), (9, 362), (2, 368)], zscale=1.6)
    s.add("torus", "gold", 0, 0, 301, 0, 22, 2.6, 0, 1.6)
    s.paint("box", "slit", "white", 15, 334, 0, 2.2, 20, 40, 0, 0.446, 0)
    # Cupped hands holding a light, with motes circling it.
    for side in (-1, 1):
        sleeve(s, "white", "skin", (side * 40, 244, 4), (side * 14, 200, 38), (side * 7, 196, 44), r=(12, 15))
    s.add("sphere", "holy", 0, 0, 214, 50, 11)
    for i in range(8):
        a = i * math.pi / 4
        s.add("sphere", "holy", 0, 20 * math.cos(a), 214 + 20 * math.sin(a), 50, 2.2)
    s.light((0, 214, 54), HOLY, 1.5, 46)
    return s


def human_rook():
    s = Scene()
    s.mat("steel", "metal", STEEL, 0.6)
    s.mat("gold", "metal", GOLD, 0.55)
    s.mat("stone", "stone", (190, 184, 172))
    s.mat("ledge", "stone", (164, 158, 148))
    s.mat("door", "wood", (78, 52, 32))
    s.mat("iron", "metal", IRON, 0.45)
    s.mat("lantern", "glow", LANTERN)
    s.mat("blue", "cloth", BLUE)
    foot(s, "human")
    s.lathe("stone", 0, [(64, TOP), (63, 100), (61, 160), (59, 230), (58, 284), (65, 290), (66, 304), (62, 306),
                         (62, 340)])
    for i in range(4):
        s.sub("box", 0, 0, 331, 0, 90, 11, 7.5, 0, 0, i * math.pi / 4)
    s.sub("lathe", 0, 0, 0, 0, 0, 0, 0, 1, 48, 318, 48, 360)
    s.paint("lathe", "ledge", "stone", 0, 0, 0, 0, 0, 0, 1, 80, 286, 80, 306)
    # An arched door with iron hinges, and a lit window above it.
    s.add("box", "door", 2, 0, 92, 60, 19, 35, 5, 2, 0, 0)
    s.add("ellipsoid", "door", 2, 0, 127, 60, 19, 19, 5)
    for y in (80, 112):
        s.add("box", "iron", 0, -9, y, 65, 10, 2, 1.2, 0.8, 0, 0)
    s.add("sphere", "iron", 0, 10, 95, 65.5, 2)
    s.sub("box", 2, 0, 232, 60, 12, 21, 10, 6, 0, 0)
    s.add("box", "lantern", 0, 0, 232, 51, 9, 17, 2, 5, 0, 0)
    s.add("box", "ledge", 1, 0, 209, 60, 15, 3, 4, 1, 0, 0)
    s.light((0, 232, 66), LANTERN, 1.2, 36)
    # The banner on its pole.
    s.add("cone", "steel", 0, 0, 316, 0, 2.6, 0, 366, 0, 2.0)
    s.add("sphere", "gold", 0, 0, 368, 0, 3.2)
    s.add("box", "blue", 0.5, 21, 353, 0, 19, 10, 1.6, 1, 0, 0)
    s.sub("box", 0, 40, 353, 0, 6, 6, 4, 0, 0.785, 0)
    s.paint("box", "gold", "blue", 7, 353, 0, 2.2, 11, 4, 0, 0, 0)
    return s


def human_pawn():
    s = Scene()
    s.mat("steel", "metal", STEEL, 0.6)
    s.mat("gold", "metal", GOLD, 0.55)
    s.mat("blue", "cloth", BLUE)
    s.mat("skin", "skin", SKIN_H)
    s.mat("eye", "enamel", (34, 40, 70), 1.4)
    s.mat("wood", "wood", WOOD)
    s.mat("shield", "enamel", BLUE, 1.0)
    foot(s, "human")
    skirt = [(66, TOP), (60, 90), (52, 130), (46, 160), (42, 172), (30, 180)]
    s.lathe("blue", 3, skirt, folds=(3, 10, 170, TOP), zscale=1.1)
    s.add("torus", "gold", 0, 0, TOP + 4, 0, radius_at(skirt, TOP + 4) - 1, 2.5, 0, 1.1)
    s.add("ellipsoid", "steel", 4, 0, 192, 2, 33, 26, 26)
    s.add("torus", "gold", 0, 0, 172, 0, 41, 2.4, 0, 1.1)
    for x in (-30, 30):
        s.add("sphere", "steel", 3, x, 206, 0, 12)
    s.add("cone", "skin", 2, 0, 210, 2, 8, 0, 222, 4, 8)
    human_face(s, "skin", "eye", y=230, z=8, size=0.78)
    s.add("ellipsoid", "steel", 1, 0, 245, 4, 17, 12, 16)
    s.add("ellipsoid", "steel", 1, 0, 242, 4, 26, 2.4, 24)
    s.add("torus", "steel", 0, 0, 242, 4, 25, 1.8, 0, 1.04)
    # Round shield on the left arm.
    s.add("cone", "steel", 3, -30, 202, 4, 9, -40, 176, 20, 8)
    s.add("ellipsoid", "shield", 0, -44, 172, 28, 22, 22, 4.5)
    s.add("torus", "gold", 0, -44, 172, 28, 22, 2.4, math.pi / 2, 1)
    s.add("sphere", "gold", 0, -44, 172, 32, 5)
    # Spear in the right hand, its butt on the foot.
    s.add("cone", "blue", 3, 30, 202, 4, 9, 44, 190, 22, 8)
    s.add("ellipsoid", "skin", 2, 48, 194, 28, 6.5, 7, 6.5)
    s.add("cone", "wood", 0, 48, rest(48, 30), 30, 2.4, 48, 278, 30, 2.2)
    s.add("torus", "gold", 0, 48, 277, 30, 3, 1.5, 0, 1)
    s.add("ellipsoid", "steel", 1, 48, 286, 30, 4.5, 10, 1.6)
    s.add("cone", "steel", 1, 48, 292, 30, 3, 48, 302, 30, 0.4)
    return s


# Orcs ---------------------------------------------------------------------------

def orc_king():
    s = Scene()
    s.mat("iron", "metal", IRON, 0.45)
    s.mat("fur", "fur", (132, 120, 108))
    s.mat("skin", "skin", SKIN_O)
    s.mat("leather", "cloth", LEATHER)
    s.mat("belt", "cloth", (60, 40, 30))
    s.mat("bone", "enamel", BONE, 0.9)
    s.mat("storm", "glow", STORM)
    s.mat("wood", "wood", WOOD)
    s.mat("red", "enamel", (150, 52, 42), 0.8)
    s.mat("teal", "enamel", (60, 120, 160), 0.8)
    s.mat("yellow", "enamel", (220, 200, 90), 0.8)
    s.scale = 1.05
    # Fur cloak behind him, open at the front.
    s.lathe("fur", 0, [(94, TOP), (88, 100), (80, 150), (72, 200), (66, 232), (56, 248), (30, 256)],
            folds=(5, 11, 240, TOP))
    s.sub("box", 0, 0, 150, 114, 140, 160, 100, 0, 0, 0)
    foot(s, "orc")
    kilt = [(72, TOP), (66, 90), (58, 130), (54, 150), (40, 156)]
    s.lathe("leather", 3, kilt, folds=(6, 10, 150, TOP), zscale=1.1)
    s.add("ellipsoid", "skin", 6, 0, 196, 6, 50, 46, 36)
    s.add("ellipsoid", "skin", 8, 0, 176, 18, 38, 26, 26)
    for x in (-20, 20):
        s.add("ellipsoid", "skin", 6, x, 214, 30, 20, 13, 11)
    s.paint("box", "leather", "skin", 0, 196, 30, 62, 5, 30, 0, -0.75, 0)
    s.add("torus", "belt", 0, 0, 152, 4, 52, 5, 0, 1.1)
    s.add("ellipsoid", "iron", 1, 0, 152, 52, 12, 12, 4)
    s.add("sphere", "iron", 0, 0, 152, 55, 4)
    for i in range(6):
        x = -25 + i * 10
        y = 238 - (2.5 - abs(i - 2.5)) * 6
        z = 6 + 36 * math.sqrt(max(1 - (x / 50) ** 2 - ((y - 196) / 46) ** 2, 0.05))
        s.add("cone", "bone", 0, x, y, z + 1, 3, x, y - 9, z + 3, 0.6)
    for side in (-1, 1):
        s.add("ellipsoid", "fur", 4, side * 58, 238, 0, 32, 20, 30)
        for dx in (-16, 0, 16):
            s.add("cone", "bone", 1, side * (58 + dx), 252, 6, 4, side * (58 + dx * 1.4), 280, 6, 0.6)
    s.add("cone", "skin", 6, -58, 226, 8, 15, -74, 212, 26, 12)
    s.add("ellipsoid", "skin", 3, -80, 218, 34, 10.5, 11, 10.5)
    s.add("cone", "skin", 6, 58, 226, 8, 15, 72, 168, 22, 12)
    s.add("ellipsoid", "skin", 3, 74, 158, 24, 10, 10.5, 10)
    s.add("torus", "leather", 0, 72, 176, 21, 12.5, 2.6, 0.2, 1)
    # A great head: heavy jaw, big tusks, eyes full of storm.
    s.add("cone", "skin", 4, 0, 250, 4, 20, 0, 262, 8, 18)
    s.add("ellipsoid", "skin", 0, 0, 284, 10, 25, 25, 22)
    s.add("ellipsoid", "skin", 6, 0, 266, 16, 27, 15, 20)
    s.add("ellipsoid", "skin", 3, 0, 294, 29, 19, 5, 7)
    s.add("ellipsoid", "skin", 2, 0, 282, 33, 6, 5, 5)
    for x in (-10, 10):
        s.add("sphere", "storm", 0, x, 289, 29.5, 2.8)
        s.add("cone", "bone", 1, x * 1.4, 262, 30, 3.4, x * 1.7, 286, 33, 0.8)
    s.add("torus", "leather", 0, 0, 304, 6, 24, 3.8, 0, 1)
    for side in (-1, 1):
        pts = [(side * 22, 304, 2, 8), (side * 40, 320, -2, 6.5), (side * 50, 340, -6, 4.2), (side * 47, 362, -9, 0.8)]
        for (x0, y0, z0, r0), (x1, y1, z1, r1) in zip(pts, pts[1:]):
            s.add("cone", "bone", 2, x0, y0, z0, r0, x1, y1, z1, r1)
    for x, c in ((-21, "red"), (-7, "teal"), (7, "red"), (21, "yellow")):
        s.add("cone", c, 1, x * 0.8, 312, -8, 3.6, x * 1.25, 334, -11, 3.4)
        s.add("cone", c, 1, x * 1.25, 334, -11, 3.4, x * 1.5, 364, -13, 0.6)
    # The staff: crossed bones round a storm orb.
    s.add("cone", "wood", 0, -80, rest(-80, 34), 34, 5, -80, 368, 34, 4.5)
    for y in (120, 300):
        s.add("sphere", "wood", 1, -80, y, 34, 6.5)
    for (x0, x1) in ((-96, -64), (-64, -96)):
        s.add("cone", "bone", 0, x0, 362, 34, 3, x1, 390, 34, 3)
        s.add("sphere", "bone", 0, x0, 362, 34, 4.2)
        s.add("sphere", "bone", 0, x1, 390, 34, 4.2)
    s.add("sphere", "storm", 0, -80, 376, 34, 10)
    s.light((-80, 376, 40), STORM, 1.6, 50)
    s.light((0, 292, 36), STORM, 0.3, 16)
    return s


def orc_queen():
    s = Scene()
    s.mat("iron", "metal", IRON, 0.45)
    s.mat("maroon", "cloth", (80, 26, 34))
    s.mat("hood", "cloth", (40, 22, 26))
    s.mat("skin", "skin", SKIN_O)
    s.mat("hair", "hair", (44, 32, 28))
    s.mat("bone", "enamel", BONE, 0.9)
    s.mat("fel", "glow", FEL)
    foot(s, "orc")
    s.lathe("maroon", 4, GOWN, folds=(5, 9, 232, TOP), zscale=1.12)
    s.add("torus", "iron", 0, 0, TOP + 4, 0, radius_at(GOWN, TOP + 4) - 1, 3.2, 0, 1.12)
    s.add("ellipsoid", "maroon", 10, 0, 246, -2, 52, 20, 40)
    hood(s, "hood", "skin", "hair")
    s.add("torus", "hood", 0, 0, 220, 0, 47.5, 3.2, 0, 1.12)
    for i in range(7):
        x = -45 + i * 15
        z = math.sqrt(radius_at(GOWN, 112) ** 2 - x * x) / 1.12 + 1
        s.add("sphere", "bone", 0, x, 112, z, 4.2)
    for side in (-1, 1):
        s.add("cone", "bone", 3, side * 24, 326, -2, 7, side * 38, 348, -6, 5)
        s.add("cone", "bone", 2, side * 38, 348, -6, 5, side * 44, 376, -10, 1)
    orc_face(s, "skin", "fel", "bone")
    for side in (-1, 1):
        for i in range(15):
            t = i / 14
            y = 300 - t * 90
            z = 16 + 26 * min(t * 1.8, 1) - 4 * max(t - 0.6, 0)
            s.add("sphere", "hair", 1.5, side * (22 + 9 * t + (1.0 if i % 2 else -1.0)), y, z, 4.4)
        s.add("sphere", "bone", 0, side * 31, 204, 37, 3.8)
    s.add("torus", "iron", 0, 0, 323, -3, 20, 2.4, -0.22, 1.05)
    flames(s, "fel", 327, 2, (22, 34, 44, 34, 22))
    sleeve(s, "maroon", "skin", (42, 252, 4), (60, 228, 26), (70, 236, 38))
    s.add("cone", "fel", 3, 70, 248, 38, 12, 73, 314, 36, 1.2)
    s.add("cone", "fel", 2, 61, 246, 39, 7, 55, 286, 41, 0.8)
    s.add("cone", "fel", 2, 79, 246, 36, 7, 87, 280, 33, 0.8)
    sleeve(s, "maroon", "skin", (-42, 252, 4), (-58, 200, 20), (-60, 190, 24))
    s.light((71, 266, 38), FEL, 1.7, 50)
    s.light((0, 352, 30), FEL, 0.9, 34)
    s.light((0, 302, 34), FEL, 0.25, 14)
    return s


def orc_bishop():
    s = Scene()
    s.mat("iron", "metal", IRON, 0.45)
    s.mat("robe", "cloth", (40, 30, 34))
    s.mat("red", "cloth", (150, 40, 36))
    s.mat("hood", "cloth", (52, 36, 32))
    s.mat("skin", "skin", SKIN_O)
    s.mat("hair", "hair", (44, 32, 28))
    s.mat("bone", "enamel", BONE, 0.9)
    s.mat("ember", "glow", EMBER)
    s.mat("wood", "wood", WOOD)
    foot(s, "orc")
    s.lathe("robe", 4, NARROW, folds=(4, 9, 220, TOP), zscale=1.12)
    s.add("torus", "iron", 0, 0, TOP + 4, 0, radius_at(NARROW, TOP + 4) - 1, 3.0, 0, 1.12)
    s.paint("box", "red", "robe", 0, 140, 60, 4.2, 84, 40, 0, 0, 0)
    for i in range(5):
        x = -32 + i * 16
        z = math.sqrt(radius_at(NARROW, 166) ** 2 - x * x) / 1.12 + 1
        s.add("sphere", "bone", 0, x, 166, z, 4)
    s.add("ellipsoid", "robe", 10, 0, 240, -2, 48, 18, 36)
    # The hood drawn up to a bishop's point, three bones on its brow and a red slit.
    hood(s, "hood", "skin", "hair", peak=366, open_y=286)
    orc_face(s, "skin", "ember", "bone", y=286, z=10, size=0.95, tusk=10)
    s.add("cone", "bone", 1, 0, 330, 10, 4.5, 0, 358, 13, 0.5)
    for side in (-1, 1):
        s.add("cone", "bone", 1, side * 17, 320, 9, 4, side * 23, 342, 10, 0.5)
    s.paint("box", "red", "hood", 10, 352, 0, 2, 18, 40, 0, 0.4, 0)
    # A staff topped with a skull whose eyes smoulder.
    s.add("cone", "wood", 0, 72, rest(72, 30), 30, 3.6, 72, 346, 30, 3.2)
    s.add("sphere", "bone", 0, 72, 362, 30, 15)
    s.add("box", "bone", 2, 72, 347, 33, 9, 5, 8, 3, 0, 0)
    for x in (66, 78):
        s.sub("sphere", 0, x, 364, 44, 4.6)
        s.add("sphere", "ember", 0, x, 364, 41.5, 3.4)
    s.light((72, 364, 50), EMBER, 1.1, 30)
    sleeve(s, "robe", "skin", (40, 244, 4), (62, 224, 24), (70, 228, 29), r=(12, 15))
    sleeve(s, "robe", "skin", (-40, 244, 4), (-54, 196, 20), (-56, 186, 24), r=(12, 15))
    s.light((0, 290, 32), EMBER, 0.25, 14)
    return s


def orc_rook():
    s = Scene()
    s.mat("iron", "metal", IRON, 0.45)
    s.mat("wood", "wood", WOOD)
    s.mat("dark", "wood", (112, 78, 46))
    s.mat("inside", "wood", (40, 30, 24))
    s.mat("rivet", "metal", (170, 170, 176), 0.5)
    s.mat("bone", "enamel", BONE, 0.9)
    s.mat("socket", "enamel", (30, 22, 20), 0.8)
    s.mat("ember", "glow", EMBER)
    s.mat("tan", "cloth", (176, 136, 96))
    s.mat("red", "cloth", (150, 52, 42))
    foot(s, "orc")
    s.lathe("inside", 0, [(50, TOP), (50, 296)])
    # A ring of sharpened stakes bound with iron.
    for i in range(12):
        a = i * math.pi / 6
        x, z = 54 * math.sin(a), 54 * math.cos(a)
        h = 300 if i % 2 else 318
        mat = "wood" if i % 2 else "dark"
        s.add("cone", mat, 0, x, TOP - 2, z, 10.5, x, h, z, 10)
        s.add("cone", mat, 1, x, h, z, 10, x, h + 18, z, 0.8)
    for y in (142, 262):
        s.add("torus", "iron", 0, 0, y, 0, 64, 4.5, 0, 1)
        for a in range(-60, 61, 30):
            r = math.radians(a)
            s.add("sphere", "rivet", 0, 68.5 * math.sin(r), y, 68.5 * math.cos(r), 2.4)
    for side in (-1, 1):
        s.add("cone", "bone", 1, side * 64, 262, 0, 4.5, side * 96, 270, 0, 0.6)
    # A skull nailed to the front.
    s.add("sphere", "bone", 0, 0, 206, 66, 17)
    s.add("box", "bone", 2, 0, 190, 68, 9.5, 5.5, 9, 3, 0, 0)
    for x in (-6.5, 6.5):
        s.sub("sphere", 0, x, 208, 81, 4.2)
        s.add("sphere", "socket", 0, x, 208, 77.5, 3.2)
    # A torch on the left, a ragged banner on the right.
    s.add("cone", "wood", 0, -46, 280, 32, 3.6, -50, 326, 36, 3.2)
    s.add("torus", "iron", 0, -50, 326, 36, 4.5, 1.8, 0, 1)
    flame(s, "ember", -50, 328, 36, 30, 8)
    s.light((-50, 340, 40), EMBER, 1.4, 46)
    s.add("cone", "wood", 0, 47, 290, 27, 2.6, 47, 364, 27, 2.2)
    s.add("box", "tan", 0.5, 68, 350, 27, 19, 11, 1.6, 1, 0, 0)
    s.sub("box", 0, 87, 350, 27, 6, 6, 4, 0, 0.785, 0)
    s.paint("box", "red", "tan", 68, 350, 27, 2.3, 14, 6, 0, 0.75, 0)
    return s


def orc_pawn():
    s = Scene()
    s.mat("iron", "metal", IRON, 0.45)
    s.mat("tunic", "cloth", (56, 52, 48))
    s.mat("rope", "cloth", (150, 126, 84))
    s.mat("skin", "skin", SKIN_O)
    s.mat("leather", "cloth", LEATHER)
    s.mat("hair", "hair", (44, 32, 28))
    s.mat("bone", "enamel", BONE, 0.9)
    s.mat("wood", "wood", WOOD)
    s.mat("eye", "enamel", (40, 20, 10), 1.2)
    s.mat("blade", "metal", (150, 150, 158), 0.5)
    s.mat("edge", "metal", (205, 205, 212), 0.6)
    foot(s, "orc")
    tunic = [(66, TOP), (60, 90), (52, 130), (46, 160), (42, 172), (30, 180)]
    s.lathe("tunic", 3, tunic, folds=(6, 12, 120, TOP), zscale=1.1)
    s.add("torus", "rope", 0, 0, 170, 0, 42, 3, 0, 1.1)
    s.add("cone", "rope", 1, 14, 166, 40, 3, 17, 142, 43, 2)
    s.add("ellipsoid", "skin", 5, 0, 194, 4, 36, 28, 27)
    for x in (-14, 14):
        s.add("ellipsoid", "skin", 5, x, 202, 22, 15, 11, 9)
    s.paint("box", "leather", "skin", 0, 196, 20, 48, 4.5, 30, 0, 0.6, 0)
    for x in (-32, 32):
        s.add("sphere", "skin", 5, x, 208, 2, 13)
    s.add("cone", "skin", 5, -34, 204, 4, 10.5, -46, 160, 14, 9)
    s.add("sphere", "skin", 3, -48, 152, 16, 8.5)
    s.add("cone", "skin", 5, 34, 204, 4, 10.5, 52, 196, 22, 9)
    s.add("cone", "skin", 4, 52, 196, 22, 9, 42, 248, 30, 8)
    s.add("sphere", "skin", 3, 40, 254, 31, 8)
    # Head: jaw, brow, tusks, pointed ears and a topknot.
    s.add("cone", "skin", 4, 0, 214, 2, 12, 0, 228, 6, 12)
    s.add("ellipsoid", "skin", 0, 0, 248, 8, 21, 21, 19)
    s.add("ellipsoid", "skin", 5, 0, 238, 13, 19, 11, 16)
    s.add("ellipsoid", "skin", 3, 0, 255, 24, 15, 4, 5.5)
    s.add("ellipsoid", "skin", 2, 0, 246, 27, 4.5, 3.5, 4)
    for x in (-7.5, 7.5):
        s.add("sphere", "eye", 0, x, 251, 23.5, 2.2)
        s.add("cone", "bone", 1, x * 1.07, 234, 26, 2.2, x * 1.27, 246, 27.5, 0.5)
    for side in (-1, 1):
        s.add("cone", "skin", 2, side * 19, 252, 4, 5, side * 33, 260, 0, 0.8)
    s.add("cone", "hair", 2, 0, 266, 2, 7, 0, 282, -4, 4)
    s.add("sphere", "hair", 2, 0, 285, -5, 5)
    s.add("torus", "bone", 0, 0, 274, -1, 5.6, 1.6, 0.35, 1)
    # The axe over his shoulder.
    s.add("cone", "wood", 0, -36, 170, 38, 3, 60, 276, 28, 3)
    s.add("box", "iron", 1, 64, 280, 28, 7, 7, 2.2, 1, 0, 0)
    s.add("ellipsoid", "blade", 2, 82, 282, 28, 16, 12, 2)
    s.add("ellipsoid", "edge", 2, 96, 282, 28, 5, 22, 2.2)
    s.add("cone", "iron", 1, 58, 280, 28, 4, 48, 288, 28, 0.5)
    return s




SCULPTED = {
    ("white", "king"): human_king, ("white", "queen"): human_queen, ("white", "rook"): human_rook,
    ("white", "bishop"): human_bishop, ("white", "pawn"): human_pawn,
    ("black", "king"): orc_king, ("black", "queen"): orc_queen, ("black", "rook"): orc_rook,
    ("black", "bishop"): orc_bishop, ("black", "pawn"): orc_pawn,
}
DRAWN = {"white": cast.charger, "black": cast.wolf}
PIECES = ["king", "queen", "rook", "bishop", "knight", "pawn"]


# The knights: today's drawings on the new foot ------------------------------------

KNIGHT_SCALE = 0.88   # the size the drawings have always stood at
SEAT = 420            # the canvas row the neck's foot comes down to
NECK = (82, 6)        # half the neck's width, and how far its base curves forward


def knight(side, zoom):
    s = Scene()
    foot(s, "human" if side == "white" else "orc")
    base = run(s, f"{side}-foot", zoom)[0]
    k = S / 512
    top = 468 - TOP * math.cos(math.radians(12))
    middle = 468 + (top - 468) * zoom
    ys, xs = np.mgrid[0:S, 0:S] / k
    # A soft shadow on the foot where the neck stands.
    shade = np.exp(-(((xs - 256) / (70 * zoom)) ** 2 + ((ys - middle - 2 * zoom) / (9 * zoom)) ** 2) * 1.6)
    base[..., :3] *= (1 - gaussian_filter(shade, 3) * 0.45)[..., None]
    # Scale the drawing about its old foot, bring its neck down onto the new one, then zoom
    # with the set about the middle of the ground.
    scale = KNIGHT_SCALE * zoom
    dy = SEAT - (476 - (476 - 392) * KNIGHT_SCALE)
    lift = (8 + dy) * zoom
    matrix = (1 / scale, 0, 256 * k * (1 - 1 / scale), 0, 1 / scale, 476 * k - (468 + lift) * k / scale)
    head = np.asarray(DRAWN[side]().render(S).transform((S, S), Image.AFFINE, matrix, Image.BICUBIC), np.float32) / 255
    # The neck's base follows the curve of the foot's top instead of ending in a straight cut.
    arc = middle + NECK[1] * zoom * np.sqrt(np.clip(1 - ((xs - 256) / (NECK[0] * zoom)) ** 2, 0, 1))
    head[..., 3] *= np.where(ys < middle - 17 * zoom, 1, np.clip((arc - ys) * k + 0.5, 0, 1))
    a = head[..., 3:4]
    alpha = a + base[..., 3:4] * (1 - a)
    rgb = (head[..., :3] * a + base[..., :3] * base[..., 3:4] * (1 - a)) / np.maximum(alpha, 1e-4)
    return np.concatenate([rgb, alpha], 2), np.zeros((S, S, 3), np.float32)


# Rendering, finishing and the fit -----------------------------------------------------

def run(scene, name, zoom):
    RAW.mkdir(parents=True, exist_ok=True)
    path = RAW / f"{name}.scene"
    scene.write(path)
    out = RAW / f"{name}.f32"
    subprocess.run([str(RENDERER), str(path), str(out), str(zoom)], check=True)
    raw = np.fromfile(out, np.float32)
    return raw[:S * S * 4].reshape(S, S, 4).copy(), raw[S * S * 4:].reshape(S, S, 3)


def render(side, name, zoom):
    if name == "knight":
        return knight(side, zoom)
    return run(SCULPTED[(side, name)](), f"{side}-{name}", zoom)


def finish(a, glow, size):
    """The darker band inside the edge, then a halo from whatever glows."""
    img = shrink(edged(a, 8, 0.55), size)
    glow = glow.reshape(size, S // size, size, S // size, 3).mean((1, 3)) ** (1 / 2.2)
    near = np.dstack([gaussian_filter(glow[..., c], size / 70) for c in range(3)])
    far = np.dstack([gaussian_filter(glow[..., c], size / 22) for c in range(3)])
    halo = near * 2.2 + far * 2.6
    strength = np.clip(halo.max(2), 0, 1)[..., None]
    hue = halo / np.maximum(halo.max(2, keepdims=True), 1e-4)
    alpha = img[..., 3:4]
    rgb = img[..., :3] + hue * strength * 0.25 * alpha
    out_a = alpha + (1 - alpha) * strength * 0.8
    rgb = np.where(alpha > 0.02, rgb * alpha + hue * (1 - alpha) * strength * 0.8, hue)
    rgb = rgb / np.maximum(out_a, 1e-4)
    return to_image(np.concatenate([np.clip(rgb, 0, 1), out_a], 2))


def top_row(img):
    # The same measure as the addon's fit test: the first row any pixel is over 38.
    a = np.asarray(img)[..., 3]
    return int(np.where((a > 38).any(1))[0][0])


def build(size=128):
    """Every piece at the zoom that keeps the tallest inside its square, drawn 1.1 squares
    tall and lifted a pixel, as the board draws them."""
    foot_row = 468 * size / 512

    def all_at(zoom):
        return {(side, name): finish(*render(side, name, zoom), size) for side in ("white", "black") for name in PIECES}

    pieces = all_at(1.0)
    tallest = min(top_row(img) for img in pieces.values())
    zoom = (ROOM / 1.1 * size - (size - foot_row)) / (foot_row - tallest)
    if zoom < 1:
        pieces = all_at(zoom)
    return pieces, min(zoom, 1.0)
