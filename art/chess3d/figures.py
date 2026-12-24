"""Painted figure pieces for the mock: human and orc pawns and knights, on turned bases."""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy.ndimage import distance_transform_edt, gaussian_filter

sys.path.insert(0, str(Path(__file__).resolve().parent))
import turned  # noqa: E402
from shapes import lathe_from  # noqa: E402

N = 512
SKIN_H, SKIN_O = (232, 192, 160), (116, 150, 72)
STEEL, GOLD, BLUE, WHITE = (178, 186, 198), (222, 176, 70), (58, 92, 176), (236, 232, 224)
BRONZE, MOSS, LEATHER, WOOD, IRON, BONE = (176, 112, 56), (84, 110, 52), (112, 76, 46), (128, 90, 54), (98, 98, 104), (232, 222, 196)
HORSE, FUR = (150, 104, 70), (132, 120, 108)
FINISH = {"metal": (1.2, 18), "cloth": (0.1, 8), "skin": (0.25, 20), "wood": (0.2, 16), "fur": (0.08, 8),
          "bone": (0.4, 24), "enamel": (0.7, 40)}


class Figure:
    def __init__(self):
        self.mask = np.zeros((N, N), np.float32)
        self.n = np.dstack([np.zeros((N, N)), np.zeros((N, N)), np.ones((N, N))])
        self.albedo = np.zeros((N, N, 3), np.float32)
        self.spec = np.zeros((N, N), np.float32)
        self.shine = np.full((N, N), 10.0, np.float32)
        self.edges = np.zeros((N, N), np.float32)

    def add(self, draw, color, finish, strength=40, power=0.5, clip=None, normals=None, texture=0.0, seed=0):
        img = Image.new("L", (N * 2, N * 2), 0)
        draw(ImageDraw.Draw(img), 2)
        m = np.asarray(img.filter(ImageFilter.GaussianBlur(1.5)).resize((N, N), Image.LANCZOS), np.float32) / 255
        if clip is not None:
            m = m * clip
        sel = m > 0.5
        if normals is None:
            d = distance_transform_edt(sel)
            h = gaussian_filter((d / max(d.max(), 1)) ** power, 1.2)
            gy, gx = np.gradient(h * strength)
            pn = np.dstack([-gx, -gy, np.ones_like(h)])
            pn /= np.linalg.norm(pn, axis=2, keepdims=True)
        else:
            pn = normals
        col = np.array(color, np.float32)[None, None, :] * np.ones((N, N, 1))
        if texture:
            noise = turned.fbm((N, N), seed + 5, scales=(6, 2), weights=(0.6, 0.4))
            col = col * (1 - texture * 0.5 + noise[..., None] * texture)
        self.n = np.where(sel[..., None], pn, self.n)
        self.albedo = np.where(sel[..., None], col, self.albedo)
        s, p = FINISH[finish]
        self.spec = np.where(sel, s, self.spec)
        self.shine = np.where(sel, p, self.shine)
        edge = np.clip(m - gaussian_filter(m, 1.2), 0, 1)
        self.edges = np.maximum(self.edges * (1 - m), edge)
        self.mask = np.maximum(self.mask, m)
        return m

    def base(self, color, finish="metal"):
        m, n, _ = lathe_from(list(turned.BASE) + [(396, 92), (392, 0)])
        img_sel = m > 0.5
        self.n = np.where(img_sel[..., None], n, self.n)
        self.albedo = np.where(img_sel[..., None], np.array(color, np.float32), self.albedo)
        s, p = FINISH[finish]
        self.spec = np.where(img_sel, s, self.spec)
        self.shine = np.where(img_sel, p, self.shine)
        self.mask = np.maximum(self.mask, m)

    def render(self, size, rim=None):
        L, H = turned.L, turned.H
        diffuse = np.clip((self.n * L).sum(2), 0, 1)
        spec = np.clip((self.n * H).sum(2), 0, 1) ** self.shine * self.spec
        back = np.clip((self.n * np.array([0.6, 0.5, 0.3])).sum(2), 0, 1) ** 2
        col = self.albedo * (0.38 + 0.78 * diffuse[..., None]) + spec[..., None] * 255 + back[..., None] * 40
        col = col * (1 - np.clip(self.edges * 1.6, 0, 1)[..., None] * 0.7)
        outer = np.clip(self.mask - gaussian_filter(self.mask, 1.5), 0, 1)
        col = col * (1 - outer[..., None] * 0.6)
        out = Image.fromarray(np.dstack([np.clip(col, 0, 255), self.mask * 255]).astype(np.uint8), "RGBA")
        if rim:
            ring = Image.fromarray((self.mask * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(7))
            halo = Image.new("RGBA", out.size, rim + (0,))
            halo.putalpha(ring.point(lambda v: int(v * 0.5)))
            halo.alpha_composite(out)
            out = halo
        return out.resize((size, size), Image.LANCZOS)


SHIFT = [0]
# Busts: scale about the centre line and move a drawn shoulder line (from) to a new height (to).
BUST = {"scale": 1.0, "from": 0, "to": 0}


def X(x):
    return 256 + (x - 256) * BUST["scale"] + SHIFT[0]


def Y(y):
    return BUST["to"] + (y - BUST["from"]) * BUST["scale"]


def S(points, k):
    return [(X(x) * k, Y(y) * k) for x, y in points]


def E(x0, y0, x1, y1, k):
    return [X(x0) * k, Y(y0) * k, X(x1) * k, Y(y1) * k]


def footman():
    f = Figure()
    f.base(STEEL)
    f.add(lambda d, k: d.rectangle(E(326, 70, 338, 398, k), fill=255), WOOD, "wood", strength=20)
    f.add(lambda d, k: d.polygon(S([(332, 40), (346, 92), (332, 102), (318, 92)], k), fill=255), STEEL, "metal",
          strength=30)
    f.add(lambda d, k: d.polygon(S([(206, 300), (306, 300), (318, 398), (194, 398)], k), fill=255), BLUE, "cloth",
          texture=0.25, seed=1)
    f.add(lambda d, k: d.line(S([(196, 386), (316, 386)], k), fill=255, width=7 * k), GOLD, "metal", strength=10)
    f.add(lambda d, k: d.rounded_rectangle(E(204, 222, 308, 312, k), radius=30 * k, fill=255), STEEL, "metal",
          strength=50)
    f.add(lambda d, k: d.rounded_rectangle(E(300, 236, 344, 262, k), radius=12 * k, fill=255), STEEL, "metal")
    f.add(lambda d, k: d.ellipse(E(234, 184, 278, 232, k), fill=255), SKIN_H, "skin")
    f.add(lambda d, k: d.ellipse(E(214, 146, 298, 214, k), fill=255), STEEL, "metal", strength=55)
    f.add(lambda d, k: d.ellipse(E(196, 192, 316, 214, k), fill=255), STEEL, "metal", strength=30)
    f.add(lambda d, k: d.rectangle(E(244, 214, 268, 222, k), fill=255), (60, 40, 34), "skin", strength=5)
    shield = [(150, 228), (236, 228), (236, 300), (193, 370), (150, 300)]
    f.add(lambda d, k: d.polygon(S(shield, k), fill=255), GOLD, "metal", strength=45)
    f.add(lambda d, k: d.polygon(S([(160, 238), (226, 238), (226, 296), (193, 352), (160, 296)], k), fill=255), BLUE,
          "enamel", strength=40)
    f.add(lambda d, k: d.polygon(S([(193, 252), (206, 280), (193, 320), (180, 280)], k), fill=255), WHITE, "enamel",
          strength=20)
    return f


def labourer():
    f = Figure()
    f.base(BRONZE)
    f.add(lambda d, k: d.line(S([(176, 340), (338, 124)], k), fill=255, width=14 * k), WOOD, "wood", strength=15)
    f.add(lambda d, k: d.polygon(S([(290, 132), (330, 96), (380, 92), (404, 112), (360, 110), (336, 128), (346, 160),
                                    (326, 168)], k), fill=255), IRON, "metal", strength=40)
    f.add(lambda d, k: d.polygon(S([(204, 318), (312, 318), (324, 398), (192, 398)], k), fill=255), LEATHER, "cloth",
          texture=0.3, seed=2)
    f.add(lambda d, k: d.ellipse(E(186, 214, 330, 342, k), fill=255), SKIN_O, "skin", strength=55, texture=0.15,
          seed=4)
    f.add(lambda d, k: d.polygon(S([(200, 230), (226, 222), (318, 318), (296, 330)], k), fill=255), LEATHER, "cloth",
          strength=20)
    f.add(lambda d, k: d.ellipse(E(170, 250, 214, 296, k), fill=255), SKIN_O, "skin", strength=40)
    f.add(lambda d, k: d.ellipse(E(162, 286, 202, 320, k), fill=255), SKIN_O, "skin", strength=40)
    f.add(lambda d, k: d.polygon(S([(268, 168), (300, 150), (290, 186)], k), fill=255), SKIN_O, "skin", strength=20)
    f.add(lambda d, k: d.ellipse(E(198, 146, 280, 222, k), fill=255), SKIN_O, "skin", strength=50)
    f.add(lambda d, k: d.ellipse(E(192, 196, 268, 240, k), fill=255), SKIN_O, "skin", strength=40)
    for x in (204, 244):
        f.add(lambda d, k, x=x: d.polygon(S([(x, 214), (x + 8, 186), (x + 14, 214)], k), fill=255), BONE, "bone",
              strength=15)
    f.add(lambda d, k: d.polygon(S([(206, 178), (230, 172), (226, 182)], k), fill=255), (40, 20, 10), "skin",
          strength=4)
    f.add(lambda d, k: d.line(S([(204, 166), (238, 156)], k), fill=255, width=6 * k), (60, 76, 36), "skin",
          strength=8)
    return f


def charger():
    SHIFT[0] = -40
    f = Figure()
    f.base(STEEL)
    head = f.add(lambda d, k: d.polygon(S(turned.KNIGHT, k), fill=255), HORSE, "skin", strength=60, texture=0.15)
    f.add(lambda d, k: d.polygon(S([(372, 250), (380, 330), (376, 392), (262, 392), (248, 300), (262, 250),
                                    (320, 226)], k), fill=255), BLUE, "cloth", clip=head, texture=0.2, strength=30)
    f.add(lambda d, k: d.line(S([(262, 250), (248, 300), (262, 392)], k), fill=255, width=9 * k), GOLD, "metal",
          clip=head, strength=12)
    f.add(lambda d, k: d.polygon(S([(300, 92), (236, 104), (178, 158), (150, 196), (172, 210), (232, 162),
                                    (290, 126)], k), fill=255), STEEL, "metal", clip=head, strength=40)
    f.add(lambda d, k: d.ellipse(E(226, 146, 248, 164, k), fill=255), (30, 20, 16), "enamel", strength=10)
    f.add(lambda d, k: d.ellipse(E(286, 20, 330, 78, k), fill=255), WHITE, "cloth", strength=40, texture=0.3)
    f.add(lambda d, k: d.ellipse(E(298, 8, 344, 62, k), fill=255), BLUE, "cloth", strength=40, texture=0.3)
    SHIFT[0] = 0
    return f


WOLF = [(232, 392), (368, 392), (372, 320), (360, 240), (344, 180), (332, 128), (318, 64), (300, 118), (288, 120),
        (270, 70), (256, 128), (232, 142), (196, 166), (150, 190), (126, 206), (124, 222), (140, 232), (176, 238),
        (208, 248), (176, 262), (146, 264), (144, 276), (180, 284), (226, 284), (244, 320)]


def wolf():
    SHIFT[0] = -42
    f = Figure()
    f.base(BRONZE)
    head = f.add(lambda d, k: d.polygon(S(WOLF, k), fill=255), FUR, "fur", strength=60, texture=0.4, seed=6)
    f.add(lambda d, k: d.polygon(S([(140, 236), (206, 248), (176, 262), (146, 262)], k), fill=255), (70, 20, 24),
          "skin", strength=10)
    for x in (150, 166, 182):
        f.add(lambda d, k, x=x: d.polygon(S([(x, 234), (x + 10, 234), (x + 5, 250)], k), fill=255), BONE, "bone",
              strength=8)
        f.add(lambda d, k, x=x: d.polygon(S([(x + 2, 266), (x + 12, 266), (x + 7, 252)], k), fill=255), BONE, "bone",
              strength=8)
    f.add(lambda d, k: d.ellipse(E(118, 204, 140, 222, k), fill=255), (30, 26, 26), "enamel", strength=15)
    f.add(lambda d, k: d.polygon(S([(240, 166), (268, 158), (262, 172)], k), fill=255), (250, 200, 60), "enamel",
          strength=6)
    f.add(lambda d, k: d.line(S([(214, 188), (290, 150)], k), fill=255, width=9 * k), (170, 40, 34), "cloth",
          clip=head, strength=6)
    f.add(lambda d, k: d.polygon(S([(250, 300), (372, 270), (374, 300), (256, 330)], k), fill=255), LEATHER, "cloth",
          clip=head, strength=25)
    for x, y in ((282, 296), (318, 288), (352, 280)):
        f.add(lambda d, k, x=x, y=y: d.polygon(S([(x - 7, y + 4), (x, y - 16), (x + 7, y + 4)], k), fill=255), BONE,
              "bone", strength=15)
    SHIFT[0] = 0
    return f


if __name__ == "__main__":
    font = ImageFont.truetype(str(Path(__file__).resolve().parents[2] / "media/fonts/Poppins-Bold.ttf"), 22)
    small = ImageFont.truetype(str(Path(__file__).resolve().parents[2] / "media/fonts/Poppins-Bold.ttf"), 15)
    figs = [("Humans: pawn", "footman", footman(), None), ("Orcs: pawn", "labourer", labourer(), None),
            ("Humans: knight", "armoured charger", charger(), None), ("Orcs: knight", "war wolf", wolf(), None)]
    big, cell = 300, 110
    sheet = Image.new("RGBA", (40 + 4 * (big + 30), big + 230), (24, 21, 30, 255))
    d = ImageDraw.Draw(sheet)
    for i, (label, note, fig, rim) in enumerate(figs):
        x0 = 30 + i * (big + 30)
        d.rectangle([x0, 20, x0 + big, 20 + big], fill=(70, 62, 78))
        sheet.alpha_composite(fig.render(big - 10, rim), (x0 + 5, 25))
        d.text((x0 + big / 2, big + 42), label, font=font, fill=(242, 196, 90), anchor="mm")
        d.text((x0 + big / 2, big + 68), note, font=small, fill=(150, 146, 160), anchor="mm")
        for j, tone in enumerate(((214, 186, 140), (110, 72, 44))):
            cx = x0 + 30 + j * (cell + 20)
            d.rectangle([cx, big + 92, cx + cell, big + 92 + cell], fill=tone)
            sheet.alpha_composite(fig.render(cell - 4, rim), (cx + 2, big + 94))
    d.text((30, big + 216), "Below each: the same piece at about in-game size, on a light and a dark square.",
           font=small, fill=(150, 146, 160), anchor="lm")
    sheet.convert("RGB").save(sys.argv[1] if len(sys.argv) > 1 else "out/figures.png")
