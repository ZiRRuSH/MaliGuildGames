"""Drawn figures: painted shapes, each shaded round by its own bulge, and the wolf's outline."""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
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


WOLF = [(232, 392), (368, 392), (372, 320), (360, 240), (344, 180), (332, 128), (318, 64), (300, 118), (288, 120),
        (270, 70), (256, 128), (232, 142), (196, 166), (150, 190), (126, 206), (124, 222), (140, 232), (176, 238),
        (208, 248), (176, 262), (146, 264), (144, 276), (180, 284), (226, 284), (244, 320)]
