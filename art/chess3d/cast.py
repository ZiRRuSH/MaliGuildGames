"""The Fantasy set's knights, drawn: the charger in its barding and the wolf in its spiked
collar. The rest of the set is sculpted in fantasy3d.py, which seats these on its foot.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

sys.path.insert(0, str(Path(__file__).resolve().parent))
import turned  # noqa: E402
from figures import BLUE, BONE, FUR, GOLD, IRON, STEEL, WHITE, SHIFT, WOLF, E, Figure, S  # noqa: E402


class Piece(Figure):
    """A figure with a cool rim light."""

    def __init__(self):
        super().__init__()
        self.glow = np.zeros((self.mask.shape[0], self.mask.shape[1], 3), np.float32)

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


def charger():
    SHIFT[0] = -40
    f = Piece()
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
